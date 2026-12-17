import SwiftUI

struct DownloaderModuleView: View {
    let snapshot: DownloadRadarSnapshot
    var onStartDownload: (String) -> Void
    var onCancelDownload: () -> Void
    var onOpenFile: (URL) -> Void
    var onRevealFile: (URL) -> Void
    var onToggleFormat: (() -> Void)? = nil
    var onDismissClipboard: (() -> Void)? = nil
    @ObservedObject private var fontManager = PulseFontManager.shared

    @State private var showHistory = false
    @State private var localFormat: DownloadFormat? = nil

    var body: some View {
        HStack(spacing: 6) {
            if snapshot.isDownloading {
                // Active progress bar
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

                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        onCancelDownload()
                    }) {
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
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    onStartDownload(url)
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: snapshot.isDirectFile ? "arrow.down.doc.fill" : "arrow.down.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                        Text(snapshot.mediaLabel ?? shortHost(snapshot.clipboardHost))
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundColor(.black)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(snapshot.isDirectFile ? Color.cyan : Color.green)
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)

                if snapshot.mediaLabel != nil {
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        if let custom = onDismissClipboard {
                            custom()
                        } else {
                            VideoDownloaderService.sharedInstance?.dismissDetectedClipboardURL()
                        }
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(.white.opacity(0.75))
                            .frame(width: 20, height: 22)
                            .background(Color.white.opacity(0.09))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }

                if !snapshot.isDirectFile {
                    let activeFormat = localFormat ?? snapshot.format
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        if let custom = onToggleFormat {
                            custom()
                        } else {
                            VideoDownloaderService.sharedInstance?.toggleFormat()
                            localFormat = (activeFormat == .mp4) ? .mp3 : .mp4
                        }
                    }) {
                        Text(activeFormat.rawValue)
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .foregroundColor(activeFormat == .mp3 ? .pink : .cyan)
                            .padding(.horizontal, 6)
                            .frame(height: 22)
                            .background(Color.white.opacity(0.09))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }

                if !snapshot.statusText.isEmpty {
                    Text(snapshot.statusText)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(snapshot.isError ? .red : (snapshot.statusText == "Готово!" ? .green : .white.opacity(0.75)))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .frame(height: 22)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(5)
                }
            } else {
                HStack(spacing: 4) {
                    Image(systemName: snapshot.isError ? "exclamationmark.triangle.fill" : "link")
                        .font(.system(size: 10))
                        .foregroundColor(snapshot.isError ? .red : .white.opacity(0.5))
                    Text(snapshot.statusText.isEmpty ? "Скопируй URL" : snapshot.statusText)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(snapshot.isError ? .red : .white.opacity(0.65))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            }

            // History toggle or Latest file in ~/Downloads
            if showHistory && !snapshot.recentDownloads.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(snapshot.recentDownloads) { item in
                            Button(action: {
                                PulseFeedbackService.shared.playTap()
                                onOpenFile(item.url)
                            }) {
                                HStack(spacing: 4) {
                                    Text(shortName(item.name))
                                        .font(fontManager.font(size: 9, bold: false))
                                        .foregroundColor(.white.opacity(0.9))
                                        .lineLimit(1)
                                    Text(item.size)
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(.cyan)
                                }
                                .padding(.horizontal, 6)
                                .frame(height: 22)
                                .background(Color.white.opacity(0.08))
                                .cornerRadius(5)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: 200)
            } else if let fileURL = snapshot.latestFileURL {
                HStack(spacing: 4) {
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        onOpenFile(fileURL)
                    }) {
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

                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        onRevealFile(fileURL)
                    }) {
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

            if !snapshot.recentDownloads.isEmpty {
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    showHistory.toggle()
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 9, weight: .bold))
                        Text("\(snapshot.recentDownloads.count)")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundColor(showHistory ? .black : .white.opacity(0.8))
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(showHistory ? Color.cyan : Color.white.opacity(0.08))
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)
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
