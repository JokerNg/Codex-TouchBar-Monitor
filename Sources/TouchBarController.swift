import AppKit
import QuartzCore

enum TouchBarProvider: String {
    case codex
    case antigravity
}

private final class ProviderSlotView: NSView {
    var isInteractive = true

    override func hitTest(_ point: NSPoint) -> NSView? {
        isInteractive ? super.hitTest(point) : nil
    }
}

final class TouchBarController: NSObject, NSTouchBarDelegate {
    private enum TouchBarIdentifiers {
        static let touchBar = NSTouchBar.CustomizationIdentifier("com.wangjiaxuan666.CodexTouchBarMonitor.touchBar")
        static let limits = NSTouchBarItem.Identifier("com.wangjiaxuan666.CodexTouchBarMonitor.limits")
    }

    private let containerView = NSView()
    private let codexSlot = ProviderSlotView()
    private let antigravitySlot = ProviderSlotView()
    private let touchBarView = TouchBarRateLimitsView()
    private let antigravityView = AntigravityTouchBarView()
    private var currentState = RateLimitDisplayState.initial
    private var currentAntigravityState = AntigravityDisplayState.initial
    private(set) var activeProvider: TouchBarProvider = .codex
    private var presentedTouchBar: NSTouchBar?
    private var countdownTimer: Timer?
    private var transitionTimer: Timer?

    override init() {
        super.init()
        configureContainerView()
    }

    deinit {
        countdownTimer?.invalidate()
        transitionTimer?.invalidate()
    }

    var isTouchBarVisible: Bool {
        presentedTouchBar != nil
    }

    var onRefresh: (() -> Void)? {
        get { touchBarView.onRefresh }
        set { touchBarView.onRefresh = newValue }
    }

    var onAntigravityRefresh: (() -> Void)? {
        get { antigravityView.onRefresh }
        set { antigravityView.onRefresh = newValue }
    }

    func setActiveProvider(_ provider: TouchBarProvider, animated: Bool = false) {
        let previousProvider = activeProvider
        activeProvider = provider
        transitionTimer?.invalidate()
        transitionTimer = nil

        let incoming = slot(for: provider)
        let outgoing = slot(for: provider == .codex ? .antigravity : .codex)

        incoming.isInteractive = true
        outgoing.isInteractive = false

        guard animated, previousProvider != provider, isTouchBarVisible else {
            incoming.alphaValue = 1
            outgoing.alphaValue = 0
            return
        }

        let startTime = CACurrentMediaTime()
        let startOutgoingAlpha = outgoing.alphaValue
        let startIncomingAlpha = incoming.alphaValue
        let fadeOutDuration: CFTimeInterval = 0.16
        let fadeInDelay: CFTimeInterval = 0.12
        let fadeInDuration: CFTimeInterval = 0.26
        let totalDuration = fadeInDelay + fadeInDuration

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            let elapsed = CACurrentMediaTime() - startTime

            let outProgress = min(1.0, max(0.0, elapsed / fadeOutDuration))
            let outEased = outProgress * outProgress * (3 - 2 * outProgress)
            outgoing.alphaValue = startOutgoingAlpha * CGFloat(1 - outEased)

            if elapsed >= fadeInDelay {
                let inProgress = min(1.0, max(0.0, (elapsed - fadeInDelay) / fadeInDuration))
                let inEased = 1 - pow(1 - inProgress, 3)
                incoming.alphaValue = startIncomingAlpha + (1 - startIncomingAlpha) * CGFloat(inEased)
            }

            if elapsed >= totalDuration {
                outgoing.alphaValue = 0
                incoming.alphaValue = 1
                timer.invalidate()
                if self.transitionTimer === timer {
                    self.transitionTimer = nil
                }
            }
        }
        transitionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func showRefreshResult(_ success: Bool) {
        touchBarView.showRefreshResult(success)
    }

    func showAntigravityRefreshResult(_ success: Bool) {
        antigravityView.showRefreshResult(success)
    }

    func setCodexRefreshing(_ refreshing: Bool) {
        touchBarView.setSilentRefreshing(refreshing)
    }

    func setAntigravityRefreshing(_ refreshing: Bool) {
        antigravityView.setSilentRefreshing(refreshing)
    }

    func applyLanguage() {
        refreshDisplayedViews()
    }

    func makeQuotaTouchBar() -> NSTouchBar {
        let touchBar = NSTouchBar()
        touchBar.customizationIdentifier = TouchBarIdentifiers.touchBar
        touchBar.delegate = self
        touchBar.defaultItemIdentifiers = [TouchBarIdentifiers.limits]
        return touchBar
    }

    @discardableResult
    func showSystemTouchBar() -> Bool {
        if presentedTouchBar != nil {
            return true
        }

        let touchBar = makeQuotaTouchBar()
        refreshDisplayedViews()
        setActiveProvider(activeProvider, animated: false)
        guard SystemModalTouchBar.present(touchBar) else {
            return false
        }

        presentedTouchBar = touchBar
        syncCountdownTimer()
        return true
    }

    func hideSystemTouchBar() {
        guard let touchBar = presentedTouchBar else {
            return
        }

        transitionTimer?.invalidate()
        transitionTimer = nil
        SystemModalTouchBar.dismiss(touchBar)
        presentedTouchBar = nil
        syncCountdownTimer()
    }

    func update(with state: RateLimitDisplayState) {
        currentState = state
        touchBarView.update(with: state)
    }

    func updateAntigravity(with state: AntigravityDisplayState) {
        currentAntigravityState = state
        antigravityView.update(with: state)
    }

    func updateLocalUsage(_ usage: LocalUsageSnapshot?, warning: String?) {
        touchBarView.updateLocalUsage(usage, warning: warning, state: currentState)
    }

    func applyDefaultPage() {
        touchBarView.applyDefaultPage()
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        switch identifier {
        case TouchBarIdentifiers.limits:
            let item = NSCustomTouchBarItem(identifier: identifier)
            item.view = containerView
            return item
        default:
            return nil
        }
    }

    private func slot(for provider: TouchBarProvider) -> ProviderSlotView {
        provider == .codex ? codexSlot : antigravitySlot
    }

    private func toggleResetDisplayMode() {
        ResetTimeDisplay.toggle()
        refreshDisplayedViews()
        syncCountdownTimer()
    }

    private func refreshDisplayedViews() {
        touchBarView.update(with: currentState)
        antigravityView.update(with: currentAntigravityState)
    }

    private func syncCountdownTimer() {
        guard isTouchBarVisible, ResetTimeDisplay.prefersCountdown else {
            countdownTimer?.invalidate()
            countdownTimer = nil
            return
        }
        guard countdownTimer == nil else { return }
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            self?.refreshDisplayedViews()
        }
        countdownTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func configureContainerView() {
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.wantsLayer = true

        for (slot, child) in [(codexSlot, touchBarView), (antigravitySlot, antigravityView)] {
            slot.translatesAutoresizingMaskIntoConstraints = false
            slot.wantsLayer = true
            slot.layerContentsRedrawPolicy = .onSetNeedsDisplay
            child.translatesAutoresizingMaskIntoConstraints = false
            slot.addSubview(child)
            containerView.addSubview(slot)

            NSLayoutConstraint.activate([
                slot.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
                slot.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
                slot.topAnchor.constraint(equalTo: containerView.topAnchor),
                slot.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),

                child.leadingAnchor.constraint(equalTo: slot.leadingAnchor),
                child.trailingAnchor.constraint(equalTo: slot.trailingAnchor),
                child.topAnchor.constraint(equalTo: slot.topAnchor),
                child.bottomAnchor.constraint(equalTo: slot.bottomAnchor)
            ])
        }

        touchBarView.onToggleResetDisplayMode = { [weak self] in
            self?.toggleResetDisplayMode()
        }
        antigravityView.onToggleResetDisplayMode = { [weak self] in
            self?.toggleResetDisplayMode()
        }

        NSLayoutConstraint.activate([
            containerView.widthAnchor.constraint(equalToConstant: 606),
            containerView.heightAnchor.constraint(equalToConstant: 30)
        ])

        setActiveProvider(activeProvider, animated: false)
    }
}
