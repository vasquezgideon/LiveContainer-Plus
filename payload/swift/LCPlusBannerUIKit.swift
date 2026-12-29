//
//  LCPlusBannerUIKit.swift — LiveContainer Plus
//
import UIKit

// MARK: - Liquid Glass for stock banners (list layout only)

extension LCAppBannerRootView {
    private static var lcPlusGlassTag: Int { 0x4C5001 }

    /// Adds an (initially empty) effect view underneath the banner's colour layer.
    func lcPlusInstallGlass(below background: UIView) {
        guard viewWithTag(Self.lcPlusGlassTag) == nil else { return }
        let glass = UIVisualEffectView(effect: nil)
        glass.tag = Self.lcPlusGlassTag
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.isUserInteractionEnabled = false
        glass.layer.cornerRadius = 22
        glass.layer.cornerCurve = .continuous
        glass.clipsToBounds = true
        insertSubview(glass, belowSubview: background)
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    /// Called after the stock code sets the banner colour. With glass on we replace that opaque colour
    /// by real Liquid Glass (iOS 26+) or a thin material (older iOS), tinted by the slider.
    func lcPlusApplyGlass(on background: UIView, tint: UIColor) {
        guard let glassView = viewWithTag(Self.lcPlusGlassTag) as? UIVisualEffectView else { return }
        guard LCPlus.bool("LCPlusGlassEnabled", true) else {
            glassView.effect = nil
            glassView.isHidden = true
            return
        }
        glassView.isHidden = false
        let strength = CGFloat(LCPlus.double("LCPlusGlassStrength", 0.15))
        if #available(iOS 26.0, *), SharedModel.isLiquidGlassEnabled {
            let glass = UIGlassEffect()
            glass.isInteractive = false
            glass.tintColor = strength > 0.001 ? tint.withAlphaComponent(strength) : nil
            glassView.effect = glass
            background.backgroundColor = .clear
        } else {
            glassView.effect = UIBlurEffect(style: .systemUltraThinMaterial)
            background.backgroundColor = tint.withAlphaComponent(strength)
        }
    }
}
