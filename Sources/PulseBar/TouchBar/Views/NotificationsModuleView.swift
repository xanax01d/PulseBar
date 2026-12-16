import ApplicationServices
import AppKit
import SwiftUI

struct NotificationsModuleView: View {
    let badges: [AppBadgeNotification]
    let capturedCount: Int
    let latestNotification: CapturedNotification?
    var onToggleDrawer: () -> Void
    var onActivateApp: (String) -> Void
    @ObservedObject private var fontManager = PulseFontManager.shared

    var body: some View {
        HStack(spacing: 6) {
            // Open/Close Drawer with full text list
            Button(action: {
                PulseFeedbackService.shared.playTap()
                onToggleDrawer()
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "list.bullet.rectangle.portrait")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                    Text(capturedCount > 0 ? "Список (\(capturedCount))" : "Список")
                        .font(fontManager.font(size: 9.5, bold: true))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.red.opacity(0.75))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            if !AXIsProcessTrusted() {
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }) {
                    Text("⚠️ AX")
                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                        .foregroundColor(.yellow)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 4)
                        .background(Color.yellow.opacity(0.16))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }

            if let latest = latestNotification {
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    onToggleDrawer()
                }) {
                    HStack(spacing: 4) {
                        Text(latest.appName + ":")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.red)
                        Text(latest.title.isEmpty ? latest.body : latest.title)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(6)
                    .frame(maxWidth: 190, alignment: .leading)
                }
                .buttonStyle(.plain)
            }

            if !badges.isEmpty {
                ForEach(badges.prefix(3)) { item in
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        onActivateApp(item.bundleID)
                    }) {
                        HStack(spacing: 4) {
                            if let icon = item.icon {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 14, height: 14)
                                    .cornerRadius(3)
                            }
                            Text(item.badgeText)
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.red)
                                .clipShape(Capsule())
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(Color.red.opacity(0.14))
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
            } else if latestNotification == nil {
                Text("Нет новых уведов")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
                    .padding(.horizontal, 6)
            }
        }
    }
}
