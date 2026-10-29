import SwiftUI

/// Drag the knob; the vector is (-1…1, -1…1) with y pointing down, like the screen.
struct JoystickView: View {
    var onChange: (CGVector) -> Void

    @State private var knob: CGSize = .zero
    private let radius: CGFloat = 64

    var body: some View {
        ZStack {
            Circle()
                .fill(.regularMaterial)
                .overlay(Circle().stroke(Color.brand.opacity(0.35), lineWidth: 2))
                .frame(width: radius * 2, height: radius * 2)
            Image(systemName: "chevron.up")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .offset(y: -radius + 14)
            Circle()
                .fill(Color.brand)
                .frame(width: 52, height: 52)
                .shadow(radius: 4)
                .offset(knob)
        }
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    var dx = value.translation.width
                    var dy = value.translation.height
                    let length = hypot(dx, dy)
                    if length > radius {
                        dx = dx / length * radius
                        dy = dy / length * radius
                    }
                    knob = CGSize(width: dx, height: dy)
                    onChange(CGVector(dx: dx / radius, dy: dy / radius))
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.25)) { knob = .zero }
                    onChange(.zero)
                }
        )
        .accessibilityLabel("Joystick")
    }
}
