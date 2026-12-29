//
//  LCPlusWindowSettings.swift — LiveContainer Plus
//  Settings for snapping, windows, their style and the dock.
//
import SwiftUI
import UIKit

// MARK: - Snapping

@available(iOS 16.0, *)
struct LCPlusSnapSettings: View {
    @AppStorage("LCPlusSnapStrength", store: LCUtils.appGroupUserDefault) private var strength = 12.0
    @AppStorage("LCPlusSnapWindows", store: LCUtils.appGroupUserDefault) private var windows = true
    @AppStorage("LCPlusSnapMid", store: LCUtils.appGroupUserDefault) private var center = true
    @AppStorage("LCPlusSmartSnap", store: LCUtils.appGroupUserDefault) private var fractions = true
    @AppStorage("LCPlusSnapGrid", store: LCUtils.appGroupUserDefault) private var grid = 0
    @AppStorage("LCPlusSnapCols", store: LCUtils.appGroupUserDefault) private var cols = 3
    @AppStorage("LCPlusSnapRows", store: LCUtils.appGroupUserDefault) private var rows = 2

    var body: some View {
        List {
            Section {
                LCPlusSlider(title: "Strength", value: $strength, range: 0...32, step: 1) { $0 == 0 ? "Off" : "\(Int($0)) pt" }
                Toggle("Other windows", isOn: $windows)
                Toggle("Screen center", isOn: $center)
                Toggle("Halves, thirds and quarters", isOn: $fractions)
            } header: {
                Text("Magnet")
            }
            Section {
                Picker("Grid", selection: $grid) {
                    Text("Off").tag(0)
                    Text("2 × 1").tag(1)
                    Text("3 × 1").tag(2)
                    Text("4 × 1").tag(3)
                    Text("2 × 2").tag(4)
                    Text("3 × 3").tag(5)
                    Text("4 × 4").tag(6)
                    Text("Custom").tag(7)
                }
                if grid == 7 {
                    Stepper("Columns: \(cols)", value: $cols, in: 1...8)
                    Stepper("Rows: \(rows)", value: $rows, in: 1...8)
                }
            } header: {
                Text("Fixed grid")
            }
            LCPlusDropSection()
            LCPlusSnapBarSection()
            LCPlusFeedbackSection()
        }
        .lcPlusSettingsPage("Snapping")
    }
}

@available(iOS 16.0, *)
private struct LCPlusDropSection: View {
    @AppStorage("LCPlusEdgeDrop", store: LCUtils.appGroupUserDefault) private var edges = true
    @AppStorage("LCPlusCornerDrop", store: LCUtils.appGroupUserDefault) private var corners = true
    @AppStorage("LCPlusTopEdge", store: LCUtils.appGroupUserDefault) private var top = 0
    @AppStorage("LCPlusFillFree", store: LCUtils.appGroupUserDefault) private var fill = true
    @AppStorage("LCPlusSwap", store: LCUtils.appGroupUserDefault) private var swap = true
    @AppStorage("LCPlusFlick", store: LCUtils.appGroupUserDefault) private var flick = true
    @AppStorage("LCPlusRestoreSize", store: LCUtils.appGroupUserDefault) private var restore = true

    var body: some View {
        Section {
            Toggle("Snap at screen edges", isOn: $edges)
            if edges {
                Toggle("Quarters at the corners", isOn: $corners)
                Picker("Top edge", selection: $top) {
                    Text("Automatic").tag(0)
                    Text("Full screen").tag(1)
                    Text("Top half").tag(2)
                    Text("Off").tag(3)
                }
                Toggle("Fill the free space", isOn: $fill)
            }
            Toggle("Flick to snap", isOn: $flick)
            Toggle("Swap snapped windows", isOn: $swap)
            Toggle("Restore size when dragged away", isOn: $restore)
        } header: {
            Text("Drag and drop")
        }
    }
}

@available(iOS 16.0, *)
private struct LCPlusSnapBarSection: View {
    @AppStorage("LCPlusSnapBar", store: LCUtils.appGroupUserDefault) private var enabled = true
    // Halves both ways, thirds both ways, two thirds + one third, main + stack, quarters, 3 × 3, 4 × 4
    @AppStorage("LCPlusSnapBarLayouts", store: LCUtils.appGroupUserDefault) private var layouts = 0x6DF

    var body: some View {
        Section {
            Toggle("Snap bar while dragging", isOn: $enabled)
            if enabled {
                ForEach(0..<LCPlusWindows.layoutCount(), id: \.self) { index in
                    Toggle(isOn: binding(index)) {
                        HStack(spacing: 14) {
                            Image(uiImage: LCPlusWindows.layoutImage(index))
                                .foregroundColor(Color(LCPlusAccentColor()))
                                .frame(width: 52)
                            Text(LCPlusWindows.layoutName(index))
                        }
                    }
                }
            }
        } header: {
            Text("Snap bar")
        }
    }

    private func binding(_ index: Int) -> Binding<Bool> {
        Binding(
            get: { layouts & (1 << index) != 0 },
            set: { on in layouts = on ? layouts | (1 << index) : layouts & ~(1 << index) }
        )
    }
}

@available(iOS 16.0, *)
private struct LCPlusFeedbackSection: View {
    @AppStorage("LCPlusGuides", store: LCUtils.appGroupUserDefault) private var guides = true
    @AppStorage("LCPlusReadout", store: LCUtils.appGroupUserDefault) private var readout = true
    @AppStorage("LCPlusHaptics", store: LCUtils.appGroupUserDefault) private var haptics = true

    var body: some View {
        Section {
            Toggle("Guide lines", isOn: $guides)
            Toggle("Size while resizing", isOn: $readout)
            Toggle("Haptics", isOn: $haptics)
        } header: {
            Text("Feedback")
        }
    }
}

// MARK: - Windows

@available(iOS 16.0, *)
struct LCPlusWindowSettings: View {
    @AppStorage("LCPlusOpenMode", store: LCUtils.appGroupUserDefault) private var openMode = 0
    @AppStorage("LCPlusDefaultScale", store: LCUtils.appGroupUserDefault) private var scale = 1.0
    @AppStorage("LCPlusAutoTile", store: LCUtils.appGroupUserDefault) private var autoTile = false
    @AppStorage("LCPlusTileStyle", store: LCUtils.appGroupUserDefault) private var tileStyle = 0
    @AppStorage("LCPlusMainRatio", store: LCUtils.appGroupUserDefault) private var mainRatio = 0.6
    @AppStorage("LCPlusFullScreenCollapsed", store: LCUtils.appGroupUserDefault) private var wholeScreen = true

    var body: some View {
        List {
            Section {
                Picker("New windows", selection: $openMode) {
                    Text("Last position").tag(0)
                    Text("Cascade").tag(1)
                    Text("Center").tag(2)
                }
                LCPlusSlider(title: "Scale", value: $scale, range: 0.5...2, step: 0.05) { String(format: "%.2f×", $0) }
                Toggle("Use the whole screen when the dock is collapsed", isOn: $wholeScreen)
            } header: {
                Text("Opening")
            }
            Section {
                Toggle("Tile automatically", isOn: $autoTile)
                Picker("Arrangement", selection: $tileStyle) {
                    Text("Automatic").tag(0)
                    Text("Columns").tag(1)
                    Text("Rows").tag(2)
                    Text("Main + stack").tag(3)
                    if !autoTile {
                        Text("Cascade").tag(4)
                    }
                }
                if tileStyle == 3 {
                    LCPlusSlider(title: "Main window", value: $mainRatio, range: 0.3...0.8, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                }
            } header: {
                Text("Tiling")
            }
            LCPlusBehaviorSection()
        }
        .lcPlusSettingsPage("Windows")
    }
}

@available(iOS 16.0, *)
private struct LCPlusBehaviorSection: View {
    @AppStorage("LCPlusEdgeHandles", store: LCUtils.appGroupUserDefault) private var edgeHandles = true
    @AppStorage("LCPlusLinkedResize", store: LCUtils.appGroupUserDefault) private var linked = true
    @AppStorage("LCPlusLiveResize", store: LCUtils.appGroupUserDefault) private var live = true
    @AppStorage("LCPlusTapToFront", store: LCUtils.appGroupUserDefault) private var tapToFront = true
    @AppStorage("LCPlusKeyboardLift", store: LCUtils.appGroupUserDefault) private var keyboard = true
    @AppStorage("LCPlusDoubleTap", store: LCUtils.appGroupUserDefault) private var doubleTap = 0
    @AppStorage("LCPlusAnimation", store: LCUtils.appGroupUserDefault) private var animation = 0

    var body: some View {
        Section {
            Toggle("Resize from every edge", isOn: $edgeHandles)
            Toggle("Resize neighbors together", isOn: $linked)
            Toggle("Redraw apps while resizing", isOn: $live)
        } header: {
            Text("Resizing")
        }
        Section {
            Toggle("Bring to front on touch", isOn: $tapToFront)
            Toggle("Move above the keyboard", isOn: $keyboard)
            Picker("Double-tap on the bar", selection: $doubleTap) {
                Text("Full screen").tag(0)
                Text("Minimize").tag(1)
                Text("Layouts").tag(2)
                Text("Overview").tag(3)
                Text("Nothing").tag(4)
            }
            Picker("Animation", selection: $animation) {
                Text("Smooth").tag(0)
                Text("Snappy").tag(1)
                Text("Bouncy").tag(2)
                Text("Off").tag(3)
            }
        } header: {
            Text("Behavior")
        }
    }
}

// MARK: - Window style

@available(iOS 16.0, *)
struct LCPlusAppearanceOfWindows: View {
    var body: some View {
        List {
            Section {
                LCPlusWindowPreview()
                    .listRowInsets(EdgeInsets())
            }
            LCPlusFrameSection()
            LCPlusBarSection()
            LCPlusGripSection()
        }
        .lcPlusSettingsPage("Window Style")
    }
}

@available(iOS 16.0, *)
private struct LCPlusFrameSection: View {
    @AppStorage("LCPlusAccent", store: LCUtils.appGroupUserDefault) private var accent = 0
    @AppStorage("LCPlusCornerRadius", store: LCUtils.appGroupUserDefault) private var radius = 14.0
    @AppStorage("LCPlusBorder", store: LCUtils.appGroupUserDefault) private var border = 1.0
    @AppStorage("LCPlusWindowGap", store: LCUtils.appGroupUserDefault) private var gap = 0.0
    @AppStorage("LCPlusShadow", store: LCUtils.appGroupUserDefault) private var shadow = true
    @AppStorage("LCPlusHighlight", store: LCUtils.appGroupUserDefault) private var highlight = true
    @AppStorage("LCPlusDim", store: LCUtils.appGroupUserDefault) private var dim = 0.0

    var body: some View {
        Section {
            LCPlusColorRow(selection: $accent)
            LCPlusSlider(title: "Corner radius", value: $radius, range: 0...40, step: 1) { "\(Int($0)) pt" }
            LCPlusSlider(title: "Border", value: $border, range: 0...4, step: 0.5) { $0 == 0 ? "Off" : String(format: "%.1f pt", $0) }
            LCPlusSlider(title: "Gap between windows", value: $gap, range: 0...32, step: 1) { $0 == 0 ? "Off" : "\(Int($0)) pt" }
            Toggle("Shadow", isOn: $shadow)
            Toggle("Highlight the active window", isOn: $highlight)
            LCPlusSlider(title: "Dim other windows", value: $dim, range: 0...0.6, step: 0.05) { $0 == 0 ? "Off" : "\(Int(($0 * 100).rounded()))%" }
        } header: {
            Text("Frame")
        }
    }
}

@available(iOS 16.0, *)
private struct LCPlusBarSection: View {
    @AppStorage("LCPlusBarStyle", store: LCUtils.appGroupUserDefault) private var style = 0
    @AppStorage("LCPlusBarMode", store: LCUtils.appGroupUserDefault) private var mode = LCPlus.bool("LCPlusAutoHideBars", true) ? 1 : 0
    @AppStorage("LCPlusBarMaterial", store: LCUtils.appGroupUserDefault) private var material = 0
    @AppStorage("LCPlusButtonStyle", store: LCUtils.appGroupUserDefault) private var buttons = 0
    @AppStorage("LCPlusButtonsLeft", store: LCUtils.appGroupUserDefault) private var buttonsLeft = false
    @AppStorage("LCPlusBarIcon", store: LCUtils.appGroupUserDefault) private var icon = true
    @AppStorage("LCPlusBarHeight", store: LCUtils.appGroupUserDefault) private var height = 36.0

    var body: some View {
        Section {
            Picker("Show", selection: $mode) {
                Text("Always").tag(0)
                Text("While the dock is open").tag(1)
                Text("Handle only").tag(2)
            }
            Picker("Style", selection: $style) {
                Text("Plus").tag(0)
                Text("System").tag(1)
            }
            if style == 0 {
                Picker("Material", selection: $material) {
                    Text("Glass").tag(0)
                    Text("Blur").tag(1)
                    Text("Solid").tag(2)
                }
                Picker("Buttons", selection: $buttons) {
                    Text("Symbols").tag(0)
                    Text("Dots").tag(1)
                    Text("Plain").tag(2)
                }
                Toggle("Buttons on the left", isOn: $buttonsLeft)
                Toggle("App icon", isOn: $icon)
                LCPlusSlider(title: "Height", value: $height, range: 28...52, step: 1) { "\(Int($0)) pt" }
            }
        } header: {
            Text("Window bar")
        }
    }
}

@available(iOS 16.0, *)
private struct LCPlusGripSection: View {
    @AppStorage("LCPlusGripStyle", store: LCUtils.appGroupUserDefault) private var grip = 1

    var body: some View {
        Section {
            Picker("Handle", selection: $grip) {
                Text("Visible").tag(0)
                Text("Fades out").tag(1)
                Text("Invisible").tag(2)
            }
        } header: {
            Text("Without a bar")
        }
    }
}

/// Two sample windows drawn with the current style
@available(iOS 16.0, *)
struct LCPlusWindowPreview: View {
    @AppStorage("LCPlusAccent", store: LCUtils.appGroupUserDefault) private var accent = 0
    @AppStorage("LCPlusCornerRadius", store: LCUtils.appGroupUserDefault) private var radius = 14.0
    @AppStorage("LCPlusBorder", store: LCUtils.appGroupUserDefault) private var border = 1.0
    @AppStorage("LCPlusWindowGap", store: LCUtils.appGroupUserDefault) private var gap = 0.0
    @AppStorage("LCPlusShadow", store: LCUtils.appGroupUserDefault) private var shadow = true
    @AppStorage("LCPlusHighlight", store: LCUtils.appGroupUserDefault) private var highlight = true
    @AppStorage("LCPlusDim", store: LCUtils.appGroupUserDefault) private var dim = 0.0

    private var accentColor: Color { LCPlusPalette.color(accent) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [accentColor.opacity(0.55), Color.black], startPoint: .topLeading, endPoint: .bottomTrailing)
            HStack(spacing: gap / 2) {
                LCPlusPreviewWindow(title: "Active", active: true, accent: accentColor, radius: radius / 1.6, border: border, shadow: shadow, highlight: highlight, dim: 0)
                LCPlusPreviewWindow(title: "Inactive", active: false, accent: accentColor, radius: radius / 1.6, border: border, shadow: shadow, highlight: highlight, dim: dim)
            }
            .padding(16 + gap / 2)
        }
        .frame(height: 210)
        .animation(.easeInOut(duration: 0.2), value: gap)
    }
}

@available(iOS 16.0, *)
private struct LCPlusPreviewWindow: View {
    let title: String
    let active: Bool
    let accent: Color
    let radius: Double
    let border: Double
    let shadow: Bool
    let highlight: Bool
    let dim: Double

    @AppStorage("LCPlusBarMode", store: LCUtils.appGroupUserDefault) private var mode = LCPlus.bool("LCPlusAutoHideBars", true) ? 1 : 0
    @AppStorage("LCPlusButtonStyle", store: LCUtils.appGroupUserDefault) private var buttons = 0
    @AppStorage("LCPlusButtonsLeft", store: LCUtils.appGroupUserDefault) private var buttonsLeft = false
    @AppStorage("LCPlusBarHeight", store: LCUtils.appGroupUserDefault) private var height = 36.0

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }
    private var edge: Color { active && highlight ? accent : Color.gray.opacity(0.5) }

    var body: some View {
        ZStack(alignment: .top) {
            Color(UIColor.systemBackground)
            Color.black.opacity(dim)
            if mode == 2 {
                Capsule()
                    .fill(Color.gray.opacity(0.7))
                    .frame(width: 26, height: 4)
                    .padding(.top, 5)
            } else {
                bar
            }
        }
        .clipShape(shape)
        .overlay(shape.stroke(edge, lineWidth: border))
        .shadow(color: Color.black.opacity(shadow ? (active ? 0.45 : 0.25) : 0), radius: active ? 9 : 5, x: 0, y: active ? 4 : 2)
    }

    private var bar: some View {
        HStack(spacing: 5) {
            if buttonsLeft {
                buttonRow
            }
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(active ? .primary : .secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if !buttonsLeft {
                buttonRow
            }
        }
        .padding(.horizontal, 8)
        .frame(height: height / 1.5)
        .background(Color(UIColor.secondarySystemBackground))
    }

    private var buttonRow: some View {
        HStack(spacing: 4) {
            glyph("minus", .yellow)
            glyph("arrow.up.left.and.arrow.down.right", .green)
            glyph("xmark", .red)
        }
    }

    private func glyph(_ symbol: String, _ color: Color) -> some View {
        let name = buttons == 0 ? symbol + ".circle.fill" : (buttons == 1 ? "circle.fill" : symbol)
        let tint: Color = buttons == 2 ? .primary : (active ? color : .gray)
        return Image(systemName: name)
            .font(.system(size: buttons == 1 ? 8 : 9, weight: .semibold))
            .foregroundColor(tint)
    }
}

// MARK: - Dock

@available(iOS 16.0, *)
struct LCPlusDockSettings: View {
    @AppStorage("LCPlusDockOverview", store: LCUtils.appGroupUserDefault) private var overview = true
    @AppStorage("LCPlusDockLayouts", store: LCUtils.appGroupUserDefault) private var layouts = true
    @AppStorage("LCPlusDockMarks", store: LCUtils.appGroupUserDefault) private var marks = true
    @AppStorage("LCPlusDockTapMinimize", store: LCUtils.appGroupUserDefault) private var tapMinimizes = true

    var body: some View {
        List {
            Section {
                Toggle("Overview button", isOn: $overview)
                Toggle("Layouts button", isOn: $layouts)
            } header: {
                Text("Buttons")
            }
            Section {
                Toggle("Show window status", isOn: $marks)
                Toggle("Tap the active app to minimize", isOn: $tapMinimizes)
            } header: {
                Text("Apps")
            }
        }
        .lcPlusSettingsPage("Dock")
    }
}
