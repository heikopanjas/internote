import AppKit

/// The tabs of the open notes in the title bar, drawn to Rex's measurements: a capsule track 32 points high holding the
/// tabs side by side without gaps, the active one a white capsule with a hairline edge and a soft shadow, the others flat
/// until the pointer is over them. Each tab shows its symbol in a small badge and its 13-point title, which fades out
/// where it doesn't fit.
@MainActor
internal final class NoteTabBarView: NSView {
    /// The widest a tab grows; with many tabs they share the bar equally.
    internal static let tabWidth: CGFloat = 240.75
    internal static let height: CGFloat = 32
    /// The track's padding around the tabs, which are 29 points high.
    internal static let inset: CGFloat = 1.5

    internal var onSelect: (Int) -> Void = { _ in }
    internal var onClose: (Int) -> Void = { _ in }
    internal private(set) var tabs: [NoteTabView] = []
    private let stack = NSStackView()
    private var preferredWidth: NSLayoutConstraint?

    internal init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.tabWidth, height: Self.height))
        self.wantsLayer = true
        self.stack.orientation = .horizontal
        self.stack.distribution = .fillEqually
        self.stack.spacing = 0
        self.stack.translatesAutoresizingMaskIntoConstraints = false
        self.setAccessibilityElement(true)
        self.setAccessibilityRole(.tabGroup)
        self.setAccessibilityLabel(String(localized: "Open Notes"))
        self.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.stack)
        let preferredWidth = self.widthAnchor.constraint(equalToConstant: 0)
        // Below the window's own sizing, so the toolbar can narrow the bar instead of hiding it.
        preferredWidth.priority = .init(400)
        self.preferredWidth = preferredWidth
        NSLayoutConstraint.activate([
            preferredWidth,
            self.heightAnchor.constraint(equalToConstant: Self.height),
            self.stack.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: Self.inset),
            self.stack.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -Self.inset),
            self.stack.topAnchor.constraint(equalTo: self.topAnchor, constant: Self.inset),
            self.stack.bottomAnchor.constraint(equalTo: self.bottomAnchor, constant: -Self.inset)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var wantsUpdateLayer: Bool {
        return true
    }

    override internal func updateLayer() {
        self.layer?.cornerRadius = Self.height / 2
        self.layer?.backgroundColor = Self.trackColor.cgColor
    }

    /// The track, Rex's #EEEEEE on its #F8F8F8 title bar; lighter than the title bar in dark mode.
    internal static let trackColor = NoteTabBarView.gray(light: 0xEE, dark: 0x3A)
    /// The edge of the active tab, between Rex's #E3E3E3 at the top and #DFDFDF at the bottom.
    internal static let tabEdgeColor = NoteTabBarView.gray(light: 0xE2, dark: 0x55)
    /// Inactive titles and the title bar's symbol: #575757 on the track in light mode.
    internal static let dimmedTextColor = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(srgbRed: isDark ? 1 : 0, green: isDark ? 1 : 0, blue: isDark ? 1 : 0, alpha: 0.635)
    }

    /// An opaque sRGB gray, given as 0–255 for light and dark mode, so colors match Rex's to the pixel.
    internal static func gray(light: Int, dark: Int) -> NSColor {
        return NSColor(name: nil) { appearance in
            let value = CGFloat(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) / 255
            return NSColor(srgbRed: value, green: value, blue: value, alpha: 1)
        }
    }

    /// Shows these tabs; `active` is nil without an active tab. Without tabs the bar has no width. The views stay as far as they can, so
    /// a click on a tab or its close button is not lost when a title changes in the middle of it.
    internal func show(_ titles: [String], active: Int?) -> Void {
        while self.tabs.count > titles.count {
            self.tabs.removeLast().removeFromSuperview()
        }
        for index in self.tabs.count ..< max(titles.count, self.tabs.count) {
            let tab = NoteTabView(title: titles[index], isActive: false)
            tab.onSelect = { [weak self] in
                self?.onSelect(index)
            }
            tab.onClose = { [weak self] in
                self?.onClose(index)
            }
            self.tabs.append(tab)
            self.stack.addArrangedSubview(tab)
        }
        for (index, tab) in self.tabs.enumerated() {
            tab.show(title: titles[index], isActive: index == active)
        }
        self.isHidden = titles.isEmpty
        let spacing = CGFloat(max(titles.count - 1, 0)) * self.stack.spacing
        self.preferredWidth?.constant = titles.isEmpty == true ? 0 : CGFloat(titles.count) * Self.tabWidth + spacing + 2 * Self.inset
    }
}

/// One tab: the note's symbol in a rounded badge, its title, and a close button under the pointer. For assistive apps it is a tab, like
/// those of a system tab view, with closing as an action of its own, since they have no pointer to hover with.
@MainActor
internal final class NoteTabView: NSView {
    internal let titleLabel: NoteTabTitleLabel
    internal let closeButton = NSButton()
    internal let badge = NoteTabBadgeView()
    internal private(set) var isActive = false
    internal var onSelect: () -> Void = {}
    internal var onClose: () -> Void = {}
    internal private(set) var isHovered = false {
        didSet {
            self.closeButton.isHidden = self.isHovered == false
            self.needsDisplay = true
        }
    }

    internal init(title: String, isActive: Bool) {
        self.titleLabel = NoteTabTitleLabel(labelWithString: title)
        super.init(frame: .zero)
        self.wantsLayer = true
        self.titleLabel.font = NSFont.systemFont(ofSize: 13)
        self.titleLabel.lineBreakMode = .byClipping
        self.titleLabel.cell?.truncatesLastVisibleLine = false
        self.titleLabel.wantsLayer = true
        self.titleLabel.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        self.titleLabel.setContentHuggingPriority(.init(1), for: .horizontal)
        self.closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: String(localized: "Close Tab"))
        self.closeButton.imagePosition = .imageOnly
        self.closeButton.isBordered = false
        self.closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        self.closeButton.contentTintColor = .secondaryLabelColor
        self.closeButton.target = self
        self.closeButton.action = #selector(self.close(_:))
        self.closeButton.refusesFirstResponder = true
        self.closeButton.isHidden = true
        let stack = NSStackView(views: [self.badge, self.titleLabel, self.closeButton])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 9),
            stack.trailingAnchor.constraint(equalTo: self.trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: self.centerYAnchor),
            // Rex sets the title a point above the tab's center, the badge on it.
            self.titleLabel.centerYAnchor.constraint(equalTo: self.centerYAnchor, constant: -1),
            self.widthAnchor.constraint(lessThanOrEqualToConstant: NoteTabBarView.tabWidth)
        ])
        self.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        self.setAccessibilityElement(true)
        self.setAccessibilityRole(.radioButton)
        self.setAccessibilitySubrole(.tabButtonSubrole)
        // The title and the button would only repeat the tab's own label and action.
        self.setAccessibilityChildren([])
        self.setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: String(localized: "Close Tab")) { [weak self] in
                self?.onClose()
                return true
            }
        ])
        self.show(title: title, isActive: isActive)
    }

    /// Changes the title and whether the tab is the active one.
    internal func show(title: String, isActive: Bool) -> Void {
        self.isActive = isActive
        self.toolTip = title
        self.titleLabel.stringValue = title
        self.titleLabel.updateFade()
        self.titleLabel.textColor = isActive == true ? .textColor : NoteTabBarView.dimmedTextColor
        self.setAccessibilityLabel(title)
        self.setAccessibilityValue(isActive)
        self.needsDisplay = true
    }

    override internal func accessibilityPerformPress() -> Bool {
        self.onSelect()
        return true
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var wantsUpdateLayer: Bool {
        return true
    }

    /// The active tab is a white capsule with a hairline edge and a soft shadow, offset down; the others are flat, with
    /// a light fill under the pointer.
    override internal func updateLayer() {
        let layer = self.layer
        layer?.cornerRadius = self.bounds.height / 2
        layer?.masksToBounds = false
        layer?.borderWidth = self.isActive == true ? 0.5 : 0
        layer?.borderColor = NoteTabBarView.tabEdgeColor.cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowRadius = 1.5
        layer?.shadowOffset = CGSize(width: 0, height: -0.5)
        layer?.shadowOpacity = self.isActive == true ? 0.07 : 0
        let fill = self.isActive == true ? NSColor.textBackgroundColor : (self.isHovered == true ? NoteTabBarView.trackColor : NSColor.clear)
        layer?.backgroundColor = fill.cgColor
    }

    override internal func layout() {
        super.layout()
        self.needsDisplay = true
    }

    override internal func mouseEntered(with event: NSEvent) {
        self.isHovered = true
    }

    override internal func mouseExited(with event: NSEvent) {
        self.isHovered = false
    }

    /// Clicks select the tab instead of moving the window.
    override internal var mouseDownCanMoveWindow: Bool {
        return false
    }

    /// A click anywhere but on the close button selects the tab; the close button takes its own clicks. Not a gesture
    /// recognizer: it saw clicks on the close button first.
    override internal func mouseDown(with event: NSEvent) {
        self.select(event)
    }

    @objc internal func select(_ sender: Any?) -> Void {
        self.onSelect()
    }

    @objc internal func close(_ sender: Any?) -> Void {
        self.onClose()
    }
}

/// The note's symbol in a small icon, drawn as Rex shows a tab's program: a rounded square, 19 by 17 points, with a gray
/// rim, a light inner highlight, a body darkening from top to bottom, and a raised base.
@MainActor
internal final class NoteTabBadgeView: NSView {
    internal static let size = NSSize(width: 19, height: 17)
    internal static let radius: CGFloat = 4.5
    internal static let rimTop = NoteTabBarView.gray(light: 0xDA, dark: 0x20)
    internal static let rimBottom = NoteTabBarView.gray(light: 0xD0, dark: 0x18)
    internal static let highlightColor = NoteTabBarView.gray(light: 0xF7, dark: 0x6A)
    internal static let edgeTop = NoteTabBarView.gray(light: 0xD9, dark: 0x3A)
    internal static let edgeBottom = NoteTabBarView.gray(light: 0xC9, dark: 0x2E)
    internal static let topColor = NoteTabBarView.gray(light: 0xE8, dark: 0x58)
    internal static let bottomColor = NoteTabBarView.gray(light: 0xDB, dark: 0x48)
    internal static let glyphColor = NoteTabBarView.gray(light: 0x60, dark: 0xD8)

    internal init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 8.5, weight: .semibold)
        icon.contentTintColor = Self.glyphColor
        icon.translatesAutoresizingMaskIntoConstraints = false
        self.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(icon)
        NSLayoutConstraint.activate([
            self.widthAnchor.constraint(equalToConstant: Self.size.width),
            self.heightAnchor.constraint(equalToConstant: Self.size.height),
            icon.centerXAnchor.constraint(equalTo: self.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: self.centerYAnchor, constant: -0.5)
        ])
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    /// Rex's icon frame as nested rounded rectangles: a rim darkening downwards, a light highlight, a 1-point inner edge,
    /// and the body with its gradient, 2.5 points above the bottom, so the inner edge forms the raised base.
    override internal func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds
        let rim = NSGradient(starting: Self.rimBottom, ending: Self.rimTop)
        rim?.draw(in: NSBezierPath(roundedRect: bounds, xRadius: Self.radius, yRadius: Self.radius), angle: 90)
        Self.highlightColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: Self.radius - 0.5, yRadius: Self.radius - 0.5).fill()
        let edge = NSGradient(starting: Self.edgeBottom, ending: Self.edgeTop)
        edge?.draw(in: NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: Self.radius - 1, yRadius: Self.radius - 1), angle: 90)
        let body = NSRect(x: bounds.minX + 2, y: bounds.minY + 2.5, width: bounds.width - 4, height: bounds.height - 4.5)
        let gradient = NSGradient(starting: Self.bottomColor, ending: Self.topColor)
        gradient?.draw(in: NSBezierPath(roundedRect: body, xRadius: Self.radius - 2, yRadius: Self.radius - 2), angle: 90)
    }
}

/// A tab's title: where it is wider than its room it fades out at its end, as in Rex, instead of ending in an ellipsis.
@MainActor
internal final class NoteTabTitleLabel: NSTextField {
    /// How far a title that doesn't fit fades out.
    internal static let fadeWidth: CGFloat = 28

    override internal func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        self.updateFade()
    }

    /// Masks the end of the title with a gradient while it doesn't fit, and removes the mask when it does.
    internal func updateFade() -> Void {
        self.wantsLayer = true
        guard self.bounds.width > 0, self.intrinsicContentSize.width > self.bounds.width + 0.5 else {
            self.layer?.mask = nil
            return
        }
        let mask = CAGradientLayer()
        mask.frame = self.bounds
        mask.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        mask.startPoint = CGPoint(x: 0, y: 0.5)
        mask.endPoint = CGPoint(x: 1, y: 0.5)
        mask.locations = [0, NSNumber(value: Double(max(1 - Self.fadeWidth / self.bounds.width, 0))), 1]
        self.layer?.mask = mask
    }
}
