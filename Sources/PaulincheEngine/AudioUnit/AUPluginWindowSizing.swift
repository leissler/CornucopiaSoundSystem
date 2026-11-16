import CoreGraphics

/// Initial window sizing for a hosted AU view, kept free of AppKit state so
/// the preferred/fitting/frame/fallback cascade is unit-testable. AUv3
/// plugins report `preferredContentSize`, AUv2 views often only carry a
/// pre-set `frame`, and the generic parameter list has no opinion at all.
public enum AUPluginWindowSizing {
    public static let fallback = CGSize(width: 480, height: 560)
    public static let minimum = CGSize(width: 320, height: 240)
    /// Sizes below this are treated as "the AU didn't really answer" —
    /// zero-height and 1x1 placeholder views are common before first layout.
    public static let plausibilityFloor: CGFloat = 40

    public static func initialContentSize(
        preferred: CGSize,
        fitting: CGSize,
        frame: CGSize,
        screenVisible: CGSize
    ) -> CGSize {
        let chosen = [preferred, fitting, frame].first(where: isPlausible) ?? fallback
        let maxWidth = screenVisible.width > 0 ? screenVisible.width * 0.9 : chosen.width
        let maxHeight = screenVisible.height > 0 ? screenVisible.height * 0.9 : chosen.height
        return CGSize(
            width: min(max(chosen.width, minimum.width), maxWidth),
            height: min(max(chosen.height, minimum.height), maxHeight)
        )
    }

    public static func isPlausible(_ size: CGSize) -> Bool {
        size.width >= plausibilityFloor && size.height >= plausibilityFloor
    }
}
