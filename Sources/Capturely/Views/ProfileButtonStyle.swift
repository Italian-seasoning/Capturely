import SwiftUI

extension EnvironmentValues {
    @Entry var captureWindowFocused = false
}

/// Shared by the profile control and non-activating replay panels.
struct ProfileSurface: ViewModifier {
    var radius: CGFloat = 12

    func body(content: Content) -> some View {
        let shape = ThemePreferences.shared.isCyberpunk
            ? AnyShape(CyberHousing())
            : AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        let edge = LinearGradient(colors: [Color.white.opacity(0.36), CyberTheme.cyan.opacity(0.3), .black.opacity(0.7)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        content
            .background(LinearGradient(colors: [CyberTheme.panelRaised, CyberTheme.panel], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(shape)
            .overlay(shape.stroke(edge, lineWidth: 1).allowsHitTesting(false))
    }
}

/// The backing stays fixed while the face lifts on hover and depresses on click.
struct ProfileButtonStyle: ButtonStyle {
    @Environment(\.captureWindowFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    enum Pose: Equatable {
        case idle, raised, pressed

        static func resolve(focused: Bool, reduceMotion: Bool, hovered: Bool, pressed: Bool) -> Self {
            guard focused && !reduceMotion else { return .idle }
            if pressed { return .pressed }
            return hovered ? .raised : .idle
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        let pose = Pose.resolve(focused: focused, reduceMotion: reduceMotion, hovered: hovered, pressed: configuration.isPressed)
        let shape = CyberHousing()
        return configuration.label
            .modifier(ProfileSurface())
            .overlay(shape.stroke(CyberTheme.cyan.opacity(hovered && focused ? 0.5 : 0)))
            .rotation3DEffect(.degrees(pose == .raised ? 3 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.28)
            .offset(y: pose == .pressed ? 3 : pose == .raised ? -2 : 0)
            .background {
                shape.fill(LinearGradient(colors: [CyberTheme.panelRaised, .black, CyberTheme.panelRaised],
                                          startPoint: .leading, endPoint: .trailing))
                    .offset(y: 5)
                    .shadow(color: .black.opacity(0.65), radius: pose == .raised ? 7 : 3, y: 4)
            }
            .animation(focused && !reduceMotion ? .easeOut(duration: 0.14) : nil, value: pose)
            .contentShape(shape)
            .onHover { hovered = $0 }
    }
}

/// Three projected plates share the profile button's light direction.
struct ProfileLayers: View {
    var body: some View {
        let accent = CyberTheme.red
        let cyan = CyberTheme.cyan
        Canvas { context, size in
            let w = size.width / 2
            let h = size.height / 4
            for layer in 0..<3 {
                let y = h + Double(2 - layer) * h * 0.75
                let tint = layer == 2 ? accent : cyan
                let left = CGPoint(x: 0, y: y)
                let right = CGPoint(x: 2 * w, y: y)
                let front = CGPoint(x: w, y: y + h)
                func facet(_ vertices: [CGPoint], _ opacity: Double) {
                    var path = Path()
                    path.addLines(vertices)
                    path.closeSubpath()
                    context.fill(path, with: .color(tint.opacity(opacity)))
                }
                let lower = CGPoint(x: w, y: front.y + 3)
                facet([left, front, lower, CGPoint(x: 0, y: y + 3)], 0.55)
                facet([front, right, CGPoint(x: 2 * w, y: y + 3), lower], 0.25)
                facet([left, CGPoint(x: w, y: y - h), right, front], layer == 2 ? 1 : 0.35)
            }
        }
    }
}
