import SwiftUI

struct SleepPrivacyModuleView: View {
    @ObservedObject var service: SleepAndPrivacyService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    var body: some View {
        HStack(spacing: 6) {
            // Live Privacy Guard Status
            HStack(spacing: 4) {
                Circle()
                    .fill(service.privacy.anyActive ? Color.red : themeManager.accent(for: .green))
                    .frame(width: 6, height: 6)
                Text(privacyLabel)
                    .font(fontManager.font(size: 9.5, bold: true))
                    .foregroundColor(service.privacy.anyActive ? .red : themeManager.accent(for: .green))
            }
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background((service.privacy.anyActive ? Color.red : themeManager.accent(for: .green)).opacity(0.15))
            .cornerRadius(6)

            // Quick Mic Mute Toggle
            Button(action: { service.toggleMicMute() }) {
                Image(systemName: service.isMicMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(service.isMicMuted ? .red : .white.opacity(0.85))
                    .frame(width: 24, height: 22)
                    .background(service.isMicMuted ? Color.red.opacity(0.25) : Color.white.opacity(0.09))
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)

            // Privacy / Screen-Share Mode Toggle
            Button(action: {
                PulseFeedbackService.shared.playTap()
                service.togglePrivacyMode()
            }) {
                HStack(spacing: 3) {
                    Image(systemName: service.isPrivacyMode ? "eye.slash.fill" : "eye")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(service.isPrivacyMode ? .black : .purple)
                    Text(service.isPrivacyMode ? "MASK" : "SHARE")
                        .font(fontManager.font(size: 8.5, bold: true))
                        .foregroundColor(service.isPrivacyMode ? .black : .white.opacity(0.85))
                }
                .padding(.horizontal, 6)
                .frame(height: 22)
                .background(service.isPrivacyMode ? Color.purple : Color.white.opacity(0.09))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            // Caffeinate / Keep-Awake Toggle
            Button(action: { service.toggleCaffeinate() }) {
                HStack(spacing: 3) {
                    Image(systemName: service.isCaffeinated ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 10))
                        .foregroundColor(service.isCaffeinated ? .black : .orange)
                    Text(service.isCaffeinated ? "AWAKE" : "CAFF")
                        .font(fontManager.font(size: 9, bold: true))
                        .foregroundColor(service.isCaffeinated ? .black : .white.opacity(0.85))
                }
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(service.isCaffeinated ? Color.orange : Color.white.opacity(0.09))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            // Timer Action Selector (Сон / Экран / Лок)
            Button(action: { service.cycleTimerAction() }) {
                Text(service.selectedAction.rawValue)
                    .font(fontManager.font(size: 9.5, bold: true))
                    .foregroundColor(themeManager.accent(for: .indigo))
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(Color.indigo.opacity(0.22))
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)

            if service.sleepTargetDate != nil {
                HStack(spacing: 5) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.indigo)
                    Text("\(service.selectedAction.rawValue) \(service.formattedRemaining())")
                        .font(fontManager.font(size: 10, bold: true))
                        .monospacedDigit()
                        .foregroundColor(.white)
                    Button(action: { service.addMinutes(15) }) {
                        Text("+15м")
                            .font(fontManager.font(size: 9, bold: true))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .frame(height: 18)
                            .background(Color.white.opacity(0.14))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    Button(action: { service.cancelSleepTimer() }) {
                        Text("Стоп")
                            .font(fontManager.font(size: 9, bold: true))
                            .foregroundColor(.black)
                            .padding(.horizontal, 6)
                            .frame(height: 18)
                            .background(Color.red)
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Color.indigo.opacity(0.25))
                .cornerRadius(6)
            } else {
                HStack(spacing: 4) {
                    ForEach([15, 30, 60], id: \.self) { mins in
                        Button(action: { service.startSleepTimer(minutes: mins) }) {
                            Text("\(mins)м")
                                .font(fontManager.font(size: 9.5, bold: true))
                                .foregroundColor(.white.opacity(0.9))
                                .padding(.horizontal, 6)
                                .frame(height: 22)
                                .background(Color.white.opacity(0.09))
                                .cornerRadius(5)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: { service.addMinutes(15) }) {
                        Text("+15м")
                            .font(fontManager.font(size: 9.5, bold: true))
                            .foregroundColor(.white.opacity(0.9))
                            .padding(.horizontal, 6)
                            .frame(height: 22)
                            .background(Color.white.opacity(0.14))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var privacyLabel: String {
        if service.privacy.cameraActive && service.privacy.micActive {
            return "CAM+MIC"
        } else if service.privacy.cameraActive {
            return "CAM ON"
        } else if service.privacy.micActive {
            return "MIC ON"
        } else {
            return "PRIVACY OK"
        }
    }
}
