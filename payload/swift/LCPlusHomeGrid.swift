//
//  LCPlusHomeGrid.swift — LiveContainer Plus
//  Home screen for LiveContainer versions whose app list is a UIKit icon grid: larger icons, names on or off,
//  and a list layout with glass rows.
//
import UIKit

extension LCPlusHome {
    static let defaultLayout = 1

    // MARK: Called from LCAppGridLayout

    static func columns(stock: Int, width: CGFloat) -> Int {
        guard isList else { return stock }
        return width > 700 ? 2 : 1
    }

    static func iconSide(stock: CGFloat, cellWidth: CGFloat, columns: Int) -> CGFloat {
        if isList { return 52 }
        if columns >= 4 { return showNames ? stock : min(floor(cellWidth * 0.76), 84) }
        return min(floor(cellWidth * 0.82), 170)
    }

    static func rowHeight(iconSide: CGFloat, caption: CGFloat) -> CGFloat {
        if isList { return 80 }
        return iconSide + (showNames ? caption : 20)
    }

    // MARK: Called from the cells

    /// Nil where the standard position is right
    static func iconFrame(in bounds: CGRect) -> CGRect? {
        if isList { return CGRect(x: 14, y: floor((bounds.height - 52) / 2), width: 52, height: 52) }
        if showNames { return nil }
        let side = max(1, bounds.height - 20)
        return CGRect(x: floor((bounds.width - side) / 2), y: 10, width: side, height: side)
    }

    @MainActor
    static func placeCaption(of cell: UIView, caption: UIView, icon: CGRect) {
        caption.isHidden = !isList && !showNames
        guard isList else { return }
        caption.frame = CGRect(x: icon.maxX + 14, y: icon.midY - 5, width: min(120, cell.bounds.width * 0.4), height: 10)
    }

    /// Average color of an icon, a little more vivid, for the tint of its row
    static func tint(for model: LCAppModel, icon: UIImage?) -> UIColor {
        let key = (model.appInfo.relativeBundlePath ?? model.bundleIdentifier) as NSString
        if let known = tints.object(forKey: key) { return known }
        guard let cg = icon?.cgImage,
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .systemGray }
        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = context.data else { return .systemGray }
        let pixel = data.bindMemory(to: UInt8.self, capacity: 4)
        let average = UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let color = UIColor(hue: hue, saturation: min(1, saturation * 1.4), brightness: max(0.45, brightness), alpha: 1)
        tints.setObject(color, forKey: key)
        return color
    }

    private static let tints = NSCache<NSString, UIColor>()
}

/// Glass bar behind an app of the list layout, with version, container and the run button
final class LCPlusRowView: UIView {
    private let glass = UIVisualEffectView(effect: nil)
    private let fill = UIView()
    private let detail = UILabel()
    private let run = UILabel()
    private var look = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false // the whole row is the button
        layer.cornerRadius = 22
        layer.cornerCurve = .continuous
        clipsToBounds = true
        glass.layer.cornerRadius = 22
        glass.layer.cornerCurve = .continuous
        glass.clipsToBounds = true
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = .secondaryLabel
        run.font = .systemFont(ofSize: 15, weight: .semibold)
        run.textColor = .white
        run.textAlignment = .center
        run.layer.cornerCurve = .continuous
        run.clipsToBounds = true
        for view in [glass, fill, detail, run] {
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var runWidth: CGFloat { max(64, ceil(run.intrinsicContentSize.width) + 28) }

    func configure(detail text: String, tint: UIColor) {
        detail.text = text
        run.text = "lc.appBanner.run".loc
        run.backgroundColor = tint
        let strength = CGFloat(LCPlus.double("LCPlusGlassStrength", 0.15))
        let enabled = LCPlus.bool("LCPlusGlassEnabled", true)
        let next = "\(enabled) \(strength) \(tint)"
        guard next != look else { return } // building glass for every reused row would cost frames
        look = next
        glass.isHidden = !enabled
        if !enabled {
            glass.effect = nil
            fill.backgroundColor = .secondarySystemBackground
        } else if #available(iOS 26.0, *), SharedModel.isLiquidGlassEnabled {
            let effect = UIGlassEffect()
            effect.isInteractive = false
            effect.tintColor = strength > 0.001 ? tint.withAlphaComponent(strength) : nil
            glass.effect = effect
            fill.backgroundColor = .clear
        } else {
            glass.effect = UIBlurEffect(style: .systemUltraThinMaterial)
            fill.backgroundColor = tint.withAlphaComponent(strength)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        glass.frame = bounds
        fill.frame = bounds
        run.frame = CGRect(x: bounds.maxX - runWidth - 14, y: bounds.midY - 16, width: runWidth, height: 32)
        run.layer.cornerRadius = 16
        detail.frame = CGRect(x: 78, y: bounds.midY + 3, width: max(0, run.frame.minX - 88), height: 16)
    }
}

extension LCAppIconCell {
    func lcPlusConfigure(_ model: LCAppModel) {
        let list = LCPlusHome.isList
        if list {
            if lcPlusRow.superview == nil {
                contentView.insertSubview(lcPlusRow, at: 0)
            }
            var details = [model.version]
            if model.uiContainers.count > 1, let container = model.uiSelectedContainer {
                details.append(container.name)
            }
            lcPlusRow.configure(detail: details.joined(separator: " · "), tint: LCPlusHome.tint(for: model, icon: icon.image))
        }
        lcPlusRow.isHidden = !list
        name.isHidden = !list && !LCPlusHome.showNames
        name.textAlignment = list ? .natural : .center
    }

    func lcPlusLayout() {
        guard LCPlusHome.isList else { return }
        let row = bounds.insetBy(dx: 0, dy: 4)
        lcPlusRow.frame = row
        name.font = .systemFont(ofSize: 17, weight: .semibold)
        name.frame = CGRect(x: 78, y: row.midY - 20, width: max(0, row.width - 78 - lcPlusRow.runWidth - 24), height: 22)
    }

    var lcPlusPreviewPath: UIBezierPath? {
        LCPlusHome.isList ? UIBezierPath(roundedRect: lcPlusRow.frame, cornerRadius: 22) : nil
    }
}

extension LCAppListViewController {
    /// Behind the grid, which is transparent
    func lcPlusInstallBackground() {
        let background = LCPlusBackgroundProvider.makeView()
        background.frame = view.bounds
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.insertSubview(background, at: 0)
    }

    /// The settings behind the home screen changed
    func lcPlusUpdate(background: Int, look: String) {
        let style: UIUserInterfaceStyle = background == 2 ? .unspecified : .dark
        if let navigationController, navigationController.overrideUserInterfaceStyle != style {
            navigationController.overrideUserInterfaceStyle = style
        }
        guard lcPlusLook != look else { return }
        lcPlusLook = look
        if isViewLoaded {
            refresh()
        }
    }
}
