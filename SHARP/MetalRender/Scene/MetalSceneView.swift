import SwiftUI
import MetalKit
import UniformTypeIdentifiers
import StereoStudioCore

fileprivate class MetalSaveAccessoryController: NSObject {
    weak var savePanel: NSSavePanel?
    var baseName: String
    private var popUp: NSPopUpButton?

    init(savePanel: NSSavePanel, baseName: String) {
        self.savePanel = savePanel
        self.baseName = baseName
        super.init()
    }

    var selectedIndex: Int {
        return popUp?.indexOfSelectedItem ?? 0
    }

    @objc func formatChanged(_ sender: NSPopUpButton) {
        guard let panel = savePanel else { return }

        let ext: String
        let contentType: UTType

        switch sender.indexOfSelectedItem {
        case 0:
            ext = "png"
            contentType = .png
        case 1:
            ext = "jpg"
            contentType = .jpeg
        case 2:
            ext = "heic"
            if #available(macOS 11.0, *) {
                contentType = .heic
            } else {
                contentType = .png
            }
        case 3:
            ext = "tiff"
            contentType = .tiff
        default:
            ext = "png"
            contentType = .png
        }

        if #available(macOS 11.0, *) {
            panel.allowedContentTypes = [contentType]
        } else {
            panel.allowedFileTypes = [ext]
        }
    }

    func getView() -> NSView {
        let container = NSStackView()
        container.orientation = .horizontal
        container.spacing = 8
        container.alignment = .centerY

        let label = NSTextField(labelWithString: NSLocalizedString("フォーマット:", comment: "Format:"))
        label.isBordered = false
        label.drawsBackground = false
        label.isEditable = false
        container.addArrangedSubview(label)

        let popUpBtn = NSPopUpButton(frame: .zero, pullsDown: false)
        popUpBtn.addItems(withTitles: ["PNG", "JPEG", "HEIC", "TIFF"])
        popUpBtn.target = self
        popUpBtn.action = #selector(formatChanged(_:))
        self.popUp = popUpBtn
        container.addArrangedSubview(popUpBtn)

        container.edgeInsets = NSEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
        return container
    }
}

private class CustomScrollableMTKView: MTKView {
    var onScrollWheel: ((NSEvent) -> Void)?
    var onArrowKeyPan: ((Float, Float) -> Void)?
    var onURLDropped: ((URL) -> Void)?
    var onMouseDown: ((NSEvent) -> Bool)?
    var isTimelineVisible: Bool = false
    var isEyedropperActive: Bool = false {
        didSet {
            window?.invalidateCursorRects(for: self)
        }
    }

    override func resetCursorRects() {
        if isEyedropperActive {
            addCursorRect(bounds, cursor: .crosshair)
        } else {
            super.resetCursorRects()
        }
    }

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: CGRect, device: MTLDevice?) {
        super.init(frame: frameRect, device: device)
        registerForDraggedTypes([.fileURL])
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if let onMouseDown, onMouseDown(event) {
            return
        }
        super.mouseDown(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        if isTimelineVisible {
            let pt = convert(event.locationInWindow, from: nil)
            if pt.y <= 110 {
                super.scrollWheel(with: event)
                return
            }
        }
        onScrollWheel?(event)
    }

    override func keyDown(with event: NSEvent) {
        guard let onArrowKeyPan else {
            super.keyDown(with: event)
            return
        }
        switch event.keyCode {
        case 123: onArrowKeyPan(-MetalSceneConstants.panArrowKeyStep, 0) // left
        case 124: onArrowKeyPan(MetalSceneConstants.panArrowKeyStep, 0)  // right
        case 125: onArrowKeyPan(0, MetalSceneConstants.panArrowKeyStep)  // down
        case 126: onArrowKeyPan(0, -MetalSceneConstants.panArrowKeyStep) // up
        default: super.keyDown(with: event)
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
              let first = urls.first else {
            return []
        }
        let ext = first.pathExtension.lowercased()
        if ext == "ply" || ext == "dstereo" || ext == "splatstereo" || MetalSceneRenderer.isImageFile(first) {
            return .copy
        }
        return []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
              let first = urls.first else {
            return false
        }
        onURLDropped?(first)
        return true
    }
}

struct MetalSceneView: NSViewRepresentable {
    var modelURL: URL?
    var stereoMode: Int
    @Binding var focus: Double
    @Binding var fov: Double
    @Binding var depth: Double
    var isSwapped: Bool
    var roll: Double
    @Binding var cameraX: Double
    @Binding var cameraY: Double
    @Binding var cameraZ: Double
    @Binding var cameraTheta: Double
    @Binding var cameraPhi: Double
    var zoomSensitivity: Double
    @Binding var modelOffsetX: Double
    @Binding var modelOffsetY: Double
    @Binding var modelOffsetZ: Double
    @Binding var modelScale: Double
    var swingPivot: Double
    var isTimelineVisible: Bool
    var stereoBorderSize: Double
    var stereoBorderColor: String
    var dfwMode: Int = 0
    var dfwAmount: Double = 0.03
    var aspectFillMode: Int = 1
    var displayMode: Int = 7
    var depthGamma: Double = 1.0
    var depthContrast: Double = 0.0
    var depthScale: Double = 1.0
    var invertDepth: Bool = false
    var enableEdgeProtection: Bool = false
    var edgeProtectionMode: Int = 1
    var enableAILDIInpainting: Bool = false
    var depthVisualizationMode: Int = 0
    var edgeSoftness: Double = 0.35
    @Binding var popOutRatio: Double
    var isCinemaRigMode: Bool = false
    @Binding var rigInteraxial: Double
    @Binding var rigConvergenceDistance: Double
    var backgroundColor: String
    var backgroundColorBottom: String
    var bgMode: Int
    var brightness: Double
    var contrast: Double
    var restoreBlackPoint: Double
    var lightingEnabled: Bool
    var lightAzimuth: Double
    var lightElevation: Double
    var lightIntensity: Double
    var ambientIntensity: Double
    var shadowContrast: Double
    var cameraPose: CameraPose?
    var bookmarks: [Bookmark]
    @Binding var jumpToBookmark: Bookmark?
    var isPlaying: Bool
    var playbackSpeed: Double
    var selectedBookmarkId: UUID?
    var captureBookmarkSignal: Int
    var autofocusSignal: Int
    var autoDepthBudgetSignal: Int = 0
    var autoViewMatchSignal: Int
    var autoBercovitzSignal: Int = 0
    var matchSubjectSignal: Int = 0

    // Image & Video Export properties
    var saveImageSignal: Int
    var exportSpatialPhoto: Bool
    var exportPortraitPhoto: Bool
    var exportRGBDPhoto: Bool = false
    var exportDepthPhoto: Bool = false
    var imageExportResolution: String
    var customExportImageLongSide: Double
    var isExportingVideo: Bool
    @Binding var exportFrameSignal: Int
    @Binding var exportProgress: Double
    var exportPreset: String
    var exportFPS: Int
    var exportWidth: Double
    var exportHeight: Double
    var isSpatialVideo: Bool
    var exportDepthVideo: Bool = false
    var exportRGBDVideo: Bool = false
    var isLoopSequence: Bool
    var totalSequenceDuration: Double
    var exportRepeats: Int
    var isPivotEyedropperActive: Bool = false
    @Binding var autoSaveEnabled: Bool
    @Binding var isAutoCapturingInitialKeyframe: Bool
    @Binding var isInteracting: Bool

    var onFPSUpdate: ((Int) -> Void)?
    var onBookmarkCaptured: ((Bookmark) -> Void)?
    var onURLDropped: ((URL) -> Void)?
    var onAutoSaveTriggered: (() -> Void)?
    var onPlaybackFinished: (() -> Void)?
    var onPivotSampled: ((Double, CGPoint) -> Void)?

    init(modelURL: URL?,
         stereoMode: Int,
         focus: Binding<Double>,
         fov: Binding<Double>,
         depth: Binding<Double> = .constant(12.0),
         isSwapped: Bool,
         roll: Double = 0.0,
         cameraX: Binding<Double> = .constant(0.0),
         cameraY: Binding<Double> = .constant(0.1),
         cameraZ: Binding<Double> = .constant(-3.0),
         cameraTheta: Binding<Double> = .constant(180.0),
         cameraPhi: Binding<Double> = .constant(90.0),
         zoomSensitivity: Double = 1.0,
         modelOffsetX: Binding<Double> = .constant(0.0),
         modelOffsetY: Binding<Double> = .constant(0.0),
         modelOffsetZ: Binding<Double> = .constant(0.0),
         modelScale: Binding<Double> = .constant(1.0),
         swingPivot: Double = 0.0,
         isTimelineVisible: Bool = false,
         stereoBorderSize: Double = 5.0,
         stereoBorderColor: String = "#000000FF",
         dfwMode: Int = 0,
         dfwAmount: Double = 0.03,
         aspectFillMode: Int = 1,
         displayMode: Int = 7,
         depthGamma: Double = 1.0,
         depthContrast: Double = 0.0,
         depthScale: Double = 1.0,
         invertDepth: Bool = false,
         enableEdgeProtection: Bool = false,
         edgeProtectionMode: Int = 1,
         enableAILDIInpainting: Bool = false,
         depthVisualizationMode: Int = 0,
         edgeSoftness: Double = 0.35,
         popOutRatio: Binding<Double> = .constant(0.0),
         isCinemaRigMode: Bool = false,
         rigInteraxial: Binding<Double> = .constant(64.0),
         rigConvergenceDistance: Binding<Double> = .constant(2.0),
         backgroundColor: String = "#000000FF",
         backgroundColorBottom: String = "#333333FF",
         bgMode: Int = 0,
         brightness: Double = 0.0,
         contrast: Double = 0.0,
         restoreBlackPoint: Double = 0.0,
         lightingEnabled: Bool = false,
         lightAzimuth: Double = 45.0,
         lightElevation: Double = 50.0,
         lightIntensity: Double = 2.10,
         ambientIntensity: Double = 2.20,
         shadowContrast: Double = 2.0,
         cameraPose: CameraPose? = nil,
         autoSaveEnabled: Binding<Bool> = .constant(false),
         bookmarks: [Bookmark] = [],
         jumpToBookmark: Binding<Bookmark?> = .constant(nil),
         isPlaying: Bool = false,
         playbackSpeed: Double = 1.0,
         selectedBookmarkId: UUID? = nil,
         captureBookmarkSignal: Int = 0,
         autofocusSignal: Int = 0,
         autoDepthBudgetSignal: Int = 0,
         autoViewMatchSignal: Int = 0,
         autoBercovitzSignal: Int = 0,
         matchSubjectSignal: Int = 0,
         saveImageSignal: Int = 0,
         exportSpatialPhoto: Bool = false,
         exportPortraitPhoto: Bool = false,
         exportRGBDPhoto: Bool = false,
         exportDepthPhoto: Bool = false,
         imageExportResolution: String = "1080p",
         customExportImageLongSide: Double = 1920.0,
         isExportingVideo: Bool = false,
         exportFrameSignal: Binding<Int> = .constant(0),
         exportProgress: Binding<Double> = .constant(0.0),
         exportPreset: String = "bookmark",
         exportFPS: Int = 60,
         exportWidth: Double = 1920.0,
         exportHeight: Double = 1080.0,
         isSpatialVideo: Bool = false,
         exportDepthVideo: Bool = false,
         exportRGBDVideo: Bool = false,
         isLoopSequence: Bool = true,
         totalSequenceDuration: Double = 5.0,
         exportRepeats: Int = 1,
         isPivotEyedropperActive: Bool = false,
         isAutoCapturingInitialKeyframe: Binding<Bool> = .constant(false),
         isInteracting: Binding<Bool> = .constant(false),
         onFPSUpdate: ((Int) -> Void)? = nil,
         onBookmarkCaptured: ((Bookmark) -> Void)? = nil,
         onURLDropped: ((URL) -> Void)? = nil,
         onAutoSaveTriggered: (() -> Void)? = nil,
         onPlaybackFinished: (() -> Void)? = nil,
         onPivotSampled: ((Double, CGPoint) -> Void)? = nil) {
        self.modelURL = modelURL
        self.stereoMode = stereoMode
        self._focus = focus
        self._fov = fov
        self._depth = depth
        self.isSwapped = isSwapped
        self.roll = roll
        self._cameraX = cameraX
        self._cameraY = cameraY
        self._cameraZ = cameraZ
        self._cameraTheta = cameraTheta
        self._cameraPhi = cameraPhi
        self.zoomSensitivity = zoomSensitivity
        self._modelOffsetX = modelOffsetX
        self._modelOffsetY = modelOffsetY
        self._modelOffsetZ = modelOffsetZ
        self._modelScale = modelScale
        self.swingPivot = swingPivot
        self.isTimelineVisible = isTimelineVisible
        self.stereoBorderSize = stereoBorderSize
        self.stereoBorderColor = stereoBorderColor
        self.dfwMode = dfwMode
        self.dfwAmount = dfwAmount
        self.aspectFillMode = aspectFillMode
        self.displayMode = displayMode
        self.depthGamma = depthGamma
        self.depthContrast = depthContrast
        self.depthScale = depthScale
        self.invertDepth = invertDepth
        self.enableEdgeProtection = enableEdgeProtection
        self.edgeProtectionMode = edgeProtectionMode
        self.enableAILDIInpainting = enableAILDIInpainting
        self.depthVisualizationMode = depthVisualizationMode
        self.edgeSoftness = edgeSoftness
        self._popOutRatio = popOutRatio
        self.isCinemaRigMode = isCinemaRigMode
        self._rigInteraxial = rigInteraxial
        self._rigConvergenceDistance = rigConvergenceDistance
        self.backgroundColor = backgroundColor
        self.backgroundColorBottom = backgroundColorBottom
        self.bgMode = bgMode
        self.brightness = brightness
        self.contrast = contrast
        self.restoreBlackPoint = restoreBlackPoint
        self.lightingEnabled = lightingEnabled
        self.lightAzimuth = lightAzimuth
        self.lightElevation = lightElevation
        self.lightIntensity = lightIntensity
        self.ambientIntensity = ambientIntensity
        self.shadowContrast = shadowContrast
        self.cameraPose = cameraPose
        self._autoSaveEnabled = autoSaveEnabled
        self._isAutoCapturingInitialKeyframe = isAutoCapturingInitialKeyframe
        self._isInteracting = isInteracting
        self.bookmarks = bookmarks
        self._jumpToBookmark = jumpToBookmark
        self.isPlaying = isPlaying
        self.playbackSpeed = playbackSpeed
        self.selectedBookmarkId = selectedBookmarkId
        self.captureBookmarkSignal = captureBookmarkSignal
        self.autofocusSignal = autofocusSignal
        self.autoDepthBudgetSignal = autoDepthBudgetSignal
        self.autoViewMatchSignal = autoViewMatchSignal
        self.autoBercovitzSignal = autoBercovitzSignal
        self.matchSubjectSignal = matchSubjectSignal
        self.saveImageSignal = saveImageSignal
        self.exportSpatialPhoto = exportSpatialPhoto
        self.exportPortraitPhoto = exportPortraitPhoto
        self.exportRGBDPhoto = exportRGBDPhoto
        self.exportDepthPhoto = exportDepthPhoto
        self.imageExportResolution = imageExportResolution
        self.customExportImageLongSide = customExportImageLongSide
        self.isExportingVideo = isExportingVideo
        self._exportFrameSignal = exportFrameSignal
        self._exportProgress = exportProgress
        self.exportPreset = exportPreset
        self.exportFPS = exportFPS
        self.exportWidth = exportWidth
        self.exportHeight = exportHeight
        self.isSpatialVideo = isSpatialVideo
        self.exportDepthVideo = exportDepthVideo
        self.exportRGBDVideo = exportRGBDVideo
        self.isLoopSequence = isLoopSequence
        self.totalSequenceDuration = totalSequenceDuration
        self.exportRepeats = exportRepeats
        self.isPivotEyedropperActive = isPivotEyedropperActive
        self.onFPSUpdate = onFPSUpdate
        self.onBookmarkCaptured = onBookmarkCaptured
        self.onURLDropped = onURLDropped
        self.onAutoSaveTriggered = onAutoSaveTriggered
        self.onPlaybackFinished = onPlaybackFinished
        self.onPivotSampled = onPivotSampled
    }

    @MainActor
    class Coordinator: NSObject, NSGestureRecognizerDelegate {
        var parent: MetalSceneView?
        weak var mtkView: MTKView?
        var renderer: MetalSceneRenderer?
        private var deliveryObserver: NSObjectProtocol?

        func installDeliveryObserverIfNeeded() {
            guard deliveryObserver == nil else { return }
            deliveryObserver = NotificationCenter.default.addObserver(
                forName: .stereoStudioRequestImageDelivery,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let box = notification.object as? SpatialDeliveryCallbackBox else { return }
                Task { @MainActor in
                    self?.exportSnapshotForDelivery(box)
                }
            }
        }

        func exportSnapshotForDelivery(_ box: SpatialDeliveryCallbackBox) {
            guard let parent, let view = mtkView, let renderer, view.window != nil else { return }
            let isSpatialPhotoActive = parent.exportSpatialPhoto && parent.stereoMode != 6 && parent.stereoMode != 7
            let isPortraitPhotoActive = parent.exportPortraitPhoto
            let isDepthPhotoActive = parent.exportDepthPhoto
            let isRGBDPhotoActive = parent.exportRGBDPhoto

            let rawBaseName = AppSettings.shared.currentProjectURL?.deletingPathExtension().lastPathComponent
                ?? parent.modelURL?.deletingPathExtension().lastPathComponent
                ?? "DepthStereo_Output"
            let currentWidth = view.frame.width > 0 ? view.frame.width : 800
            let currentHeight = view.frame.height > 0 ? view.frame.height : 600
            let aspect = currentWidth / currentHeight

            let maxDimension: CGFloat
            let sbsHeight: CGFloat
            if parent.imageExportResolution == "720p" {
                maxDimension = 1280; sbsHeight = 720
            } else if parent.imageExportResolution == "2160p" {
                maxDimension = 3840; sbsHeight = 2160
            } else if parent.imageExportResolution == "custom" {
                maxDimension = CGFloat(parent.customExportImageLongSide)
                let oneEyeAspect = AppSettings.shared.isHalfSBS ? aspect : (aspect / 2.0)
                sbsHeight = (oneEyeAspect >= 1.0) ? round(maxDimension / oneEyeAspect) : maxDimension
            } else {
                maxDimension = 1920; sbsHeight = 1080
            }

            let targetWidth: Int
            let targetHeight: Int
            if parent.stereoMode == 0 {
                targetHeight = Int(sbsHeight)
                targetWidth = Int(round(sbsHeight * aspect))
            } else if aspect >= 1.0 {
                targetWidth = Int(maxDimension)
                targetHeight = Int(round(maxDimension / aspect))
            } else {
                targetWidth = Int(round(maxDimension * aspect))
                targetHeight = Int(maxDimension)
            }
            let finalW = max(16, targetWidth - (targetWidth % 2))
            let finalH = max(16, targetHeight - (targetHeight % 2))

            do {
                if isSpatialPhotoActive {
                    let singleAspect = (parent.stereoMode == 0) ? (aspect / 2.0) : aspect
                    let tw = singleAspect >= 1.0 ? Int(maxDimension) : Int(round(maxDimension * singleAspect))
                    let th = singleAspect >= 1.0 ? Int(round(maxDimension / singleAspect)) : Int(maxDimension)
                    let spatialW = max(16, tw - (tw % 16))
                    let spatialH = max(16, th - (th % 16))
                    let snapshot = renderer.renderSnapshot(targetSize: CGSize(width: spatialW, height: spatialH), isSpatial: true)
                    let actualAspect = Double(spatialW) / Double(max(1, spatialH))
                    let fovDegrees = 2.0 * atan(tan(renderer.fovy.radians * 0.5) * actualAspect) * 180.0 / .pi
                    let dltx = 60.0 + Double(renderer.effectiveFocus) + Double(renderer.depth - 30.0) * (16.0 / 8.0)
                    let baselineMM = 65.0 * (dltx / 60.0)
                    guard let leftCG = snapshot.leftEye?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                          let rightCG = snapshot.rightEye?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                        box.fail(SpatialDeliveryError.photoLibrarySaveFailed("Failed to capture stereo eyes."))
                        return
                    }
                    let tempURL = try SpatialDeliveryService.makeTemporaryDeliveryURL(filename: "\(rawBaseName)_spatial", ext: "heic")
                    DispatchQueue.global(qos: .userInitiated).async {
                        let ok = SpatialPhotoExporter.export(
                            leftImage: leftCG, rightImage: rightCG, to: tempURL,
                            fovHorizontalDegrees: CGFloat(fovDegrees), baselineMM: CGFloat(baselineMM), disparityAdjustment: 0.0
                        )
                        Task { @MainActor in
                            if ok {
                                box.succeed([SpatialDeliveryItem(url: tempURL, kind: .spatialPhoto, isTemporaryFile: true)])
                            } else {
                                try? FileManager.default.removeItem(at: tempURL)
                                box.fail(SpatialDeliveryError.photoLibrarySaveFailed("Failed to encode spatial HEIC."))
                            }
                        }
                    }
                } else if isPortraitPhotoActive {
                    let snapshot = renderer.renderPortraitSnapshot(targetSize: CGSize(width: 4032, height: 3024))
                    guard let colorCG = snapshot.color?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                          let depthCG = snapshot.depth?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                        box.fail(SpatialDeliveryError.photoLibrarySaveFailed("Failed to capture portrait depth."))
                        return
                    }
                    let tempURL = try SpatialDeliveryService.makeTemporaryDeliveryURL(filename: "\(rawBaseName)_portrait", ext: "heic")
                    DispatchQueue.global(qos: .userInitiated).async {
                        let ok = PortraitPhotoExporter.export(colorImage: colorCG, depthImage: depthCG, to: tempURL)
                        Task { @MainActor in
                            if ok {
                                box.succeed([SpatialDeliveryItem(url: tempURL, kind: .image, isTemporaryFile: true)])
                            } else {
                                try? FileManager.default.removeItem(at: tempURL)
                                box.fail(SpatialDeliveryError.photoLibrarySaveFailed("Failed to encode portrait HEIC."))
                            }
                        }
                    }
                } else if isDepthPhotoActive || isRGBDPhotoActive {
                    let snapshot = renderer.renderViewpointSnapshot(targetSize: CGSize(width: finalW, height: finalH))
                    let targetImg = isDepthPhotoActive ? snapshot.depth : snapshot.rgbd
                    guard let img = targetImg,
                          let tiff = img.tiffRepresentation,
                          let rep = NSBitmapImageRep(data: tiff),
                          let png = rep.representation(using: .png, properties: [:]) else {
                        box.fail(SpatialDeliveryError.photoLibrarySaveFailed("Failed to render depth/RGBD snapshot."))
                        return
                    }
                    let tempURL = try SpatialDeliveryService.makeTemporaryDeliveryURL(filename: "\(rawBaseName)_\(isDepthPhotoActive ? "depth" : "rgbd")", ext: "png")
                    try png.write(to: tempURL)
                    box.succeed([SpatialDeliveryItem(url: tempURL, kind: .image, isTemporaryFile: true)])
                } else {
                    let snapshot = renderer.renderSnapshot(targetSize: CGSize(width: finalW, height: finalH), isSpatial: false)
                    guard let img = snapshot.image,
                          let tiff = img.tiffRepresentation,
                          let rep = NSBitmapImageRep(data: tiff),
                          let png = rep.representation(using: .png, properties: [:]) else {
                        box.fail(SpatialDeliveryError.photoLibrarySaveFailed("Failed to render snapshot image."))
                        return
                    }
                    let tempURL = try SpatialDeliveryService.makeTemporaryDeliveryURL(filename: rawBaseName, ext: "png")
                    try png.write(to: tempURL)
                    box.succeed([SpatialDeliveryItem(url: tempURL, kind: .image, isTemporaryFile: true)])
                }
            } catch {
                box.fail(error)
            }
        }
        var lastJumpedBookmarkId: UUID?
        var lastSelectedBookmarkId: UUID?
        var lastCaptureSignal: Int = 0
        var lastAutofocusSignal: Int = 0
        var lastAutoDepthBudgetSignal: Int = 0
        var lastAutoViewMatchSignal: Int = 0
        var lastAutoBercovitzSignal: Int = 0
        var lastMatchSubjectSignal: Int = 0
        var lastIsPlaying: Bool = false
        var lastProcessedSaveImageID: Int = 0
        var lastProcessedExportFrameID: Int = 0
        var wasExportingVideo: Bool = false
        var lastSyncedTheta: Double = -9999.0
        var lastSyncedPhi: Double = -9999.0
        var lastSyncedSwingPivot: Double = -9999.0
        var lastPopOutRatio: Double? = nil
        var lastDepth: Double? = nil
        var lastRigInteraxial: Double? = nil
        var lastRigConvergenceDistance: Double? = nil
        var isSyncingProperties: Bool = false
        var isInteracting: Bool = false
        var loadedModelURL: URL?
        var isLoadingModel: Bool = false
        var hasAutoCapturedInitial: Bool = false
        var scrollDebounceTimer: Timer? = nil
        static var globalIsPromptingForSave: Bool = false
        static var lastPromptTime: TimeInterval = 0
        fileprivate var saveAccessoryController: MetalSaveAccessoryController?
        var panNotificationObservers: [NSObjectProtocol] = []

        deinit {
            if let observer = deliveryObserver {
                NotificationCenter.default.removeObserver(observer)
            }
            for obs in panNotificationObservers {
                NotificationCenter.default.removeObserver(obs)
            }
        }

        func updateCameraPositionFromSpherical(
            renderer: MetalSceneRenderer,
            theta: Double,
            phi: Double,
            swingPivot: Double = 0.0
        ) {
            let tgt = renderer.customCameraTarget ?? SIMD3<Float>(renderer.panX, renderer.panY, 0)
            let pos = renderer.customCameraPosition ?? SIMD3<Float>(renderer.panX, renderer.panY, -renderer.distance)
            let relOld = pos - tgt
            let distance = max(0.1, length(relOld))
            let uOld = length(relOld) > 0.0001 ? (relOld / length(relOld)) : SIMD3<Float>(0, 0, -1)

            let s = Float(swingPivot)
            let pivotDist: Float = (s >= 0.0) ? (powf(s, 1.3) * distance * 2.5) : (max(-1.0, s) * 0.7 * distance)

            // 現在の視線方向上の支点 (pivotTarget) を基準に回転する
            let pivotTarget = tgt - pivotDist * uOld

            let thetaRad = Float(theta * .pi / 180.0)
            let phiRad = Float(phi * .pi / 180.0)
            let sinPhi = sinf(phiRad)
            let uNew = SIMD3<Float>(
                sinPhi * sinf(thetaRad),
                cosf(phiRad),
                sinPhi * cosf(thetaRad)
            )

            let newTarget = pivotTarget + pivotDist * uNew
            let newPos = newTarget + distance * uNew

            renderer.customCameraPosition = newPos
            renderer.customCameraTarget = newTarget
            let radRoll = renderer.roll * Float.pi / 180.0
            renderer.customCameraUp = SIMD3<Float>(sinf(radRoll), -cosf(radRoll), 0.0)

            let initialPhi = 90.0
            renderer.yaw = Angle(degrees: theta - 180.0)
            renderer.pitch = Angle(degrees: phi - initialPhi)
        }

        @objc func handlePan(_ recognizer: NSPanGestureRecognizer) {
            guard let parent = self.parent, let renderer = self.renderer else { return }
            let state = recognizer.state
            if state == .began {
                isInteracting = true
                DispatchQueue.main.async { [weak self] in
                    self?.parent?.isInteracting = true
                }
            } else if state == .ended || state == .cancelled {
                isInteracting = false
                DispatchQueue.main.async { [weak self] in
                    self?.parent?.isInteracting = false
                }
                if parent.autoSaveEnabled {
                    parent.onAutoSaveTriggered?()
                }
            }
            guard state == .began || state == .changed else { return }
            let translation = recognizer.translation(in: recognizer.view)
            let vHeight = Float(recognizer.view?.bounds.height ?? 600.0)

            let modifiers = NSApp.currentEvent?.modifierFlags ?? []

            // A) Commandキー押下中（またはOption+Command）: トラックパッド/1ボタンマウス向けのパン操作 (Pan)
            if modifiers.contains(.command) {
                renderer.pan(deltaX: Float(translation.x), deltaY: -Float(translation.y), viewHeight: vHeight)
                let camState = renderer.currentCameraState
                DispatchQueue.main.async { [weak self] in
                    self?.parent?.cameraX = camState.x
                    self?.parent?.cameraY = camState.y
                    self?.parent?.cameraZ = camState.z
                }
                recognizer.setTranslation(.zero, in: recognizer.view)
                return
            }

            // B) Shiftキー押下中: マニュアル準拠のライティング直感操作 (Shift + 左ドラッグ)
            if modifiers.contains(.shift) && !modifiers.contains(.option) {
                let deltaAzimuth = Double(translation.x) * 0.4
                let deltaElevation = -Double(translation.y) * 0.4
                var newAzimuth = (AppSettings.shared.lightAzimuth + deltaAzimuth).truncatingRemainder(dividingBy: 360.0)
                if newAzimuth < 0 { newAzimuth += 360.0 }
                let newElevation = max(0.0, min(90.0, AppSettings.shared.lightElevation + deltaElevation))

                AppSettings.shared.lightAzimuth = newAzimuth
                AppSettings.shared.lightElevation = newElevation
                if !AppSettings.shared.lightingEnabled {
                    AppSettings.shared.lightingEnabled = true
                }
                renderer.lightingEnabled = true
                renderer.lightAzimuth = newAzimuth
                renderer.lightElevation = newElevation
                renderer.metalKitView.needsDisplay = true
                recognizer.setTranslation(.zero, in: recognizer.view)
                return
            }

            // C) 通常のオービット回転 (Orbit with Swing Pivot)
            renderer.orbit(deltaX: Float(translation.x), deltaY: -Float(translation.y), viewHeight: vHeight, swingPivot: Float(parent.swingPivot))
            let camState = renderer.currentCameraState
            self.lastSyncedTheta = camState.theta
            self.lastSyncedPhi = camState.phi
            self.lastSyncedSwingPivot = parent.swingPivot

            DispatchQueue.main.async { [weak self] in
                self?.parent?.cameraTheta = camState.theta
                self?.parent?.cameraPhi = camState.phi
                self?.parent?.cameraX = camState.x
                self?.parent?.cameraY = camState.y
                self?.parent?.cameraZ = camState.z
            }
            recognizer.setTranslation(.zero, in: recognizer.view)
        }

        @objc func handleRightPan(_ recognizer: NSPanGestureRecognizer) {
            guard let parent = self.parent, let renderer = self.renderer else { return }
            let state = recognizer.state
            if state == .began {
                isInteracting = true
                DispatchQueue.main.async { [weak self] in
                    self?.parent?.isInteracting = true
                }
            } else if state == .ended || state == .cancelled {
                isInteracting = false
                DispatchQueue.main.async { [weak self] in
                    self?.parent?.isInteracting = false
                }
                if parent.autoSaveEnabled {
                    parent.onAutoSaveTriggered?()
                }
            }
            guard state == .began || state == .changed else { return }
            let translation = recognizer.translation(in: recognizer.view)
            let vHeight = Float(recognizer.view?.bounds.height ?? 600.0)

            // Pan camera, matching OrbitControls3d _pan() exactly (invert Y for AppKit Y-up coordinate system)
            renderer.pan(deltaX: Float(translation.x), deltaY: -Float(translation.y), viewHeight: vHeight)
            let camState = renderer.currentCameraState

            DispatchQueue.main.async { [weak self] in
                self?.parent?.cameraX = camState.x
                self?.parent?.cameraY = camState.y
                self?.parent?.cameraZ = camState.z
            }
            recognizer.setTranslation(.zero, in: recognizer.view)
        }

        @objc func handleMagnification(_ recognizer: NSMagnificationGestureRecognizer) {
            guard let parent = self.parent, let renderer = self.renderer else { return }
            let state = recognizer.state
            if state == .began {
                isInteracting = true
                DispatchQueue.main.async { [weak self] in
                    self?.parent?.isInteracting = true
                }
            } else if state == .ended || state == .cancelled {
                isInteracting = false
                DispatchQueue.main.async { [weak self] in
                    self?.parent?.isInteracting = false
                }
                if parent.autoSaveEnabled {
                    parent.onAutoSaveTriggered?()
                }
            }
            guard state == .changed else { return }
            let mag = Double(recognizer.magnification)
            let factor = 1.0 - mag
            var newFov = parent.fov * factor
            newFov = min(62.5, max(5.0, newFov))

            renderer.fovy = Angle(degrees: newFov)
            renderer.metalKitView.needsDisplay = true
            recognizer.magnification = 0

            // 物理シネマリグの焦点距離 (rigFocalLength) を即時同期
            AppSettings.shared.rigFocalLength = StereoErgonomics.focalLengthMmFromFovDegrees(newFov)

            DispatchQueue.main.async { [weak self] in
                self?.parent?.fov = newFov
            }
        }

        func promptForImageSave(parent: MetalSceneView, view: MTKView) {
            guard let renderer = self.renderer else { return }
            let savePanel = NSSavePanel()
            let isSpatialPhotoActive = parent.exportSpatialPhoto
            let isPortraitPhotoActive = parent.exportPortraitPhoto
            let isRGBDPhotoActive = parent.exportRGBDPhoto
            let isDepthPhotoActive = parent.exportDepthPhoto

            let baseName = AppSettings.shared.currentProjectURL?.deletingPathExtension().lastPathComponent ?? parent.modelURL?.deletingPathExtension().lastPathComponent ?? "capture"

            let suffix: String
            if isSpatialPhotoActive {
                suffix = "_spatial"
            } else if isPortraitPhotoActive {
                suffix = "_portrait"
            } else if isDepthPhotoActive {
                suffix = "_view_depth"
            } else if isRGBDPhotoActive {
                suffix = "_view_rgbd"
            } else {
                let baseSuffix: String
                switch parent.stereoMode {
                case 0: baseSuffix = AppSettings.shared.isHalfSBS ? "_hsbs" : "_sbs"
                case 1: baseSuffix = "_lrrl"
                case 2: baseSuffix = "_ana_dubois"
                case 3: baseSuffix = "_ana_color"
                case 4: baseSuffix = "_ana_gray"
                case 5: baseSuffix = "_intl"
                case 7: baseSuffix = "_depth"
                default: baseSuffix = "_2d"
                }
                suffix = baseSuffix + (parent.isSwapped ? "_x" : "")
            }

            if isSpatialPhotoActive || isPortraitPhotoActive {
                if #available(macOS 11.0, *) {
                    savePanel.allowedContentTypes = [.heic]
                } else {
                    savePanel.allowedFileTypes = ["heic"]
                }
                savePanel.nameFieldStringValue = baseName + suffix + ".heic"
                self.saveAccessoryController = nil
                savePanel.accessoryView = nil
            } else if isDepthPhotoActive || isRGBDPhotoActive {
                if #available(macOS 11.0, *) {
                    savePanel.allowedContentTypes = [.png]
                } else {
                    savePanel.allowedFileTypes = ["png"]
                }
                savePanel.nameFieldStringValue = baseName + suffix + ".png"
                self.saveAccessoryController = nil
                savePanel.accessoryView = nil
            } else {
                if #available(macOS 11.0, *) {
                    savePanel.allowedContentTypes = [.png]
                } else {
                    savePanel.allowedFileTypes = ["png"]
                }
                savePanel.nameFieldStringValue = baseName + suffix + ".png"

                let controller = MetalSaveAccessoryController(savePanel: savePanel, baseName: baseName + suffix)
                self.saveAccessoryController = controller
                savePanel.accessoryView = controller.getView()
            }

            let currentWidth = view.frame.width > 0 ? view.frame.width : 800
            let currentHeight = view.frame.height > 0 ? view.frame.height : 600
            let aspect = currentWidth / currentHeight

            let selectedRes = parent.imageExportResolution
            let maxDimension: CGFloat
            let sbsHeight: CGFloat
            if selectedRes == "720p" {
                maxDimension = 1280
                sbsHeight = 720
            } else if selectedRes == "2160p" {
                maxDimension = 3840
                sbsHeight = 2160
            } else if selectedRes == "custom" {
                maxDimension = CGFloat(parent.customExportImageLongSide)
                let oneEyeAspect = aspect / 2.0
                sbsHeight = (oneEyeAspect >= 1.0) ? round(maxDimension / oneEyeAspect) : maxDimension
            } else {
                maxDimension = 1920
                sbsHeight = 1080
            }

            let targetWidth: Int
            let targetHeight: Int
            if parent.stereoMode == 0 {
                targetHeight = Int(sbsHeight)
                targetWidth = Int(round(sbsHeight * aspect))
            } else {
                if aspect >= 1.0 {
                    targetWidth = Int(maxDimension)
                    targetHeight = Int(round(maxDimension / aspect))
                } else {
                    targetWidth = Int(round(maxDimension * aspect))
                    targetHeight = Int(maxDimension)
                }
            }
            let finalTargetWidth = targetWidth - (targetWidth % 2)
            let finalTargetHeight = targetHeight - (targetHeight % 2)

            savePanel.begin { [weak self] response in
                savePanel.orderOut(nil)
                Coordinator.globalIsPromptingForSave = false

                guard let self = self, response == .OK, let fileUrl = savePanel.url else {
                    self?.saveAccessoryController = nil
                    return
                }

                let formatIndex: Int
                if isSpatialPhotoActive {
                    formatIndex = 4
                } else if isPortraitPhotoActive {
                    formatIndex = 5
                } else {
                    formatIndex = self.saveAccessoryController?.selectedIndex ?? 0
                }
                self.saveAccessoryController = nil

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if formatIndex == 4 {
                        // Spatial Photo (HEIC)
                        let singleAspect = (parent.stereoMode == 0) ? (aspect / 2.0) : aspect
                        let tw: Int
                        let th: Int
                        if singleAspect >= 1.0 {
                            tw = Int(maxDimension)
                            th = Int(round(maxDimension / singleAspect))
                        } else {
                            tw = Int(round(maxDimension * singleAspect))
                            th = Int(maxDimension)
                        }
                        // HEVC hardware encoder requires width and height to be multiples of 16 for stability
                        let spatialW = max(16, tw - (tw % 16))
                        let spatialH = max(16, th - (th % 16))

                        let snapshot = renderer.renderSnapshot(targetSize: CGSize(width: spatialW, height: spatialH), isSpatial: true)
                        // Calculate Horizontal FOV matching WebGL/Three.js StereoCamera2
                        let actualAspect = Double(spatialW) / Double(max(1, spatialH))
                        let fovDegrees = 2.0 * atan(tan(renderer.fovy.radians * 0.5) * actualAspect) * 180.0 / .pi
                        // Baseline (dltx mapped to approx 65mm) matching WebGL
                        let dltx = 60.0 + Double(renderer.effectiveFocus) + Double(renderer.depth - 30.0) * (16.0 / 8.0)
                        let baselineMM = 65.0 * (dltx / 60.0)

                        if let leftCG = snapshot.leftEye?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                           let rightCG = snapshot.rightEye?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                            DispatchQueue.global(qos: .userInitiated).async {
                                let success = SpatialPhotoExporter.export(
                                    leftImage: leftCG,
                                    rightImage: rightCG,
                                    to: fileUrl,
                                    fovHorizontalDegrees: CGFloat(fovDegrees),
                                    baselineMM: CGFloat(baselineMM),
                                    disparityAdjustment: 0.0
                                )
                                print("[Metal-Save] Spatial photo export \(success ? "succeeded" : "failed"): \(fileUrl.path)")
                            }
                        }
                    } else if formatIndex == 5 {
                        // Portrait Photo (HEIC with depth)
                        // Apple Portrait Photo の標準規格（4:3 アスペクト比：4032x3024）で直接レンダリング。
                        // これにより、ウィンドウ比率の相違による上下クロップ（頭の見切れや下部の黒帯）を完全防止する。
                        let portraitW = 4032
                        let portraitH = 3024

                        let snapshot = renderer.renderPortraitSnapshot(targetSize: CGSize(width: portraitW, height: portraitH))
                        if let colorCG = snapshot.color?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                           let depthCG = snapshot.depth?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                            DispatchQueue.global(qos: .userInitiated).async {
                                let success = PortraitPhotoExporter.export(
                                    colorImage: colorCG,
                                    depthImage: depthCG,
                                    to: fileUrl
                                )
                                print("[Metal-Save] Portrait photo export \(success ? "succeeded" : "failed"): \(fileUrl.path)")
                            }
                        } else {
                            print("[Metal-Save] ❌ Failed to get portrait color/depth images")
                        }
                    } else if isDepthPhotoActive {
                        // Viewpoint Depth Photo (Grayscale 8-bit PNG)
                        let snapshot = renderer.renderViewpointSnapshot(targetSize: CGSize(width: finalTargetWidth, height: finalTargetHeight))
                        if let depthImg = snapshot.depth,
                           let tiff = depthImg.tiffRepresentation,
                           let rep = NSBitmapImageRep(data: tiff),
                           let png = rep.representation(using: .png, properties: [:]) {
                            do {
                                try png.write(to: fileUrl)
                                print("[Metal-Save] ✅ Viewpoint Depth photo saved: \(fileUrl.path)")
                            } catch {
                                print("[Metal-Save] ❌ Failed to write viewpoint depth: \(error)")
                            }
                        } else {
                            print("[Metal-Save] ❌ Failed to get viewpoint depth snapshot")
                        }
                    } else if isRGBDPhotoActive {
                        // Viewpoint RGB+D Photo (Side-by-Side PNG: Color on Left, Depth on Right)
                        let snapshot = renderer.renderViewpointSnapshot(targetSize: CGSize(width: finalTargetWidth, height: finalTargetHeight))
                        if let rgbdImg = snapshot.rgbd,
                           let tiff = rgbdImg.tiffRepresentation,
                           let rep = NSBitmapImageRep(data: tiff),
                           let png = rep.representation(using: .png, properties: [:]) {
                            do {
                                try png.write(to: fileUrl)
                                print("[Metal-Save] ✅ Viewpoint RGB+D photo saved: \(fileUrl.path)")
                            } catch {
                                print("[Metal-Save] ❌ Failed to write viewpoint RGB+D: \(error)")
                            }
                        } else {
                            print("[Metal-Save] ❌ Failed to get viewpoint RGB+D snapshot")
                        }
                    } else {
                        // Standard image (PNG / JPEG / HEIC / TIFF)
                        let snapshot = renderer.renderSnapshot(targetSize: CGSize(width: finalTargetWidth, height: finalTargetHeight), isSpatial: false)
                        if let img = snapshot.image {
                            self.processAndSaveImage(img, to: fileUrl, formatIndex: formatIndex)
                        }
                    }
                }
            }
        }

        func processAndSaveImage(_ image: NSImage, to fileUrl: URL, formatIndex: Int) {
            guard let tiffData = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiffData) else { return }

            var dataToWrite: Data? = nil
            switch formatIndex {
            case 0:
                dataToWrite = bitmap.representation(using: .png, properties: [:])
            case 1:
                dataToWrite = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 1.0])
            case 2:
                guard let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 1.0]),
                      let opaqueBitmap = NSBitmapImageRep(data: jpegData),
                      let cgImage = opaqueBitmap.cgImage else { return }
                let mutableData = NSMutableData()
                if let destination = CGImageDestinationCreateWithData(mutableData, UTType.heic.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(destination, cgImage, nil)
                    if CGImageDestinationFinalize(destination) {
                        dataToWrite = mutableData as Data
                    }
                }
            case 3:
                dataToWrite = bitmap.representation(using: .tiff, properties: [:])
            default:
                dataToWrite = bitmap.representation(using: .png, properties: [:])
            }

            if let data = dataToWrite {
                do {
                    try data.write(to: fileUrl)
                    print("[Metal-Save] ✅ Image saved: \(fileUrl.path)")
                } catch {
                    print("[Metal-Save] ❌ Save failed: \(error)")
                }
            }
        }

        func renderVideoFrame(parent: MetalSceneView) {
            guard let renderer = self.renderer else {
                print("[MetalSceneView] ❌ renderVideoFrame failed: renderer is nil")
                return
            }

            print("[MetalSceneView] 🎬 renderVideoFrame: signal=\(parent.exportFrameSignal), progress=\(parent.exportProgress), bookmarks=\(parent.bookmarks.count), size=\(parent.exportWidth)x\(parent.exportHeight), isSpatial=\(parent.isSpatialVideo)")

            // Evaluate animation at current export progress
            let effectiveBookmarks: [Bookmark] = {
                if !parent.bookmarks.isEmpty {
                    return parent.bookmarks
                }
                let curPos = renderer.customCameraPosition ?? SIMD3<Float>(renderer.panX, renderer.panY, -renderer.distance)
                let curTarget = renderer.customCameraTarget ?? SIMD3<Float>(renderer.panX, renderer.panY, 0)
                let curUp = renderer.customCameraUp ?? SIMD3<Float>(0, -1, 0)
                let oneCycleDur = parent.totalSequenceDuration / max(1.0, parent.isLoopSequence ? Double(parent.exportRepeats) : 1.0)
                return [Bookmark(
                    id: UUID(),
                    position: [Double(curPos.x), Double(curPos.y), Double(curPos.z)],
                    target: [Double(curTarget.x), Double(curTarget.y), Double(curTarget.z)],
                    up: [Double(curUp.x), Double(curUp.y), Double(curUp.z)],
                    fov: renderer.fovy.degrees,
                    roll: Double(renderer.roll),
                    focus: Double(renderer.focus),
                    depth: Double(renderer.depth),
                    duration: oneCycleDur,
                    videoPreset: parent.exportPreset,
                    swingPivot: parent.swingPivot,
                    stereoPopOutRatio: Double(renderer.popOutRatio)
                )]
            }()

            let totalDuration = parent.totalSequenceDuration
            let progressTime = parent.exportProgress * max(0.001, totalDuration)
            let state = BookmarkAnimationEngine.evaluate(at: progressTime, bookmarks: effectiveBookmarks, isLoop: parent.isLoopSequence)

            renderer.customCameraPosition = state.position
            renderer.customCameraTarget = state.target
            renderer.customCameraUp = state.up
            renderer.fovy = Angle(degrees: Double(state.fov))
            renderer.focus = state.focus
            renderer.depth = state.depth
            renderer.brightness = state.brightness
            renderer.contrast = state.contrast
            renderer.restoreBlackPoint = state.restoreBlackPoint
            renderer.lightingEnabled = state.lightingEnabled
            renderer.lightAzimuth = state.lightAzimuth
            renderer.lightElevation = state.lightElevation
            renderer.lightIntensity = state.lightIntensity
            renderer.ambientIntensity = state.ambientIntensity
            renderer.shadowContrast = state.shadowContrast
            renderer.modelOffsetX = state.modelOffsetX
            renderer.modelOffsetY = state.modelOffsetY
            renderer.modelOffsetZ = state.modelOffsetZ
            renderer.modelScale = state.modelScale

            let targetSize = CGSize(width: parent.exportWidth, height: parent.exportHeight)
            let snapshot = renderer.renderSnapshot(targetSize: targetSize, isSpatial: parent.isSpatialVideo)

            // CRITICAL: Post notifications asynchronously on main thread so that
            // SwiftUI's updateNSView cycle completes cleanly before the sheet modifies state.
            DispatchQueue.main.async {
                if parent.exportDepthVideo {
                    // デプス動画 (Z-Depth): 現在のカメラ視点のアニメーション深度パス単体
                    let (_, depthImg) = renderer.renderPortraitSnapshot(targetSize: targetSize)
                    if let img = depthImg {
                        print("[MetalSceneView] 📸 Notification posted: FrameCaptured (Depth pass, frameSignal: \(parent.exportFrameSignal))")
                        NotificationCenter.default.post(name: NSNotification.Name("FrameCaptured"), object: img)
                    } else {
                        print("[MetalSceneView] ❌ Depth snapshot frame is nil")
                    }
                } else if parent.exportRGBDVideo {
                    // RGB+D動画: 左にカラー、右に深度のSide-by-Side動画
                    let singleSize = CGSize(width: targetSize.width / 2.0, height: targetSize.height)
                    let (colorImg, depthImg) = renderer.renderPortraitSnapshot(targetSize: singleSize)
                    let combinedImage: NSImage?
                    if let color = colorImg, let depth = depthImg {
                        let fullImg = NSImage(size: targetSize)
                        fullImg.lockFocus()
                        color.draw(in: NSRect(x: 0, y: 0, width: singleSize.width, height: singleSize.height),
                                   from: NSRect(origin: .zero, size: color.size),
                                   operation: .copy,
                                   fraction: 1.0)
                        depth.draw(in: NSRect(x: singleSize.width, y: 0, width: singleSize.width, height: singleSize.height),
                                   from: NSRect(origin: .zero, size: depth.size),
                                   operation: .copy,
                                   fraction: 1.0)
                        fullImg.unlockFocus()
                        combinedImage = fullImg
                    } else {
                        combinedImage = nil
                    }

                    if let img = combinedImage {
                        print("[MetalSceneView] 📸 Notification posted: FrameCaptured (RGB+D, frameSignal: \(parent.exportFrameSignal))")
                        NotificationCenter.default.post(name: NSNotification.Name("FrameCaptured"), object: img)
                    } else {
                        print("[MetalSceneView] ❌ RGBD combined frame is nil")
                    }
                } else if parent.isSpatialVideo {
                    if let left = snapshot.leftEye, let right = snapshot.rightEye {
                        print("[MetalSceneView] 📸 Notification posted: SpatialFrameCaptured (frameSignal: \(parent.exportFrameSignal))")
                        NotificationCenter.default.post(name: NSNotification.Name("SpatialFrameCaptured"), object: [left, right])
                    } else {
                        print("[MetalSceneView] ❌ Spatial snapshot frames are nil")
                    }
                } else {
                    if let img = snapshot.image {
                        print("[MetalSceneView] 📸 Notification posted: FrameCaptured (frameSignal: \(parent.exportFrameSignal), size: \(img.size))")
                        NotificationCenter.default.post(name: NSNotification.Name("FrameCaptured"), object: img)
                    } else {
                        print("[MetalSceneView] ❌ Snapshot image is nil")
                    }
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> MTKView {
        let metalKitView = CustomScrollableMTKView()

        if let metalDevice = MTLCreateSystemDefaultDevice() {
            metalKitView.device = metalDevice
        }

        let renderer = MetalSceneRenderer(metalKitView)
        updateRendererProperties(renderer)
        renderer?.onFPSUpdate = onFPSUpdate
        context.coordinator.renderer = renderer
        context.coordinator.parent = self
        context.coordinator.mtkView = metalKitView
        context.coordinator.installDeliveryObserverIfNeeded()
        context.coordinator.lastCaptureSignal = captureBookmarkSignal
        context.coordinator.lastProcessedSaveImageID = saveImageSignal
        context.coordinator.lastProcessedExportFrameID = -1
        metalKitView.delegate = renderer

        let panRecognizer = NSPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        panRecognizer.delegate = context.coordinator
        metalKitView.addGestureRecognizer(panRecognizer)

        let rightPanRecognizer = NSPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleRightPan(_:)))
        rightPanRecognizer.buttonMask = 0x2
        rightPanRecognizer.delegate = context.coordinator
        metalKitView.addGestureRecognizer(rightPanRecognizer)

        let middlePanRecognizer = NSPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleRightPan(_:)))
        middlePanRecognizer.buttonMask = 0x4
        middlePanRecognizer.delegate = context.coordinator
        metalKitView.addGestureRecognizer(middlePanRecognizer)

        let magnificationRecognizer = NSMagnificationGestureRecognizer(target: context.coordinator,
                                                                       action: #selector(Coordinator.handleMagnification(_:)))
        metalKitView.addGestureRecognizer(magnificationRecognizer)

        let coordinator = context.coordinator
        context.coordinator.parent = self
        context.coordinator.lastSyncedTheta = cameraTheta
        context.coordinator.lastSyncedPhi = cameraPhi
        context.coordinator.lastSyncedSwingPivot = swingPivot

        metalKitView.onScrollWheel = { [weak coordinator] event in
            guard let coord = coordinator, let parent = coord.parent else { return }
            // 通常スクロール: FOV ズーム (安全範囲 0.8x...10.0x ⇔ FOV 62.5°...5.0°)
            let sensitivity = parent.zoomSensitivity > 0 ? parent.zoomSensitivity : 1.0
            let rawDelta = event.hasPreciseScrollingDeltas ? Double(event.scrollingDeltaY) * 0.1 : Double(event.deltaY)
            let invertMultiplier = AppSettings.shared.invertScrollZoom ? -1.0 : 1.0
            let delta = -rawDelta * invertMultiplier
            // delta > 0: ズームイン (FOV減少), delta < 0: ズームアウト (FOV増加)
            let factor = pow(0.98, delta * sensitivity)
            var newFov = parent.fov * factor
            newFov = min(62.5, max(5.0, newFov))

            coord.renderer?.fovy = Angle(degrees: newFov)
            coord.renderer?.metalKitView.needsDisplay = true

            // 物理シネマリグの焦点距離 (rigFocalLength) を即時同期
            AppSettings.shared.rigFocalLength = StereoErgonomics.focalLengthMmFromFovDegrees(newFov)

            DispatchQueue.main.async { [weak coord] in
                coord?.parent?.fov = newFov
            }

            coord.scrollDebounceTimer?.invalidate()
            coord.scrollDebounceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak coord] _ in
                DispatchQueue.main.async {
                    guard let coord = coord, let parent = coord.parent, parent.autoSaveEnabled else { return }
                    parent.onAutoSaveTriggered?()
                }
            }
        }
        var lastPanTime: TimeInterval = 0
        let performArrowPan: (Float, Float) -> Void = { [weak renderer, weak coordinator] deltaX, deltaY in
            let now = Date().timeIntervalSince1970
            guard now - lastPanTime > 0.03 else { return }
            lastPanTime = now
            guard let renderer = renderer, let coord = coordinator, let parent = coord.parent else { return }
            renderer.pan(deltaX: deltaX, deltaY: deltaY)
            let camState = renderer.currentCameraState
            DispatchQueue.main.async {
                parent.cameraX = camState.x
                parent.cameraY = camState.y
                parent.cameraZ = camState.z
                if parent.autoSaveEnabled {
                    parent.onAutoSaveTriggered?()
                }
            }
        }
        metalKitView.onArrowKeyPan = performArrowPan

        // メニュー：操作（TriggerPanLeft/Right/Up/Down）からの矢印キーパン操作連動
        for obs in context.coordinator.panNotificationObservers {
            NotificationCenter.default.removeObserver(obs)
        }
        context.coordinator.panNotificationObservers.removeAll()

        let obsLeft = NotificationCenter.default.addObserver(forName: NSNotification.Name("TriggerPanLeft"), object: nil, queue: .main) { _ in
            performArrowPan(-MetalSceneConstants.panArrowKeyStep, 0)
        }
        let obsRight = NotificationCenter.default.addObserver(forName: NSNotification.Name("TriggerPanRight"), object: nil, queue: .main) { _ in
            performArrowPan(MetalSceneConstants.panArrowKeyStep, 0)
        }
        let obsUp = NotificationCenter.default.addObserver(forName: NSNotification.Name("TriggerPanUp"), object: nil, queue: .main) { _ in
            performArrowPan(0, -MetalSceneConstants.panArrowKeyStep)
        }
        let obsDown = NotificationCenter.default.addObserver(forName: NSNotification.Name("TriggerPanDown"), object: nil, queue: .main) { _ in
            performArrowPan(0, MetalSceneConstants.panArrowKeyStep)
        }
        context.coordinator.panNotificationObservers = [obsLeft, obsRight, obsUp, obsDown]
        metalKitView.onURLDropped = { url in
            onURLDropped?(url)
        }

        metalKitView.onMouseDown = { [weak coordinator] event in
            guard let coord = coordinator, let parent = coord.parent, let renderer = coord.renderer else { return false }
            let modifiers = event.modifierFlags
            if parent.isPivotEyedropperActive || modifiers.contains(.option) {
                let mtkView = renderer.metalKitView
                let locInView = mtkView.convert(event.locationInWindow, from: nil)
                let viewSize = mtkView.bounds.size
                if let sampledPivot = renderer.samplePivotAt(viewPoint: locInView, viewSize: viewSize) {
                    let swiftUILoc = CGPoint(x: locInView.x, y: viewSize.height - locInView.y)
                    DispatchQueue.main.async { [weak coordinator] in
                        coordinator?.parent?.onPivotSampled?(Double(sampledPivot), swiftUILoc)
                    }
                    return true
                }
            }
            return false
        }

        return metalKitView
    }

    func updateNSView(_ view: MTKView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.mtkView = view
        if let customView = view as? CustomScrollableMTKView {
            customView.isTimelineVisible = isTimelineVisible
            if customView.isEyedropperActive != isPivotEyedropperActive {
                customView.isEyedropperActive = isPivotEyedropperActive
            }
        }
        context.coordinator.parent = self
        guard let renderer = context.coordinator.renderer else { return }
        updateRendererProperties(renderer)
        renderer.onFPSUpdate = onFPSUpdate
        view.needsDisplay = true

        // Handle external slider changes to camera angles (when user is not mouse-interacting or jumping to a bookmark)
        if !context.coordinator.isInteracting && !isPlaying && jumpToBookmark == nil {
            let thetaDiff = abs(context.coordinator.lastSyncedTheta - cameraTheta)
            let phiDiff = abs(context.coordinator.lastSyncedPhi - cameraPhi)
            context.coordinator.lastSyncedSwingPivot = swingPivot
            if thetaDiff > 0.001 || phiDiff > 0.001 {
                context.coordinator.lastSyncedTheta = cameraTheta
                context.coordinator.lastSyncedPhi = cameraPhi
                context.coordinator.updateCameraPositionFromSpherical(
                    renderer: renderer,
                    theta: cameraTheta,
                    phi: cameraPhi,
                    swingPivot: swingPivot
                )
                let camState = renderer.currentCameraState
                DispatchQueue.main.async {
                    self.cameraX = camState.x
                    self.cameraY = camState.y
                    self.cameraZ = camState.z
                }
                view.needsDisplay = true
            }
        }

        // Handle image save signal
        if saveImageSignal > context.coordinator.lastProcessedSaveImageID {
            let now = Date().timeIntervalSince1970
            if !Coordinator.globalIsPromptingForSave && (now - Coordinator.lastPromptTime > 1.5) {
                Coordinator.globalIsPromptingForSave = true
                Coordinator.lastPromptTime = now
                context.coordinator.promptForImageSave(parent: self, view: view)
            }
            context.coordinator.lastProcessedSaveImageID = saveImageSignal
        }

        // Handle video export frame signal
        if isExportingVideo && !context.coordinator.wasExportingVideo {
            context.coordinator.wasExportingVideo = true
            context.coordinator.lastProcessedExportFrameID = -1
            print("[MetalSceneView] 🎬 Video export started! Reset lastProcessedExportFrameID to -1 (exportFrameSignal=\(exportFrameSignal))")
        } else if !isExportingVideo && context.coordinator.wasExportingVideo {
            context.coordinator.wasExportingVideo = false
            print("[MetalSceneView] ⏹ Video export stopped")
        }

        if exportFrameSignal > context.coordinator.lastProcessedExportFrameID && isExportingVideo {
            print("[MetalSceneView] 🎬 Processing export frame: signal=\(exportFrameSignal) (prev=\(context.coordinator.lastProcessedExportFrameID))")
            context.coordinator.lastProcessedExportFrameID = exportFrameSignal
            context.coordinator.renderVideoFrame(parent: self)
        }

        // Handle autofocus signal (Auto Focus - Focus only)
        if autofocusSignal > context.coordinator.lastAutofocusSignal {
            context.coordinator.lastAutofocusSignal = autofocusSignal
            let (_, _, zZPP) = renderer.analyzeSceneDepthSpan(customPopOutRatio: 0.0) ?? (1.2, 2.5, 1.2)
            let newFocus = Double(renderer.calculateCenterAutoFocus(customPopOutRatio: 0.0))
            let newConv = Double(zZPP)
            context.coordinator.lastPopOutRatio = 0.0
            context.coordinator.lastRigConvergenceDistance = newConv
            renderer.rigConvergenceDistance = Float(newConv)
            DispatchQueue.main.async {
                self.focus = newFocus
                self.rigConvergenceDistance = newConv
            }
        }

        // 光学テレメトリー自動同期 (外側ステレオベースから物理基線長へ一方通行同期)
        if !isPlaying && !context.coordinator.isLoadingModel && renderer.splatRenderer != nil {
            // 基線長 (Interaxial [mm]): 外側ステレオベース (depth) に完全連動
            let depthDiff = abs(depth - (context.coordinator.lastDepth ?? -999.0))
            if depthDiff > 0.01 {
                context.coordinator.lastDepth = depth
                let currentRigInteraxial = StereoErgonomics.interaxialMmFromDepth(depth)
                context.coordinator.lastRigInteraxial = currentRigInteraxial
                renderer.rigInteraxial = Float(currentRigInteraxial)
                DispatchQueue.main.async {
                    self.rigInteraxial = currentRigInteraxial
                }
            }
        }

        // Handle auto depth budget signal (20:80 Golden Ratio - Focus & Depth simultaneously)
        if autoDepthBudgetSignal > context.coordinator.lastAutoDepthBudgetSignal {
            context.coordinator.lastAutoDepthBudgetSignal = autoDepthBudgetSignal
            let res = renderer.calculateGoldenRatioStereoBudget(customPopOutRatio: Float(popOutRatio))
            let newInteraxial = StereoErgonomics.interaxialMmFromDepth(Double(res.depth))
            context.coordinator.lastDepth = Double(res.depth)
            context.coordinator.lastRigInteraxial = newInteraxial
            context.coordinator.lastRigConvergenceDistance = Double(res.zZPP)
            renderer.rigInteraxial = Float(newInteraxial)
            renderer.rigConvergenceDistance = res.zZPP
            DispatchQueue.main.async {
                self.focus = Double(res.focus)
                self.depth = Double(res.depth)
                self.rigInteraxial = newInteraxial
                self.rigConvergenceDistance = Double(res.zZPP)
            }
        }

        // Handle auto Bercovitz rig signal
        if autoBercovitzSignal > context.coordinator.lastAutoBercovitzSignal {
            context.coordinator.lastAutoBercovitzSignal = autoBercovitzSignal
            let (zNear, zFar, zZPP) = renderer.analyzeSceneDepthSpan(customPopOutRatio: Float(popOutRatio)) ?? (1.2, 2.5, 1.8)
            let currentFocal = StereoErgonomics.focalLengthMmFromFovDegrees(Double(renderer.fovy.degrees))
            let recommendedInteraxial = StereoErgonomics.calculateBercovitzInteraxial(zNear: Double(zNear), zFar: Double(zFar), focalLengthMm: currentFocal)
            let convergence = Double(zZPP)
            let newDepth = StereoErgonomics.depthFromInteraxialMm(recommendedInteraxial)
            context.coordinator.lastDepth = newDepth
            context.coordinator.lastRigInteraxial = recommendedInteraxial
            context.coordinator.lastRigConvergenceDistance = convergence
            renderer.rigInteraxial = Float(recommendedInteraxial)
            renderer.rigConvergenceDistance = Float(convergence)
            renderer.depth = Float(newDepth)
            DispatchQueue.main.async {
                self.rigInteraxial = recommendedInteraxial
                self.rigConvergenceDistance = convergence
                self.depth = newDepth
            }
        }

        // Handle match subject distance signal
        if matchSubjectSignal > context.coordinator.lastMatchSubjectSignal {
            context.coordinator.lastMatchSubjectSignal = matchSubjectSignal
            let (zNear, _, _) = renderer.analyzeSceneDepthSpan(customPopOutRatio: 0.0) ?? (1.5, 2.5, 1.5)
            let newConv = Double(zNear)
            context.coordinator.lastRigConvergenceDistance = newConv
            renderer.rigConvergenceDistance = Float(newConv)
            let newFocus = Double(renderer.relativeFocusForPopOutRatio(0.0))
            context.coordinator.lastPopOutRatio = 0.0
            renderer.focus = Float(newFocus)
            DispatchQueue.main.async {
                self.rigConvergenceDistance = newConv
                self.popOutRatio = 0.0
                self.focus = newFocus
            }
        }

        // Handle auto view match signal (Auto View Match)
        if autoViewMatchSignal > context.coordinator.lastAutoViewMatchSignal {
            context.coordinator.lastAutoViewMatchSignal = autoViewMatchSignal
            let aspect = view.frame.width > 0 && view.frame.height > 0 ? Double(view.frame.width / view.frame.height) : 1.0
            renderer.autoMatchSourceView(aspect: aspect)
            let newFov = renderer.fovy.degrees
            let newFocus = Double(renderer.focus)
            let newDepth = Double(renderer.depth)
            let newInteraxial = StereoErgonomics.interaxialMmFromDepth(newDepth)
            let (_, _, initZPP) = renderer.analyzeSceneDepthSpan(customPopOutRatio: 0.0) ?? (1.2, 2.5, 1.2)
            context.coordinator.lastSyncedTheta = 180.0
            context.coordinator.lastSyncedPhi = 90.0
            context.coordinator.lastSyncedSwingPivot = swingPivot
            context.coordinator.lastDepth = newDepth
            context.coordinator.lastRigInteraxial = newInteraxial
            context.coordinator.lastRigConvergenceDistance = Double(initZPP)
            renderer.rigInteraxial = Float(newInteraxial)
            renderer.rigConvergenceDistance = initZPP
            DispatchQueue.main.async {
                self.fov = newFov
                self.focus = newFocus
                self.depth = newDepth
                self.rigInteraxial = newInteraxial
                self.rigConvergenceDistance = Double(initZPP)
                self.modelOffsetX = 0.0
                self.modelOffsetY = 0.0
                self.modelOffsetZ = 0.0
                self.modelScale = 1.0
                self.cameraTheta = 180.0
                self.cameraPhi = 90.0
                let cam = renderer.currentCameraState
                self.cameraX = Double(cam.x)
                self.cameraY = Double(cam.y)
                self.cameraZ = Double(cam.z)
            }
        }

        // Handle explicit jumpToBookmark signal
        if let target = jumpToBookmark {
            context.coordinator.lastJumpedBookmarkId = target.id
            context.coordinator.lastSelectedBookmarkId = target.id
            renderer.applyBookmark(target)
            context.coordinator.lastPopOutRatio = Double(renderer.popOutRatio)
            if target.position.count >= 3 && target.target.count >= 3 {
                let relX = target.position[0] - target.target[0]
                let relY = target.position[1] - target.target[1]
                let relZ = target.position[2] - target.target[2]
                let radius = max(0.001, sqrt(relX*relX + relY*relY + relZ*relZ))
                var thetaRad = atan2(relX, relZ)
                if thetaRad < 0 { thetaRad += 2 * .pi }
                let phiRad = acos(max(-1.0, min(1.0, relY / radius)))
                let newTheta = thetaRad * 180.0 / .pi
                let newPhi = phiRad * 180.0 / .pi
                
                context.coordinator.lastSyncedTheta = newTheta
                context.coordinator.lastSyncedPhi = newPhi
                context.coordinator.lastSyncedSwingPivot = target.swingPivot

                DispatchQueue.main.async {
                    self.syncBindings(
                        from: target,
                        theta: newTheta,
                        phi: newPhi,
                        camX: target.position[0],
                        camY: target.position[1],
                        camZ: target.position[2],
                        clearJumpTarget: true
                    )
                }
            } else {
                DispatchQueue.main.async {
                    self.jumpToBookmark = nil
                }
            }
            view.needsDisplay = true
        }

        // Handle playback stop (transition from playing to stopped -> reset to selected or first keyframe)
        if context.coordinator.lastIsPlaying && !isPlaying {
            if renderer.didFinishPlaybackNaturally {
                renderer.didFinishPlaybackNaturally = false
            } else {
                renderer.resetToSelectedOrFirstKeyframe()
                if let targetId = selectedBookmarkId ?? bookmarks.first?.id,
                   let targetBookmark = bookmarks.first(where: { $0.id == targetId }) {
                    context.coordinator.lastJumpedBookmarkId = targetId
                    context.coordinator.lastSelectedBookmarkId = targetId
                    let cam = renderer.currentCameraState
                    context.coordinator.lastSyncedTheta = cam.theta
                    context.coordinator.lastSyncedPhi = cam.phi
                    context.coordinator.lastSyncedSwingPivot = targetBookmark.swingPivot
                    DispatchQueue.main.async {
                        self.syncBindings(
                            from: targetBookmark,
                            theta: cam.theta,
                            phi: cam.phi,
                            camX: cam.x,
                            camY: cam.y,
                            camZ: cam.z
                        )
                    }
                }
            }
            view.needsDisplay = true
        }
        if isPlaying {
            context.coordinator.lastJumpedBookmarkId = nil
        }
        context.coordinator.lastIsPlaying = isPlaying

        // Handle bookmark capture trigger (from toolbar button or ⌘K)
        if captureBookmarkSignal != context.coordinator.lastCaptureSignal {
            context.coordinator.lastCaptureSignal = captureBookmarkSignal
            let currentBookmark = renderer.captureCurrentBookmark()
            DispatchQueue.main.async {
                self.onBookmarkCaptured?(currentBookmark)
            }
        }

        // Handle bookmark selection change (when not playing and jumpToBookmark is not active)
        if !isPlaying, jumpToBookmark == nil, let selId = selectedBookmarkId, selId != context.coordinator.lastSelectedBookmarkId {
            context.coordinator.lastSelectedBookmarkId = selId
            if let targetBookmark = bookmarks.first(where: { $0.id == selId }) {
                renderer.applyBookmark(targetBookmark)
                context.coordinator.lastPopOutRatio = Double(renderer.popOutRatio)
                let cam = renderer.currentCameraState
                context.coordinator.lastSyncedTheta = cam.theta
                context.coordinator.lastSyncedPhi = cam.phi
                context.coordinator.lastSyncedSwingPivot = targetBookmark.swingPivot
                DispatchQueue.main.async {
                    self.syncBindings(
                        from: targetBookmark,
                        theta: cam.theta,
                        phi: cam.phi,
                        camX: cam.x,
                        camY: cam.y,
                        camZ: cam.z
                    )
                }
                view.needsDisplay = true
            }
        }

        let coord = context.coordinator
        if let targetURL = modelURL, (targetURL != coord.loadedModelURL || DepthAnythingRunner.shared.hasPendingRestoredDepth) {
            if !coord.isLoadingModel {
                coord.isLoadingModel = true
                coord.hasAutoCapturedInitial = false
                coord.loadedModelURL = targetURL
                Task {
                    do {
                        try await renderer.load(targetURL)
                        DispatchQueue.main.async {
                            coord.isLoadingModel = false
                            setupInitialCameraAndBookmarks(renderer: renderer, view: view, coordinator: coord)
                        }
                    } catch {
                        print("[MetalSceneView] Error loading model: \(error.localizedDescription)")
                        DispatchQueue.main.async {
                            coord.isLoadingModel = false
                            AppSettings.shared.isModelLoading = false
                        }
                    }
                }
            }
        } else if modelURL == nil && coord.loadedModelURL != nil {
            coord.loadedModelURL = nil
            coord.hasAutoCapturedInitial = false
            DispatchQueue.main.async {
                self.autoSaveEnabled = false
            }
            Task {
                try? await renderer.load(nil)
            }
        } else {
            if AppSettings.shared.isModelLoading && !coord.isLoadingModel {
                DispatchQueue.main.async {
                    AppSettings.shared.isModelLoading = false
                }
            }
            if !isPlaying {
                view.needsDisplay = true
            }
        }
    }

    private func setupInitialCameraAndBookmarks(renderer: MetalSceneRenderer?, view: MTKView, coordinator: Coordinator) {
        DispatchQueue.main.async {
            AppSettings.shared.isModelLoading = false
        }
        if bookmarks.isEmpty && !coordinator.hasAutoCapturedInitial {
            coordinator.hasAutoCapturedInitial = true
            let viewAspect = view.frame.width > 0 && view.frame.height > 0 ? Double(view.frame.width / view.frame.height) : 1.0
            let aspect: Double
            if let imgAspect = renderer?.depthMeshRenderer?.statistics?.imageAspect, imgAspect > 0.1 {
                aspect = Double(imgAspect)
            } else {
                aspect = viewAspect
            }
            renderer?.autoMatchSourceView(aspect: aspect)
            let initialFov = renderer?.fovy.degrees ?? fov
            let initialFocus = Double(renderer?.focus ?? Float(focus))
            let initialDepth = Double(renderer?.depth ?? Float(depth))
            let initialPhi = 90.0
            coordinator.lastSyncedTheta = 180.0
            coordinator.lastSyncedPhi = initialPhi
            coordinator.lastSyncedSwingPivot = swingPivot
            self.fov = initialFov
            self.focus = initialFocus
            self.depth = initialDepth
            DispatchQueue.main.async {
                self.fov = initialFov
                self.focus = initialFocus
                self.depth = initialDepth
                self.cameraTheta = 180.0
                self.cameraPhi = initialPhi
                if let cam = renderer?.currentCameraState {
                    self.cameraX = cam.x
                    self.cameraY = cam.y
                    self.cameraZ = cam.z
                }
                
                var didActivate = false
                let activateDisplay = {
                    guard !didActivate else { return }
                    didActivate = true
                    DispatchQueue.main.async {
                        renderer?.isSceneReadyToDisplay = true
                        view.needsDisplay = true
                    }
                }
                
                // 現在のカメラ姿勢・構図に基づきGPUソートを明示的に要求し、ソート完了を確実に待機してから表示を解禁
                renderer?.requestSortForCurrentCamera {
                    activateDisplay()
                }
                
                // 万が一ソートがスタックした場合の安全弁フォールバック（最大3.0秒）
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    activateDisplay()
                }
                view.needsDisplay = true
            }

            // GPUの初期ソートとレンダリングが安定するまで少し待機して初期キーフレームをキャプチャ
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak coordinator] in
                guard let coordinator, coordinator.loadedModelURL != nil else { return }
                if var initialBookmark = renderer?.captureCurrentBookmark() {
                    initialBookmark.videoPreset = "swing"
                    initialBookmark.moveAmount = 1.5
                    self.isAutoCapturingInitialKeyframe = true
                    self.onBookmarkCaptured?(initialBookmark)
                }
                // キャプチャ完了後、少し待ってオートセーブを有効化
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak coordinator] in
                    guard let coordinator, coordinator.loadedModelURL != nil else { return }
                    self.autoSaveEnabled = true
                    print("[MetalSceneView] Auto-save enabled.")
                }
            }
        } else if let selId = selectedBookmarkId, let b = bookmarks.first(where: { $0.id == selId }) {
            renderer?.applyBookmark(b)
            if let cam = renderer?.currentCameraState {
                coordinator.lastSyncedTheta = cam.theta
                coordinator.lastSyncedPhi = cam.phi
                coordinator.lastSyncedSwingPivot = b.swingPivot
                DispatchQueue.main.async {
                    self.syncBindings(
                        from: b,
                        theta: cam.theta,
                        phi: cam.phi,
                        camX: cam.x,
                        camY: cam.y,
                        camZ: cam.z
                    )
                }
                renderer?.requestSortForCurrentCamera {
                    DispatchQueue.main.async {
                        renderer?.isSceneReadyToDisplay = true
                        view.needsDisplay = true
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    renderer?.isSceneReadyToDisplay = true
                    view.needsDisplay = true
                }
            }
            view.needsDisplay = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak coordinator] in
                guard let coordinator, coordinator.loadedModelURL != nil else { return }
                self.autoSaveEnabled = true
            }
        } else if let firstB = bookmarks.first {
            renderer?.applyBookmark(firstB)
            if let cam = renderer?.currentCameraState {
                coordinator.lastSyncedTheta = cam.theta
                coordinator.lastSyncedPhi = cam.phi
                coordinator.lastSyncedSwingPivot = firstB.swingPivot
                DispatchQueue.main.async {
                    self.syncBindings(
                        from: firstB,
                        theta: cam.theta,
                        phi: cam.phi,
                        camX: cam.x,
                        camY: cam.y,
                        camZ: cam.z
                    )
                }
                renderer?.requestSortForCurrentCamera {
                    DispatchQueue.main.async {
                        renderer?.isSceneReadyToDisplay = true
                        view.needsDisplay = true
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    renderer?.isSceneReadyToDisplay = true
                    view.needsDisplay = true
                }
            }
            view.needsDisplay = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak coordinator] in
                guard let coordinator, coordinator.loadedModelURL != nil else { return }
                self.autoSaveEnabled = true
            }
        }
    }

    /// キーフレームから親ビューの @Binding 群へ ViewParams とカメラ姿勢を一括で書き戻す共通経路
    private func syncBindings(
        from bookmark: Bookmark,
        theta: Double,
        phi: Double,
        camX: Double,
        camY: Double,
        camZ: Double,
        clearJumpTarget: Bool = false
    ) {
        let vp = bookmark.viewParams
        self.cameraTheta = theta
        self.cameraPhi = phi
        self.cameraX = camX
        self.cameraY = camY
        self.cameraZ = camZ
        self.fov = vp.fov
        self.focus = vp.focus
        self.depth = vp.depth
        self.modelOffsetX = vp.modelOffsetX
        self.modelOffsetY = vp.modelOffsetY
        self.modelOffsetZ = vp.modelOffset
        self.modelScale = vp.modelScale
        self.popOutRatio = vp.stereoPopOutRatio
        self.rigInteraxial = vp.rigInteraxial
        self.rigConvergenceDistance = vp.rigConvergenceDistance
        if clearJumpTarget {
            self.jumpToBookmark = nil
        }
    }

    private func updateRendererProperties(_ renderer: MetalSceneRenderer?) {
        guard let renderer else { return }
        renderer.displayMode = MetalDisplayMode(rawValue: stereoMode) ?? .sbs
        renderer.swapEyes = isSwapped
        renderer.fovy = Angle(degrees: fov)
        renderer.roll = Float(roll)
        // DepthStereo parameters directly matching WebGL (Three.js StereoCamera2)
        renderer.focus = Float(focus)
        renderer.depth = Float(depth)
        renderer.stereoBorderSize = Float(stereoBorderSize)
        renderer.stereoBorderColor = stereoBorderColor
        renderer.dfwMode = dfwMode
        renderer.dfwAmount = Float(dfwAmount)
        renderer.popOutRatio = Float(popOutRatio)
        renderer.isCinemaRigMode = isCinemaRigMode
        renderer.rigInteraxial = Float(rigInteraxial)
        renderer.rigConvergenceDistance = Float(rigConvergenceDistance)
        renderer.backgroundColor = backgroundColor
        renderer.backgroundColorBottom = backgroundColorBottom
        renderer.bgMode = bgMode

        if !isPlaying {
            renderer.brightness = Float(brightness)
            renderer.contrast = Float(contrast)
            renderer.restoreBlackPoint = Float(restoreBlackPoint)
            renderer.lightingEnabled = lightingEnabled
            renderer.lightAzimuth = lightAzimuth
            renderer.lightElevation = lightElevation
            renderer.lightIntensity = lightIntensity
            renderer.ambientIntensity = ambientIntensity
            renderer.shadowContrast = shadowContrast
        }

        // Swing Pivot
        renderer.swingPivot = Float(swingPivot)

        // Model offset & scale
        renderer.modelOffsetX = Float(modelOffsetX)
        renderer.modelOffsetY = Float(modelOffsetY)
        renderer.modelOffsetZ = Float(modelOffsetZ)
        renderer.modelScale = Float(modelScale)

        // DepthStereo 2.5D parameters
        renderer.aspectFillMode = (aspectFillMode != 0)
        renderer.depthParameters = DepthMeshRenderer.DepthParameters(
            gamma: Float(depthGamma),
            contrast: Float(depthContrast),
            depthScale: Float(depthScale),
            invertDepth: invertDepth,
            enableEdgeProtection: enableEdgeProtection,
            edgeProtectionMode: edgeProtectionMode,
            enableAILDIInpainting: enableAILDIInpainting,
            visualizationMode: depthVisualizationMode,
            edgeSoftness: Float(edgeSoftness),
            aspectFillMode: (aspectFillMode != 0)
        )
        renderer.depthMeshRenderer?.setAILDIInpaintingEnabled(enableAILDIInpainting)

        // Animation state
        renderer.bookmarks = bookmarks
        renderer.selectedBookmarkId = selectedBookmarkId
        renderer.isLoopSequence = isLoopSequence
        renderer.onPlaybackFinished = onPlaybackFinished
        renderer.isPlaying = isPlaying
        renderer.playbackSpeed = playbackSpeed
        renderer.defaultVideoPreset = exportPreset

        if let cameraPose {
            renderer.applyCameraPose(cameraPose)
        }
    }
}

/// Container view that wraps MetalSceneView with an optional FPS overlay badge matching WebGL.
struct MetalSceneContainerView: View {
    @ObservedObject private var appSettings = AppSettings.shared
    @AppStorage("showFPS") private var showFPS: Bool = false
    @State private var currentFPS: Int = 60

    var modelURL: URL?
    var stereoMode: Int
    @Binding var focus: Double
    @Binding var fov: Double
    @Binding var depth: Double
    var isSwapped: Bool
    var roll: Double
    @Binding var cameraX: Double
    @Binding var cameraY: Double
    @Binding var cameraZ: Double
    @Binding var cameraTheta: Double
    @Binding var cameraPhi: Double
    var zoomSensitivity: Double
    @Binding var modelOffsetX: Double
    @Binding var modelOffsetY: Double
    @Binding var modelOffsetZ: Double
    @Binding var modelScale: Double
    var swingPivot: Double
    var isTimelineVisible: Bool
    var stereoBorderSize: Double
    var stereoBorderColor: String
    var dfwMode: Int = 0
    var dfwAmount: Double = 0.03
    var aspectFillMode: Int = 1
    var displayMode: Int = 7
    var depthGamma: Double = 1.0
    var depthContrast: Double = 0.0
    var depthScale: Double = 1.0
    var invertDepth: Bool = false
    var enableEdgeProtection: Bool = false
    var edgeProtectionMode: Int = 1
    var enableAILDIInpainting: Bool = false
    var depthVisualizationMode: Int = 0
    var edgeSoftness: Double = 0.35
    @Binding var popOutRatio: Double
    var isCinemaRigMode: Bool = false
    @Binding var rigInteraxial: Double
    @Binding var rigConvergenceDistance: Double
    var backgroundColor: String
    var backgroundColorBottom: String
    var bgMode: Int
    var brightness: Double
    var contrast: Double
    var restoreBlackPoint: Double
    var lightingEnabled: Bool
    var lightAzimuth: Double
    var lightElevation: Double
    var lightIntensity: Double
    var ambientIntensity: Double
    var shadowContrast: Double
    var bookmarks: [Bookmark]
    @Binding var jumpToBookmark: Bookmark?
    var isPlaying: Bool
    var playbackSpeed: Double
    var selectedBookmarkId: UUID?
    var captureBookmarkSignal: Int
    var autofocusSignal: Int
    var autoDepthBudgetSignal: Int = 0
    var autoViewMatchSignal: Int
    var autoBercovitzSignal: Int = 0
    var matchSubjectSignal: Int = 0

    // Image & Video Export properties
    var saveImageSignal: Int
    var exportSpatialPhoto: Bool
    var exportPortraitPhoto: Bool
    var exportRGBDPhoto: Bool = false
    var exportDepthPhoto: Bool = false
    var imageExportResolution: String
    var customExportImageLongSide: Double
    var isExportingVideo: Bool
    @Binding var exportFrameSignal: Int
    @Binding var exportProgress: Double
    var exportPreset: String
    var exportFPS: Int
    var exportWidth: Double
    var exportHeight: Double
    var isSpatialVideo: Bool
    var exportDepthVideo: Bool = false
    var exportRGBDVideo: Bool = false
    var isLoopSequence: Bool
    var totalSequenceDuration: Double
    var exportRepeats: Int
    @Binding var isPivotEyedropperActive: Bool
    @Binding var autoSaveEnabled: Bool
    @Binding var isAutoCapturingInitialKeyframe: Bool
    @Binding var isInteracting: Bool

    @State private var rippleLocation: CGPoint? = nil
    @State private var rippleScale: CGFloat = 0.2
    @State private var rippleOpacity: Double = 0.0

    var onBookmarkCaptured: ((Bookmark) -> Void)?
    var onURLDropped: ((URL) -> Void)?
    var onAutoSaveTriggered: (() -> Void)?
    var onPlaybackFinished: (() -> Void)?
    var onPivotSampled: ((Double, CGPoint) -> Void)?

    init(modelURL: URL?,
         stereoMode: Int,
         focus: Binding<Double>,
         fov: Binding<Double>,
         depth: Binding<Double> = .constant(12.0),
         isSwapped: Bool,
         roll: Double = 0.0,
         cameraX: Binding<Double> = .constant(0.0),
         cameraY: Binding<Double> = .constant(0.1),
         cameraZ: Binding<Double> = .constant(-3.0),
         cameraTheta: Binding<Double> = .constant(180.0),
         cameraPhi: Binding<Double> = .constant(90.0),
         zoomSensitivity: Double = 1.0,
         modelOffsetX: Binding<Double> = .constant(0.0),
         modelOffsetY: Binding<Double> = .constant(0.0),
         modelOffsetZ: Binding<Double> = .constant(0.0),
         modelScale: Binding<Double> = .constant(1.0),
         swingPivot: Double = 0.0,
         isTimelineVisible: Bool = false,
         stereoBorderSize: Double = 5.0,
         stereoBorderColor: String = "#000000FF",
         dfwMode: Int = 0,
         dfwAmount: Double = 0.03,
         aspectFillMode: Int = 1,
         displayMode: Int = 7,
         depthGamma: Double = 1.0,
         depthContrast: Double = 0.0,
         depthScale: Double = 1.0,
         invertDepth: Bool = false,
         enableEdgeProtection: Bool = false,
         edgeProtectionMode: Int = 1,
         enableAILDIInpainting: Bool = false,
         depthVisualizationMode: Int = 0,
         edgeSoftness: Double = 0.35,
         popOutRatio: Binding<Double> = .constant(0.0),
         isCinemaRigMode: Bool = false,
         rigInteraxial: Binding<Double> = .constant(64.0),
         rigConvergenceDistance: Binding<Double> = .constant(2.0),
         backgroundColor: String = "#000000FF",
         backgroundColorBottom: String = "#333333FF",
         bgMode: Int = 0,
         brightness: Double = 0.0,
         contrast: Double = 0.0,
         restoreBlackPoint: Double = 0.0,
         lightingEnabled: Bool = false,
         lightAzimuth: Double = 45.0,
         lightElevation: Double = 50.0,
         lightIntensity: Double = 2.10,
         ambientIntensity: Double = 2.20,
         shadowContrast: Double = 2.0,
         autoSaveEnabled: Binding<Bool> = .constant(false),
         bookmarks: [Bookmark] = [],
         jumpToBookmark: Binding<Bookmark?> = .constant(nil),
         isPlaying: Bool = false,
         playbackSpeed: Double = 1.0,
         selectedBookmarkId: UUID? = nil,
         captureBookmarkSignal: Int = 0,
         autofocusSignal: Int = 0,
         autoDepthBudgetSignal: Int = 0,
         autoViewMatchSignal: Int = 0,
         autoBercovitzSignal: Int = 0,
         matchSubjectSignal: Int = 0,
         saveImageSignal: Int = 0,
         exportSpatialPhoto: Bool = false,
         exportPortraitPhoto: Bool = false,
         exportRGBDPhoto: Bool = false,
         exportDepthPhoto: Bool = false,
         imageExportResolution: String = "1080p",
         customExportImageLongSide: Double = 1920.0,
         isExportingVideo: Bool = false,
         exportFrameSignal: Binding<Int> = .constant(0),
         exportProgress: Binding<Double> = .constant(0.0),
         exportPreset: String = "bookmark",
         exportFPS: Int = 60,
         exportWidth: Double = 1920.0,
         exportHeight: Double = 1080.0,
         isSpatialVideo: Bool = false,
         exportDepthVideo: Bool = false,
         exportRGBDVideo: Bool = false,
         isLoopSequence: Bool = true,
         totalSequenceDuration: Double = 5.0,
         exportRepeats: Int = 1,
         isPivotEyedropperActive: Binding<Bool> = .constant(false),
         isAutoCapturingInitialKeyframe: Binding<Bool> = .constant(false),
         isInteracting: Binding<Bool> = .constant(false),
         onBookmarkCaptured: ((Bookmark) -> Void)? = nil,
         onURLDropped: ((URL) -> Void)? = nil,
         onAutoSaveTriggered: (() -> Void)? = nil,
         onPlaybackFinished: (() -> Void)? = nil,
         onPivotSampled: ((Double, CGPoint) -> Void)? = nil) {
        self.modelURL = modelURL
        self.stereoMode = stereoMode
        self._focus = focus
        self._fov = fov
        self._depth = depth
        self.isSwapped = isSwapped
        self.roll = roll
        self._cameraX = cameraX
        self._cameraY = cameraY
        self._cameraZ = cameraZ
        self._cameraTheta = cameraTheta
        self._cameraPhi = cameraPhi
        self.zoomSensitivity = zoomSensitivity
        self._modelOffsetX = modelOffsetX
        self._modelOffsetY = modelOffsetY
        self._modelOffsetZ = modelOffsetZ
        self._modelScale = modelScale
        self.swingPivot = swingPivot
        self.isTimelineVisible = isTimelineVisible
        self.stereoBorderSize = stereoBorderSize
        self.stereoBorderColor = stereoBorderColor
        self.dfwMode = dfwMode
        self.dfwAmount = dfwAmount
        self.aspectFillMode = aspectFillMode
        self.displayMode = displayMode
        self.depthGamma = depthGamma
        self.depthContrast = depthContrast
        self.depthScale = depthScale
        self.invertDepth = invertDepth
        self.enableEdgeProtection = enableEdgeProtection
        self.edgeProtectionMode = edgeProtectionMode
        self.enableAILDIInpainting = enableAILDIInpainting
        self.depthVisualizationMode = depthVisualizationMode
        self.edgeSoftness = edgeSoftness
        self._popOutRatio = popOutRatio
        self.isCinemaRigMode = isCinemaRigMode
        self._rigInteraxial = rigInteraxial
        self._rigConvergenceDistance = rigConvergenceDistance
        self.backgroundColor = backgroundColor
        self.backgroundColorBottom = backgroundColorBottom
        self.bgMode = bgMode
        self.brightness = brightness
        self.contrast = contrast
        self.restoreBlackPoint = restoreBlackPoint
        self.lightingEnabled = lightingEnabled
        self.lightAzimuth = lightAzimuth
        self.lightElevation = lightElevation
        self.lightIntensity = lightIntensity
        self.ambientIntensity = ambientIntensity
        self.shadowContrast = shadowContrast
        self._autoSaveEnabled = autoSaveEnabled
        self._isAutoCapturingInitialKeyframe = isAutoCapturingInitialKeyframe
        self._isInteracting = isInteracting
        self.bookmarks = bookmarks
        self._jumpToBookmark = jumpToBookmark
        self.isPlaying = isPlaying
        self.playbackSpeed = playbackSpeed
        self.selectedBookmarkId = selectedBookmarkId
        self.captureBookmarkSignal = captureBookmarkSignal
        self.autofocusSignal = autofocusSignal
        self.autoDepthBudgetSignal = autoDepthBudgetSignal
        self.autoViewMatchSignal = autoViewMatchSignal
        self.autoBercovitzSignal = autoBercovitzSignal
        self.matchSubjectSignal = matchSubjectSignal
        self.saveImageSignal = saveImageSignal
        self.exportSpatialPhoto = exportSpatialPhoto
        self.exportPortraitPhoto = exportPortraitPhoto
        self.exportRGBDPhoto = exportRGBDPhoto
        self.exportDepthPhoto = exportDepthPhoto
        self.imageExportResolution = imageExportResolution
        self.customExportImageLongSide = customExportImageLongSide
        self.isExportingVideo = isExportingVideo
        self._exportFrameSignal = exportFrameSignal
        self._exportProgress = exportProgress
        self.exportPreset = exportPreset
        self.exportFPS = exportFPS
        self.exportWidth = exportWidth
        self.exportHeight = exportHeight
        self.isSpatialVideo = isSpatialVideo
        self.exportDepthVideo = exportDepthVideo
        self.exportRGBDVideo = exportRGBDVideo
        self.isLoopSequence = isLoopSequence
        self.totalSequenceDuration = totalSequenceDuration
        self.exportRepeats = exportRepeats
        self._isPivotEyedropperActive = isPivotEyedropperActive
        self.onBookmarkCaptured = onBookmarkCaptured
        self.onURLDropped = onURLDropped
        self.onAutoSaveTriggered = onAutoSaveTriggered
        self.onPlaybackFinished = onPlaybackFinished
        self.onPivotSampled = onPivotSampled
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            MetalSceneView(
                modelURL: modelURL,
                stereoMode: stereoMode,
                focus: $focus,
                fov: $fov,
                depth: $depth,
                isSwapped: isSwapped,
                roll: roll,
                cameraX: $cameraX,
                cameraY: $cameraY,
                cameraZ: $cameraZ,
                cameraTheta: $cameraTheta,
                cameraPhi: $cameraPhi,
                zoomSensitivity: zoomSensitivity,
                modelOffsetX: $modelOffsetX,
                modelOffsetY: $modelOffsetY,
                modelOffsetZ: $modelOffsetZ,
                modelScale: $modelScale,
                swingPivot: swingPivot,
                isTimelineVisible: isTimelineVisible,
                stereoBorderSize: stereoBorderSize,
                stereoBorderColor: stereoBorderColor,
                dfwMode: dfwMode,
                dfwAmount: dfwAmount,
                aspectFillMode: aspectFillMode,
                displayMode: displayMode,
                depthGamma: depthGamma,
                depthContrast: depthContrast,
                depthScale: depthScale,
                invertDepth: invertDepth,
                enableEdgeProtection: enableEdgeProtection,
                edgeProtectionMode: edgeProtectionMode,
                enableAILDIInpainting: enableAILDIInpainting,
                depthVisualizationMode: depthVisualizationMode,
                edgeSoftness: edgeSoftness,
                popOutRatio: $popOutRatio,
                isCinemaRigMode: isCinemaRigMode,
                rigInteraxial: $rigInteraxial,
                rigConvergenceDistance: $rigConvergenceDistance,
                backgroundColor: backgroundColor,
                backgroundColorBottom: backgroundColorBottom,
                bgMode: bgMode,
                brightness: brightness,
                contrast: contrast,
                restoreBlackPoint: restoreBlackPoint,
                lightingEnabled: lightingEnabled,
                lightAzimuth: lightAzimuth,
                lightElevation: lightElevation,
                lightIntensity: lightIntensity,
                ambientIntensity: ambientIntensity,
                shadowContrast: shadowContrast,
                autoSaveEnabled: $autoSaveEnabled,
                bookmarks: bookmarks,
                jumpToBookmark: $jumpToBookmark,
                isPlaying: isPlaying,
                playbackSpeed: playbackSpeed,
                selectedBookmarkId: selectedBookmarkId,
                captureBookmarkSignal: captureBookmarkSignal,
                autofocusSignal: autofocusSignal,
                autoDepthBudgetSignal: autoDepthBudgetSignal,
                autoViewMatchSignal: autoViewMatchSignal,
                autoBercovitzSignal: autoBercovitzSignal,
                matchSubjectSignal: matchSubjectSignal,
                saveImageSignal: saveImageSignal,
                exportSpatialPhoto: exportSpatialPhoto,
                exportPortraitPhoto: exportPortraitPhoto,
                exportRGBDPhoto: exportRGBDPhoto,
                exportDepthPhoto: exportDepthPhoto,
                imageExportResolution: imageExportResolution,
                customExportImageLongSide: customExportImageLongSide,
                isExportingVideo: isExportingVideo,
                exportFrameSignal: $exportFrameSignal,
                exportProgress: $exportProgress,
                exportPreset: exportPreset,
                exportFPS: exportFPS,
                exportWidth: exportWidth,
                exportHeight: exportHeight,
                isSpatialVideo: isSpatialVideo,
                exportDepthVideo: exportDepthVideo,
                exportRGBDVideo: exportRGBDVideo,
                isLoopSequence: isLoopSequence,
                totalSequenceDuration: totalSequenceDuration,
                exportRepeats: exportRepeats,
                isPivotEyedropperActive: isPivotEyedropperActive,
                isAutoCapturingInitialKeyframe: $isAutoCapturingInitialKeyframe,
                isInteracting: $isInteracting,
                onFPSUpdate: { fps in
                    currentFPS = fps
                },
                onBookmarkCaptured: onBookmarkCaptured,
                onURLDropped: onURLDropped,
                onAutoSaveTriggered: onAutoSaveTriggered,
                onPlaybackFinished: onPlaybackFinished,
                onPivotSampled: { sampledPivot, loc in
                    rippleLocation = loc
                    rippleScale = 0.2
                    rippleOpacity = 1.0
                    withAnimation(.easeOut(duration: 0.55)) {
                        rippleScale = 1.6
                        rippleOpacity = 0.0
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        if rippleOpacity == 0.0 {
                            rippleLocation = nil
                        }
                    }
                    onPivotSampled?(sampledPivot, loc)
                }
            )

            // クリック深度スポイトの波紋エフェクト (Ripple Effect)
            if let loc = rippleLocation {
                ZStack {
                    Circle()
                        .stroke(Color.brightPurple, lineWidth: 2.5)
                        .frame(width: 44, height: 44)
                        .scaleEffect(rippleScale)
                        .opacity(rippleOpacity)
                    
                    Circle()
                        .fill(Color.white)
                        .frame(width: 8, height: 8)
                        .opacity(rippleOpacity)
                }
                .position(loc)
                .allowsHitTesting(false)
            }

            if showFPS {
                Text("FPS: \(currentFPS)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0.0, green: 1.0, blue: 0.0))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.6))
                    .cornerRadius(4)
                    .padding(5)
                    .allowsHitTesting(false)
            }
        }
    }
}
