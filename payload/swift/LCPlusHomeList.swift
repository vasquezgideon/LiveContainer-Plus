//
//  LCPlusHomeList.swift — LiveContainer Plus
//  Home screen for LiveContainer versions whose app list is a SwiftUI list of banners.
//
import SwiftUI
import UIKit

extension LCPlusHome {
    static let defaultLayout = 0
}

// MARK: - Home layout (list = stock banners with glass, grid = home-screen style)

struct LCPlusAppsLayout<Banner: View>: View {
    let apps: [LCAppModel]
    let delegate: LCAppBannerDelegate
    let openSettings: (LCAppModel) -> Void
    let forgetDataFolder: (String) -> Void
    let banner: (LCAppModel) -> Banner

    @AppStorage("LCPlusLayout", store: LCUtils.appGroupUserDefault) private var layout = LCPlusHome.defaultLayout
    @AppStorage("LCIconColumns", store: LCUtils.appGroupUserDefault) private var columns = LCPlusHome.defaultColumns
    @AppStorage("LCPlusGridShowNames", store: LCUtils.appGroupUserDefault) private var showNames = true

    init(apps: [LCAppModel],
         delegate: LCAppBannerDelegate,
         openSettings: @escaping (LCAppModel) -> Void,
         forgetDataFolder: @escaping (String) -> Void,
         @ViewBuilder banner: @escaping (LCAppModel) -> Banner) {
        self.apps = apps
        self.delegate = delegate
        self.openSettings = openSettings
        self.forgetDataFolder = forgetDataFolder
        self.banner = banner
        LCPlusHome.migrate()
    }

    private var columnCount: Int { max(1, min(8, columns)) }

    private var iconSize: CGFloat {
        let spacing: CGFloat = 16
        let totalWidth = UIScreen.main.bounds.width - 32
        let cell = (totalWidth - spacing * CGFloat(columnCount - 1)) / CGFloat(columnCount)
        return min(max(cell * 0.86, 36), 180)
    }

    var body: some View {
        if layout == 1 {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: columnCount),
                spacing: 22
            ) {
                ForEach(apps, id: \.self) { app in
                    LCPlusGridCell(model: app,
                                   delegate: delegate,
                                   openSettings: openSettings,
                                   forgetDataFolder: forgetDataFolder,
                                   showName: showNames,
                                   iconSize: iconSize)
                }
            }
        } else {
            LazyVStack {
                ForEach(apps, id: \.self) { app in
                    banner(app)
                }
                .transition(.scale)
            }
        }
    }
}

/// Presents system UI (file export) from the topmost view controller
@MainActor
enum LCPlusPresenter {
    static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    static func exportFile(_ url: URL) {
        guard let top = topController() else { return }
        top.present(UIDocumentPickerViewController(forExporting: [url], asCopy: true), animated: true)
    }
}

struct LCPlusGridCell: View {
    @ObservedObject var model: LCAppModel
    let delegate: LCAppBannerDelegate
    let openSettings: (LCAppModel) -> Void
    let forgetDataFolder: (String) -> Void
    let showName: Bool
    let iconSize: CGFloat

    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false
    @State private var errorMessage: String? = nil
    @State private var confirmUninstall = false
    @State private var confirmDeleteData = false

    private var displayName: String {
        model.appInfo.displayName() ?? model.displayName
    }

    var body: some View {
        Button(action: { run(multitask: nil) }) {
            VStack(spacing: 6) {
                Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                    .resizable()
                    .scaledToFit()
                    .frame(width: iconSize, height: iconSize)
                    .clipShape(RoundedRectangle(cornerRadius: iconSize * 0.225, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
                if showName {
                    Text(model.displayName)
                        .font(.caption)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .frame(maxWidth: iconSize + 12)
                }
            }
            .opacity(model.isSigningInProgress ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .contextMenu { menuContent }
        .alert("Couldn't launch", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("lc.appBanner.confirmUninstallTitle".loc, isPresented: $confirmUninstall) {
            Button("lc.appBanner.uninstall".loc, role: .destructive) {
                if model.appInfo.containers.isEmpty {
                    uninstall(removeData: false)
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { confirmDeleteData = true }
                }
            }
            Button("lc.common.cancel".loc, role: .cancel) {}
        } message: {
            Text("lc.appBanner.confirmUninstallMsg %@".localizeWithFormat(displayName))
        }
        .alert("lc.appBanner.deleteDataTitle".loc, isPresented: $confirmDeleteData) {
            Button("lc.common.delete".loc, role: .destructive) { uninstall(removeData: true) }
            Button("lc.common.no".loc, role: .cancel) { uninstall(removeData: false) }
        } message: {
            Text("lc.appBanner.deleteDataMsg %@".localizeWithFormat(displayName))
        }
    }

    // Same entries as the long-press menu of the list layout
    @ViewBuilder
    private var menuContent: some View {
        if model.uiContainers.count > 1 {
            Menu {
                ForEach(model.uiContainers, id: \.folderName) { container in
                    Button {
                        model.uiSelectedContainer = container
                    } label: {
                        if container == model.uiSelectedContainer {
                            Label(container.name, systemImage: "checkmark")
                        } else {
                            Text(container.name)
                        }
                    }
                }
            } label: {
                Label("Containers", systemImage: "externaldrive")
            }
        }
        if !model.uiIsShared, model.uiSelectedContainer != nil {
            Button { openDataFolder() } label: {
                Label("lc.appBanner.openDataFolder".loc, systemImage: "folder")
            }
        }
        if #available(iOS 16.0, *) {
            let multitaskByDefault = model.shouldLaunchInMultitaskMode
            Button { run(multitask: !multitaskByDefault) } label: {
                Label(multitaskByDefault ? "lc.appBanner.run".loc : "lc.appBanner.multitask".loc,
                      systemImage: multitaskByDefault ? "play.fill" : "macwindow.badge.plus")
            }
        }
        Menu {
            Button { copyLaunchUrl() } label: {
                Label("lc.appBanner.copyLaunchUrl".loc, systemImage: "link")
            }
            Button { Task { await saveIcon() } } label: {
                Label("lc.appBanner.saveAppIcon".loc, systemImage: "square.and.arrow.down")
            }
            Button { Task { await createAppClip() } } label: {
                Label("lc.appBanner.createAppClip".loc, systemImage: "appclip")
            }
        } label: {
            Label("lc.appBanner.addToHomeScreen".loc, systemImage: "plus.app")
        }
        Button { openSettings(model) } label: {
            Label("lc.tabView.settings".loc, systemImage: "gear")
        }
        if !model.uiIsShared {
            Button(role: .destructive) { confirmUninstall = true } label: {
                Label("lc.appBanner.uninstall".loc, systemImage: "trash")
            }
        }
    }

    private func run(multitask: Bool?) {
        Task {
            do {
                if model.appInfo.isLocked && !DataManager.shared.model.isHiddenAppUnlocked {
                    if !(try await LCUtils.authenticateUser()) {
                        return
                    }
                }
                try await model.runApp(multitask: multitask)
            } catch {
                await MainActor.run { errorMessage = error.localizedDescription }
            }
        }
    }

    private func openDataFolder() {
        guard let folderName = model.uiSelectedContainer?.folderName,
              let url = URL(string: "shareddocuments://\(LCPath.dataPath.path)/\(folderName)") else {
            return
        }
        UIApplication.shared.open(url)
    }

    private func copyLaunchUrl() {
        guard let relativeBundlePath = model.appInfo.relativeBundlePath else { return }
        var link = "livecontainer://livecontainer-launch?bundle-name=\(relativeBundlePath)"
        if let folderName = model.uiSelectedContainer?.folderName {
            link += "&container-folder-name=\(folderName)"
        }
        UIPasteboard.general.string = link
    }

    private func saveIcon() async {
        guard let style = await delegate.promptForGeneratedIconStyle() else { return }
        do {
            guard let image = model.appInfo.generateLiveContainerWrappedIcon(with: style),
                  let data = image.pngData() else {
                throw CocoaError(.fileWriteUnknown)
            }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appendingPathComponent("\(displayName.replacingOccurrences(of: "/", with: "_")) Icon.png")
            try data.write(to: file, options: .atomic)
            await MainActor.run { LCPlusPresenter.exportFile(file) }
        } catch {
            await MainActor.run { errorMessage = error.localizedDescription }
        }
    }

    private func createAppClip() async {
        guard let style = await delegate.promptForGeneratedIconStyle() else { return }
        do {
            guard let profile = model.appInfo.generateWebClipConfig(withContainerId: model.uiSelectedContainer?.folderName, iconStyle: style) else {
                throw CocoaError(.propertyListWriteInvalid)
            }
            let data = try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
            await MainActor.run { delegate.installMdm(data: data) }
        } catch {
            await MainActor.run { errorMessage = error.localizedDescription }
        }
    }

    private func uninstall(removeData: Bool) {
        let appInfo = model.appInfo
        let containers = appInfo.containers
        do {
            guard let bundlePath = appInfo.bundlePath() else { throw CocoaError(.fileNoSuchFile) }
            try FileManager.default.removeItem(atPath: bundlePath)
            delegate.removeApp(app: model)
            if removeData {
                for container in containers {
                    let id = container.folderName
                    try FileManager.default.removeItem(at: LCPath.dataPath.appendingPathComponent(id))
                    LCUtils.removeAppKeychain(dataUUID: id)
                    forgetDataFolder(id)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
