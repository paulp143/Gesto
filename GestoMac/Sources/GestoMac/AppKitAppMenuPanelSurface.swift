import AppKit
import GestoCore

/// AppKit implementation of `AppMenuPanelSurface`: a click-through, non-activating, round panel
/// with up to eight app icons on a ring. The panel and its views are created on the first `show`
/// and reused, so an idle Gesto has no menu window. Icons are only reassigned when the apps
/// changed since the last show. No animations, no timers. Background material follows
/// `material` (issues #38, #39).
@MainActor
final class AppKitAppMenuPanelSurface: AppMenuPanelSurface {
    private(set) var panel: OverlayPanel?
    /// Icon views in slot order. Their frames are set once.
    private(set) var iconViews: [NSImageView] = []
    /// How often the icon views were reassigned. Tests use it to check that an unchanged menu is not redrawn.
    private(set) var iconUpdateCount = 0
    private var lastApps: MenuSlots<LauncherApp>?
    /// `true` if the last redraw showed an icon of an app that could not be found. The next show
    /// then redraws even for unchanged apps: the app may be installed by now.
    private var showsUnavailableIcon = false
    private var highlightedDirection: MenuDirection?
    private let icons: LauncherIconCache
    /// Material of the current background, `nil` before the first show. Tests read it.
    private(set) var appliedMaterial: OverlayMaterial?
    /// Holds the icon views; moved between backgrounds when the material changes.
    private(set) var contentContainer: NSView?
    private let material: @MainActor () -> OverlayMaterial

    /// Alpha of an icon whose app could not be found.
    static let unavailableAlpha: CGFloat = 0.45

    /// `material` is read on every show; the background is only rebuilt when it changed (issue #39).
    init(icons: LauncherIconCache, material: @escaping @MainActor () -> OverlayMaterial = { .visualEffect }) {
        self.icons = icons
        self.material = material
    }

    func show(_ apps: MenuSlots<LauncherApp>, at center: GesturePoint) {
        let panel = panel ?? makePanel()
        applyMaterial(to: panel)
        panel.setFrame(Self.frame(centeredOn: center), display: false)
        setHighlight(nil)
        if apps != lastApps || showsUnavailableIcon {
            updateIcons(apps)
            lastApps = apps
        }
        panel.orderFrontRegardless()
    }

    /// Draws the icon of `direction` larger. Frames only change when the highlight changes.
    func setHighlight(_ direction: MenuDirection?) {
        guard direction != highlightedDirection else { return }
        if let old = highlightedDirection, iconViews.indices.contains(old.slotIndex) {
            iconViews[old.slotIndex].frame = AppMenuPanelLayout.iconFrame(for: old)
        }
        if let direction, iconViews.indices.contains(direction.slotIndex) {
            iconViews[direction.slotIndex].frame = AppMenuPanelLayout.iconFrame(for: direction, highlighted: true)
        }
        highlightedDirection = direction
    }

    func hide() {
        setHighlight(nil)
        panel?.orderOut(nil)
    }

    /// Centre of the ring for a menu opened at `anchor`, shifted so the whole ring lies on the
    /// anchor's screen. The tracker hit-tests with this centre. Without any screen (headless
    /// tests) the anchor is returned.
    static func center(for anchor: GesturePoint) -> GesturePoint {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return anchor }
        return OverlayGeometry.menuCenter(
            for: anchor,
            size: AppMenuPanelLayout.panelSize,
            primaryScreenHeight: primary.frame.height,
            screenFrames: screens.map(\.frame),
            visibleFrames: screens.map(\.visibleFrame)
        )
    }

    /// Panel frame centered on `center`. The centre is already clamped, so no screen is consulted.
    private static func frame(centeredOn center: GesturePoint) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let point = OverlayGeometry.appKitPoint(center, primaryScreenHeight: primaryHeight)
        return OverlayGeometry.menuFrame(
            size: AppMenuPanelLayout.panelSize,
            centeredAt: point,
            in: CGRect(x: -1_000_000, y: -1_000_000, width: 2_000_000, height: 2_000_000)
        )
    }

    private func updateIcons(_ apps: MenuSlots<LauncherApp>) {
        iconUpdateCount += 1
        showsUnavailableIcon = false
        for direction in MenuDirection.allCases {
            let view = iconViews[direction.slotIndex]
            if let app = apps[direction] {
                let icon = icons.icon(for: app)
                view.image = icon.image
                view.alphaValue = icon.isAvailable ? 1 : Self.unavailableAlpha
                if !icon.isAvailable { showsUnavailableIcon = true }
                view.isHidden = false
            } else {
                view.image = nil
                view.alphaValue = 1
                view.isHidden = true
            }
        }
    }

    private func makePanel() -> OverlayPanel {
        let size = AppMenuPanelLayout.panelSize
        let panel = OverlayPanel.make(contentRect: CGRect(origin: .zero, size: size))
        let container = NSView(frame: CGRect(origin: .zero, size: size))

        for direction in MenuDirection.allCases {
            let view = NSImageView(frame: AppMenuPanelLayout.iconFrame(for: direction))
            view.imageScaling = .scaleProportionallyUpOrDown
            view.isHidden = true
            view.setAccessibilityElement(false)
            container.addSubview(view)
            iconViews.append(view)
        }
        self.contentContainer = container
        self.panel = panel
        return panel
    }

    /// Swaps the panel background when the material changed since the last show. No-op otherwise.
    private func applyMaterial(to panel: OverlayPanel) {
        let wanted = material()
        guard wanted != appliedMaterial, let container = contentContainer else { return }
        OverlayBackground.detach(container, from: panel.contentView)
        let diameter = AppMenuPanelLayout.panelSize.width
        panel.contentView = OverlayBackground.make(
            wanted,
            embedding: container,
            cornerRadius: diameter / 2,
            visualEffectMask: { Self.maskImage(diameter: diameter) }
        )
        appliedMaterial = wanted
    }

    /// Circular mask for the panel background, built once per panel.
    private static func maskImage(diameter: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
    }
}
