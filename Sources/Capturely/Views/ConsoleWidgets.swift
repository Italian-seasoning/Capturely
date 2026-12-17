import SwiftUI
import AppKit
import Observation

@MainActor @Observable
final class ThemePreferences {
    static let shared = ThemePreferences()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, now: Date = Date()) {
        self.defaults = defaults
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let seasonal = calendar.component(.month, from: now) == 12 ? "workshop" : "graphite"
        let selected = defaults.string(forKey: "themePalette") ?? seasonal
        palette = selected
        rgb = defaults.object(forKey: "themeAccentRGB") as? Int ?? Self.accent(for: selected)
    }

    var palette: String {
        didSet { defaults.set(palette, forKey: "themePalette") }
    }
    var isCyberpunk: Bool { palette == "cyberpunk" }
    var isLight: Bool { palette == "daylight" }
    /// Christmas "toy workshop": pine plastic, keycap red, cream legends, a light string for the replay buffer.
    var isWorkshop: Bool { palette == "workshop" }
    func selectPalette(_ value: String) {
        palette = value
        rgb = Self.accent(for: value)
    }

    private static func accent(for palette: String) -> Int {
        switch palette {
        case "cyberpunk": 0xF5FF32
        case "daylight": 0xD6334A
        case "harbor": 0xFF6B9A
        case "neon": 0x2EE6C9
        case "workshop": 0xE23A3F
        default: 0xFFC83D
        }
    }

    var rgb: Int {
        didSet { defaults.set(rgb, forKey: "themeAccentRGB") }
    }
    var color: Color {
        get { Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255) }
        set {
            guard let color = NSColor(newValue).usingColorSpace(.sRGB) else { return }
            rgb = (Int((color.redComponent * 255).rounded()) << 16)
                | (Int((color.greenComponent * 255).rounded()) << 8)
                | Int((color.blueComponent * 255).rounded())
        }
    }
}

/// Colors. Dark palettes sit on a blueberry ink, not black; the accent is the user's pick (toy yellow by default).
@MainActor
enum CyberTheme {
    private static func color(_ value: Int) -> Color {
        Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
    static func color(hex value: Int) -> Color { color(value) }
    private static func pick(light: Int, harbor: Int, neon: Int, graphite: Int, workshop: Int, cyberpunk: Int) -> Color {
        let theme = ThemePreferences.shared
        return color(theme.isCyberpunk ? cyberpunk : theme.isLight ? light : theme.palette == "harbor" ? harbor : theme.palette == "neon" ? neon : theme.isWorkshop ? workshop : graphite)
    }
    static var void: Color { pick(light: 0xF1F2F8, harbor: 0x0F2236, neon: 0x16172A, graphite: 0x1C1F33, workshop: 0x0E2A1E, cyberpunk: 0x090B13) }
    static var panel: Color { pick(light: 0xFFFFFF, harbor: 0x17304A, neon: 0x20223A, graphite: 0x262A42, workshop: 0x15382A, cyberpunk: 0x121622) }
    static var panelRaised: Color { pick(light: 0xE4E7F2, harbor: 0x21405E, neon: 0x2B2E4C, graphite: 0x30355A, workshop: 0x1E4A37, cyberpunk: 0x202739) }
    static var red: Color { ThemePreferences.shared.color }
    static var deepRed: Color { red.opacity(0.3) }
    static var text: Color { pick(light: 0x1E2133, harbor: 0xF2F6FB, neon: 0xF4F3FF, graphite: 0xF5F3FF, workshop: 0xFFF4DE, cyberpunk: 0xF4F7FF) }
    static var muted: Color { pick(light: 0x585D78, harbor: 0xA6B9CC, neon: 0xABAACB, graphite: 0xA9ACC8, workshop: 0xC4C7A6, cyberpunk: 0xBDC6DD) }
    static var dim: Color { pick(light: 0x8A8FA8, harbor: 0x6C8299, neon: 0x6E6D96, graphite: 0x6C7096, workshop: 0x7C9682, cyberpunk: 0x929FBB) }
    // Pick the higher contrast label even when the user overrides the palette accent.
    static func usesBlackLabel(rgb: Int) -> Bool {
        func linear(_ channel: Int) -> Double {
            let value = Double(channel & 255) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(rgb >> 16) + 0.7152 * linear(rgb >> 8) + 0.0722 * linear(rgb)
        return luminance > sqrt(0.0525) - 0.05
    }
    static var onAccent: Color { usesBlackLabel(rgb: ThemePreferences.shared.rgb) ? .black : .white }
    static let coral = Color(red: 1.0, green: 0.36, blue: 0.36)
    static let warning = Color(red: 1.0, green: 0.62, blue: 0.26)
    static let success = Color(red: 0.31, green: 0.82, blue: 0.55)
    static var cyan: Color { pick(light: 0x2F6FDB, harbor: 0x8CCBFF, neon: 0xA98BFF, graphite: 0x7EB0FF, workshop: 0xF2C14E, cyberpunk: 0x36F5FF) }
    static var panelEdge: Color { ThemePreferences.shared.isCyberpunk ? cyan.opacity(0.30) : text.opacity(0.07) }
    static let shadow = Color(red: 0.0, green: 0.0, blue: 0.0)
}

/// One type family (SF Rounded) on a fixed scale: 11 · 12 · 13 · 15 · 20 · 30, plus heavy digits for counters.
enum CapType {
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
    static let display = rounded(30, .heavy)
    static let title = rounded(20, .bold)
    static let pageHeading = Font.system(size: 18, weight: .semibold)
    static let control = Font.system(size: 13, weight: .semibold)
    static let technicalLabel = Font.system(size: 11, weight: .medium, design: .monospaced)
    static let headline = rounded(15, .semibold)
    static let body = rounded(13)
    static let label = rounded(12, .medium)
    static let caption = rounded(11)
    /// Counters and timers: tabular digits so they don't jitter as they change.
    static func number(_ size: CGFloat) -> Font { rounded(size, .black).monospacedDigit() }
}

/// Kept under its old name so every call site moves to rounded corners at once; `cut` is now a corner radius hint.
struct CutCornerRectangle: Shape {
    var cut: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: cut + 4, style: .continuous).path(in: rect)
    }
}

struct CyberPanel<Content: View>: View {
    var content: Content
    var padding: CGFloat
    var cut: CGFloat
    var isHot: Bool

    init(padding: CGFloat = 14, cut: CGFloat = 10, isHot: Bool = false, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.padding = padding
        self.cut = cut
        self.isHot = isHot
    }

    var body: some View {
        content
            .padding(padding)
            .padding(.top, ThemePreferences.shared.isWorkshop ? 8 : 0)
            .background(
                CutCornerRectangle(cut: cut)
                    .fill(isHot ? CyberTheme.panelRaised : CyberTheme.panel)
                    .overlay { if ThemePreferences.shared.isCyberpunk { ReplayCircuitBoard() } }
                    .overlay(alignment: .top) { WorkshopSnowCap() }
                    .clipShape(CutCornerRectangle(cut: cut))
                    .overlay(
                        CutCornerRectangle(cut: cut)
                            .stroke(isHot ? CyberTheme.red.opacity(0.45) : CyberTheme.panelEdge, lineWidth: 1)
                    )
            )
            .modifier(CyberBezel())
    }
}

/// Capsule buttons. Primary sits on a darker "plastic lip" that it presses into, like a toy key.
struct CyberButtonStyle: ButtonStyle {
    var tone: Tone = .secondary
    var isEnabled: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    enum Tone {
        case primary
        case secondary
        case danger
        case ghost
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        let isPrimary = tone == .primary
        let cyber = ThemePreferences.shared.isCyberpunk
        let shape = cyber ? AnyShape(CyberHousing()) : AnyShape(Capsule())
        return configuration.label
            .font(cyber ? CapType.control : CapType.rounded(13, .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .frame(minHeight: 32)
            .background(shape.fill(fill(isPressed: pressed)))
            .overlay(shape.stroke(stroke, lineWidth: 1))
            .offset(y: isPrimary && pressed ? 2 : 0)
            .background {
                if isPrimary { shape.fill(CyberTheme.red).brightness(-0.28).offset(y: 3) }
            }
            .padding(.bottom, isPrimary ? 3 : 0)
            .opacity(isEnabled ? 1 : (cyber ? 0.74 : 0.45))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: pressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
            .onHover { isHovered = $0 }
            .contentShape(shape)
    }

    private var foreground: Color {
        switch tone {
        case .primary: return CyberTheme.onAccent
        case .danger: return CyberTheme.coral
        case .ghost: return isHovered ? CyberTheme.text : CyberTheme.muted
        case .secondary: return CyberTheme.text
        }
    }

    private var stroke: Color {
        switch tone {
        case .danger: return CyberTheme.coral.opacity(0.5)
        case .secondary: return CyberTheme.text.opacity(isHovered ? 0.18 : 0.08)
        case .primary, .ghost: return .clear
        }
    }

    private func fill(isPressed: Bool) -> Color {
        switch tone {
        case .primary: return CyberTheme.red
        case .danger: return CyberTheme.coral.opacity(isPressed ? 0.22 : 0.12)
        case .secondary: return isPressed ? CyberTheme.panel : CyberTheme.panelRaised
        case .ghost: return CyberTheme.text.opacity(isHovered ? 0.06 : 0)
        }
    }
}

struct CyberSectionTitle: View {
    var title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(CapType.headline)
                .foregroundStyle(CyberTheme.text)
            if let detail {
                Text(detail)
                    .font(CapType.caption)
                    .foregroundStyle(CyberTheme.muted)
            }
            Spacer(minLength: 0)
        }
    }
}

struct ConsoleCard<Content: View>: View {
    var content: Content
    var padding: CGFloat

    init(padding: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.padding = padding
    }

    var body: some View {
        CyberPanel(padding: padding, cut: 10) {
            content
        }
    }
}

struct QuickSettingTile: View {
    var label: String
    var value: String
    var systemImage: String
    var meterFraction: Double? = nil
    var meterStyle: MeterBar.Style = .neutral
    var audioLevels: [Double] = []
    var reduceMotion: Bool = false
    var tint: Color = .white.opacity(0.74)

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 14)
                Text(label)
                    .font(CapType.label)
                    .foregroundStyle(CyberTheme.muted)
                Spacer()
            }

            Text(value)
                .font(CapType.headline)
                .foregroundStyle(CyberTheme.text)
                .lineLimit(1)

            if hasMeter {
                Group {
                    if !audioLevels.isEmpty {
                        AudioLevelBars(levels: audioLevels, isActive: true, reduceMotion: reduceMotion, height: 12)
                    } else if let meterFraction {
                        MeterBar(fraction: meterFraction, tint: tint, style: meterStyle)
                    }
                }
                .frame(height: 14, alignment: .center)
                .padding(.top, 1)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, minHeight: 78, maxHeight: 78, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CyberTheme.panelRaised.opacity(isHovering ? 1 : 0.7))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(tint.opacity(isHovering ? 0.45 : 0), lineWidth: 1)
                )
        )
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovering)
        .onHover { isHovering = $0 }
    }

    private var hasMeter: Bool {
        meterFraction != nil || !audioLevels.isEmpty
    }
}

struct MeterBar: View {
    enum Style: Equatable, Sendable {
        case neutral
        case qualityRamp
    }

    var fraction: Double
    var tint: Color
    var style: Style = .neutral
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let clampedFraction = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(CyberTheme.text.opacity(0.1))
                Capsule()
                    .fill(style == .qualityRamp ? rampColor(clampedFraction) : tint)
                    .frame(width: max(6, proxy.size.width * clampedFraction))
            }
        }
        .frame(height: 6)
        .animation(reduceMotion ? nil : .smooth(duration: 0.18, extraBounce: 0), value: fraction)
    }

    /// Quality reads as one color for its band instead of a decorative gradient.
    private func rampColor(_ fraction: Double) -> Color {
        fraction > 0.66 ? CyberTheme.success : fraction > 0.33 ? CyberTheme.warning : CyberTheme.coral
    }
}

struct AudioLevelBars: View {
    var levels: [Double]
    var isActive: Bool
    var reduceMotion: Bool
    var height: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(displayLevels.indices, id: \.self) { index in
                let level = displayLevels[index]
                Capsule()
                    .fill(barColor(level: level))
                    .frame(width: 3, height: max(3, height * CGFloat(level)))
            }
        }
        .frame(height: height, alignment: .center)
        .opacity(isActive ? 1 : 0.5)
        .animation(reduceMotion ? nil : .smooth(duration: 0.20, extraBounce: 0), value: displayLevels)
        .accessibilityHidden(true)
    }

    private var displayLevels: [Double] {
        let clamped = levels.suffix(24).map { min(max($0, 0), 1) }
        guard !clamped.isEmpty else {
            return Array(repeating: 0.12, count: 24)
        }
        if clamped.count >= 24 {
            return clamped
        }
        return Array(repeating: 0.10, count: 24 - clamped.count) + clamped
    }

    private func barColor(level: Double) -> Color {
        guard isActive else { return CyberTheme.dim.opacity(0.7) }
        if level > 0.82 { return CyberTheme.coral }
        if level > 0.62 { return CyberTheme.warning }
        return CyberTheme.text.opacity(level > 0.32 ? 0.75 : 0.35)
    }
}

/// The replay buffer as a row of studs, one per slice of buffered footage. The newest stud is the brightest.
/// Drawn in one Canvas and redrawn only when the buffered amount changes: no animation loop.
struct ReplayTape: View {
    var bufferedSeconds: Double
    var capacitySeconds: Int
    var isLive: Bool
    var height: CGFloat = 22

    var body: some View {
        let studs = Self.studCount(capacitySeconds: capacitySeconds)
        let filled = Self.filledStuds(bufferedSeconds: bufferedSeconds, capacitySeconds: capacitySeconds)
        let accent = CyberTheme.red, empty = CyberTheme.text.opacity(0.09), stale = CyberTheme.dim.opacity(0.6)
        if ThemePreferences.shared.isWorkshop {
            lightString(studs: studs, filled: filled, unlit: empty)
        } else {
            studRow(studs: studs, filled: filled, accent: accent, empty: empty, stale: stale)
        }
    }

    private func studRow(studs: Int, filled: Int, accent: Color, empty: Color, stale: Color) -> some View {
        let slanted = ThemePreferences.shared.isCyberpunk
        return Canvas { context, size in
            let gap: CGFloat = 3
            let skew: CGFloat = slanted ? 8 : 0
            let width = max(2, (size.width - skew - gap * CGFloat(studs - 1)) / CGFloat(studs))
            for index in 0..<studs {
                let rect = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: size.height)
                var shape = Path()
                if slanted {
                    shape.addLines([CGPoint(x: rect.minX + skew, y: 0), CGPoint(x: rect.maxX + skew, y: 0),
                                    CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)])
                    shape.closeSubpath()
                } else {
                    shape = Path(roundedRect: rect, cornerRadius: min(4, width / 2), style: .continuous)
                }
                if index < filled {
                    let newest = index == filled - 1
                    context.fill(shape, with: .color(isLive ? accent.opacity(newest ? 1 : 0.72) : stale))
                } else {
                    context.fill(shape, with: .color(empty))
                }
            }
        }
        .frame(height: height)
        .modifier(BufferAccessibility(bufferedSeconds: bufferedSeconds, capacitySeconds: capacitySeconds))
    }

    /// Workshop palette: the buffer is a string of C9 bulbs that light up in order. Still one static Canvas.
    private func lightString(studs: Int, filled: Int, unlit: Color) -> some View {
        let bulbs = [0xE23A3F, 0x3FBF6A, 0xFFF1C9, 0x4D8DFF, 0xFF9A3C].map { CyberTheme.color(hex: $0) }
        let wire = CyberTheme.color(hex: 0x0A1F16), socket = CyberTheme.color(hex: 0x2B6B48)
        let live = isLive
        return Canvas { context, size in
            let slot = size.width / CGFloat(studs)
            let bulbWidth = min(slot * 0.78, size.height * 0.5)
            let socketHeight = size.height * 0.2, socketWidth = bulbWidth * 0.55
            var cord = Path()
            cord.move(to: CGPoint(x: 0, y: 2)); cord.addLine(to: CGPoint(x: size.width, y: 2))
            context.stroke(cord, with: .color(wire), lineWidth: 2)
            for index in 0..<studs {
                let cx = slot * (CGFloat(index) + 0.5)
                let top = 2 + socketHeight, bottom = size.height - 1, body = bottom - top
                context.fill(Path(roundedRect: CGRect(x: cx - socketWidth / 2, y: 1, width: socketWidth, height: socketHeight + 1), cornerRadius: 1.5), with: .color(socket))
                var bulb = Path()
                bulb.move(to: CGPoint(x: cx - socketWidth / 2, y: top))
                bulb.addCurve(to: CGPoint(x: cx, y: bottom), control1: CGPoint(x: cx - bulbWidth * 0.75, y: top + body * 0.45), control2: CGPoint(x: cx - bulbWidth * 0.2, y: bottom))
                bulb.addCurve(to: CGPoint(x: cx + socketWidth / 2, y: top), control1: CGPoint(x: cx + bulbWidth * 0.2, y: bottom), control2: CGPoint(x: cx + bulbWidth * 0.75, y: top + body * 0.45))
                bulb.closeSubpath()
                guard index < filled else {
                    context.fill(bulb, with: .color(unlit))
                    continue
                }
                let glass = bulbs[index % bulbs.count]
                if live && index == filled - 1 {
                    context.drawLayer { halo in
                        halo.addFilter(.blur(radius: bulbWidth * 0.6))
                        halo.fill(bulb, with: .color(glass))
                    }
                }
                context.fill(bulb, with: .color(live ? glass : glass.opacity(0.35)))
                let shine = CGRect(x: cx - bulbWidth * 0.22, y: top + body * 0.18, width: bulbWidth * 0.16, height: body * 0.3)
                context.fill(Path(ellipseIn: shine), with: .color(.white.opacity(live ? 0.45 : 0.15)))
            }
        }
        .frame(height: height + 10)
        .modifier(BufferAccessibility(bufferedSeconds: bufferedSeconds, capacitySeconds: capacitySeconds))
    }

    private struct BufferAccessibility: ViewModifier {
        var bufferedSeconds: Double
        var capacitySeconds: Int
        func body(content: Content) -> some View {
            content
                .accessibilityElement()
                .accessibilityLabel("Replay buffer")
                .accessibilityValue("\(Int(min(bufferedSeconds, Double(capacitySeconds)))) of \(capacitySeconds) seconds")
        }
    }

    /// One stud per second up to a minute; longer buffers group seconds so studs stay big enough to read.
    nonisolated static func studCount(capacitySeconds: Int) -> Int {
        let capacity = max(1, capacitySeconds)
        return capacity <= 60 ? capacity : 60
    }

    nonisolated static func filledStuds(bufferedSeconds: Double, capacitySeconds: Int) -> Int {
        let studs = studCount(capacitySeconds: capacitySeconds)
        let fraction = min(max(bufferedSeconds / Double(max(1, capacitySeconds)), 0), 1)
        return Int((fraction * Double(studs)).rounded(.down))
    }
}

/// Workshop palette only: a strip of knit stitches (green rib, red field, cream diamonds and snow), like a holiday sweater.
/// Static: drawn once per size change.
struct KnitBand: View {
    var body: some View {
        Canvas { context, size in
            let width: CGFloat = 6
            let rows = max(1, Int((size.height / 4).rounded())), height = size.height / CGFloat(rows)
            let columns = Int(size.width / width) + 1
            var fills: [Int: Path] = [:]
            var all = Path()
            for row in 0..<rows {
                for column in 0..<columns {
                    let stitch = Self.stitch(at: CGPoint(x: CGFloat(column) * width, y: CGFloat(row) * height), width: width, height: height)
                    fills[Self.stitchColor(row: row, column: column, rows: rows), default: Path()].addPath(stitch)
                    all.addPath(stitch)
                }
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(CyberTheme.color(hex: 0x4A0E14))) // yarn gaps
            for (hex, path) in fills {
                context.fill(path, with: .color(CyberTheme.color(hex: hex)))
            }
            context.stroke(all, with: .color(.black.opacity(0.22)), lineWidth: 0.6)
        }
        .accessibilityHidden(true)
    }

    /// One knit stitch: two leaning loops that meet at the bottom, like a V.
    private static func stitch(at origin: CGPoint, width: CGFloat, height: CGFloat) -> Path {
        var path = Path()
        let loop = CGRect(x: -width * 0.21, y: -height * 0.64, width: width * 0.42, height: height * 1.28)
        for side: CGFloat in [-1, 1] {
            let transform = CGAffineTransform(translationX: origin.x + width * (0.5 + 0.21 * side), y: origin.y + height * 0.55)
                .rotated(by: side * 0.5)
            path.addEllipse(in: loop, transform: transform)
        }
        return path
    }

    /// Fair Isle chart: green rib top and bottom, cream hollow diamonds with a centre dot, and a small snow cross between them.
    nonisolated static func stitchColor(row: Int, column: Int, rows: Int) -> Int {
        let green = 0x2B6B48, red = 0xC8313A, cream = 0xFFF1D6
        if row == 0 || row == rows - 1 { return green }
        let mid = rows / 2, phase = column % 10, offset = abs(row - mid)
        let reach = 2 - offset // a point at the top and bottom, widest on the middle row
        if reach >= 0 && (phase == 5 - reach || phase == 5 + reach) { return cream }
        if row == mid && phase == 5 { return cream }
        if (offset <= 1 && phase == 0) || (row == mid && (phase == 9 || phase == 1)) { return cream }
        return red
    }
}

// MARK: - Christmas workshop decorations. All static except Snowfall, which runs only while the window is on screen.

/// A band of snow resting on a panel's top edge: soft uneven scallops with the odd round droplet hanging below.
struct SnowCap: Shape {
    func path(in rect: CGRect) -> Path {
        let base = rect.height * 0.3
        var path = Path()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: rect.width, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: base))
        var x = rect.width, index = 0
        while x > 0 {
            let isDrip = index > 0 && x > 40 && (index * 7) % 11 < 3 // irregular, never two in a row, never on a rounded corner
            let width = isDrip ? CGFloat(9 + (index * 13) % 6) : CGFloat(22 + (index * 37) % 27)
            let next = max(0, x - width)
            if isDrip {
                // Controls past both ends make a bulb with a neck; with both at one height the curve reaches 3/4 of the way.
                let control = base + (rect.height - base) / 0.75
                path.addCurve(to: CGPoint(x: next, y: base),
                              control1: CGPoint(x: x + width * 0.2, y: control),
                              control2: CGPoint(x: next - width * 0.2, y: control))
            } else {
                let depth = base + (rect.height - base) * (0.42 + 0.12 * CGFloat(index % 3))
                // A quad curve peaks halfway between its ends and control, so aim the control past the wanted depth.
                path.addQuadCurve(to: CGPoint(x: next, y: base), control: CGPoint(x: (x + next) / 2, y: 2 * depth - base))
            }
            x = next
            index += 1
        }
        path.closeSubpath()
        return path
    }
}

struct WorkshopSnowCap: View {
    var body: some View {
        if ThemePreferences.shared.isWorkshop {
            SnowCap()
                .fill(LinearGradient(colors: [.white, CyberTheme.text, CyberTheme.color(hex: 0xD6E2DC)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1.5)
                .frame(height: 16)
                .accessibilityHidden(true)
        }
    }
}

/// Gentle snow behind the panels, run by Core Animation's particle emitter so the app's CPU stays near idle.
/// When `isActive` is false the flakes freeze in place instead of disappearing.
struct Snowfall: NSViewRepresentable {
    var isActive: Bool

    func makeNSView(context: Context) -> SnowView { SnowView() }
    func updateNSView(_ view: SnowView, context: Context) { view.setRunning(isActive) }

    final class SnowView: NSView {
        private let emitter = CAEmitterLayer()

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.masksToBounds = true // keep flakes out of the sidebar
            func cell(_ image: CGImage?, rate: Float, speed: CGFloat, scale: CGFloat, alpha: CGFloat) -> CAEmitterCell {
                let cell = CAEmitterCell()
                cell.contents = image
                cell.contentsScale = 2 // images are drawn at 2x so flakes stay crisp on Retina
                cell.birthRate = rate
                cell.lifetime = 50
                cell.velocity = speed
                cell.velocityRange = speed * 0.4
                cell.emissionLongitude = -.pi / 2 // straight down in AppKit's y-up layer space
                cell.emissionRange = .pi / 12
                cell.scale = scale
                cell.scaleRange = scale * 0.4
                cell.alphaRange = 0.25
                cell.color = CGColor(gray: 1, alpha: alpha)
                return cell
            }
            let dust = cell(Self.softFlake, rate: 3, speed: 16, scale: 0.45, alpha: 0.55)
            let crystal = cell(Self.crystal, rate: 0.8, speed: 24, scale: 0.36, alpha: 0.85)
            crystal.spinRange = 1.4
            emitter.emitterShape = .line
            emitter.emitterCells = [dust, crystal]
            emitter.beginTime = CACurrentMediaTime() - 30 // start with the window already snowed on
            layer?.addSublayer(emitter)
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            emitter.frame = bounds
            emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.maxY + 8)
            emitter.emitterSize = CGSize(width: bounds.width * 1.1, height: 1)
        }

        /// Pause and resume the layer clock (Apple QA1673), so frozen flakes keep their place.
        func setRunning(_ running: Bool) {
            if !running, emitter.speed != 0 {
                let now = emitter.convertTime(CACurrentMediaTime(), from: nil)
                emitter.speed = 0
                emitter.timeOffset = now
            } else if running, emitter.speed == 0 {
                let paused = emitter.timeOffset
                emitter.speed = 1
                emitter.timeOffset = 0
                emitter.beginTime = 0
                emitter.beginTime = emitter.convertTime(CACurrentMediaTime(), from: nil) - paused
            }
        }

        private static func image(side: Int, draw: (CGContext) -> Void) -> CGImage? {
            guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            draw(context)
            return context.makeImage()
        }

        /// A round flake with a solid core and a feathered edge.
        private static let softFlake = image(side: 24) { context in
            let colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.85), CGColor(gray: 1, alpha: 0)] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) else { return }
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: 12, y: 12), startRadius: 0,
                                       endCenter: CGPoint(x: 12, y: 12), endRadius: 12, options: [])
        }

        /// A six-armed ice crystal with two pairs of branches on every arm.
        private static let crystal = image(side: 64) { context in
            context.translateBy(x: 32, y: 32)
            context.setStrokeColor(CGColor(gray: 1, alpha: 1))
            context.setLineCap(.round)
            context.setLineWidth(3.4)
            for arm in 0..<6 {
                context.saveGState()
                context.rotate(by: CGFloat(arm) * .pi / 3)
                context.move(to: .zero)
                context.addLine(to: CGPoint(x: 0, y: 27))
                for (along, length) in [(CGFloat(12), CGFloat(8)), (19, 6)] {
                    for side: CGFloat in [-1, 1] {
                        context.move(to: CGPoint(x: 0, y: along))
                        context.addLine(to: CGPoint(x: side * length * 0.7, y: along + length * 0.7))
                    }
                }
                context.strokePath()
                context.restoreGState()
            }
            context.fillEllipse(in: CGRect(x: -4.5, y: -4.5, width: 9, height: 9))
        }
    }
}

/// Paints text in red and cream candy-cane stripes on the workshop palette; plain everywhere else.
struct CandyCane: ViewModifier {
    func body(content: Content) -> some View {
        if ThemePreferences.shared.isWorkshop {
            content.overlay {
                Canvas { context, size in
                    let stripe = max(8, size.height / 7)
                    var path = Path()
                    var x = -size.height
                    while x < size.width {
                        path.addLines([CGPoint(x: x, y: size.height), CGPoint(x: x + stripe, y: size.height),
                                       CGPoint(x: x + stripe + size.height, y: 0), CGPoint(x: x + size.height, y: 0)])
                        path.closeSubpath()
                        x += stripe * 2
                    }
                    context.fill(path, with: .color(CyberTheme.red))
                }
                .mask { content }
                .accessibilityHidden(true)
            }
        } else {
            content
        }
    }
}

/// A gold ribbon and bow, so the save key reads as a wrapped present on the workshop palette.
struct PresentRibbon: View {
    var body: some View {
        if ThemePreferences.shared.isWorkshop {
            let gold = CyberTheme.color(hex: 0xF2C14E), knot = CyberTheme.color(hex: 0xC9962A)
            HStack(spacing: 0) {
                Spacer()
                Rectangle().fill(gold).frame(width: 12)
                    .overlay(alignment: .top) {
                        ZStack {
                            Ellipse().fill(gold).frame(width: 18, height: 11).rotationEffect(.degrees(-28)).offset(x: -9)
                            Ellipse().fill(gold).frame(width: 18, height: 11).rotationEffect(.degrees(28)).offset(x: 9)
                            Circle().fill(knot).frame(width: 8, height: 8)
                        }
                        .offset(y: -4)
                    }
                    .padding(.trailing, 44)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Static traces and diagonal stripes keep the title bar inexpensive during capture.
struct CyberpunkRail: View {
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { index in
                    Rectangle().fill(CyberTheme.red.opacity(1 - Double(index) * 0.16))
                        .frame(width: 5, height: 12).rotationEffect(.degrees(24))
                }
            }
            Text("CAPTURELY").font(.system(size: 11, weight: .black, design: .monospaced))
                .tracking(2).foregroundStyle(CyberTheme.red)
            Rectangle().fill(CyberTheme.cyan.opacity(0.35)).frame(height: 1)
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule().fill(index == 2 ? Color.pink : CyberTheme.cyan).frame(width: 12, height: 3)
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 28)
        .background(CyberTheme.panel)
        .accessibilityHidden(true)
    }
}

struct CyberBezel: ViewModifier {
    func body(content: Content) -> some View {
        if ThemePreferences.shared.isCyberpunk {
            let shape = CyberHousing()
            content
                .background(CyberTheme.panel)
                .clipShape(shape)
                .overlay(shape.stroke(LinearGradient(colors: [CyberTheme.cyan.opacity(0.6), .white.opacity(0.06), CyberTheme.cyan.opacity(0.27)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1).allowsHitTesting(false))
                .background(shape.fill(.black).offset(y: 5))
                .shadow(color: .black.opacity(0.5), radius: 5, y: 6)
        } else {
            content
        }
    }
}

struct CyberHousing: Shape {
    func path(in rect: CGRect) -> Path {
        let bevel = min(18, rect.height / 4)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 8, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - bevel, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + bevel))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 8))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - 8, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + bevel, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - bevel))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + 8))
        path.addQuadCurve(to: CGPoint(x: rect.minX + 8, y: rect.minY), control: rect.origin)
        path.closeSubpath()
        return path
    }
}
