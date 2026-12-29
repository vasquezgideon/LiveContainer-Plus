//
//  LCPlusBannerSwiftUI.swift — LiveContainer Plus
//
import SwiftUI

/// Glass behind the banners of the list layout
struct LCPlusBannerBackground: View {
    let fallback: Color
    let tint: Color

    @AppStorage("LCPlusGlassEnabled", store: LCUtils.appGroupUserDefault) private var enabled = true
    @AppStorage("LCPlusGlassStrength", store: LCUtils.appGroupUserDefault) private var strength = 0.15

    var body: some View {
        if !enabled {
            RoundedRectangle(cornerSize: CGSize(width: 22, height: 22)).fill(fallback)
        } else if #available(iOS 26.0, *), SharedModel.isLiquidGlassEnabled {
            Color.clear
                .glassEffect(strength > 0.001 ? .regular.tint(tint.opacity(strength)) : .regular,
                             in: .rect(cornerRadius: 22))
        } else {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(tint.opacity(strength)))
        }
    }
}
