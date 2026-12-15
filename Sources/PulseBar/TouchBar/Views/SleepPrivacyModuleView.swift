import SwiftUI

struct SleepPrivacyModuleView: View {
    @ObservedObject var service: SleepAndPrivacyService
    @ObservedObject private var fontManager = PulseFontManager.shared

    var body: some View {
        HStack(spacing: 6) {
            // Live Privacy Guard Status
            HStack(spacing: 4) {
                Circle()
                    .fill(service.privacy.anyActive ? Color.red : Color.green)
                    .frame(width: 6, height: 6)
                Text(privacyLabel)
                    .font(fontManager.font(size: 9.5, bold: true))
                    .foregroundColor(service.privacy.anyActive ? .red : .green)
            }
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background((service.privacy.anyActive ? Color.red : Color.green).opacity(0.15))
            .cornerRadius(6)

            if service.sleepTargetDate != nil {
                HStack(spacing: 5) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.indigo)
                    Text("Сон через \(service.formattedRemaining())")
                        .font(fontManager.font(size: 10, bold: true))
                        .monospacedDigit()
                        .foregroundColor(.white)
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
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 10))
                        .foregroundColor(.indigo)
                    ForEach([15, 30, 60, 90], id: \.self) { mins in
                        Button(action: { service.startSleepTimer(minutes: mins) }) {
                            Text("\(mins)м")
                                .font(fontManager.font(size: 9.5, bold: true))
                                .foregroundColor(.white.opacity(0.9))
                                .padding(.horizontal, 7)
                                .frame(height: 22)
                                .background(Color.white.opacity(0.09))
                                .cornerRadius(5)
                        }
                        .buttonStyle(.plain)
                    }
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
