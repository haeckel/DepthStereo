import Foundation
import CoreGraphics
import Vision
import AppKit
import CoreML

/// モノクロ画像（白黒・セピア）を Vision framework の高精度セマンティック解析と
/// YCbCr 輝度保持（Luminance Lock）によって、解像度やピントを100%無劣化で保ちながら
/// 自然で鮮やかなカラー写真へと高品位に着色するエンジン
final class SemanticColorizer {
    
    // MARK: - Public API
    
    /// モノクロ画像をカラー化して新しい CGImage を生成
    /// - Parameter colorModel: DDColor の Core ML モデル。指定時は AI 推定色をベースに軽い補正を加える（推奨）。
    ///   nil の場合はルールベースのパレット着色にフォールバックする。
    static func colorize(
        monochromeImage: CGImage,
        colorModel: MLModel? = nil,
        progressHandler: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> CGImage {
        let origW = monochromeImage.width
        let origH = monochromeImage.height
        guard origW > 0, origH > 0 else {
            throw SHARPModelRunner.SHARPError.imageResizeFailed
        }
        
        progressHandler?(0.1, String(localized: "msg_outpaint_colorizing"))
        
        let cs = CGColorSpaceCreateDeviceRGB()
        var origRGBA = [UInt8](repeating: 0, count: origW * origH * 4)
        guard let ctx = CGContext(
            data: &origRGBA,
            width: origW,
            height: origH,
            bitsPerComponent: 8,
            bytesPerRow: origW * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw SHARPModelRunner.SHARPError.contextCreationFailed
        }
        ctx.draw(monochromeImage, in: CGRect(x: 0, y: 0, width: origW, height: origH))
        
        // 1. Vision リクエストの並列実行（人物セグメンテーション、顔・唇ランドマーク、手検出、シーン分類）
        progressHandler?(0.25, "AIセマンティック解析中...")
        let personReq = VNGeneratePersonSegmentationRequest()
        personReq.qualityLevel = .accurate
        
        let faceReq = VNDetectFaceLandmarksRequest()
        let handReq = VNDetectHumanHandPoseRequest()
        handReq.maximumHandCount = 2
        let classifyReq = VNClassifyImageRequest()
        
        let handler = VNImageRequestHandler(cgImage: monochromeImage, options: [:])
        try? handler.perform([personReq, faceReq, handReq, classifyReq])
        
        // 2. 人物マスクの取得 (0.0 〜 1.0)
        progressHandler?(0.45, "人物・被写体マスク生成中...")
        var personMask = [Float](repeating: 0.0, count: origW * origH)
        if let maskPB = personReq.results?.first?.pixelBuffer {
            CVPixelBufferLockBaseAddress(maskPB, .readOnly)
            let mw = CVPixelBufferGetWidth(maskPB)
            let mh = CVPixelBufferGetHeight(maskPB)
            let mbpr = CVPixelBufferGetBytesPerRow(maskPB)
            if let mPtr = CVPixelBufferGetBaseAddress(maskPB)?.assumingMemoryBound(to: UInt8.self) {
                for y in 0..<origH {
                    let my = min(Int((Float(y) / Float(origH)) * Float(mh)), mh - 1)
                    let row = mPtr + my * mbpr
                    let yOffset = y * origW
                    for x in 0..<origW {
                        let mx = min(Int((Float(x) / Float(origW)) * Float(mw)), mw - 1)
                        personMask[yOffset + x] = Float(row[mx]) / 255.0
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(maskPB, .readOnly)
        }
        
        // 3. 有効な顔のみを抽出し、滑らかで自然な解剖学的肌色マスクを生成
        progressHandler?(0.55, "顔立ち・スキントーン領域抽出中...")
        var faceMask = [Float](repeating: 0.0, count: origW * origH)
        var lipsMask = [Float](repeating: 0.0, count: origW * origH)
        
        if let faces = faceReq.results {
            let grayCS = CGColorSpaceCreateDeviceGray()
            // 信頼度が高く、十分なサイズがあり、服のシワ・金具の誤検出を除外した主要な顔のみを対象とする
            let validFaces = faces.filter { face in
                let area = face.boundingBox.size.width * face.boundingBox.size.height
                let centerY = 1.0 - (face.boundingBox.origin.y + face.boundingBox.size.height * 0.5)
                return face.confidence > 0.5 && area > 0.008 && centerY < 0.65
            }
            
            for face in validFaces {
                let box = face.boundingBox
                let fx = Float(box.origin.x) * Float(origW)
                let fy = Float(1.0 - box.origin.y - box.size.height) * Float(origH)
                let fw = Float(box.size.width) * Float(origW)
                let fh = Float(box.size.height) * Float(origH)
                
                // 唇ポリゴンの描画
                var lipPolyPixels = [UInt8](repeating: 0, count: origW * origH)
                if let lipCtx = CGContext(data: &lipPolyPixels, width: origW, height: origH, bitsPerComponent: 8, bytesPerRow: origW, space: grayCS, bitmapInfo: CGImageAlphaInfo.none.rawValue) {
                    // CGContext は原点が左下のため、上下反転してメモリ行（上→下）と座標を一致させる
                    // （未反転だと唇ポリゴンが画像下部＝お腹付近に描かれ、赤い三角が出るバグになる）
                    lipCtx.translateBy(x: 0, y: CGFloat(origH))
                    lipCtx.scaleBy(x: 1, y: -1)
                    lipCtx.setFillColor(gray: 1.0, alpha: 1.0)
                    if let lips = face.landmarks?.outerLips {
                        let pts = lips.normalizedPoints
                        if pts.count >= 3 {
                            let path = CGMutablePath()
                            for (i, pt) in pts.enumerated() {
                                let px = CGFloat(box.origin.x + pt.x * box.size.width) * CGFloat(origW)
                                let py = CGFloat(1.0 - (box.origin.y + pt.y * box.size.height)) * CGFloat(origH)
                                if i == 0 { path.move(to: CGPoint(x: px, y: py)) }
                                else { path.addLine(to: CGPoint(x: px, y: py)) }
                            }
                            path.closeSubpath()
                            lipCtx.addPath(path)
                            lipCtx.fillPath()
                        }
                    }
                }
                
                // 滑らかな顔・耳・もみあげ・首筋の肌色マスク（カプセル型コア領域により横顔の耳も100%完全カバー）
                // Visionの顔矩形（目・鼻周辺）から耳の後ろ側（fx - fw*0.7）までをコア区間（距離0）として設定
                let coreMinX = fx - fw * 0.70  // 耳・もみあげ・耳たぶ側
                let coreMaxX = fx + fw * 0.85  // 鼻先・頬側
                let coreMinY = fy - fh * 0.15  // 額
                let coreMaxY = fy + fh * 0.85  // 顎・首元
                
                let marginX = fw * 0.65
                let marginY = fh * 0.75
                
                let startX = max(0, Int(coreMinX - marginX))
                let endX = min(origW - 1, Int(coreMaxX + marginX))
                let startY = max(0, Int(coreMinY - marginY))
                let endY = min(origH - 1, Int(coreMaxY + marginY))
                
                for y in startY...endY {
                    let dy: Float
                    if Float(y) < coreMinY {
                        dy = (coreMinY - Float(y)) / marginY
                    } else if Float(y) > coreMaxY {
                        dy = (Float(y) - coreMaxY) / marginY
                    } else {
                        dy = 0.0
                    }
                    let dySq = dy * dy
                    let yOffset = y * origW
                    
                    for x in startX...endX {
                        let dx: Float
                        if Float(x) < coreMinX {
                            dx = (coreMinX - Float(x)) / marginX
                        } else if Float(x) > coreMaxX {
                            dx = (Float(x) - coreMaxX) / marginX
                        } else {
                            dx = 0.0
                        }
                        let distSq = dx * dx + dySq
                        
                        if distSq < 1.0 {
                            let idx = yOffset + x
                            let pMask = personMask[idx]
                            let oIdx = idx * 4
                            let luma = 0.299 * Float(origRGBA[oIdx]) + 0.587 * Float(origRGBA[oIdx+1]) + 0.114 * Float(origRGBA[oIdx+2])
                            
                            // 肌の明度域（黒髪や濃い影は自動的に除外、耳や首の肌は100%カバー）
                            if pMask > 0.25 && luma > 45.0 {
                                let spatialWeight = cos(Float.pi * 0.5 * sqrt(distSq))
                                let lumaFactor = min(1.0, (luma - 45.0) / 35.0)
                                let raw = spatialWeight * lumaFactor * min(1.0, pMask * 1.3)
                                let weight = min(1.0, raw * 1.6)
                                faceMask[idx] = max(faceMask[idx], weight)
                            }
                        }
                    }
                }
                
                for i in 0..<(origW * origH) {
                    if lipPolyPixels[i] > 128 {
                        lipsMask[i] = 1.0
                    }
                }
            }
        }
        
        // 4. 手・指先の肌マスク生成（カメラや物を持つ手の白化を完全解消）
        progressHandler?(0.65, "手・指先の肌色領域抽出中...")
        var handMask = [Float](repeating: 0.0, count: origW * origH)
        let handRadius = Float(min(origW, origH)) * 0.065
        
        if let hands = handReq.results {
            for hand in hands {
                guard let points = try? hand.recognizedPoints(.all) else { continue }
                for (_, pt) in points where pt.confidence > 0.3 {
                    let px = Float(pt.x) * Float(origW)
                    let py = Float(1.0 - pt.y) * Float(origH)
                    
                    let minX = max(0, Int(px - handRadius))
                    let maxX = min(origW - 1, Int(px + handRadius))
                    let minY = max(0, Int(py - handRadius))
                    let maxY = min(origH - 1, Int(py + handRadius))
                    
                    for y in minY...maxY {
                        let dy = Float(y) - py
                        let dySq = dy * dy
                        let yOffset = y * origW
                        for x in minX...maxX {
                            let dx = Float(x) - px
                            let distSq = dx * dx + dySq
                            if distSq < handRadius * handRadius {
                                let idx = yOffset + x
                                let oIdx = idx * 4
                                let luma = 0.299 * Float(origRGBA[oIdx]) + 0.587 * Float(origRGBA[oIdx+1]) + 0.114 * Float(origRGBA[oIdx+2])
                                let pMask = personMask[idx]
                                
                                // 人物領域内で服（暗部）以外の露出した手の肌
                                if pMask > 0.25 && luma > 55.0 {
                                    let dist = sqrt(distSq)
                                    let spatialWeight = cos(Float.pi * 0.5 * (dist / handRadius))
                                    let lumaWeight = min(1.0, (luma - 55.0) / 35.0)
                                    let raw = spatialWeight * lumaWeight * min(1.0, pMask * 1.3)
                                    let weight = min(1.0, raw * 1.6)
                                    handMask[idx] = max(handMask[idx], weight)
                                }
                            }
                        }
                    }
                }
            }
        }
        
        // 4. シーン分類に基づく環境光・背景トーン設定
        var isOutdoor = false
        var hasVegetation = false
        var hasSky = false
        if let classifications = classifyReq.results {
            for c in classifications.prefix(8) {
                let id = c.identifier.lowercased()
                if id.contains("outdoor") || id.contains("nature") || id.contains("scenic") { isOutdoor = true }
                if id.contains("plant") || id.contains("tree") || id.contains("foliage") || id.contains("grass") { hasVegetation = true }
                if id.contains("sky") || id.contains("cloud") { hasSky = true }
            }
        }
        
        // 5. 各ピクセルの Cb, Cr マップの合成
        progressHandler?(0.70, "色彩・スキントーン合成中...")
        var cbMap = [Float](repeating: 128.0, count: origW * origH)
        var crMap = [Float](repeating: 128.0, count: origW * origH)
        
        // 5-A. 学習ベース（DDColor）のベース色差マップ
        //  髪・肌・金属・壁などを「意味」から判別した色を土台にし、
        //  Vision の顔／手／唇マスクは「肌色の統一・唇の血色」の軽い補正だけに使う。
        var aiCb: [Float]? = nil
        var aiCr: [Float]? = nil
        if let colorModel {
            progressHandler?(0.62, "カラー化AI (DDColor) で推論中...")
            if let ab = try? DDColorRunner.predictAB(model: colorModel, rgba: origRGBA, width: origW, height: origH) {
                var cbArr = [Float](repeating: 128.0, count: origW * origH)
                var crArr = [Float](repeating: 128.0, count: origW * origH)
                for i in 0..<(origW * origH) {
                    let o = i * 4
                    let v = (0.299 * Float(origRGBA[o]) + 0.587 * Float(origRGBA[o + 1]) + 0.114 * Float(origRGBA[o + 2])) / 255.0
                    let (r, g, b) = DDColorRunner.labToSRGB(L: DDColorRunner.grayToL(v), a: ab.a[i], b: ab.b[i])
                    let R = r * 255, G = g * 255, B = b * 255
                    cbArr[i] = 128.0 - 0.168736 * R - 0.331264 * G + 0.5 * B
                    crArr[i] = 128.0 + 0.5 * R - 0.418688 * G - 0.081312 * B
                }
                aiCb = cbArr
                aiCr = crArr
            }
        }
        
        if let aiCb, let aiCr {
            // 補正用ターゲット（自然な東洋人スキントーン／コーラルローズの唇）
            let skinCb: Float = 108.0
            let skinCr: Float = 156.0
            let lipCb: Float = 116.0
            let lipCr: Float = 172.0
            let skinStrength: Float = 0.6
            let lipStrength: Float = 0.55
            
            for idx in 0..<(origW * origH) {
                let oIdx = idx * 4
                let luma = 0.299 * Float(origRGBA[oIdx]) + 0.587 * Float(origRGBA[oIdx + 1]) + 0.114 * Float(origRGBA[oIdx + 2])
                var finalCb = aiCb[idx]
                var finalCr = aiCr[idx]
                
                // AI 自身が「暖色＝肌らしい」と判断した画素だけを補正（髪・カメラ・服への色漏れを防止）
                let warmth = max(0, min(1, (finalCr - 134.0) / 10.0))
                let notBlue = max(0, min(1, (128.0 - finalCb) / 6.0))
                let skinGate = warmth * notBlue
                
                let skinWeight = max(faceMask[idx], handMask[idx]) * skinGate * skinStrength
                if skinWeight > 0.005 {
                    finalCb += (skinCb - finalCb) * skinWeight
                    finalCr += (skinCr - finalCr) * skinWeight
                }
                
                let lWeight = lipsMask[idx] * lipStrength
                if lWeight > 0.005 {
                    finalCb += (lipCb - finalCb) * lWeight
                    finalCr += (lipCr - finalCr) * lWeight
                }
                
                if luma < 12.0 {
                    let darkFactor = max(0.0, luma / 12.0)
                    finalCb = 128.0 + (finalCb - 128.0) * darkFactor
                    finalCr = 128.0 + (finalCr - 128.0) * darkFactor
                }
                
                cbMap[idx] = finalCb
                crMap[idx] = finalCr
            }
        } else {
        // 5-B. ルールベース（AI モデル未取得時のフォールバック）
        for y in 0..<origH {
            let normY = Float(y) / Float(origH)
            let yOffset = y * origW
            
            // 背景トーン（温かみのある映画的アーストーン／自然光アンビエント）
            let bgCb: Float
            let bgCr: Float
            if hasSky && normY < 0.4 {
                let skyFactor = (0.4 - normY) / 0.4
                bgCb = 126.0 + skyFactor * 16.0
                bgCr = 128.0 - skyFactor * 12.0
            } else if hasVegetation && normY > 0.45 {
                bgCb = 114.0
                bgCr = 122.0
            } else if isOutdoor {
                bgCb = 115.0 - normY * 2.0
                bgCr = 142.0 + (1.0 - normY) * 3.0
            } else {
                bgCb = 114.0 - normY * 2.0
                bgCr = 142.0 + (1.0 - normY) * 3.0
            }
            
            // 人物の服・髪（深みのあるリッチなクールネイビーブラック）
            let bodyCb: Float = 133.0
            let bodyCr: Float = 125.0
            
            // 自然で健康的な極上スキントーン（透明感のある温かい桜ピーチ、青みを自然に抑制）
            let skinCb: Float = 104.0
            let skinCr: Float = 164.0
            
            // 唇トーン（上品で華やかなコーラルローズ）
            let lipCb: Float = 112.0
            let lipCr: Float = 186.0
            
            for x in 0..<origW {
                let idx = yOffset + x
                let oIdx = idx * 4
                let r = Float(origRGBA[oIdx + 0])
                let g = Float(origRGBA[oIdx + 1])
                let b = Float(origRGBA[oIdx + 2])
                let luma = 0.299 * r + 0.587 * g + 0.114 * b
                
                let pWeight = personMask[idx]
                let fWeight = faceMask[idx]
                let hWeight = handMask[idx]
                let lWeight = lipsMask[idx]
                
                var finalCb = bgCb
                var finalCr = bgCr
                
                // 人物の服・身体領域ブレンド
                if pWeight > 0.05 {
                    finalCb = finalCb * (1.0 - pWeight) + bodyCb * pWeight
                    finalCr = finalCr * (1.0 - pWeight) + bodyCr * pWeight
                }
                
                // 肌色ブレンド（顔・耳・首筋・手・指先）
                let skinWeight = max(fWeight, hWeight)
                if skinWeight > 0.01 {
                    finalCb = finalCb * (1.0 - skinWeight) + skinCb * skinWeight
                    finalCr = finalCr * (1.0 - skinWeight) + skinCr * skinWeight
                }
                
                // 唇ブレンド
                if lWeight > 0.01 {
                    finalCb = finalCb * (1.0 - lWeight) + lipCb * lWeight
                    finalCr = finalCr * (1.0 - lWeight) + lipCr * lWeight
                }
                
                // 極暗部ほど色を弱める（実写では暗部の彩度は低い。拡張領域の赤茶色の濁りを防止）
                if luma < 40.0 {
                    let darkFactor = max(0.0, luma / 40.0)
                    finalCb = 128.0 + (finalCb - 128.0) * darkFactor
                    finalCr = 128.0 + (finalCr - 128.0) * darkFactor
                }
                
                cbMap[idx] = finalCb
                crMap[idx] = finalCr
            }
        }
        }
        
        // 6. エッジ保存型クロマスムージング（人物・顔境界を跨がない精密ブラー）
        progressHandler?(0.85, "色彩グラデーション平滑化中...")
        var smoothCb = [Float](repeating: 128.0, count: origW * origH)
        var smoothCr = [Float](repeating: 128.0, count: origW * origH)
        let kRadius = max(2, min(5, Int((Double(min(origW, origH)) * 0.01).rounded())))
        
        for y in 0..<origH {
            let yOffset = y * origW
            let startKY = max(0, y - kRadius)
            let endKY = min(origH - 1, y + kRadius)
            
            for x in 0..<origW {
                let centerIdx = yOffset + x
                let cLuma = 0.299 * Float(origRGBA[centerIdx * 4]) + 0.587 * Float(origRGBA[centerIdx * 4 + 1]) + 0.114 * Float(origRGBA[centerIdx * 4 + 2])
                let cPerson = personMask[centerIdx]
                
                var sumCb: Float = 0
                var sumCr: Float = 0
                var sumW: Float = 0
                
                let startKX = max(0, x - kRadius)
                let endKX = min(origW - 1, x + kRadius)
                
                for ky in startKY...endKY {
                    let kRowOffset = ky * origW
                    let dy = Float(y - ky)
                    let dySq = dy * dy
                    for kx in startKX...endKX {
                        let kIdx = kRowOffset + kx
                        let kLuma = 0.299 * Float(origRGBA[kIdx * 4]) + 0.587 * Float(origRGBA[kIdx * 4 + 1]) + 0.114 * Float(origRGBA[kIdx * 4 + 2])
                        let kPerson = personMask[kIdx]
                        
                        let dx = Float(x - kx)
                        let spatialDist = dx * dx + dySq
                        let lumaDiff = abs(cLuma - kLuma)
                        let personDiff = abs(cPerson - kPerson)
                        
                        // 人物境界を跨ぐブラーを遮断！
                        let weight = exp(-spatialDist / 9.0) * exp(-lumaDiff / 25.0) * exp(-personDiff * 4.0)
                        sumCb += cbMap[kIdx] * weight
                        sumCr += crMap[kIdx] * weight
                        sumW += weight
                    }
                }
                smoothCb[centerIdx] = sumCb / max(sumW, 1e-4)
                smoothCr[centerIdx] = sumCr / max(sumW, 1e-4)
            }
        }
        
        // 7. 元画像の輝度 Y と融合して RGB 復元（Luminance Lock: 100%無劣化）
        progressHandler?(0.95, "フルカラー画像を合成中...")
        var finalRGBA = [UInt8](repeating: 255, count: origW * origH * 4)
        for i in 0..<(origW * origH) {
            let oIdx = i * 4
            let origR = Float(origRGBA[oIdx + 0])
            let origG = Float(origRGBA[oIdx + 1])
            let origB = Float(origRGBA[oIdx + 2])
            let luma = 0.299 * origR + 0.587 * origG + 0.114 * origB
            
            let cb = smoothCb[i] - 128.0
            let cr = smoothCr[i] - 128.0
            
            let r = luma + 1.402 * cr
            let g = luma - 0.344136 * cb - 0.714136 * cr
            let b = luma + 1.772 * cb
            
            finalRGBA[oIdx + 0] = UInt8(min(255, max(0, Int(r.rounded()))))
            finalRGBA[oIdx + 1] = UInt8(min(255, max(0, Int(g.rounded()))))
            finalRGBA[oIdx + 2] = UInt8(min(255, max(0, Int(b.rounded()))))
            finalRGBA[oIdx + 3] = 255
        }
        
        guard let finalCtx = CGContext(
            data: &finalRGBA,
            width: origW,
            height: origH,
            bitsPerComponent: 8,
            bytesPerRow: origW * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let finalCG = finalCtx.makeImage() else {
            throw SHARPModelRunner.SHARPError.contextCreationFailed
        }
        
        progressHandler?(1.0, "カラー化完了")
        return finalCG
    }
}
