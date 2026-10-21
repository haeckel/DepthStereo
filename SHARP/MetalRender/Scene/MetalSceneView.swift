import SwiftUI
import MetalKit
import UniformTypeIdentifiers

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
        super.mouseDown(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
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
        if ext == "ply" || ext == "splatstereo" {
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
    var focus: Double
    var fov: Double
    var depth: Double
    var isSwapped: Bool
    var roll: Double
    var modelOffsetX: Double
    var modelOffsetY: Double
    var modelOffsetZ: Double
    var modelScale: Double
    var stereoBorderSize: Double
    var stereoBorderColor: String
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

    // Image & Video Export properties
    var saveImageSignal: Int
    var exportSpatialPhoto: Bool
    var exportPortraitPhoto: Bool
    var imageExportResolution: String
    var customExportImageLongSide: Double
    var isExportingVideo: Bool
    var exportFrameSignal: Int
    var exportProgress: Double
    var exportPreset: String
    var exportFPS: Int
    var exportWidth: Double
    var exportHeight: Double
    var isSpatialVideo: Bool
    var isLoopSequence: Bool
    var totalSequenceDuration: Double
    var exportRepeats: Int

    var onFPSUpdate: ((Int) -> Void)?
    var onBookmarkCaptured: ((Bookmark) -> Void)?
    var onURLDropped: ((URL) -> Void)?

    init(modelURL: URL?,
         stereoMode: Int,
         focus: Double,
         fov: Double,
         depth: Double,
         isSwapped: Bool,
         roll: Double = 0.0,
         modelOffsetX: Double = 0.0,
         modelOffsetY: Double = 0.0,
         modelOffsetZ: Double = 0.0,
         modelScale: Double = 1.0,
         stereoBorderSize: Double = 2.0,
         stereoBorderColor: String = "#000000FF",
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
         bookmarks: [Bookmark] = [],
         jumpToBookmark: Binding<Bookmark?> = .constant(nil),
         isPlaying: Bool = false,
         playbackSpeed: Double = 1.0,
         selectedBookmarkId: UUID? = nil,
         captureBookmarkSignal: Int = 0,
         saveImageSignal: Int = 0,
         exportSpatialPhoto: Bool = false,
         exportPortraitPhoto: Bool = false,
         imageExportResolution: String = "1080p",
         customExportImageLongSide: Double = 1920.0,
         isExportingVideo: Bool = false,
         exportFrameSignal: Int = 0,
         exportProgress: Double = 0.0,
         exportPreset: String = "bookmark",
         exportFPS: Int = 60,
         exportWidth: Double = 1920.0,
         exportHeight: Double = 1080.0,
         isSpatialVideo: Bool = false,
         isLoopSequence: Bool = true,
         totalSequenceDuration: Double = 5.0,
         exportRepeats: Int = 1,
         onFPSUpdate: ((Int) -> Void)? = nil,
         onBookmarkCaptured: ((Bookmark) -> Void)? = nil,
         onURLDropped: ((URL) -> Void)? = nil) {
        self.modelURL = modelURL
        self.stereoMode = stereoMode
        self.focus = focus
        self.fov = fov
        self.depth = depth
        self.isSwapped = isSwapped
        self.roll = roll
        self.modelOffsetX = modelOffsetX
        self.modelOffsetY = modelOffsetY
        self.modelOffsetZ = modelOffsetZ
        self.modelScale = modelScale
        self.stereoBorderSize = stereoBorderSize
        self.stereoBorderColor = stereoBorderColor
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
        self.bookmarks = bookmarks
        self._jumpToBookmark = jumpToBookmark
        self.isPlaying = isPlaying
        self.playbackSpeed = playbackSpeed
        self.selectedBookmarkId = selectedBookmarkId
        self.captureBookmarkSignal = captureBookmarkSignal
        self.saveImageSignal = saveImageSignal
        self.exportSpatialPhoto = exportSpatialPhoto
        self.exportPortraitPhoto = exportPortraitPhoto
        self.imageExportResolution = imageExportResolution
        self.customExportImageLongSide = customExportImageLongSide
        self.isExportingVideo = isExportingVideo
        self.exportFrameSignal = exportFrameSignal
        self.exportProgress = exportProgress
        self.exportPreset = exportPreset
        self.exportFPS = exportFPS
        self.exportWidth = exportWidth
        self.exportHeight = exportHeight
        self.isSpatialVideo = isSpatialVideo
        self.isLoopSequence = isLoopSequence
        self.totalSequenceDuration = totalSequenceDuration
        self.exportRepeats = exportRepeats
        self.onFPSUpdate = onFPSUpdate
        self.onBookmarkCaptured = onBookmarkCaptured
        self.onURLDropped = onURLDropped
    }

    @MainActor
    class Coordinator: NSObject, NSGestureRecognizerDelegate {
        var renderer: MetalSceneRenderer?
        var lastJumpedBookmarkId: UUID?
        var lastCaptureSignal: Int = 0
        var lastIsPlaying: Bool = false
        var lastProcessedSaveImageID: Int = 0
        var lastProcessedExportFrameID: Int = 0
        static var globalIsPromptingForSave: Bool = false
        static var lastPromptTime: TimeInterval = 0
        fileprivate var saveAccessoryController: MetalSaveAccessoryController?

        @objc func handlePan(_ recognizer: NSPanGestureRecognizer) {
            guard recognizer.state == .began || recognizer.state == .changed else { return }
            let translation = recognizer.translation(in: recognizer.view)
            let modifiers = NSEvent.modifierFlags
            let panModifierHeld = modifiers.contains(.control) || modifiers.contains(.command) || modifiers.contains(.shift)
            if panModifierHeld {
                renderer?.pan(deltaX: Float(translation.x), deltaY: Float(translation.y))
            } else {
                // Invert X so the model rotates following the mouse drag
                renderer?.orbit(deltaX: -Float(translation.x), deltaY: Float(translation.y))
            }
            recognizer.setTranslation(.zero, in: recognizer.view)
        }

        @objc func handleRightPan(_ recognizer: NSPanGestureRecognizer) {
            guard recognizer.state == .began || recognizer.state == .changed else { return }
            let translation = recognizer.translation(in: recognizer.view)
            renderer?.pan(deltaX: Float(translation.x), deltaY: Float(translation.y))
            recognizer.setTranslation(.zero, in: recognizer.view)
        }

        @objc func handleMagnification(_ recognizer: NSMagnificationGestureRecognizer) {
            guard recognizer.state == .changed else { return }
            renderer?.adjustDistance(byFactor: 1.0 - Float(recognizer.magnification))
            recognizer.magnification = 0
        }

        func promptForImageSave(parent: MetalSceneView, view: MTKView) {
            guard let renderer = self.renderer else { return }
            let savePanel = NSSavePanel()
            let isSpatialPhotoActive = parent.exportSpatialPhoto
            let isPortraitPhotoActive = parent.exportPortraitPhoto

            let baseName = AppSettings.shared.currentProjectURL?.deletingPathExtension().lastPathComponent ?? parent.modelURL?.deletingPathExtension().lastPathComponent ?? "capture"

            let suffix: String
            if isSpatialPhotoActive {
                suffix = "_spatial"
            } else if isPortraitPhotoActive {
                suffix = "_portrait"
            } else {
                let baseSuffix: String
                switch parent.stereoMode {
                case 0: baseSuffix = AppSettings.shared.isHalfSBS ? "_hsbs" : "_sbs"
                case 1: baseSuffix = "_lrrl"
                case 2: baseSuffix = "_ana_dubois"
                case 3: baseSuffix = "_ana_color"
                case 4: baseSuffix = "_ana_gray"
                case 5: baseSuffix = "_intl"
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
                        let spatialW = tw - (tw % 2)
                        let spatialH = th - (th % 2)

                        let snapshot = renderer.renderSnapshot(targetSize: CGSize(width: spatialW, height: spatialH), isSpatial: true)
                        if let leftCG = snapshot.leftEye?.cgImage(forProposedRect: nil, context: nil, hints: nil),
                           let rightCG = snapshot.rightEye?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                            DispatchQueue.global(qos: .userInitiated).async {
                                let success = SpatialPhotoExporter.export(
                                    leftImage: leftCG,
                                    rightImage: rightCG,
                                    to: fileUrl,
                                    fovHorizontalDegrees: CGFloat(renderer.fovy.degrees),
                                    baselineMM: 65.0,
                                    disparityAdjustment: 0.0
                                )
                                print("[Metal-Save] Spatial photo export \(success ? "succeeded" : "failed"): \(fileUrl.path)")
                            }
                        }
                    } else if formatIndex == 5 {
                        // Portrait Photo (HEIC with depth)
                        let snapshot = renderer.renderSnapshot(targetSize: CGSize(width: finalTargetWidth, height: finalTargetHeight), isSpatial: true)
                        if let colorCG = snapshot.leftEye?.cgImage(forProposedRect: nil, context: nil, hints: nil) ?? snapshot.image?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                            DispatchQueue.global(qos: .userInitiated).async {
                                let depthCG = snapshot.rightEye?.cgImage(forProposedRect: nil, context: nil, hints: nil) ?? colorCG
                                let success = PortraitPhotoExporter.export(
                                    colorImage: colorCG,
                                    depthImage: depthCG,
                                    to: fileUrl
                                )
                                print("[Metal-Save] Portrait photo export \(success ? "succeeded" : "failed"): \(fileUrl.path)")
                            }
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
            guard let renderer = self.renderer else { return }

            // Evaluate animation at current export progress
            if !parent.bookmarks.isEmpty {
                let totalDuration = parent.totalSequenceDuration * (parent.isLoopSequence ? Double(parent.exportRepeats) : 1.0)
                let progressTime = parent.exportProgress * max(0.001, totalDuration)
                let state = BookmarkAnimationEngine.evaluate(at: progressTime, bookmarks: parent.bookmarks, isLoop: parent.isLoopSequence)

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
            }

            let targetSize = CGSize(width: parent.exportWidth, height: parent.exportHeight)
            let snapshot = renderer.renderSnapshot(targetSize: targetSize, isSpatial: parent.isSpatialVideo)

            if parent.isSpatialVideo {
                if let left = snapshot.leftEye, let right = snapshot.rightEye {
                    NotificationCenter.default.post(name: NSNotification.Name("SpatialFrameCaptured"), object: [left, right])
                }
            } else {
                if let img = snapshot.image {
                    NotificationCenter.default.post(name: NSNotification.Name("FrameCaptured"), object: img)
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
        context.coordinator.lastCaptureSignal = captureBookmarkSignal
        context.coordinator.lastProcessedSaveImageID = saveImageSignal
        context.coordinator.lastProcessedExportFrameID = exportFrameSignal
        metalKitView.delegate = renderer

        let panRecognizer = NSPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        panRecognizer.delegate = context.coordinator
        metalKitView.addGestureRecognizer(panRecognizer)

        let rightPanRecognizer = NSPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleRightPan(_:)))
        rightPanRecognizer.buttonMask = 0x2
        rightPanRecognizer.delegate = context.coordinator
        metalKitView.addGestureRecognizer(rightPanRecognizer)

        let magnificationRecognizer = NSMagnificationGestureRecognizer(target: context.coordinator,
                                                                       action: #selector(Coordinator.handleMagnification(_:)))
        metalKitView.addGestureRecognizer(magnificationRecognizer)

        metalKitView.onScrollWheel = { [weak renderer] event in
            renderer?.adjustDistance(byFactor: powf(MetalSceneConstants.orbitScrollZoomSensitivity, Float(event.scrollingDeltaY)))
        }
        metalKitView.onArrowKeyPan = { [weak renderer] deltaX, deltaY in
            renderer?.pan(deltaX: deltaX, deltaY: deltaY)
        }
        metalKitView.onURLDropped = { url in
            onURLDropped?(url)
        }

        Task {
            do {
                try await renderer?.load(modelURL)
                DispatchQueue.main.async {
                    setupInitialCameraAndBookmarks(renderer: renderer, view: metalKitView)
                }
            } catch {
                print("[MetalSceneView] Error loading model: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    AppSettings.shared.isModelLoading = false
                }
            }
        }

        return metalKitView
    }

    func updateNSView(_ view: MTKView, context: Context) {
        guard let renderer = context.coordinator.renderer else { return }
        updateRendererProperties(renderer)
        renderer.onFPSUpdate = onFPSUpdate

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
        if exportFrameSignal > context.coordinator.lastProcessedExportFrameID && isExportingVideo {
            context.coordinator.lastProcessedExportFrameID = exportFrameSignal
            context.coordinator.renderVideoFrame(parent: self)
        }

        // Handle explicit jumpToBookmark signal
        if let target = jumpToBookmark {
            renderer.applyBookmark(target)
            context.coordinator.lastJumpedBookmarkId = target.id
            DispatchQueue.main.async {
                self.jumpToBookmark = nil
            }
            view.needsDisplay = true
        }

        // Handle playback stop (transition from playing to stopped -> reset to selected or first keyframe)
        if context.coordinator.lastIsPlaying && !isPlaying {
            renderer.resetToSelectedOrFirstKeyframe()
            if let targetId = selectedBookmarkId ?? bookmarks.first?.id {
                context.coordinator.lastJumpedBookmarkId = targetId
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
            onBookmarkCaptured?(currentBookmark)
        }

        // Handle bookmark selection / jump (when not playing)
        if !isPlaying, let selId = selectedBookmarkId, selId != context.coordinator.lastJumpedBookmarkId {
            context.coordinator.lastJumpedBookmarkId = selId
            if let targetBookmark = bookmarks.first(where: { $0.id == selId }) {
                renderer.applyBookmark(targetBookmark)
            }
        }

        if renderer.model != modelURL {
            Task {
                do {
                    try await renderer.load(modelURL)
                    DispatchQueue.main.async {
                        setupInitialCameraAndBookmarks(renderer: renderer, view: view)
                    }
                } catch {
                    print("[MetalSceneView] Error loading model: \(error.localizedDescription)")
                    DispatchQueue.main.async {
                        AppSettings.shared.isModelLoading = false
                    }
                }
            }
        } else {
            if AppSettings.shared.isModelLoading {
                DispatchQueue.main.async {
                    AppSettings.shared.isModelLoading = false
                }
            }
            if !isPlaying {
                view.needsDisplay = true
            }
        }
    }

    private func setupInitialCameraAndBookmarks(renderer: MetalSceneRenderer?, view: MTKView) {
        AppSettings.shared.isModelLoading = false
        if bookmarks.isEmpty {
            renderer?.customCameraPosition = SIMD3<Float>(0, 0.1, -3)
            renderer?.customCameraTarget = SIMD3<Float>(0, 0, 0)
            renderer?.customCameraUp = SIMD3<Float>(0, -1, 0)
            renderer?.fovy = Angle(degrees: 25)
            if let initialBookmark = renderer?.captureCurrentBookmark() {
                onBookmarkCaptured?(initialBookmark)
            }
        } else if let selId = selectedBookmarkId, let b = bookmarks.first(where: { $0.id == selId }) {
            renderer?.applyBookmark(b)
        } else if let firstB = bookmarks.first {
            renderer?.applyBookmark(firstB)
        }
        view.needsDisplay = true
    }

    private func updateRendererProperties(_ renderer: MetalSceneRenderer?) {
        guard let renderer else { return }
        renderer.displayMode = MetalDisplayMode(rawValue: stereoMode) ?? .sbs
        renderer.swapEyes = isSwapped
        renderer.fovy = Angle(degrees: fov)
        // SplatStereo parameters directly matching WebGL (Three.js StereoCamera2)
        renderer.focus = Float(focus)
        renderer.depth = Float(depth)
        renderer.stereoBorderSize = Float(stereoBorderSize)
        renderer.stereoBorderColor = stereoBorderColor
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

        // Model offset & scale
        renderer.modelOffsetX = Float(modelOffsetX)
        renderer.modelOffsetY = Float(modelOffsetY)
        renderer.modelOffsetZ = Float(modelOffsetZ)
        renderer.modelScale = Float(modelScale)

        // Animation state
        renderer.bookmarks = bookmarks
        renderer.selectedBookmarkId = selectedBookmarkId
        renderer.isPlaying = isPlaying
        renderer.playbackSpeed = playbackSpeed

        if let cameraPose {
            renderer.applyCameraPose(cameraPose)
        }
    }
}

/// Container view that wraps MetalSceneView with an optional FPS overlay badge matching WebGL.
struct MetalSceneContainerView: View {
    @AppStorage("showFPS") private var showFPS: Bool = false
    @State private var currentFPS: Int = 60

    var modelURL: URL?
    var stereoMode: Int
    var focus: Double
    var fov: Double
    var depth: Double
    var isSwapped: Bool
    var roll: Double
    var modelOffsetX: Double
    var modelOffsetY: Double
    var modelOffsetZ: Double
    var modelScale: Double
    var stereoBorderSize: Double
    var stereoBorderColor: String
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

    // Image & Video Export properties
    var saveImageSignal: Int
    var exportSpatialPhoto: Bool
    var exportPortraitPhoto: Bool
    var imageExportResolution: String
    var customExportImageLongSide: Double
    var isExportingVideo: Bool
    var exportFrameSignal: Int
    var exportProgress: Double
    var exportPreset: String
    var exportFPS: Int
    var exportWidth: Double
    var exportHeight: Double
    var isSpatialVideo: Bool
    var isLoopSequence: Bool
    var totalSequenceDuration: Double
    var exportRepeats: Int

    var onBookmarkCaptured: ((Bookmark) -> Void)?
    var onURLDropped: ((URL) -> Void)?

    init(modelURL: URL?,
         stereoMode: Int,
         focus: Double,
         fov: Double,
         depth: Double,
         isSwapped: Bool,
         roll: Double = 0.0,
         modelOffsetX: Double = 0.0,
         modelOffsetY: Double = 0.0,
         modelOffsetZ: Double = 0.0,
         modelScale: Double = 1.0,
         stereoBorderSize: Double = 2.0,
         stereoBorderColor: String = "#000000FF",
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
         bookmarks: [Bookmark] = [],
         jumpToBookmark: Binding<Bookmark?> = .constant(nil),
         isPlaying: Bool = false,
         playbackSpeed: Double = 1.0,
         selectedBookmarkId: UUID? = nil,
         captureBookmarkSignal: Int = 0,
         saveImageSignal: Int = 0,
         exportSpatialPhoto: Bool = false,
         exportPortraitPhoto: Bool = false,
         imageExportResolution: String = "1080p",
         customExportImageLongSide: Double = 1920.0,
         isExportingVideo: Bool = false,
         exportFrameSignal: Int = 0,
         exportProgress: Double = 0.0,
         exportPreset: String = "bookmark",
         exportFPS: Int = 60,
         exportWidth: Double = 1920.0,
         exportHeight: Double = 1080.0,
         isSpatialVideo: Bool = false,
         isLoopSequence: Bool = true,
         totalSequenceDuration: Double = 5.0,
         exportRepeats: Int = 1,
         onBookmarkCaptured: ((Bookmark) -> Void)? = nil,
         onURLDropped: ((URL) -> Void)? = nil) {
        self.modelURL = modelURL
        self.stereoMode = stereoMode
        self.focus = focus
        self.fov = fov
        self.depth = depth
        self.isSwapped = isSwapped
        self.roll = roll
        self.modelOffsetX = modelOffsetX
        self.modelOffsetY = modelOffsetY
        self.modelOffsetZ = modelOffsetZ
        self.modelScale = modelScale
        self.stereoBorderSize = stereoBorderSize
        self.stereoBorderColor = stereoBorderColor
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
        self.bookmarks = bookmarks
        self._jumpToBookmark = jumpToBookmark
        self.isPlaying = isPlaying
        self.playbackSpeed = playbackSpeed
        self.selectedBookmarkId = selectedBookmarkId
        self.captureBookmarkSignal = captureBookmarkSignal
        self.saveImageSignal = saveImageSignal
        self.exportSpatialPhoto = exportSpatialPhoto
        self.exportPortraitPhoto = exportPortraitPhoto
        self.imageExportResolution = imageExportResolution
        self.customExportImageLongSide = customExportImageLongSide
        self.isExportingVideo = isExportingVideo
        self.exportFrameSignal = exportFrameSignal
        self.exportProgress = exportProgress
        self.exportPreset = exportPreset
        self.exportFPS = exportFPS
        self.exportWidth = exportWidth
        self.exportHeight = exportHeight
        self.isSpatialVideo = isSpatialVideo
        self.isLoopSequence = isLoopSequence
        self.totalSequenceDuration = totalSequenceDuration
        self.exportRepeats = exportRepeats
        self.onBookmarkCaptured = onBookmarkCaptured
        self.onURLDropped = onURLDropped
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            MetalSceneView(
                modelURL: modelURL,
                stereoMode: stereoMode,
                focus: focus,
                fov: fov,
                depth: depth,
                isSwapped: isSwapped,
                roll: roll,
                modelOffsetX: modelOffsetX,
                modelOffsetY: modelOffsetY,
                modelOffsetZ: modelOffsetZ,
                modelScale: modelScale,
                stereoBorderSize: stereoBorderSize,
                stereoBorderColor: stereoBorderColor,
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
                bookmarks: bookmarks,
                jumpToBookmark: $jumpToBookmark,
                isPlaying: isPlaying,
                playbackSpeed: playbackSpeed,
                selectedBookmarkId: selectedBookmarkId,
                captureBookmarkSignal: captureBookmarkSignal,
                saveImageSignal: saveImageSignal,
                exportSpatialPhoto: exportSpatialPhoto,
                exportPortraitPhoto: exportPortraitPhoto,
                imageExportResolution: imageExportResolution,
                customExportImageLongSide: customExportImageLongSide,
                isExportingVideo: isExportingVideo,
                exportFrameSignal: exportFrameSignal,
                exportProgress: exportProgress,
                exportPreset: exportPreset,
                exportFPS: exportFPS,
                exportWidth: exportWidth,
                exportHeight: exportHeight,
                isSpatialVideo: isSpatialVideo,
                isLoopSequence: isLoopSequence,
                totalSequenceDuration: totalSequenceDuration,
                exportRepeats: exportRepeats,
                onFPSUpdate: { fps in
                    currentFPS = fps
                },
                onBookmarkCaptured: onBookmarkCaptured,
                onURLDropped: onURLDropped
            )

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
