//
//  LCPlusAppearance.swift — LiveContainer Plus
//  Background, home screen layout and the Appearance settings.
//
import SwiftUI
import UIKit
import PhotosUI
import CoreImage

// MARK: - Home screen settings

/// Layout of the app list. `defaultLayout` comes with the variant for this LiveContainer version.
enum LCPlusHome {
    static var isList: Bool { LCPlus.int("LCPlusLayout", defaultLayout) == 0 }
    static var showNames: Bool { LCPlus.bool("LCPlusGridShowNames", true) }
    static var defaultColumns: Int { SharedModel.isPhone ? 4 : 6 }

    /// Earlier versions kept the grid size in their own two settings
    static func migrate() {
        let defaults = LCPlus.defaults
        guard let size = defaults.object(forKey: "LCPlusGridSize") as? Int else { return }
        if defaults.object(forKey: "LCIconColumns") == nil {
            let columns = [4, 3, 2]
            defaults.set(columns.indices.contains(size) ? columns[size] : LCPlus.int("LCPlusGridColumns", 4), forKey: "LCIconColumns")
        }
        defaults.removeObject(forKey: "LCPlusGridSize")
        defaults.removeObject(forKey: "LCPlusGridColumns")
    }
}

// MARK: - Background image

enum LCPlusBackgroundStore {
    static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LCPlusBackground.jpg")
    }

    private static var original: (version: Int, image: UIImage?)?
    private static var blurred: (version: Int, radius: Double, image: UIImage)?

    static func image(version: Int, blur: Double) -> UIImage? {
        if original?.version != version {
            original = (version, UIImage(contentsOfFile: fileURL.path))
            blurred = nil
        }
        guard let image = original?.image, blur >= 0.5 else { return original?.image }
        if let blurred, blurred.radius == blur { return blurred.image }
        guard let result = makeBlurred(image, radius: blur) else { return image }
        blurred = (version, blur, result)
        return result
    }

    private static func makeBlurred(_ image: UIImage, radius: Double) -> UIImage? {
        // A blurred picture has no detail to lose: a small copy is blurred in a few milliseconds
        let small = resized(image, longest: 700)
        guard let cg = small.cgImage else { return nil }
        let input = CIImage(cgImage: cg)
        let output = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: input.extent)
        guard let result = CIContext().createCGImage(output, from: input.extent) else { return nil }
        return UIImage(cgImage: result)
    }

    private static func resized(_ image: UIImage, longest: CGFloat) -> UIImage {
        let current = max(image.size.width, image.size.height)
        guard current > longest || image.imageOrientation != .up else { return image }
        let scale = min(1, longest / current)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func save(_ data: Data) -> Bool {
        guard let picked = UIImage(data: data),
              let jpg = resized(picked, longest: 2400).jpegData(compressionQuality: 0.9) else { return false }
        do {
            try jpg.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func remove() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

// MARK: - Background view and theme

struct LCPlusBackground: View {
    @AppStorage("LCPlusBackgroundMode", store: LCUtils.appGroupUserDefault) private var mode = 0 // 0 black, 1 image, 2 system, 3 gradient
    @AppStorage("LCPlusBackgroundVersion", store: LCUtils.appGroupUserDefault) private var version = 0
    @AppStorage("LCPlusBackgroundBlur", store: LCUtils.appGroupUserDefault) private var blur = 0.0
    @AppStorage("LCPlusBackgroundDim", store: LCUtils.appGroupUserDefault) private var dim = 0.0
    @AppStorage("LCPlusGradient", store: LCUtils.appGroupUserDefault) private var gradient = 1

    var body: some View {
        ZStack {
            if mode == 2 {
                Color(UIColor.systemGroupedBackground)
            } else {
                Color.black
                if mode == 1 {
                    picture
                } else if mode == 3 {
                    LinearGradient(colors: [LCPlusPalette.color(gradient).opacity(0.75), Color.black],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var picture: some View {
        if let image = LCPlusBackgroundStore.image(version: version, blur: blur) {
            GeometryReader { geo in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
            Color.black.opacity(dim)
        }
    }
}

/// The same background for UIKit screens and for add-ons, which can't see Swift types of the app
@MainActor
@objc(LCPlusBackgroundProvider)
final class LCPlusBackgroundProvider: NSObject {
    private static var controllerKey = 0

    @objc static func makeView() -> UIView {
        let host = UIHostingController(rootView: LCPlusBackground())
        let view: UIView = host.view
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        objc_setAssociatedObject(view, &controllerKey, host, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return view
    }
}

struct LCPlusThemeModifier: ViewModifier {
    @AppStorage("LCPlusBackgroundMode", store: LCUtils.appGroupUserDefault) private var mode = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        if mode == 2 {
            content
        } else if #available(iOS 16.0, *) {
            content
                .environment(\.colorScheme, .dark)
                .toolbarColorScheme(.dark, for: .navigationBar)
        } else {
            content.environment(\.colorScheme, .dark)
        }
    }
}

/// Lets the background show through lists and forms
struct LCPlusPageBackground: ViewModifier {
    @AppStorage("LCPlusBackgroundMode", store: LCUtils.appGroupUserDefault) private var mode = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        if mode == 2 {
            content
        } else if #available(iOS 16.0, *) {
            content
                .scrollContentBackground(.hidden)
                .background(LCPlusBackground())
                .modifier(LCPlusThemeModifier())
        } else {
            content
                .background(LCPlusBackground())
                .modifier(LCPlusThemeModifier())
        }
    }
}

extension View {
    func lcPlusPageBackground() -> some View {
        modifier(LCPlusPageBackground())
    }
}

// MARK: - Settings

struct LCPlusAppearanceSettingsView: View {
    init() {
        LCPlusHome.migrate()
    }

    var body: some View {
        List {
            LCPlusBackgroundSection()
            LCPlusLayoutSection()
            LCPlusGlassSection()
        }
        .lcPlusSettingsPage("Appearance")
    }
}

private struct LCPlusBackgroundSection: View {
    @AppStorage("LCPlusBackgroundMode", store: LCUtils.appGroupUserDefault) private var mode = 0
    @AppStorage("LCPlusBackgroundVersion", store: LCUtils.appGroupUserDefault) private var version = 0
    @AppStorage("LCPlusBackgroundBlur", store: LCUtils.appGroupUserDefault) private var blur = 0.0
    @AppStorage("LCPlusBackgroundDim", store: LCUtils.appGroupUserDefault) private var dim = 0.0
    @AppStorage("LCPlusGradient", store: LCUtils.appGroupUserDefault) private var gradient = 1

    var body: some View {
        Section {
            Picker("Style", selection: $mode) {
                Text("Black").tag(0)
                Text("Gradient").tag(3)
                Text("Image").tag(1)
                Text("System default").tag(2)
            }
            if mode == 1 {
                if #available(iOS 16.0, *) {
                    LCPlusPhotoPickerRow(version: $version)
                }
                LCPlusSlider(title: "Blur", value: $blur, range: 0...40, step: 2) { $0 == 0 ? "Off" : "\(Int($0))" }
                LCPlusSlider(title: "Dim", value: $dim, range: 0...0.8, step: 0.05) { $0 == 0 ? "Off" : "\(Int(($0 * 100).rounded()))%" }
            } else if mode == 3 {
                LCPlusColorRow(selection: $gradient)
            }
        } header: {
            Text("Background")
        }
    }
}

private struct LCPlusLayoutSection: View {
    @AppStorage("LCPlusLayout", store: LCUtils.appGroupUserDefault) private var layout = LCPlusHome.defaultLayout
    @AppStorage("LCIconColumns", store: LCUtils.appGroupUserDefault) private var columns = LCPlusHome.defaultColumns
    @AppStorage("LCPlusGridShowNames", store: LCUtils.appGroupUserDefault) private var showNames = true

    private var size: Binding<Int> {
        Binding(
            get: { (2...4).contains(columns) ? columns : 0 },
            set: { columns = $0 == 0 ? 5 : $0 }
        )
    }

    var body: some View {
        Section {
            Picker("Layout", selection: $layout) {
                Text("List").tag(0)
                Text("Grid").tag(1)
            }
            .pickerStyle(.segmented)
            if layout == 1 {
                Picker("Icon size", selection: size) {
                    Text("Normal").tag(4)
                    Text("Large").tag(3)
                    Text("XL").tag(2)
                    Text("Custom").tag(0)
                }
                if size.wrappedValue == 0 {
                    Stepper("Columns: \(columns)", value: $columns, in: 1...8)
                }
                Toggle("App names", isOn: $showNames)
            }
        } header: {
            Text("Home screen")
        }
    }
}

private struct LCPlusGlassSection: View {
    @AppStorage("LCPlusGlassEnabled", store: LCUtils.appGroupUserDefault) private var enabled = true
    @AppStorage("LCPlusGlassStrength", store: LCUtils.appGroupUserDefault) private var strength = 0.15

    var body: some View {
        Section {
            Toggle("Liquid Glass", isOn: $enabled)
            if enabled {
                LCPlusSlider(title: "Tint", value: $strength, range: 0...0.6, step: 0.01) { "\(Int(($0 * 100).rounded()))%" }
            }
        } header: {
            Text("App list")
        }
    }
}

@available(iOS 16.0, *)
struct LCPlusPhotoPickerRow: View {
    @Binding var version: Int
    @State private var item: PhotosPickerItem? = nil
    @State private var message = ""

    var body: some View {
        PhotosPicker(selection: $item, matching: .images) {
            Label("Choose image…", systemImage: "photo")
        }
        .onChange(of: item) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self), LCPlusBackgroundStore.save(data) {
                    await MainActor.run {
                        version += 1
                        message = ""
                    }
                } else {
                    await MainActor.run { message = "Couldn't load that image." }
                }
            }
        }
        if !message.isEmpty {
            Text(message).foregroundColor(.red).font(.caption)
        }
        Button(role: .destructive) {
            LCPlusBackgroundStore.remove()
            version += 1
        } label: {
            Label("Remove image", systemImage: "trash")
        }
    }
}
