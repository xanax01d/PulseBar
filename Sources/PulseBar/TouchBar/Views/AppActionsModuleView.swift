import SwiftUI

struct AppActionsModuleView: View {
    let profile: AppActionsProfile
    @ObservedObject private var fontManager = PulseFontManager.shared

    var body: some View {
        HStack(spacing: 5) {
            Text(profile.appLabel)
                .font(fontManager.font(size: 9, bold: true))
                .foregroundColor(color(for: profile.accentName))
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(color(for: profile.accentName).opacity(0.14))
                .cornerRadius(5)
                .fixedSize()

            ForEach(profile.actions.prefix(6)) { action in
                let tint = color(for: action.tint)
                Button(action: action.perform) {
                    HStack(spacing: 4) {
                        Image(systemName: action.icon)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(tint)
                        Text(action.title)
                            .font(fontManager.font(size: 9.5, bold: false))
                            .foregroundColor(.white.opacity(0.92))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Color.white.opacity(0.09))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(tint.opacity(0.3), lineWidth: 1)
                    )
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func color(for name: String) -> Color {
        switch name {
        case "cyan": return .cyan
        case "green": return .green
        case "orange": return .orange
        case "pink": return .pink
        case "yellow": return .yellow
        case "purple": return .purple
        case "red": return .red
        default: return .white
        }
    }
}
