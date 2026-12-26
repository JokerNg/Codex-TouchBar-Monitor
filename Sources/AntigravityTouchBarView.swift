import AppKit
import QuartzCore

enum GooglePalette {
    static let blue = NSColor(srgbRed: 0.259, green: 0.522, blue: 0.957, alpha: 1.0)         // #4285F4
    static let purple = NSColor(srgbRed: 0.608, green: 0.447, blue: 0.796, alpha: 1.0)       // #9B72CB
    static let lightBlue = NSColor(srgbRed: 0.541, green: 0.706, blue: 0.973, alpha: 1.0)    // #8AB4F8
    static let green = NSColor(srgbRed: 0.204, green: 0.659, blue: 0.325, alpha: 1.0)        // #34A853
    static let yellow = NSColor(srgbRed: 0.984, green: 0.737, blue: 0.020, alpha: 1.0)       // #FBBC05
    static let red = NSColor(srgbRed: 0.918, green: 0.263, blue: 0.208, alpha: 1.0)          // #EA4335
    static let track = NSColor(srgbRed: 0.157, green: 0.165, blue: 0.173, alpha: 0.95)       // #282A2C
    static let primaryText = NSColor(srgbRed: 0.910, green: 0.918, blue: 0.929, alpha: 1.0)  // #E8EAED
    static let secondaryText = NSColor(srgbRed: 0.604, green: 0.627, blue: 0.651, alpha: 1.0)// #9AA0A6
    static let divider = NSColor(srgbRed: 0.373, green: 0.388, blue: 0.408, alpha: 0.65)     // #5F6368

    static func barColor(for remainingPercent: Double) -> NSColor {
        if remainingPercent <= 20 { return red }
        if remainingPercent <= 45 { return yellow }
        return blue
    }

    static func percentTextColor(for remainingPercent: Double) -> NSColor {
        if remainingPercent <= 20 { return red }
        if remainingPercent <= 45 { return yellow }
        return lightBlue
    }
}

final class AntigravityTouchBarView: NSView {
    var onRefresh: (() -> Void)?

    private let iconButton = NSButton()
    private let refreshBadgeView = NSImageView()

    private let primaryContainer = NSView()
    private let fiveHourRow = AntigravityLimitRow(title: L10n.fiveHour)
    private let weeklyRow = AntigravityLimitRow(title: L10n.weeklyLimit)
    private let singleLimitRow = AntigravitySingleLimitRow()
    private let primaryRowsStack = NSStackView()
    private var primaryWidthConstraint: NSLayoutConstraint?

    private let dividerContainer = NSView()
    private let dividerLine = NSView()
    private let secondaryView = AntigravitySecondaryGroupView()
    private let summaryLabel = NSTextField(wrappingLabelWithString: "")

    private let bodyStack = NSStackView()

    init() {
        super.init(frame: .zero)
        configure()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(with state: AntigravityDisplayState) {
        if state.groups.isEmpty, let summary = state.summaryText {
            primaryContainer.isHidden = true
            dividerContainer.isHidden = true
            secondaryView.isHidden = true
            summaryLabel.isHidden = false
            summaryLabel.stringValue = summary
            return
        }

        summaryLabel.isHidden = true
        primaryContainer.isHidden = false

        let primary = state.primaryGroup
        let secondary = state.secondaryGroup
        let hasSecondary = secondary != nil

        dividerContainer.isHidden = !hasSecondary
        secondaryView.isHidden = !hasSecondary
        primaryWidthConstraint?.constant = hasSecondary ? 342 : 566

        if let secondary {
            secondaryView.update(group: secondary)
        }

        guard let primary else {
            singleLimitRow.isHidden = true
            fiveHourRow.isHidden = false
            weeklyRow.isHidden = false
            let statusText = state.connectionState == .failed ? L10n.fetchFailed : L10n.loading
            fiveHourRow.updatePlaceholder(title: L10n.fiveHour, statusText: statusText)
            weeklyRow.updatePlaceholder(title: L10n.weeklyLimit)
            return
        }

        let weeklyOnly = primary.fiveHour == nil && primary.weekly != nil
        singleLimitRow.isHidden = !weeklyOnly
        if weeklyOnly, let weekly = primary.weekly {
            fiveHourRow.isHidden = true
            weeklyRow.isHidden = true
            singleLimitRow.update(title: L10n.weeklyLimit, meter: weekly)
            return
        }

        if let fiveHour = primary.fiveHour {
            fiveHourRow.isHidden = false
            fiveHourRow.updateLimit(title: L10n.fiveHour, meter: fiveHour)
        } else {
            fiveHourRow.isHidden = true
        }

        if let weekly = primary.weekly {
            weeklyRow.isHidden = false
            weeklyRow.updateLimit(title: L10n.weeklyLimit, meter: weekly)
        } else {
            weeklyRow.isHidden = true
        }
    }

    func showRefreshResult(_ success: Bool) {
        refreshBadgeView.layer?.removeAnimation(forKey: "refresh")
        let original = refreshBadgeView.image
        let symbolName = success ? "checkmark" : "exclamationmark"
        let description = success ? L10n.refreshSuccess : L10n.refreshFailure
        let tintColor = success ? GooglePalette.green : GooglePalette.red
        refreshBadgeView.image = Self.tintedSymbol(symbolName, description: description, color: tintColor)
        iconButton.setAccessibilityLabel(description)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self else { return }
            self.refreshBadgeView.image = original
            self.iconButton.isEnabled = true
            self.iconButton.setAccessibilityLabel(L10n.refreshAntigravityAccessibility)
        }
    }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false

        iconButton.image = Self.antigravityIcon()
        iconButton.imagePosition = .imageOnly
        iconButton.imageScaling = .scaleProportionallyUpOrDown
        iconButton.isBordered = false
        iconButton.focusRingType = .none
        iconButton.target = self
        iconButton.action = #selector(refreshTapped)
        iconButton.translatesAutoresizingMaskIntoConstraints = false
        iconButton.toolTip = L10n.refreshNow
        iconButton.setAccessibilityLabel(L10n.refreshAntigravityAccessibility)

        refreshBadgeView.image = Self.tintedSymbol(
            "arrow.clockwise",
            description: L10n.refreshNow,
            color: GooglePalette.blue
        )
        refreshBadgeView.imageScaling = .scaleProportionallyUpOrDown
        refreshBadgeView.translatesAutoresizingMaskIntoConstraints = false
        refreshBadgeView.wantsLayer = true
        iconButton.addSubview(refreshBadgeView)

        primaryRowsStack.setViews([fiveHourRow, weeklyRow, singleLimitRow], in: .leading)
        primaryRowsStack.translatesAutoresizingMaskIntoConstraints = false
        primaryRowsStack.orientation = .vertical
        primaryRowsStack.alignment = .leading
        primaryRowsStack.spacing = 0

        primaryContainer.translatesAutoresizingMaskIntoConstraints = false
        primaryContainer.addSubview(primaryRowsStack)

        dividerContainer.translatesAutoresizingMaskIntoConstraints = false
        dividerLine.translatesAutoresizingMaskIntoConstraints = false
        dividerLine.wantsLayer = true
        dividerLine.layer?.backgroundColor = GooglePalette.divider.cgColor
        dividerLine.layer?.cornerRadius = 0.5
        dividerContainer.addSubview(dividerLine)
        dividerContainer.isHidden = true

        secondaryView.translatesAutoresizingMaskIntoConstraints = false
        secondaryView.isHidden = true

        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        summaryLabel.textColor = GooglePalette.primaryText
        summaryLabel.maximumNumberOfLines = 2
        summaryLabel.lineBreakMode = .byTruncatingTail
        summaryLabel.isHidden = true

        bodyStack.setViews([iconButton, primaryContainer, dividerContainer, secondaryView, summaryLabel], in: .leading)
        bodyStack.translatesAutoresizingMaskIntoConstraints = false
        bodyStack.orientation = .horizontal
        bodyStack.alignment = .centerY
        bodyStack.spacing = 0
        bodyStack.setCustomSpacing(6, after: iconButton)

        addSubview(bodyStack)

        let primaryWidth = primaryContainer.widthAnchor.constraint(equalToConstant: 566)
        primaryWidthConstraint = primaryWidth

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 606),
            heightAnchor.constraint(equalToConstant: 30),

            iconButton.widthAnchor.constraint(equalToConstant: 34),
            iconButton.heightAnchor.constraint(equalToConstant: 30),
            refreshBadgeView.widthAnchor.constraint(equalToConstant: 10),
            refreshBadgeView.heightAnchor.constraint(equalToConstant: 10),
            refreshBadgeView.trailingAnchor.constraint(equalTo: iconButton.trailingAnchor),
            refreshBadgeView.bottomAnchor.constraint(equalTo: iconButton.bottomAnchor, constant: -1),

            primaryWidth,
            primaryContainer.heightAnchor.constraint(equalToConstant: 30),
            primaryRowsStack.leadingAnchor.constraint(equalTo: primaryContainer.leadingAnchor),
            primaryRowsStack.trailingAnchor.constraint(equalTo: primaryContainer.trailingAnchor),
            primaryRowsStack.centerYAnchor.constraint(equalTo: primaryContainer.centerYAnchor),
            fiveHourRow.widthAnchor.constraint(equalTo: primaryContainer.widthAnchor),
            weeklyRow.widthAnchor.constraint(equalTo: primaryContainer.widthAnchor),
            singleLimitRow.widthAnchor.constraint(equalTo: primaryContainer.widthAnchor),

            dividerContainer.widthAnchor.constraint(equalToConstant: 15),
            dividerContainer.heightAnchor.constraint(equalToConstant: 30),
            dividerLine.leadingAnchor.constraint(equalTo: dividerContainer.leadingAnchor, constant: 6),
            dividerLine.widthAnchor.constraint(equalToConstant: 1),
            dividerLine.heightAnchor.constraint(equalToConstant: 24),
            dividerLine.centerYAnchor.constraint(equalTo: dividerContainer.centerYAnchor),

            secondaryView.widthAnchor.constraint(equalToConstant: 209),
            secondaryView.heightAnchor.constraint(equalToConstant: 30),

            summaryLabel.widthAnchor.constraint(equalToConstant: 566),

            bodyStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            bodyStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            bodyStack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @objc private func refreshTapped() {
        guard iconButton.isEnabled else { return }
        iconButton.isEnabled = false
        layoutSubtreeIfNeeded()
        if let layer = refreshBadgeView.layer {
            let frame = layer.frame
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            layer.position = CGPoint(x: frame.midX, y: frame.midY)
            CATransaction.commit()
        }
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = 0
        animation.toValue = Double.pi * 2
        animation.duration = 0.45
        refreshBadgeView.layer?.add(animation, forKey: "refresh")
        onRefresh?()
    }

    private static func tintedSymbol(_ name: String, description: String, color: NSColor) -> NSImage? {
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: description)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)) else {
            return nil
        }
        let image = NSImage(size: symbol.size)
        image.lockFocus()
        symbol.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
        color.setFill()
        NSRect(origin: .zero, size: symbol.size).fill(using: .sourceIn)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    private static func antigravityIcon() -> NSImage {
        let iconPath = "/Applications/Antigravity.app/Contents/Resources/icon.icns"
        if let image = NSImage(contentsOfFile: iconPath) {
            image.size = NSSize(width: 30, height: 30)
            return image
        }
        let appPath = "/Applications/Antigravity.app"
        if FileManager.default.fileExists(atPath: appPath) {
            let image = NSWorkspace.shared.icon(forFile: appPath)
            image.size = NSSize(width: 30, height: 30)
            return image
        }
        let image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Antigravity")
            ?? NSImage(size: NSSize(width: 30, height: 30))
        image.size = NSSize(width: 30, height: 30)
        return image
    }
}

private final class AntigravityLimitRow: NSView {
    private let titleLabel: NSTextField
    private let batteryBar = SegmentedBatteryBar()
    private let remainingLabel = NSTextField(labelWithString: L10n.remaining("--"))
    private let resetLabel = NSTextField(labelWithString: "--")

    init(title: String) {
        self.titleLabel = NSTextField(labelWithString: title)
        super.init(frame: .zero)
        configure()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateLimit(title: String, meter: LimitMeter) {
        titleLabel.stringValue = title
        batteryBar.remainingPercent = meter.remainingPercent
        batteryBar.isDimmed = false
        remainingLabel.stringValue = L10n.remaining(meter.remainingText)
        resetLabel.stringValue = meter.resetText
    }

    func updatePlaceholder(title: String, statusText: String = "--") {
        titleLabel.stringValue = title
        batteryBar.remainingPercent = 0
        batteryBar.isDimmed = true
        remainingLabel.stringValue = L10n.remaining("--")
        resetLabel.stringValue = statusText
    }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .bold)
        titleLabel.textColor = GooglePalette.secondaryText
        titleLabel.alignment = .right
        titleLabel.lineBreakMode = .byClipping

        remainingLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        remainingLabel.textColor = GooglePalette.primaryText
        remainingLabel.lineBreakMode = .byTruncatingTail

        resetLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        resetLabel.textColor = GooglePalette.secondaryText
        resetLabel.lineBreakMode = .byTruncatingTail

        batteryBar.style = .googleGradient
        batteryBar.translatesAutoresizingMaskIntoConstraints = false
        batteryBar.setContentHuggingPriority(.defaultLow, for: .horizontal)
        batteryBar.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [titleLabel, batteryBar, remainingLabel, resetLabel])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = 8
        row.setCustomSpacing(4, after: titleLabel)
        row.setCustomSpacing(0, after: remainingLabel)

        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 15),
            titleLabel.widthAnchor.constraint(equalToConstant: 44),
            batteryBar.heightAnchor.constraint(equalToConstant: 12),
            batteryBar.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
            remainingLabel.widthAnchor.constraint(equalToConstant: 66),
            resetLabel.widthAnchor.constraint(equalToConstant: 100),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
}

private final class AntigravitySingleLimitRow: NSView {
    private let titleLabel = NSTextField(labelWithString: L10n.weeklyLimit)
    private let remainingLabel = NSTextField(labelWithString: "--")
    private let resetLabel = NSTextField(labelWithString: "--")
    private let batteryBar = SegmentedBatteryBar()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    convenience init() {
        self.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(title: String, meter: LimitMeter) {
        titleLabel.stringValue = title
        remainingLabel.stringValue = L10n.remaining(meter.remainingText)
        resetLabel.stringValue = meter.resetText
        batteryBar.remainingPercent = meter.remainingPercent
        batteryBar.isDimmed = false
    }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .bold)
        titleLabel.textColor = GooglePalette.secondaryText

        remainingLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        remainingLabel.textColor = GooglePalette.primaryText

        resetLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        resetLabel.textColor = GooglePalette.secondaryText
        resetLabel.alignment = .right
        resetLabel.lineBreakMode = .byTruncatingTail

        batteryBar.style = .googleGradient
        batteryBar.translatesAutoresizingMaskIntoConstraints = false
        batteryBar.isDimmed = true

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let header = NSStackView(views: [titleLabel, remainingLabel, spacer, resetLabel])
        header.translatesAutoresizingMaskIntoConstraints = false
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 8

        let stack = NSStackView(views: [header, batteryBar])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 30),
            header.widthAnchor.constraint(equalTo: widthAnchor),
            header.heightAnchor.constraint(equalToConstant: 14),
            batteryBar.widthAnchor.constraint(equalTo: widthAnchor),
            batteryBar.heightAnchor.constraint(equalToConstant: 12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
}

private final class AntigravitySecondaryGroupView: NSView {
    private let nameLabel = NSTextField(labelWithString: "Claude")
    private let fiveHourRow = AntigravitySecondaryLimitRow()
    private let weeklyRow = AntigravitySecondaryLimitRow()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    convenience init() {
        self.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(group: AntigravityQuotaGroupDisplay) {
        nameLabel.stringValue = group.shortTitle

        if let fiveHour = group.fiveHour {
            fiveHourRow.isHidden = false
            fiveHourRow.update(window: L10n.fiveHourShort, meter: fiveHour)
        } else {
            fiveHourRow.isHidden = true
        }

        if let weekly = group.weekly {
            weeklyRow.isHidden = false
            weeklyRow.update(window: L10n.weeklyShort, meter: weekly)
        } else {
            weeklyRow.isHidden = true
        }
    }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false

        nameLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        nameLabel.textColor = GooglePalette.primaryText
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        let rowsStack = NSStackView(views: [fiveHourRow, weeklyRow])
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        rowsStack.orientation = .vertical
        rowsStack.alignment = .leading
        rowsStack.spacing = 0

        let container = NSStackView(views: [nameLabel, rowsStack])
        container.translatesAutoresizingMaskIntoConstraints = false
        container.orientation = .horizontal
        container.alignment = .centerY
        container.spacing = 4

        addSubview(container)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 30),
            nameLabel.widthAnchor.constraint(equalToConstant: 46),
            rowsStack.widthAnchor.constraint(equalToConstant: 159),
            fiveHourRow.widthAnchor.constraint(equalTo: rowsStack.widthAnchor),
            weeklyRow.widthAnchor.constraint(equalTo: rowsStack.widthAnchor),
            container.leadingAnchor.constraint(equalTo: leadingAnchor),
            container.trailingAnchor.constraint(equalTo: trailingAnchor),
            container.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
}

private final class AntigravitySecondaryLimitRow: NSView {
    private let windowLabel = NSTextField(labelWithString: "")
    private let percentLabel = NSTextField(labelWithString: "--")
    private let resetLabel = NSTextField(labelWithString: "--")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    convenience init() {
        self.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(window: String, meter: LimitMeter) {
        windowLabel.stringValue = window
        percentLabel.stringValue = meter.remainingText
        percentLabel.textColor = GooglePalette.percentTextColor(for: meter.remainingPercent)
        resetLabel.stringValue = meter.resetText
    }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false

        windowLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        windowLabel.textColor = GooglePalette.secondaryText
        windowLabel.alignment = .right
        windowLabel.lineBreakMode = .byClipping

        percentLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        percentLabel.textColor = GooglePalette.lightBlue
        percentLabel.alignment = .right
        percentLabel.lineBreakMode = .byClipping

        resetLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        resetLabel.textColor = GooglePalette.secondaryText
        resetLabel.lineBreakMode = .byTruncatingTail

        let row = NSStackView(views: [windowLabel, percentLabel, resetLabel])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 4
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 15),
            windowLabel.widthAnchor.constraint(equalToConstant: 18),
            percentLabel.widthAnchor.constraint(equalToConstant: 36),
            resetLabel.widthAnchor.constraint(equalToConstant: 97),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
}
