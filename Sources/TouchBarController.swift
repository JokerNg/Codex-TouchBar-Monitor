import AppKit

enum TouchBarProvider: String {
    case codex
    case antigravity
}

final class TouchBarController: NSObject, NSTouchBarDelegate {
    private enum TouchBarIdentifiers {
        static let touchBar = NSTouchBar.CustomizationIdentifier("com.wangjiaxuan666.CodexTouchBarMonitor.touchBar")
        static let limits = NSTouchBarItem.Identifier("com.wangjiaxuan666.CodexTouchBarMonitor.limits")
    }

    private let containerView = NSView()
    private let touchBarView = TouchBarRateLimitsView()
    private let antigravityView = AntigravityTouchBarView()
    private var currentState = RateLimitDisplayState.initial
    private var currentAntigravityState = AntigravityDisplayState.initial
    private(set) var activeProvider: TouchBarProvider = .codex
    private var presentedTouchBar: NSTouchBar?

    override init() {
        super.init()
        configureContainerView()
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

    func setActiveProvider(_ provider: TouchBarProvider) {
        activeProvider = provider
        touchBarView.isHidden = provider != .codex
        antigravityView.isHidden = provider != .antigravity
    }

    func showRefreshResult(_ success: Bool) {
        touchBarView.showRefreshResult(success)
    }

    func showAntigravityRefreshResult(_ success: Bool) {
        antigravityView.showRefreshResult(success)
    }

    func applyLanguage() {
        touchBarView.update(with: currentState)
        antigravityView.update(with: currentAntigravityState)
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
        touchBarView.update(with: currentState)
        antigravityView.update(with: currentAntigravityState)
        setActiveProvider(activeProvider)
        guard SystemModalTouchBar.present(touchBar) else {
            return false
        }

        presentedTouchBar = touchBar
        return true
    }

    func hideSystemTouchBar() {
        guard let touchBar = presentedTouchBar else {
            return
        }

        SystemModalTouchBar.dismiss(touchBar)
        presentedTouchBar = nil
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

    private func configureContainerView() {
        containerView.translatesAutoresizingMaskIntoConstraints = false
        touchBarView.translatesAutoresizingMaskIntoConstraints = false
        antigravityView.translatesAutoresizingMaskIntoConstraints = false

        containerView.addSubview(touchBarView)
        containerView.addSubview(antigravityView)

        NSLayoutConstraint.activate([
            containerView.widthAnchor.constraint(equalToConstant: 606),
            containerView.heightAnchor.constraint(equalToConstant: 30),

            touchBarView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            touchBarView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            touchBarView.topAnchor.constraint(equalTo: containerView.topAnchor),
            touchBarView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),

            antigravityView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            antigravityView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            antigravityView.topAnchor.constraint(equalTo: containerView.topAnchor),
            antigravityView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])

        setActiveProvider(activeProvider)
    }
}
