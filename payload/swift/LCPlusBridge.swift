//
//  LCPlusBridge.swift — LiveContainer Plus
//  What the window code (Objective-C) needs from the Swift side.
//
import SwiftUI
import UIKit

@available(iOS 16.0, *)
extension MultitaskDockManager {
    /// Focus, minimized state or order changed: the dock shows all three
    @objc(lcPlusWindowsChanged)
    func lcPlusWindowsChanged() {
        DispatchQueue.main.async {
            self.objectWillChange.send()
        }
    }

    @objc(lcPlusIconWithName:container:)
    func lcPlusIcon(name: String, container: String) -> UIImage? {
        guard let info = AppInfoProvider.shared.findAppInfo(appName: name, dataUUID: container) else { return nil }
        return info.iconIsDarkIcon(LCUtils.appGroupUserDefault.bool(forKey: "darkModeIcon"))
    }

    /// Opens an app in a window. With "multiple instances" on, an app that is already open gets another window.
    @objc(lcPlusOpenWithBundle:container:)
    func lcPlusOpen(bundle: String, container: String) {
        Task { @MainActor in
            await LCPlusLauncher.open(bundle: bundle, container: container)
        }
    }
}

enum LCPlusLauncher {
    @MainActor
    static func findModel(_ bundle: String) -> LCAppModel? {
        let shared = DataManager.shared.model
        return (shared.apps + shared.hiddenApps).first { $0.appInfo.relativeBundlePath == bundle }
    }

    @MainActor
    @discardableResult
    static func open(bundle: String, container: String) async -> Bool {
        guard let model = findModel(bundle) else { return false }
        let selected = model.uiSelectedContainer
        defer { model.uiSelectedContainer = selected } // runApp selects the container it starts
        do {
            try await model.runApp(multitask: true, containerFolderName: container.isEmpty ? nil : container)
            return true
        } catch {
            show(error: error.localizedDescription)
            return false
        }
    }

    @MainActor
    static func show(error: String) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        let alert = UIAlertController(title: "lc.common.error".loc, message: error, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "lc.common.ok".loc, style: .cancel))
        top?.present(alert, animated: true)
    }
}
