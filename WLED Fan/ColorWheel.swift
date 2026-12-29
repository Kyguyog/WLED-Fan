import SwiftUI
import UIKit

struct ColorWheel: View {
    @Binding var color: Color
    let onInteractionEnded: () -> Void

    private let hueColors: [Color] = [
        .red, .orange, .yellow, .green, .cyan, .blue, .purple, .red
    ]

    var body: some View {
        GeometryReader { geometry in
            let diameter = min(geometry.size.width, geometry.size.height)
            let radius = diameter / 2
            let indicator = indicatorPosition(in: diameter)

            ZStack {
                Circle()
                    .fill(
                        AngularGradient(
                            colors: hueColors,
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(270)
                        )
                    )
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white, .white.opacity(0)],
                            center: .center,
                            startRadius: 0,
                            endRadius: radius
                        )
                    )
                Circle()
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1)
                Circle()
                    .fill(color)
                    .frame(width: 30, height: 30)
                    .overlay {
                        Circle().strokeBorder(.white, lineWidth: 3)
                    }
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .position(indicator)
            }
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        updateColor(at: value.location, diameter: diameter)
                    }
                    .onEnded { value in
                        updateColor(at: value.location, diameter: diameter)
                        onInteractionEnded()
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Color wheel")
            .accessibilityValue("Selected color")
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func updateColor(at point: CGPoint, diameter: CGFloat) {
        let center = CGPoint(x: diameter / 2, y: diameter / 2)
        let dx = point.x - center.x
        let dy = point.y - center.y
        let radius = diameter / 2
        let distance = min(hypot(dx, dy), radius)
        let angle = atan2(dy, dx) + .pi / 2
        let hue = (angle / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
        let saturation = min(distance / radius, 1)

        color = Color(hue: hue, saturation: saturation, brightness: 1)
    }

    private func indicatorPosition(in diameter: CGFloat) -> CGPoint {
        let components = UIColor(color)
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 1
        var alpha: CGFloat = 1
        components.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        let angle = hue * 2 * .pi - .pi / 2
        let radius = diameter / 2 * saturation
        return CGPoint(
            x: diameter / 2 + cos(angle) * radius,
            y: diameter / 2 + sin(angle) * radius
        )
    }
}
