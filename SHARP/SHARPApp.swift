import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Combine

class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Force Dark Mode appearance for the entire application (including dialogs and system views)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        
        // Disable automatic window restoration
        NSApplication.shared.isAutomaticCustomizeTouchBarMenuItemEnabled = false
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
        
        // Reset lightingEnabled to false once for migration to the new default
        if !UserDefaults.standard.bool(forKey: "didMigrateLightingDefaultFalse_v3") {
            UserDefaults.standard.set(false, forKey: "lightingEnabled")
            UserDefaults.standard.set(true, forKey: "didMigrateLightingDefaultFalse_v3")
        }
        
        // Reset lighting defaults once for migration to the balanced defaults (v8)
        if !UserDefaults.standard.bool(forKey: "didMigrateLightingBalancedDefaults_v8") {
            UserDefaults.standard.set(2.10, forKey: "lightIntensity")
            UserDefaults.standard.set(2.20, forKey: "ambientIntensity")
            UserDefaults.standard.set(true, forKey: "didMigrateLightingBalancedDefaults_v8")
        }
        
        // メニューバー展開時（ユーザーがメニューをクリックした時）にUndo/Redo状態を同期
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { _ in
            AppSettings.shared.updateUndoRedoState(from: NSApp.keyWindow?.undoManager)
        }
    }
    
    func applicationWillFinishLaunching(_ notification: Notification) {}

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        print("[Swift] applicationWillTerminate: Triggering GPU cleanup...")
        // Notify views to release GPU resources
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Unsaved-project guard
        if AppSettings.shared.isDirty && AppSettings.shared.isModelLoaded {
            NotificationCenter.default.post(name: NSNotification.Name("TriggerQuitCheck"), object: nil)
            return .terminateCancel
        }

        // Fire GPU cleanup notification
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)

        // Give WebKit + HydraRenderingService ~0.5 s to flush Metal buffers.
        // Use terminateLater so the run loop keeps spinning during the wait.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

class MenuModel: ObservableObject {
    @Published var isModelLoaded: Bool = false
    @Published var isModelFileMissing: Bool = false
    @Published var isModelLoading: Bool = false
    @Published var hasBookmarks: Bool = false
    @Published var isProjectActive: Bool = false
    @Published var isDirty: Bool = false
    @Published var stereoMode: Int = 4
    @Published var displayMode: Int = 7
    @Published var aspectFillMode: Int = 1
    @Published var isShowingTimeline: Bool = true
    @Published var isSwapped: Bool = false
    @Published var isShowingInspector: Bool = true
    @Published var isPreviewing: Bool = false
    @Published var isExportingVideo: Bool = false
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        let settings = AppSettings.shared
        
        settings.$isModelLoaded
            .removeDuplicates()
            .assign(to: &$isModelLoaded)
            
        settings.$isModelFileMissing
            .removeDuplicates()
            .assign(to: &$isModelFileMissing)

        settings.$isDirty
            .removeDuplicates()
            .assign(to: &$isDirty)

        settings.$isModelLoading
            .removeDuplicates()
            .assign(to: &$isModelLoading)
            
        settings.$hasBookmarks
            .removeDuplicates()
            .assign(to: &$hasBookmarks)
        
        Publishers.CombineLatest(settings.$isModelLoaded, settings.$hasBookmarks)
            .map { $0 && $1 }
            .removeDuplicates()
            .assign(to: &$isProjectActive)
            
        settings.$stereoMode
            .removeDuplicates()
            .assign(to: &$stereoMode)
            
        settings.$displayMode
            .removeDuplicates()
            .assign(to: &$displayMode)
            
        settings.$aspectFillMode
            .removeDuplicates()
            .assign(to: &$aspectFillMode)
            
        settings.$isShowingTimeline
            .removeDuplicates()
            .assign(to: &$isShowingTimeline)
            
        settings.$isSwapped
            .removeDuplicates()
            .assign(to: &$isSwapped)
            
        settings.$isShowingInspector
            .removeDuplicates()
            .assign(to: &$isShowingInspector)
            
        settings.$isPreviewing
            .removeDuplicates()
            .assign(to: &$isPreviewing)
            
        settings.$isExportingVideo
            .removeDuplicates()
            .assign(to: &$isExportingVideo)
            
        settings.$canUndo
            .removeDuplicates()
            .assign(to: &$canUndo)
            
        settings.$canRedo
            .removeDuplicates()
            .assign(to: &$canRedo)
    }
}

@main
struct DepthStereoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var menuModel = MenuModel()
    @Environment(\.openWindow) private var openWindow

    init() {
        // Disable automatic window tabbing (tab bar)
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    
    var body: some Scene {
        Window("DepthStereo", id: "main") {
            ContentView()
                .preferredColorScheme(.dark)
                .frame(minWidth: 1024, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 800)

        WindowGroup("DepthStereo Help", id: "help") {
            let locale = Locale.current
            let isJapanese = locale.language.languageCode?.identifier == "ja"
            HelpView(isJapanese: isJapanese)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 800, height: 600)
        .handlesExternalEvents(matching: [])

        Window("About DepthStereo", id: "about") {
            AboutView()
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 520, height: 380)

        Settings {
            AppSettingsView()
                .preferredColorScheme(.dark)
        }

        .commands {
            Group {
                CommandGroup(replacing: .appInfo) {
                    Button("menu_about") {
                        openWindow(id: "about")
                    }
                    Button("menu_check_for_updates") {
                        UpdateManager.shared.checkForUpdates(isUserInitiated: true)
                    }
                }
                
                CommandGroup(replacing: .undoRedo) {
                Button("menu_undo") {
                    NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!menuModel.canUndo || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_redo") {
                    NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!menuModel.canRedo || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
            }
            
            CommandGroup(replacing: .pasteboard) {
                Button("menu_cut") {
                    NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("x", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_copy") {
                    NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("c", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_paste") {
                    NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("v", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_delete") {
                    NSApp.sendAction(#selector(NSText.delete(_:)), to: nil, from: nil)
                }
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Divider()
                
                Button("menu_select_all") {
                    NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("a", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
            }
            
            CommandGroup(replacing: .newItem) {
                Button("menu_new_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerNewProject"), object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_load_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerLoadProject"), object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Divider()
                
                Button("menu_open_3dgs") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerOpen"), object: nil)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(menuModel.isModelLoaded || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
            }
            
            CommandGroup(replacing: .saveItem) {
                Button("menu_save_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProject"), object: nil)
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!menuModel.isProjectActive || !menuModel.isDirty || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_save_project_as") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProjectAs"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_save_project_copy") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProjectCopy"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_revert_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerRevertProject"), object: nil)
                }
                .keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(0xF70F)!)), modifiers: [])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
            }
            
            CommandGroup(after: .importExport) {
                Button("menu_export_video") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerExport"), object: nil)
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_export_selected_video") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerExportSelected"), object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_save_snapshot") {
                    NotificationCenter.default.post(name: NSNotification.Name("SaveImage"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .option, .shift])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_export_depth_map") {
                    NotificationCenter.default.post(name: NSNotification.Name("SaveDepthMap"), object: nil)
                }
                .keyboardShortcut("d", modifiers: [.command, .option])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_export_rgbd") {
                    NotificationCenter.default.post(name: NSNotification.Name("SaveRGBDImage"), object: nil)
                }
                .keyboardShortcut("d", modifiers: [.command, .option, .shift])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_export_viewpoint_depth") {
                    NotificationCenter.default.post(name: NSNotification.Name("SaveViewpointDepth"), object: nil)
                }
                .keyboardShortcut("d", modifiers: [.command, .option, .control])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_export_viewpoint_rgbd") {
                    NotificationCenter.default.post(name: NSNotification.Name("SaveViewpointRGBD"), object: nil)
                }
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
            }
            
            }
            
            Group {
                CommandGroup(replacing: .windowSize) { }
            CommandGroup(replacing: .textEditing) { }
            
            CommandGroup(after: .sidebar) {
                Toggle("show_timeline", isOn: Binding(
                    get: { menuModel.isShowingTimeline },
                    set: { AppSettings.shared.isShowingTimeline = $0 }
                ))
                .keyboardShortcut("t", modifiers: [])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Divider()
                
                Button("menu_zoom_in") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerZoomIn"), object: nil)
                }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Button("menu_zoom_out") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerZoomOut"), object: nil)
                }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Divider()
                
                Menu(String(localized: "menu_navigation")) {
                    Button("menu_navigate_viewer") {
                        NotificationCenter.default.post(name: NSNotification.Name("NavigateViewer"), object: nil)
                    }
                    .keyboardShortcut("1", modifiers: .command)
                    
                    Button("menu_navigate_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("NavigateKeyframe"), object: nil)
                    }
                    .keyboardShortcut("2", modifiers: .command)
                    
                    Button("menu_navigate_video") {
                        NotificationCenter.default.post(name: NSNotification.Name("NavigateVideo"), object: nil)
                    }
                    .keyboardShortcut("3", modifiers: .command)

                    Button("menu_navigate_image") {
                        NotificationCenter.default.post(name: NSNotification.Name("NavigateImage"), object: nil)
                    }
                    .keyboardShortcut("4", modifiers: .command)

                    Divider()

                    Button("menu_show_all") {
                        NotificationCenter.default.post(name: NSNotification.Name("NavigateAll"), object: nil)
                    }
                    .keyboardShortcut("0", modifiers: .command)

                    Button("menu_collapse_all") {
                        NotificationCenter.default.post(name: NSNotification.Name("CollapseAll"), object: nil)
                    }
                    .keyboardShortcut("0", modifiers: [.command, .option])
                }
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Divider()
                
                
                Picker(String(localized: "stereo_mode"), selection: Binding(
                    get: { menuModel.stereoMode },
                    set: { AppSettings.shared.stereoMode = $0 }
                )) {
                    Text("stereo_sbs").tag(0)
                    Text("stereo_lrrl").tag(1)
                    Text("stereo_dubois").tag(2)
                    Text("stereo_color_anaglyph").tag(3)
                    Text("stereo_gray_anaglyph").tag(4)
                    Text("stereo_interlaced").tag(5)
                    Text("stereo_2d").tag(6)
                    Text("stereo_depth").tag(7)
                }
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Picker(String(localized: "aspect_ratio"), selection: Binding(
                    get: { menuModel.displayMode },
                    set: { AppSettings.shared.displayMode = $0 }
                )) {
                    Text("aspect_native").tag(0)
                    Text("aspect_original").tag(7)
                    Text("aspect_16_9").tag(1)
                    Text("aspect_4_3").tag(2)
                    Text("aspect_1_1").tag(3)
                    Text("aspect_5_6").tag(4)
                    Text("aspect_9_16").tag(6)
                    Text("aspect_custom").tag(5)
                }
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Picker(String(localized: "aspect_fill_mode"), selection: Binding(
                    get: { menuModel.aspectFillMode },
                    set: { AppSettings.shared.aspectFillMode = $0 }
                )) {
                    Text("aspect_mode_fit").tag(0)
                    Text("aspect_mode_fill").tag(1)
                }
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                
                Divider()
                
                Toggle("menu_swap_lr", isOn: Binding(
                    get: { menuModel.isSwapped },
                    set: { AppSettings.shared.isSwapped = $0 }
                ))
                .keyboardShortcut("x", modifiers: [])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || (menuModel.stereoMode != 0 && menuModel.stereoMode != 1 && menuModel.stereoMode != 5))
                
                Button("menu_cycle_stereo_mode") {
                    let current = AppSettings.shared.stereoMode
                    let next = (current + 1) % 8
                    AppSettings.shared.stereoMode = next
                }
                .keyboardShortcut("s", modifiers: [])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
            }
                
                CommandMenu(String(localized: "menu_controls")) {
                    Button("menu_increase_focus") {
                        AppSettings.shared.stereoPopOutRatio = min(1.75, AppSettings.shared.stereoPopOutRatio + 0.01)
                    }
                    .keyboardShortcut("]", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_decrease_focus") {
                        AppSettings.shared.stereoPopOutRatio = max(-0.25, AppSettings.shared.stereoPopOutRatio - 0.01)
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_increase_depth") {
                        let maxDepth = AppSettings.shared.stereoSafetyLimitEnabled
                            ? StereoErgonomics.safetyLimitMaxDepth
                            : StereoErgonomics.maxAllowedDepth
                        AppSettings.shared.depth = min(maxDepth, AppSettings.shared.depth + 2)
                    }
                    .keyboardShortcut("]", modifiers: [.command, .option])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_decrease_depth") {
                        AppSettings.shared.depth = max(0, AppSettings.shared.depth - 2)
                    }
                    .keyboardShortcut("[", modifiers: [.command, .option])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)

                    Divider()

                    Button("menu_pan_left") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPanLeft"), object: nil)
                    }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)

                    Button("menu_pan_right") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPanRight"), object: nil)
                    }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)

                    Button("menu_pan_up") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPanUp"), object: nil)
                    }
                    .keyboardShortcut(.upArrow, modifiers: [])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)

                    Button("menu_pan_down") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPanDown"), object: nil)
                    }
                    .keyboardShortcut(.downArrow, modifiers: [])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                }
                
                CommandMenu(String(localized: "menu_playback")) {
                    Button("menu_toggle_preview") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPreview"), object: nil)
                    }
                    .keyboardShortcut("p", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                    
                    Button("menu_preview_selected") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPreviewSelected"), object: nil)
                    }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading || menuModel.isModelFileMissing)
                    
                    Button("menu_stop_preview") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerStopPreview"), object: nil)
                    }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isExportingVideo || menuModel.isModelFileMissing)
                }
                
                CommandMenu(String(localized: "menu_keyframe")) {
                    Button("menu_add_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("AddKeyframe"), object: nil)
                    }
                    .keyboardShortcut("k", modifiers: .command)
                    .disabled(!menuModel.isModelLoaded || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_duplicate_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerDuplicateKeyframe"), object: nil)
                    }
                    .keyboardShortcut("d", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_update_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerUpdateKeyframe"), object: nil)
                    }
                    .keyboardShortcut("k", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Divider()
                    
                    Button("menu_prev_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPrevKeyframe"), object: nil)
                    }
                    .keyboardShortcut(.leftArrow, modifiers: .option)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_next_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerNextKeyframe"), object: nil)
                    }
                    .keyboardShortcut(.rightArrow, modifiers: .option)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Divider()
                    
                    Button("menu_increase_duration") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerIncreaseDuration"), object: nil)
                    }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_decrease_duration") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerDecreaseDuration"), object: nil)
                    }
                    .keyboardShortcut(.downArrow, modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_increase_wait") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerIncreaseWait"), object: nil)
                    }
                    .keyboardShortcut(.upArrow, modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_decrease_wait") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerDecreaseWait"), object: nil)
                    }
                    .keyboardShortcut(.downArrow, modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Divider()
                    
                    Button("menu_copy_timing") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerCopyTiming"), object: nil)
                    }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Button("menu_paste_timing") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPasteTiming"), object: nil)
                    }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                }
                
                CommandGroup(replacing: .help) {
                    Button("menu_help") {
                        openWindow(id: "help")
                    }
                    .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    Button("menu_online_manual") {
                        if let url = URL(string: "https://depthstereo.p-media.jp/docs.html") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                    
                    Divider()
                    
                    Button("menu_check_for_updates") {
                        UpdateManager.shared.checkForUpdates(isUserInitiated: true)
                    }
                    .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isModelLoading)
                }
            }
        }
    }
}

struct AppSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var downloader = ModelDownloader()
    @State private var isLicenseAgreed: Bool = false
    
    var body: some View {
        TabView {
            // General Tab
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("表示文字サイズを拡大", isOn: $settings.useLargeTextMode)
                        .font(.system(.headline, design: .rounded))
                        .tint(.palestineGreen)
                    
                    Text("老眼や視覚サポートが必要な方向けに、インスペクターを含むUI全体の文字サイズを拡大します。")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(.secondary)
                        
                    Divider()
                        .padding(.vertical, 4)

                    Text("zoom_sensitivity_label \(settings.zoomSensitivity, specifier: "%.1f")")
                        .font(.system(.headline, design: .rounded))
                    
                    Slider(value: $settings.zoomSensitivity, in: 0.1...2.0, step: 0.1)
                        .tint(.palestineGreen)
                    
                    Text("zoom_sensitivity_description")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(.secondary)

                    Toggle(String(localized: "invert_scroll_zoom_label"), isOn: $settings.invertScrollZoom)
                        .font(.system(.headline, design: .rounded))
                        .tint(.palestineGreen)
                        .padding(.top, 4)

                    Text("invert_scroll_zoom_description")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(.secondary)
                        
                    Divider()
                        .padding(.vertical, 4)
                        
                    Toggle(String(localized: "show_fps_label"), isOn: $settings.showFPS)
                        .font(.system(.headline, design: .rounded))
                        .tint(.palestineGreen)
                        
                    Text("show_fps_description")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(.secondary)
                        
                    Divider()
                        .padding(.vertical, 4)
                        
                    VStack(alignment: .leading, spacing: 8) {
                        (Text("preview_resolution_label") + Text(": (\(settings.previewResolutionScale * 100, specifier: "%.0f")%)"))
                            .font(.system(.headline, design: .rounded))
                            
                        Picker("", selection: $settings.previewResolutionScale) {
                            Text("preview_res_high").tag(1.0)
                            Text("preview_res_medium").tag(0.75)
                            Text("preview_res_low").tag(0.5)
                            Text("preview_res_vlow").tag(0.25)
                        }
                        .pickerStyle(.segmented)
                        
                        Text("preview_resolution_description")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(20)
            }
            .tabItem {
                Label("settings_general", systemImage: "gearshape")
            }
            
            // AI Model Tab
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    // MARK: - Depth Estimation Models
                    HStack(spacing: 12) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.title2)
                            .foregroundColor(.palestineGreen)
                            .frame(width: 32)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("深度推定 AI エンジン")
                                .font(.headline)
                            
                            let ready = DepthAnythingRunner.isAnyCoreMLModelInstalled
                            Text(ready ? "モデル準備完了" : "モデル未インストール")
                                .font(.subheadline.bold())
                                .foregroundColor(ready ? .palestineGreen : .orange)
                        }

                        Spacer()

                        Picker("優先エンジン", selection: $settings.depthModelEngine) {
                            ForEach(DepthAnythingRunner.DepthEngine.allCases) { engine in
                                Text(engine.shortLabel).tag(engine.rawValue)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: 240)
                    }
                    
                    Text("2D画像から高精度な深度（Disparity）と幾何学構造を推論し、自然な立体視（3Dメッシュ投影 / DIBR）を生成します。用途やメモリ環境に合わせて複数のCore MLエンジンをオンデマンド導入・切替できます。")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    
                    Divider()

                    // Engine Selection & Status
                    VStack(alignment: .leading, spacing: 10) {
                        Text("使用可能な深度モデル (提案A: MoGe-2 幾何学・法線 / 提案B: Depth Anything 3 & V2)")
                            .font(.system(.subheadline, design: .rounded).bold())

                        ForEach(DepthAnythingRunner.DepthEngine.allCases) { engine in
                            let installed = DepthAnythingRunner.isModelInstalled(for: engine)
                            let isActive = settings.depthModelEngine == engine.rawValue
                            HStack(spacing: 10) {
                                Image(systemName: engine == .depthPro ? "apple.logo" : (engine.isMoGeEngine ? "gyroscope" : "cube.transparent"))
                                    .foregroundColor(engine == .depthPro ? .primary : (engine.isMoGeEngine ? .brightTeal : .blue))
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(engine.displayName)
                                            .font(.system(.subheadline, design: .rounded).bold())
                                        if isActive {
                                            Text("選択中")
                                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                                .foregroundColor(.brightBlue)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(Color.brightBlue.opacity(0.14)))
                                        }
                                    }
                                    Text(engine.badgeSummary)
                                        .font(.system(.caption, design: .rounded))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if installed {
                                    Text("利用可能")
                                        .font(.system(.caption, design: .rounded).bold())
                                        .foregroundColor(.palestineGreen)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Color.palestineGreen.opacity(0.12)))
                                } else if !engine.huggingFaceRepoId.isEmpty {
                                    if downloader.isDownloading && downloader.downloadingEngine == engine {
                                        ProgressView(value: downloader.progress)
                                            .frame(width: 60)
                                    } else {
                                        Button("ダウンロード") {
                                            downloader.downloadModel(for: engine) { path in
                                                if engine == .depthAnythingV2Small {
                                                    settings.depthAnythingModelPath = path
                                                }
                                                settings.depthModelEngine = engine.rawValue
                                            }
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                        .disabled(downloader.isDownloading)
                                    }
                                } else {
                                    Text("手動配置")
                                        .font(.system(.caption, design: .rounded).bold())
                                        .foregroundColor(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                                }
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.secondary.opacity(isActive ? 0.10 : 0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(isActive ? Color.brightBlue.opacity(0.35) : Color.clear, lineWidth: 1)
                                    )
                            )
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.05)))

                    if downloader.isDownloading {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(downloader.statusMessage)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            ProgressView(value: downloader.progress)
                        }
                    }

                    if let err = downloader.errorMessage {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.palestineRed)
                    }

                    Divider()

                    // Memory Management
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(String(localized: "release_models_after_generation_label"), isOn: $settings.releaseAIModelsAfterGeneration)
                            .font(.system(.headline, design: .rounded))
                            .tint(.palestineGreen)
                        
                        Text("release_models_after_generation_description")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        
                        Button(action: {
                            NotificationCenter.default.post(name: NSNotification.Name("ReleaseAIModelsRequested"), object: nil)
                        }) {
                            Label(String(localized: "release_models_now_button"), systemImage: "arrow.counterclockwise.circle")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .padding(.top, 4)
                    }

                    Divider()
                    
                    // MARK: - Automatic AI Models Section (DDColor & LaMa)
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 12) {
                                Image(systemName: "sparkles")
                                    .font(.title2)
                                    .foregroundColor(.indigo)
                                    .frame(width: 32)
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("settings_auto_models_title")
                                        .font(.headline)
                                    
                                    let allReady = settings.isDDColorModelInstalled && settings.isLaMaModelInstalled
                                    Text(allReady ? "auto_models_all_ready" : "auto_models_auto_download_notice")
                                        .font(.subheadline.bold())
                                        .foregroundColor(allReady ? .palestineGreen : .blue)
                                }
                            }
                            
                            Text("settings_auto_models_desc")
                                .font(.system(.subheadline, design: .rounded))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            
                            // Model Status List
                            VStack(spacing: 8) {
                                HStack {
                                    Image(systemName: "paintpalette.fill")
                                        .foregroundColor(.orange)
                                    Text("settings_model_ddcolor_label")
                                        .font(.system(.subheadline, design: .rounded).bold())
                                    Spacer()
                                    Text(settings.isDDColorModelInstalled ? "status_ready" : "status_auto_on_demand")
                                        .font(.system(.caption, design: .rounded).bold())
                                        .foregroundColor(settings.isDDColorModelInstalled ? .palestineGreen : .secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill((settings.isDDColorModelInstalled ? Color.palestineGreen : Color.secondary).opacity(0.12)))
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.06)))
                                
                                HStack {
                                    Image(systemName: "photo.badge.plus")
                                        .foregroundColor(.indigo)
                                    Text("settings_model_lama_label")
                                        .font(.system(.subheadline, design: .rounded).bold())
                                    Spacer()
                                    Text(settings.isLaMaModelInstalled ? "status_ready" : "status_auto_on_demand")
                                        .font(.system(.caption, design: .rounded).bold())
                                        .foregroundColor(settings.isLaMaModelInstalled ? .palestineGreen : .secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill((settings.isLaMaModelInstalled ? Color.palestineGreen : Color.secondary).opacity(0.12)))
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.06)))
                            }
                            
                            // Reveal in Finder button for Models folder
                            let modelsDir = DDColorRunner.modelsDir
                            Button(action: {
                                if !FileManager.default.fileExists(atPath: modelsDir.path) {
                                    try? FileManager.default.createDirectory(at: modelsDir, withIntermediateDirectories: true)
                                }
                                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: modelsDir.path)
                            }) {
                                Label("reveal_models_folder", systemImage: "folder.badge.gearshape")
                                    .font(.system(.subheadline, design: .rounded))
                            }
                            .buttonStyle(.plain)
                            .foregroundColor(.blue)
                            .padding(.leading, 4)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.04)))
                    }
                    .padding(20)
                    .padding(.bottom, 24)
                }
                .tabItem {
                    Label("settings_model", systemImage: "sparkles.rectangle.stack")
                }
            }
            .frame(minWidth: 540, idealWidth: 550, maxWidth: 620, minHeight: 660, idealHeight: 760, maxHeight: 920)
        }
    }

// MARK: - Premium About View
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) var colorScheme
    @State private var isHoveringClose = false
    
    var body: some View {
        ZStack {
            // Premium Gradient Background (Dynamic for Light/Dark Mode)
            LinearGradient(
                gradient: Gradient(colors: colorScheme == .dark ? [
                    Color(red: 0.05, green: 0.05, blue: 0.07),
                    Color(red: 0.08, green: 0.08, blue: 0.11)
                ] : [
                    Color(red: 0.94, green: 0.95, blue: 0.97),
                    Color(red: 0.97, green: 0.98, blue: 0.99)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // Outer Border Glow (Dynamic)
            RoundedRectangle(cornerRadius: 24)
                .stroke(
                    LinearGradient(
                        colors: colorScheme == .dark ? [
                            Color.palestineGreen.opacity(0.35),
                            Color.palestineRed.opacity(0.15),
                            Color.clear
                        ] : [
                            Color.palestineGreen.opacity(0.20),
                            Color.palestineRed.opacity(0.10),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
                .ignoresSafeArea()
            
            // Subtle Grid pattern or radial glow (Dynamic)
            RadialGradient(
                gradient: Gradient(colors: [
                    Color.palestineGreen.opacity(colorScheme == .dark ? 0.08 : 0.05),
                    Color.clear
                ]),
                center: .center,
                startRadius: 0,
                endRadius: 300
            )
            .ignoresSafeArea()
            
            VStack(spacing: 22) {
                // Top Close button
                HStack {
                    Spacer()
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(isHoveringClose ? .palestineRed : .secondary.opacity(0.6))
                            .scaleEffect(isHoveringClose ? 1.1 : 1.0)
                            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: isHoveringClose)
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        isHoveringClose = hovering
                    }
                }
                .padding(.top, -10)
                .padding(.trailing, -10)
                
                // Beautiful App Icon with shadow & border
                ZStack {
                    RoundedRectangle(cornerRadius: 28)
                        .fill(Color.black.opacity(colorScheme == .dark ? 0.4 : 0.15))
                        .frame(width: 120, height: 120)
                        .blur(radius: 10)
                        .offset(y: 6)
                    
                    if let image = NSImage(named: "NSApplicationIcon") {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 26))
                            .overlay(
                                RoundedRectangle(cornerRadius: 26)
                                    .stroke(
                                        LinearGradient(
                                            colors: [.white.opacity(0.2), .clear],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 1.5
                                    )
                            )
                    } else {
                        // High quality fallback
                        RoundedRectangle(cornerRadius: 26)
                            .fill(
                                LinearGradient(
                                    colors: [Color.palestineGreen, Color(red: 0.0, green: 0.35, blue: 0.18)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 112, height: 112)
                            .overlay(
                                Text("D")
                                    .font(.system(size: 64, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                            )
                    }
                }
                
                // App Title & Subtitle
                VStack(spacing: 8) {
                    HStack(spacing: 0) {
                        Text("Depth")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundColor(colorScheme == .dark ? .white : .black)
                        Text("Stereo")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundColor(.palestineGreen)
                    }
                    .shadow(color: Color.palestineGreen.opacity(colorScheme == .dark ? 0.4 : 0.25), radius: 12, x: 0, y: 0)
                    
                    Text("premium_subtitle")
                        .font(.system(.subheadline, design: .rounded))
                        .fontWeight(.semibold)
                        .foregroundColor(colorScheme == .dark ? .gray : .secondary)
                        .multilineTextAlignment(.center)
                }
                
                // Version Block
                VStack(spacing: 6) {
                    let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.2.0"
                    let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0.2.0"
                    Text("Version \(appVersion) (\(buildNumber))")
                        .font(.system(.body, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundColor(colorScheme == .dark ? .white.opacity(0.95) : .primary)
                    
                    Text("Apple Silicon Native | High-Fidelity 2.5D Depth Stereo Engine")
                        .font(.system(.caption, design: .rounded))
                        .fontWeight(.medium)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(colorScheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.03))
                .cornerRadius(14)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(
                            LinearGradient(
                                colors: colorScheme == .dark ? [.white.opacity(0.08), .clear] : [.black.opacity(0.08), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                
                Spacer()
                
                // Copyright Notice
                Text("© 2026 DepthStereo Project. All rights reserved.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .padding(28)
        }
        .frame(width: 520, height: 380)
    }
}

