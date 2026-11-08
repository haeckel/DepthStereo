---
name: macos-studio-app-standard
description: >-
  Designs and scaffolds professional Apple Silicon native macOS creative studio
  applications inheriting the DepthStereo / SplatStereo UI/UX design system and
  SwiftUI + AppKit + Metal architecture. Use when initializing a new macOS app
  boilerplate, implementing Dark-First studio UI components (ResetButton,
  NumericInput, CustomTooltip, InspectorGridButton, AboutView, HelpView),
  structuring AppSettings / MenuModel state synchronization, or setting up
  on-demand Core ML model management.
---

# macOS Studio App Standard (DepthStereo / SplatStereo Design & Architecture)

## Overview

This skill codifies the UI/UX design system and SwiftUI + AppKit + Metal software architecture established in the **DepthStereo** (and **SplatStereo / SHARP**) macOS creative studio applications. It provides:

1. **Automated Boilerplate Scaffolding (`scripts/scaffold_macos_studio.py`)**: Generates a complete project foundation including Dark-First SwiftUI app entry points, `AppSettings` state management with 1.2x accessibility font scaling, reusable studio UI components, offline HTML help viewers, `build_dmg.sh`, and an Obsidian-themed `website/` + `docs/` directory structure.
2. **UI/UX Design Rules & Component Catalog ([`references/ui_components_catalog.md`](./references/ui_components_catalog.md))**: Ready-to-use Swift implementations for semantic category color coding, 3-part parameter rows (`Slider` + `ResetButton` + `NumericInput`), custom vector icons, HUD gauges, frosted glass tooltips (`CustomTooltipModifier`), and interactive onboarding landing views.
3. **SwiftUI + AppKit + Metal Architecture Patterns ([`references/swiftui_metal_architecture.md`](./references/swiftui_metal_architecture.md))**: Reference patterns for `AppDelegate` (`darkAqua` enforcement, window restoration lock, GPU cleanup on termination), `MenuModel` Combine synchronization, `ViewParams` Single Source of Truth, and BYOM (Bring Your Own Model) 100% memory reclamation.

## Dependencies

- **`uv`**: Required to run `scripts/scaffold_macos_studio.py` via `uv run` without environment pollution.

## Quick Start

To initialize a new macOS studio application boilerplate in `/path/to/NewApp`:

```bash
uv run .agents/skills/macos-studio-app-standard/scripts/scaffold_macos_studio.py init-boilerplate \
  --app-name "MyStudioApp" \
  --bundle-id "jp.p-media.MyStudioApp" \
  --project-ext "mproj" \
  --accent-hex "#10B981" \
  --target-dir "/path/to/NewApp" \
  --output "/tmp/scaffold_manifest.json"
```

## Utility Scripts

### 1. `init-boilerplate`

Scaffolds a full macOS creative studio repository structure (`<AppName>/`, `website/`, `docs/`, `build_dmg.sh`) and writes a JSON manifest of all created files to `--output`.

```bash
uv run .agents/skills/macos-studio-app-standard/scripts/scaffold_macos_studio.py init-boilerplate \
  --app-name "PrismStudio" \
  --bundle-id "jp.p-media.PrismStudio" \
  --project-ext "prism" \
  --accent-hex "#10B981" \
  --target-dir "/path/to/PrismStudio" \
  --output "/path/to/manifest.json"
```

**Arguments:**
- `--app-name` (required): Application name (used for Swift structs, window titles, and folder names).
- `--bundle-id` (required): macOS bundle identifier (e.g., `jp.p-media.PrismStudio`).
- `--project-ext` (required): Custom project file extension without a leading dot (e.g., `dstereo`).
- `--accent-hex` (optional, default `#10B981`): Primary brand signature color hex code.
- `--target-dir` (required): Directory where the boilerplate files will be generated.
- `--overwrite` (optional flag): Overwrite existing files if present.
- `--output` (required): File path where the JSON execution summary is written.

### 2. `export-ui-components`

Extracts the standalone `StudioUIComponents.swift` file (containing semantic `Color` extensions, `ResetButton`, `NumericInput`, `CustomTooltipModifier`, `VisualEffectView`, `InspectorGridButton`, and `GuideItemButton`) into an existing macOS Xcode project.

```bash
uv run .agents/skills/macos-studio-app-standard/scripts/scaffold_macos_studio.py export-ui-components \
  --dest-file "/path/to/ExistingProject/Sources/StudioUIComponents.swift" \
  --output "/path/to/export_result.json"
```

## Core Design & Architecture Guidelines

When designing or modifying UI and architecture in a macOS studio project, always follow these rules:

1. **Dark-First Appearance & Window Discipline**:
   - Force `NSApp.appearance = NSAppearance(named: .darkAqua)` in `AppDelegate.applicationDidFinishLaunching` and apply `.preferredColorScheme(.dark)` to all SwiftUI scenes (`main`, `help`, `about`, `Settings`).
   - Disable automatic window tabbing (`NSWindow.allowsAutomaticWindowTabbing = false`) and window state restoration (`NSQuitAlwaysKeepsWindows = false`).
2. **Semantic Color Coding Across Toolbar & Inspector**:
   - Assign distinct theme colors to each functional section (e.g., Blue for Viewer `⌘1`, Purple for Camera/Depth `⌘2`, Pink for Motion `⌘3`, Green/Teal for Export `⌘4`) and apply matching `.tint()` and selection gradients across toolbar navigation buttons, section headers, and sliders.
   - Read [`references/ui_components_catalog.md`](./references/ui_components_catalog.md) for the exact component implementations.
3. **3-Part Parameter Controls & Accessibility**:
   - Pair every continuous parameter slider with a `ResetButton` (enabled and highlighted in blue only when `abs(value - default) > epsilon`) and a `NumericInput` (commits and defocuses on `Return`, cancels on `Esc`).
   - Use `.appSemanticFont(...)` / `Font.appSystem(...)` so all typography scales by `1.2x` when `AppSettings.shared.useLargeTextMode` is enabled.
4. **SwiftUI + Metal + Core ML Architecture**:
   - Centralize persistent settings in `AppSettings.shared` (`@AppStorage` + `@Published`) and mirror active flags into `MenuModel` via Combine so menu items disable cleanly during rendering, playback, or inference.
   - Store on-demand AI models in `~/Library/Application Support/<AppName>/Models/` and unload them immediately after inference when `releaseAIModelsAfterGeneration` (default `true`) is active.
   - Read [`references/swiftui_metal_architecture.md`](./references/swiftui_metal_architecture.md) for detailed implementation templates.

## Common Mistakes

1. **Using native `.help()` for critical toolbar buttons**: Standard macOS tooltips have a long hover delay and can be clipped by window edges. Use `.customTooltip("Label (⌘1)")` (`CustomTooltipModifier`) with `VisualEffectView(material: .hudWindow)` for instant 0.2s feedback.
2. **Allowing drag-and-drop while modal sheets are open**: On macOS Sonoma+, active `.dropDestination` handlers on background views can conflict with sheets. Always gate `.dropDestination` and `.allowsHitTesting(!isAnySheetPresented)` when modal sheets are active.
3. **Breaking backward compatibility in project JSON files**: Never use bare `container.decode(...)` for newly added `Bookmark` or `ProjectSettings` properties. Always use `container.decodeIfPresent(...) ?? defaultValue` so older `.dstereo` / project files open without decoding errors.
