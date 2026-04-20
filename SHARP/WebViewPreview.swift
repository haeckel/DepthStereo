import SwiftUI
import WebKit
import AppKit
import UniformTypeIdentifiers

// MARK: - ドロップ対応 WKWebView サブクラス
class DroppableWebView: WKWebView {
    var onURLDropped: ((URL) -> Void)?
    var onInteractionChanged: ((Bool) -> Void)?

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let valid = hasValidFile(in: sender)
        return valid ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        return hasValidFile(in: sender) ? .copy : []
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        return hasValidFile(in: sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        guard let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] else {
            return false
        }
        if let url = urls.first {
            onURLDropped?(url)
            return true
        }
        return false
    }

    private func hasValidFile(in sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        return pb.canReadObject(forClasses: [NSURL.self], options: nil)
    }

    // MARK: - Mouse Interaction
    override func mouseDown(with event: NSEvent) {
        onInteractionChanged?(true)
        let pt = convert(event.locationInWindow, from: nil)
        evaluateJavaScript("if (typeof PanmoveFromNative === 'function') { PanmoveFromNative(\(pt.x), \(pt.y), 0) }")
    }
    
    override func mouseDragged(with event: NSEvent) {
        onInteractionChanged?(true)
        let pt = convert(event.locationInWindow, from: nil)
        evaluateJavaScript("if (typeof PanmoveFromNative === 'function') { PanmoveFromNative(\(pt.x), \(pt.y), 1) }")
    }
    
    override func mouseUp(with event: NSEvent) {
        onInteractionChanged?(false)
    }
    
    override func rightMouseDown(with event: NSEvent) {
        onInteractionChanged?(true)
        let pt = convert(event.locationInWindow, from: nil)
        evaluateJavaScript("if (typeof Panmove2FromNative === 'function') { Panmove2FromNative(\(pt.x), \(pt.y), 0) }")
    }
    
    override func rightMouseDragged(with event: NSEvent) {
        onInteractionChanged?(true)
        let pt = convert(event.locationInWindow, from: nil)
        evaluateJavaScript("if (typeof Panmove2FromNative === 'function') { Panmove2FromNative(\(pt.x), \(pt.y), 1) }")
    }

    override func rightMouseUp(with event: NSEvent) {
        onInteractionChanged?(false)
    }
    
    override func scrollWheel(with event: NSEvent) {
        evaluateJavaScript("if (typeof PinchFromNative === 'function') { PinchFromNative(\(-event.deltaY), 0, 1) }")
    }
    
    override func magnify(with event: NSEvent) {
        evaluateJavaScript("if (typeof PinchFromNative === 'function') { PinchFromNative(\(event.magnification * 10), 0, 1) }")
    }
}

// MARK: - Weak Script Message Handler proxy (breaks Coordinator retain cycle)
// WKUserContentController holds a strong reference to any added message handler.
// Without this proxy, the Coordinator (and its WKWebView) are never released.
class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?
    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(ucc, didReceive: message)
    }
}

// MARK: - SwiftUI ラッパー
struct WebViewPreview: NSViewRepresentable {
    let url: URL?
    @Binding var stereoMode: Int
    @Binding var focus: Double
    @Binding var fov: Double
    @Binding var depth: Double
    @Binding var isSwapped: Bool
    @Binding var reloadSignal: Bool
    @Binding var nstSignal: Bool
    @Binding var saveImageSignal: Bool
    let isSharpMode: Bool
    @Binding var roll: Double
    @Binding var zoomSensitivity: Double
    @Binding var backgroundColor: String
    @Binding var isInteracting: Bool

    @Binding var backgroundColorBottom: String
    @Binding var bgMode: Int
    @Binding var exportFrameSignal: Int
    @Binding var exportProgress: Double
    @Binding var exportPreset: String
    @Binding var isExportingVideo: Bool
    var orbitAngle: Double
    var orbitDirection: Int
    var moveAmount: Double
    @Binding var repeats: Double
    @Binding var prepareSignal: Int
    @Binding var moveAxis: String
    @Binding var captureBookmarkSignal: Int
    @Binding var hasAutoCapturedInitial: Bool
    @Binding var bookmarks: [Bookmark]
    @Binding var selectedBookmarkId: UUID?
    @Binding var jumpToBookmark: Bookmark?
    var isSmoothTransition: Bool = true
    var isPlayContinuously: Bool = false
    var isLoopSequence: Bool = true
    var exportFrameDrop: Int = 60
    var playbackSpeed: Double = 1.0
    @Binding var isPreviewing: Bool
    var totalSequenceDuration: Double
    var playbackStartOffset: Double = 0.0
    
    @Binding var zoomInSignal: Bool
    @Binding var zoomOutSignal: Bool
    var isActive: Bool = true
    var gpuReleaseSignal: Int = 0  // Flush GPU memory on scene switch

    var exportWidth: Double = 1920
    var exportHeight: Double = 1080
    var onFrameCaptured: ((NSImage) -> Void)?
    var onBookmarkCaptured: ((Bookmark) -> Void)?
    var onURLDropped: ((URL) -> Void)?

    func makeNSView(context: Context) -> DroppableWebView {
        let webConfiguration = WKWebViewConfiguration()

        // Use a UNIQUE process pool per WebView session so that when the
        // WebView is destroyed, macOS can fully reclaim the associated
        // HydraRenderingService GPU process and all its Metal allocations.
        // Sharing a pool would keep the GPU process alive indefinitely
        // and cause Metal buffer accumulation across launches.
        webConfiguration.processPool = WKProcessPool()

        // Non-persistent store: all data lives in RAM and is released with the WebView.
        webConfiguration.websiteDataStore = WKWebsiteDataStore.nonPersistent()

        webConfiguration.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        webConfiguration.setValue(true, forKey: "allowUniversalAccessFromFileURLs")
        
        // Disable unnecessary system-level integrations to reduce Hydra/Compositor load
        webConfiguration.allowsAirPlayForMediaPlayback = false
        webConfiguration.preferences.isElementFullscreenEnabled = false
        webConfiguration.preferences.isTextInteractionEnabled = false
        if #available(macOS 13.3, *) {
            // Only enable developer extras (Inspector) if needed, currently on for debugging
            // webConfiguration.preferences.isDeveloperExtrasEnabled = true
        }
        
        // Wrap coordinator in a weak proxy to prevent WKUserContentController
        // from holding a strong reference to Coordinator (causing retain cycle & leak).
        let proxy = WeakScriptMessageHandler(context.coordinator)
        webConfiguration.userContentController.add(proxy, name: "frameReady")
        webConfiguration.userContentController.add(proxy, name: "bookmarkReady")
        webConfiguration.userContentController.add(proxy, name: "paramUpdate")
        webConfiguration.userContentController.add(proxy, name: "playbackProgress")
        webConfiguration.userContentController.add(proxy, name: "playbackFinished")
        webConfiguration.userContentController.add(proxy, name: "jsLog")
        webConfiguration.userContentController.add(proxy, name: "plyReady")
        webConfiguration.userContentController.add(proxy, name: "splatReady")

        let schemeHandler = SplatStereoSchemeHandler()
        webConfiguration.setURLSchemeHandler(schemeHandler, forURLScheme: "ssplat")

        if #available(macOS 14.0, *) {
            webConfiguration.defaultWebpagePreferences.allowsContentJavaScript = true
        } else {
            webConfiguration.preferences.javaScriptEnabled = true
        }

        let initialFrame = NSRect(x: 0, y: 0, width: 800, height: 600)
        let webView = DroppableWebView(frame: initialFrame, configuration: webConfiguration)
        context.coordinator.currentWebView = webView  // Store reference immediately for cleanup
        webView.autoresizingMask = [.width, .height]
        
        webView.setValue(false, forKey: "drawsBackground")

        if #available(macOS 13.3, *) {
            webView.isInspectable = true
        }

        webView.navigationDelegate = context.coordinator
        webView.onURLDropped = { url in
            DispatchQueue.main.async {
                onURLDropped?(url)
            }
        }
        webView.onInteractionChanged = { interacting in
            DispatchQueue.main.async {
                isInteracting = interacting
            }
        }

        context.coordinator.lastLoadedURL = self.url
        context.coordinator.loadHTML(into: webView, parent: self)

        return webView
    }

    func updateNSView(_ nsView: DroppableWebView, context: Context) {
        let coord = context.coordinator
        coord.parent = self
        
        if saveImageSignal && isActive {
            DispatchQueue.main.async { saveImageSignal = false }
            
            nsView.evaluateJavaScript("if (typeof GetImageDataURL === 'function') { GetImageDataURL(3840, 2160) } else { null }") { result, error in
                if let dataURL = result as? String {
                    self.saveImageFromDataURL(dataURL)
                } else {
                    nsView.takeSnapshot(with: nil) { image, error in
                        if let image = image {
                            self.saveNSImage(image)
                        }
                    }
                }
            }
            return
        }

        if nstSignal && isActive {
            DispatchQueue.main.async { nstSignal = false }
            coord.loadHTML(into: nsView, parent: self, isNST: true)
            return 
        }

        if nsView.isLoading {
            return
        }

        let needsParamUpdate = coord.lastSyncedStereoMode != stereoMode ||
                               coord.lastSyncedFocus != focus ||
                               coord.lastSyncedFov != fov ||
                               coord.lastSyncedDepth != depth ||
                               coord.lastSyncedIsSwapped != isSwapped ||
                               coord.lastSyncedRoll != roll ||
                               coord.lastSyncedZoomSensitivity != zoomSensitivity ||
                               coord.lastSyncedBackgroundColor != backgroundColor ||
                               coord.lastSyncedBackgroundColorBottom != backgroundColorBottom ||
                               coord.lastSyncedBackgroundMode != bgMode ||
                               coord.lastSyncedStereoBorderSize != AppSettings.shared.stereoBorderSize
        
        if needsParamUpdate && !isPreviewing && !isExportingVideo {
            let params: [String: Any] = [
                "stereoMode": stereoMode,
                "focus": focus,
                "fov": fov,
                "depth": depth,
                "isSwapped": isSwapped,
                "roll": roll,
                "zoomSensitivity": zoomSensitivity,
                "backgroundColor": backgroundColor,
                "backgroundColorBottom": backgroundColorBottom,
                "bgMode": bgMode,
                "stereoBorderSize": AppSettings.shared.stereoBorderSize,
                "stereoBorderColor": AppSettings.shared.stereoBorderColor
            ]
            
            if let data = try? JSONSerialization.data(withJSONObject: params),
               let json = String(data: data, encoding: .utf8) {
                nsView.evaluateJavaScript("if (typeof UpdateParamsFromNative === 'function') { UpdateParamsFromNative(\(json)) }")
                
                coord.lastSyncedStereoMode = stereoMode
                coord.lastSyncedFocus = focus
                coord.lastSyncedFov = fov
                coord.lastSyncedDepth = depth
                coord.lastSyncedIsSwapped = isSwapped
                coord.lastSyncedRoll = roll
                coord.lastSyncedZoomSensitivity = zoomSensitivity
                coord.lastSyncedBackgroundColor = backgroundColor
                coord.lastSyncedBackgroundColorBottom = backgroundColorBottom
                coord.lastSyncedBackgroundMode = bgMode
                coord.lastSyncedStereoBorderSize = AppSettings.shared.stereoBorderSize
            }
        }

        // GPU flush: when gpuReleaseSignal advances, load about:blank first to free Metal buffers.
        // The reloadSignal (which immediately follows) will then load the new scene into a clean GPU state.
        if gpuReleaseSignal > coord.lastProcessedGPUReleaseID && isActive {
            coord.lastProcessedGPUReleaseID = gpuReleaseSignal
            nsView.load(URLRequest(url: URL(string: "about:blank")!))
            // Don't return - let reloadSignal process in the same cycle
        }

        if reloadSignal && isActive {
            DispatchQueue.main.async { reloadSignal = false }
            coord.isPageLoaded = false
            coord.lastLoadedURL = nil
            coord.lastInjectedPLYPath = url?.path
            coord.hasAutoCapturedInitial = false
            coord.loadHTML(into: nsView, parent: self)
            return
        }

        if let currentPLYPath = url?.path, coord.lastInjectedPLYPath != currentPLYPath {
            coord.lastInjectedPLYPath = currentPLYPath
            if coord.isPageLoaded {
                coord.hasAutoCapturedInitial = false
                coord.injectPLYData(into: nsView)
            } else {
                print("[Swift] Model changed, loading HTML page first...")
                coord.hasAutoCapturedInitial = false
                coord.loadHTML(into: nsView, parent: self)
            }
            return
        }

        if prepareSignal > coord.lastProcessedPrepareID {
            nsView.evaluateJavaScript("if (typeof PrepareForExport === 'function') { PrepareForExport() }")
            coord.lastProcessedPrepareID = prepareSignal
        }

        if exportFrameSignal > coord.lastProcessedExportFrameID {
            nsView.evaluateJavaScript("if (typeof SetAnimationFrameFromNative === 'function') { SetAnimationFrameFromNative(\(exportProgress), '\(exportPreset)', \(isExportingVideo), \(orbitAngle), \(orbitDirection), \(moveAmount), \(repeats), \(exportWidth), \(exportHeight), '\(moveAxis)') }")
            coord.lastProcessedExportFrameID = exportFrameSignal
        }

        if captureBookmarkSignal > coord.lastProcessedCaptureID && isActive {
            nsView.evaluateJavaScript("if (typeof CaptureBookmark === 'function') { CaptureBookmark() }")
            coord.lastProcessedCaptureID = captureBookmarkSignal
        }

            let bookmarksContentKey = bookmarks.map { 
                "\($0.id)_\($0.duration)_\($0.interpolation)_\(String(format: "%.1f", $0.position.first ?? 0))_\(Int($0.focus))_\(Int($0.depth))_\(Int($0.fov))_\(Int($0.roll))_\($0.useCameraShake)_\($0.shakeAmount)_\($0.shakeSpeed)" 
            }.joined(separator: "|")
            let bookmarkStateKey = "\(bookmarks.count)_\(bookmarksContentKey)_\(isSmoothTransition)_\(isPlayContinuously)_\(isLoopSequence)_\(String(format: "%.2f", playbackSpeed))_\(exportPreset)_\(exportFrameDrop)"
            
            let playbackParamsKey = "\(String(format: "%.2f", totalSequenceDuration))_\(exportPreset)_\(Int(orbitAngle))_\(orbitDirection)_\(String(format: "%.2f", moveAmount))_\(repeats)_\(moveAxis)_\(isLoopSequence)_\(String(format: "%.2f", playbackStartOffset))"
            
            let needsBookmarkSync = (coord.lastSyncedBookmarkStateKey != bookmarkStateKey)
            
            if needsBookmarkSync {
                let shouldForceImmediate = isPreviewing && (!coord.isInternalPlaybackActive || coord.lastSyncedPlaybackParamsKey != playbackParamsKey)
                
                coord.queueBookmarkSync(
                    nsView: nsView,
                    bookmarks: bookmarks,
                    isSmooth: isSmoothTransition,
                    isContinuous: isPlayContinuously,
                    isLoop: isLoopSequence,
                    speed: playbackSpeed,
                    preset: exportPreset,
                    globalFrameDrop: exportFrameDrop,
                    totalDuration: totalSequenceDuration,
                    forceImmediate: shouldForceImmediate
                )
                coord.lastSyncedBookmarkStateKey = bookmarkStateKey
            }
            
            if isPreviewing {
                let playbackStartKey = "\(String(format: "%.3f", totalSequenceDuration))_\(exportPreset)_\(Int(orbitAngle))_\(orbitDirection)_\(String(format: "%.2f", moveAmount))_\(repeats)_\(moveAxis)_\(isLoopSequence)_\(String(format: "%.3f", playbackStartOffset))"
                
                let now = Date().timeIntervalSince1970
                let timeSinceLastCommand = now - coord.lastPlaybackCommandTime
                
                let isSameKey = (coord.lastSyncedPlaybackStartKey == playbackStartKey)
                
                if !coord.isInternalPlaybackActive || !isSameKey {
                    if timeSinceLastCommand > 0.25 {
                        let js = "try { if (typeof StartInternalPlayback === 'function') { StartInternalPlayback(\(totalSequenceDuration), '\(exportPreset)', \(orbitAngle), \(orbitDirection), \(moveAmount), \(repeats), '\(moveAxis)', \(isLoopSequence), \(playbackStartOffset)); } } catch(e) { console.error(e); }"
                        nsView.evaluateJavaScript(js)
                        coord.lastPlaybackCommandTime = now
                        coord.isInternalPlaybackActive = true
                        coord.lastSyncedPlaybackStartKey = playbackStartKey
                    }
                } else if coord.lastSyncedPlaybackParamsKey != playbackParamsKey {
                    if exportPreset != "bookmark" {
                        nsView.evaluateJavaScript("try { if (typeof UpdatePlaybackParams === 'function') { UpdatePlaybackParams(\(String(format: "%.3f", orbitAngle)), \(Int(orbitDirection)), \(String(format: "%.3f", moveAmount)), \(Int(repeats)), '\(moveAxis)', \(isLoopSequence)); } } catch(e) { console.error(e); }")
                    }
                    coord.lastSyncedPlaybackParamsKey = playbackParamsKey
                }
            } else {
                if coord.isInternalPlaybackActive {
                    let now = Date().timeIntervalSince1970
                    if (now - coord.lastPlaybackCommandTime) > 0.25 {
                        nsView.evaluateJavaScript("try { if (typeof StopInternalPlayback === 'function') { StopInternalPlayback(); } } catch(e) { console.error(e); }")
                        coord.isInternalPlaybackActive = false
                        coord.lastSyncedPlaybackStartKey = ""
                        coord.lastSyncedPlaybackParamsKey = ""
                        coord.lastPlaybackCommandTime = now
                    }
                }
                coord.lastSyncedPreset = exportPreset
            }
            
            if let bookmark = jumpToBookmark {
                if let data = try? JSONEncoder().encode(bookmark), let json = String(data: data, encoding: .utf8) {
                    nsView.evaluateJavaScript("try { if (typeof JumpToBookmark === 'function') { JumpToBookmark(\(json)) } } catch(e) { console.error(e); }")
                }
                DispatchQueue.main.async { jumpToBookmark = nil }
            }

            if zoomInSignal && isActive {
                nsView.evaluateJavaScript("if (typeof zoomIn === 'function') { zoomIn() }")
                DispatchQueue.main.async { zoomInSignal = false }
            }
            if zoomOutSignal && isActive {
                nsView.evaluateJavaScript("if (typeof zoomOut === 'function') { zoomOut() }")
                DispatchQueue.main.async { zoomOutSignal = false }
            }
        }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    static func dismantleNSView(_ nsView: DroppableWebView, coordinator: Coordinator) {
        coordinator.performCleanup(on: nsView)
    }

    struct BookmarkJS: Codable {
        let id: UUID
        let position: [Double]
        let target: [Double]
        let up: [Double]
        let fov: Double
        let roll: Double
        let focus: Double
        let depth: Double
        let duration: Double
        let waitTime: Double
        let interpolation: String
        let fps: Int
        let useFrameDrop: Bool
        let useCameraShake: Bool
        let shakeAmount: Int
        let shakeSpeed: Int
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: WebViewPreview
        var pendingFileURL: String? = nil
        var initialFileHandled: Bool = false
        weak var currentWebView: WKWebView? = nil
        
        var lastSyncedBookmarksCount: Int = -1
        var lastSyncedIsSmooth: Bool = false
        var lastSyncedIsContinuous: Bool = false
        var lastSyncedIsLoop: Bool = false
        var lastSyncedSpeed: Double = -1.0
        var lastSyncedPreset: String = ""
        var lastSyncedTotalDuration: Double = -1.0
        var isInternalPlaybackActive: Bool = false
        var lastSyncedPlaybackStartKey: String = ""
        var lastSyncedPlaybackParamsKey: String = ""
        var lastSyncedBookmarkStateKey: String = ""
        var lastPlaybackCommandTime: TimeInterval = 0
        var lastLoadedURL: URL? = nil
        var lastInjectedPLYPath: String? = nil
        var isPageLoaded: Bool = false
        var isLoadingPage: Bool = false
        
        var lastProcessedExportFrameID: Int = 0
        var lastProcessedPrepareID: Int = 0
        var lastProcessedCaptureID: Int = 0
        var lastProcessedGPUReleaseID: Int = 0  // Tracks GPU flush signal
        var hasAutoCapturedInitial = false

        func loadHTML(into webView: WKWebView, parent: WebViewPreview, isNST: Bool = false) {
            if isLoadingPage { return }
            isLoadingPage = true
            isPageLoaded = false

            // Free the current WebGL context before loading a new page.
            // This forces HydraRenderingService to release Metal buffers immediately
            // rather than waiting for GC, preventing accumulation across PLY switches.
            webView.evaluateJavaScript("""
            (function() {
                try {
                    if (typeof CleanupEngine === 'function') { CleanupEngine(); }
                    var canvas = document.querySelector('canvas');
                    if (canvas) {
                        var gl = canvas.getContext('webgl2') || canvas.getContext('webgl');
                        if (gl) {
                            var ext = gl.getExtension('WEBGL_lose_context');
                            if (ext) { ext.loseContext(); }
                        }
                    }
                } catch(e) {}
            })();
            """)

            guard let htmlURL = Bundle.main.url(forResource: "gaus3d", withExtension: "html") else {
                print("[Swift] ERROR: gaus3d.html not found in bundle!")
                return
            }
            let bundleDir = htmlURL.deletingLastPathComponent()
            
            var queryString = "?nreso=1"
            queryString += "&mode=\(parent.isSharpMode ? 0 : 1)"
            queryString += "&st=\(parent.stereoMode)"
            queryString += "&swap=\(parent.isSwapped ? 1 : 0)"
            queryString += "&roll=\(parent.roll)"
            if isNST { queryString += "&nst=1" }
            if let encodedBG = parent.backgroundColor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                queryString += "&bg=\(encodedBG)"
            }
            queryString += "&bsize=\(AppSettings.shared.stereoBorderSize)"
            if let encodedBCol = AppSettings.shared.stereoBorderColor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                queryString += "&bcol=\(encodedBCol)"
            }

            if let plyURL = parent.url {
                // Start security-scoped access so the app process can read this file after page load.
                _ = plyURL.startAccessingSecurityScopedResource()
                self.lastInjectedPLYPath = plyURL.path
                // NOTE: PLY data is injected via userContentController("plyReady")
            }

            // Use the clean htmlURL directly and append query string via string manipulation
            let finalURLString = htmlURL.absoluteString + queryString
            if let loadURL = URL(string: finalURLString) {
                print("[Swift] loadFileURL: \(loadURL.lastPathComponent) allowingReadAccessTo: \(bundleDir.path)")
                webView.loadFileURL(loadURL, allowingReadAccessTo: bundleDir)
            }
        }
        
        // Parameter cache for change detection
        var lastSyncedStereoMode: Int = -1
        var lastSyncedFocus: Double = -1.0
        var lastSyncedFov: Double = -1.0
        var lastSyncedDepth: Double = -1.0
        var lastSyncedIsSwapped: Bool = false
        var lastSyncedRoll: Double = -1.0
        var lastSyncedZoomSensitivity: Double = -1.0
        var lastSyncedBackgroundColor: String = ""
        var lastSyncedBackgroundColorBottom: String = ""
        var lastSyncedBackgroundMode: Int = 0
        var lastSyncedStereoBorderSize: Double = 0.0
        
        private var bookmarkSyncWorkItem: DispatchWorkItem?
        private var pendingSyncData: (bookmarks: [Bookmark], isSmooth: Bool, isContinuous: Bool, isLoop: Bool, speed: Double, preset: String, globalFrameDrop: Int, totalDuration: Double)?

        init(_ parent: WebViewPreview) {
            self.parent = parent
            super.init()
            
            // Register for app termination to ensure we cleanup GPU resources
            NotificationCenter.default.addObserver(self, selector: #selector(cleanup), name: NSApplication.willTerminateNotification, object: nil)
        }

        @objc func cleanup() {
            guard let webView = currentWebView else { return }
            print("[Swift] Deep cleaning WebView resources...")
            performCleanup(on: webView)
        }

        func performCleanup(on webView: WKWebView) {
            print("[Swift] Performing WebView cleanup...")

            // 1. App-level GPU resource disposal + explicit WebGL context teardown.
            //    Losing the WebGL context forces the GPU driver to immediately release
            //    all Metal buffers allocated for 3DGS rendering in HydraRenderingService.
            let gpuReleaseJS = """
            (function() {
                try {
                    if (typeof CleanupEngine === 'function') { CleanupEngine(); }
                    var canvas = document.querySelector('canvas');
                    if (canvas) {
                        var gl = canvas.getContext('webgl2') || canvas.getContext('webgl');
                        if (gl) {
                            var ext = gl.getExtension('WEBGL_lose_context');
                            if (ext) { ext.loseContext(); }
                        }
                    }
                } catch(e) {}
            })();
            """
            webView.evaluateJavaScript(gpuReleaseJS)

            // 2. Load about:blank to unload the page and release remaining page assets
            webView.load(URLRequest(url: URL(string: "about:blank")!))

            // 3. Stop loading and clear delegates immediately
            webView.stopLoading()
            webView.navigationDelegate = nil
            webView.uiDelegate = nil

            // 4. Remove message handlers to break retain cycles
            let ucc = webView.configuration.userContentController
            for name in ["frameReady", "bookmarkReady", "paramUpdate",
                         "playbackProgress", "playbackFinished", "jsLog", "plyReady", "splatReady"] {
                ucc.removeScriptMessageHandler(forName: name)
            }

            // 5. Purge ephemeral data store (belt-and-suspenders)
            let dataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
            webView.configuration.websiteDataStore.removeData(ofTypes: dataTypes,
                                                              modifiedSince: Date(timeIntervalSince1970: 0)) {
                print("[Swift] WebView data store purged.")
            }

            // 6. Remove from view hierarchy
            webView.removeFromSuperview()

            currentWebView = nil
        }

        deinit {
            cleanup()
            NotificationCenter.default.removeObserver(self)
        }

        func queueBookmarkSync(nsView: WKWebView, bookmarks: [Bookmark], isSmooth: Bool, isContinuous: Bool, isLoop: Bool, speed: Double, preset: String, globalFrameDrop: Int, totalDuration: Double, forceImmediate: Bool = false) {
            self.pendingSyncData = (bookmarks, isSmooth, isContinuous, isLoop, speed, preset, globalFrameDrop, totalDuration)
            
            bookmarkSyncWorkItem?.cancel()
            
            let workItem = DispatchWorkItem { [weak self, weak nsView] in
                guard let self = self, let nsView = nsView, let data = self.pendingSyncData else { return }
                
                // Strip thumbnails to keep IPC payload small
                let bookmarksJS = data.bookmarks.map { b in
                    BookmarkJS(
                        id: b.id,
                        position: b.position,
                        target: b.target,
                        up: b.up,
                        fov: b.fov,
                        roll: b.roll,
                        focus: b.focus,
                        depth: b.depth,
                        duration: b.duration,
                        waitTime: b.waitTime,
                        interpolation: b.interpolation,
                        fps: b.fps,
                        useFrameDrop: b.useFrameDrop,
                        useCameraShake: b.useCameraShake,
                        shakeAmount: b.shakeAmount,
                        shakeSpeed: b.shakeSpeed
                    )
                }
                
                if let encoded = try? JSONEncoder().encode(bookmarksJS), 
                   let json = String(data: encoded, encoding: .utf8) {
                    nsView.evaluateJavaScript("try { if (typeof SyncBookmarks === 'function') { SyncBookmarks(\(json), \(data.isSmooth), \(data.isContinuous), \(data.isLoop), \(data.speed), \(data.globalFrameDrop), \(data.totalDuration)) } } catch(e) { console.error(e); }")
                    
                    self.lastSyncedBookmarksCount = data.bookmarks.count
                    self.lastSyncedTotalDuration = data.bookmarks.reduce(0.0) { $0 + $1.duration + $1.waitTime }
                    self.lastSyncedIsSmooth = data.isSmooth
                    self.lastSyncedIsContinuous = data.isContinuous
                    self.lastSyncedIsLoop = data.isLoop
                    self.lastSyncedSpeed = data.speed
                    self.lastSyncedPreset = data.preset
                }
                self.bookmarkSyncWorkItem = nil
            }
            
            bookmarkSyncWorkItem = workItem
            if forceImmediate {
                workItem.perform()
            } else {
                // 250ms debounce to prevent IPC flooding with large JSON payloads
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: workItem)
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            print("WebContent process terminated (crashed). Reloading...")
            resetSyncState()
            webView.reload()
        }

        func resetSyncState() {
            lastSyncedBookmarksCount = -1
            lastSyncedIsSmooth = false
            lastSyncedIsContinuous = false
            lastSyncedIsLoop = false
            lastSyncedSpeed = -1.0
            lastSyncedPreset = ""
            lastSyncedTotalDuration = -1.0
            isInternalPlaybackActive = false
            lastSyncedPlaybackStartKey = ""
            lastSyncedPlaybackParamsKey = ""
            lastSyncedBookmarkStateKey = ""
            
            lastProcessedCaptureID = parent.captureBookmarkSignal
            lastProcessedPrepareID = parent.prepareSignal
            lastProcessedExportFrameID = parent.exportFrameSignal
            
            lastSyncedStereoMode = -1
            lastSyncedFocus = -1.0
            lastSyncedFov = -1.0
            lastSyncedDepth = -1.0
            lastSyncedIsSwapped = false
            lastSyncedRoll = -1.0
            lastSyncedZoomSensitivity = -1.0
            lastSyncedBackgroundColor = ""
            lastSyncedBackgroundColorBottom = ""
            lastSyncedStereoBorderSize = -1.0
        }
        private func toDouble(_ value: Any?) -> Double? {
            if let d = value as? Double { return d }
            if let i = value as? Int { return Double(i) }
            if let n = value as? NSNumber { return n.doubleValue }
            return nil
        }


        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "plyReady" {
                // JS module is fully initialized - NOW safe to inject PLY data.
                print("[Swift] plyReady received. Syncing params and injecting PLY data...")
                
                let params: [String: Any] = [
                    "stereoMode": parent.stereoMode,
                    "focus": parent.focus,
                    "fov": parent.fov,
                    "depth": parent.depth,
                    "isSwapped": parent.isSwapped,
                    "roll": parent.roll,
                    "zoomSensitivity": parent.zoomSensitivity,
                    "backgroundColor": parent.backgroundColor,
                    "backgroundColorBottom": parent.backgroundColorBottom,
                    "bgMode": parent.bgMode,
                    "stereoBorderSize": AppSettings.shared.stereoBorderSize,
                    "stereoBorderColor": AppSettings.shared.stereoBorderColor
                ]
                
                if let data = try? JSONSerialization.data(withJSONObject: params),
                   let json = String(data: data, encoding: .utf8) {
                    message.webView?.evaluateJavaScript("if (typeof UpdateParamsFromNative === 'function') { UpdateParamsFromNative(\(json)) }")
                    
                    self.lastSyncedStereoMode = parent.stereoMode
                    self.lastSyncedFocus = parent.focus
                    self.lastSyncedFov = parent.fov
                    self.lastSyncedDepth = parent.depth
                    self.lastSyncedIsSwapped = parent.isSwapped
                    self.lastSyncedRoll = parent.roll
                    self.lastSyncedZoomSensitivity = parent.zoomSensitivity
                    self.lastSyncedBackgroundColor = parent.backgroundColor
                    self.lastSyncedBackgroundColorBottom = parent.backgroundColorBottom
                    self.lastSyncedBackgroundMode = parent.bgMode
                    self.lastSyncedStereoBorderSize = AppSettings.shared.stereoBorderSize
                }

                injectPLYData(into: message.webView)
            }

            if message.name == "paramUpdate", let body = message.body as? [String: Any] {
                DispatchQueue.main.async { [self] in
                    if let f = toDouble(body["focus"]) { self.parent.focus = f }
                    if let fov = toDouble(body["fov"]) { self.parent.fov = fov }
                    if let d = toDouble(body["depth"]) { self.parent.depth = d }
                    if let r = toDouble(body["roll"]) { self.parent.roll = r }
                }
            }

            if message.name == "splatReady" {
                // Check local guard first to avoid races with SwiftUI state
                if self.hasAutoCapturedInitial { return }
                self.hasAutoCapturedInitial = true
                
                // Also update the global state for other components if needed
                DispatchQueue.main.async {
                    self.parent.hasAutoCapturedInitial = true
                }

                // The 3D model is definitively loaded and added to the scene.
                // This is the correct time to jump to a bookmark.
                print("[Swift] splatReady received. Performing auto-jump...")
                
                if let selectedId = self.parent.selectedBookmarkId,
                   let bookmark = self.parent.bookmarks.first(where: { $0.id == selectedId }) {
                    if let data = try? JSONEncoder().encode(bookmark), 
                       let json = String(data: data, encoding: .utf8) {
                        message.webView?.evaluateJavaScript("try { if (typeof JumpToBookmark === 'function') { JumpToBookmark(\(json)) } } catch(e) { console.error(e); }")
                    }
                }
                
                // If this is a fresh load (no bookmarks), add an initial keyframe automatically
                // Added a small delay to ensure the model has finished being added to the scene and rendered correctly.
                if self.parent.bookmarks.isEmpty {
                    print("[Swift] No bookmarks found. Waiting for render before capturing initial keyframe...")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        self.parent.captureBookmarkSignal += 1
                    }
                }
            }

            if message.name == "playbackProgress", let body = message.body as? [String: Any] {
                if let t = toDouble(body["t"]) {
                    DispatchQueue.main.async {
                        self.parent.exportProgress = t
                    }
                }
            }

            if message.name == "jsLog" {
                // Forward JS console.log to Xcode debugger output
                print("[JS] \(message.body)")
            }

            if message.name == "playbackFinished" {
                DispatchQueue.main.async {
                    self.parent.isPreviewing = false
                }
            }
            
            if message.name == "frameReady", let body = message.body as? [String: Any] {
                // Diagnostic logging for export progress
                if let t = toDouble(body["t"]) {
                    let progressPct = Int(t * 100)
                    if progressPct % 10 == 0 || progressPct < 5 { // Log start and every 10%
                        print("[Swift] Frame captured at t=\(String(format: "%.3f", t)) (\(progressPct)%)")
                    }
                }

                // Check for JS-side errors
                if let error = body["error"] as? String {
                    print("[Swift] ERROR in JS frame generation: \(error)")
                    // We still notify onFrameCaptured with nil perhaps, or just let it stall for now?
                    // Better to send a dummy blank frame to keep the video writer moving if possible, 
                    // but for now, letting the print guide the dev is a good start.
                }

                // If Base64 data is present, use it directly (Flicker-free path)
                if let dataURL = body["data"] as? String {
                    if let image = parent.imageFromDataURL(dataURL) {
                        parent.onFrameCaptured?(image)
                        return
                    }
                }
                
                // Fallback to takeSnapshot if data is missing or invalid
                if let webView = message.webView {
                    print("[Swift] WARN: frameReady missing data, falling back to takeSnapshot")
                    
                    // DEFENSIVE: Verify geometry before snapshotting to avoid "Invalid view geometry" crashes
                    if webView.frame.width < 1.0 || webView.frame.height < 1.0 {
                        print("[Swift] ERROR: Invalid WebView geometry for capture: \(webView.frame.width)x\(webView.frame.height). Skipping frame.")
                        // Don't retry immediately to avoid infinite loop of console noise
                        return
                    }

                    webView.takeSnapshot(with: nil) { [weak self] image, error in
                        if let error = error {
                            print("[Swift] ERROR: Snapshot failed: \(error.localizedDescription). Retrying...")
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                 self?.parent.exportFrameSignal += 1
                            }
                            return
                        }
                        if let image = image {
                            self?.parent.onFrameCaptured?(image)
                        }
                    }
                }
            }
            
            if message.name == "bookmarkReady", let body = message.body as? [String: Any] {
                let id = UUID()
                let thumbnailData: Data? = {
                    guard let dataURL = body["thumbnail"] as? String,
                          let url = URL(string: dataURL) else { return nil }
                    return try? Data(contentsOf: url)
                }()
                
                let position = body["position"] as? [Double] ?? [0,0,0]
                let target = body["target"] as? [Double] ?? [0,0,0]
                let up = body["up"] as? [Double] ?? [0,1,0]
                let fov = toDouble(body["fov"]) ?? 45.0
                let roll = toDouble(body["roll"]) ?? 0.0
                let focus = toDouble(body["focus"]) ?? 0.0
                let depth = toDouble(body["depth"]) ?? 30.0
                
                let bookmark = Bookmark(
                    id: id,
                    thumbnail: thumbnailData,
                    position: position,
                    target: target,
                    up: up,
                    fov: fov,
                    roll: roll,
                    focus: focus,
                    depth: depth,
                    fps: 60
                )
                parent.onBookmarkCaptured?(bookmark)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            print("WebView didFinishNavigation.")
            self.isPageLoaded = true
            self.isLoadingPage = false
            DispatchQueue.main.async {
                self.parent.reloadSignal = false
            }
            // Store the webView reference so plyReady handler can use it.
            // PLY injection happens in userContentController when "plyReady" is received
            // (i.e., after the ES module script has fully executed and LoadFromBase64 is defined).
            self.currentWebView = webView
        }
        
        func injectPLYData(into webView: WKWebView?) {
            guard let webView = webView, let plyURL = parent.url else { 
                print("[Swift] injectPLYData aborted: webView or URL is nil")
                return 
            }
            let fileName = plyURL.lastPathComponent
            let safeFileName = fileName
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "'", with: "\\'")
            
            // Construct ssplat:// URL for the local file
            // The SplatStereoSchemeHandler expects ssplat://host/local/<full-path>
            let ssplatURL = "ssplat://host/local\(plyURL.path)"
            
            print("[Swift] Injecting PLY URL: \(ssplatURL)")
            let js = "if (typeof window.LoadFromURL === 'function') { window.LoadFromURL('\(ssplatURL)', '\(safeFileName)'); }"
            
            DispatchQueue.main.async {
                webView.evaluateJavaScript(js) { _, error in
                    if let error = error {
                        print("[Swift] LoadFromURL JS error: \(error)")
                    } else {
                        print("[Swift] LoadFromURL command injected successfully.")
                    }
                }
            }
        }
    }
    
    private func imageFromDataURL(_ dataURL: String) -> NSImage? {
        guard let url = URL(string: dataURL),
              let data = try? Data(contentsOf: url) else { return nil }
        return NSImage(data: data)
    }

    private func saveNSImage(_ image: NSImage) {
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png]
        
        let baseName = AppSettings.shared.currentProjectURL?.deletingPathExtension().lastPathComponent ?? url?.deletingPathExtension().lastPathComponent ?? "capture"
        savePanel.nameFieldStringValue = baseName + ".png"
        savePanel.begin { response in
            if response == .OK, let url = savePanel.url {
                if let tiffData = image.tiffRepresentation,
                   let bitmap = NSBitmapImageRep(data: tiffData),
                   let pngData = bitmap.representation(using: .png, properties: [:]) {
                    try? pngData.write(to: url)
                }
            }
        }
    }

    private func saveImageFromDataURL(_ dataURL: String) {
        // "data:image/png;base64,..." をパース
        guard let url = URL(string: dataURL),
              let data = try? Data(contentsOf: url),
              let image = NSImage(data: data) else { return }
        saveNSImage(image)
    }

    func setStereoBorder(nsView: WKWebView, size: Double, hex: String) {
        nsView.evaluateJavaScript("if (typeof SetStereoBorderFromNative === 'function') { SetStereoBorderFromNative(\(size), '\(hex)') }")
    }
}

class SplatStereoSchemeHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(NSError(domain: "SplatStereoScheme", code: -1, userInfo: nil))
            return
        }
        
        // All resources are served from the SAME host (ssplat://host) to satisfy Same-Origin Policy.
        // Path routing:
        //   /bundle/<filename>  → App Bundle resource
        //   /local/<full-path>  → Local filesystem file
        let path = url.path  // e.g. "/bundle/gaus3d.html" or "/local/Users/okano/.../file.ply"
        
        if path.hasPrefix("/bundle/") {
            let fileName = String(path.dropFirst("/bundle/".count))
            let components = fileName.components(separatedBy: "/").last ?? fileName

            if let resourceDir = Bundle.main.resourceURL {
                let fileURL = resourceDir.appendingPathComponent(components)
                if FileManager.default.fileExists(atPath: fileURL.path) {
                    serveFile(at: fileURL, to: urlSchemeTask)
                } else {
                    print("[SchemeHandler] BUNDLE 404: \(components) at \(fileURL.path)")
                    urlSchemeTask.didFailWithError(NSError(domain: "SplatStereoScheme", code: 404, userInfo: [NSLocalizedDescriptionKey: "Resource not found in bundle: \(components)"]))
                }
            } else {
                urlSchemeTask.didFailWithError(NSError(domain: "SplatStereoScheme", code: 500, userInfo: [NSLocalizedDescriptionKey: "Bundle resourceURL not available"]))
            }
        } else if path.hasPrefix("/local/") {
            let filePath = "/" + String(path.dropFirst("/local/".count))
            let fileURL = URL(fileURLWithPath: filePath)
            
            let accessed = fileURL.startAccessingSecurityScopedResource()
            serveFile(at: fileURL, to: urlSchemeTask)
            if accessed {
                fileURL.stopAccessingSecurityScopedResource()
            }
        } else {
            urlSchemeTask.didFailWithError(NSError(domain: "SplatStereoScheme", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid path prefix: \(path)"]))
        }
    }
    
    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        // No-op
    }
    
    private func serveFile(at fileURL: URL, to task: WKURLSchemeTask) {
        autoreleasepool {
            print("[SchemeHandler] Serving: \(fileURL.path)")
            do {
                let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
                let mimeType = getMimeType(for: fileURL)
                
                let headers: [String: String] = [
                    "Content-Type": mimeType,
                    "Content-Length": "\(data.count)",
                    "Access-Control-Allow-Origin": "*",
                    "Cache-Control": "no-cache"
                ]
                
                let response = HTTPURLResponse(
                    url: task.request.url!,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: headers
                )!
                
                task.didReceive(response)
                task.didReceive(data)
                task.didFinish()
                print("[SchemeHandler] Served \(data.count) bytes (\(mimeType)): \(fileURL.lastPathComponent)")
            } catch {
                print("[SchemeHandler] ERROR reading \(fileURL.path): \(error)")
                let errResponse = HTTPURLResponse(url: task.request.url!, statusCode: 500, httpVersion: "HTTP/1.1", headerFields: nil)!
                task.didReceive(errResponse)
                task.didFinish()
            }
        }
    }
    
    private func getMimeType(for url: URL) -> String {
        let pathExtension = url.pathExtension.lowercased()
        switch pathExtension {
        case "html": return "text/html; charset=utf-8"
        case "js":   return "text/javascript; charset=utf-8"
        case "css":  return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "ply", "spz", "splat", "ksplat": return "application/octet-stream"
        default:
            if let type = UTType(filenameExtension: pathExtension) {
                return type.preferredMIMEType ?? "application/octet-stream"
            }
            return "application/octet-stream"
        }
    }
}
