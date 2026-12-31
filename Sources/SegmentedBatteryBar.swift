import AppKit

extension ResetTimeDisplay {
    static func font(size: CGFloat, preferCountdown: Bool) -> NSFont {
        if preferCountdown, L10n.isEnglish {
            return .monospacedSystemFont(ofSize: size, weight: .semibold)
        }
        return .monospacedDigitSystemFont(ofSize: size, weight: .semibold)
    }
}

extension NSColor {
    func srgbBlended(with other: NSColor, fraction t: CGFloat) -> NSColor {
        let clamped = max(0, min(1, t))
        guard clamped > 0 else { return self }
        guard clamped < 1 else { return other }
        guard let a = usingColorSpace(.sRGB), let b = other.usingColorSpace(.sRGB) else {
            return self
        }
        return NSColor(
            srgbRed: a.redComponent + (b.redComponent - a.redComponent) * clamped,
            green: a.greenComponent + (b.greenComponent - a.greenComponent) * clamped,
            blue: a.blueComponent + (b.blueComponent - a.blueComponent) * clamped,
            alpha: a.alphaComponent + (b.alphaComponent - a.alphaComponent) * clamped
        )
    }
}

enum QuotaDecayPalette {
    static let lowStart = NSColor(srgbRed: 1.000, green: 0.439, blue: 0.553, alpha: 1.0) // #FF708D
    static let lowMid = NSColor(srgbRed: 0.910, green: 0.482, blue: 0.722, alpha: 1.0)   // #E87BB8
    static let lowEnd = NSColor(srgbRed: 1.000, green: 0.702, blue: 0.776, alpha: 1.0)   // #FFB3C6

    static func fraction(for remainingPercent: Double) -> CGFloat {
        let clamped = max(0, min(100, remainingPercent))
        guard clamped < 60 else { return 0 }
        return CGFloat((60 - clamped) / 60)
    }
}

enum CodexPalette {
    static let periwinkle = NSColor(srgbRed: 0.620, green: 0.616, blue: 1.000, alpha: 1.0) // #9E9DFF
    static let mistBlue = NSColor(srgbRed: 0.651, green: 0.722, blue: 1.000, alpha: 1.0)   // #A6B8FF
    static let iceBlue = NSColor(srgbRed: 0.812, green: 0.902, blue: 1.000, alpha: 1.0)    // #CFE6FF
    static let track = NSColor(srgbRed: 0.141, green: 0.145, blue: 0.169, alpha: 0.95)     // #24252B
    static let divider = periwinkle.withAlphaComponent(0.66)                               // #9E9DFF @ 66%
    static let success = NSColor(srgbRed: 0.020, green: 0.875, blue: 0.447, alpha: 1.0)    // #05DF72
    static let danger = NSColor(srgbRed: 1.000, green: 0.396, blue: 0.408, alpha: 1.0)     // #FF6568
    static let todayText = NSColor(srgbRed: 0.863, green: 0.894, blue: 1.000, alpha: 1.0)  // #DCE4FF
    static let resetText = NSColor(srgbRed: 0.620, green: 0.651, blue: 0.737, alpha: 1.0)  // #9EA6BC

    static func titleTextColor(for remainingPercent: Double) -> NSColor {
        periwinkle.srgbBlended(with: QuotaDecayPalette.lowStart, fraction: QuotaDecayPalette.fraction(for: remainingPercent))
    }

    static func remainingText(for remainingPercent: Double) -> NSColor {
        iceBlue.srgbBlended(with: QuotaDecayPalette.lowEnd, fraction: QuotaDecayPalette.fraction(for: remainingPercent))
    }

    static let heatmapLevels: [NSColor] = [
        NSColor(srgbRed: 0.125, green: 0.125, blue: 0.141, alpha: 1.0), // #202024
        NSColor(srgbRed: 0.184, green: 0.188, blue: 0.341, alpha: 1.0), // #2F3057
        NSColor(srgbRed: 0.290, green: 0.302, blue: 0.541, alpha: 1.0), // #4A4D8A
        NSColor(srgbRed: 0.427, green: 0.443, blue: 0.745, alpha: 1.0), // #6D71BE
        NSColor(srgbRed: 0.620, green: 0.616, blue: 1.000, alpha: 1.0), // #9E9DFF
        NSColor(srgbRed: 0.812, green: 0.902, blue: 1.000, alpha: 1.0)  // #CFE6FF
    ]
}

final class SegmentedBatteryBar: NSView {
    enum Style {
        case codex
        case googleGradient
    }

    var style: Style = .codex {
        didSet {
            needsDisplay = true
        }
    }

    var remainingPercent: Double = 0 {
        didSet {
            needsDisplay = true
        }
    }

    var isDimmed: Bool = false {
        didSet {
            needsDisplay = true
        }
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 180, height: 11)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let trackRect = NSRect(
            x: bounds.minX,
            y: bounds.midY - 2.5,
            width: max(0, bounds.width),
            height: 5
        )
        let trackPath = NSBezierPath(
            roundedRect: trackRect,
            xRadius: trackRect.height / 2,
            yRadius: trackRect.height / 2
        )
        let progress = CGFloat(max(0, min(100, remainingPercent)) / 100)
        let progressWidth = trackRect.width * progress
        let isExhausted = !isDimmed && progressWidth <= 0

        let trackFill = isExhausted
            ? trackColor.srgbBlended(with: QuotaDecayPalette.lowStart, fraction: 0.16)
            : trackColor
        trackFill.setFill()
        trackPath.fill()

        if isExhausted {
            let strokeRect = trackRect.insetBy(dx: 0.25, dy: 0.25)
            let strokePath = NSBezierPath(
                roundedRect: strokeRect,
                xRadius: strokeRect.height / 2,
                yRadius: strokeRect.height / 2
            )
            strokePath.lineWidth = 0.5
            QuotaDecayPalette.lowStart.withAlphaComponent(0.58).setStroke()
            strokePath.stroke()
            return
        }

        guard !isDimmed, progressWidth > 0 else {
            return
        }

        let progressRect = NSRect(
            x: trackRect.minX,
            y: trackRect.minY,
            width: progressWidth,
            height: trackRect.height
        )
        let progressPath = NSBezierPath(
            roundedRect: progressRect,
            xRadius: progressRect.height / 2,
            yRadius: progressRect.height / 2
        )
        if let gradient = progressGradient {
            gradient.draw(in: progressPath, angle: 0)
        } else {
            CodexPalette.mistBlue.withAlphaComponent(0.96).setFill()
            progressPath.fill()
        }
    }

    private var progressGradient: NSGradient? {
        let t = QuotaDecayPalette.fraction(for: remainingPercent)
        switch style {
        case .codex:
            let start = CodexPalette.periwinkle.srgbBlended(with: QuotaDecayPalette.lowStart, fraction: t)
            let mid = CodexPalette.mistBlue.srgbBlended(with: QuotaDecayPalette.lowMid, fraction: t)
            let end = CodexPalette.iceBlue.srgbBlended(with: QuotaDecayPalette.lowEnd, fraction: t)
            return NSGradient(colorsAndLocations:
                (start.withAlphaComponent(0.96), 0.0),
                (mid.withAlphaComponent(0.96), 0.48),
                (end.withAlphaComponent(0.96), 1.0)
            )
        case .googleGradient:
            let start = GooglePalette.barStart.srgbBlended(with: QuotaDecayPalette.lowStart, fraction: t)
            let mid = GooglePalette.barMid.srgbBlended(with: QuotaDecayPalette.lowMid, fraction: t)
            let end = GooglePalette.barEnd.srgbBlended(with: QuotaDecayPalette.lowEnd, fraction: t)
            return NSGradient(colorsAndLocations:
                (start.withAlphaComponent(0.96), 0.0),
                (mid.withAlphaComponent(0.96), 0.52),
                (end.withAlphaComponent(0.96), 1.0)
            )
        }
    }

    private var trackColor: NSColor {
        switch style {
        case .codex:
            return CodexPalette.track
        case .googleGradient:
            return GooglePalette.track
        }
    }
}
