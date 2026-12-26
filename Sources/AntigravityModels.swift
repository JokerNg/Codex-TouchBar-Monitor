import Foundation

struct AgyUsageCLIResponse: Decodable {
    let status: String?
    let response: String?
    let command: AgyUsageCommand?
}

struct AgyUsageCommand: Decodable {
    let name: String?
    let data: AgyUsageData?
}

struct AgyUsageData: Decodable {
    let description: String?
    let groups: [AgyQuotaGroup]?
}

struct AgyQuotaGroup: Decodable {
    let name: String
    let description: String?
    let buckets: [AgyQuotaBucket]?
}

struct AgyQuotaBucket: Decodable {
    let id: String?
    let name: String?
    let description: String?
    let window: String?
    let remainingFraction: Double?
    let resetTime: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case description
        case window
        case remainingFraction = "remaining_fraction"
        case resetTime = "reset_time"
    }
}

struct AntigravityBucketDetail: Equatable {
    let window: String
    let name: String
    let description: String?
    let meter: LimitMeter
}

struct AntigravityQuotaGroupDisplay: Equatable {
    let name: String
    let shortTitle: String
    let description: String?
    let fiveHour: LimitMeter?
    let weekly: LimitMeter?
    let buckets: [AntigravityBucketDetail]

    init(group: AgyQuotaGroup) {
        self.name = group.name
        self.shortTitle = Self.makeShortTitle(from: group.name)
        self.description = group.description

        var parsedFiveHour: LimitMeter?
        var parsedWeekly: LimitMeter?
        var details: [AntigravityBucketDetail] = []

        for bucket in group.buckets ?? [] {
            guard let fraction = bucket.remainingFraction else { continue }
            let meter = LimitMeter(
                remainingFraction: fraction,
                resetDate: Self.parseISO8601(bucket.resetTime)
            )
            let windowKey = (bucket.window ?? bucket.id ?? "").lowercased()
            if windowKey == "5h" || windowKey.contains("5h") {
                parsedFiveHour = meter
            } else if windowKey == "weekly" || windowKey.contains("week") {
                parsedWeekly = meter
            }
            details.append(AntigravityBucketDetail(
                window: bucket.window ?? bucket.id ?? "",
                name: bucket.name ?? bucket.window ?? "",
                description: bucket.description,
                meter: meter
            ))
        }

        self.fiveHour = parsedFiveHour
        self.weekly = parsedWeekly
        self.buckets = details
    }

    private static func makeShortTitle(from name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("claude") { return "Claude" }
        if lower.contains("gemini") { return "Gemini" }
        if lower.contains("gpt") { return "GPT" }
        return name.split(separator: " ").first.map(String.init) ?? name
    }

    private static func parseISO8601(_ value: String?) -> Date? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }
}

enum AntigravityConnectionState: Equatable {
    case idle
    case loading
    case connected
    case failed
}

struct AntigravityDisplayState: Equatable {
    var groups: [AntigravityQuotaGroupDisplay]
    var summaryText: String?
    var lastUpdated: Date?
    var connectionState: AntigravityConnectionState
    var lastError: String?

    static let initial = AntigravityDisplayState(
        groups: [],
        summaryText: nil,
        lastUpdated: nil,
        connectionState: .idle,
        lastError: nil
    )

    var primaryGroup: AntigravityQuotaGroupDisplay? {
        groups.first { $0.name.lowercased().contains("gemini") } ?? groups.first
    }

    var secondaryGroup: AntigravityQuotaGroupDisplay? {
        guard let primary = primaryGroup else { return nil }
        return groups.first { group in
            group != primary && (
                group.name.lowercased().contains("claude") ||
                group.name.lowercased().contains("gpt")
            )
        } ?? groups.first { $0 != primary }
    }
}
