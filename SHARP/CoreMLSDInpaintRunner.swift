import Foundation
import CoreML
import CoreGraphics
import AppKit

// MARK: - Architecture-safe 16-bit Float Compatibility for CoreML MLMultiArray
#if arch(arm64)
typealias SDInpaintFP16 = Float16
#else
// x86_64 fallback: Swift standard library Float16 is marked unavailable on macOS x86_64.
// This struct provides a binary-compatible 16-bit IEEE 754 half-precision representation.
struct SDInpaintFP16: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, CustomStringConvertible, Equatable {
    var rawBits: UInt16

    init(_ value: Float) {
        let x = value.bitPattern
        let sign = UInt16((x >> 16) & 0x8000)
        var mantissa = x & 0x007FFFFF
        let exp = Int((x >> 23) & 0xFF) - 127 + 15
        
        if exp >= 31 {
            self.rawBits = sign | 0x7C00
        } else if exp <= 0 {
            if exp < -10 {
                self.rawBits = sign
            } else {
                mantissa = (mantissa | 0x00800000) >> (1 - exp)
                self.rawBits = sign | UInt16((mantissa + 0x0FFF) >> 13)
            }
        } else {
            self.rawBits = sign | UInt16(UInt32(exp) << 10) | UInt16((mantissa + 0x0FFF) >> 13)
        }
    }

    init(_ value: Double) {
        self.init(Float(value))
    }

    init(_ value: Int) {
        self.init(Float(value))
    }

    init(floatLiteral value: Double) {
        self.init(value)
    }

    init(integerLiteral value: Int) {
        self.init(value)
    }

    var asFloat: Float {
        let sign = UInt32(rawBits & 0x8000) << 16
        let exp = (rawBits >> 10) & 0x1F
        let mantissa = UInt32(rawBits & 0x03FF)
        
        if exp == 0 {
            if mantissa == 0 { return Float(bitPattern: sign) }
            var m = mantissa
            var e = 1
            while (m & 0x0400) == 0 { m <<= 1; e += 1 }
            let newExp = UInt32(127 - 15 - e + 1) << 23
            let newMantissa = (m & 0x03FF) << 13
            return Float(bitPattern: sign | newExp | newMantissa)
        } else if exp == 31 {
            return Float(bitPattern: sign | 0x7F800000 | (mantissa << 13))
        }
        let newExp = UInt32(Int(exp) - 15 + 127) << 23
        let newMantissa = mantissa << 13
        return Float(bitPattern: sign | newExp | newMantissa)
    }

    var description: String {
        return "\(asFloat)"
    }
}
#endif

// MARK: - Self-contained BPE Tokenizer for CLIP

public struct BPETokenizer {
    public struct TokenPair: Hashable {
        let first: String
        let second: String
        init(_ first: String, _ second: String) {
            self.first = first; self.second = second
        }
    }
    
    let merges: [TokenPair: Int]
    let vocabulary: [String: Int]
    let padToken: String = "<|endoftext|>"
    let startToken: String = "<|startoftext|>"
    let endToken: String = "<|endoftext|>"
    
    var unknownTokenID: Int { vocabulary[endToken, default: 0] }
    
    public init(mergesURL: URL, vocabularyURL: URL) throws {
        let vocabData = try Data(contentsOf: vocabularyURL)
        self.vocabulary = try JSONDecoder().decode([String: Int].self, from: vocabData)
        
        let mergeData = try Data(contentsOf: mergesURL)
        var parsedMerges = [TokenPair: Int]()
        var index = 0
        var line = [UInt8]()
        for byte in mergeData {
            if byte == UInt8(ascii: "\n") {
                if !line.isEmpty && line.first != UInt8(ascii: "#") {
                    let parts = line.split(separator: UInt8(ascii: " "))
                    if parts.count == 2 {
                        let p0 = String(decoding: parts[0], as: UTF8.self)
                        let p1 = String(decoding: parts[1], as: UTF8.self)
                        parsedMerges[TokenPair(p0, p1)] = index
                    }
                }
                line.removeAll(keepingCapacity: true)
                index += 1
            } else {
                line.append(byte)
            }
        }
        self.merges = parsedMerges
    }
    
    public func tokenize(input: String, maxCount: Int = 77) -> [Int] {
        var tokens: [String] = [startToken]
        let words = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: ",", with: " , ")
            .split(separator: " ")
        for word in words {
            tokens.append(contentsOf: encode(word: word))
        }
        tokens.append(endToken)
        if tokens.count < maxCount {
            tokens.append(contentsOf: repeatElement(padToken, count: maxCount - tokens.count))
        } else if tokens.count > maxCount {
            tokens = Array(tokens.prefix(maxCount - 1)) + [endToken]
        }
        return tokens.map { vocabulary[$0, default: unknownTokenID] }
    }
    
    private func encode(word: Substring) -> [String] {
        var tokens = word.map { String($0) }
        if let last = tokens.indices.last { tokens[last] = tokens[last] + "</w>" }
        while true {
            guard tokens.count > 1 else { break }
            var pairs = Set<TokenPair>()
            for i in 0..<(tokens.count - 1) { pairs.insert(TokenPair(tokens[i], tokens[i + 1])) }
            let canMerge = pairs.filter { merges[$0] != nil }
            guard let bestMerge = canMerge.min(by: { merges[$0]! < merges[$1]! }) else { break }
            tokens = mergeTokens(tokens, pair: bestMerge)
        }
        return tokens
    }
    
    private func mergeTokens(_ tokens: [String], pair: TokenPair) -> [String] {
        var newTokens = [String]()
        var i = 0
        while i < tokens.count {
            if i < tokens.count - 1 && tokens[i] == pair.first && tokens[i + 1] == pair.second {
                newTokens.append(pair.first + pair.second)
                i += 2
            } else {
                newTokens.append(tokens[i])
                i += 1
            }
        }
        return newTokens
    }
}

// MARK: - Native CoreML Stable Diffusion 1.5 Inpainting Pipeline

final class CoreMLSDInpaintRunner {
    static let shared = try? CoreMLSDInpaintRunner()
    
    let textEncoder: MLModel
    let unet: MLModel
    let vaeEncoder: MLModel
    let vaeDecoder: MLModel
    let tokenizer: BPETokenizer
    
    let alphasCumprod: [Float]
    
    static var defaultModelsDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport
            .appendingPathComponent("SplatStereo", isDirectory: true)
            .appendingPathComponent("Models", isDirectory: true)
            .appendingPathComponent("CoreML-SD15-Inpainting", isDirectory: true)
    }
    
    static func effectiveModelsDirectory(customPath: String? = nil) -> URL {
        if let custom = customPath, !custom.isEmpty {
            return URL(fileURLWithPath: custom)
        }
        let saved = AppSettings.shared.sdInpaintModelPath
        if !saved.isEmpty {
            return URL(fileURLWithPath: saved)
        }
        return defaultModelsDirectory
    }
    
    static func isModelAvailable(customPath: String? = nil) -> Bool {
        let dir = effectiveModelsDirectory(customPath: customPath)
        let fm = FileManager.default
        let required = ["TextEncoder.mlmodelc", "Unet.mlmodelc", "VAEEncoder.mlmodelc", "VAEDecoder.mlmodelc", "merges.txt", "vocab.json"]
        for f in required {
            if !fm.fileExists(atPath: dir.appendingPathComponent(f).path) {
                return false
            }
        }
        return true
    }
    
    static var isModelAvailable: Bool {
        return isModelAvailable(customPath: nil)
    }
    
    convenience init?() throws {
        guard Self.isModelAvailable else { return nil }
        try self.init(modelsURL: Self.effectiveModelsDirectory())
    }
    
    init(modelsURL: URL) throws {
        let config = MLModelConfiguration()
        config.computeUnits = .all
        
        self.textEncoder = try MLModel(contentsOf: modelsURL.appendingPathComponent("TextEncoder.mlmodelc"), configuration: config)
        self.unet = try MLModel(contentsOf: modelsURL.appendingPathComponent("Unet.mlmodelc"), configuration: config)
        self.vaeEncoder = try MLModel(contentsOf: modelsURL.appendingPathComponent("VAEEncoder.mlmodelc"), configuration: config)
        self.vaeDecoder = try MLModel(contentsOf: modelsURL.appendingPathComponent("VAEDecoder.mlmodelc"), configuration: config)
        
        self.tokenizer = try BPETokenizer(
            mergesURL: modelsURL.appendingPathComponent("merges.txt"),
            vocabularyURL: modelsURL.appendingPathComponent("vocab.json")
        )
        
        // Linear beta schedule (1000 steps)
        let betaStart: Float = 0.00085
        let betaEnd: Float = 0.012
        var ac = [Float](repeating: 1.0, count: 1000)
        var prod: Float = 1.0
        for i in 0..<1000 {
            let t = Float(i) / 999.0
            let betaSqrt = sqrt(betaStart) + t * (sqrt(betaEnd) - sqrt(betaStart))
            let beta = betaSqrt * betaSqrt
            prod *= (1.0 - beta)
            ac[i] = prod
        }
        self.alphasCumprod = ac
    }
    
    func inpaint(
        initImage: CGImage,
        maskImage: CGImage,
        prompt: String,
        negativePrompt: String,
        steps: Int = 20,
        guidanceScale: Float = 7.5,
        seed: UInt32 = 42,
        progressHandler: (@Sendable (Double, String) -> Void)? = nil
    ) throws -> CGImage {
        progressHandler?(0.10, "テキストプロンプトをエンコード中...")
        
        // 1. Text Encoding -> [2, 768, 1, 77] Float16
        let condIDs = tokenizer.tokenize(input: prompt)
        let uncondIDs = tokenizer.tokenize(input: negativePrompt)
        
        let textEmbArray = try MLMultiArray(shape: [2, 768, 1, 77], dataType: .float16)
        let textEmbPtr = textEmbArray.dataPointer.assumingMemoryBound(to: SDInpaintFP16.self)
        
        for (batchIdx, tokenIDs) in [uncondIDs, condIDs].enumerated() {
            let inputIDs = try MLMultiArray(shape: [1, 77], dataType: .float32)
            let p = inputIDs.dataPointer.assumingMemoryBound(to: Float.self)
            for i in 0..<77 { p[i] = Float(tokenIDs[i]) }
            
            let pred = try textEncoder.prediction(from: MLDictionaryFeatureProvider(dictionary: ["input_ids": inputIDs]))
            let lastHidden = pred.featureValue(for: "last_hidden_state")!.multiArrayValue!
            let hPtr = lastHidden.dataPointer.assumingMemoryBound(to: Float.self)
            
            for c in 0..<768 {
                for seq in 0..<77 {
                    let srcIdx = seq * 768 + c
                    let dstIdx = batchIdx * (768 * 77) + c * 77 + seq
                    textEmbPtr[dstIdx] = SDInpaintFP16(hPtr[srcIdx])
                }
            }
        }
        
        // 2. VAE Encoding: Image & Mask at 512x512
        progressHandler?(0.25, "初期画像とマスクを潜在空間へ変換中...")
        let (maskedImgArray, mask64) = try prepareVAEInputs(initImage: initImage, maskImage: maskImage)
        let vaePred = try vaeEncoder.prediction(from: MLDictionaryFeatureProvider(dictionary: ["x": maskedImgArray]))
        let latentOut = vaePred.featureValue(for: "latent")!.multiArrayValue!
        let latentOutPtr = latentOut.dataPointer.assumingMemoryBound(to: Float.self)
        
        var maskedLatents = [SDInpaintFP16](repeating: SDInpaintFP16(0), count: 4 * 64 * 64)
        for c in 0..<4 {
            for yx in 0..<(64 * 64) {
                maskedLatents[c * 64 * 64 + yx] = SDInpaintFP16(latentOutPtr[c * 64 * 64 + yx] * 0.18215)
            }
        }
        
        // 3. Initial Noise
        var s = seed
        func nextRand() -> Float {
            s = s &* 1664525 &+ 1013904223
            let u1 = Float(s) / 4294967296.0
            s = s &* 1664525 &+ 1013904223
            let u2 = Float(s) / 4294967296.0
            let r = sqrt(-2.0 * log(max(1e-7, u1)))
            return r * cos(2.0 * Float.pi * u2)
        }
        
        var latents = [Float](repeating: 0, count: 4 * 64 * 64)
        for i in 0..<latents.count { latents[i] = nextRand() }
        
        var timesteps = [Int]()
        for i in 0..<steps {
            let t = 999.0 - Float(i) * (999.0 / Float(steps - 1))
            timesteps.append(Int(t.rounded()))
        }
        
        // 4. UNet Denoising Loop
        let sampleArray = try MLMultiArray(shape: [2, 9, 64, 64], dataType: .float16)
        let samplePtr = sampleArray.dataPointer.assumingMemoryBound(to: SDInpaintFP16.self)
        let timeArray = try MLMultiArray(shape: [2], dataType: .float16)
        let timePtr = timeArray.dataPointer.assumingMemoryBound(to: SDInpaintFP16.self)
        
        for stepIdx in 0..<steps {
            let pct = 0.30 + (Double(stepIdx) / Double(steps)) * 0.60
            progressHandler?(pct, "Stable Diffusion 逆拡散推論中 (\(stepIdx + 1)/\(steps) steps)...")
            
            let t = timesteps[stepIdx]
            let aCur = alphasCumprod[t]
            let tNext = (stepIdx + 1 < steps) ? timesteps[stepIdx + 1] : 0
            let aNext = (stepIdx + 1 < steps) ? alphasCumprod[tNext] : 1.0
            
            for batch in 0..<2 {
                let bOffset = batch * (9 * 64 * 64)
                for c in 0..<4 {
                    let dst = bOffset + c * 64 * 64
                    let src = c * 64 * 64
                    for i in 0..<(64 * 64) { samplePtr[dst + i] = SDInpaintFP16(latents[src + i]) }
                }
                let maskDst = bOffset + 4 * 64 * 64
                for i in 0..<(64 * 64) { samplePtr[maskDst + i] = mask64[i] }
                for c in 0..<4 {
                    let dst = bOffset + (5 + c) * 64 * 64
                    let src = c * 64 * 64
                    for i in 0..<(64 * 64) { samplePtr[dst + i] = maskedLatents[src + i] }
                }
            }
            timePtr[0] = SDInpaintFP16(Float(t))
            timePtr[1] = SDInpaintFP16(Float(t))
            
            let unetPred = try unet.prediction(from: MLDictionaryFeatureProvider(dictionary: [
                "sample": sampleArray,
                "timestep": timeArray,
                "encoder_hidden_states": textEmbArray
            ]))
            let noisePredArray = unetPred.featureValue(for: "noise_pred")!.multiArrayValue!
            let noisePtr = noisePredArray.dataPointer.assumingMemoryBound(to: Float.self)
            
            let sqrtACur = sqrt(aCur)
            let sqrtOneMinusACur = sqrt(1.0 - aCur)
            let sqrtANext = sqrt(aNext)
            let sqrtOneMinusANext = sqrt(1.0 - aNext)
            
            for i in 0..<(4 * 64 * 64) {
                let nUncond = noisePtr[i]
                let nCond = noisePtr[4 * 64 * 64 + i]
                let nGuided = nUncond + guidanceScale * (nCond - nUncond)
                
                let predX0 = (latents[i] - sqrtOneMinusACur * nGuided) / sqrtACur
                let dirXt = sqrtOneMinusANext * nGuided
                latents[i] = sqrtANext * predX0 + dirXt
            }
        }
        
        // 5. VAE Decode -> [1, 3, 512, 512]
        progressHandler?(0.92, "高精細RGB画像をデコード中...")
        let zArray = try MLMultiArray(shape: [1, 4, 64, 64], dataType: .float16)
        let zPtr = zArray.dataPointer.assumingMemoryBound(to: SDInpaintFP16.self)
        for i in 0..<(4 * 64 * 64) { zPtr[i] = SDInpaintFP16(latents[i] / 0.18215) }
        
        let decPred = try vaeDecoder.prediction(from: MLDictionaryFeatureProvider(dictionary: ["z": zArray]))
        let imgOut = decPred.featureValue(for: "image")!.multiArrayValue!
        let imgPtr = imgOut.dataPointer.assumingMemoryBound(to: Float.self)
        
        var outRGB = [UInt8](repeating: 0, count: 512 * 512 * 4)
        for y in 0..<512 {
            for x in 0..<512 {
                let pixIdx = y * 512 + x
                let r = min(255, max(0, Int(((imgPtr[0 * 512 * 512 + pixIdx] + 1.0) * 127.5).rounded())))
                let g = min(255, max(0, Int(((imgPtr[1 * 512 * 512 + pixIdx] + 1.0) * 127.5).rounded())))
                let b = min(255, max(0, Int(((imgPtr[2 * 512 * 512 + pixIdx] + 1.0) * 127.5).rounded())))
                let dst = pixIdx * 4
                outRGB[dst + 0] = UInt8(r)
                outRGB[dst + 1] = UInt8(g)
                outRGB[dst + 2] = UInt8(b)
                outRGB[dst + 3] = 255
            }
        }
        
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data: &outRGB, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 512 * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        progressHandler?(1.0, "完了")
        return ctx.makeImage()!
    }
    
    private func prepareVAEInputs(initImage: CGImage, maskImage: CGImage) throws -> (MLMultiArray, [SDInpaintFP16]) {
        let cs = CGColorSpaceCreateDeviceRGB()
        var imgPixels = [UInt8](repeating: 0, count: 512 * 512 * 4)
        let imgCtx = CGContext(data: &imgPixels, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 512 * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        imgCtx.interpolationQuality = .high
        imgCtx.draw(initImage, in: CGRect(x: 0, y: 0, width: 512, height: 512))
        
        var maskPixels = [UInt8](repeating: 0, count: 512 * 512 * 4)
        let maskCtx = CGContext(data: &maskPixels, width: 512, height: 512, bitsPerComponent: 8, bytesPerRow: 512 * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        maskCtx.interpolationQuality = .high
        maskCtx.draw(maskImage, in: CGRect(x: 0, y: 0, width: 512, height: 512))
        
        let maskedImgArray = try MLMultiArray(shape: [1, 3, 512, 512], dataType: .float16)
        let mPtr = maskedImgArray.dataPointer.assumingMemoryBound(to: SDInpaintFP16.self)
        
        for y in 0..<512 {
            for x in 0..<512 {
                let idx = y * 512 + x
                let mVal = Float(maskPixels[idx * 4]) / 255.0
                let isMasked = (mVal > 0.5)
                
                let r = isMasked ? 0.0 : ((Float(imgPixels[idx * 4 + 0]) / 127.5) - 1.0)
                let g = isMasked ? 0.0 : ((Float(imgPixels[idx * 4 + 1]) / 127.5) - 1.0)
                let b = isMasked ? 0.0 : ((Float(imgPixels[idx * 4 + 2]) / 127.5) - 1.0)
                
                mPtr[0 * 512 * 512 + idx] = SDInpaintFP16(r)
                mPtr[1 * 512 * 512 + idx] = SDInpaintFP16(g)
                mPtr[2 * 512 * 512 + idx] = SDInpaintFP16(b)
            }
        }
        
        var mask64 = [SDInpaintFP16](repeating: SDInpaintFP16(0), count: 64 * 64)
        for y in 0..<64 {
            for x in 0..<64 {
                let srcY = (y * 512) / 64
                let srcX = (x * 512) / 64
                let mVal = Float(maskPixels[(srcY * 512 + srcX) * 4]) / 255.0
                mask64[y * 64 + x] = (mVal > 0.3) ? SDInpaintFP16(1.0) : SDInpaintFP16(0.0)
            }
        }
        
        return (maskedImgArray, mask64)
    }
}
