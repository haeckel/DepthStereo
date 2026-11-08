# UI/UX Design System & Custom Components Catalog

This reference provides the canonical SwiftUI / AppKit hybrid UI components used in **DepthStereo** and **SplatStereo**.

---

## 1. Semantic Color Extensions

Assign consistent functional colors across toolbar navigation icons, inspector headers, slider tints, and grid selectors:

```swift
import SwiftUI

extension Color {
    // Primary Brand & Status Colors
    static let studioEmerald = Color(red: 0.0, green: 0.48, blue: 0.24)   // #007A3D
    static let studioCrimson = Color(red: 0.81, green: 0.07, blue: 0.15)  // #CE1126

    // Inspector Section Semantic Colors
    static let darkBlue = Color(red: 0.0, green: 0.3, blue: 0.75)         // ⌘1: Viewer & Display
    static let keyframePurple = Color(red: 0.45, green: 0.3, blue: 0.9)   // ⌘2: Camera, Depth & Geometry
    static let motionPink = Color(red: 0.8, green: 0.25, blue: 0.6)       // ⌘3: Motion & Optics
    static let videoTeal = studioEmerald                                  // ⌘4: Export & Output
    static let brightGold = studioCrimson                                 // Alerts & Highlights

    // Luminous / Glow Variants for Dark UI
    static let brightBlue = Color(red: 0.4, green: 0.8, blue: 1.0)
    static let brightPurple = Color(red: 0.75, green: 0.65, blue: 1.0)
    static let brightPink = Color(red: 0.95, green: 0.5, blue: 0.8)
    static let brightTeal = Color(red: 0.0, green: 0.8, blue: 0.4)
}
```

---

## 2. Accessibility Font Scaling (`useLargeTextMode`)

Support 1.2x UI text magnification across the entire inspector and settings window:

```swift
import SwiftUI

extension Font {
    static func appSystem(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default, isLarge: Bool = false) -> Font {
        let scale: CGFloat = isLarge ? 1.2 : 1.0
        return .system(size: size * scale, weight: weight, design: design)
    }

    static func baseSize(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 26
        case .title: return 22
        case .title2: return 19
        case .title3: return 17
        case .headline: return 15
        case .body: return 13
        case .callout: return 12
        case .subheadline: return 11
        case .footnote: return 10
        case .caption: return 9
        case .caption2: return 8
        @unknown default: return 13
        }
    }
}
```

---

## 3. Parameter Control Trio (`Slider` + `ResetButton` + `NumericInput`)

Every continuous parameter in the inspector should follow this exact layout:

```swift
struct ResetButton: View {
    let isModified: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(isModified ? .blue : .secondary.opacity(0.3))
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isModified ? Color.blue.opacity(0.1) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .disabled(!isModified)
        .help("デフォルト値にリセット")
    }
}

struct NumericInput: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var format: String = "%.2f"
    var width: CGFloat = 58
    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("", text: $textValue)
            .focused($isFocused)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .multilineTextAlignment(.trailing)
            .textFieldStyle(.roundedBorder)
            .frame(width: width)
            .onAppear {
                textValue = String(format: format, value)
            }
            .onChange(of: value) { _, newValue in
                if !isFocused {
                    textValue = String(format: format, newValue)
                }
            }
            .onSubmit {
                commitValue()
                isFocused = false
            }
            .onExitCommand {
                textValue = String(format: format, value)
                isFocused = false
            }
    }

    private func commitValue() {
        if let parsed = Double(textValue) {
            value = min(max(parsed, range.lowerBound), range.upperBound)
        }
        textValue = String(format: format, value)
    }
}
```

---

## 4. Frosted Glass HUD Tooltip (`CustomTooltipModifier`)

Replaces slow native tooltips with a fast (0.2s), non-overlapping HUD popover:

```swift
import AppKit
import SwiftUI

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct TooltipView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                VisualEffectView(material: .hudWindow, blendingMode: .withinWindow)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
            )
            .foregroundColor(.white)
            .fixedSize()
    }
}

struct CustomTooltipModifier: ViewModifier {
    let text: String
    let delay: Double
    var offsetY: CGFloat = 48
    @State private var isHovering = false
    @State private var showTooltip = false
    @State private var timer: Timer?

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                isHovering = hovering
                if hovering {
                    timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
                        if isHovering {
                            withAnimation(.easeOut(duration: 0.15)) {
                                showTooltip = true
                            }
                        }
                    }
                } else {
                    timer?.invalidate()
                    timer = nil
                    withAnimation(.easeIn(duration: 0.1)) {
                        showTooltip = false
                    }
                }
            }
            .overlay(
                Group {
                    if showTooltip {
                        TooltipView(text: text)
                            .offset(y: offsetY)
                    }
                },
                alignment: .top
            )
            .zIndex(showTooltip ? 100 : 0)
    }
}

extension View {
    func customTooltip(_ text: String, delay: Double = 0.2, offsetY: CGFloat = 48) -> some View {
        self.modifier(CustomTooltipModifier(text: text, delay: delay, offsetY: offsetY))
    }
}
```

---

## 5. Interactive Inspector Grid Button (`InspectorGridButton`)

Used for aspect ratio selectors, display mode selectors, and preset buttons with spring hover animations:

```swift
struct InspectorGridButton: View {
    let title: String
    let iconName: String
    let isSelected: Bool
    let colorTheme: LinearGradient
    let shadowColor: Color
    let strokeColor: Color
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: iconName)
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 20, height: 18)

                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(isSelected ? .white : .primary)
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(colorTheme)
                        .shadow(color: shadowColor.opacity(0.35), radius: 3, x: 0, y: 1.5)
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.primary.opacity(isHovered ? 0.08 : 0.04))
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? strokeColor : Color.clear, lineWidth: 1.2)
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.03 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: isHovered)
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: isSelected)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
```
