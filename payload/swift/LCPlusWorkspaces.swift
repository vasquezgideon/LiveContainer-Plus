//
//  LCPlusWorkspaces.swift — LiveContainer Plus
//  A workspace is a set of open windows with their places. Opening one brings all of it back.
//
import SwiftUI
import UIKit

struct LCPlusWorkspace: Identifiable {
    let id: String
    var name: String
    var windows: [[String: Any]]

    init(id: String = UUID().uuidString, name: String, windows: [[String: Any]]) {
        self.id = id
        self.name = name
        self.windows = windows
    }

    init?(_ stored: [String: Any]) {
        guard let id = stored["id"] as? String,
              let name = stored["name"] as? String,
              let windows = stored["windows"] as? [[String: Any]] else { return nil }
        self.init(id: id, name: name, windows: windows)
    }

    var stored: [String: Any] { ["id": id, "name": name, "windows": windows] }

    var appNames: String {
        var seen: [String] = []
        for window in windows {
            if let name = window["name"] as? String, !seen.contains(name) {
                seen.append(name)
            }
        }
        return seen.joined(separator: ", ")
    }
}

@available(iOS 16.0, *)
@MainActor
final class LCPlusWorkspaceStore: ObservableObject {
    static let shared = LCPlusWorkspaceStore()
    private static let key = "LCPlusWorkspaces"

    @Published private(set) var items: [LCPlusWorkspace]

    private init() {
        let stored = LCUtils.appGroupUserDefault.array(forKey: Self.key) as? [[String: Any]] ?? []
        items = stored.compactMap { LCPlusWorkspace($0) }
    }

    private func save() {
        LCUtils.appGroupUserDefault.set(items.map { $0.stored }, forKey: Self.key)
    }

    func add(name: String) {
        let windows = LCPlusWindows.snapshot()
        guard !windows.isEmpty else { return }
        items.append(LCPlusWorkspace(name: name, windows: windows))
        save()
    }

    func update(_ workspace: LCPlusWorkspace) {
        let windows = LCPlusWindows.snapshot()
        guard !windows.isEmpty, let index = items.firstIndex(where: { $0.id == workspace.id }) else { return }
        items[index].windows = windows
        save()
    }

    func rename(_ workspace: LCPlusWorkspace, to name: String) {
        guard let index = items.firstIndex(where: { $0.id == workspace.id }) else { return }
        items[index].name = name
        save()
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        save()
    }

    func remove(_ workspace: LCPlusWorkspace) {
        items.removeAll { $0.id == workspace.id }
        save()
    }

    func move(from source: IndexSet, to destination: Int) {
        items.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func open(_ workspace: LCPlusWorkspace) async {
        // Locked and hidden apps ask first, exactly like opening them one by one
        let bundles = Set(workspace.windows.compactMap { $0["bundle"] as? String })
        let guarded = bundles.compactMap { LCPlusLauncher.findModel($0) }.contains { $0.appInfo.isLocked || $0.appInfo.isHidden }
        if guarded && !DataManager.shared.model.isHiddenAppUnlocked {
            guard let allowed = try? await LCUtils.authenticateUser(), allowed else { return }
        }
        let missing = LCPlusWindows.restore(workspace.windows)
        for entry in missing {
            guard let bundle = entry["bundle"] as? String, let container = entry["container"] as? String else { continue }
            await LCPlusLauncher.open(bundle: bundle, container: container)
            // Starting several apps at the same instant is what gets them killed on phones with little memory
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
    }

    /// Asks for a name with a system alert; the dock is too small to present anything itself
    func askToSave() {
        ask(title: "Save Workspace", text: "Workspace \(items.count + 1)") { [weak self] name in
            self?.add(name: name)
        }
    }

    func askToRename(_ workspace: LCPlusWorkspace) {
        ask(title: "Rename Workspace", text: workspace.name) { [weak self] name in
            self?.rename(workspace, to: name)
        }
    }

    private func ask(title: String, text: String, done: @escaping (String) -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = text
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "lc.common.cancel".loc, style: .cancel))
        alert.addAction(UIAlertAction(title: "lc.common.ok".loc, style: .default) { [weak alert] _ in
            let name = (alert?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            done(name.isEmpty ? text : name)
        })
        top?.present(alert, animated: true)
    }
}

@available(iOS 16.0, *)
struct LCPlusWorkspaceList: View {
    @ObservedObject private var store = LCPlusWorkspaceStore.shared

    var body: some View {
        List {
            Section {
                ForEach(store.items) { workspace in
                    row(workspace)
                }
                .onDelete { store.remove(at: $0) }
                .onMove { store.move(from: $0, to: $1) }
                if store.items.isEmpty {
                    Text("No workspaces").foregroundColor(.secondary)
                }
            }
            Section {
                Button {
                    store.askToSave()
                } label: {
                    Label("Save Current Windows", systemImage: "plus")
                }
            }
        }
        .toolbar {
            EditButton()
        }
        .lcPlusSettingsPage("Workspaces")
    }

    private func row(_ workspace: LCPlusWorkspace) -> some View {
        Button {
            Task { await store.open(workspace) }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(workspace.name).foregroundColor(.primary)
                Text(workspace.appNames)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .contextMenu {
            Button {
                store.askToRename(workspace)
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            Button {
                store.update(workspace)
            } label: {
                Label("Replace with Current Windows", systemImage: "arrow.triangle.2.circlepath")
            }
            Button(role: .destructive) {
                store.remove(workspace)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}
