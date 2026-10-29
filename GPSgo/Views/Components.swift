import SwiftUI

extension Color {
    static let brand = Color(red: 0.05, green: 0.55, blue: 0.52)
    static let spoof = Color(red: 0.95, green: 0.35, blue: 0.20)
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }
}

struct StatusPill: View {
    let status: SpoofStatus

    private var color: Color {
        switch status {
        case .off: return .secondary
        case .preparing, .connecting: return .orange
        case .active: return .spoof
        case .failed: return .red
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(status.label).font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
    }
}

/// Primary full-width action button.
struct ActionButton: View {
    let title: String
    let icon: String
    var tint: Color = .brand
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
        .disabled(disabled)
    }
}

/// Speed preset chips plus a fine-tune slider.
struct SpeedControl: View {
    @ObservedObject var spoof: SpoofController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(TravelMode.allCases) { mode in
                    Button {
                        spoof.travelMode = mode
                    } label: {
                        Image(systemName: mode.icon)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(spoof.travelMode == mode ? Color.brand.opacity(0.18) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(spoof.travelMode == mode ? Color.brand : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mode.title)
                }
            }
            HStack {
                Slider(value: $spoof.speedKmh, in: 1...150, step: 1)
                    .tint(.brand)
                Text("\(Int(spoof.speedKmh)) km/h")
                    .font(.footnote.monospacedDigit())
                    .frame(width: 70, alignment: .trailing)
            }
        }
    }
}

/// Simulated location marker.
struct SpoofDot: View {
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle().fill(Color.spoof.opacity(0.25))
                .frame(width: 44, height: 44)
                .scaleEffect(pulse ? 1 : 0.5)
                .opacity(pulse ? 0 : 1)
            Circle().fill(.white).frame(width: 20, height: 20)
            Circle().fill(Color.spoof).frame(width: 14, height: 14)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

struct StopBadge: View {
    let number: Int
    var body: some View {
        Text("\(number)")
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(Color.brand, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
    }
}
