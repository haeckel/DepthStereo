import SwiftUI
import AppKit
import UniformTypeIdentifiers

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Disable automatic window restoration to prevent macOS from caching GPU textures in HydraRenderingService
        NSApplication.shared.isAutomaticCustomizeTouchBarMenuItemEnabled = false
        // Disable persistent state
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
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

@main
struct SplatStereoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.openWindow) private var openWindow

    init() {
        // Disable automatic window tabbing (tab bar)
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    
    var body: some Scene {
        Window("SplatStereo", id: "main") {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)

        WindowGroup("SplatStereo Help", id: "help") {
            let locale = Locale.current
            let isJapanese = locale.language.languageCode?.identifier == "ja"
            HelpView(isJapanese: isJapanese)
        }
        .defaultSize(width: 800, height: 600)
        .handlesExternalEvents(matching: [])

        Settings {
            AppSettingsView()
        }




        .commands {
            SidebarCommands()
            TextEditingCommands()
            
            CommandGroup(replacing: .newItem) {
                Button("menu_new_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerNewProject"), object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!settings.isModelLoaded)
                
                Button("menu_load_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerLoadProject"), object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
                
                Divider()
                
                Button("menu_save_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProject"), object: nil)
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!settings.isModelLoaded)
                
                Button("menu_save_project_as") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProjectAs"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!settings.isModelLoaded)
                
                Button("menu_save_project_copy") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerSaveProjectCopy"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(!settings.isModelLoaded)
                
                Button("menu_revert_project") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerRevertProject"), object: nil)
                }
                .keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(0xF70F)!)), modifiers: [])
                .disabled(!settings.isModelLoaded)
                
                Divider()
                
                Button("menu_open_3dgs") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerOpen"), object: nil)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(settings.isModelLoaded)
                
                Button("menu_generate_3dgs") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerGeneration"), object: nil)
                }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(settings.isModelLoaded)
                
                Divider()
                
                Button("menu_export_video") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerExport"), object: nil)
                }
                .keyboardShortcut("e", modifiers: .command)
                
                Button("menu_save_snapshot") {
                    NotificationCenter.default.post(name: NSNotification.Name("SaveImage"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .option, .shift])
                
                Divider()
                
                Button("menu_batch_generate") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerBatch"), object: nil)
                }
                .keyboardShortcut("b", modifiers: .command) // New shortcut for batch
            }
            
            CommandGroup(after: .sidebar) {
                Button("menu_reset_display") {
                    NotificationCenter.default.post(name: NSNotification.Name("ResetView"), object: nil)
                }
                . keyboardShortcut("r", modifiers: .command)
                
                Button("menu_toggle_fullscreen") {
                    NotificationCenter.default.post(name: NSNotification.Name("ToggleFullScreen"), object: nil)
                }
                .keyboardShortcut("f", modifiers: .command)
                
                Divider()

                Toggle("show_timeline", isOn: $settings.isShowingTimeline)
                    .keyboardShortcut("t", modifiers: .command)
                
                Divider()
                
                Picker("stereo_mode", selection: $settings.stereoMode) {
                    Text("stereo_sbs").tag(0)
                    Text("stereo_lrrl").tag(1)
                    Text("stereo_dubois").tag(2)
                    Text("stereo_color_anaglyph").tag(3)
                    Text("stereo_gray_anaglyph").tag(4)
                    Text("stereo_interlaced").tag(5)
                    Text("stereo_2d").tag(6)
                }
                
                Picker("aspect_ratio", selection: $settings.displayMode) {
                    Text("aspect_native").tag(0)
                    Text("aspect_16_9").tag(1)
                    Text("aspect_4_3").tag(2)
                    Text("aspect_1_1").tag(3)
                    Text("aspect_5_6").tag(4)
                }
            }
            
            CommandMenu("menu_controls") {
                Button("menu_swap_lr") {
                    settings.isSwapped.toggle()
                }
                .keyboardShortcut("x", modifiers: [])
                
                Divider()
                
                Button("menu_increase_focus") {
                    settings.focus = min(100.0, settings.focus + 0.1)
                }
                .keyboardShortcut("]", modifiers: .command)
                
                Button("menu_decrease_focus") {
                    settings.focus = max(-100.0, settings.focus - 0.1)
                }
                .keyboardShortcut("[", modifiers: .command)
                
                Divider()
                
                Button("menu_increase_depth") {
                    settings.depth = min(200, settings.depth + 5)
                }
                .keyboardShortcut("]", modifiers: [.command, .option])
                
                Button("menu_decrease_depth") {
                    settings.depth = max(0, settings.depth - 5)
                }
                .keyboardShortcut("[", modifiers: [.command, .option])
                
                Divider()
                
                Button("menu_reset_roll") {
                    NotificationCenter.default.post(name: NSNotification.Name("ResetRoll"), object: nil)
                }
                .keyboardShortcut("0", modifiers: .command)
                
                Divider()
                
                Button("menu_zoom_in") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerZoomIn"), object: nil)
                }
                .keyboardShortcut("+", modifiers: .command)
                
                Button("menu_zoom_out") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerZoomOut"), object: nil)
                }
                .keyboardShortcut("-", modifiers: .command)
                
                Divider()
                
                Button("menu_toggle_preview") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerPreview"), object: nil)
                }
                .keyboardShortcut("p", modifiers: .command)
                
                Divider()
                
                Button("menu_show_all") {
                    NotificationCenter.default.post(name: NSNotification.Name("NavigateAll"), object: nil)
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                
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
            }
            
            CommandMenu("menu_keyframe") {
                Button("menu_add_keyframe") {
                    NotificationCenter.default.post(name: NSNotification.Name("AddKeyframe"), object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
                
                Button("menu_update_keyframe") {
                    NotificationCenter.default.post(name: NSNotification.Name("TriggerUpdateKeyframe"), object: nil)
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])
            }
            
            CommandGroup(replacing: .help) {
                Button("menu_help") {
                    openWindow(id: "help")
                }
            }
        }
    }
}

struct AppSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var downloader = ModelDownloader()
    
    var body: some View {
        TabView {
            // General Tab
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("zoom_sensitivity_label \(settings.zoomSensitivity, specifier: "%.1f")")
                            .font(.system(.headline, design: .rounded))
                        
                        Slider(value: $settings.zoomSensitivity, in: 0.1...2.0, step: 0.1)
                            .tint(.blue)
                        
                        Text("Zoom sensitivity affects how responsive the mouse wheel and trackpad are when zooming in the 3D viewer.")
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 8)
                }
            }
            .tabItem {
                Label("settings_general", systemImage: "gearshape")
            }
            .padding(24)
            
            // AI Model Tab
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            Image(systemName: "cpu")
                                .font(.title2)
                                .foregroundColor(.blue)
                                .frame(width: 32)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("settings_model")
                                    .font(.headline)
                                
                                let modelExists = !settings.modelPath.isEmpty && FileManager.default.fileExists(atPath: settings.modelPath)
                                Text(modelExists ? "model_installed" : "model_not_installed")
                                    .font(.caption)
                                    .foregroundColor(modelExists ? .green : .red)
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
                                        .font(.system(.caption, design: .rounded))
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
                                        .font(.system(.caption, design: .rounded).bold())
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
                                        .font(.system(.caption2, design: .rounded))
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
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(String(format: "%.1f%%", downloader.progress * 100))
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.blue)
                                }
                                
                                ProgressView(value: downloader.progress)
                                    .progressViewStyle(.linear)
                                    .tint(.blue)
                            }
                        } else {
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
                                .disabled(downloader.isDownloading)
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
                                .tint(.blue)
                                .disabled(downloader.isDownloading)
                            }
                        }
                        
                        if let error = downloader.errorMessage {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(8)
                                .background(Color.red.opacity(0.1))
                                .cornerRadius(6)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .tabItem {
                Label("settings_model", systemImage: "sparkles.rectangle.stack")
            }
            .padding(24)
        }
        .frame(width: 500, height: 420) // Increased height to accommodate path selection
    }
    
    private func selectModel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [
            UTType(filenameExtension: "mlpackage")!,
            UTType(filenameExtension: "mlmodelc")!,
            UTType(filenameExtension: "mlmodel")!
        ]
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                settings.modelPath = url.path
            }
        }
    }
}

