import AppKit
import QuartzCore

final class RefreshBadgeView: NSView {
    struct Style {
        let idleColor: NSColor
        let successColor: NSColor
        let failureColor: NSColor
        let refreshAccessibility: () -> String
        let failureAccessibility: () -> String
    }

    private let style: Style
    private let symbolLayer = CALayer()
    private var isConnectionFailed = false
    private var isSilentRefreshing = false
    private var isManualRefreshActive = false
    private var restoreWorkItem: DispatchWorkItem?

    init(style: Style) {
        self.style = style
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        symbolLayer.contentsGravity = .resizeAspect
        symbolLayer.contentsScale = 2
        layer?.addSublayer(symbolLayer)
        applyRestingState(on: nil)
    }

    deinit {
        restoreWorkItem?.cancel()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        symbolLayer.bounds = bounds
        symbolLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    func setConnectionFailed(_ failed: Bool, on button: NSButton) {
        isConnectionFailed = failed
        guard !isManualRefreshActive else { return }
        applyRestingState(on: button)
    }

    func setSilentRefreshing(_ refreshing: Bool, on button: NSButton) {
        guard isSilentRefreshing != refreshing else { return }
        isSilentRefreshing = refreshing
        guard !isManualRefreshActive else { return }
        applyRestingState(on: button)
    }

    @discardableResult
    func beginManualRefresh(on button: NSButton) -> Bool {
        guard button.isEnabled, !isManualRefreshActive else { return false }
        restoreWorkItem?.cancel()
        restoreWorkItem = nil
        isManualRefreshActive = true
        button.isEnabled = false
        setSymbol("arrow.clockwise", description: L10n.refreshNow, color: style.idleColor)
        startSpinAnimation(duration: 0.65, pulsing: false)
        return true
    }

    func showManualRefreshResult(_ success: Bool, on button: NSButton) {
        stopAnimations()
        restoreWorkItem?.cancel()
        isConnectionFailed = !success

        let symbolName = success ? "checkmark" : "exclamationmark"
        let description = success ? L10n.refreshSuccess : L10n.refreshFailure
        let tintColor = success ? style.successColor : style.failureColor
        setSymbol(symbolName, description: description, color: tintColor)
        button.setAccessibilityLabel(description)

        let restore = DispatchWorkItem { [weak self, weak button] in
            guard let self else { return }
            self.restoreWorkItem = nil
            self.isManualRefreshActive = false
            button?.isEnabled = true
            self.applyRestingState(on: button)
        }
        restoreWorkItem = restore
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: restore)
    }

    private func applyRestingState(on button: NSButton?) {
        if isSilentRefreshing {
            setSymbol("arrow.clockwise", description: L10n.refreshNow, color: style.idleColor)
            startSpinAnimation(duration: 2.2, pulsing: true)
            button?.setAccessibilityLabel(style.refreshAccessibility())
            return
        }

        stopAnimations()
        if isConnectionFailed {
            let description = style.failureAccessibility()
            setSymbol("exclamationmark", description: description, color: style.failureColor)
            button?.setAccessibilityLabel(description)
        } else {
            setSymbol("arrow.clockwise", description: L10n.refreshNow, color: style.idleColor)
            button?.setAccessibilityLabel(style.refreshAccessibility())
        }
    }

    private func startSpinAnimation(duration: CFTimeInterval, pulsing: Bool) {
        stopAnimations()
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -Double.pi * 2
        spin.duration = duration
        spin.repeatCount = .greatestFiniteMagnitude
        symbolLayer.add(spin, forKey: "refresh.spin")

        if pulsing {
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.45
            pulse.toValue = 0.95
            pulse.duration = 0.9
            pulse.autoreverses = true
            pulse.repeatCount = .greatestFiniteMagnitude
            symbolLayer.add(pulse, forKey: "refresh.pulse")
        }
    }

    private func stopAnimations() {
        symbolLayer.removeAnimation(forKey: "refresh.spin")
        symbolLayer.removeAnimation(forKey: "refresh.pulse")
        symbolLayer.opacity = 1
    }

    private func setSymbol(_ name: String, description: String, color: NSColor) {
        let scale = max(2, window?.backingScaleFactor ?? 2)
        symbolLayer.contentsScale = scale
        symbolLayer.contents = Self.tintedSymbol(name, description: description, color: color)?
            .layerContents(forContentsScale: scale)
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
}
