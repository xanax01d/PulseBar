import SwiftUI

struct DownloaderModuleView: View {
    let snapshot: DownloadRadarSnapshot
    var onStartDownload: (String) -> Void
    var onCancelDownload: () -> Void
    var onOpenFile: (URL) -> Void
    var onRevealFile: (URL) -> Void
    @ObservedObject private var fontManager = PulseFontManager.shared

    var body: some View {
        HStack(spacing: 6) {
            if snapshot.isDownloading {
                // Active yt-dlp progress bar
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Загрузка \(snapshot.statusText)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(.green)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.16))
                                Capsule()
                                    .fill(Color.green)
                                    .frame(width: geo.size.width * CGFloat(snapshot.progress))
                            }
                        }
                        .frame(width: 110, height: 4)
                    }

                    Button(action: onCancelDownload) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.red)
                            .frame(width: 20, height: 20)
                            .background(Color.red.opacity(0.18))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.08))
                .cornerRadius(6)
            } else if let url = snapshot.clipboardURL {
                Button(action: { onStartDownload(url) }) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                        Text(shortHost(snapshot.clipboardHost))
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundColor(.black)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(Color.green)
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "link")
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.5))
                    Text(snapshot.statusText.isEmpty ? "Скопируй URL" : snapshot.statusText)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                }
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            }

            // Latest file in ~/Downloads
            if let fileURL = snapshot.latestFileURL {
                HStack(spacing: 4) {
                    Button(action: { onOpenFile(fileURL) }) {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 9))
                                .foregroundColor(.cyan)
                            Text(shortName(snapshot.latestFileName))
                                .font(fontManager.font(size: 9.5, bold: false))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(1)
                            Text(snapshot.latestFileSize)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(.cyan)
                        }
                    }
                    .buttonStyle(.plain)

                    Button(action: { onRevealFile(fileURL) }) {
                        Image(systemName: "folder")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.75))
                            .frame(width: 18, height: 18)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            }
        }
    }

    private func shortHost(_ host: String) -> String {
        host.count > 14 ? String(host.prefix(13)) + "…" : host
    }

    private func shortName(_ name: String) -> String {
        name.count > 16 ? String(name.prefix(15)) + "…" : name
    }
}
