//
//  LCPlusMultitaskSettings.swift — LiveContainer Plus
//  Settings → Multitask → LiveContainer Plus
//
import SwiftUI
import UIKit

// MARK: - Entry in Settings → Multitask

struct LCPlusMultitaskSection: View {
    @AppStorage("LCPlusMultiInstance", store: LCUtils.appGroupUserDefault) private var multiInstance = true
    @AppStorage("LCPlusMixAudio", store: LCUtils.appGroupUserDefault) private var mixAudio = true
    @AppStorage("LCPlusLog", store: LCUtils.appGroupUserDefault) private var log = false
    @State private var confirmReset = false

    var body: some View {
        Section {
            // <windows>
            if #available(iOS 16.0, *) {
                NavigationLink {
                    LCPlusSnapSettings()
                } label: {
                    Label("Snapping", systemImage: "rectangle.split.2x2")
                }
                NavigationLink {
                    LCPlusWindowSettings()
                } label: {
                    Label("Windows", systemImage: "macwindow.on.rectangle")
                }
                NavigationLink {
                    LCPlusAppearanceOfWindows()
                } label: {
                    Label("Window Style", systemImage: "paintbrush")
                }
                NavigationLink {
                    LCPlusDockSettings()
                } label: {
                    Label("Dock", systemImage: "dock.rectangle")
                }
                NavigationLink {
                    LCPlusWorkspaceList()
                } label: {
                    Label("Workspaces", systemImage: "rectangle.stack")
                }
            }
            // </windows>
            // <multi_instance>
            Toggle("Multiple windows per app", isOn: $multiInstance)
            // </multi_instance>
            // <audio>
            Toggle("Audio in multiple windows", isOn: $mixAudio)
            // </audio>
            Toggle("Diagnostic log", isOn: $log)
            Button("Reset Settings", role: .destructive) {
                confirmReset = true
            }
            .confirmationDialog("Reset LiveContainer Plus settings?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) {
                    LCPlus.resetSettings()
                }
            }
        } header: {
            Text("LiveContainer Plus")
        }
    }
}
