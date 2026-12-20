import SwiftUI

// MARK: - Colors

extension Color {
    /// Builds a color from a hex string such as "552583" or "#552583".
    init(hex: String) {
        var value: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&value)
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    static let fightAccent = Color(hex: "C8963E")
    static let pageBackground = Color(.systemGroupedBackground)
    static let cardBackground = Color(.secondarySystemGroupedBackground)
}

extension Sport {
    /// Each sport gets its own accent so sections are easy to tell apart.
    var accent: Color {
        switch self {
        case .basketball: return Color(hex: "F26B21")
        case .football: return Color(hex: "2E9B57")
        case .baseball: return Color(hex: "D62839")
        case .hockey: return Color(hex: "2F80ED")
        case .soccer: return Color(hex: "7B4FE0")
        }
    }
}

// MARK: - Reusable pieces

/// Team logo from ESPN's CDN, falling back to a colored monogram.
struct TeamBadge: View {
    let abbreviation: String
    let logoURL: String?
    let colorHex: String?
    let fallback: Color
    var size: CGFloat = 40

    private var ring: Color {
        colorHex.map { Color(hex: $0) } ?? fallback
    }

    var body: some View {
        ZStack {
            Circle().fill(ring.opacity(0.14))
            if let logoURL, let url = URL(string: logoURL) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit().padding(size * 0.14)
                    } else {
                        monogram
                    }
                }
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(ring.opacity(0.35), lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var monogram: some View {
        Text(String(abbreviation.prefix(3)))
            .font(.system(size: size * 0.3, weight: .bold, design: .rounded))
            .foregroundStyle(ring)
    }
}

/// Red pulsing "LIVE" capsule.
struct LiveBadge: View {
    @State private var glowing = false

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Color.red)
                .frame(width: 7, height: 7)
                .opacity(glowing ? 1 : 0.3)
            Text("LIVE")
                .font(.caption2.weight(.heavy))
                .tracking(0.6)
        }
        .foregroundStyle(Color.red)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.red.opacity(0.12))
        .clipShape(Capsule())
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                glowing = true
            }
        }
    }
}

/// Filter chip used in the sport bar.
struct SportChip: View {
    let title: String
    let symbol: String
    let count: Int
    let color: Color
    let selected: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold))
            Text(title).font(.subheadline.weight(.semibold))
            Text("\(count)")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background((selected ? Color.white : color).opacity(0.22))
                .clipShape(Capsule())
        }
        .foregroundStyle(selected ? Color.white : Color.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(selected ? color : Color.cardBackground)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(selected ? 0 : 0.08), lineWidth: 1))
    }
}

extension View {
    /// Rounded card with a hairline border and soft shadow.
    func cardStyle(highlight: Color? = nil) -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke((highlight ?? Color.primary).opacity(highlight == nil ? 0.06 : 0.4), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
    }
}


/// Two-sided win-probability bar; the favorite is drawn in the accent color.
struct SplitBar: View {
    let leftLabel: String
    let rightLabel: String
    let leftProbability: Double
    let accent: Color

    var body: some View {
        let leftFavored = leftProbability >= 0.5
        VStack(spacing: 6) {
            HStack {
                Text("\(leftLabel) \(Int((leftProbability * 100).rounded()))%")
                Spacer()
                Text("\(Int(((1 - leftProbability) * 100).rounded()))% \(rightLabel)")
            }
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.secondary)

            GeometryReader { geo in
                HStack(spacing: 3) {
                    Capsule()
                        .fill(leftFavored ? accent : Color.gray.opacity(0.35))
                        .frame(width: max(geo.size.width * leftProbability - 1.5, 6))
                    Capsule()
                        .fill(leftFavored ? Color.gray.opacity(0.35) : accent)
                }
            }
            .frame(height: 8)
        }
    }
}
