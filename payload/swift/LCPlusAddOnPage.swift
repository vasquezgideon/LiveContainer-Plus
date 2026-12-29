
// MARK: - LiveContainer Plus

/// The app's background behind this add-on's page
struct LCPlusHostBackground: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        LCPlusMakeHostBackground()
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct LCPlusHostPage: ViewModifier {
    @AppStorage("LCPlusBackgroundMode", store: LCPlusSharedDefaults()) private var mode = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        if mode == 2 {
            content
        } else if #available(iOS 16.0, *) {
            content
                .scrollContentBackground(.hidden)
                .background(LCPlusHostBackground().ignoresSafeArea())
                .environment(\.colorScheme, .dark)
                .toolbarColorScheme(.dark, for: .navigationBar)
        } else {
            content
                .background(LCPlusHostBackground().ignoresSafeArea())
                .environment(\.colorScheme, .dark)
        }
    }
}
