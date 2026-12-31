import Foundation

struct GetAccountRateLimitsResponse: Codable {
    let rateLimits: RateLimitSnapshot
    let rateLimitsByLimitId: [String: RateLimitSnapshot]?
    let rateLimitResetCredits: RateLimitResetCreditsResponse?
}

struct GetAccountUsageResponse: Codable {
    let summary: AccountUsageSummary?
    let dailyUsageBuckets: [DailyUsageBucket]?
}

struct AccountUsageSummary: Codable {
    let lifetimeTokens: Int?
}

struct DailyUsageBucket: Codable, Equatable {
    let startDate: String
    let tokens: Int
}

struct RateLimitSnapshot: Codable {
    let limitId: String?
    let limitName: String?
    let primary: RateLimitWindow?
    let secondary: RateLimitWindow?
}

struct RateLimitWindow: Codable {
    let usedPercent: Double
    let windowDurationMins: Double?
    let resetsAt: Double?
}

struct RateLimitResetCreditsResponse: Codable {
    let availableCount: Int
    let credits: [RateLimitResetCreditResponse]?
}

struct RateLimitResetCreditResponse: Codable {
    let status: String?
    let expiresAt: Double?
}

enum ResetTimeDisplay {
    private static let defaultsKey = "fiveHourResetCountdown"

    static var prefersCountdown: Bool {
        get {
            guard UserDefaults.standard.object(forKey: defaultsKey) != nil else {
                return true
            }
            return UserDefaults.standard.bool(forKey: defaultsKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: defaultsKey)
        }
    }

    static func toggle() {
        prefersCountdown = !prefersCountdown
    }
}

struct LimitMeter: Equatable {
    let remainingPercent: Double
    private let resetDate: Date?

    var remainingText: String {
        "\(Int(remainingPercent.rounded()))%"
    }

    var resetText: String {
        guard let resetDate else {
            return "--"
        }
        return L10n.dateTime(resetDate)
    }

    func resetText(preferCountdown: Bool, now: Date = Date()) -> String {
        guard let resetDate else {
            return "--"
        }
        if preferCountdown {
            return L10n.countdownText(until: resetDate, now: now)
        }
        return L10n.dateTime(resetDate)
    }

    init(window: RateLimitWindow) {
        self.remainingPercent = max(0, min(100, 100 - window.usedPercent))
        self.resetDate = Self.date(fromEpoch: window.resetsAt)
    }

    init(remainingFraction: Double, resetDate: Date?) {
        self.remainingPercent = max(0, min(100, remainingFraction * 100))
        self.resetDate = resetDate
    }

    private static func date(fromEpoch value: Double?) -> Date? {
        guard let value else {
            return nil
        }

        let seconds = value > 10_000_000_000 ? value / 1000 : value
        return Date(timeIntervalSince1970: seconds)
    }
}

struct RateLimitDisplayState: Equatable {
    var fiveHour: LimitMeter?
    var weekly: LimitMeter?
    var resetCredits: ResetCreditSummary?
    var tokenUsage: TokenUsageSummary?
    var lastUpdated: Date?
    var connectionState: RateLimitConnectionState
    var lastError: String?

    static let initial = RateLimitDisplayState(
        fiveHour: nil,
        weekly: nil,
        resetCredits: nil,
        tokenUsage: nil,
        lastUpdated: nil,
        connectionState: .idle,
        lastError: nil
    )
}

enum RateLimitConnectionState: Equatable {
    case idle
    case connecting
    case connected
    case failed
}

struct ResetCreditSummary: Equatable {
    let availableCount: Int
    let earliestExpirationDate: Date?

    var isExpiringSoon: Bool {
        guard let earliestExpirationDate else {
            return false
        }
        return earliestExpirationDate.timeIntervalSinceNow <= 3 * 24 * 60 * 60
    }

    var expirationText: String {
        guard let earliestExpirationDate else {
            return "--"
        }
        return L10n.dateTime(earliestExpirationDate)
    }

    init(response: RateLimitResetCreditsResponse) {
        availableCount = max(0, response.availableCount)
        earliestExpirationDate = response.credits?
            .filter { $0.status == nil || $0.status == "available" }
            .compactMap { credit in
                guard let value = credit.expiresAt else {
                    return nil
                }
                let seconds = value > 10_000_000_000 ? value / 1000 : value
                return Date(timeIntervalSince1970: seconds)
            }
            .min()
    }
}

struct TokenUsageSummary: Equatable {
    let cumulativeTokens: Int?
    let dailyUsageBuckets: [DailyUsageBucket]

    init(response: GetAccountUsageResponse) {
        dailyUsageBuckets = response.dailyUsageBuckets ?? []
        cumulativeTokens = response.summary?.lifetimeTokens
    }

    var cumulativeText: String {
        L10n.cumulativeText(cumulativeTokens)
    }
}
