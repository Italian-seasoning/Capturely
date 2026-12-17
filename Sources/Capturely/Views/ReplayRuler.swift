import SwiftUI

/// Each division represents an equal portion of the selected replay length.
struct ReplayRuler: View {
    let seconds: Int
    let capacity: Int
    enum Scale { case dashboard, overlay, compact }
    var scale: Scale = .dashboard

    static func fraction(seconds: Int, capacity: Int) -> Double {
        guard capacity > 0 else { return 0 }
        return Double(min(capacity, max(0, seconds))) / Double(capacity)
    }

    var body: some View {
        let progress = Self.fraction(seconds: seconds, capacity: capacity)
        let accent = CyberTheme.red
        let empty = CyberTheme.panelRaised
        let height: CGFloat = scale == .dashboard ? 16 : scale == .overlay ? 10 : 4
        let inset: CGFloat = scale == .dashboard ? 4 : scale == .overlay ? 3 : 1
        Canvas { context, size in
            let count = scale == .dashboard ? 40 : scale == .overlay ? 24 : 16
            let skew = size.height * 0.6
            let step = (size.width - skew) / Double(count)
            let head = progress * (size.width - skew)
            for i in 0..<count {
                let x = Double(i) * step
                let width = max(0, step - min(inset, step * 0.28))
                let height = size.height
                var segment = Path()
                segment.addLines([CGPoint(x: x + skew, y: 0), CGPoint(x: x + skew + width, y: 0),
                                  CGPoint(x: x + width, y: height), CGPoint(x: x, y: height)])
                segment.closeSubpath()
                context.fill(segment, with: .linearGradient(
                    Gradient(colors: [.black.opacity(0.85), empty, empty.opacity(0.8)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: height)))
                if x < head {
                    var portion = context
                    portion.clip(to: segment)
                    let end = min(x + width, head)
                    var fill = Path()
                    fill.addLines([CGPoint(x: x, y: 0), CGPoint(x: end + skew, y: 0),
                                   CGPoint(x: end, y: height), CGPoint(x: x, y: height)])
                    portion.fill(fill, with: .linearGradient(
                        Gradient(colors: [accent, accent.opacity(0.75)]),
                        startPoint: .zero, endPoint: CGPoint(x: 0, y: height)))
                }
            }
        }
        .frame(height: height)
        .padding(inset)
        .background(.black.opacity(0.55), in: CyberHousing())
        .overlay(CyberHousing().stroke(LinearGradient(colors: [.black, .white.opacity(0.16)], startPoint: .top, endPoint: .bottom)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Replay buffer")
        .accessibilityValue("\(seconds) of \(capacity) seconds")
    }
}

struct ReplayCircuitBoard: View {
    var body: some View {
        let cyan = CyberTheme.cyan
        let accent = CyberTheme.red
        Canvas { context, size in
            var grid = Path()
            for x in stride(from: 0.0, through: size.width, by: 22) {
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: 0.0, through: size.height, by: 22) {
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(grid, with: .color(cyan.opacity(0.055)), lineWidth: 0.6)
            var trace = Path()
            trace.addLines([CGPoint(x: 0, y: 6), CGPoint(x: 160, y: 6), CGPoint(x: 172, y: 18),
                            CGPoint(x: size.width - 16, y: 18)])
            context.stroke(trace, with: .color(cyan.opacity(0.36)), lineWidth: 1)
            for index in 0..<9 {
                let x = size.width - 112 + CGFloat(index) * 9
                var stripe = Path()
                stripe.move(to: CGPoint(x: x, y: size.height - 8))
                stripe.addLine(to: CGPoint(x: x + 6, y: size.height - 16))
                context.stroke(stripe, with: .color(accent.opacity(0.85)), lineWidth: 4)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
