import CoreGraphics
import Foundation
import ImageIO
import StereoStudioCore
import UniformTypeIdentifiers
import XCTest
@testable import DepthStereo

final class DepthStereoSmokeTests: XCTestCase {

    override func tearDown() {
        DepthAnythingRunner.shared.clearRestoredProjectDepth()
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeTestColorImage(width: Int, height: Int) throws -> CGImage {
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                rgba[i] = UInt8((x * 255) / max(1, width - 1))
                rgba[i + 1] = UInt8((y * 255) / max(1, height - 1))
                rgba[i + 2] = 128
                rgba[i + 3] = 255
            }
        }
        let cs = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = try XCTUnwrap(CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: bitmapInfo
        ))
        return try XCTUnwrap(ctx.makeImage())
    }

    private func write16BitGrayscalePNG(u16Values: [UInt16], width: Int, height: Int, to url: URL) throws {
        var mutable = u16Values
        let rawData = mutable.withUnsafeMutableBufferPointer { Data(buffer: $0) }
        let provider = try XCTUnwrap(CGDataProvider(data: rawData as CFData))
        let cs = CGColorSpaceCreateDeviceGray()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
        let cgImage = try XCTUnwrap(CGImage(
            width: width,
            height: height,
            bitsPerComponent: 16,
            bitsPerPixel: 16,
            bytesPerRow: width * 2,
            space: cs,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ))
        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImage, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
    }

    private func parseLocalizationStringsFile(at url: URL) throws -> (keys: [String: String], duplicates: [String]) {
        let text = try String(contentsOf: url, encoding: .utf8)
        let pattern = #"^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;"#
        let regex = try NSRegularExpression(pattern: pattern)
        var map: [String: String] = [:]
        var duplicates: [String] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let range = NSRange(rawLine.startIndex..<rawLine.endIndex, in: rawLine)
            guard let match = regex.firstMatch(in: rawLine, range: range),
                  let keyRange = Range(match.range(at: 1), in: rawLine),
                  let valRange = Range(match.range(at: 2), in: rawLine) else {
                continue
            }
            let key = String(rawLine[keyRange])
            let val = String(rawLine[valRange])
            if map[key] != nil {
                duplicates.append(key)
            } else {
                map[key] = val
            }
        }
        return (map, duplicates)
    }

    // MARK: - 1. 16-bit RGB+D Handoff 往復テスト (.depthNearLow 極性 & 16-bit 精度)

    func testRGBD16BitHandoffRoundTripPreservesDepthNearLowPolarityAndPrecision() throws {
        let fm = FileManager.default
        let stagingRoot = fm.temporaryDirectory
            .appendingPathComponent("DepthStereoSmokeTests-Handoff-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stagingRoot) }

        let w = 32
        let h = 24
        let colorCG = try makeTestColorImage(width: w, height: h)

        // 送信元規約: .disparityNearHigh (0.0=奥, 1.0=手前) + 8-bit では潰れる 16-bit 微細ステップを混載
        var srcDisparity = [Float](repeating: 0.0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let idx = y * w + x
                if y == 0 && x < 8 {
                    srcDisparity[idx] = Float(32768 + x * 16) / 65535.0
                } else {
                    srcDisparity[idx] = Float(idx) / Float(max(1, w * h - 1))
                }
            }
        }
        srcDisparity[w * h - 2] = 1.0 // 手前アンカー (.disparityNearHigh)
        srcDisparity[w * h - 1] = 0.0 // 奥アンカー (.disparityNearHigh)

        let pkg = try StudioHandoffManager.writePackage(
            sourceApp: "ViewStereo",
            sourceTitle: "depthstereo_smoke",
            colorImage: colorCG,
            depthValues: srcDisparity,
            depthConvention: .disparityNearHigh,
            stagingRootURL: stagingRoot
        )
        let openURL = try XCTUnwrap(StudioHandoffManager.handoffURL(for: .depthstereo, id: pkg.id))
        let resolvedURL = try XCTUnwrap(StudioHandoffManager.resolveHandoffOpenURLIfApplicable(
            openURL,
            for: .depthstereo,
            stagingRootURL: stagingRoot
        ))
        XCTAssertTrue(RGBDImageCodec.isLikelyRGBDFilename(resolvedURL))

        let split = try XCTUnwrap(RGBDImageCodec.prepareTemporaryRGBDImportIfApplicable(url: resolvedURL))
        defer { try? fm.removeItem(at: split.colorFileURL.deletingLastPathComponent()) }

        let decoded = try XCTUnwrap(DepthAnythingRunner.decodeDisparityFrom16BitPNG(data: split.depth16BitPNG))
        XCTAssertEqual(decoded.width, w)
        XCTAssertEqual(decoded.height, h)
        XCTAssertEqual(decoded.values.count, w * h)

        var maxAbsError: Float = 0.0
        for i in 0..<(w * h) {
            // DepthStereo は .depthNearLow (0.0=手前, 1.0=奥) へ自動変換される
            let expected = 1.0 - srcDisparity[i]
            maxAbsError = max(maxAbsError, abs(decoded.values[i] - expected))
        }
        XCTAssertLessThan(maxAbsError, 1e-4, "16-bit RGB+D Handoff 往復の最大誤差は 1e-4 未満であるべき")

        // .depthNearLow 極性の明示確認
        XCTAssertLessThan(decoded.values[w * h - 2], 0.001, "手前画素は .depthNearLow で 0.0 近傍であるべき")
        XCTAssertGreaterThan(decoded.values[w * h - 1], 0.999, "奥画素は .depthNearLow で 1.0 近傍であるべき")
    }

    // MARK: - 2. loadExternalDepthMap 16-bit 非量子化テスト

    func testLoadExternalDepthMapPreserves16BitGradationWithout8BitQuantization() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory
            .appendingPathComponent("DepthStereoSmokeTests-ExtDepth-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let w = 32
        let h = 16
        let colorCG = try makeTestColorImage(width: w, height: h)

        // 全域に 0 / 65535 の両端アンカーを置き、中間に 8-bit 化すると全て 128 に潰れる 8 段階の 16-bit 微細値を配置
        var u16 = [UInt16](repeating: 32768, count: w * h)
        u16[0] = 0
        u16[1] = 65535
        let fineSteps: [UInt16] = [32768, 32784, 32800, 32816, 32832, 32848, 32864, 32880]
        for (idx, val) in fineSteps.enumerated() {
            u16[w + idx] = val
        }

        let depthURL = tempDir.appendingPathComponent("fine_16bit_depth.png")
        try write16BitGrayscalePNG(u16Values: u16, width: w, height: h, to: depthURL)

        let result = try DepthAnythingRunner.shared.loadExternalDepthMap(from: depthURL, for: colorCG)
        XCTAssertEqual(result.sourceType, .externalDepthMap)
        XCTAssertEqual(result.depthWidth, w)
        XCTAssertEqual(result.depthHeight, h)

        // normalizeDisparityRobust により [0, 1] -> (1 - norm) 反転されるため、微細 8 段階は厳密に単調減少かつ 16-bit 精度で区別される
        let decodedFine = (0..<fineSteps.count).map { result.disparityValues[w + $0] }
        for i in 0..<(fineSteps.count - 1) {
            let delta = decodedFine[i] - decodedFine[i + 1]
            let expectedDelta: Float = 16.0 / 65535.0
            XCTAssertGreaterThan(delta, 1e-4, "8-bit 量子化に潰れず隣接 16-bit 階調差を保持すべき (step \(i))")
            XCTAssertEqual(delta, expectedDelta, accuracy: 5e-5)
        }
        // 全 8 段階が異なる値を保持（8-bit 落ちならユニーク数 1 になる）
        let roundedTo1e5 = Set(decodedFine.map { Int(($0 * 100_000.0).rounded()) })
        XCTAssertEqual(roundedTo1e5.count, fineSteps.count)
    }

    // MARK: - 3. ローカライズ整合スモークテスト（生ファイル重複0 + バンドル両言語解決）

    func testLocalizationStringsHaveNoDuplicateKeysAndResolveImportantKeys() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let enSourceURL = repoRoot.appendingPathComponent("SHARP/en.lproj/Localizable.strings")
        let jaSourceURL = repoRoot.appendingPathComponent("SHARP/ja.lproj/Localizable.strings")

        let enParsed = try parseLocalizationStringsFile(at: enSourceURL)
        let jaParsed = try parseLocalizationStringsFile(at: jaSourceURL)
        XCTAssertTrue(enParsed.duplicates.isEmpty, "en.lproj/Localizable.strings に重複キーがあります: \(enParsed.duplicates)")
        XCTAssertTrue(jaParsed.duplicates.isEmpty, "ja.lproj/Localizable.strings に重複キーがあります: \(jaParsed.duplicates)")
        XCTAssertEqual(Set(enParsed.keys.keys), Set(jaParsed.keys.keys), "EN/JA のキー集合が一致すべき")

        let enBundlePath = try XCTUnwrap(Bundle.main.path(forResource: "en", ofType: "lproj"))
        let jaBundlePath = try XCTUnwrap(Bundle.main.path(forResource: "ja", ofType: "lproj"))
        let enBundle = try XCTUnwrap(Bundle(path: enBundlePath))
        let jaBundle = try XCTUnwrap(Bundle(path: jaBundlePath))

        let requiredKeys = [
            "cancel_button",
            "menu_load_project",
            "menu_save_project",
            "toolbar_zone_project",
        ]
        for key in requiredKeys {
            let enVal = enBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
            let jaVal = jaBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
            XCTAssertNotEqual(enVal, "__MISSING__", "EN バンドルでキー未解決: \(key)")
            XCTAssertNotEqual(jaVal, "__MISSING__", "JA バンドルでキー未解決: \(key)")
            XCTAssertFalse(enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(jaVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertNotEqual(enVal, key)
            XCTAssertNotEqual(jaVal, key)
        }
    }

    // MARK: - 4. 2層 LDI DepthParameters 既定値スモークテスト

    func testTwoLayerLDIDepthParametersDefaultsAndEquality() {
        let defaults = DepthMeshRenderer.DepthParameters()
        XCTAssertEqual(defaults.gamma, 1.0, accuracy: 1e-6)
        XCTAssertEqual(defaults.contrast, 0.0, accuracy: 1e-6)
        XCTAssertEqual(defaults.depthScale, 1.0, accuracy: 1e-6)
        XCTAssertFalse(defaults.invertDepth)
        XCTAssertFalse(defaults.enableEdgeProtection)
        XCTAssertEqual(defaults.edgeProtectionMode, 1, "既定エッジ保護モードは 1 (2層LDIエッジ分離補完) であるべき")
        XCTAssertFalse(defaults.enableAILDIInpainting)
        XCTAssertEqual(defaults.edgeSoftness, 0.35, accuracy: 1e-6)
        XCTAssertTrue(defaults.aspectFillMode)

        var aiEnabled = defaults
        aiEnabled.enableEdgeProtection = true
        aiEnabled.enableAILDIInpainting = true
        XCTAssertNotEqual(defaults, aiEnabled)
    }

    func testResolveEngineStatusReflectsActualLastSourceTypeAndFallback() {
        let matched = DepthAnythingRunner.resolveEngineStatus(
            selectedEngine: .depthPro2Huge,
            isSelectedInstalled: true,
            isAnyInstalled: true,
            hasActiveDepth: true,
            isRestoredFromProject: false,
            lastSourceType: .depthPro2Huge
        )
        XCTAssertEqual(matched.tone, .active)
        XCTAssertTrue(matched.text.contains(DepthAnythingRunner.DepthEngine.depthPro2Huge.shortLabel))

        let fallback = DepthAnythingRunner.resolveEngineStatus(
            selectedEngine: .depthPro2Huge,
            isSelectedInstalled: true,
            isAnyInstalled: true,
            hasActiveDepth: true,
            isRestoredFromProject: false,
            lastSourceType: .depthPro2Large
        )
        XCTAssertEqual(fallback.tone, .fallback)
        XCTAssertTrue(fallback.text.contains(DepthAnythingRunner.DepthSourceType.depthPro2Large.rawValue))

        let notInstalledFallback = DepthAnythingRunner.resolveEngineStatus(
            selectedEngine: .depthPro2Huge,
            isSelectedInstalled: false,
            isAnyInstalled: true,
            hasActiveDepth: true,
            isRestoredFromProject: false,
            lastSourceType: .visionNative
        )
        XCTAssertEqual(notInstalledFallback.tone, .fallback)
        XCTAssertTrue(notInstalledFallback.text.contains(DepthAnythingRunner.DepthSourceType.visionNative.rawValue))

        let restored = DepthAnythingRunner.resolveEngineStatus(
            selectedEngine: .depthPro2Huge,
            isSelectedInstalled: true,
            isAnyInstalled: true,
            hasActiveDepth: true,
            isRestoredFromProject: true,
            lastSourceType: .depthPro2Large
        )
        XCTAssertEqual(restored.tone, .restored)
        XCTAssertTrue(restored.text.contains(DepthAnythingRunner.DepthSourceType.depthPro2Large.rawValue))
    }
}
