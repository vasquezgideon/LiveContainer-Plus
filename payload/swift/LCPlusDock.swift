//
//  LCPlusDock.swift — LiveContainer Plus
//  Additions to the multitasking dock: overview, layouts and workspaces, and a menu on every app.
//
import SwiftUI
import UIKit

extension LCPlus {
    /// Buttons added to the dock; its height is computed from this
    static var dockToolCount: Int {
        (bool("LCPlusDockOverview", true) ? 1 : 0) + (bool("LCPlusDockLayouts", true) ? 1 : 0)
    }
}

@available(iOS 16.0, *)
struct LCPlusDockGlyph: View {
    @EnvironmentObject var dockManager: MultitaskDockManager
    let symbol: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.gray.opacity(0.8))
                .frame(width: dockManager.adaptiveIconSize, height: dockManager.adaptiveIconSize)
            Image(systemName: symbol)
                .foregroundColor(.white)
                .font(.system(size: dockManager.adaptiveIconSize * 0.4, weight: .semibold))
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

@available(iOS 16.0, *)
struct LCPlusDockTools: View {
    @AppStorage("LCPlusDockOverview", store: LCUtils.appGroupUserDefault) private var showOverview = true
    @AppStorage("LCPlusDockLayouts", store: LCUtils.appGroupUserDefault) private var showLayouts = true

    var body: some View {
        if showOverview {
            LCPlusDockGlyph(symbol: "rectangle.3.group")
                .onTapGesture {
                    LCPlusWindows.toggleOverview()
                }
                .accessibilityLabel("Overview")
        }
        if showLayouts {
            Menu {
                LCPlusDockMenu()
            } label: {
                LCPlusDockGlyph(symbol: "square.grid.2x2")
            }
            .accessibilityLabel("Layouts")
        }
    }
}

@available(iOS 16.0, *)
struct LCPlusDockMenu: View {
    @ObservedObject private var workspaces = LCPlusWorkspaceStore.shared

    var body: some View {
        Section {
            Button {
                LCPlusWindows.tile()
            } label: {
                Label("Tile", systemImage: "square.grid.2x2")
            }
            Menu {
                Button("Columns") { LCPlusWindows.tile(style: 1) }
                Button("Rows") { LCPlusWindows.tile(style: 2) }
                Button("Main + Stack") { LCPlusWindows.tile(style: 3) }
                Button("Cascade") { LCPlusWindows.tile(style: 4) }
            } label: {
                Label("Arrange", systemImage: "rectangle.split.3x1")
            }
        }
        Section {
            Menu {
                ForEach(workspaces.items) { workspace in
                    Button(workspace.name) {
                        Task { await workspaces.open(workspace) }
                    }
                }
                Button {
                    workspaces.askToSave()
                } label: {
                    Label("Save Current Windows", systemImage: "plus")
                }
            } label: {
                Label("Workspaces", systemImage: "rectangle.stack")
            }
        }
        Section {
            Button {
                LCPlusWindows.showAll()
            } label: {
                Label("Show All", systemImage: "rectangle.stack.badge.plus")
            }
            Button(role: .destructive) {
                LCPlusWindows.closeAll()
            } label: {
                Label("Close All", systemImage: "xmark.circle")
            }
        }
    }
}

/// Tap, menu and status marks of an app in the dock
@available(iOS 16.0, *)
struct LCPlusDockIcon: ViewModifier {
    let app: DockAppModel
    @EnvironmentObject var dockManager: MultitaskDockManager
    @AppStorage("LCPlusDockTapMinimize", store: LCUtils.appGroupUserDefault) private var tapMinimizes = true
    @AppStorage("LCPlusDockMarks", store: LCUtils.appGroupUserDefault) private var showMarks = true

    private var window: DecoratedAppSceneViewController? { LCPlusWindows.window(for: app.view) }

    func body(content: Content) -> some View {
        let window = self.window
        let minimized = window?.lcPlusIsMinimized ?? false
        let active = window?.lcPlusIsActive ?? false
        let number = LCPlus.instanceNumber(app.appUUID)
        return content
            .opacity(showMarks && minimized ? 0.5 : 1)
            .overlay(alignment: .topTrailing) {
                if showMarks && number > 1 {
                    Text("\(number)")
                        .font(.system(size: max(9, dockManager.adaptiveIconSize * 0.22), weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color(LCPlusAccentColor())))
                        .offset(x: 5, y: -5)
                }
            }
            .overlay(alignment: .bottom) {
                if showMarks && active && !minimized {
                    Capsule()
                        .fill(Color(LCPlusAccentColor()))
                        .frame(width: dockManager.adaptiveIconSize * 0.36, height: 3)
                        .offset(y: 5)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                tap()
            }
            .contextMenu {
                menu
            }
            .accessibilityLabel(app.appName)
            .accessibilityAddTraits(.isButton)
    }

    private func tap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if tapMinimizes, let window, window.lcPlusIsActive, !window.lcPlusIsMinimized {
            window.minimizeWindow()
        } else {
            _ = dockManager.bringMultitaskViewToFront(uuid: app.appUUID)
        }
    }

    @ViewBuilder
    private var menu: some View {
        if let window {
            Section {
                Button {
                    window.lcPlusPickLayout()
                } label: {
                    Label("Layouts", systemImage: "rectangle.split.2x2")
                }
                Button {
                    window.lcPlusToggleFullScreen()
                } label: {
                    Label(window.isMaximized && !window.lcPlusIsMinimized ? "Exit Full Screen" : "Full Screen",
                          systemImage: "arrow.up.left.and.arrow.down.right")
                }
                Button {
                    window.lcPlusToggleOnTop()
                } label: {
                    Label("Keep on Top", systemImage: window.lcPlusOnTop ? "checkmark" : "square.stack.3d.up")
                }
            }
            Section {
                Button {
                    dockManager.lcPlusOpen(bundle: window.lcPlusBundle, container: window.lcPlusContainer)
                } label: {
                    Label("New Window", systemImage: "plus.rectangle.on.rectangle")
                }
                Button {
                    window.lcPlusRestart()
                } label: {
                    Label("Restart App", systemImage: "arrow.clockwise")
                }
            }
            Section {
                Button {
                    if window.lcPlusIsMinimized {
                        window.lcPlusShow()
                    } else {
                        window.minimizeWindow()
                    }
                } label: {
                    Label(window.lcPlusIsMinimized ? "Show" : "Minimize", systemImage: window.lcPlusIsMinimized ? "macwindow" : "minus")
                }
                Button(role: .destructive) {
                    window.lcPlusClose()
                } label: {
                    Label("Close", systemImage: "xmark")
                }
            }
        }
    }
}
