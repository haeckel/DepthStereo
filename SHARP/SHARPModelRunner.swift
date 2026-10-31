import Foundation
import CoreML
import CoreImage
import CoreImage.CIFilterBuiltins
import AppKit

class SHARPModelRunner: ObservableObject {
    private let modelInputSize: Int = 1536

    @Published var isProcessing: Bool = false
    @Published var progressMessage: String = ""
    @Published var isModelLoaded: Bool = false
    
    private var model: MLModel? {
        didSet {
            isModelLoaded = model != nil
        }
    }

    // MARK: - Model Loading

    func loadModel(at url: URL) async throws {
        let config = MLModelConfiguration(); config.computeUnits = .all
        var modelURL = url
        let fm = FileManager.default
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue {
            let contents = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            if let found = contents.first(where: { ["mlpackage","mlmodelc","mlmodel"].contains($0.pathExtension.lowercased()) }) {
                modelURL = found
            }
        }
        
        let compiledURL = try await compileModelIfNeeded(at: modelURL)
        
        let loadedModel: MLModel
        do {
            loadedModel = try MLModel(contentsOf: compiledURL, configuration: config)
        } catch {
            // キャッシュが破損していた場合、自動的にキャッシュを破棄して再コンパイルして復旧する自己修復（Self-Healing）
            print("Corrupt cache detected during model loading: \(error). Deleting \(compiledURL.path) and performing forced re-compilation...")
            if compiledURL.path.contains("SHARPModelCache") {
                try? fm.removeItem(at: compiledURL)
            }
            
            // 強制的に再コンパイルを実行
            let reCompiledURL = try await compileModelIfNeeded(at: modelURL, force: true)
            loadedModel = try MLModel(contentsOf: reCompiledURL, configuration: config)
        }
        
        await MainActor.run {
            self.model = loadedModel
        }
    }

    private func compileModelIfNeeded(at path: URL, force: Bool = false) async throws -> URL {
        if path.pathExtension.lowercased() == "mlmodelc" { return path }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("SHARPModelCache")
        try? FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let compiled = temp.appendingPathComponent("\(path.deletingPathExtension().lastPathComponent).mlmodelc")
        
        if !force && FileManager.default.fileExists(atPath: compiled.path) { return compiled }
        
        let tempURL = try await MLModel.compileModel(at: path)
        try? FileManager.default.removeItem(at: compiled)
        try FileManager.default.moveItem(at: tempURL, to: compiled)
        return compiled
    }

    // MARK: - Main Pipeline

    /// メイン処理エントリポイント。
    /// - Parameters:
    ///   - imageURL: 元画像URL（または周辺拡張済み2D画像URL）
    ///   - precomputedOutpaintURL: UIプレビューで事前生成・確認済みの周辺拡張2D画像URL（指定時は再生成せずそのまま使用）
    ///   - decimation: 間引き率 0–1（1.0 = 全点保持）
    ///   - blackPoint: ブラックポイント調整値（負の値で黒を持ち上げる）
    func process(
        imageURL: URL,
        outputPath: URL,
        precomputedOutpaintURL: URL? = nil,
        focalLength: Float? = nil,
        decimation: Float = 1.0,
        blackPoint: Double = 0.0,
        outpaintMode: OutpaintEngineMode? = nil,
        outpaintMargin: Double? = nil
    ) async throws {
        await MainActor.run { self.isProcessing = true; self.progressMessage = String(localized: "msg_processing") }
        defer { Task { @MainActor in self.isProcessing = false } }
        guard let model = self.model else { return }

        let resolvedMode = outpaintMode ?? (OutpaintEngineMode(rawValue: AppSettings.shared.outpaintMode) ?? .off)
        let resolvedMargin = Float(outpaintMargin ?? AppSettings.shared.outpaintMargin)
        let lamaPath = AppSettings.shared.lamaModelPath
        let gemmaPath = AppSettings.shared.embeddingGemmaModelPath

        // ⓪ 周辺拡張2D画像の決定:
        //    - UIプレビューで確認済みの2D拡張画像 (precomputedOutpaintURL) が渡されている場合はそれをそのまま元画像として使用
        //    - バッチ処理等で未生成かつ周辺拡張ONの場合はここで2D拡張画像を生成して使用
        var effectiveImageURL = imageURL
        if let precomputed = precomputedOutpaintURL, FileManager.default.fileExists(atPath: precomputed.path) {
            effectiveImageURL = precomputed
        } else if resolvedMode != .off && (resolvedMargin > 0.001 || AppSettings.shared.outpaintAspectTarget != 0) {
            try Task.checkCancellation()
            let direction = OutpaintDirection(rawValue: AppSettings.shared.outpaintDirection) ?? .both
            let outpaintRes = try await OutpaintRunner.shared.generateOutpaintedImage2D(
                sourceImageURL: imageURL,
                mode: resolvedMode,
                direction: direction,
                aspectTarget: AppSettings.shared.outpaintAspectTarget,
                customAspectWidth: AppSettings.shared.outpaintCustomWidth,
                customAspectHeight: AppSettings.shared.outpaintCustomHeight,
                marginRatio: resolvedMargin,
                colorizeMonochrome: AppSettings.shared.outpaintColorizeMonochrome,
                lamaModelPath: lamaPath,
                embeddingGemmaPath: gemmaPath
            ) { [weak self] msg in
                Task { @MainActor in
                    self?.progressMessage = msg
                }
            }
            effectiveImageURL = outpaintRes.tempFileURL
        }

        // ① 前処理: 入力画像（または周辺拡張済みの2D画像）を通常の1枚の元画像として 1536×1536 にリサイズ
        try Task.checkCancellation()
        await MainActor.run { self.progressMessage = String(localized: "msg_preprocessing_image") }
        let (imageArray, originalWidth, originalHeight) = try preprocessImage(
            at: effectiveImageURL,
            blackPoint: blackPoint
        )

        // ② 焦点距離を解決（常に effectiveImageURL の幅を基準として disparity_factor = 1.0 を厳守）
        try Task.checkCancellation()
        let focalLengthPx: Float = focalLength ?? Float(originalWidth)
        print("originalWidth=\(originalWidth), originalHeight=\(originalHeight), focalLengthPx=\(focalLengthPx)")
        
        // ③ 推論: NDC 空間のガウスを取得
        try Task.checkCancellation()
        await MainActor.run { self.progressMessage = String(localized: "msg_running_inference") }
        let gaussiansNDC = try predict(
            model: model,
            image: imageArray,
            focalLengthPx: focalLengthPx,
            originalWidth: originalWidth
        )

        // ④ Unproject: NDC 空間 → メトリック空間
        try Task.checkCancellation()
        await MainActor.run { self.progressMessage = String(localized: "msg_correcting_aspect") }
        let gaussians = unprojectGaussians(
            gaussiansNDC,
            focalLengthPx: focalLengthPx,
            originalWidth: originalWidth,
            originalHeight: originalHeight
        )

        // ⑤ PLY 保存: 入力画像サイズの intrinsics で保存
        try Task.checkCancellation()
        await MainActor.run { self.progressMessage = String(localized: "msg_saving_ply") }
        try savePLY(
            gaussians: gaussians,
            focalLengthPx: focalLengthPx,
            originalWidth: originalWidth,
            originalHeight: originalHeight,
            to: outputPath,
            decimation: decimation,
            blackPoint: blackPoint
        )

        try Task.checkCancellation()
        await MainActor.run { self.progressMessage = String(localized: "msg_done") }
    }

    // MARK: - Preprocessing

    /// 画像を読み込み、1536×1536 に強制リサイズして MLMultiArray (1,3,H,W) を返す。
    /// Python: F.interpolate(image, size=(1536,1536), mode="bilinear", align_corners=True)
    /// ※ アスペクト比は保持しない（強制スケール）。Python の動作と完全一致させるため。
    private func preprocessImage(at url: URL, blackPoint: Double) throws -> (MLMultiArray, originalWidth: Int, originalHeight: Int) {
        guard let nsImg = NSImage(contentsOf: url),
              let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { throw SHARPError.imageLoadFailed }

        let originalWidth  = cgImg.width
        let originalHeight = cgImg.height

        // 強制スケール（アスペクト比無視） — Python と同じ
        var ciImg  = CIImage(cgImage: cgImg)
        
        if blackPoint != 0.0 {
            // ブラックポイント調整（負の値で黒を持ち上げる）
            // 例: blackPoint = -0.01 の場合、[0, 1] -> [0.01, 1.0] にマップ
            // R' = R * (1.0 + blackPoint) - blackPoint
            let bias = Float(-blackPoint)
            let scale = Float(1.0 + blackPoint)
            
            let matrixFilter = CIFilter.colorMatrix()
            matrixFilter.inputImage = ciImg
            matrixFilter.rVector = CIVector(x: CGFloat(scale), y: 0, z: 0, w: 0)
            matrixFilter.gVector = CIVector(x: 0, y: CGFloat(scale), z: 0, w: 0)
            matrixFilter.bVector = CIVector(x: 0, y: 0, z: CGFloat(scale), w: 0)
            matrixFilter.biasVector = CIVector(x: CGFloat(bias), y: CGFloat(bias), z: CGFloat(bias), w: 0)
            if let output = matrixFilter.outputImage {
                ciImg = output
            }
        }

        let scaleX = CGFloat(modelInputSize) / CGFloat(originalWidth)
        let scaleY = CGFloat(modelInputSize) / CGFloat(originalHeight)
        let scaled = ciImg.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))

        let ctx = CIContext()
        guard let resized = ctx.createCGImage(scaled, from: CGRect(x: 0, y: 0, width: modelInputSize, height: modelInputSize))
        else { throw SHARPError.imageResizeFailed }

        // CGContext でピクセルデータを取得
        let bytesPerRow = modelInputSize * 4
        var pixelData = [UInt8](repeating: 0, count: modelInputSize * bytesPerRow)
        guard let gCtx = CGContext(
            data: &pixelData,
            width: modelInputSize, height: modelInputSize,
            bitsPerComponent: 8, bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw SHARPError.contextCreationFailed }
        gCtx.draw(resized, in: CGRect(x: 0, y: 0, width: modelInputSize, height: modelInputSize))

        // MLMultiArray (1, 3, H, W) — CHW フォーマット、[0,1] 正規化
        let S = modelInputSize
        let array = try MLMultiArray(shape: [1, 3, NSNumber(value: S), NSNumber(value: S)], dataType: .float32)
        let ptr = array.dataPointer.assumingMemoryBound(to: Float.self)
        let channelStride = S * S
        for y in 0..<S {
            for x in 0..<S {
                let src = y * bytesPerRow + x * 4
                let dst = y * S + x
                ptr[0 * channelStride + dst] = Float(pixelData[src])     / 255.0
                ptr[1 * channelStride + dst] = Float(pixelData[src + 1]) / 255.0
                ptr[2 * channelStride + dst] = Float(pixelData[src + 2]) / 255.0
            }
        }
        return (array, originalWidth, originalHeight)
    }

    // MARK: - Inference

    /// モデル推論。NDC 空間のガウスを返す。
    /// - Parameters:
    ///   - focalLengthPx: 元画像幅基準の焦点距離
    ///   - originalWidth: 元画像幅（disparity_factor 計算に使用）
    private func predict(model: MLModel, image: MLMultiArray, focalLengthPx: Float, originalWidth: Int) throws -> Gaussians3D {
        // disparity_factor = f_px / original_width
        // Python: disparity_factor = torch.tensor([f_px / width])
        // f_px=originalWidth のとき disparity_factor=1.0（学習条件と一致）
        let disparityFactor = focalLengthPx / Float(originalWidth)
        let disp = try MLMultiArray(shape: [1], dataType: .float32)
        disp[0] = NSNumber(value: disparityFactor)

        let inputs = try MLDictionaryFeatureProvider(dictionary: [
            "image": MLFeatureValue(multiArray: image),
            "disparity_factor": MLFeatureValue(multiArray: disp)
        ])
        let res = try model.prediction(from: inputs)
        let names = Array(model.modelDescription.outputDescriptionsByName.keys)

        func find(_ keys: [String]) -> MLMultiArray? {
            let n = names.first { n in keys.contains { k in n.lowercased().contains(k) } }
            return n != nil ? res.featureValue(for: n!)?.multiArrayValue : nil
        }
        guard let m = find(["mean","pos"]),
              let s = find(["singular","scale"]),
              let q = find(["quat","rot"]),
              let c = find(["color","rgb"]),
              let o = find(["opacity","alpha"])
        else { throw SHARPError.outputExtractionFailed }

        return Gaussians3D(meanVectors: m, singularValues: s, quaternions: q, colors: c, opacities: o)
    }

    // MARK: - Unprojection (NDC → Metric space)

    /// NDC 空間のガウスをメトリック空間に変換する。
    ///
    /// Python predict_image() の後処理を完全移植:
    /// ```python
    /// intrinsics_resized = intrinsics.clone()
    /// intrinsics_resized[0] *= 1536 / width   # fx_r = f * 1536/W
    /// intrinsics_resized[1] *= 1536 / height  # fy_r = f * 1536/H
    /// gaussians = unproject_gaussians(gaussians_ndc, eye(4), intrinsics_resized, (1536,1536))
    /// ```
    /// 変換行列 = inv(NDC @ K_r) = diag(W/(2f), H/(2f), 1)
    /// → x *= W/(2f),  y *= H/(2f),  z 不変
    private func unprojectGaussians(
        _ gaussians: Gaussians3D,
        focalLengthPx: Float,
        originalWidth: Int,
        originalHeight: Int,
        internalSize: Int = 1536
    ) -> Gaussians3D {
        let W = Float(originalWidth)
        let H = Float(originalHeight)
        let S = Float(internalSize)
        let f = focalLengthPx

        let fxR   = f * S / W          // fx スケール後
        let fyR   = f * S / H          // fy スケール後
        let scaleX = S / (2.0 * fxR)  // = W / (2f)
        let scaleY = S / (2.0 * fyR)  // = H / (2f)

        let n        = gaussians.count
        let meanPtr  = gaussians.meanVectors.dataPointer.assumingMemoryBound(to: Float.self)
        let scalePtr = gaussians.singularValues.dataPointer.assumingMemoryBound(to: Float.self)
        let quatPtr  = gaussians.quaternions.dataPointer.assumingMemoryBound(to: Float.self)

        guard let newMeans = try? MLMultiArray(shape: gaussians.meanVectors.shape,    dataType: .float32),
              let newSVs   = try? MLMultiArray(shape: gaussians.singularValues.shape, dataType: .float32),
              let newQuats = try? MLMultiArray(shape: gaussians.quaternions.shape,    dataType: .float32)
        else { return gaussians }

        let newMeanPtr = newMeans.dataPointer.assumingMemoryBound(to: Float.self)
        let newSVPtr   = newSVs.dataPointer.assumingMemoryBound(to: Float.self)
        let newQuatPtr = newQuats.dataPointer.assumingMemoryBound(to: Float.self)
        let aArr: [Float] = [scaleX, scaleY, 1.0]

        DispatchQueue.concurrentPerform(iterations: n) { i in
            // 平均ベクトルをスケール
            newMeanPtr[i*3+0] = meanPtr[i*3+0] * scaleX
            newMeanPtr[i*3+1] = meanPtr[i*3+1] * scaleY
            newMeanPtr[i*3+2] = meanPtr[i*3+2]  // z 不変

            // 共分散行列を変換して再分解
            let qw = quatPtr[i*4+0], qx = quatPtr[i*4+1]
            let qy = quatPtr[i*4+2], qz = quatPtr[i*4+3]
            let r00=1-2*(qy*qy+qz*qz), r01=2*(qx*qy-qz*qw), r02=2*(qx*qz+qy*qw)
            let r10=2*(qx*qy+qz*qw),   r11=1-2*(qx*qx+qz*qz), r12=2*(qy*qz-qx*qw)
            let r20=2*(qx*qz-qy*qw),   r21=2*(qy*qz+qx*qw),   r22=1-2*(qx*qx+qy*qy)
            let ri: [Float] = [r00,r01,r02, r10,r11,r12, r20,r21,r22]

            let sv0 = scalePtr[i*3+0], sv1 = scalePtr[i*3+1], sv2 = scalePtr[i*3+2]

            func covElem(_ a: Int, _ b: Int) -> Float {
                let Ra0=ri[a*3+0], Ra1=ri[a*3+1], Ra2=ri[a*3+2]
                let Rb0=ri[b*3+0], Rb1=ri[b*3+1], Rb2=ri[b*3+2]
                return Ra0*Rb0*(sv0*sv0) + Ra1*Rb1*(sv1*sv1) + Ra2*Rb2*(sv2*sv2)
            }

            var cp = [[Float]](repeating: [Float](repeating: 0, count: 3), count: 3)
            for row in 0..<3 {
                for col in 0..<3 {
                    cp[row][col] = aArr[row] * covElem(row, col) * aArr[col]
                }
            }

            let (nq, nsv) = symmetricEigenDecomposition3x3(cp)
            newQuatPtr[i*4+0]=nq.0; newQuatPtr[i*4+1]=nq.1
            newQuatPtr[i*4+2]=nq.2; newQuatPtr[i*4+3]=nq.3
            newSVPtr[i*3+0]=nsv.0;  newSVPtr[i*3+1]=nsv.1; newSVPtr[i*3+2]=nsv.2
        }

        return Gaussians3D(
            meanVectors: newMeans, singularValues: newSVs, quaternions: newQuats,
            colors: gaussians.colors, opacities: gaussians.opacities
        )
    }

    /// 対称 3×3 行列をヤコビ法で固有値分解し、(quaternion, singular_values) を返す。
    private func symmetricEigenDecomposition3x3(
        _ m: [[Float]]
    ) -> (quat: (Float,Float,Float,Float), sv: (Float,Float,Float)) {
        var a: [[Double]] = m.map { $0.map { Double($0) } }
        var v: [[Double]] = [[1,0,0],[0,1,0],[0,0,1]]

        for _ in 0..<50 {
            var maxVal = 0.0; var p = 0, q = 1
            for row in 0..<3 { for col in (row+1)..<3 { let val=abs(a[row][col]); if val>maxVal { maxVal=val; p=row; q=col } } }
            if maxVal < 1e-12 { break }
            let theta = (a[q][q]-a[p][p])/(2.0*a[p][q])
            let t = theta>=0 ? 1.0/(theta+sqrt(1+theta*theta)) : 1.0/(theta-sqrt(1+theta*theta))
            let c = 1.0/sqrt(1+t*t), s = t*c
            let app=a[p][p], aqq=a[q][q], apq=a[p][q]
            a[p][p]=c*c*app-2*s*c*apq+s*s*aqq; a[q][q]=s*s*app+2*s*c*apq+c*c*aqq; a[p][q]=0; a[q][p]=0
            for r in 0..<3 where r != p && r != q {
                let apr=a[p][r], aqr=a[q][r]
                a[p][r]=c*apr-s*aqr; a[r][p]=a[p][r]; a[q][r]=s*apr+c*aqr; a[r][q]=a[q][r]
            }
            for r in 0..<3 { let vpr=v[r][p], vqr=v[r][q]; v[r][p]=c*vpr-s*vqr; v[r][q]=s*vpr+c*vqr }
        }

        let eigenvalues = [max(0,a[0][0]), max(0,a[1][1]), max(0,a[2][2])]
        let order = [0,1,2].sorted { eigenvalues[$0] > eigenvalues[$1] }

        var rot = [[Double]](repeating:[Double](repeating:0,count:3),count:3)
        for col in 0..<3 { let src=order[col]; for row in 0..<3 { rot[row][col]=v[row][src] } }

        let det = rot[0][0]*(rot[1][1]*rot[2][2]-rot[1][2]*rot[2][1])
                - rot[0][1]*(rot[1][0]*rot[2][2]-rot[1][2]*rot[2][0])
                + rot[0][2]*(rot[1][0]*rot[2][1]-rot[1][1]*rot[2][0])
        if det < 0 { for row in 0..<3 { rot[row][2] = -rot[row][2] } }

        let trace = rot[0][0]+rot[1][1]+rot[2][2]
        var qw,qx,qy,qz: Double
        if trace > 0 {
            let s=0.5/sqrt(trace+1); qw=0.25/s; qx=(rot[2][1]-rot[1][2])*s; qy=(rot[0][2]-rot[2][0])*s; qz=(rot[1][0]-rot[0][1])*s
        } else if rot[0][0]>rot[1][1] && rot[0][0]>rot[2][2] {
            let s=2*sqrt(1+rot[0][0]-rot[1][1]-rot[2][2]); qw=(rot[2][1]-rot[1][2])/s; qx=0.25*s; qy=(rot[0][1]+rot[1][0])/s; qz=(rot[0][2]+rot[2][0])/s
        } else if rot[1][1]>rot[2][2] {
            let s=2*sqrt(1+rot[1][1]-rot[0][0]-rot[2][2]); qw=(rot[0][2]-rot[2][0])/s; qx=(rot[0][1]+rot[1][0])/s; qy=0.25*s; qz=(rot[1][2]+rot[2][1])/s
        } else {
            let s=2*sqrt(1+rot[2][2]-rot[0][0]-rot[1][1]); qw=(rot[1][0]-rot[0][1])/s; qx=(rot[0][2]+rot[2][0])/s; qy=(rot[1][2]+rot[2][1])/s; qz=0.25*s
        }
        let norm=sqrt(qw*qw+qx*qx+qy*qy+qz*qz)
        if norm>1e-12 { qw/=norm; qx/=norm; qy/=norm; qz/=norm }

        return (
            quat: (Float(qw),Float(qx),Float(qy),Float(qz)),
            sv:   (Float(sqrt(eigenvalues[order[0]])), Float(sqrt(eigenvalues[order[1]])), Float(sqrt(eigenvalues[order[2]])))
        )
    }

    // MARK: - PLY Export

    /// Python の save_ply() と同一フォーマットで PLY を書き出す。
    /// - intrinsics: fx=fy=focalLengthPx, cx=W/2, cy=H/2
    /// - image_size: 元画像の (W, H)
    private func savePLY(
        gaussians: Gaussians3D,
        focalLengthPx: Float,
        originalWidth: Int,
        originalHeight: Int,
        to url: URL,
        decimation: Float,
        blackPoint: Double = 0.0
    ) throws {
        let mPtr = gaussians.meanVectors.dataPointer.assumingMemoryBound(to: Float.self)
        let sPtr = gaussians.singularValues.dataPointer.assumingMemoryBound(to: Float.self)
        let qPtr = gaussians.quaternions.dataPointer.assumingMemoryBound(to: Float.self)
        let cPtr = gaussians.colors.dataPointer.assumingMemoryBound(to: Float.self)
        let oPtr = gaussians.opacities.dataPointer.assumingMemoryBound(to: Float.self)

        // 有効インデックスを選別（極端に透明 or 黒い点を除外）
        var validIndices = [Int]()
        for i in 0..<gaussians.count {
            if oPtr[i] > 0.01 && (cPtr[i*3]+cPtr[i*3+1]+cPtr[i*3+2]) > 0.01 {
                validIndices.append(i)
            }
        }

        // 間引き
        let keepIndices: [Int]
        if decimation < 1.0 {
            let keepCount = max(1, Int(Float(validIndices.count) * decimation))
            // 重要度（scale×opacity）でソートして上位を保持
            let scores = validIndices.map { i -> (Int, Float) in
                let vol = sPtr[i*3]*sPtr[i*3+1]*sPtr[i*3+2]
                return (i, vol * oPtr[i])
            }.sorted { $0.1 > $1.1 }.prefix(keepCount).map { $0.0 }.sorted()
            keepIndices = scores
        } else {
            keepIndices = validIndices
        }

        // disparity 分位数（深度範囲）
        let disparities = keepIndices.compactMap { i -> Float? in
            let z = mPtr[i*3+2]; return z > 1e-6 ? 1.0/z : nil
        }.sorted()
        let q10 = disparities.isEmpty ? 0.0 : disparities[max(0, Int(Float(disparities.count)*0.1))]
        let q90 = disparities.isEmpty ? 1.0 : disparities[min(disparities.count-1, Int(Float(disparities.count)*0.9))]

        // PLY 書き出し
        var d = Data()
        func apS(_ s: String) { d.append(s.data(using: .ascii)!) }
        func apF(_ v: Float)  { withUnsafeBytes(of: v) { d.append(contentsOf: $0) } }
        func apI(_ v: Int32)  { withUnsafeBytes(of: v) { d.append(contentsOf: $0) } }
        func apU(_ v: UInt32) { withUnsafeBytes(of: v) { d.append(contentsOf: $0) } }
        func apB(_ v: UInt8)  { withUnsafeBytes(of: v) { d.append(contentsOf: $0) } }

        // ヘッダー（Python save_ply と同一構造）
        apS("ply\nformat binary_little_endian 1.0\n")
        apS("element vertex \(keepIndices.count)\n")
        apS("property float x\nproperty float y\nproperty float z\n")
        apS("property float f_dc_0\nproperty float f_dc_1\nproperty float f_dc_2\n")
        apS("property float opacity\n")
        apS("property float scale_0\nproperty float scale_1\nproperty float scale_2\n")
        apS("property float rot_0\nproperty float rot_1\nproperty float rot_2\nproperty float rot_3\n")
        apS("element extrinsic 16\nproperty float extrinsic\n")
        apS("element intrinsic 9\nproperty float intrinsic\n")
        apS("element image_size 2\nproperty uint image_size\n")
        apS("element frame 2\nproperty int frame\n")
        apS("element disparity 2\nproperty float disparity\n")
        apS("element color_space 1\nproperty uchar color_space\n")
        apS("element version 3\nproperty uchar version\n")
        apS("end_header\n")

        // 頂点データ
        func linearToSRGB(_ v: Float) -> Float {
            return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1.0/2.4) - 0.055
        }
        let shCoeff = sqrt(1.0 / (4.0 * Float.pi))

        // 前処理 (preprocessImage) で適用したブラックポイント調整の逆変換パラメータ
        // C' = C * scale + bias  =>  C = (C' - bias) / scale
        let hasBlackPointShift = (blackPoint != 0.0)
        let bpBias = Float(-blackPoint)
        let bpScale = max(Float(1.0 + blackPoint), 1e-6)
        func restoreLinearChannel(_ c: Float) -> Float {
            guard hasBlackPointShift else { return min(max(c, 0.0), 1.0) }
            return min(max((c - bpBias) / bpScale, 0.0), 1.0)
        }

        for i in keepIndices {
            // 位置
            apF(mPtr[i*3+0]); apF(mPtr[i*3+1]); apF(mPtr[i*3+2])
            // 色: ブラックポイント逆変換 (linearRGB) → sRGB → 球面調和係数
            let rLin = restoreLinearChannel(cPtr[i*3+0])
            let gLin = restoreLinearChannel(cPtr[i*3+1])
            let bLin = restoreLinearChannel(cPtr[i*3+2])
            apF((linearToSRGB(rLin) - 0.5) / shCoeff)
            apF((linearToSRGB(gLin) - 0.5) / shCoeff)
            apF((linearToSRGB(bLin) - 0.5) / shCoeff)
            // 不透明度: inverse sigmoid
            let alp = min(max(oPtr[i], 1e-6), 1.0 - 1e-6)
            apF(log(alp / (1.0 - alp)))
            // スケール: log
            apF(log(max(sPtr[i*3+0], 1e-10)))
            apF(log(max(sPtr[i*3+1], 1e-10)))
            apF(log(max(sPtr[i*3+2], 1e-10)))
            // 回転クォータニオン
            apF(qPtr[i*4+0]); apF(qPtr[i*4+1]); apF(qPtr[i*4+2]); apF(qPtr[i*4+3])
        }

        // Extrinsic（4×4 単位行列）
        for v in [Float(1),0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1] { apF(v) }

        // Intrinsic（3×3、元画像サイズ基準）
        // Python save_ply: fx=f_px, cx=image_width/2, cy=image_height/2
        let W = Float(originalWidth), H = Float(originalHeight)
        for v in [focalLengthPx, Float(0), W*0.5,
                  Float(0), focalLengthPx, H*0.5,
                  Float(0), Float(0), Float(1)] { apF(v) }

        // Image size（元画像の幅・高さ）
        apU(UInt32(originalWidth)); apU(UInt32(originalHeight))

        // Frame（フレーム数, ガウス数）
        apI(1); apI(Int32(keepIndices.count))

        // Disparity（深度範囲の分位数）
        apF(Float(q10)); apF(Float(q90))

        // Color space（sRGB = 1）
        apB(1)

        // Version（1.7.0）
        apB(1); apB(7); apB(0)

        try d.write(to: url)
    }

    // MARK: - Error Types

    enum SHARPError: Error {
        case imageLoadFailed
        case imageResizeFailed
        case contextCreationFailed
        case outputExtractionFailed
    }
}

// MARK: - Gaussians3D

struct Gaussians3D {
    let meanVectors: MLMultiArray
    let singularValues: MLMultiArray
    let quaternions: MLMultiArray
    let colors: MLMultiArray
    let opacities: MLMultiArray
    var count: Int { return meanVectors.shape[1].intValue }
}
