# SwiftUI + AppKit + Metal Studio Architecture Guide

This reference details the core architectural patterns from **DepthStereo** and **SplatStereo** for building responsive, zero-leak Apple Silicon native creative applications.

---

## 1. AppDelegate & Scene Configuration (`<AppName>App.swift`)

### Key Rules
- **Force Dark Aqua Appearance**: Set `NSApp.appearance = NSAppearance(named: .darkAqua)` in `applicationDidFinishLaunching` so system sheets, file panels, and popovers match the dark studio canvas.
- **Disable Window Tabbing & Restoration**: Set `NSWindow.allowsAutomaticWindowTabbing = false` and `NSQuitAlwaysKeepsWindows = false`.
- **Safe Termination & GPU Resource Flush**: Guard unsaved changes (`isDirty`) in `applicationShouldTerminate` and allow `0.5s` (`terminateLater`) after posting `NSApplication.willTerminateNotification` so Metal buffers flush cleanly without driver crashes.

```swift
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApplication.shared.isAutomaticCustomizeTouchBarMenuItemEnabled = false
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if AppSettings.shared.isDirty && AppSettings.shared.isDocumentLoaded {
            NotificationCenter.default.post(name: NSNotification.Name("TriggerQuitCheck"), object: nil)
            return .terminateCancel
        }
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
```

---

## 2. State Management & Reactive Menu Synchronization

- **`AppSettings.shared`**: Singleton `ObservableObject` combining `@AppStorage` for persistent preferences and `@Published` for runtime state (`isDocumentLoaded`, `isDirty`, `isProcessing`, `isExporting`, `canUndo`, `canRedo`).
- **`MenuModel`**: Subscribes to `AppSettings.shared` via Combine `.removeDuplicates().assign(to:)` so SwiftUI `.commands` menu items dynamically enable/disable without race conditions.
- **Versioned Default Migrations**: When changing default parameter values in a new app version, use a versioned `UserDefaults` boolean key (e.g., `didMigrateDefaults_v1`) in `init()` so existing users receive the new defaults once without losing subsequent customizations.

---

## 3. MetalKit (`MTKView`) Rendering Discipline

1. **Autoreleasepool Protection**: Wrap every `draw(in view: MTKView)` frame in `autoreleasepool { ... }` to prevent `MTLCommandBuffer` and intermediate drawable retention across frames.
2. **Glitch-Free Scene Activation**: When loading a new 3D mesh, depth map, or point cloud, gate rendering behind a `hasCompletedFirstPrepare` flag until the initial camera pose and GPU buffers are completely uploaded. Never render uninitialized or unsorted buffers on the first frame.
3. **Explicit Resource Destruction on Model Switch**: Before loading a new asset, explicitly release previous `MTLBuffer` / `MTLTexture` pools and cancel any background compute tasks.
4. **Aspect Ratio Preservation**: Support `Original` (source image width/height), `Fit` (letterboxed), and `Fill` (cropped) viewport modes so window resizing never stretches image geometry.

---

## 4. On-Demand Core ML Model Management (BYOM & 100% Memory Return)

1. **Unified Application Support Directory**:
   Store all downloaded `.mlpackage` / `.mlmodelc` models in:
   `~/Library/Application Support/<AppName>/Models/`
   Always provide a "Reveal Models Folder in Finder" button in the Settings window (`NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: modelsDir.path)`).
2. **Zero Resident Memory by Default (`releaseAIModelsAfterGeneration`)**:
   - Default `releaseAIModelsAfterGeneration` to `true`.
   - Immediately after Core ML inference completes, set the `MLModel` reference to `nil` (or terminate the isolated helper subprocess) so macOS reclaims 100% of Neural Engine / GPU memory.
   - Provide a toggle in `Settings > AI Models` for users who prefer keeping models resident during batch processing, alongside a manual "Release AI Models Now" button.

---

## 5. Custom Project Format & Quick Look Thumbnail Extension

1. **Backward-Compatible JSON Schema**:
   - Define a custom UTType (e.g., `com.okano.<appname>.project`) in `Info.plist`.
   - Embed a lightweight base64/Data preview thumbnail in the first bookmark/state entry.
   - Decode all properties using `decodeIfPresent` with sensible defaults.
2. **Thread-Safe `QLThumbnailProvider`**:
   - Decode the embedded thumbnail via `CGImageSourceCreateWithData` (never `NSImage` on background threads).
   - Draw the preview into the `QLThumbnailReply` `CGContext` and overlay a circular brand-colored badge with 2-letter monogram text via `CoreText` (`CTLineDraw`) in the bottom-right corner.
