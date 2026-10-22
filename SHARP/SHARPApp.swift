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

        // Reset useMetalRenderer to false by default until WebGL specification is fully inherited
        if !UserDefaults.standard.bool(forKey: "didMigrateMetalRendererDefaultFalse_v1") {
            UserDefaults.standard.set(false, forKey: "useMetalRenderer")
            UserDefaults.standard.set(true, forKey: "didMigrateMetalRendererDefaultFalse_v1")
        }
    }
    
    func applicationWillFinishLaunching(_ notification: Notification) {}

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        print("[Swift] applicationWillTerminate: Triggering GPU cleanup...")
        // Notify Coordinator to call CleanupEngine() + load about:blank
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Unsaved-project guard
        if AppSettings.shared.isDirty && AppSettings.shared.isModelLoaded {
            NotificationCenter.default.post(name: NSNotification.Name("TriggerQuitCheck"), object: nil)
            return .terminateCancel
        }

        // Fire GPU cleanup first (Coordinator observes willTerminateNotification)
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
    @Published var displayMode: Int = 0
    @Published var isShowingTimeline: Bool = true
    @Published var isSwapped: Bool = false
    @Published var isShowingInspector: Bool = true
    @Published var isPreviewing: Bool = false
    @Published var isExportingVideo: Bool = false
    @Published var isGenerating3DGS: Bool = false
    @Published var isBatchProcessing: Bool = false
    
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
            
        settings.$isGenerating3DGS
            .removeDuplicates()
            .assign(to: &$isGenerating3DGS)
            
        settings.$isBatchProcessing
            .removeDuplicates()
            .assign(to: &$isBatchProcessing)
    }
}

@main
struct SplatStereoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var menuModel = MenuModel()
    @Environment(\.openWindow) private var openWindow

    init() {
        // Disable automatic window tabbing (tab bar)
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    
    var body: some Scene {
        Window("SplatStereo", id: "main") {
            ContentView()
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1024, height: 720)

        WindowGroup("SplatStereo Help", id: "help") {
            let locale = Locale.current
            let isJapanese = locale.language.languageCode?.identifier == "ja"
            HelpView(isJapanese: isJapanese)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 800, height: 600)
        .handlesExternalEvents(matching: [])

        Window("About SplatStereo", id: "about") {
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
                }
                
                CommandGroup(replacing: .undoRedo) {
                Button("menu_undo") {
                    NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_redo") {
                    NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
            }
            
            CommandGroup(replacing: .pasteboard) {
                Button("menu_cut") {
                    NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("x", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_copy") {
                    NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("c", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_paste") {
                    NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("v", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_delete") {
                    NSApp.sendAction(#selector(NSText.delete(_:)), to: nil, from: nil)
                }
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Divider()
                
                Button("menu_select_all") {
                    NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("a", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
            }
            
            CommandGroup(replacing: .newItem) {
                Button("menu_new_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerNewProject"), object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_load_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerLoadProject"), object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Divider()
                
                Button("menu_generate_3dgs") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerGeneration"), object: nil)
                }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(menuModel.isModelLoaded || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_open_3dgs") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerOpen"), object: nil)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(menuModel.isModelLoaded || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_batch_generate") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerBatch"), object: nil)
                }
                .keyboardShortcut("b", modifiers: .command)
                .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
            }
            
            CommandGroup(replacing: .saveItem) {
                Button("menu_save_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProject"), object: nil)
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!menuModel.isProjectActive || !menuModel.isDirty || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_save_project_as") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProjectAs"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_save_project_copy") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProjectCopy"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_revert_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerRevertProject"), object: nil)
                }
                .keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(0xF70F)!)), modifiers: [])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
            }
            
            CommandGroup(after: .importExport) {
                Button("menu_export_video") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerExport"), object: nil)
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_export_selected_video") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerExportSelected"), object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading || menuModel.isModelFileMissing)
                
                Button("menu_save_snapshot") {
                    NotificationCenter.default.post(name: NSNotification.Name("SaveImage"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .option, .shift])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading || menuModel.isModelFileMissing)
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
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Divider()
                
                Button("menu_zoom_in") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerZoomIn"), object: nil)
                }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Button("menu_zoom_out") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerZoomOut"), object: nil)
                }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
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
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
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
                }
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Picker(String(localized: "aspect_ratio"), selection: Binding(
                    get: { menuModel.displayMode },
                    set: { AppSettings.shared.displayMode = $0 }
                )) {
                    Text("aspect_native").tag(0)
                    Text("aspect_16_9").tag(1)
                    Text("aspect_4_3").tag(2)
                    Text("aspect_1_1").tag(3)
                    Text("aspect_5_6").tag(4)
                    Text("aspect_9_16").tag(6)
                    Text("aspect_custom").tag(5)
                }
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                
                Divider()
                
                Toggle("menu_swap_lr", isOn: Binding(
                    get: { menuModel.isSwapped },
                    set: { AppSettings.shared.isSwapped = $0 }
                ))
                .keyboardShortcut("x", modifiers: [])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading || (menuModel.stereoMode != 0 && menuModel.stereoMode != 1 && menuModel.stereoMode != 5))
                
                Button("menu_cycle_stereo_mode") {
                    let current = AppSettings.shared.stereoMode
                    let next = (current + 1) % 7
                    AppSettings.shared.stereoMode = next
                }
                .keyboardShortcut("s", modifiers: [])
                .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
            }
                
                CommandMenu(String(localized: "menu_controls")) {
                    Button("menu_increase_focus") {
                        AppSettings.shared.focus = min(300.0, AppSettings.shared.focus + 0.1)
                    }
                    .keyboardShortcut("]", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_decrease_focus") {
                        AppSettings.shared.focus = max(-300.0, AppSettings.shared.focus - 0.1)
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_increase_depth") {
                        AppSettings.shared.depth = min(200, AppSettings.shared.depth + 5)
                    }
                    .keyboardShortcut("]", modifiers: [.command, .option])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_decrease_depth") {
                        AppSettings.shared.depth = max(0, AppSettings.shared.depth - 5)
                    }
                    .keyboardShortcut("[", modifiers: [.command, .option])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_increase_model_offset") {
                        AppSettings.shared.modelOffset = min(10.0, AppSettings.shared.modelOffset + 0.1)
                    }
                    .keyboardShortcut("]", modifiers: [.command, .control])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_decrease_model_offset") {
                        AppSettings.shared.modelOffset = max(-10.0, AppSettings.shared.modelOffset - 0.1)
                    }
                    .keyboardShortcut("[", modifiers: [.command, .control])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                }
                
                CommandMenu(String(localized: "menu_playback")) {
                    Button("menu_toggle_preview") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPreview"), object: nil)
                    }
                    .keyboardShortcut("p", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading || menuModel.isModelFileMissing)
                    
                    Button("menu_preview_selected") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPreviewSelected"), object: nil)
                    }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading || menuModel.isModelFileMissing)
                    
                    Button("menu_stop_preview") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerStopPreview"), object: nil)
                    }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelFileMissing)
                }
                
                CommandMenu(String(localized: "menu_keyframe")) {
                    Button("menu_add_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("AddKeyframe"), object: nil)
                    }
                    .keyboardShortcut("k", modifiers: .command)
                    .disabled(!menuModel.isModelLoaded || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_duplicate_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerDuplicateKeyframe"), object: nil)
                    }
                    .keyboardShortcut("d", modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_update_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerUpdateKeyframe"), object: nil)
                    }
                    .keyboardShortcut("k", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Divider()
                    
                    Button("menu_prev_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPrevKeyframe"), object: nil)
                    }
                    .keyboardShortcut(.leftArrow, modifiers: .option)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_next_keyframe") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerNextKeyframe"), object: nil)
                    }
                    .keyboardShortcut(.rightArrow, modifiers: .option)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Divider()
                    
                    Button("menu_increase_duration") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerIncreaseDuration"), object: nil)
                    }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_decrease_duration") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerDecreaseDuration"), object: nil)
                    }
                    .keyboardShortcut(.downArrow, modifiers: .command)
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_increase_wait") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerIncreaseWait"), object: nil)
                    }
                    .keyboardShortcut(.upArrow, modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_decrease_wait") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerDecreaseWait"), object: nil)
                    }
                    .keyboardShortcut(.downArrow, modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Divider()
                    
                    Button("menu_copy_timing") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerCopyTiming"), object: nil)
                    }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    
                    Button("menu_paste_timing") {
                        NotificationCenter.default.post(name: NSNotification.Name("TriggerPasteTiming"), object: nil)
                    }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
                    .disabled(!menuModel.isProjectActive || menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                }
                
                CommandGroup(replacing: .help) {
                    Button("menu_help") {
                        openWindow(id: "help")
                    }
                    .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                    Button("menu_online_manual") {
                        if let url = URL(string: "https://splatstereo.p-media.jp/docs.html") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .disabled(menuModel.isPreviewing || menuModel.isExportingVideo || menuModel.isGenerating3DGS || menuModel.isBatchProcessing || menuModel.isModelLoading)
                }
            }
        }
    }
}

struct AppSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var downloader = ModelDownloader()
    @StateObject private var sdDownloader = SDInpaintModelDownloader()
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
                        
                    Toggle("Metal レンダラーを使用 (高画質ネイティブ)", isOn: $settings.useMetalRenderer)
                        .font(.system(.headline, design: .rounded))
                        .tint(.palestineGreen)
                    
                    Text("Apple Silicon GPU で直接ラスタライズを行う Metal ネイティブ描画を使用します。オフにすると従来の WebGL 2.0 レンダラーを使用します。")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        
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
                    HStack(spacing: 12) {
                            Image(systemName: "cpu")
                                .font(.title2)
                                .foregroundColor(.palestineGreen)
                                .frame(width: 32)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("settings_model")
                                    .font(.headline)
                                
                                let modelExists = !settings.modelPath.isEmpty && FileManager.default.fileExists(atPath: settings.modelPath)
                                Text(modelExists ? "model_installed" : "model_not_installed")
                                    .font(.subheadline.bold())
                                    .foregroundColor(modelExists ? .palestineGreen : .palestineRed)
                            }
                        }
                        
                        Text("model_description")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        
                        Divider()
                        
                        // Manual Path Selection
                        VStack(alignment: .leading, spacing: 10) {
                            Label("model_path", systemImage: "folder.fill")
                                .font(.system(.subheadline, design: .rounded).bold())
                            
                            HStack(spacing: 12) {
                                HStack {
                                    Image(systemName: "doc.text.fill")
                                        .foregroundColor(.blue.opacity(0.7))
                                    
                                    Text(settings.modelPath.isEmpty ? String(localized: "not_selected") : URL(fileURLWithPath: settings.modelPath).lastPathComponent)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .font(.system(.subheadline, design: .rounded))
                                        .foregroundColor(settings.modelPath.isEmpty ? .secondary : .blue)
                                        .fontWeight(.medium)
                                    
                                    Spacer()
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 38)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.05), lineWidth: 1))
                                
                                Button(action: { selectModel() }) {
                                    Text("select_button")
                                        .font(.system(.subheadline, design: .rounded).bold())
                                        .padding(.horizontal, 12)
                                        .frame(height: 38)
                                }
                                .buttonStyle(.bordered)
                            }
                            
                            if !settings.modelPath.isEmpty {
                                Button(action: {
                                    let url = URL(fileURLWithPath: settings.modelPath)
                                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
                                }) {
                                    Label("reveal_in_finder", systemImage: "magnifyingglass")
                                        .font(.system(.subheadline, design: .rounded))
                                }
                                .buttonStyle(.plain)
                                .foregroundColor(.secondary)
                                .padding(.leading, 4)
                            }
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.05)))
                        
                        Divider()
                        
                        // Download Section
                        let modelExists = !settings.modelPath.isEmpty && FileManager.default.fileExists(atPath: settings.modelPath)
                        
                        if downloader.isDownloading {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(downloader.statusMessage)
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(String(format: "%.1f%%", downloader.progress * 100))
                                        .font(.subheadline.monospacedDigit().bold())
                                        .foregroundColor(.palestineGreen)
                                }
                                
                                ProgressView(value: downloader.progress)
                                    .progressViewStyle(.linear)
                                    .tint(.palestineGreen)
                            }
                        } else {
                            // License & Disclaimer Notice Block
                            VStack(alignment: .leading, spacing: 8) {
                                Text("settings_license_title")
                                    .font(.system(.subheadline, design: .rounded).bold())
                                    .foregroundColor(.palestineRed)
                                
                                Text("settings_license_description")
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                
                                Toggle(isOn: $isLicenseAgreed) {
                                    Text("settings_license_agree_toggle")
                                        .font(.system(.subheadline, design: .rounded).bold())
                                }
                                .toggleStyle(.checkbox)
                                .tint(.palestineGreen)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.palestineRed.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.palestineRed.opacity(0.15), lineWidth: 1))
                            .padding(.bottom, 4)

                            if modelExists {
                                Button(action: {
                                    downloader.downloadModel { path in
                                        settings.modelPath = path
                                    }
                                }) {
                                    Label("reinstall_model_btn", systemImage: "arrow.clockwise.circle")
                                        .font(.system(.subheadline, design: .rounded).bold())
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 38)
                                }
                                .buttonStyle(.bordered)
                                .tint(.secondary)
                                .disabled(downloader.isDownloading || !isLicenseAgreed)
                            } else {
                                Button(action: {
                                    downloader.downloadModel { path in
                                        settings.modelPath = path
                                    }
                                }) {
                                    Label("download_model_btn", systemImage: "arrow.down.circle")
                                        .font(.system(.subheadline, design: .rounded).bold())
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 38)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.palestineGreen)
                                .disabled(downloader.isDownloading || !isLicenseAgreed)
                            }
                        }
                        
                        if let error = downloader.errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.palestineRed)
                                .padding(8)
                                .background(Color.palestineRed.opacity(0.1))
                                .cornerRadius(6)
                        }
                        
                        Divider()
                            .padding(.vertical, 4)
                        
                        // MARK: - Peripheral Outpaint Model Section (Stable Diffusion 1.5)
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 12) {
                                Image(systemName: "photo.badge.plus")
                                    .font(.title2)
                                    .foregroundColor(.indigo)
                                    .frame(width: 32)
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("settings_sd_model_title")
                                        .font(.headline)
                                    
                                    let sdModelExists = settings.isSDInpaintModelInstalled
                                    Text(sdModelExists ? "sd_model_installed" : "sd_model_not_installed")
                                        .font(.subheadline.bold())
                                        .foregroundColor(sdModelExists ? .palestineGreen : .palestineRed)
                                }
                            }
                            
                            Text("settings_sd_model_desc")
                                .font(.system(.subheadline, design: .rounded))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            
                            // Manual Path Selection
                            VStack(alignment: .leading, spacing: 10) {
                                Label("model_path", systemImage: "folder.fill")
                                    .font(.system(.subheadline, design: .rounded).bold())
                                
                                HStack(spacing: 12) {
                                    HStack {
                                        Image(systemName: "folder.badge.gearshape")
                                            .foregroundColor(.blue.opacity(0.7))
                                        
                                        let displayPath = settings.sdInpaintModelPath.isEmpty ? CoreMLSDInpaintRunner.defaultModelsDirectory.path : settings.sdInpaintModelPath
                                        Text(URL(fileURLWithPath: displayPath).lastPathComponent)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                            .font(.system(.subheadline, design: .rounded))
                                            .foregroundColor(.blue)
                                            .fontWeight(.medium)
                                        
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12)
                                    .frame(height: 38)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.05), lineWidth: 1))
                                    
                                    Button(action: { selectSDModel() }) {
                                        Text("select_button")
                                            .font(.system(.subheadline, design: .rounded).bold())
                                            .padding(.horizontal, 12)
                                            .frame(height: 38)
                                    }
                                    .buttonStyle(.bordered)
                                }
                                
                                let effectivePath = settings.sdInpaintModelPath.isEmpty ? CoreMLSDInpaintRunner.defaultModelsDirectory.path : settings.sdInpaintModelPath
                                if FileManager.default.fileExists(atPath: effectivePath) {
                                    Button(action: {
                                        let url = URL(fileURLWithPath: effectivePath)
                                        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
                                    }) {
                                        Label("reveal_in_finder", systemImage: "magnifyingglass")
                                            .font(.system(.subheadline, design: .rounded))
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundColor(.secondary)
                                    .padding(.leading, 4)
                                }
                            }
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.05)))
                            
                            // Download Section for SD 1.5
                            if sdDownloader.isDownloading {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(sdDownloader.statusMessage)
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Text(String(format: "%.1f%%", sdDownloader.progress * 100))
                                            .font(.subheadline.monospacedDigit().bold())
                                            .foregroundColor(.indigo)
                                    }
                                    
                                    ProgressView(value: sdDownloader.progress)
                                        .progressViewStyle(.linear)
                                        .tint(.indigo)
                                }
                            } else {
                                let sdModelExists = settings.isSDInpaintModelInstalled
                                if sdModelExists {
                                    Button(action: {
                                        sdDownloader.downloadModel { path in
                                            settings.sdInpaintModelPath = path
                                        }
                                    }) {
                                        Label("reinstall_sd_model_btn", systemImage: "arrow.clockwise.circle")
                                            .font(.system(.subheadline, design: .rounded).bold())
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 38)
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(.secondary)
                                    .disabled(sdDownloader.isDownloading)
                                } else {
                                    Button(action: {
                                        sdDownloader.downloadModel { path in
                                            settings.sdInpaintModelPath = path
                                        }
                                    }) {
                                        Label("download_sd_model_btn", systemImage: "arrow.down.circle")
                                            .font(.system(.subheadline, design: .rounded).bold())
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 38)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.indigo)
                                    .disabled(sdDownloader.isDownloading)
                                }
                            }
                            
                            if let error = sdDownloader.errorMessage {
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.palestineRed)
                                    .padding(8)
                                    .background(Color.palestineRed.opacity(0.1))
                                    .cornerRadius(6)
                            }
                        }
                        .padding(12)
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
    
    private func selectModel() {
        selectOptionalModel { settings.modelPath = $0 }
    }
    
    private func selectSDModel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "select_button")
        
        if panel.runModal() == .OK, let url = panel.url {
            settings.sdInpaintModelPath = url.path
        }
    }
    
    private func selectOptionalModel(onSelect: (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [
            UTType(filenameExtension: "mlpackage")!,
            UTType(filenameExtension: "mlmodelc")!,
            UTType(filenameExtension: "mlmodel")!
        ]
        
        if panel.runModal() == .OK, let url = panel.url {
            onSelect(url.path)
        }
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
                                Text("S")
                                    .font(.system(size: 64, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                            )
                    }
                }
                
                // App Title & Subtitle
                VStack(spacing: 8) {
                    HStack(spacing: 0) {
                        Text("Splat")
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
                    Text("Version 2.0.0 (2.0.0)")
                        .font(.system(.body, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundColor(colorScheme == .dark ? .white.opacity(0.95) : .primary)
                    
                    Text("Apple Silicon Native | Powered by SHARP")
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
                Text("© 2026 SplatStereo Project. All rights reserved.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .padding(28)
        }
        .frame(width: 520, height: 380)
    }
}

