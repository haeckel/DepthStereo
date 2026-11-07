import Foundation
@preconcurrency import Metal
import MetalKit
import CoreGraphics
import simd

/// 2.5D 高密度デプスメッシュ ＆ 2層LDIエッジ保護レンダラー
/// 元画像のRGB解像度を100%保持したまま、Depth Anything V2 等の高精度視差マップを用いて
/// 120fpsのステレオレンダリング・デプストーンカーブ調整・法線リライティング・デプス可視化を行う。
public final class DepthMeshRenderer: @unchecked Sendable {

    public struct DepthParameters: Sendable, Equatable {
        /// デプス・ガンマ補正 (0.2 ~ 3.0, 1.0 = リニア)
        public var gamma: Float = 1.0
        /// デプス S字コントラスト (-1.0 ~ 1.0, 0.0 = 標準)
        public var contrast: Float = 0.0
        /// 奥行きスケール倍率 (0.1 ~ 3.0, 1.0 = 標準)
        public var depthScale: Float = 1.0
        /// 深度反転フラグ (false: 1.0=手前, true: 0.0=手前)
        public var invertDepth: Bool = false
        /// 輪郭オクルージョン保護の有効/無効 (ON/OFF)
        public var enableEdgeProtection: Bool = true
        /// エッジ保護モード (0: ソフト連続メッシュ, 1: 2層LDIエッジ分離補完, 2: エッジブラー保護)
        public var edgeProtectionMode: Int = 1
        /// デプス可視化モード (0: 通常RGB, 1: Turboカラーマップ, 2: グレースケール視差)
        public var visualizationMode: Int = 0
        /// エッジの滑らかさ (0.0 ~ 1.0)
        public var edgeSoftness: Float = 0.35

        public init(
            gamma: Float = 1.0,
            contrast: Float = 0.0,
            depthScale: Float = 1.0,
            invertDepth: Bool = false,
            enableEdgeProtection: Bool = true,
            edgeProtectionMode: Int = 1,
            visualizationMode: Int = 0,
            edgeSoftness: Float = 0.35
        ) {
            self.gamma = gamma
            self.contrast = contrast
            self.depthScale = depthScale
            self.invertDepth = invertDepth
            self.enableEdgeProtection = enableEdgeProtection
            self.edgeProtectionMode = edgeProtectionMode
            self.visualizationMode = visualizationMode
            self.edgeSoftness = edgeSoftness
        }
    }

    /// シーンの深度統計（自動ステレオウィンドウ・ベルコヴィッツ計算用）
    public struct DepthSceneStatistics: Sendable {
        public var zNear: Float          // 手前5%パーセンタイル深度 [m]
        public var zFar: Float           // 奥95%パーセンタイル深度 [m]
        public var zSubjectFront: Float  // 中央主被写体の前面深度 [m]
        public var subjectDisparity: Float // 中央主被写体の正規化視差 (0.0=奥 ~ 1.0=手前)
        public var imageAspect: Float    // 元画像のアスペクト比 (width / height)
        public var imageWidth: Int
        public var imageHeight: Int
    }

    private struct ShaderUniforms {
        var coff: Float
        var fcus: Float
        var gamma: Float
        var contrast: Float
        var invertDepth: UInt32
        var edgeProtectionMode: UInt32
        var visualizationMode: UInt32
        var edgeSoftness: Float
        var portraitDepthMode: UInt32
        var camMotionX: Float = 0
        var camMotionY: Float = 0
        var camZoom: Float = 1.0
        var camPanX: Float = 0
        var camPanY: Float = 0
        var camRoll: Float = 0
        var vpAspect: Float = 1.0
        var imgAspect: Float = 1.3333
        var enableEdgeProtection: UInt32 = 1
        var layerPass: UInt32 = 0 // 0: 通常/背景パス, 1: 前景Premultiplied Alphaパス
        var pad2: Float = 0
    }

    public let device: MTLDevice
    private let library: MTLLibrary
    private var opaquePipelineState: MTLRenderPipelineState?
    private var alphaBlendPipelineState: MTLRenderPipelineState?
    private var depthStencilState: MTLDepthStencilState?

    public private(set) var colorTexture: MTLTexture?
    public private(set) var depthTexture: MTLTexture?
    public private(set) var foregroundTexture: MTLTexture?
    public private(set) var foregroundDepthTexture: MTLTexture?
    public private(set) var backgroundTexture: MTLTexture?
    public private(set) var backgroundDepthTexture: MTLTexture?
    public private(set) var statistics: DepthSceneStatistics?
    public private(set) var boundingBox: MetalBoundingBox?

    public var isReadyToRender: Bool {
        colorTexture != nil && depthTexture != nil
    }

    public var hasTwoLayerLDI: Bool {
        foregroundTexture != nil && backgroundTexture != nil
    }

    public init(device: MTLDevice, colorFormat: MTLPixelFormat, depthFormat: MTLPixelFormat) throws {
        self.device = device
        self.library = try device.makeLibrary(source: Self.metalShaderSource, options: nil)
        try buildPipelines(colorFormat: colorFormat, depthFormat: depthFormat)
    }

    private func buildPipelines(colorFormat: MTLPixelFormat, depthFormat: MTLPixelFormat) throws {
        let vertexFn = library.makeFunction(name: "depthMeshVertex")!
        let fragmentFn = library.makeFunction(name: "depthMeshFragment")!

        let opaqueDesc = MTLRenderPipelineDescriptor()
        opaqueDesc.label = "DepthMesh Opaque Pipeline"
        opaqueDesc.vertexFunction = vertexFn
        opaqueDesc.fragmentFunction = fragmentFn
        opaqueDesc.colorAttachments[0].pixelFormat = colorFormat
        opaqueDesc.colorAttachments[0].isBlendingEnabled = false
        if depthFormat != .invalid {
            opaqueDesc.depthAttachmentPixelFormat = depthFormat
        }
        self.opaquePipelineState = try device.makeRenderPipelineState(descriptor: opaqueDesc)

        // PDF第6章準拠: 前景RGBAレイヤー用 Premultiplied Alpha ブレンディングパイプライン
        let alphaDesc = MTLRenderPipelineDescriptor()
        alphaDesc.label = "DepthMesh Alpha Blend Pipeline"
        alphaDesc.vertexFunction = vertexFn
        alphaDesc.fragmentFunction = fragmentFn
        alphaDesc.colorAttachments[0].pixelFormat = colorFormat
        alphaDesc.colorAttachments[0].isBlendingEnabled = true
        alphaDesc.colorAttachments[0].sourceRGBBlendFactor = .one
        alphaDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        alphaDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
        alphaDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        if depthFormat != .invalid {
            alphaDesc.depthAttachmentPixelFormat = depthFormat
        }
        self.alphaBlendPipelineState = try device.makeRenderPipelineState(descriptor: alphaDesc)

        let depthDesc = MTLDepthStencilDescriptor()
        depthDesc.depthCompareFunction = .always
        depthDesc.isDepthWriteEnabled = false
        self.depthStencilState = device.makeDepthStencilState(descriptor: depthDesc)
    }

    /// CGImage と正規化済み Disparity Float配列 (0.0=奥 ~ 1.0=手前, サイズ depthWidth x depthHeight) からテクスチャを構築
    public func loadScene(
        colorImage: CGImage,
        disparityValues: [Float],
        depthWidth: Int,
        depthHeight: Int,
        metricRange: (near: Float, far: Float) = (1.0, 12.0)
    ) throws {
        let imgW = colorImage.width
        let imgH = colorImage.height
        let aspect = Float(imgW) / Float(max(1, imgH))

        // 1. RGB MTLTexture の生成 (元画像のピクセル鮮鋭度を100%維持)
        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: imgW,
            height: imgH,
            mipmapped: false
        )
        colorDesc.usage = [.shaderRead]
        colorDesc.storageMode = .shared
        guard let cTex = device.makeTexture(descriptor: colorDesc) else {
            throw NSError(domain: "DepthMeshRenderer", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate color texture"])
        }

        let bytesPerRow = imgW * 4
        var rgbaBytes = [UInt8](repeating: 0, count: bytesPerRow * imgH)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        if let ctx = CGContext(
            data: &rgbaBytes,
            width: imgW,
            height: imgH,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) {
            ctx.draw(colorImage, in: CGRect(x: 0, y: 0, width: imgW, height: imgH))
        }
        cTex.replace(
            region: MTLRegionMake2D(0, 0, imgW, imgH),
            mipmapLevel: 0,
            withBytes: rgbaBytes,
            bytesPerRow: bytesPerRow
        )
        self.colorTexture = cTex

        // 2. Float32 Disparity MTLTexture の生成
        let dDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r32Float,
            width: depthWidth,
            height: depthHeight,
            mipmapped: false
        )
        dDesc.usage = [.shaderRead]
        dDesc.storageMode = .shared
        guard let dTex = device.makeTexture(descriptor: dDesc) else {
            throw NSError(domain: "DepthMeshRenderer", code: -2, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate depth texture"])
        }
        disparityValues.withUnsafeBytes { rawPtr in
            if let base = rawPtr.baseAddress {
                dTex.replace(
                    region: MTLRegionMake2D(0, 0, depthWidth, depthHeight),
                    mipmapLevel: 0,
                    withBytes: base,
                    bytesPerRow: depthWidth * MemoryLayout<Float>.stride
                )
            }
        }
        self.depthTexture = dTex

        // 3. シーン深度統計（中央領域サンプリングで主被写体の基準視差を算出）
        let zNear = max(0.4, metricRange.near)
        let zFar = max(zNear + 0.5, metricRange.far)
        let zSubjectFront = zNear

        // 画面中央領域 (横 25%~75%, 縦 25%~75%) の Disparity をサンプリングして主被写体の代表深度を特定
        var centralSamples = [Float]()
        centralSamples.reserveCapacity(max(100, (depthWidth * depthHeight) / 4))
        let yStart = Int(Float(depthHeight) * 0.25)
        let yEnd = Int(Float(depthHeight) * 0.75)
        let xStart = Int(Float(depthWidth) * 0.25)
        let xEnd = Int(Float(depthWidth) * 0.75)
        for y in yStart..<yEnd {
            let rowOffset = y * depthWidth
            for x in xStart..<xEnd {
                centralSamples.append(disparityValues[rowOffset + x])
            }
        }
        centralSamples.sort()
        // 主被写体前面 (手前=0.0(黒), 奥=1.0(白) 基準: 30%パーセンタイル値。手前寄りピクセル)
        let subjectDisp: Float
        if !centralSamples.isEmpty {
            let p30Idx = min(centralSamples.count - 1, Int(Float(centralSamples.count - 1) * 0.30))
            subjectDisp = max(0.05, min(0.80, centralSamples[p30Idx]))
        } else {
            subjectDisp = 0.30
        }

        self.statistics = DepthSceneStatistics(
            zNear: zNear,
            zFar: zFar,
            zSubjectFront: zSubjectFront,
            subjectDisparity: subjectDisp,
            imageAspect: aspect,
            imageWidth: imgW,
            imageHeight: imgH
        )

        let halfW = 0.5 * zSubjectFront
        let halfH = halfW / max(0.1, aspect)
        self.boundingBox = MetalBoundingBox(
            minPoint: SIMD3<Float>(-halfW, -halfH, zNear),
            maxPoint: SIMD3<Float>(+halfW, +halfH, zFar)
        )

        // 4. PDF第6章準拠: 2層LDI (前景RGBA + クリーンプレート背景) の自動生成
        buildTwoLayerLDI(
            colorBytes: rgbaBytes,
            imgW: imgW,
            imgH: imgH,
            disparityValues: disparityValues,
            depthWidth: depthWidth,
            depthHeight: depthHeight,
            subjectDisp: subjectDisp
        )
    }

    // MARK: - 2-Layer LDI Separation & Push-Pull Inpainting (PDF Chapter 6)

    private func buildTwoLayerLDI(
        colorBytes: [UInt8],
        imgW: Int,
        imgH: Int,
        disparityValues: [Float],
        depthWidth: Int,
        depthHeight: Int,
        subjectDisp: Float
    ) {
        let depthCount = depthWidth * depthHeight
        guard depthCount > 0, imgW > 0, imgH > 0 else { return }

        // 1. 前景・背景セグメンテーション（調査報告書第4章準拠: フェザーリング付き連続アルファマスク）
        // 手前=0.0(黒), 奥=1.0(白) 基準。主被写体深度 subjectDisp より手前側を前景とする
        let splitThresh = min(0.65, max(0.20, subjectDisp + 0.16))
        let transitionWidth: Float = 0.035 // 深度のソフト遷移幅
        var fgMask = [Float](repeating: 0.0, count: depthCount)
        for i in 0..<depthCount {
            let d = disparityValues[i]
            if d <= splitThresh - transitionWidth {
                fgMask[i] = 1.0
            } else if d >= splitThresh + transitionWidth {
                fgMask[i] = 0.0
            } else {
                // smoothstep で境界を滑らかにフェザーリング
                let t = (d - (splitThresh - transitionWidth)) / (2.0 * transitionWidth)
                let s = t * t * (3.0 - 2.0 * t)
                fgMask[i] = 1.0 - s
            }
        }

        // 2. 穴マスク（背景インペイント用）: 前景境界の外側へダイレーション (半径6px)
        // 調査報告書第4章4.2節準拠: 前景の半透明画素(α > 0.05)を含めて完全に切除し、
        // 前景の毛先や服の輪郭色が背景クリーンプレートに漏れ込む残留ハローを根本根絶
        var holeMask = [UInt8](repeating: 0, count: depthCount)
        let radius = 6
        for y in 0..<depthHeight {
            let yMin = max(0, y - radius)
            let yMax = min(depthHeight - 1, y + radius)
            for x in 0..<depthWidth {
                if fgMask[y * depthWidth + x] > 0.05 {
                    for dy in yMin...yMax {
                        for dx in max(0, x - radius)...min(depthWidth - 1, x + radius) {
                            holeMask[dy * depthWidth + dx] = 1
                        }
                    }
                }
            }
        }

        // 3. 背景深度マップの Push-Pull インペイント
        let bgDepths = Self.inpaintDepthPushPull(
            depths: disparityValues,
            width: depthWidth,
            height: depthHeight,
            holeMask: holeMask
        )
        let bgDDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r32Float,
            width: depthWidth,
            height: depthHeight,
            mipmapped: false
        )
        bgDDesc.usage = [.shaderRead]
        bgDDesc.storageMode = .shared
        if let bgDTex = device.makeTexture(descriptor: bgDDesc) {
            bgDepths.withUnsafeBytes { rawPtr in
                if let base = rawPtr.baseAddress {
                    bgDTex.replace(
                        region: MTLRegionMake2D(0, 0, depthWidth, depthHeight),
                        mipmapLevel: 0,
                        withBytes: base,
                        bytesPerRow: depthWidth * MemoryLayout<Float>.stride
                    )
                }
            }
            self.backgroundDepthTexture = bgDTex
        }

        // 4. 前景深度マップの外挿生成 (調査報告書第4章4.2節準拠: Nearest Surface Depth Extrapolation)
        // 前景領域(fgMask > 0.1)の深度値を背景方向(外側)へ2パス走査で伝播。
        // 前景レイヤーの境界付近サンプリング時に背景の奥の深度値が混入するのを防ぎ、浮遊ピクセルを根絶。
        var fgDepths = disparityValues
        var fgDist = [Float](repeating: 1e9, count: depthCount)
        for i in 0..<depthCount {
            if fgMask[i] > 0.1 {
                fgDist[i] = 0.0
            }
        }
        // 前進走査 (左上 -> 右下)
        for y in 0..<depthHeight {
            for x in 0..<depthWidth {
                let idx = y * depthWidth + x
                if x > 0 {
                    let leftIdx = idx - 1
                    if fgDist[leftIdx] + 1.0 < fgDist[idx] {
                        fgDist[idx] = fgDist[leftIdx] + 1.0
                        fgDepths[idx] = fgDepths[leftIdx]
                    }
                }
                if y > 0 {
                    let topIdx = idx - depthWidth
                    if fgDist[topIdx] + 1.0 < fgDist[idx] {
                        fgDist[idx] = fgDist[topIdx] + 1.0
                        fgDepths[idx] = fgDepths[topIdx]
                    }
                }
            }
        }
        // 後退走査 (右下 -> 左上)
        for y in (0..<depthHeight).reversed() {
            for x in (0..<depthWidth).reversed() {
                let idx = y * depthWidth + x
                if x < depthWidth - 1 {
                    let rightIdx = idx + 1
                    if fgDist[rightIdx] + 1.0 < fgDist[idx] {
                        fgDist[idx] = fgDist[rightIdx] + 1.0
                        fgDepths[idx] = fgDepths[rightIdx]
                    }
                }
                if y < depthHeight - 1 {
                    let bottomIdx = idx + depthWidth
                    if fgDist[bottomIdx] + 1.0 < fgDist[idx] {
                        fgDist[idx] = fgDist[bottomIdx] + 1.0
                        fgDepths[idx] = fgDepths[bottomIdx]
                    }
                }
            }
        }

        let fgDDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r32Float,
            width: depthWidth,
            height: depthHeight,
            mipmapped: false
        )
        fgDDesc.usage = [.shaderRead]
        fgDDesc.storageMode = .shared
        if let fgDTex = device.makeTexture(descriptor: fgDDesc) {
            fgDepths.withUnsafeBytes { rawPtr in
                if let base = rawPtr.baseAddress {
                    fgDTex.replace(
                        region: MTLRegionMake2D(0, 0, depthWidth, depthHeight),
                        mipmapLevel: 0,
                        withBytes: base,
                        bytesPerRow: depthWidth * MemoryLayout<Float>.stride
                    )
                }
            }
            self.foregroundDepthTexture = fgDTex
        }

        // 5. 元画像解像度での穴マスク (imgHoleMask) とアルファマップ (imgAlpha) の生成
        var imgHoleMask = [UInt8](repeating: 0, count: imgW * imgH)
        var imgAlpha = [Float](repeating: 0.0, count: imgW * imgH)

        for iy in 0..<imgH {
            let sy = Float(iy) * Float(depthHeight) / Float(imgH)
            let y0 = min(depthHeight - 1, max(0, Int(sy)))
            let y1 = min(depthHeight - 1, y0 + 1)
            let fy = sy - Float(y0)

            for ix in 0..<imgW {
                let sx = Float(ix) * Float(depthWidth) / Float(imgW)
                let x0 = min(depthWidth - 1, max(0, Int(sx)))
                let x1 = min(depthWidth - 1, x0 + 1)
                let fx = sx - Float(x0)

                let h00 = Float(holeMask[y0 * depthWidth + x0])
                let h10 = Float(holeMask[y0 * depthWidth + x1])
                let h01 = Float(holeMask[y1 * depthWidth + x0])
                let h11 = Float(holeMask[y1 * depthWidth + x1])
                let hInterp = (1 - fy) * ((1 - fx) * h00 + fx * h10) + fy * ((1 - fx) * h01 + fx * h11)
                if hInterp > 0.15 {
                    imgHoleMask[iy * imgW + ix] = 1
                }

                let m00 = fgMask[y0 * depthWidth + x0]
                let m10 = fgMask[y0 * depthWidth + x1]
                let m01 = fgMask[y1 * depthWidth + x0]
                let m11 = fgMask[y1 * depthWidth + x1]
                let mInterp = (1 - fy) * ((1 - fx) * m00 + fx * m10) + fy * ((1 - fx) * m01 + fx * m11)
                imgAlpha[iy * imgW + ix] = mInterp
            }
        }

        // 6. 前景RGBAテクスチャ (Premultiplied Alpha) の生成
        var fgBytes = [UInt8](repeating: 0, count: imgW * imgH * 4)
        for i in 0..<(imgW * imgH) {
            let a = imgAlpha[i]
            if a > 0.01 {
                let r = Float(colorBytes[i * 4 + 0]) * a
                let g = Float(colorBytes[i * 4 + 1]) * a
                let b = Float(colorBytes[i * 4 + 2]) * a
                fgBytes[i * 4 + 0] = UInt8(clamping: Int(r.rounded()))
                fgBytes[i * 4 + 1] = UInt8(clamping: Int(g.rounded()))
                fgBytes[i * 4 + 2] = UInt8(clamping: Int(b.rounded()))
                fgBytes[i * 4 + 3] = UInt8(clamping: Int((a * 255.0).rounded()))
            }
        }
        let fgDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: imgW,
            height: imgH,
            mipmapped: false
        )
        fgDesc.usage = [.shaderRead]
        fgDesc.storageMode = .shared
        if let fgTex = device.makeTexture(descriptor: fgDesc) {
            fgTex.replace(
                region: MTLRegionMake2D(0, 0, imgW, imgH),
                mipmapLevel: 0,
                withBytes: fgBytes,
                bytesPerRow: imgW * 4
            )
            self.foregroundTexture = fgTex
        }

        // 7. 完全背景クリーンプレート (Push-Pull Inpainting) の生成
        let bgBytes = Self.inpaintColorPushPull(
            rgbaBytes: colorBytes,
            width: imgW,
            height: imgH,
            holeMask: imgHoleMask
        )
        let bgDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: imgW,
            height: imgH,
            mipmapped: false
        )
        bgDesc.usage = [.shaderRead]
        bgDesc.storageMode = .shared
        if let bgTex = device.makeTexture(descriptor: bgDesc) {
            bgTex.replace(
                region: MTLRegionMake2D(0, 0, imgW, imgH),
                mipmapLevel: 0,
                withBytes: bgBytes,
                bytesPerRow: imgW * 4
            )
            self.backgroundTexture = bgTex
        }
    }

    // MARK: - Push-Pull Inpainting Core Algorithms (Depth & Color)

    private struct DepthPixel {
        var d: Float = 0
        var w: Float = 0
    }

    private static func inpaintDepthPushPull(
        depths: [Float],
        width: Int,
        height: Int,
        holeMask: [UInt8]
    ) -> [Float] {
        var basePixels = [DepthPixel](repeating: DepthPixel(), count: width * height)
        var sumD: Float = 0, sumW: Float = 0
        for i in 0..<(width * height) {
            let isHole = (holeMask[i] != 0)
            let w: Float = isHole ? 0.0 : 1.0
            let d = depths[i]
            basePixels[i] = DepthPixel(d: d, w: w)
            if !isHole {
                sumD += d
                sumW += 1.0
            }
        }
        let fallbackD = sumW > 0 ? (sumD / sumW) : 0.8

        var pyramid: [[DepthPixel]] = [basePixels]
        var pyramidW: [Int] = [width]
        var pyramidH: [Int] = [height]
        var curW = width
        var curH = height
        var curPix = basePixels

        for _ in 0..<6 {
            let nW = max(1, curW / 2)
            let nH = max(1, curH / 2)
            if nW < 2 && nH < 2 { break }

            var nextPix = [DepthPixel](repeating: DepthPixel(), count: nW * nH)
            for ny in 0..<nH {
                let sy0 = ny * 2
                let sy1 = min(curH - 1, sy0 + 1)
                for nx in 0..<nW {
                    let sx0 = nx * 2
                    let sx1 = min(curW - 1, sx0 + 1)

                    let p00 = curPix[sy0 * curW + sx0]
                    let p10 = curPix[sy0 * curW + sx1]
                    let p01 = curPix[sy1 * curW + sx0]
                    let p11 = curPix[sy1 * curW + sx1]

                    let wSum = p00.w + p10.w + p01.w + p11.w
                    if wSum > 1e-4 {
                        let dAvg = (p00.d * p00.w + p10.d * p10.w + p01.d * p01.w + p11.d * p11.w) / wSum
                        nextPix[ny * nW + nx] = DepthPixel(d: dAvg, w: min(1.0, wSum))
                    }
                }
            }
            pyramid.append(nextPix)
            pyramidW.append(nW)
            pyramidH.append(nH)
            curW = nW
            curH = nH
            curPix = nextPix
        }

        var topPix = pyramid.last!
        for i in 0..<topPix.count {
            if topPix[i].w < 0.01 {
                topPix[i] = DepthPixel(d: fallbackD, w: 1.0)
            }
        }
        pyramid[pyramid.count - 1] = topPix

        var filled = pyramid.last!
        var filledW = pyramidW.last!
        var filledH = pyramidH.last!

        for level in stride(from: pyramid.count - 2, through: 0, by: -1) {
            let targetW = pyramidW[level]
            let targetH = pyramidH[level]
            var targetPix = pyramid[level]

            for ty in 0..<targetH {
                let sy = Float(ty) * Float(filledH) / Float(targetH)
                let y0 = min(filledH - 1, max(0, Int(sy)))
                let y1 = min(filledH - 1, y0 + 1)
                let fy = sy - Float(y0)

                for tx in 0..<targetW {
                    let tidx = ty * targetW + tx
                    let tw = targetPix[tidx].w
                    if tw >= 0.999 { continue }

                    let sx = Float(tx) * Float(filledW) / Float(targetW)
                    let x0 = min(filledW - 1, max(0, Int(sx)))
                    let x1 = min(filledW - 1, x0 + 1)
                    let fx = sx - Float(x0)

                    let p00 = filled[y0 * filledW + x0]
                    let p10 = filled[y0 * filledW + x1]
                    let p01 = filled[y1 * filledW + x0]
                    let p11 = filled[y1 * filledW + x1]

                    let upD = (1 - fy) * ((1 - fx) * p00.d + fx * p10.d) + fy * ((1 - fx) * p01.d + fx * p11.d)
                    targetPix[tidx].d = targetPix[tidx].d * tw + upD * (1.0 - tw)
                    targetPix[tidx].w = 1.0
                }
            }
            filled = targetPix
            filledW = targetW
            filledH = targetH
        }

        var result = [Float](repeating: 0.0, count: width * height)
        for i in 0..<(width * height) {
            result[i] = filled[i].d
        }
        return result
    }

    private struct ColorPixel {
        var r: Float = 0
        var g: Float = 0
        var b: Float = 0
        var w: Float = 0
    }

    private static func inpaintColorPushPull(
        rgbaBytes: [UInt8],
        width: Int,
        height: Int,
        holeMask: [UInt8]
    ) -> [UInt8] {
        let maxDim = max(width, height)
        let scale: Float = maxDim > 768 ? (768.0 / Float(maxDim)) : 1.0
        let workW = max(32, Int(Float(width) * scale))
        let workH = max(32, Int(Float(height) * scale))

        var basePixels = [ColorPixel](repeating: ColorPixel(), count: workW * workH)
        var sumR: Float = 0, sumG: Float = 0, sumB: Float = 0, sumW: Float = 0

        for wy in 0..<workH {
            let sy = min(height - 1, Int(Float(wy) / scale))
            for wx in 0..<workW {
                let sx = min(width - 1, Int(Float(wx) / scale))
                let sIdx = sy * width + sx
                let isHole = (holeMask[sIdx] != 0)
                let wVal: Float = isHole ? 0.0 : 1.0

                let r = Float(rgbaBytes[sIdx * 4 + 0]) / 255.0
                let g = Float(rgbaBytes[sIdx * 4 + 1]) / 255.0
                let b = Float(rgbaBytes[sIdx * 4 + 2]) / 255.0

                basePixels[wy * workW + wx] = ColorPixel(r: r, g: g, b: b, w: wVal)
                if !isHole {
                    sumR += r
                    sumG += g
                    sumB += b
                    sumW += 1.0
                }
            }
        }
        let fallbackR = sumW > 0 ? (sumR / sumW) : 0.5
        let fallbackG = sumW > 0 ? (sumG / sumW) : 0.5
        let fallbackB = sumW > 0 ? (sumB / sumW) : 0.5

        var pyramid: [[ColorPixel]] = [basePixels]
        var pyramidW: [Int] = [workW]
        var pyramidH: [Int] = [workH]
        var curW = workW
        var curH = workH
        var curPix = basePixels

        for _ in 0..<6 {
            let nW = max(1, curW / 2)
            let nH = max(1, curH / 2)
            if nW < 2 && nH < 2 { break }

            var nextPix = [ColorPixel](repeating: ColorPixel(), count: nW * nH)
            for ny in 0..<nH {
                let sy0 = ny * 2
                let sy1 = min(curH - 1, sy0 + 1)
                for nx in 0..<nW {
                    let sx0 = nx * 2
                    let sx1 = min(curW - 1, sx0 + 1)

                    let p00 = curPix[sy0 * curW + sx0]
                    let p10 = curPix[sy0 * curW + sx1]
                    let p01 = curPix[sy1 * curW + sx0]
                    let p11 = curPix[sy1 * curW + sx1]

                    let wSum = p00.w + p10.w + p01.w + p11.w
                    if wSum > 1e-4 {
                        let rAvg = (p00.r * p00.w + p10.r * p10.w + p01.r * p01.w + p11.r * p11.w) / wSum
                        let gAvg = (p00.g * p00.w + p10.g * p10.w + p01.g * p01.w + p11.g * p11.w) / wSum
                        let bAvg = (p00.b * p00.w + p10.b * p10.w + p01.b * p01.w + p11.b * p11.w) / wSum
                        nextPix[ny * nW + nx] = ColorPixel(r: rAvg, g: gAvg, b: bAvg, w: min(1.0, wSum))
                    }
                }
            }
            pyramid.append(nextPix)
            pyramidW.append(nW)
            pyramidH.append(nH)
            curW = nW
            curH = nH
            curPix = nextPix
        }

        var topPix = pyramid.last!
        for i in 0..<topPix.count {
            if topPix[i].w < 0.01 {
                topPix[i] = ColorPixel(r: fallbackR, g: fallbackG, b: fallbackB, w: 1.0)
            }
        }
        pyramid[pyramid.count - 1] = topPix

        var filled = pyramid.last!
        var filledW = pyramidW.last!
        var filledH = pyramidH.last!

        for level in stride(from: pyramid.count - 2, through: 0, by: -1) {
            let targetW = pyramidW[level]
            let targetH = pyramidH[level]
            var targetPix = pyramid[level]

            for ty in 0..<targetH {
                let sy = Float(ty) * Float(filledH) / Float(targetH)
                let y0 = min(filledH - 1, max(0, Int(sy)))
                let y1 = min(filledH - 1, y0 + 1)
                let fy = sy - Float(y0)

                for tx in 0..<targetW {
                    let tidx = ty * targetW + tx
                    let tw = targetPix[tidx].w
                    if tw >= 0.999 { continue }

                    let sx = Float(tx) * Float(filledW) / Float(targetW)
                    let x0 = min(filledW - 1, max(0, Int(sx)))
                    let x1 = min(filledW - 1, x0 + 1)
                    let fx = sx - Float(x0)

                    let p00 = filled[y0 * filledW + x0]
                    let p10 = filled[y0 * filledW + x1]
                    let p01 = filled[y1 * filledW + x0]
                    let p11 = filled[y1 * filledW + x1]

                    let upR = (1 - fy) * ((1 - fx) * p00.r + fx * p10.r) + fy * ((1 - fx) * p01.r + fx * p11.r)
                    let upG = (1 - fy) * ((1 - fx) * p00.g + fx * p10.g) + fy * ((1 - fx) * p01.g + fx * p11.g)
                    let upB = (1 - fy) * ((1 - fx) * p00.b + fx * p10.b) + fy * ((1 - fx) * p01.b + fx * p11.b)

                    targetPix[tidx].r = targetPix[tidx].r * tw + upR * (1.0 - tw)
                    targetPix[tidx].g = targetPix[tidx].g * tw + upG * (1.0 - tw)
                    targetPix[tidx].b = targetPix[tidx].b * tw + upB * (1.0 - tw)
                    targetPix[tidx].w = 1.0
                }
            }
            filled = targetPix
            filledW = targetW
            filledH = targetH
        }

        // 元解像度の穴領域にバイリニア補間で充填 (Nearestモザイクを完全根絶)
        var outBytes = rgbaBytes
        for iy in 0..<height {
            let fy = Float(iy) * scale
            let y0 = min(workH - 1, max(0, Int(fy)))
            let y1 = min(workH - 1, y0 + 1)
            let dy = fy - Float(y0)

            for ix in 0..<width {
                let idx = iy * width + ix
                if holeMask[idx] != 0 {
                    let fx = Float(ix) * scale
                    let x0 = min(workW - 1, max(0, Int(fx)))
                    let x1 = min(workW - 1, x0 + 1)
                    let dx = fx - Float(x0)

                    let c00 = filled[y0 * workW + x0]
                    let c10 = filled[y0 * workW + x1]
                    let c01 = filled[y1 * workW + x0]
                    let c11 = filled[y1 * workW + x1]

                    let r = (1 - dy) * ((1 - dx) * c00.r + dx * c10.r) + dy * ((1 - dx) * c01.r + dx * c11.r)
                    let g = (1 - dy) * ((1 - dx) * c00.g + dx * c10.g) + dy * ((1 - dx) * c01.g + dx * c11.g)
                    let b = (1 - dy) * ((1 - dx) * c00.b + dx * c10.b) + dy * ((1 - dx) * c01.b + dx * c11.b)

                    outBytes[idx * 4 + 0] = UInt8(clamping: Int((r * 255.0).rounded()))
                    outBytes[idx * 4 + 1] = UInt8(clamping: Int((g * 255.0).rounded()))
                    outBytes[idx * 4 + 2] = UInt8(clamping: Int((b * 255.0).rounded()))
                    outBytes[idx * 4 + 3] = 255
                }
            }
        }
        return outBytes
    }

    public enum StereoEyeMode: Sendable {
        case center2D
        case leftEye
        case rightEye
        case sideBySide
    }

    public func render(
        viewports: [SplatRenderer.ViewportDescriptor],
        colorTexture targetColorTexture: MTLTexture,
        depthTexture targetDepthTexture: MTLTexture?,
        depthParams: DepthParameters,
        lighting: SplatRenderer.LightingParameters?,
        portraitDepthMode: Bool = false,
        stereoBase: Float = 12.0,
        stereoWindow: Float = -24.0,
        swapEyes: Bool = false,
        stereoEyeMode: StereoEyeMode = .center2D,
        cameraMotionX: Float = 0.0,
        cameraMotionY: Float = 0.0,
        cameraZoom: Float = 1.0,
        cameraPanX: Float = 0.0,
        cameraPanY: Float = 0.0,
        cameraRoll: Float = 0.0,
        to commandBuffer: MTLCommandBuffer
    ) -> Bool {
        guard let colorTexture,
              let depthTexture,
              let opaquePipelineState,
              let depthStencilState else {
            return false
        }

        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture = targetColorTexture
        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].storeAction = .store
        rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        if let targetDepthTexture {
            rpd.depthAttachment.texture = targetDepthTexture
            rpd.depthAttachment.loadAction = .clear
            rpd.depthAttachment.storeAction = .store
            rpd.depthAttachment.clearDepth = 1.0
        }

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) else {
            return false
        }
        encoder.label = "DepthMaker Direct DIBR Pass"
        encoder.setDepthStencilState(depthStencilState)
        encoder.setCullMode(.none)

        // DepthMakerMac (depthto3d.js) 完全一致のパラメータ計算:
        // ・divd = parseInt(stereoBase / 2.0)
        // ・fcus = stereoWindow / 255.0 (初期値 0.0 で手前=0.0(黒)がゼロ視差面に完全接地)
        // ・leftEye / 左画面 = -divd, rightEye / 右画面 = +divd
        let divd = (max(0.0, stereoBase) / 2.0) * max(0.1, depthParams.depthScale)
        let fcus = stereoWindow / 255.0

        let swapSign: Float = swapEyes ? -1.0 : 1.0

        // 2層LDIの適用判定: 輪郭保護ON かつ Mode 1 (2層LDI補完) かつ 2層テクスチャ生成済み
        let useTwoLayerLDI = depthParams.enableEdgeProtection && (depthParams.edgeProtectionMode == 1) && hasTwoLayerLDI

        for (vpIndex, vpDesc) in viewports.enumerated() {
            encoder.setViewport(vpDesc.viewport)

            let vpW = max(1.0, Float(vpDesc.viewport.width))
            let vpH = max(1.0, Float(vpDesc.viewport.height))
            let vpAspect = vpW / vpH
            let imgAspect = statistics?.imageAspect ?? (Float(colorTexture.width) / Float(max(1, colorTexture.height)))

            // ビューポート種別に応じた視差係数 (coff) の設定:
            // DepthMakerMac (depthto3d.js: var swap = true) と 100% 同一の符号規約:
            // ・左目 (colorL / 左画面 render0): +divd * swapSign
            // ・右目 (colorR / 右画面 render):  -divd * swapSign
            // ・2D (正面): 0.0
            let effectiveCoff: Float
            switch stereoEyeMode {
            case .center2D:
                effectiveCoff = 0.0
            case .leftEye:
                effectiveCoff = +divd * swapSign
            case .rightEye:
                effectiveCoff = -divd * swapSign
            case .sideBySide:
                effectiveCoff = (vpIndex == 0) ? (+divd * swapSign) : (-divd * swapSign)
            }

            var baseUniforms = ShaderUniforms(
                coff: effectiveCoff,
                fcus: fcus,
                gamma: depthParams.gamma,
                contrast: depthParams.contrast,
                invertDepth: depthParams.invertDepth ? 1 : 0,
                edgeProtectionMode: UInt32(depthParams.edgeProtectionMode),
                visualizationMode: UInt32(depthParams.visualizationMode),
                edgeSoftness: depthParams.edgeSoftness,
                portraitDepthMode: portraitDepthMode ? 1 : 0,
                camMotionX: cameraMotionX,
                camMotionY: cameraMotionY,
                camZoom: cameraZoom,
                camPanX: cameraPanX,
                camPanY: cameraPanY,
                camRoll: cameraRoll,
                vpAspect: vpAspect,
                imgAspect: imgAspect,
                enableEdgeProtection: depthParams.enableEdgeProtection ? 1 : 0,
                layerPass: 0,
                pad2: 0
            )

            if useTwoLayerLDI,
               let bgTex = backgroundTexture,
               let bgDepth = backgroundDepthTexture,
               let fgTex = foregroundTexture,
               let fgDepth = foregroundDepthTexture,
               let alphaPipeline = alphaBlendPipelineState {
                // --- PDF第6章準拠: 真の2層LDIパイプライン ---
                // パス 1: クリーンプレート背景描画 (奥の視差でワーピング。人物テクスチャは存在しないためスダレはゼロ)
                encoder.setRenderPipelineState(opaquePipelineState)
                encoder.setFragmentTexture(bgTex, index: 0)
                encoder.setFragmentTexture(bgDepth, index: 1)
                baseUniforms.layerPass = 0
                encoder.setFragmentBytes(&baseUniforms, length: MemoryLayout<ShaderUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)

                // パス 2: 前景RGBAレイヤー描画 (手前の視差でワーピング + Premultiplied Alpha合成)
                encoder.setRenderPipelineState(alphaPipeline)
                encoder.setFragmentTexture(fgTex, index: 0)
                encoder.setFragmentTexture(fgDepth, index: 1)
                baseUniforms.layerPass = 1
                encoder.setFragmentBytes(&baseUniforms, length: MemoryLayout<ShaderUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
            } else {
                // --- 通常 / 単層パイプライン (ソフト連続 / 境界ブラー / 保護OFF) ---
                encoder.setRenderPipelineState(opaquePipelineState)
                encoder.setFragmentTexture(colorTexture, index: 0)
                encoder.setFragmentTexture(depthTexture, index: 1)
                baseUniforms.layerPass = 0
                encoder.setFragmentBytes(&baseUniforms, length: MemoryLayout<ShaderUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
            }
        }

        encoder.endEncoding()
        return true
    }

    // MARK: - Embedded Metal Shader Source

    private static let metalShaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct DepthShaderUniforms {
        float coff;
        float fcus;
        float gamma;
        float contrast;
        uint invertDepth;
        uint edgeProtectionMode;
        uint visualizationMode;
        float edgeSoftness;
        uint portraitDepthMode;
        float camMotionX;
        float camMotionY;
        float camZoom;
        float camPanX;
        float camPanY;
        float camRoll;
        float vpAspect;
        float imgAspect;
        uint enableEdgeProtection;
        uint layerPass;
        float pad2;
    };

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    // Google Turbo カラーマップ近似関数 (デプスマップ可視化用)
    static inline float3 turboColormap(float x) {
        float t = clamp(x, 0.0f, 1.0f);
        const float4 kRedVec4 = float4(0.13572138f, 4.61539260f, -42.66032258f, 132.13108234f);
        const float4 kGreenVec4 = float4(0.09140261f, 2.19418839f, 4.84296658f, -14.18503333f);
        const float4 kBlueVec4 = float4(0.10667330f, 12.64194608f, -60.58204836f, 110.36276771f);
        const float2 kRedVec2 = float2(-152.94239396f, 59.28637943f);
        const float2 kGreenVec2 = float2(4.27729857f, 2.82956604f);
        const float2 kBlueVec2 = float2(-89.90310912f, 27.34824973f);

        float4 v4 = float4(1.0f, t, t * t, t * t * t);
        float2 v2 = v4.zw * v4.z;
        return clamp(float3(
            dot(v4, kRedVec4) + dot(v2, kRedVec2),
            dot(v4, kGreenVec4) + dot(v2, kGreenVec2),
            dot(v4, kBlueVec4) + dot(v2, kBlueVec2)
        ), 0.0f, 1.0f);
    }

    // 深度値の正規化 (0.0=最前面/手前, 1.0=最奥/無限遠)
    static inline float getNormDepth(float rawD, float vers) {
        return (1.0f - vers) * rawD + vers * (1.0f - rawD);
    }

    // 前バージョン（クラシック）: 単純20ステップ・レイマーチング (保護なし)
    static inline float2 depthMakerTexArrClassic(
        float2 uv,
        float coff,
        float fcus,
        float vers,
        texture2d<float, access::sample> depthTex,
        sampler s
    ) {
        if (abs(coff) < 0.0001f) {
            return uv;
        }
        float sn = sign(coff);
        float d1 = 0.0f;
        float d3 = fcus * 0.001f * coff;
        float xtmp = 0.0f;
        float xin = uv.x - d3;
        for (float i = 0.0f; i < 20.0f; i += 1.0f) {
            float rawD = depthTex.sample(s, float2(clamp(xin, 0.0f, 1.0f), uv.y)).r;
            d1 = ((1.0f - vers) * rawD + vers * (1.0f - rawD)) * 0.001f * coff;
            xtmp = max(0.0f, sn * (uv.x - (xin - d1 + d3)));
            xin = xin + sign(xtmp) * (0.001f * coff) / 20.0f;
        }
        xtmp = uv.x + d1 - d3;
        return float2(clamp(xtmp, 0.0f, 1.0f), uv.y);
    }

    // オクルージョン境界・ディソクルージョン保護付き高密度 DIBR レイマーチング
    // クラシック漸化式と100%完全一致の幾何計算を維持しつつ、
    // 滑らかなバイリニアサンプリングでモアレ・等高線段差を根絶
    static inline float2 depthMakerTexArrGuarded(
        float2 uv,
        float coff,
        float fcus,
        float vers,
        float zoom,
        texture2d<float, access::sample> depthTex,
        sampler s
    ) {
        if (abs(coff) < 0.0001f) {
            return uv;
        }
        float sn = sign(coff);
        float d1 = 0.0f;
        float d3 = fcus * 0.001f * coff;
        float xtmp = 0.0f;

        // ズーム倍率に合わせて 32〜48 ステップで滑らかに探索
        int numSteps = clamp(int(32.0f + zoom * 1.5f), 32, 48);
        float fNumSteps = float(numSteps);
        float step = (0.001f * coff) / fNumSteps;
        float xin = uv.x - d3;

        for (int i = 0; i < 48; i++) {
            if (i >= numSteps) break;
            // 滑らかなバイリニアサンプリングでモアレ・等高線段差を根絶
            float rawD = depthTex.sample(s, float2(clamp(xin, 0.0f, 1.0f), uv.y)).r;
            d1 = getNormDepth(rawD, vers) * 0.001f * coff;
            xtmp = max(0.0f, sn * (uv.x - (xin - d1 + d3)));
            xin = xin + sign(xtmp) * step;
        }
        xtmp = uv.x + d1 - d3;
        return float2(clamp(xtmp, 0.0f, 1.0f), uv.y);
    }

    vertex VertexOut depthMeshVertex(
        uint vid [[vertex_id]]
    ) {
        // スクリーン全体を覆うクワッド (6頂点、2三角形)
        float2 positions[6] = {
            float2(-1.0f, -1.0f),
            float2( 1.0f, -1.0f),
            float2(-1.0f,  1.0f),
            float2(-1.0f,  1.0f),
            float2( 1.0f, -1.0f),
            float2( 1.0f,  1.0f)
        };
        float2 uvs[6] = {
            float2(0.0f, 1.0f),
            float2(1.0f, 1.0f),
            float2(0.0f, 0.0f),
            float2(0.0f, 0.0f),
            float2(1.0f, 1.0f),
            float2(1.0f, 0.0f)
        };
        VertexOut out;
        out.position = float4(positions[vid], 0.0f, 1.0f);
        out.uv = uvs[vid];
        return out;
    }

    fragment float4 depthMeshFragment(
        VertexOut in [[stage_in]],
        texture2d<float, access::sample> colorTex [[texture(0)]],
        texture2d<float, access::sample> depthTex [[texture(1)]],
        constant DepthShaderUniforms &u [[buffer(0)]]
    ) {
        constexpr sampler colorSampler(coord::normalized, address::clamp_to_edge, filter::linear);

        float2 uv = in.uv;

        // 1. ビューポート内での元画像アスペクト比フィッティング (Aspect Fit / Contain)
        // 元画像全体が100%視野内に収まり、歪みなく上下または左右に余白（黒帯）を配置
        float2 uvFit = uv - float2(0.5f, 0.5f);
        if (u.vpAspect > u.imgAspect) {
            // ビューポートの方が横長: 上下ピッタリ、左右に余白
            uvFit.x *= (u.vpAspect / u.imgAspect);
        } else {
            // ビューポートの方が縦長: 左右ピッタリ、上下に余白
            uvFit.y *= (u.imgAspect / u.vpAspect);
        }

        // 2. ズーム・パン・ロール幾何変換
        if (abs(u.camRoll) > 0.0001f) {
            float c = cos(u.camRoll);
            float s = sin(u.camRoll);
            uvFit = float2(
                uvFit.x * c - uvFit.y * s,
                uvFit.x * s + uvFit.y * c
            );
        }
        float zoom = max(0.05f, u.camZoom);
        uvFit = uvFit / zoom;
        uvFit.x -= u.camPanX;
        uvFit.y += u.camPanY;
        float2 transformedUV = uvFit + float2(0.5f, 0.5f);

        // 画像枠外（レターボックス／ピラーボックス余白）は完全な黒背景
        if (transformedUV.x < 0.0f || transformedUV.x > 1.0f || transformedUV.y < 0.0f || transformedUV.y > 1.0f) {
            return float4(0.0f, 0.0f, 0.0f, 1.0f);
        }

        // 3. ポートレート写真 (HEIC hdis) 出力用グレースケール視差パス
        // Apple ポートレート規格 (手前=1.0/白, 奥=0.0/黒) に変換して出力
        if (u.portraitDepthMode != 0) {
            float rawDepth = depthTex.sample(colorSampler, clamp(transformedUV, 0.0f, 1.0f)).r;
            float rawDisp = 1.0f - rawDepth;
            return float4(rawDisp, rawDisp, rawDisp, 1.0f);
        }

        // 4. デプスマップ可視化モード (1: Turbo カラーマップ, 2: グレースケール深度)
        if (u.visualizationMode == 1) {
            float rawDepth = depthTex.sample(colorSampler, clamp(transformedUV, 0.0f, 1.0f)).r;
            float disp = (u.invertDepth != 0) ? rawDepth : (1.0f - rawDepth);
            float3 turbo = turboColormap(disp);
            return float4(turbo, 1.0f);
        } else if (u.visualizationMode == 2) {
            float rawDepth = depthTex.sample(colorSampler, clamp(transformedUV, 0.0f, 1.0f)).r;
            float d = (u.invertDepth != 0) ? (1.0f - rawDepth) : rawDepth;
            return float4(d, d, d, 1.0f);
        }

        // 5. DIBR レイトレーシング + カメラ水平/垂直モーション合成:
        float vers = float(u.invertDepth);
        float totalCoff = u.coff + u.camMotionX;
        float2 sampleUV;

        if (u.enableEdgeProtection != 0) {
            // 新バージョン (ON): ズーム連動高密度レイマーチング (48〜72ステップ)
            sampleUV = depthMakerTexArrGuarded(
                transformedUV,
                totalCoff,
                u.fcus,
                vers,
                u.camZoom,
                depthTex,
                colorSampler
            );
        } else {
            // 前バージョン (OFF): クラシック単純探索 (保護なし)
            sampleUV = depthMakerTexArrClassic(
                transformedUV,
                totalCoff,
                u.fcus,
                vers,
                depthTex,
                colorSampler
            );
        }

        // 垂直スイング・チルト（Y軸視差）
        if (abs(u.camMotionY) > 0.0001f) {
            float rawD = depthTex.sample(colorSampler, clamp(sampleUV, 0.0f, 1.0f)).r;
            float normD = getNormDepth(rawD, vers);
            float yDisparity = (normD - u.fcus) * 0.001f * u.camMotionY;
            sampleUV.y -= yDisparity;
        }

        // 枠外クリップ
        if (sampleUV.x < 0.0f || sampleUV.x > 1.0f || sampleUV.y < 0.0f || sampleUV.y > 1.0f) {
            return float4(0.0f, 0.0f, 0.0f, 0.0f);
        }

        // 再投影一貫性チェック (Reprojection Consistency Check):
        // バックワード探索で得られた座標 sampleUV が本来投影されるべき画面位置 expectedScreenX を逆算
        // 画面位置 transformedUV.x と乖離している領域は、被写体が視差シフトして背後に開いた「真のディソクルージョンホール（穴）」
        float sampledRawD = depthTex.sample(colorSampler, sampleUV).r;
        float sampledNormD = getNormDepth(sampledRawD, vers);
        float expectedScreenX = sampleUV.x - (sampledNormD - u.fcus) * 0.001f * totalCoff;
        float occError = abs(expectedScreenX - transformedUV.x);
        bool isDisocclusion = (occError > 0.0035f);

        // 2層LDIの前景オーバーレイパス (layerPass == 1)
        // ディソクルージョンホール（開いた穴）には手前の被写体を絶対に上書き描画しない！
        if (u.layerPass == 1) {
            if (isDisocclusion) {
                discard_fragment();
            }
            float4 fgCol = colorTex.sample(colorSampler, sampleUV);
            if (fgCol.a < 0.005f) {
                discard_fragment();
            }
            return fgCol;
        }

        if (u.enableEdgeProtection != 0) {
            // 新バージョン (ON): 画面枠外の縦ストライプ完全根絶 & 左右端ソフトフェード & 各モードの保護
            if (sampleUV.x < 0.0f || sampleUV.x > 1.0f || sampleUV.y < 0.0f || sampleUV.y > 1.0f) {
                return float4(0.0f, 0.0f, 0.0f, 1.0f);
            }

            float edgeMargin = 0.004f;
            float leftDist = sampleUV.x;
            float rightDist = 1.0f - sampleUV.x;
            float edgeAlpha = clamp(min(leftDist, rightDist) / edgeMargin, 0.0f, 1.0f);

            float4 color = colorTex.sample(colorSampler, sampleUV);
            float2 texel = float2(1.0f / float(max(1u, depthTex.get_width())),
                                  1.0f / float(max(1u, depthTex.get_height())));

            // ディソクルージョンホール（開いた穴）における奥方向背景プロパゲーション:
            // 手前の被写体（黒い服）の引き伸ばしを防止し、奥側の本物の背景（木々・池）で穴を充填
            if (isDisocclusion) {
                float bgDir = (totalCoff > 0.0f) ? -1.0f : 1.0f;
                float offsetMultiplier = clamp(occError / 0.0035f, 1.0f, 4.0f);
                float2 bgUV = sampleUV + float2(bgDir * texel.x * (4.5f * offsetMultiplier), 0.0f);
                color = colorTex.sample(colorSampler, clamp(bgUV, 0.0f, 1.0f));
            }

            // 6. 輪郭オクルージョン保護モード別の精密フィルター処理
            if (u.edgeProtectionMode == 0) {
                // Mode 0: ソフト連続 (垂直チャタリング抑制 ＋ 水平ブレンド)
                float dUp   = getNormDepth(depthTex.sample(colorSampler, clamp(sampleUV - float2(0.0f, texel.y * 1.5f), 0.0f, 1.0f)).r, vers);
                float dDown = getNormDepth(depthTex.sample(colorSampler, clamp(sampleUV + float2(0.0f, texel.y * 1.5f), 0.0f, 1.0f)).r, vers);
                float dL    = getNormDepth(depthTex.sample(colorSampler, clamp(sampleUV - float2(texel.x * 2.0f, 0.0f), 0.0f, 1.0f)).r, vers);
                float dR    = getNormDepth(depthTex.sample(colorSampler, clamp(sampleUV + float2(texel.x * 2.0f, 0.0f), 0.0f, 1.0f)).r, vers);

                float vGrad = abs(dUp - dDown);
                float hGrad = abs(dR - dL);
                if (vGrad > 0.03f || hGrad > 0.04f) {
                    float4 cUp   = colorTex.sample(colorSampler, clamp(sampleUV - float2(0.0f, texel.y * 1.5f), 0.0f, 1.0f));
                    float4 cDown = colorTex.sample(colorSampler, clamp(sampleUV + float2(0.0f, texel.y * 1.5f), 0.0f, 1.0f));
                    float blendW = clamp(u.edgeSoftness, 0.1f, 1.0f) * 0.55f;
                    color = mix(color, 0.5f * (cUp + cDown), blendW);
                }
            } else if (u.edgeProtectionMode == 1) {
                // Mode 1: 2層LDI補完 (Layered Depth Image Inpainting エミュレーション: 2D背景サンプリング)
                float centerD = getNormDepth(depthTex.sample(colorSampler, sampleUV).r, vers);
                float dL = getNormDepth(depthTex.sample(colorSampler, clamp(sampleUV - float2(texel.x * 3.0f, 0.0f), 0.0f, 1.0f)).r, vers);
                float dR = getNormDepth(depthTex.sample(colorSampler, clamp(sampleUV + float2(texel.x * 3.0f, 0.0f), 0.0f, 1.0f)).r, vers);
                float maxD = max(dL, dR);
                float minD = min(dL, dR);
                if ((maxD - minD) > 0.06f && centerD < maxD - 0.02f) {
                    float dir = (dL > dR) ? -1.0f : 1.0f;
                    // 水平＋垂直の微小2Dオフセットでスダレ横線の複製を防止し、自然な背景色で穴を充填
                    float4 bgTap1 = colorTex.sample(colorSampler, clamp(sampleUV + float2(dir * texel.x * 3.0f, -texel.y * 1.0f), 0.0f, 1.0f));
                    float4 bgTap2 = colorTex.sample(colorSampler, clamp(sampleUV + float2(dir * texel.x * 5.5f,  0.0f),           0.0f, 1.0f));
                    float4 bgTap3 = colorTex.sample(colorSampler, clamp(sampleUV + float2(dir * texel.x * 8.0f,  texel.y * 1.0f), 0.0f, 1.0f));
                    float4 reconstructedBg = (bgTap1 * 0.35f + bgTap2 * 0.40f + bgTap3 * 0.25f);
                    float ldiWeight = smoothstep(0.06f, 0.22f, maxD - minD) * clamp(u.edgeSoftness, 0.2f, 1.0f);
                    color = mix(color, reconstructedBg, ldiWeight * 0.88f);
                }
            } else if (u.edgeProtectionMode == 2) {
                // Mode 2: 境界スマートブラー (広域 2D 十字バイラテラル・フィルタ: スダレ横線の完全平滑化)
                float centerD = getNormDepth(depthTex.sample(colorSampler, sampleUV).r, vers);
                float4 accumColor = color;
                float accumWeight = 1.0f;
                float radius = 1.0f + u.edgeSoftness * 4.5f;

                // 垂直方向 (Y軸) サンプリング: 水平スダレ縞の垂直チャタリングを集中的に平滑化 (9タップ)
                for (float vOffset = -4.0f; vOffset <= 4.0f; vOffset += 1.0f) {
                    if (abs(vOffset) < 0.5f) continue;
                    float2 tapUV = sampleUV + float2(0.0f, vOffset * texel.y * (radius * 0.35f));
                    if (tapUV.y < 0.0f || tapUV.y > 1.0f) continue;

                    float tapD = getNormDepth(depthTex.sample(colorSampler, tapUV).r, vers);
                    float depthDiff = abs(tapD - centerD);

                    float spatialWeight = exp(-0.5f * (vOffset * vOffset) / (radius * radius * 0.25f + 0.1f));
                    float depthWeight = exp(-0.5f * (depthDiff * depthDiff) / 0.0036f);
                    float w = spatialWeight * depthWeight * 1.8f; // 垂直平滑化を最優先

                    accumColor += colorTex.sample(colorSampler, tapUV) * w;
                    accumWeight += w;
                }

                // 水平方向 (X軸) サンプリング (7タップ)
                for (float hOffset = -3.0f; hOffset <= 3.0f; hOffset += 1.0f) {
                    if (abs(hOffset) < 0.5f) continue;
                    float2 tapUV = sampleUV + float2(hOffset * texel.x * (radius * 0.25f), 0.0f);
                    if (tapUV.x < 0.0f || tapUV.x > 1.0f) continue;

                    float tapD = getNormDepth(depthTex.sample(colorSampler, tapUV).r, vers);
                    float depthDiff = abs(tapD - centerD);

                    float spatialWeight = exp(-0.5f * (hOffset * hOffset) / (radius * radius * 0.25f + 0.1f));
                    float depthWeight = exp(-0.5f * (depthDiff * depthDiff) / 0.0036f);
                    float w = spatialWeight * depthWeight;

                    accumColor += colorTex.sample(colorSampler, tapUV) * w;
                    accumWeight += w;
                }

                color = accumColor / max(0.0001f, accumWeight);
            }

            color.rgb *= edgeAlpha;
            return float4(color.rgb, 1.0f);
        } else {
            // 前バージョン (OFF): 旧動作を完全再現（単純クランプ＆旧エッジブラーのみ）
            sampleUV = clamp(sampleUV, 0.0f, 1.0f);
            float4 color = colorTex.sample(colorSampler, sampleUV);
            if (u.edgeProtectionMode == 2) {
                float2 texel = float2(1.0f / float(max(1u, depthTex.get_width())),
                                      1.0f / float(max(1u, depthTex.get_height())));
                float dL = depthTex.sample(colorSampler, clamp(sampleUV - float2(texel.x, 0.0f), 0.0f, 1.0f)).r;
                float dR = depthTex.sample(colorSampler, clamp(sampleUV + float2(texel.x, 0.0f), 0.0f, 1.0f)).r;
                float grad = abs(dR - dL);
                if (grad > 0.05f) {
                    float4 cL = colorTex.sample(colorSampler, clamp(sampleUV - float2(texel.x * 1.5f, 0.0f), 0.0f, 1.0f));
                    float4 cR = colorTex.sample(colorSampler, clamp(sampleUV + float2(texel.x * 1.5f, 0.0f), 0.0f, 1.0f));
                    float blurWeight = smoothstep(0.05f, 0.20f, grad) * clamp(u.edgeSoftness, 0.1f, 1.0f);
                    color = mix(color, 0.5f * (cL + cR), blurWeight * 0.65f);
                }
            }
            return float4(color.rgb, 1.0f);
        }
    }
    """
}
