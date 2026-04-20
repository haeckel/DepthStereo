import SwiftUI
import UniformTypeIdentifiers

extension Color {
    static let darkBlue = Color(red: 0.0, green: 0.3, blue: 0.75) // Deep Sapphire
    static let keyframePurple = Color(red: 0.45, green: 0.3, blue: 0.9) // Royal Indigo/Purple
    static let videoTeal = Color(red: 0.0, green: 0.55, blue: 0.65) // Ocean Cyan/Teal
    
    // Brighter versions with metallic/glassy feel
    static let brightBlue = Color(red: 0.4, green: 0.8, blue: 1.0)
    static let brightPurple = Color(red: 0.75, green: 0.65, blue: 1.0)
    static let brightTeal = Color(red: 0.4, green: 0.95, blue: 0.9)
}

// 3DGS 関連の拡張子定義
extension UTType {
    static var ply: UTType { UTType(filenameExtension: "ply")! }
    static var splat: UTType { UTType(filenameExtension: "splat")! }
    static var spz: UTType { UTType(filenameExtension: "spz")! }
    static var ksplat: UTType { UTType(filenameExtension: "ksplat")! }
}
struct Bookmark: Identifiable, Codable, Equatable {
    let id: UUID
    let thumbnail: Data? // Base64 or raw data
    let position: [Double]
    let target: [Double]
    let up: [Double]
    let fov: Double
    let roll: Double
    let focus: Double
    let depth: Double
    var duration: Double = 5.0
    var waitTime: Double = 0.0
    var interpolation: String = "default"
    var fps: Int = 10
    var useFrameDrop: Bool = false
    var useCameraShake: Bool = false
    var shakeAmount: Int = 5
    var shakeSpeed: Int = 5
    
    init(id: UUID, thumbnail: Data? = nil, position: [Double], target: [Double], up: [Double], fov: Double, roll: Double, focus: Double, depth: Double, duration: Double = 5.0, waitTime: Double = 0.0, interpolation: String = "default", fps: Int = 10, useFrameDrop: Bool = false, useCameraShake: Bool = false, shakeAmount: Int = 5, shakeSpeed: Int = 5) {
        self.id = id
        self.thumbnail = thumbnail
        self.position = position
        self.target = target
        self.up = up
        self.fov = fov
        self.roll = roll
        self.focus = focus
        self.depth = depth
        self.duration = duration
        self.waitTime = waitTime
        self.interpolation = interpolation
        self.fps = fps
        self.useFrameDrop = useFrameDrop
        self.useCameraShake = useCameraShake
        self.shakeAmount = shakeAmount
        self.shakeSpeed = shakeSpeed
    }

    enum CodingKeys: String, CodingKey {
        case id, thumbnail, position, target, up, fov, roll, focus, depth, duration, waitTime, interpolation, fps, useFrameDrop, useCameraShake, shakeAmount, shakeSpeed, shakeIntensity
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        thumbnail = try container.decodeIfPresent(Data.self, forKey: .thumbnail)
        position = try container.decode([Double].self, forKey: .position)
        target = try container.decode([Double].self, forKey: .target)
        up = try container.decode([Double].self, forKey: .up)
        fov = try container.decode(Double.self, forKey: .fov)
        roll = try container.decode(Double.self, forKey: .roll)
        focus = try container.decode(Double.self, forKey: .focus)
        depth = try container.decode(Double.self, forKey: .depth)
        duration = try container.decodeIfPresent(Double.self, forKey: .duration) ?? 5.0
        waitTime = try container.decodeIfPresent(Double.self, forKey: .waitTime) ?? 0.0
        interpolation = try container.decodeIfPresent(String.self, forKey: .interpolation) ?? "default"
        fps = try container.decodeIfPresent(Int.self, forKey: .fps) ?? 10
        useFrameDrop = try container.decodeIfPresent(Bool.self, forKey: .useFrameDrop) ?? false
        useCameraShake = try container.decodeIfPresent(Bool.self, forKey: .useCameraShake) ?? false
        shakeAmount = try container.decodeIfPresent(Int.self, forKey: .shakeAmount) ?? container.decodeIfPresent(Int.self, forKey: .shakeIntensity) ?? 5
        shakeSpeed = try container.decodeIfPresent(Int.self, forKey: .shakeSpeed) ?? 5
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(thumbnail, forKey: .thumbnail)
        try container.encode(position, forKey: .position)
        try container.encode(target, forKey: .target)
        try container.encode(up, forKey: .up)
        try container.encode(fov, forKey: .fov)
        try container.encode(roll, forKey: .roll)
        try container.encode(focus, forKey: .focus)
        try container.encode(depth, forKey: .depth)
        try container.encode(duration, forKey: .duration)
        try container.encode(waitTime, forKey: .waitTime)
        try container.encode(interpolation, forKey: .interpolation)
        try container.encode(fps, forKey: .fps)
        try container.encode(useFrameDrop, forKey: .useFrameDrop)
        try container.encode(useCameraShake, forKey: .useCameraShake)
        try container.encode(shakeAmount, forKey: .shakeAmount)
        try container.encode(shakeSpeed, forKey: .shakeSpeed)
    }
}

struct ProjectSettings: Codable {
    let stereoMode: Int
    let focus: Double
    let depth: Double
    let roll: Double
    let bgMode: Int
    let backgroundColor: String
    let backgroundColorBottom: String
    let displayMode: Int
    let stereoBorderSize: Double
    let stereoBorderColor: String

    enum CodingKeys: String, CodingKey {
        case stereoMode, focus, depth, roll, bgMode, backgroundColor, backgroundColorBottom, displayMode, stereoBorderSize, stereoBorderColor
    }

    init(stereoMode: Int, focus: Double, depth: Double, roll: Double, bgMode: Int, backgroundColor: String, backgroundColorBottom: String, displayMode: Int, stereoBorderSize: Double, stereoBorderColor: String) {
        self.stereoMode = stereoMode
        self.focus = focus
        self.depth = depth
        self.roll = roll
        self.bgMode = bgMode
        self.backgroundColor = backgroundColor
        self.backgroundColorBottom = backgroundColorBottom
        self.displayMode = displayMode
        self.stereoBorderSize = stereoBorderSize
        self.stereoBorderColor = stereoBorderColor
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stereoMode = try container.decode(Int.self, forKey: .stereoMode)
        focus = try container.decode(Double.self, forKey: .focus)
        depth = try container.decode(Double.self, forKey: .depth)
        roll = try container.decode(Double.self, forKey: .roll)
        bgMode = try container.decode(Int.self, forKey: .bgMode)
        backgroundColor = try container.decode(String.self, forKey: .backgroundColor)
        backgroundColorBottom = try container.decode(String.self, forKey: .backgroundColorBottom)
        displayMode = try container.decode(Int.self, forKey: .displayMode)
        stereoBorderSize = try container.decodeIfPresent(Double.self, forKey: .stereoBorderSize) ?? 2.0
        stereoBorderColor = try container.decodeIfPresent(String.self, forKey: .stereoBorderColor) ?? "#000000FF"
    }
}

struct ProjectData: Codable {
    let plyPath: String?
    let bookmarks: [Bookmark]
    let settings: ProjectSettings
    let exportPreset: String
    let exportDuration: Double
    let exportRepeats: Int
    let isSmoothTransition: Bool
    let isPlayContinuously: Bool
    let isLoopSequence: Bool
    let exportFrameDrop: Int
    let useFrameDrop: Bool

    enum CodingKeys: String, CodingKey {
        case plyPath, bookmarks, settings, exportPreset, exportDuration, exportRepeats, isSmoothTransition, isPlayContinuously, isLoopSequence, exportFrameDrop, useFrameDrop
    }

    init(plyPath: String?, bookmarks: [Bookmark], settings: ProjectSettings, exportPreset: String, exportDuration: Double, exportRepeats: Int, isSmoothTransition: Bool, isPlayContinuously: Bool, isLoopSequence: Bool, exportFrameDrop: Int, useFrameDrop: Bool) {
        self.plyPath = plyPath
        self.bookmarks = bookmarks
        self.settings = settings
        self.exportPreset = exportPreset
        self.exportDuration = exportDuration
        self.exportRepeats = exportRepeats
        self.isSmoothTransition = isSmoothTransition
        self.isPlayContinuously = isPlayContinuously
        self.isLoopSequence = isLoopSequence
        self.exportFrameDrop = exportFrameDrop
        self.useFrameDrop = useFrameDrop
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        plyPath = try container.decodeIfPresent(String.self, forKey: .plyPath)
        bookmarks = try container.decode([Bookmark].self, forKey: .bookmarks)
        settings = try container.decode(ProjectSettings.self, forKey: .settings)
        exportPreset = try container.decodeIfPresent(String.self, forKey: .exportPreset) ?? "bookmark"
        exportDuration = try container.decodeIfPresent(Double.self, forKey: .exportDuration) ?? 5.0
        exportRepeats = try container.decodeIfPresent(Int.self, forKey: .exportRepeats) ?? 1
        isSmoothTransition = try container.decodeIfPresent(Bool.self, forKey: .isSmoothTransition) ?? true
        isPlayContinuously = try container.decodeIfPresent(Bool.self, forKey: .isPlayContinuously) ?? false
        isLoopSequence = try container.decodeIfPresent(Bool.self, forKey: .isLoopSequence) ?? true
        exportFrameDrop = try container.decodeIfPresent(Int.self, forKey: .exportFrameDrop) ?? 60
        useFrameDrop = try container.decodeIfPresent(Bool.self, forKey: .useFrameDrop) ?? false
    }
}


struct ContentView: View {
    @StateObject fileprivate var runner = SHARPModelRunner()
    @StateObject fileprivate var settings = AppSettings.shared
    @Environment(\.undoManager) fileprivate var undoManager
    
    @State fileprivate var outputPLYURL: URL?
    @State fileprivate var missingPLYPath: String?
    @State fileprivate var errorMessage: String?
    
    // Viewer States
    @State fileprivate var reloadSignal: Bool = false
    @State fileprivate var nstSignal: Bool = false
    @State fileprivate var saveImageSignal: Bool = false
    @State fileprivate var isShowingPLYPreview = false
    @State fileprivate var gpuReleaseSignal: Int = 0  // Incremented to flush GPU memory before scene switch
    
    // Sheet States
    @State fileprivate var isShowingGenerationSheet = false
    @State fileprivate var isShowingBatchSheet = false
    
    // UI States
    @State fileprivate var isShowingInspector = true
    @State fileprivate var isAdjustingRoll = false
    @State fileprivate var lastStereoMode: Int = 0
    @State fileprivate var isViewerControlsExpanded = true
    @State fileprivate var isKeyframeSettingsExpanded = true
    @State fileprivate var scrollTarget: String? = nil
    @State fileprivate var isVideoExportExpanded = true
    @State fileprivate var isInteractingWithPreview = false
    
    // Video Export States
    @StateObject fileprivate var videoExporter = VideoExporter()
    @State fileprivate var isShowingVideoExportSheet = false
    @State fileprivate var exportFrameSignal: Int = 0
    @State fileprivate var exportProgress = 0.0
    @State fileprivate var exportPreset: String = "bookmark" // Default to bookmark sequence
    @State fileprivate var exportFrameDrop: Int = 6 // Default to 6fps when enabled
    @State fileprivate var useFrameDrop: Bool = false
    @State fileprivate var isExportingVideo = false
    @State fileprivate var exportOrbitAngle: Double = 20.0
    @State fileprivate var exportOrbitDirection: Double = 1.0 // 1.0: CCW, -1.0: CW
    @State fileprivate var exportMoveAmount: Double = 1.0 // Added for intensity
    @State fileprivate var exportMoveAxis: String = "horizontal" // horizontal or vertical
    @State fileprivate var exportRepeats: Int = 1 // Added for cycle count
    @State fileprivate var exportPrepareSignal: Int = 0 // Added
    @State fileprivate var captureBookmarkSignal: Int = 0 // Added
    @State fileprivate var zoomInSignal = false // Added
    @State fileprivate var zoomOutSignal = false // Added

    
    // Video Settings
    @State fileprivate var exportDuration: Double = 5.0
    
    // Undo helper states
    @State private var initialSliderValues: [String: Double] = [:]

    @State fileprivate var exportFPS: Int = 60
    @State fileprivate var exportResolution = "1080p"
    @State fileprivate var isPreviewing = false
    @State fileprivate var previewTimer: Timer? = nil

    // Bookmark States
    @State fileprivate var bookmarks: [Bookmark] = []
    @State fileprivate var isSmoothTransition = true
    @State fileprivate var isPlayContinuously = false
    @State fileprivate var isLoopSequence = true
    @State fileprivate var playbackSpeed: Double = 1.0
    @State fileprivate var draggedBookmark: Bookmark? = nil
    @State fileprivate var dragOffset: CGFloat = 0
    @State fileprivate var initialDraggingIndex: Int? = nil
    @State fileprivate var bookmarksSnapshotBeforeDrag: [Bookmark]? = nil

    // Duration editing
    @State fileprivate var editingBookmarkId: IdentifiableUUID? = nil
    @State fileprivate var tempDuration: Double = 5.0
    @State fileprivate var tempDurationString: String = "5.0"
    @State fileprivate var jumpToBookmark: Bookmark? = nil
    @State fileprivate var selectedBookmarkId: UUID? = nil
    @State fileprivate var updatingBookmarkId: UUID? = nil
    @State fileprivate var isFullScreenPreview = false
    @State fileprivate var isHoveringRelinkLarge = false
    @State fileprivate var wasInspectorShowingBeforeFullScreen = true
    @State fileprivate var isShowingUnsavedChangesAlert = false
    @State fileprivate var isShowingNoKeyframesAlert = false
    @State fileprivate var hasAutoCapturedInitial = false
    @State fileprivate var pendingAction: PendingProjectAction? = nil
    
    enum PendingProjectAction {
        case new, load(URL), selectModel, selectProject, quit
    }
    
    fileprivate enum FileSelectMode {
        case model, project, all
    }

    // MARK: - Body
    var body: some View {
        detailView
            .inspector(isPresented: Binding(
                get: { isShowingInspector && !isFullScreenPreview },
                set: { isShowingInspector = $0 }
            )) {
                sidebarView()
                    .inspectorColumnWidth(min: 280, ideal: 300, max: 400)
            }
            .toolbar(isFullScreenPreview ? .hidden : .visible, for: .windowToolbar)
        .navigationTitle(settings.currentProjectURL?.lastPathComponent ?? (outputPLYURL?.lastPathComponent ?? String(localized: "toolbar_new_project")))
        .applySheetModifiers(parent: self)
        .applyNotificationModifiers(parent: self)
        .applyProjectChangeModifiers(parent: self)
        .applyDirtyCheckModifiers(parent: self)
        .alert(
            String(localized: "no_keyframes_title"),
            isPresented: $isShowingNoKeyframesAlert
        ) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("no_keyframes_message")
        }
    }
    
    // MARK: - Subviews
    
    @ViewBuilder
    private func sidebarView() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { // Spacing reduced from 24 to 12
                    // Stylish App Header
                    sidebarBranding
                        .padding(.top, 0) // Removed padding to move to absolute top
                        .padding(.horizontal, 4)

                    VStack(alignment: .leading, spacing: 12) { // Settings sections
                        // MARK: - Viewer Controls Section
                        SidebarZone(titleKey: "viewer_controls", icon: "slider.horizontal.3", tintColor: .darkBlue, isExpanded: $isViewerControlsExpanded) {
                            VStack(alignment: .leading, spacing: 12) {
                                    Picker("aspect_ratio", selection: Binding(
                                        get: { settings.displayMode },
                                        set: { updateSettingsWithUndo(\.displayMode, to: $0) }
                                    )) {
                                        Text("aspect_native").tag(0)
                                        Text("aspect_16_9").tag(1)
                                        Text("aspect_4_3").tag(2)
                                        Text("aspect_1_1").tag(3)
                                        Text("aspect_5_6").tag(4)
                                    }
                                    .pickerStyle(.menu)
                                
                                // Stereo Settings
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("stereo_mode")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Picker("stereo_mode", selection: Binding(
                                        get: { settings.stereoMode },
                                        set: { updateSettingsWithUndo(\.stereoMode, to: $0) }
                                    )) {
                                        Text("stereo_sbs").tag(0)
                                        Text("stereo_lrrl").tag(1)
                                        Text("stereo_dubois").tag(2)
                                        Text("stereo_color_anaglyph").tag(3)
                                        Text("stereo_gray_anaglyph").tag(4)
                                        Text("stereo_interlaced").tag(5)
                                        Text("stereo_2d").tag(6)
                                    }
                                    .pickerStyle(.menu)
                                
                                Group {
                                    VStack(alignment: .leading) {
                                        Text("viewer_focus_label \(Int(settings.focus))")
                                            .font(.caption)
                                        Slider(value: $settings.focus, in: -100...100, step: 1, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "focus", value: settings.focus) }
                                            else { endSliderUndo(for: "focus", property: \.focus) }
                                        })
                                            .tint(.brightBlue)
                                    }
                                    
                                    VStack(alignment: .leading) {
                                        Text("viewer_depth_label \(Int(settings.depth))")
                                            .font(.caption)
                                        Slider(value: $settings.depth, in: 0...200, step: 1, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "depth", value: settings.depth) }
                                            else { endSliderUndo(for: "depth", property: \.depth) }
                                        })
                                            .tint(.brightBlue)
                                    }
                                    
                                    VStack(alignment: .leading) {
                                        Text("viewer_zoom_label \(settings.fov, specifier: "%.1f")")
                                            .font(.caption)
                                        Slider(value: $settings.fov, in: 1.0...120.0, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "fov", value: settings.fov) }
                                            else { endSliderUndo(for: "fov", property: \.fov) }
                                        })
                                            .tint(.brightBlue)
                                    }
                                    
                                    VStack(alignment: .leading) {
                                        Text("camera_roll_label \(Int(settings.roll))")
                                            .font(.caption)
                                        Slider(value: $settings.roll, in: -90...90, step: 1, onEditingChanged: { editing in
                                            withAnimation(.easeInOut(duration: 0.2)) {
                                                isAdjustingRoll = editing
                                            }
                                            if editing { startSliderUndo(for: "roll", value: settings.roll) }
                                            else { endSliderUndo(for: "roll", property: \.roll) }
                                        })
                                        .tint(.brightBlue)
                                    }
                                }
                                .disabled(settings.stereoMode == 6)

                                .opacity(settings.stereoMode == 6 ? 0.5 : 1.0)
                                
                                if settings.stereoMode == 1 {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("stereo_border_settings")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        
                                        HStack {
                                            Text("stereo_border_size")
                                                .font(.caption2)
                                            Slider(value: $settings.stereoBorderSize, in: 0...10, step: 0.5, onEditingChanged: { editing in
                                                if editing { startSliderUndo(for: "border_size", value: settings.stereoBorderSize) }
                                                else { endSliderUndo(for: "border_size", property: \.stereoBorderSize) }
                                            })
                                                .tint(.darkBlue)
                                        }
                                        
                                        HStack {
                                            Text("stereo_border_color")
                                                .font(.caption2)
                                            Spacer()
                                            ColorPicker("", selection: Binding(
                                                get: { Color(hex: settings.stereoBorderColor) ?? .black },
                                                set: { updateSettingsWithUndo(\.stereoBorderColor, to: $0.toHex() ?? "#000000FF") }
                                            ), supportsOpacity: true)
                                            .labelsHidden()
                                        }
                                    }
                                    .padding(.top, 4)
                                    .transition(.opacity)
                                }
                                
                                Divider()
                                
                                // Background Section
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("bg_section")
                                        .font(.headline)
                                    
                                    Picker("bg_mode", selection: Binding(
                                        get: { settings.bgMode },
                                        set: { updateSettingsWithUndo(\.bgMode, to: $0) }
                                    )) {
                                        Text("bg_single_color").tag(0)
                                        Text("bg_gradient").tag(1)
                                    }
                                    .pickerStyle(.menu)
                                    
                                    HStack {
                                        Text(settings.bgMode == 0 ? "bg_color" : "bg_color_top")
                                            .font(.caption)
                                        Spacer()
                                        ColorPicker("", selection: Binding(
                                            get: { Color(hex: settings.backgroundColor) ?? .black },
                                            set: { updateSettingsWithUndo(\.backgroundColor, to: $0.toHex() ?? "#000000FF") }
                                        ), supportsOpacity: true)
                                        .labelsHidden()
                                    }

                                    if settings.bgMode == 1 {
                                        HStack {
                                            Text("bg_color_bottom")
                                                .font(.caption)
                                            Spacer()
                                            ColorPicker("", selection: Binding(
                                                get: { Color(hex: settings.backgroundColorBottom) ?? .black },
                                                set: { updateSettingsWithUndo(\.backgroundColorBottom, to: $0.toHex() ?? "#333333FF") }
                                            ), supportsOpacity: true)
                                            .labelsHidden()
                                        }
                                        .transition(.opacity)
                                    }
                                }
                                
                                Divider()
                                
                                HStack {
                                    Button(action: { updateSettingsWithUndo(\.isSwapped, to: !settings.isSwapped) }) {
                                        Label("swap_lr", systemImage: "arrow.left.and.right.square")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                    .disabled(settings.stereoMode == 6)
                                    
                                    Button(action: { resetViewerToDefaultsWithUndo() }) {
                                        Text("reset_button")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                                
                                Button(action: { saveImageSignal = true }) {
                                    Label("save_image", systemImage: "camera")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.darkBlue)
                            }
                            .disabled(isPreviewing)
                            .opacity(isPreviewing ? 0.6 : 1.0)
                        }
                        .id("viewer_controls")
                        
                        // MARK: - Keyframe Settings Section
                        SidebarZone(titleKey: "keyframe_settings_section", icon: "bookmark.fill", tintColor: .keyframePurple, isExpanded: $isKeyframeSettingsExpanded) {
                            VStack(alignment: .leading, spacing: 12) {
                                Button(action: {
                                    exportPrepareSignal += 1
                                    captureBookmarkSignal += 1
                                }) {
                                    Label("video_bookmark_add", systemImage: "plus.app.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.brightPurple)
                                .help(String(localized: "menu_add_keyframe") + " (⌘K)")
                                
                                Toggle("show_timeline", isOn: $settings.isShowingTimeline)
                                    .font(.caption)
                                    .padding(.top, 4)
                                    .tint(.brightPurple)
                                
                                Divider()
                                    .padding(.vertical, 4)
                                
                                bookmarkInspectorView
                                    .disabled(isPreviewing)
                                    .opacity(isPreviewing ? 0.6 : 1.0)
                            }
                        }
                        .id("keyframe_settings")
                        
                        // MARK: - Video Export Section
                        SidebarZone(titleKey: "video_export_section", icon: "video.fill", tintColor: .videoTeal, isExpanded: $isVideoExportExpanded) {
                            VStack(alignment: .leading, spacing: 12) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("video_preset")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Picker("video_preset", selection: Binding(
                                        get: { exportPreset },
                                        set: { updateWithUndo(\.exportPreset, to: $0) }
                                    )) {
                                        Text("video_preset_bookmark").tag("bookmark")
                                        Text("video_preset_swing").tag("swing")
                                        Text("video_preset_pan").tag("pan")
                                        Text("video_preset_infinity").tag("infinity")
                                        Text("video_preset_pulse").tag("pulse")
                                        Text("video_preset_orbit").tag("orbit")
                                    }
                                    .pickerStyle(.menu)
                                    .onChange(of: exportPreset) { old, new in
                                        if new == "swing" {
                                            updateWithUndo(\.exportMoveAmount, to: 0.2)
                                        } else if new == "orbit" {
                                            updateWithUndo(\.exportOrbitAngle, to: 20.0)
                                        }
                                    }
                                }
                                
                                if exportPreset == "swing" || exportPreset == "pan" {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("video_move_axis")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        Picker("video_move_axis", selection: Binding(
                                            get: { exportMoveAxis },
                                            set: { updateWithUndo(\.exportMoveAxis, to: $0) }
                                        )) {
                                            Text("video_axis_horizontal").tag("horizontal")
                                            Text("video_axis_vertical").tag("vertical")
                                        }
                                        .pickerStyle(.segmented)
                                    }
                                }
                                
                                if exportPreset == "bookmark" {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Toggle("video_smooth_transition", isOn: Binding(
                                            get: { isSmoothTransition },
                                            set: { updateWithUndo(\.isSmoothTransition, to: $0) }
                                        ))
                                            .font(.caption)
                                            .tint(.brightTeal)
                                        
                                        Toggle("video_play_continuously", isOn: Binding(
                                            get: { isPlayContinuously },
                                            set: { updateWithUndo(\.isPlayContinuously, to: $0) }
                                        ))
                                            .font(.caption)
                                            .tint(.brightTeal)
                                        
                                        Toggle("video_loop_sequence", isOn: Binding(
                                            get: { isLoopSequence },
                                            set: { updateWithUndo(\.isLoopSequence, to: $0) }
                                        ))
                                            .font(.caption)
                                            .tint(.brightTeal)
                                    }
                                }
                                
                                VStack(alignment: .leading, spacing: 8) {
                                    Toggle("video_frame_drop_enable", isOn: Binding(
                                        get: { useFrameDrop },
                                        set: { updateWithUndo(\.useFrameDrop, to: $0) }
                                    ))
                                        .toggleStyle(.switch)
                                        .font(.caption)
                                        .tint(.brightTeal)
                                        .onChange(of: useFrameDrop) { settings.isDirty = true }
                                    
                                    if useFrameDrop {
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text("bookmark_frame_drop")
                                                    .font(.caption)
                                                    .foregroundColor(.secondary)
                                                Spacer()
                                                Text("\(exportFrameDrop) fps")
                                                    .font(.caption.monospacedDigit())
                                                    .foregroundColor(.brightTeal)
                                            }
                                            
                                            Slider(value: Binding(
                                                get: { Double(exportFrameDrop) },
                                                set: { exportFrameDrop = Int($0) }
                                            ), in: 1...10, step: 1, onEditingChanged: { editing in
                                                if editing { startSliderUndo(for: "exportFrameDrop", value: Double(exportFrameDrop)) }
                                                else { endStateSliderUndo(for: "exportFrameDrop", property: \.exportFrameDrop) }
                                                if !editing { settings.isDirty = true }
                                            })
                                            .tint(.brightTeal)
                                        }
                                        .transition(.opacity)
                                    }
                                }
                                    
                                if exportPreset == "orbit" {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("video_orbit_angle")
                                                .font(.caption)
                                            Spacer()
                                            Text("\(Int(exportOrbitAngle))°")
                                                .font(.caption)
                                            .foregroundColor(.secondary)
                                        }
                                        Slider(value: $exportOrbitAngle, in: 0...90, step: 1, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "orbitAngle", value: exportOrbitAngle) }
                                            else { endStateSliderUndo(for: "orbitAngle", property: \.exportOrbitAngle) }
                                        })
                                            .tint(.brightTeal)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("video_direction")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        Picker("video_direction", selection: Binding(
                                            get: { exportOrbitDirection },
                                            set: { updateWithUndo(\.exportOrbitDirection, to: $0) }
                                        )) {
                                            Text("video_direction_right").tag(-1.0)
                                            Text("video_direction_left").tag(1.0)
                                        }
                                        .pickerStyle(.segmented)
                                    }
                                } else if exportPreset != "bookmark" {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("video_intensity")
                                                .font(.caption)
                                            Spacer()
                                            Text(String(format: NSLocalizedString("video_intensity_label %.1f", comment: ""), exportMoveAmount))
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                        Slider(value: $exportMoveAmount, in: 0.1...2.0, step: 0.1, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "moveAmount", value: exportMoveAmount) }
                                            else { endStateSliderUndo(for: "moveAmount", property: \.exportMoveAmount) }
                                        })
                                            .tint(.brightTeal)
                                    }
                                }
                                
                                if exportPreset != "bookmark" {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("video_duration_cycle")
                                                .font(.caption)
                                            Spacer()
                                            Text(String(format: NSLocalizedString("video_duration_label %lld", comment: ""), Int(exportDuration)))
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                        }
                                        Slider(value: $exportDuration, in: 1...30, step: 1, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "exportDuration", value: exportDuration) }
                                            else { endStateSliderUndo(for: "exportDuration", property: \.exportDuration) }
                                        })
                                            .tint(.brightTeal)
                                    }
                                }
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("video_repeats")
                                            .font(.caption)
                                        Spacer()
                                        Text("\(exportRepeats)x")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Slider(value: .init(get: { Double(exportRepeats) }, set: { exportRepeats = Int($0) }), in: 1...10, step: 1, onEditingChanged: { editing in
                                        if editing { startSliderUndo(for: "exportRepeats", value: Double(exportRepeats)) }
                                        else { endStateSliderUndo(for: "exportRepeats", property: \.exportRepeats) }
                                    })
                                        .tint(.brightTeal)
                                }
                                
                                HStack {
                                    Text("video_total_length")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(String(format: NSLocalizedString("video_total_label %.1f", comment: ""), totalSequenceDuration))
                                        .font(.caption.bold())
                                        .foregroundColor(.blue)
                                }
                                
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("video_res")
                                            .font(.caption2)
                                        Picker("video_res", selection: Binding(
                                            get: { exportResolution },
                                            set: { updateWithUndo(\.exportResolution, to: $0) }
                                        )) {
                                            Text("720p").tag("720p")
                                            Text("1080p").tag("1080p")
                                            Text("4K").tag("4K")
                                        }
                                        .pickerStyle(.menu)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("video_fps")
                                            .font(.caption2)
                                        Picker("video_fps", selection: Binding(
                                            get: { exportFPS },
                                            set: { updateWithUndo(\.exportFPS, to: $0) }
                                        )) {
                                            Text("30").tag(30)
                                            Text("60").tag(60)
                                        }
                                        .pickerStyle(.menu)
                                    }
                                }
                                .disabled(isPreviewing)
                                .opacity(isPreviewing ? 0.6 : 1.0)
                                
                                HStack {
                                    Button(action: togglePreview) {
                                        Label(isPreviewing ? "video_preview_stop" : "video_preview_start", 
                                              systemImage: isPreviewing ? "stop.fill" : "play.fill")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(isPreviewing ? .red : .brightTeal)
                                    
                                    Button(action: startVideoExport) {
                                        Label("video_export_btn", systemImage: "video")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.brightTeal)
                                    .disabled(isPreviewing || videoExporter.isExporting)
                                }
                            }
                        }
                        .id("video_export")
                    }
                    .disabled(!isShowingPLYPreview)
                    .opacity(isShowingPLYPreview ? 1.0 : 0.5)
                    .animation(.easeInOut, value: isShowingPLYPreview)

                    Spacer()
                }
                .padding(.horizontal)
                .padding(.bottom, 10)
            }
            .onChange(of: scrollTarget) { _, target in
                if let target = target {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        proxy.scrollTo(target, anchor: .top)
                    }
                    // Reset scrollTarget after a short delay to allow re-triggering same section
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        scrollTarget = nil
                    }
                }
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var detailView: some View {
        ZStack {
            Color(white: 0.25).edgesIgnoringSafeArea(.all)
            
            if isShowingPLYPreview {
                GeometryReader { geometry in
                    let safeWidth = max(1.0, geometry.size.width)
                    let safeHeight = max(1.0, geometry.size.height)
                    let effectiveRatio = settings.displayMode != 0 ? (currentAspectRatio ?? (16.0 / 9.0)) : (safeWidth / safeHeight)
                    ZStack {
                    WebViewPreview(
                        url: outputPLYURL,
                        stereoMode: $settings.stereoMode,
                        focus: $settings.focus,
                        fov: $settings.fov,
                        depth: $settings.depth,
                        isSwapped: $settings.isSwapped,
                        reloadSignal: $reloadSignal,
                        nstSignal: $nstSignal,
                        saveImageSignal: $saveImageSignal,
                        isSharpMode: settings.isSharpMode,
                        roll: $settings.roll,
                        zoomSensitivity: $settings.zoomSensitivity,
                        backgroundColor: $settings.backgroundColor,
                        isInteracting: $isInteractingWithPreview,
                        backgroundColorBottom: $settings.backgroundColorBottom,
                        bgMode: $settings.bgMode,
                        exportFrameSignal: $exportFrameSignal,
                        exportProgress: $exportProgress,
                        exportPreset: $exportPreset,
                        isExportingVideo: $isExportingVideo,
                        orbitAngle: exportOrbitAngle,
                        orbitDirection: Int(exportOrbitDirection),
                        moveAmount: exportMoveAmount,
                        repeats: .init(get: { Double(exportRepeats) }, set: { _ in }),
                        prepareSignal: $exportPrepareSignal,
                        moveAxis: $exportMoveAxis,
                        captureBookmarkSignal: $captureBookmarkSignal,
                        hasAutoCapturedInitial: $hasAutoCapturedInitial,
                        bookmarks: $bookmarks,
                        selectedBookmarkId: $selectedBookmarkId,
                        jumpToBookmark: $jumpToBookmark,
                        isSmoothTransition: isSmoothTransition,
                        isPlayContinuously: isPlayContinuously,
                        isLoopSequence: isLoopSequence,
                        exportFrameDrop: useFrameDrop ? exportFrameDrop : 60,
                        playbackSpeed: playbackSpeed,
                        isPreviewing: $isPreviewing,
                        totalSequenceDuration: totalSequenceDuration,
                        playbackStartOffset: playbackStartOffset,
                        zoomInSignal: $zoomInSignal,
                        zoomOutSignal: $zoomOutSignal,
                        isActive: true, // Unified instance is always active
                        gpuReleaseSignal: gpuReleaseSignal,
                        exportWidth: {
                            let height: CGFloat = (exportResolution == "720p" ? 720 : (exportResolution == "4K" ? 2160 : 1080))
                            let ratio = currentAspectRatio ?? (16.0 / 9.0)
                            let rawWidth = Double(height) * ratio + 1.0
                            let evenWidth = (Int(rawWidth) / 2) * 2
                            return max(128.0, Double(evenWidth))
                        }(),
                        exportHeight: {
                            let height: CGFloat = (exportResolution == "720p" ? 720 : (exportResolution == "4K" ? 2160 : 1080))
                            return max(128.0, Double(height))
                        }(),
                        onFrameCaptured: { image in
                            NotificationCenter.default.post(name: NSNotification.Name("FrameCaptured"), object: image)
                        },
                        onBookmarkCaptured: { bookmark in
                            if let updateId = updatingBookmarkId {
                                updateBookmark(id: updateId, with: bookmark)
                                selectedBookmarkId = updateId
                                jumpToBookmark = bookmark
                                updatingBookmarkId = nil
                            } else {
                                let idx = selectedBookmarkId.flatMap { sid in bookmarks.firstIndex(where: { $0.id == sid }) }
                                addBookmark(bookmark, after: idx)
                                selectedBookmarkId = bookmark.id
                                jumpToBookmark = bookmark
                            }
                        },
                        onURLDropped: { url in
                            processDroppedURL(url, shouldReset: true)
                        }
                    )
                    
                    CameraGuideGrid()
                        .opacity((isAdjustingRoll || isInteractingWithPreview) ? 1 : 0)
                    
                    // Full Screen Toggles
                    VStack {
                        HStack {
                            Spacer()
                            if isFullScreenPreview {
                                Button(action: { toggleFullScreen() }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "xmark.circle.fill")
                                        Text("exit_full_screen")
                                            .font(.system(size: 13, weight: .bold))
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(.ultraThinMaterial)
                                    .cornerRadius(20)
                                    .shadow(radius: 10)
                                }
                                .buttonStyle(.plain)
                                .keyboardShortcut(.cancelAction)
                                .padding(24)
                            } else {
                                Button(action: { toggleFullScreen() }) {
                                    Image(systemName: "arrow.up.left.and.arrow.down.right.circle.fill")
                                        .font(.system(size: 28))
                                        .symbolRenderingMode(.hierarchical)
                                        .foregroundColor(.white.opacity(0.8))
                                }
                                .buttonStyle(.plain)
                                .help("menu_toggle_fullscreen")
                                .padding(16)
                            }
                        }
                        Spacer()
                    }
                    
                    // Timeline Bar (Overlay bottom)
                    if !bookmarks.isEmpty && !isPreviewing && settings.isShowingTimeline && !isFullScreenPreview {
                        VStack {
                            Spacer()
                            bookmarkTimelineView
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .aspectRatio(effectiveRatio, contentMode: .fit)
                    .frame(minWidth: settings.displayMode != 0 ? 400 : nil, minHeight: settings.displayMode != 0 ? 300 : nil)
                    .background(settings.displayMode != 0 ? Color.black.opacity(0.1) : Color.clear)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                }
            } else if missingPLYPath != nil {
                missingFileView
                    .transition(.opacity)
            } else {
                premiumLandingView
            }
            
            if let error = errorMessage {
                VStack {
                    Spacer()
                    Text(error)
                        .padding()
                        .background(Color.red.opacity(0.8))
                        .foregroundColor(.white)
                        .cornerRadius(8)
                        .padding()
                }
            }
        }
        .onDrop(of: [.fileURL, .item, .image, .data], isTargeted: nil) { providers in
            handleDrop(providers: providers)
            return true
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: {
                    withAnimation {
                        isShowingInspector.toggle()
                    }
                }) {
                    Label("toolbar_sidebar", systemImage: "sidebar.right")
                }
            }
            
            // MARK: - Principal Action Items (Centered)
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    // Zone 0: Project Operations (Far left)
                    ControlGroup {
                        Button(action: {
                            handleUnsavedChanges(before: .new)
                        }) {
                            Label("toolbar_new_project", systemImage: "plus.square.dashed")
                        }
                        .help(String(localized: "menu_new_project") + " (⌘N)")
                        .disabled(!settings.isModelLoaded)

                        Button(action: {
                            handleUnsavedChanges(before: .selectProject)
                        }) {
                            Label("toolbar_project_open", systemImage: "archivebox")
                        }
                        .help(String(localized: "toolbar_project_open") + " (⌘O)")
                    } label: {
                        Text("toolbar_zone_project")
                    }
                    .controlGroupStyle(.automatic)
                    .labelStyle(.titleAndIcon)
                    
                    Rectangle()
                        .fill(Color.white.opacity(0.4))
                        .frame(width: 1, height: 24)
                        
                    // Zone 2: Open 3DGS File
                    ControlGroup {
                        Button(action: {
                            handleUnsavedChanges(before: .selectModel)
                        }) {
                            Label("toolbar_open", systemImage: "doc.badge.plus")
                        }
                        .help(String(localized: "toolbar_open") + " (⇧⌘O)")
                    } label: {
                        Text("toolbar_zone_open")
                    }
                    .controlGroupStyle(.automatic)
                    .labelStyle(.titleAndIcon)
                    .disabled(settings.isModelLoaded)
                    
                    Rectangle()
                        .fill(Color.white.opacity(0.4))
                        .frame(width: 1, height: 24)
                    
                    // Zone 1: 2D Image to 3DGS Conversion
                    ControlGroup {
                        Button(action: { isShowingGenerationSheet = true }) {
                            Label("toolbar_generate", systemImage: "sparkles.rectangle.stack")
                        }
                        .help(String(localized: "toolbar_generate") + " (⌘G)")
                    } label: {
                        Text("toolbar_zone_generate")
                    }
                    .controlGroupStyle(.automatic)
                    .labelStyle(.titleAndIcon)
                    .disabled(settings.isModelLoaded)

                    Rectangle()
                        .fill(Color.white.opacity(0.4))
                        .frame(width: 1, height: 24)
                    
                    // Zone 3: Viewing Controls
                    ControlGroup {
                        Button(action: togglePreview) {
                            Label("toolbar_playback", systemImage: isPreviewing ? "stop.fill" : "play.fill")
                        }
                        .help(String(localized: "toolbar_playback") + " (⌘P)")
                        .disabled(!isShowingPLYPreview || bookmarks.isEmpty)
                    } label: {
                        Text("toolbar_zone_view")
                    }
                    .controlGroupStyle(.automatic)
                    .labelStyle(.titleAndIcon)

                    Rectangle()
                        .fill(Color.white.opacity(0.4))
                        .frame(width: 1, height: 24)
                    
                    // Zone 4: Inspector Navigation
                    HStack(spacing: 8) {
                        ControlGroup {
                            Button(action: { navigateToSection("viewer_controls") }) {
                                Label("viewer_controls", systemImage: "slider.horizontal.3")
                                    .foregroundColor(.brightBlue)
                            }
                            .help(String(localized: "viewer_controls") + " (⌘1)")
                            
                            Button(action: { navigateToSection("keyframe_settings") }) {
                                Label("keyframe_settings_section", systemImage: "bookmark.fill")
                                    .foregroundColor(.brightPurple)
                            }
                            .help(String(localized: "keyframe_settings_section") + " (⌘2)")

                            Button(action: { navigateToSection("video_export") }) {
                                Label("video_export_section", systemImage: "video.fill")
                                    .foregroundColor(.brightTeal)
                            }
                            .help(String(localized: "video_export_section") + " (⌘3)")
                        } label: {
                            Text("toolbar_zone_navigator")
                        }
                        .controlGroupStyle(.automatic)
                        .labelStyle(.titleAndIcon)

                        Button(action: { expandAllSections() }) {
                            Label("toolbar_show_all", systemImage: "uiwindow.split.2x1")
                        }
                        .help("toolbar_show_all")
                        .buttonStyle(.bordered)
                        .labelStyle(.titleAndIcon)
                    }
                }
            }
        }
        .labelStyle(.iconOnly) // Standard macOS behavior, but help tags and accessible names are updated.
        .onChange(of: isPreviewing) { _, newValue in
            // When preview stops, jump to the selected bookmark to sync view
            if !newValue, let id = selectedBookmarkId, let bookmark = bookmarks.first(where: { $0.id == id }) {
                jumpToBookmark = bookmark
            }
        }
        // For "At a glance" with text, we could use .titleAndIcon if the toolbar allows, 
        // but grouping and icons already make it much clearer.
    }
    
    private var premiumLandingView: some View {
        VStack(spacing: 48) {
            // Background visual (Refined Sapphire & Ice Blue Glow)
            ZStack {
                // Outer ambient glow
                Circle()
                    .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.5, blue: 0.9).opacity(0.4), Color(red: 0.4, green: 0.8, blue: 1.0).opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 400, height: 400)
                    .blur(radius: 80)
                
                // Inner core glow
                Circle()
                    .fill(Color(red: 0.3, green: 0.6, blue: 1.0).opacity(0.2))
                    .frame(width: 260, height: 260)
                    .blur(radius: 40)
                
                // App Icon with glass elevation
                ZStack {
                    RoundedRectangle(cornerRadius: 38)
                        .fill(.ultraThinMaterial)
                        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 15)
                    
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 150, height: 150)
                }
                .frame(width: 164, height: 164)
            }
            .padding(.top, 20)
            
            VStack(spacing: 44) {
                Text(String(localized: "premium_subtitle"))
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, .white.opacity(0.6)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 60)
                
                // Quick Start Guide - High Precision Card
                HStack(alignment: .top, spacing: 0) {
                    guideItem(icon: "film.stack", 
                               title: "guide_step_1_title", 
                               desc: "guide_step_1_desc", 
                               color: .blue)
                    
                    chevronSpacer
                    
                    guideItem(icon: "sparkles.tv", 
                               title: "guide_step_2_title", 
                               desc: "guide_step_2_desc", 
                               color: Color(red: 0.4, green: 0.6, blue: 1.0))
                    
                    chevronSpacer

                    guideItem(icon: "video.and.waveform", 
                               title: "guide_step_3_title", 
                               desc: "guide_step_3_desc", 
                               color: .cyan)

                    chevronSpacer

                    guideItem(icon: "film.fill", 
                               title: "guide_step_4_title", 
                               desc: "guide_step_4_desc", 
                               color: Color(red: 0.3, green: 0.4, blue: 0.8))
                }
                .padding(.vertical, 32)
                .padding(.horizontal, 24)
                .background(
                    ZStack {
                        // Glass background
                        RoundedRectangle(cornerRadius: 24)
                            .fill(.ultraThinMaterial)
                            .opacity(0.8)
                        
                        // Subtle Metallic Border
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        .white.opacity(0.5), 
                                        .blue.opacity(0.2), 
                                        .white.opacity(0.1), 
                                        .blue.opacity(0.3)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.5
                            )
                    }
                )
                .shadow(color: .black.opacity(0.2), radius: 30, x: 0, y: 20)
            }
            .padding(.horizontal, 40)
            
            // Action Buttons
            HStack(spacing: 24) {
                Button(action: {
                    handleUnsavedChanges(before: .selectModel)
                }) {
                    Label("Open 3D File", systemImage: "doc.badge.plus")
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .controlSize(.large)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.white.opacity(0.05))
                )
                
                Button(action: { isShowingGenerationSheet = true }) {
                    Label("Create from Image", systemImage: "sparkles")
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .controlSize(.large)
                .shadow(color: .blue.opacity(0.3), radius: 15, x: 0, y: 8)
            }
            .padding(.top, 10)
            
            VStack(spacing: 6) {
                Text("Supports .ply, .splat, .spz, .ksplat")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(.secondary.opacity(0.8))
                
                // Version or status indicator
                HStack(spacing: 8) {
                    Circle().fill(.green).frame(width: 6, height: 6)
                    Text("Ready for AI Processing")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.secondary.opacity(0.6))
                        .kerning(1.0)
                        .textCase(.uppercase)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var chevronSpacer: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .black))
            .foregroundColor(.white.opacity(0.15))
            .padding(.top, 22)
            .padding(.horizontal, 8)
    }

    private var missingFileView: some View {
        VStack(spacing: 32) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.15))
                    .frame(width: 240, height: 240)
                    .blur(radius: 40)
                
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 80))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.orange)
                    .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 5)
            }
            
            VStack(spacing: 12) {
                Text("file_missing")
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .foregroundColor(.primary)
                
                if let path = missingPLYPath {
                    Text(URL(fileURLWithPath: path).lastPathComponent)
                        .font(.system(.body, design: .monospaced))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.1))
                        .cornerRadius(8)
                }
                
                Text(String(localized: "missing_file_description_text", defaultValue: "プロジェクトに関連付けられた3Dデータファイルが見つかりません。\nファイルを移動または削除した可能性があります。"))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
            Button(action: relinkPLY) {
                HStack(spacing: 10) {
                    Image(systemName: "link.badge.plus")
                        .font(.headline)
                    Text("relink_button")
                        .font(.system(.headline, design: .rounded).bold())
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [.orange, .red],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .foregroundColor(.white)
                .cornerRadius(16)
                .shadow(color: .orange.opacity(0.4), radius: 20, x: 0, y: 10)
                .scaleEffect(isHoveringRelinkLarge ? 1.05 : 1.0)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isHoveringRelinkLarge)
            }
            .buttonStyle(.plain)
            .onHover { isHoveringRelinkLarge = $0 }
            
            Button(action: { handleUnsavedChanges(before: .new) }) {
                Text(String(localized: "relink_reset_to_new_text", defaultValue: "新しいプロジェクトとしてリセット"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .underline()
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                Color.black.opacity(0.05)
                Circle()
                    .fill(Color.orange.opacity(0.05))
                    .frame(width: 500, height: 500)
                    .blur(radius: 100)
                    .offset(x: 200, y: -200)
            }
        )
    }
    
    @ViewBuilder
    private func guideItem(icon: String, title: String, desc: String, color: Color) -> some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.12))
                    .frame(width: 52, height: 52)
                
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(color)
                    .shadow(color: color.opacity(0.3), radius: 8, x: 0, y: 4)
            }
            
            VStack(spacing: 6) {
                Text(NSLocalizedString(title, comment: ""))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                
                Text(NSLocalizedString(desc, comment: ""))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: 32)
            }
        }
        .frame(width: 140)
    }
    
    // MARK: - Helper Methods

    /// For ContentView @State vars: just mutate (no undo target available for struct)
    private func updateWithUndo<T: Equatable>(_ property: ReferenceWritableKeyPath<ContentView, T>, to newValue: T) {
        self[keyPath: property] = newValue
        settings.isDirty = true
    }

    /// For AppSettings (class) properties: use settings object as undo target
    private func updateSettingsWithUndo<T: Equatable>(_ property: ReferenceWritableKeyPath<AppSettings, T>, to newValue: T) {
        let s = settings
        let oldValue = s[keyPath: property]
        if oldValue == newValue { return }
        let um = undoManager
        um?.registerUndo(withTarget: s) { target in
            let curr = target[keyPath: property]
            target[keyPath: property] = oldValue
            target.isDirty = true
            um?.registerUndo(withTarget: target) { t in
                t[keyPath: property] = curr
                t.isDirty = true
            }
        }
        s[keyPath: property] = newValue
        s.isDirty = true
    }

    private func startSliderUndo(for key: String, value: Double) {
        initialSliderValues[key] = value
    }

    /// Slider undo for AppSettings Double/Float properties
    private func endSliderUndo<T: BinaryFloatingPoint>(for key: String, property: ReferenceWritableKeyPath<AppSettings, T>) {
        guard let oldValue = initialSliderValues[key] else { return }
        let newValue = Double(settings[keyPath: property])
        if oldValue != newValue {
            let s = settings
            let oldT = T(oldValue)
            let newT = T(newValue)
            let um = undoManager
            um?.registerUndo(withTarget: s) { target in
                target[keyPath: property] = oldT
                target.isDirty = true
                um?.registerUndo(withTarget: target) { t in
                    t[keyPath: property] = newT
                    t.isDirty = true
                }
            }
        }
        initialSliderValues.removeValue(forKey: key)
    }

    /// Slider undo for ContentView @State — no undo target possible; just clear tracker
    private func endStateSliderUndo<T>(for key: String, property: ReferenceWritableKeyPath<ContentView, T>) {
        initialSliderValues.removeValue(forKey: key)
    }
    
    private var currentAspectRatio: CGFloat? {
        let baseRatio: CGFloat? = {
            switch settings.displayMode {
            case 1: return 16.0 / 9.0
            case 2: return 4.0 / 3.0
            case 3: return 1.0
            case 4: return 5.0 / 6.0
            default: return nil
            }
        }()
        
        if let base = baseRatio, settings.stereoMode == 0 {
            return base * 2.0
        }
        return baseRatio
    }
    
    private func resetViewer() {
        isShowingPLYPreview = false
        outputPLYURL = nil
    }

    fileprivate func resetViewerToDefaults() {
        settings.focus = 0.0
        settings.depth = 30.0
        settings.roll = 0.0
        settings.isSwapped = false
        settings.bgMode = 0      // Solid
        settings.stereoMode = 0  // SBS
        settings.displayMode = 0 // Native
        settings.stereoBorderSize = 2.0
        settings.stereoBorderColor = "#000000FF"
        
        exportPreset = "bookmark"
        exportFrameDrop = 60
        exportDuration = 5.0
        exportRepeats = 1
        isSmoothTransition = true
        isPlayContinuously = false
        isLoopSequence = true
        
        stopPreview(resetProgress: true)
        settings.backgroundColor = "#000000FF"
        settings.backgroundColorBottom = "#333333FF"
        hasAutoCapturedInitial = false
        
        // Clear all bookmarks/sequence
        self.bookmarks = []
        self.selectedBookmarkId = nil

        // Signal WebView to release current GPU/WebGL resources before loading new scene
        self.gpuReleaseSignal += 1

        self.nstSignal = true
        self.reloadSignal = true
    }
    
    private func toggle2D3D() {
        if settings.stereoMode == 6 {
            // Restore last 3D mode
            settings.stereoMode = lastStereoMode
        } else {
            // Save current 3D mode and switch to 2D
            lastStereoMode = settings.stereoMode
            settings.stereoMode = 6
        }
    }
    
    fileprivate func navigateToSection(_ id: String) {
        // Ensure the sidebar is visible
        withAnimation {
            isShowingInspector = true
        }
        
        // Exclusive expansion: expand target, collapse others
        withAnimation {
            isViewerControlsExpanded = (id == "viewer_controls")
            isKeyframeSettingsExpanded = (id == "keyframe_settings")
            isVideoExportExpanded = (id == "video_export")
        }
        
        // Trigger scroll
        scrollTarget = id
    }
    
    fileprivate func expandAllSections() {
        withAnimation {
            isShowingInspector = true
            isViewerControlsExpanded = true
            isKeyframeSettingsExpanded = true
            isVideoExportExpanded = true
        }
    }
    
    // MARK: - Video Support
    
    fileprivate func togglePreview() {
        if isPreviewing {
            stopPreview()
        } else {
            if bookmarks.isEmpty {
                isShowingNoKeyframesAlert = true
            } else {
                startPreview()
            }
        }
    }
    
    private func startPreview() {
        exportPrepareSignal += 1
        isPreviewing = true
        isExportingVideo = false
        exportProgress = 0.0
    }
    
    private func stopPreview(resetProgress: Bool = true) {
        isPreviewing = false
        if resetProgress {
            exportProgress = 0.0
        }
        exportFrameSignal += 1
    }
    
    fileprivate func toggleFullScreen() {
        withAnimation(.easeInOut(duration: 0.3)) {
            if !isFullScreenPreview {
                wasInspectorShowingBeforeFullScreen = isShowingInspector
                isFullScreenPreview = true
                isShowingInspector = false
            } else {
                isFullScreenPreview = false
                isShowingInspector = wasInspectorShowingBeforeFullScreen
            }
        }
    }
    
    fileprivate func startVideoExport() {
        stopPreview()
        exportPrepareSignal += 1
        
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.mpeg4Movie]
        
        let baseName = settings.currentProjectURL?.deletingPathExtension().lastPathComponent ?? outputPLYURL?.deletingPathExtension().lastPathComponent ?? "video"
        savePanel.nameFieldStringValue = baseName + ".mp4"
        
        if savePanel.runModal() == .OK, let url = savePanel.url {
            let height: CGFloat
            switch exportResolution {
            case "720p": height = 720
            case "4K": height = 2160
            default: height = 1080
            }
            
            let ratio = currentAspectRatio ?? (16.0 / 9.0) // Fallback to 16:9 if SHARP mode
            let width = height * ratio
            
            // Ensure dimensions are even (required by AVAssetWriter)
            let finalWidth = CGFloat(Int(width + 1) / 2 * 2)
            let finalHeight = CGFloat(Int(height + 1) / 2 * 2)
            let size = CGSize(width: finalWidth, height: finalHeight)
            
            isExportingVideo = true
            isShowingVideoExportSheet = true
            
            let totalDuration = totalSequenceDuration
            
            videoExporter.startExport(to: url, size: size, fps: exportFPS, duration: totalDuration) { outputURL in
                isExportingVideo = false
                isShowingVideoExportSheet = false
                // Trigger one last signal to JS to resume autonomous rendering
                exportFrameSignal += 1
            }
            
            // Trigger first frame of export
            exportProgress = 0.0
            exportFrameSignal += 1
        }
    }
    
    private func selectFile(mode: FileSelectMode = .all) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        
        switch mode {
        case .model:
            panel.allowedContentTypes = [.image, .ply, .splat, .spz, .ksplat]
        case .project:
            panel.allowedContentTypes = [UTType(exportedAs: "com.okano.splatstereo.project")]
        case .all:
            panel.allowedContentTypes = [.image, .ply, .splat, .spz, .ksplat, UTType(exportedAs: "com.okano.splatstereo.project")]
        }
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                processDroppedURL(url, shouldReset: true)
            }
        }
    }
    
    fileprivate func handleUnsavedChanges(before action: PendingProjectAction) {
        if settings.isDirty && settings.isModelLoaded {
            pendingAction = action
            isShowingUnsavedChangesAlert = true
        } else {
            pendingAction = action
            executePendingAction()
        }
    }
    
    fileprivate func executePendingAction() {
        guard let action = pendingAction else { return }
        switch action {
        case .new:
            newProject()
        case .load(let url):
            processDroppedURL(url, shouldReset: true)
        case .selectModel:
            selectFile(mode: .model)
        case .selectProject:
            selectFile(mode: .project)
        case .quit:
            NSApplication.shared.terminate(nil)
        }
        pendingAction = nil
    }
    
    private func relinkPLY() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.ply, .splat, .spz, .ksplat]
        
        if panel.runModal() == .OK, let url = panel.url {
            processDroppedURL(url, shouldReset: false)
            settings.isDirty = true
        }
    }
    
    private func newProject() {
        resetViewerToDefaults()
        resetViewer()
        settings.currentProjectPath = nil
        settings.isDirty = false
        hasAutoCapturedInitial = false
    }
    
    fileprivate func saveProject() {
        if let url = settings.currentProjectURL {
            saveProjectData(to: url)
        } else {
            saveProjectAs()
        }
    }
    
    fileprivate func saveProjectAs() {
        guard let outputPLYURL = outputPLYURL else { return }
        
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [UTType(exportedAs: "com.okano.splatstereo.project")]
        let baseName = settings.currentProjectURL?.deletingPathExtension().lastPathComponent ?? outputPLYURL.deletingPathExtension().lastPathComponent
        savePanel.nameFieldStringValue = baseName + ".ssplat"
        
        if savePanel.runModal() == .OK, let url = savePanel.url {
            saveProjectData(to: url)
        }
    }
    
    fileprivate func saveProjectCopy() {
        guard let outputPLYURL = outputPLYURL else { return }
        
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [UTType(exportedAs: "com.okano.splatstereo.project")]
        let baseName = (settings.currentProjectURL?.deletingPathExtension().lastPathComponent ?? outputPLYURL.deletingPathExtension().lastPathComponent) + "_copy"
        savePanel.nameFieldStringValue = baseName + ".ssplat"
        
        if savePanel.runModal() == .OK, let url = savePanel.url {
            saveProjectData(to: url, updateCurrentPath: false)
        }
    }
    
    fileprivate func revertToSaved() {
        if let url = settings.currentProjectURL {
            loadProject(url: url)
        }
    }
    
    private func saveProjectData(to url: URL, updateCurrentPath: Bool = true) {
        guard let outputPLYURL = outputPLYURL else { return }
        
        let projectSettings = ProjectSettings(
            stereoMode: settings.stereoMode,
            focus: settings.focus,
            depth: settings.depth,
            roll: settings.roll,
            bgMode: settings.bgMode,
            backgroundColor: settings.backgroundColor,
            backgroundColorBottom: settings.backgroundColorBottom,
            displayMode: settings.displayMode,
            stereoBorderSize: settings.stereoBorderSize,
            stereoBorderColor: settings.stereoBorderColor
        )
        
        let data = ProjectData(
            plyPath: outputPLYURL.path,
            bookmarks: bookmarks,
            settings: projectSettings,
            exportPreset: exportPreset,
            exportDuration: exportDuration,
            exportRepeats: exportRepeats,
            isSmoothTransition: isSmoothTransition,
            isPlayContinuously: isPlayContinuously,
            isLoopSequence: isLoopSequence,
            exportFrameDrop: exportFrameDrop,
            useFrameDrop: useFrameDrop
        )
        
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let jsonData = try encoder.encode(data)
            try jsonData.write(to: url)
            
            if updateCurrentPath {
                settings.currentProjectPath = url.path
                settings.isDirty = false
            }
        } catch {
            errorMessage = "Failed to save project: \(error.localizedDescription)"
        }
    }
    
    private func loadProject(url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            let project = try decoder.decode(ProjectData.self, from: data)
            
            stopPreview(resetProgress: true)
            
            // Restore settings
            settings.stereoMode = project.settings.stereoMode
            settings.focus = project.settings.focus
            settings.depth = project.settings.depth
            settings.roll = project.settings.roll
            settings.bgMode = project.settings.bgMode
            settings.backgroundColor = project.settings.backgroundColor
            settings.backgroundColorBottom = project.settings.backgroundColorBottom
            settings.displayMode = project.settings.displayMode
            settings.stereoBorderSize = project.settings.stereoBorderSize
            settings.stereoBorderColor = project.settings.stereoBorderColor
            
            exportPreset = project.exportPreset
            exportDuration = project.exportDuration
            exportRepeats = project.exportRepeats
            isSmoothTransition = project.isSmoothTransition
            isPlayContinuously = project.isPlayContinuously
            isLoopSequence = project.isLoopSequence
            exportFrameDrop = project.exportFrameDrop
            
            // Restore bookmarks
            bookmarks = project.bookmarks
            if let last = project.bookmarks.last {
                selectedBookmarkId = last.id
                jumpToBookmark = last
            } else {
                selectedBookmarkId = nil
            }
            
            // Restore PLY if path is valid
            if let path = project.plyPath {
                let plyURL = URL(fileURLWithPath: path)
                if FileManager.default.fileExists(atPath: plyURL.path) {
                    processDroppedURL(plyURL, shouldReset: false)
                } else {
                    missingPLYPath = path
                }
            }
            
            // Ensure model loaded state is true after restoration
            settings.isModelLoaded = true
            settings.currentProjectPath = url.path
            settings.isDirty = false
            hasAutoCapturedInitial = true
        } catch {
            errorMessage = "Failed to load project: \(error.localizedDescription)"
        }
    }
    
    private func resetViewerToDefaultsWithUndo() {
        let s = settings
        // Capture current state for undo
        let oldStereoMode = s.stereoMode
        let oldFocus = s.focus
        let oldDepth = s.depth
        let oldRoll = s.roll
        let oldBgMode = s.bgMode
        let oldBgColor = s.backgroundColor
        let oldBgColorBottom = s.backgroundColorBottom
        let oldDisplayMode = s.displayMode
        let oldBorderSize = s.stereoBorderSize
        let oldBorderColor = s.stereoBorderColor
        let um = undoManager
        um?.registerUndo(withTarget: s) { target in
            let newStereoMode = target.stereoMode
            let newFocus = target.focus
            let newDepth = target.depth
            let newRoll = target.roll
            let newBgMode = target.bgMode
            let newBgColor = target.backgroundColor
            let newBgColorBottom = target.backgroundColorBottom
            let newDisplayMode = target.displayMode
            let newBorderSize = target.stereoBorderSize
            let newBorderColor = target.stereoBorderColor
            target.stereoMode = oldStereoMode
            target.focus = oldFocus
            target.depth = oldDepth
            target.roll = oldRoll
            target.bgMode = oldBgMode
            target.backgroundColor = oldBgColor
            target.backgroundColorBottom = oldBgColorBottom
            target.displayMode = oldDisplayMode
            target.stereoBorderSize = oldBorderSize
            target.stereoBorderColor = oldBorderColor
            target.isDirty = true
            um?.registerUndo(withTarget: target) { t in
                t.stereoMode = newStereoMode
                t.focus = newFocus
                t.depth = newDepth
                t.roll = newRoll
                t.bgMode = newBgMode
                t.backgroundColor = newBgColor
                t.backgroundColorBottom = newBgColorBottom
                t.displayMode = newDisplayMode
                t.stereoBorderSize = newBorderSize
                t.stereoBorderColor = newBorderColor
                t.isDirty = true
            }
        }
        resetViewerToDefaults()
    }
    
    private func processDroppedURL(_ url: URL, shouldReset: Bool = true) {
        let ext = url.pathExtension.lowercased()
        let is3DGS = ["ply", "splat", "spz", "ksplat"].contains(ext)
        let isImage = ["png", "jpg", "jpeg", "heic", "webp"].contains(ext)
        let isProject = ext == "ssplat" || ext == "json"
        
        DispatchQueue.main.async {
            if isProject {
                self.loadProject(url: url)
            } else if is3DGS {
                if shouldReset {
                    self.resetViewerToDefaults()
                }
                self.outputPLYURL = url
                self.missingPLYPath = nil
                self.isShowingPLYPreview = true
                self.settings.isModelLoaded = true
            } else if isImage {
                self.isShowingGenerationSheet = true
            }
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) {
        if let provider = providers.first {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    processDroppedURL(url, shouldReset: true)
                } else if let url = item as? URL {
                    processDroppedURL(url, shouldReset: true)
                }
            }
        }
    }
}

// MARK: - AI Generation Sheet

struct AIGenerationSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var runner: SHARPModelRunner
    @StateObject private var settings = AppSettings.shared
    
    @State private var inputImageURL: URL?
    @State private var errorMessage: String?
    
    // Callback to return the generated PLY URL
    var onCompletion: (URL) -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .foregroundStyle(LinearGradient(colors: [.blue, Color(red: 0.6, green: 0.4, blue: 0.9)], startPoint: .top, endPoint: .bottom))
                        .font(.title2)
                    
                    Text("generate_button")
                        .font(.system(.headline, design: .rounded))
                }
                
                Spacer()
                
                if !runner.isProcessing {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.secondary)
                            .padding(8)
                            .background(Circle().fill(Color.secondary.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.escape, modifiers: [])
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 20)
            
            Divider()
            
            ScrollView {
                VStack(spacing: 32) {
                    // Description
                    HStack(spacing: 16) {
                        Image(systemName: "wand.and.stars")
                            .foregroundColor(Color(red: 0.6, green: 0.85, blue: 1.0))
                            .font(.title3)
                        
                        Text("AIGeneration_description")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .background(Color.blue.opacity(0.05))
                    .cornerRadius(12)
                    
                    // 1. Image Drop/Select Section
                    imageSelectionSection
                    
                    // 2. Model Settings Section
                    modelSettingsSection
                    
                    if let error = errorMessage {
                        HStack {
                            Image(systemName: "exclamationmark.octagon.fill")
                            Text(error)
                        }
                        .foregroundColor(.red)
                        .font(.system(.caption, design: .rounded).bold())
                        .padding(12)
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
                .padding(32)
            }
            
            Divider()
            
            // Footer Action
            footerSection
        }
        .frame(width: 580, height: 680)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear {
            if !runner.isModelLoaded && !settings.modelPath.isEmpty {
                loadModel()
            }
        }
    }
    
    // MARK: - Subviews
    
    private var imageSelectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("input_files_label", systemImage: "photo.on.rectangle")
                .font(.system(.subheadline, design: .rounded).bold())
                .foregroundColor(.primary)
            
            Group {
                if let imageURL = inputImageURL, let image = NSImage(contentsOf: imageURL) {
                    VStack(spacing: 12) {
                        ZStack(alignment: .topTrailing) {
                            Image(nsImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 220)
                                .cornerRadius(12)
                                .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 5)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.1), lineWidth: 1))
                            
                            Button(action: { inputImageURL = nil }) {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundColor(.white)
                                    .font(.title2)
                                    .shadow(radius: 2)
                            }
                            .buttonStyle(.plain)
                            .padding(12)
                        }
                        .frame(maxWidth: .infinity)
                        
                        Button(action: selectImage) {
                            Label("change_image_button", systemImage: "arrow.triangle.2.circlepath")
                                .font(.system(.subheadline, design: .rounded).bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(.blue)
                    }
                } else {
                    Button(action: selectImage) {
                        VStack(spacing: 16) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 44))
                                .foregroundStyle(LinearGradient(colors: [.blue.opacity(0.6), .blue], startPoint: .top, endPoint: .bottom))
                            
                            Text("drop_message_image_only")
                                .font(.system(.subheadline, design: .rounded))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 40)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.blue.opacity(0.03))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .strokeBorder(Color.blue.opacity(0.2), style: StrokeStyle(lineWidth: 2, dash: [8]))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .onDrop(of: [.image, .fileURL], isTargeted: nil) { providers in
                handleDrop(providers: providers)
                return true
            }
        }
    }
    
    private var modelSettingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            let modelExists: Bool = {
                let path = settings.modelPath
                guard !path.isEmpty else { return false }
                let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
                let validExtensions = ["mlpackage", "mlmodel", "mlmodelc"]
                return validExtensions.contains(ext) && FileManager.default.fileExists(atPath: path)
            }()
            
            Group {
                if !modelExists {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("model_not_installed")
                                .font(.system(.subheadline, design: .rounded).bold())
                                .foregroundColor(.primary)
                        }
                        
                        Text("model_description")
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(.secondary)
                        
                        Button(action: {
                            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                        }) {
                            Label("goto_settings", systemImage: "gearshape.fill")
                                .font(.system(.caption, design: .rounded).bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(.blue)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.1)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.2), lineWidth: 1))
                    .padding(.top, 8)
                }
            }
        }
    }
    
    private var footerSection: some View {
        VStack(spacing: 20) {
            if runner.isProcessing {
                VStack(spacing: 10) {
                    ProgressView(value: 0.5)
                        .progressViewStyle(.linear)
                        .tint(.blue)
                    
                    Text(runner.progressMessage)
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(.blue)
                        .italic()
                }
                .padding(.horizontal, 32)
            }
            
            Button(action: runInference) {
                ZStack {
                    if !runner.isProcessing && inputImageURL != nil && !settings.modelPath.isEmpty {
                        LinearGradient(
                            colors: [Color.blue, Color(red: 0.3, green: 0.6, blue: 1.0)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        Color.secondary.opacity(0.2)
                    }
                    
                    HStack(spacing: 12) {
                        if runner.isProcessing {
                            ProgressView().controlSize(.small).brightness(1.0)
                        }
                        
                        Text(runner.isProcessing ? "processing" : "generate_button")
                            .font(.system(.headline, design: .rounded).bold())
                            .foregroundColor(
                                (runner.isProcessing || inputImageURL == nil || settings.modelPath.isEmpty)
                                ? .secondary 
                                : .white
                            )
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .cornerRadius(12)
                .shadow(color: (runner.isProcessing || inputImageURL == nil || settings.modelPath.isEmpty) ? .clear : Color.blue.opacity(0.3), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(runner.isProcessing || inputImageURL == nil || settings.modelPath.isEmpty)
            .padding(.horizontal, 32)
            .padding(.bottom, 32)
        }
        .padding(.top, 20)
    }
    
    private func selectImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK {
            inputImageURL = panel.url
        }
    }
    
    private func selectModel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [UTType(filenameExtension: "mlpackage")!, UTType(filenameExtension: "mlmodelc")!, UTType(filenameExtension: "mlmodel")!]
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                settings.modelPath = url.path
                loadModel()
            }
        }
    }
    
    private func loadModel() {
        let path = settings.modelPath
        guard !path.isEmpty else { return }
        Task {
            do {
                try await runner.loadModel(at: URL(fileURLWithPath: path))
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
    
    private func runInference() {
        guard let imageURL = inputImageURL, let modelURL = settings.modelURL else { return }
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [UTType(filenameExtension: "ply")!]
        savePanel.nameFieldStringValue = imageURL.deletingPathExtension().lastPathComponent + ".ply"
        if savePanel.runModal() == .OK {
            guard let outputURL = savePanel.url else { return }
            Task {
                do {
                    try await runner.loadModel(at: modelURL)
                    try await runner.process(imageURL: imageURL, outputPath: outputURL)
                    await MainActor.run {
                        onCompletion(outputURL)
                        dismiss()
                    }
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) {
        if let provider = providers.first {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    DispatchQueue.main.async { self.inputImageURL = url }
                } else if let url = item as? URL {
                    DispatchQueue.main.async { self.inputImageURL = url }
                }
            }
        }
    }
}

// MARK: - Camera Guide Grid
struct CameraGuideGrid: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let columns = 12
                let rows = 12
                
                // Vertical lines
                for i in 1..<columns {
                    let x = geo.size.width * CGFloat(i) / CGFloat(columns)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geo.size.height))
                }
                
                // Horizontal lines
                for i in 1..<rows {
                    let y = geo.size.height * CGFloat(i) / CGFloat(rows)
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: geo.size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.3), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    @ViewBuilder
    func `if`<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }

    @ViewBuilder
    func applySheetModifiers(parent: ContentView) -> some View {
        self
            .sheet(isPresented: parent.$isShowingGenerationSheet) {
                AIGenerationSheet(runner: parent.runner) { url in
                    parent.resetViewerToDefaults()
                    parent.outputPLYURL = url
                    parent.isShowingPLYPreview = true
                }
            }
            .sheet(isPresented: parent.$isShowingBatchSheet) {
                BatchConversionSheet(runner: parent.runner)
            }
            .sheet(isPresented: parent.$isShowingVideoExportSheet) {
                VideoExportSheet(
                    exporter: parent.videoExporter,
                    exportFrameSignal: parent.$exportFrameSignal,
                    exportProgress: parent.$exportProgress,
                    exportPreset: parent.$exportPreset
                )
            }
    }
    
    @ViewBuilder
    func applyNotificationModifiers(parent: ContentView) -> some View {
        self
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerGeneration"))) { _ in parent.isShowingGenerationSheet = true }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerBatch"))) { _ in parent.isShowingBatchSheet = true }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ResetView"))) { _ in parent.resetViewerToDefaults() }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("SaveImage"))) { _ in parent.saveImageSignal = true }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerExport"))) { _ in parent.startVideoExport() }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ResetRoll"))) { _ in parent.settings.roll = 0 }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerZoomIn"))) { _ in parent.zoomInSignal = true }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerZoomOut"))) { _ in parent.zoomOutSignal = true }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ToggleFullScreen"))) { _ in
                parent.toggleFullScreen()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerPreview"))) { _ in parent.togglePreview() }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateAll"))) { _ in parent.expandAllSections() }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateViewer"))) { _ in parent.navigateToSection("viewer_controls") }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateKeyframe"))) { _ in parent.navigateToSection("keyframe_settings") }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateVideo"))) { _ in parent.navigateToSection("video_export") }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("AddKeyframe"))) { _ in
                if parent.isShowingPLYPreview {
                    parent.exportPrepareSignal += 1
                    parent.captureBookmarkSignal += 1
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerUpdateKeyframe"))) { _ in
                if parent.isShowingPLYPreview, let selectedId = parent.selectedBookmarkId {
                    parent.updatingBookmarkId = selectedId
                    parent.exportPrepareSignal += 1
                    parent.captureBookmarkSignal += 1
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerQuitCheck"))) { _ in
                parent.handleUnsavedChanges(before: .quit)
            }
    }
    
    @ViewBuilder
    func applyProjectChangeModifiers(parent: ContentView) -> some View {
        self
            .onOpenURL { url in
                parent.handleUnsavedChanges(before: .load(url))
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerLoadProject"))) { _ in
                parent.handleUnsavedChanges(before: .selectProject)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerOpen"))) { _ in
                parent.handleUnsavedChanges(before: .selectModel)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerNewProject"))) { _ in
                parent.handleUnsavedChanges(before: .new)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerSaveProject"))) { _ in
                parent.saveProject()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerSaveProjectAs"))) { _ in
                parent.saveProjectAs()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerSaveProjectCopy"))) { _ in
                parent.saveProjectCopy()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("TriggerRevertProject"))) { _ in
                parent.revertToSaved()
            }
            .confirmationDialog(
                String(localized: "unsaved_changes_title"),
                isPresented: parent.$isShowingUnsavedChangesAlert,
                titleVisibility: .visible
            ) {
                Button("save_button") {
                    parent.saveProject()
                    parent.executePendingAction()
                }
                Button("discard_button", role: .destructive) {
                    parent.settings.isDirty = false
                    parent.executePendingAction()
                }
                Button("cancel_button", role: .cancel) {
                    parent.pendingAction = nil
                }
            } message: {
                Text("unsaved_changes_message")
            }
    }
    
    @ViewBuilder
    func applyDirtyCheckModifiers(parent: ContentView) -> some View {
        self
            .applyCameraDirtyCheck(parent: parent)
            .applyVisualDirtyCheck(parent: parent)
            .applySequenceDirtyCheck(parent: parent)
    }
    
    @ViewBuilder
    private func applyCameraDirtyCheck(parent: ContentView) -> some View {
        self
            .onChange(of: parent.settings.focus) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.depth) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.roll) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.displayMode) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.stereoMode) { _, _ in parent.settings.isDirty = true }
    }
    
    @ViewBuilder
    private func applyVisualDirtyCheck(parent: ContentView) -> some View {
        self
            .onChange(of: parent.settings.bgMode) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.backgroundColor) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.backgroundColorBottom) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.stereoBorderSize) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.settings.stereoBorderColor) { _, _ in parent.settings.isDirty = true }
    }
    
    @ViewBuilder
    private func applySequenceDirtyCheck(parent: ContentView) -> some View {
        self
            .onChange(of: parent.bookmarks) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.exportPreset) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.exportDuration) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.exportRepeats) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.isSmoothTransition) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.isPlayContinuously) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.isLoopSequence) { _, _ in parent.settings.isDirty = true }
            .onChange(of: parent.outputPLYURL) { _, _ in
                parent.settings.isModelLoaded = parent.outputPLYURL != nil
            }
    }
}

extension ContentView {
    private func applyBookmarkChange(_ newBookmarks: [Bookmark]) {
        let oldBookmarks = bookmarks
        undoManager?.registerUndo(withTarget: undoManager!) { _ in
            self.applyBookmarkChange(oldBookmarks)
        }
        withAnimation {
            bookmarks = newBookmarks
        }
    }

    private func addBookmark(_ bookmark: Bookmark, after index: Int? = nil) {
        var newBookmarks = bookmarks
        if let idx = index {
            newBookmarks.insert(bookmark, at: idx + 1)
        } else {
            newBookmarks.append(bookmark)
        }
        applyBookmarkChange(newBookmarks)
    }

    private func updateBookmark(id: UUID, with content: Bookmark) {
        if let idx = bookmarks.firstIndex(where: { $0.id == id }) {
            let oldDuration = bookmarks[idx].duration
            let oldInterpolation = bookmarks[idx].interpolation
            let oldFPS = bookmarks[idx].fps
            
            // Create a new bookmark using the ORIGINAL ID but NEW visual content
            let updated = Bookmark(
                id: id,
                thumbnail: content.thumbnail,
                position: content.position,
                target: content.target,
                up: content.up,
                fov: content.fov,
                roll: content.roll,
                focus: content.focus,
                depth: content.depth,
                duration: oldDuration,
                waitTime: bookmarks[idx].waitTime,
                interpolation: oldInterpolation,
                fps: oldFPS
            )
            
            var newBookmarks = bookmarks
            newBookmarks[idx] = updated
            applyBookmarkChange(newBookmarks)
        }
    }

    private var bookmarkTimelineView: some View {
        HStack(spacing: 0) {
            // Total Duration Badge
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "%.1f", totalSequenceDuration) + "s")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundColor(.blue)
                Text("video_total_length")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.blue.opacity(0.1))
            .cornerRadius(8)
            .padding(.trailing, 12)

            // Add Bookmark Button
            Button(action: { exportPrepareSignal += 1; captureBookmarkSignal += 1 }) {
                VStack(spacing: 4) {
                    Image(systemName: "plus.app.fill")
                        .font(.system(size: 22))
                    Text("video_bookmark_add")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(Color.brightPurple)
                .frame(width: 80, height: 60)
                .background(Color.brightPurple.opacity(0.15))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.brightPurple.opacity(0.3), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .help(String(localized: "video_bookmark_add") + " (⌘K)")
            .padding(.trailing, 12)
            
            // Subtle Divider
            Rectangle()
                .fill(Color.white.opacity(0.15))
                .frame(width: 1, height: 40)
                .padding(.trailing, 12)
            
            ScrollViewReader { proxy in
                HStack(spacing: 8) {
                    // Left Scroll Button
                    if !bookmarks.isEmpty {
                        Button(action: {
                            if let firstId = bookmarks.first?.id {
                                withAnimation(.spring()) {
                                    proxy.scrollTo(firstId, anchor: .leading)
                                }
                            }
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 24, height: 60)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.white.opacity(0.5))
                        .help("Scroll to start")
                    }
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(bookmarks) { bookmark in
                                BookmarkCell(
                                    bookmark: bookmark,
                                    bookmarks: $bookmarks,
                                    editingBookmarkId: $editingBookmarkId,
                                    tempDuration: $tempDuration,
                                    tempDurationString: $tempDurationString,
                                    onSelect: { b in
                                        selectedBookmarkId = b.id
                                        settings.focus = b.focus
                                        settings.depth = b.depth
                                        settings.roll = b.roll
                                        jumpToBookmark = b
                                    },
                                    isSelected: selectedBookmarkId == bookmark.id,
                                    onApplyChange: { applyBookmarkChange($0) }
                                )
                                .id(bookmark.id)
                                .scaleEffect(draggedBookmark?.id == bookmark.id ? 1.05 : 1.0)
                                .opacity(draggedBookmark?.id == bookmark.id ? 0.6 : 1.0)
                                .offset(x: draggedBookmark?.id == bookmark.id ? dragOffset : 0)
                                .zIndex(draggedBookmark?.id == bookmark.id ? 10 : 0)
                                .gesture(
                                    DragGesture(minimumDistance: 5)
                                        .onChanged { value in
                                            if draggedBookmark == nil {
                                                draggedBookmark = bookmark
                                                initialDraggingIndex = bookmarks.firstIndex(where: { $0.id == bookmark.id })
                                                bookmarksSnapshotBeforeDrag = bookmarks
                                            }
                                            
                                            guard let initialIndex = initialDraggingIndex else { return }
                                            let currentIndex = bookmarks.firstIndex(where: { $0.id == bookmark.id }) ?? 0
                                            let itemWidth: CGFloat = 80 + 12
                                            
                                            // Total translation from start
                                            let translation = value.translation.width
                                            let offsetIndices = Int(round(translation / itemWidth))
                                            let targetIndex = max(0, min(bookmarks.count - 1, initialIndex + offsetIndices))
                                            
                                            if targetIndex != currentIndex {
                                                withAnimation(.snappy(duration: 0.2)) {
                                                    bookmarks.move(fromOffsets: IndexSet(integer: currentIndex), toOffset: targetIndex > currentIndex ? targetIndex + 1 : targetIndex)
                                                }
                                            }
                                            
                                            // Calculate fine offset to keep cell under mouse
                                            dragOffset = (CGFloat(initialIndex) * itemWidth + translation) - (CGFloat(currentIndex) * itemWidth)
                                        }
                                        .onEnded { _ in
                                            if let snapshot = bookmarksSnapshotBeforeDrag, snapshot.map({$0.id}) != bookmarks.map({$0.id}) {
                                                // Register undo for the reorder
                                                undoManager?.registerUndo(withTarget: undoManager!) { _ in
                                                    self.applyBookmarkChange(snapshot)
                                                }
                                            }

                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                                dragOffset = 0
                                                draggedBookmark = nil
                                                initialDraggingIndex = nil
                                                bookmarksSnapshotBeforeDrag = nil
                                            }
                                        }
                                )
                                .contentShape(Rectangle())
                            }
                            
                            if !bookmarks.isEmpty {
                                Button(action: { 
                                    applyBookmarkChange([])
                                    selectedBookmarkId = nil
                                }) {
                                    VStack(spacing: 4) {
                                        Image(systemName: "trash.fill")
                                            .font(.system(size: 14))
                                        Text("Clear")
                                            .font(.system(size: 8, weight: .bold))
                                }
                                .frame(width: 50, height: 60)
                                .foregroundColor(.red.opacity(0.8))
                                .background(Color.red.opacity(0.05))
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 8)
                            .id("clear_btn")
                        }
                    }
                    .padding(.trailing, 100) // Extra space at end
                    .fixedSize(horizontal: true, vertical: false) // CRITICAL: Prevent compression
                }
                .onChange(of: bookmarks.count) { oldCount, newCount in
                    if newCount > oldCount {
                        withAnimation(.spring()) {
                            proxy.scrollTo("clear_btn", anchor: .trailing)
                        }
                    }
                }
                
                // Right Scroll Button
                if !bookmarks.isEmpty {
                    Button(action: {
                        withAnimation(.spring()) {
                            proxy.scrollTo("clear_btn", anchor: .trailing)
                        }
                    }) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 24, height: 60)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.white.opacity(0.5))
                    .help("Scroll to end")
                }
            }
        }
    }
        .padding(12)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.black.opacity(0.4)) // Professional translucent black
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                RoundedRectangle(cornerRadius: 20)
                    .stroke(LinearGradient(colors: [.white.opacity(0.2), .clear], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 24) // Restored normal padding
        .shadow(color: .black.opacity(0.4), radius: 15, x: 0, y: 10)
    }
    
    // MARK: - Branding Header
    private var sidebarBranding: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 40, height: 40)
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.35), radius: 6)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(settings.currentProjectURL?.deletingPathExtension().lastPathComponent ?? (outputPLYURL != nil ? String(localized: "untitled_project") : String(localized: "toolbar_new_project")))
                    .font(.system(size: outputPLYURL == nil ? 24 : 18, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.blue, Color(red: 0.4, green: 0.7, blue: 1.0)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                
                if let plyURL = outputPLYURL {
                    Text(plyURL.lastPathComponent)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else if let missingPath = missingPLYPath {
                    Button(action: relinkPLY) {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                                .font(.system(size: 10))
                            
                            Text(URL(fileURLWithPath: missingPath).lastPathComponent)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(.orange)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            
                            Text("relink_button")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.2))
                                .cornerRadius(4)
                                .foregroundColor(.orange)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("file_missing")
                }
            }
        }
        .padding(.bottom, 0) // Reduced from 4
    }

    private var totalSequenceDuration: Double {
        if exportPreset == "bookmark" {
            // Bookmarks have their own per-segment durations
            // If not looping, the last bookmark's duration/wait is not used for a transition
            let activeSegments = isLoopSequence ? bookmarks.count : max(0, bookmarks.count - 1)
            let sum = bookmarks.prefix(activeSegments).reduce(0) { $0 + $1.duration + $1.waitTime }
            return max(0.1, sum * Double(exportRepeats))
        } else {
            // For presets, exportDuration * repeats is the total length
            return exportDuration * Double(exportRepeats)
        }
    }

    private var playbackStartOffset: Double {
        guard exportPreset == "bookmark", let selectedId = selectedBookmarkId else { return 0 }
        var offset = 0.0
        for b in bookmarks {
            if b.id == selectedId { break }
            offset += b.duration
        }
        return offset
    }

    private var bookmarkInspectorView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("bookmark_settings_title")
                    .font(.headline)
                Spacer()
                
                // Project Save/Load Buttons
                HStack(spacing: 8) {
                    Button(action: { selectFile() }) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.primary)
                    }
                    .buttonStyle(.plain)
                    .help(String(localized: "menu_load_project") + " (⌘O)")

                    Button(action: { saveProject() }) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(outputPLYURL == nil ? .secondary : .blue)
                    }
                    .buttonStyle(.plain)
                    .help(outputPLYURL == nil ? String(localized: "menu_save_project") : String(localized: "menu_save_project") + " (⌘S)")
                    .disabled(outputPLYURL == nil)
                }
                .padding(.trailing, 8)

                if !bookmarks.isEmpty {
                    Text(String(format: "%.1fs", totalSequenceDuration))
                        .font(.system(.subheadline, design: .rounded).bold())
                        .foregroundColor(.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(6)
                }
            }
            
            if let selectedId = selectedBookmarkId, 
               let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("bookmark_duration")
                            .font(.caption)
                        Spacer()
                        Text(String(format: "%.1fs", bookmarks[idx].duration))
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.brightPurple)
                    }
                    
                    Slider(value: Binding(
                        get: { 
                            if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                                return bookmarks[idx].duration
                            }
                            return 5.0
                        },
                        set: { newValue in
                            if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                                bookmarks[idx].duration = newValue
                            }
                        }
                    ), in: 0.1...30.0, step: 0.1, onEditingChanged: { isEditing in
                        if isEditing {
                            bookmarksSnapshotBeforeDrag = bookmarks
                        } else {
                            if let snapshot = bookmarksSnapshotBeforeDrag, snapshot.map({$0.duration}) != bookmarks.map({$0.duration}) {
                                undoManager?.registerUndo(withTarget: undoManager!) { _ in
                                    self.applyBookmarkChange(snapshot)
                                }
                            }
                            bookmarksSnapshotBeforeDrag = nil
                        }
                    })
                    .tint(.brightPurple)
                    
                    HStack {
                        Text("bookmark_wait_time")
                            .font(.caption)
                        Spacer()
                        Text(String(format: "%.1fs", bookmarks[idx].waitTime))
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.brightPurple)
                    }
                    
                    Slider(value: Binding(
                        get: { 
                            if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                                return bookmarks[idx].waitTime
                            }
                            return 0.0
                        },
                        set: { newValue in
                            if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                                bookmarks[idx].waitTime = newValue
                            }
                        }
                    ), in: 0.0...10.0, step: 0.1, onEditingChanged: { isEditing in
                        if isEditing {
                            bookmarksSnapshotBeforeDrag = bookmarks
                        } else {
                            if let snapshot = bookmarksSnapshotBeforeDrag, snapshot.map({$0.waitTime}) != bookmarks.map({$0.waitTime}) {
                                undoManager?.registerUndo(withTarget: undoManager!) { _ in
                                    self.applyBookmarkChange(snapshot)
                                }
                            }
                            bookmarksSnapshotBeforeDrag = nil
                        }
                    })
                    .tint(.brightPurple)

                    VStack(alignment: .leading, spacing: 8) {
                        if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                            Toggle("video_frame_drop_enable", isOn: Binding(
                                get: { bookmarks[idx].useFrameDrop },
                                set: { newValue in
                                    bookmarks[idx].useFrameDrop = newValue
                                    settings.isDirty = true
                                }
                            ))
                            .toggleStyle(.switch)
                            .font(.caption)
                            .tint(.brightPurple)
                            
                            if bookmarks[idx].useFrameDrop {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("bookmark_frame_drop")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Text("\(bookmarks[idx].fps) fps")
                                            .font(.caption.monospacedDigit())
                                            .foregroundColor(.brightPurple)
                                    }
                                    
                                    Slider(value: Binding(
                                        get: { Double(bookmarks[idx].fps) },
                                        set: { bookmarks[idx].fps = Int($0) }
                                    ), in: 1...10, step: 1, onEditingChanged: { editing in
                                        if editing { startSliderUndo(for: "bookmarkFPS", value: Double(bookmarks[idx].fps)) }
                                        else {
                                            if let old = initialSliderValues["bookmarkFPS"], old != Double(bookmarks[idx].fps) {
                                                let bookmarksAtStart = bookmarks.map { b in b.id == bookmarks[idx].id ? { var nb = b; nb.fps = Int(old); return nb }() : b }
                                                undoManager?.registerUndo(withTarget: undoManager!) { [self, bookmarksAtStart] _ in
                                                    self.applyBookmarkChange(bookmarksAtStart)
                                                }
                                            }
                                            initialSliderValues.removeValue(forKey: "bookmarkFPS")
                                            settings.isDirty = true 
                                        }
                                    })
                                    .tint(.brightPurple)
                                }
                                .padding(.top, 4)
                            }
                        }
                    }
                    .padding(.top, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                            Toggle("hand_shake_enable", isOn: Binding(
                                get: { bookmarks[idx].useCameraShake },
                                set: { newValue in
                                    bookmarks[idx].useCameraShake = newValue
                                    settings.isDirty = true
                                }
                            ))
                            .toggleStyle(.switch)
                            .font(.caption)
                            .tint(.brightPurple)
                            
                            if bookmarks[idx].useCameraShake {
                                VStack(alignment: .leading, spacing: 8) {
                                    // Shake Amount
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("hand_shake_amount")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                            Spacer()
                                            Text(String(format: NSLocalizedString("hand_shake_amount_label %lld", comment: ""), Int64(bookmarks[idx].shakeAmount)))
                                                .font(.caption.monospacedDigit())
                                                .foregroundColor(.brightPurple)
                                        }
                                        
                                        Slider(value: Binding(
                                            get: { Double(bookmarks[idx].shakeAmount) },
                                            set: { bookmarks[idx].shakeAmount = Int($0) }
                                        ), in: 1...10, step: 1, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "shakeAmount", value: Double(bookmarks[idx].shakeAmount)) }
                                            else {
                                                if let old = initialSliderValues["shakeAmount"], old != Double(bookmarks[idx].shakeAmount) {
                                                    let snapshot = bookmarks.map { b in b.id == bookmarks[idx].id ? { var nb = b; nb.shakeAmount = Int(old); return nb }() : b }
                                                    undoManager?.registerUndo(withTarget: undoManager!) { [self, snapshot] _ in
                                                        self.applyBookmarkChange(snapshot)
                                                    }
                                                }
                                                initialSliderValues.removeValue(forKey: "shakeAmount")
                                                settings.isDirty = true
                                            }
                                        })
                                        .tint(.brightPurple)
                                    }
                                    
                                    // Shake Speed
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("hand_shake_speed")
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                            Spacer()
                                            Text(String(format: NSLocalizedString("hand_shake_speed_label %lld", comment: ""), Int64(bookmarks[idx].shakeSpeed)))
                                                .font(.caption.monospacedDigit())
                                                .foregroundColor(.brightPurple)
                                        }
                                        
                                        Slider(value: Binding(
                                            get: { Double(bookmarks[idx].shakeSpeed) },
                                            set: { bookmarks[idx].shakeSpeed = Int($0) }
                                        ), in: 1...10, step: 1, onEditingChanged: { editing in
                                            if editing { startSliderUndo(for: "shakeSpeed", value: Double(bookmarks[idx].shakeSpeed)) }
                                            else {
                                                if let old = initialSliderValues["shakeSpeed"], old != Double(bookmarks[idx].shakeSpeed) {
                                                    let snapshot = bookmarks.map { b in b.id == bookmarks[idx].id ? { var nb = b; nb.shakeSpeed = Int(old); return nb }() : b }
                                                    undoManager?.registerUndo(withTarget: undoManager!) { [self, snapshot] _ in
                                                        self.applyBookmarkChange(snapshot)
                                                    }
                                                }
                                                initialSliderValues.removeValue(forKey: "shakeSpeed")
                                                settings.isDirty = true
                                            }
                                        })
                                        .tint(.brightPurple)
                                    }
                                }
                                .padding(.top, 4)
                                .transition(.opacity)
                            }
                        }
                    }
                    .padding(.top, 4)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("interpolation_title")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Picker("", selection: Binding(
                            get: { 
                                if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                                    return bookmarks[idx].interpolation
                                }
                                return "default"
                            },
                            set: { newValue in
                                if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                                    bookmarks[idx].interpolation = newValue
                                }
                            }
                        )) {
                            Text("interpolation_default").tag("default")
                            Text("interpolation_smooth").tag("smooth")
                            Text("interpolation_linear").tag("linear")
                        }
                        .pickerStyle(.segmented)
                        .tint(.brightPurple)
                    }
                    .padding(.vertical, 4)

                    HStack(spacing: 8) {
                        Button(action: {
                            updatingBookmarkId = selectedId
                            captureBookmarkSignal += 1
                        }) {
                            Label("bookmark_update_btn", systemImage: "camera.viewfinder")
                                .font(.caption2)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        
                        Button(action: {
                            if let idx = bookmarks.firstIndex(where: { $0.id == selectedId }) {
                                var newBookmarks = bookmarks
                                newBookmarks.remove(at: idx)
                                applyBookmarkChange(newBookmarks)
                                selectedBookmarkId = nil
                            }
                        }) {
                            Label("bookmark_delete_btn", systemImage: "trash")
                                .font(.caption2)
                                .foregroundColor(.red)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .transition(.opacity)
            } else {
                Text("bookmark_not_selected")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .italic()
            }
        }
    }

}

// MARK: - Subviews
struct BookmarkCell: View {
    let bookmark: Bookmark
    @Binding var bookmarks: [Bookmark]
    @Binding var editingBookmarkId: IdentifiableUUID?
    @Binding var tempDuration: Double
    @Binding var tempDurationString: String
    @ObservedObject var settings = AppSettings.shared
    @Environment(\.undoManager) var undoManager
    @State private var bookmarksSnapshotBeforeDrag: [Bookmark]?
    var onSelect: (Bookmark) -> Void
    var isSelected: Bool = false
    var onApplyChange: ([Bookmark]) -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    Button(action: {
                        onSelect(bookmark)
                    }) {
                        if let data = bookmark.thumbnail, let nsImage = NSImage(data: data) {
                            ZStack(alignment: .topLeading) {
                                Image(nsImage: nsImage)
                                    .resizable()
                                    .id(bookmark.thumbnail) 
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 80, height: 60)
                            }
                            .frame(width: 80, height: 60)
                            .clipped()
                        } else {
                            RoundedRectangle(cornerRadius: 0)
                                .fill(Color.secondary.opacity(0.2))
                                .frame(width: 80, height: 60)
                        }
                    }
                    .buttonStyle(.plain)
                    
                    // Duration Label (Clickable)
                    Button(action: {
                        tempDuration = bookmark.duration
                        tempDurationString = String(format: "%.1f", bookmark.duration)
                        editingBookmarkId = IdentifiableUUID(id: bookmark.id)
                    }) {
                        Text(String(format: "%.1f", bookmark.duration) + "s")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.6))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .popover(item: Binding<IdentifiableUUID?>(
                        get: { editingBookmarkId?.id == bookmark.id ? editingBookmarkId : nil },
                        set: { editingBookmarkId = $0 }
                    ), arrowEdge: .top) { _ in
                        durationPopoverContent()
                    }
                }
                .frame(width: 80, height: 60)
            }
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.keyframePurple : Color.white.opacity(0.2), lineWidth: isSelected ? 3 : 1)
            )
            .shadow(color: isSelected ? .keyframePurple.opacity(0.5) : .clear, radius: isSelected ? 8 : 0)
            
            // Individual Delete Button (Red X)
            Button(action: { 
                var newBookmarks = bookmarks
                newBookmarks.removeAll { $0.id == bookmark.id }
                onApplyChange(newBookmarks)
            }) {
                ZStack {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 16, height: 16)
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .black))
                        .foregroundColor(.white)
                }
            }
            .buttonStyle(.plain)
            .offset(x: -2, y: 2)
        }
    }

    private func durationPopoverContent() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline) {
                Text("bookmark_duration")
                    .font(.headline)
                Spacer()
                Text(String(format: "%.1f", tempDuration))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundColor(.blue)
                Text("s")
                    .font(.headline)
                    .foregroundColor(.blue)
            }
            
            Slider(value: $tempDuration, in: 0.1...30.0, step: 0.1, onEditingChanged: { isEditing in
                if isEditing {
                    bookmarksSnapshotBeforeDrag = bookmarks
                } else {
                    if let snapshot = bookmarksSnapshotBeforeDrag, snapshot.map({$0.duration}) != bookmarks.map({$0.duration}) {
                        undoManager?.registerUndo(withTarget: undoManager!) { _ in
                            self.onApplyChange(snapshot)
                        }
                    }
                    bookmarksSnapshotBeforeDrag = nil
                }
            })
                .controlSize(.small) // Fixing the chunky slider issue
                .tint(.darkBlue)
                .onChange(of: tempDuration) { _, newValue in
                    if let item = editingBookmarkId,
                       let idx = bookmarks.firstIndex(where: { $0.id == item.id }) {
                        bookmarks[idx].duration = newValue
                        tempDurationString = String(format: "%.1f", newValue)
                    }
                }
            
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    TextField("", text: $tempDurationString)
                        .textFieldStyle(.plain)
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 45)
                        .multilineTextAlignment(.trailing)
                        .padding(4)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(4)
                        .onSubmit {
                            if let d = Double(tempDurationString) {
                                tempDuration = d
                                if let item = editingBookmarkId,
                                   let idx = bookmarks.firstIndex(where: { $0.id == item.id }) {
                                    bookmarks[idx].duration = d
                                }
                            }
                        }
                    
                    Text("sec")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Button("Done") {
                    editingBookmarkId = nil
                }
                .buttonStyle(.borderedProminent)
                .tint(.darkBlue)
                .controlSize(.small)
            }
        }
        .padding(20)
        .frame(width: 260)
    }
}

// MARK: - Color Hex Helpers
extension Color {
    init?(hex: String) {
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        var rgb: UInt64 = 0
        Scanner(string: hexSanitized).scanHexInt64(&rgb)

        if hexSanitized.count == 8 {
            let r = Double((rgb & 0xFF000000) >> 24) / 255.0
            let g = Double((rgb & 0x00FF0000) >> 16) / 255.0
            let b = Double((rgb & 0x0000FF00) >> 8) / 255.0
            let a = Double(rgb & 0x000000FF) / 255.0
            self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
        } else {
            let r = Double((rgb & 0xFF0000) >> 16) / 255.0
            let g = Double((rgb & 0x00FF00) >> 8) / 255.0
            let b = Double(rgb & 0x0000FF) / 255.0
            self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
        }
    }

    func toHex() -> String? {
        let components = NSColor(self).cgColor.components
        guard let components = components, components.count >= 3 else { return nil }

        let r = Float(components[0])
        let g = Float(components[1])
        let b = Float(components[2])
        let a = Float(components.count > 3 ? components[3] : 1.0)

        return String(format: "#%02lX%02lX%02lX%02lX", 
                      lroundf(r * 255), 
                      lroundf(g * 255), 
                      lroundf(b * 255), 
                      lroundf(a * 255))
    }
}
// MARK: - UUID Helper for Popover
struct IdentifiableUUID: Identifiable {
    let id: UUID
}

// MARK: - Sidebar UI Helper
struct SidebarZone<Content: View>: View {
    let titleKey: String
    let icon: String
    let tintColor: Color
    @Binding var isExpanded: Bool
    @ViewBuilder var content: Content
    
    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            content
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
                .padding(.top, 8)
        } label: {
            Label(LocalizedStringKey(titleKey), systemImage: icon)
                .font(.headline.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(tintColor)
                .cornerRadius(8)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation {
                        isExpanded.toggle()
                    }
                }
        }
        .padding(4)
        .background(
            ZStack {
                tintColor.opacity(0.2)
                LinearGradient(
                    gradient: Gradient(colors: [tintColor.opacity(0.15), tintColor.opacity(0.05)]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        )
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(tintColor.opacity(0.4), lineWidth: 1.5)
        )
    }
}
