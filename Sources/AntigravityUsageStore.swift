import Foundation

protocol AntigravityUsageStoreDelegate: AnyObject {
    func antigravityUsageStore(_ store: AntigravityUsageStore, didUpdate state: AntigravityDisplayState)
}

final class AntigravityUsageStore {
    weak var delegate: AntigravityUsageStoreDelegate?
    var onManualRefreshResult: ((Bool) -> Void)?
    var onRefreshingChanged: ((Bool) -> Void)?

    private let client = AntigravityUsageClient()
    private let refreshInterval: TimeInterval = 120
    private var timer: Timer?
    private var state = AntigravityDisplayState.initial
    private var pollingActive = false
    private var needsRefreshOnResume = false
    private var refreshInFlight = false
    private var manualRefreshPending = false
    private var manualRefreshTimeout: DispatchWorkItem?

    func setPollingActive(_ active: Bool) {
        pollingActive = active
        guard active else {
            timer?.invalidate()
            timer = nil
            return
        }

        startTimer()
        let isStale = needsRefreshOnResume
            || state.lastUpdated.map { Date().timeIntervalSince($0) >= refreshInterval } ?? true
        if isStale {
            needsRefreshOnResume = false
            refresh()
        }
    }

    func markNeedsRefresh() {
        needsRefreshOnResume = true
    }

    func stop() {
        finishManualRefresh(false)
        pollingActive = false
        needsRefreshOnResume = false
        setRefreshInFlight(false)
        timer?.invalidate()
        timer = nil
    }

    func refreshManually() {
        guard !manualRefreshPending else { return }
        manualRefreshPending = true
        let timeout = DispatchWorkItem { [weak self] in
            self?.finishManualRefresh(false)
        }
        manualRefreshTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: timeout)
        refresh(force: true)
    }

    func refresh(force: Bool = false) {
        guard !refreshInFlight else {
            return
        }
        guard force || pollingActive else {
            return
        }

        needsRefreshOnResume = false
        setRefreshInFlight(true)
        if state.lastUpdated == nil {
            state.connectionState = .loading
            state.lastError = nil
            publish()
        }

        client.fetchUsage { [weak self] result in
            guard let self else { return }
            self.setRefreshInFlight(false)

            switch result {
            case .success(let response):
                let groups = (response.command?.data?.groups ?? []).map(AntigravityQuotaGroupDisplay.init)
                self.state.groups = groups
                if groups.isEmpty {
                    let rawSummary = response.command?.data?.description ?? response.response
                    let cleaned = rawSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.state.summaryText = (cleaned?.isEmpty == false) ? cleaned : nil
                } else {
                    self.state.summaryText = nil
                }
                self.state.lastUpdated = Date()
                self.state.connectionState = .connected
                self.state.lastError = nil
                self.publish()
                self.finishManualRefresh(true)

            case .failure(let error):
                self.state.connectionState = .failed
                self.state.lastError = error.localizedDescription
                self.publish()
                self.finishManualRefresh(false)
            }
        }
    }

    private func startTimer() {
        timer?.invalidate()
        let newTimer = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        timer = newTimer
        RunLoop.main.add(newTimer, forMode: .common)
    }

    private func finishManualRefresh(_ success: Bool) {
        guard manualRefreshPending else { return }
        manualRefreshPending = false
        manualRefreshTimeout?.cancel()
        manualRefreshTimeout = nil
        onManualRefreshResult?(success)
    }

    private func setRefreshInFlight(_ active: Bool) {
        guard refreshInFlight != active else { return }
        refreshInFlight = active
        onRefreshingChanged?(active)
    }

    private func publish() {
        delegate?.antigravityUsageStore(self, didUpdate: state)
    }
}
