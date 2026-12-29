//
//  LCPlusCore.swift — LiveContainer Plus
//
import SwiftUI
import UIKit

enum LCPlus {
    static var defaults: UserDefaults { LCUtils.appGroupUserDefault }

    static func bool(_ key: String, _ def: Bool) -> Bool {
        (defaults.object(forKey: key) as? Bool) ?? def
    }

    static func double(_ key: String, _ def: Double) -> Double {
        (defaults.object(forKey: key) as? Double) ?? def
    }

    static func int(_ key: String, _ def: Int) -> Int {
        (defaults.object(forKey: key) as? Int) ?? def
    }

    /// Every setting of LiveContainer Plus starts with this prefix
    static let prefix = "LCPlus"

    static func resetSettings() {
        let keep: Set<String> = ["LCPlusWorkspaces", "LCPlusBackgroundMode", "LCPlusBackgroundVersion"]
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) && !keep.contains(key) {
            defaults.removeObject(forKey: key)
        }
    }

    // Windows are identified as "<container>" and "<container>#2", "#3", ... for further windows of the same app
    static func baseUUID(_ windowID: String) -> String {
        windowID.components(separatedBy: "#").first ?? windowID
    }

    static func instanceNumber(_ windowID: String) -> Int {
        let parts = windowID.components(separatedBy: "#")
        return parts.count > 1 ? Int(parts[1]) ?? 1 : 1
    }
}

// MARK: - Settings building blocks

struct LCPlusSettingsPage: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            // LCPLUS_PAGE_BACKGROUND
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    func lcPlusSettingsPage(_ title: String) -> some View {
        modifier(LCPlusSettingsPage(title: title))
    }
}

/// Title, current value and slider in one row
struct LCPlusSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(format(value)).foregroundColor(.secondary).font(.caption.monospacedDigit())
            }
            Slider(value: $value, in: range, step: step)
        }
        .padding(.vertical, 4)
    }
}

/// The colors offered in settings, in the order of LCPlusAccentColor()
enum LCPlusPalette {
    static let colors: [Color] = [.blue, .indigo, .purple, .pink, .red, .orange, .yellow, .green, .teal, .white]

    static func color(_ index: Int) -> Color {
        colors[min(max(index, 0), colors.count - 1)]
    }
}

struct LCPlusColorRow: View {
    @Binding var selection: Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(0..<LCPlusPalette.colors.count, id: \.self) { index in
                    Circle()
                        .fill(LCPlusPalette.colors[index])
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                        .overlay(
                            Circle()
                                .stroke(Color.primary, lineWidth: 2)
                                .padding(-4)
                                .opacity(selection == index ? 1 : 0)
                        )
                        .onTapGesture { selection = index }
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 5)
        }
    }
}
