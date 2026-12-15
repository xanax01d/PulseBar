import SwiftUI

struct MarqueeText: View {
    let text: String
    let font: Font
    let color: Color
    let containerWidth: CGFloat

    @State private var textWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Text(text)
                .font(font)
                .foregroundColor(.clear)
                .fixedSize(horizontal: true, vertical: false)
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .onAppear { textWidth = geo.size.width }
                            .onChange(of: text) { _ in textWidth = geo.size.width }
                            .onChange(of: geo.size.width) { w in textWidth = w }
                    }
                )

            Text(text)
                .font(font)
                .foregroundColor(color)
                .fixedSize(horizontal: true, vertical: false)
                .offset(x: offset)
        }
        .frame(width: containerWidth, height: 13, alignment: .leading)
        .clipped()
        .onAppear { startAnimationIfNeeded() }
        .onChange(of: text) { _ in
            offset = 0
            startAnimationIfNeeded()
        }
        .onChange(of: textWidth) { _ in
            startAnimationIfNeeded()
        }
    }

    private func startAnimationIfNeeded() {
        let overflow = textWidth - containerWidth
        guard overflow > 4 else {
            withAnimation(.easeOut(duration: 0.2)) {
                offset = 0
            }
            return
        }

        let duration = max(2.2, Double(overflow) / 28.0)
        offset = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            withAnimation(.linear(duration: duration).repeatForever(autoreverses: true)) {
                offset = -(overflow + 8)
            }
        }
    }
}

struct AudioVisualizerView: View {
    let isPlaying: Bool
    @State private var phase: Double = 0

    private let barCount = 7
    private let timer = Timer.publish(every: 0.14, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<barCount, id: \.self) { idx in
                let heightRatio = isPlaying
                    ? 0.25 + 0.75 * abs(sin(phase + Double(idx) * 0.85))
                    : 0.2
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(isPlaying ? Color.green : Color.white.opacity(0.35))
                    .frame(width: 2.5, height: 16 * heightRatio)
                    .animation(.easeInOut(duration: 0.12), value: phase)
            }
        }
        .frame(height: 16)
        .onReceive(timer) { _ in
            guard isPlaying else { return }
            phase += 0.65
        }
    }
}

struct MusicModuleView: View {
    let snapshot: MusicSnapshot
    var onPlayPause: () -> Void
    var onNext: () -> Void
    var onPrevious: () -> Void
    var onSeek: (TimeInterval) -> Void

    @State private var preferLyrics: Bool = true
    @State private var anchorPosition: TimeInterval = 0
    @State private var anchorDate: Date = Date()
    @State private var smoothProgress: Double = 0
    @ObservedObject private var fontManager = PulseFontManager.shared

    private let contentWidth: CGFloat = 242
    private let smoothTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var displayedText: String {
        if !snapshot.hasTrack {
            return "No active track (Spotify / Music)"
        }
        if preferLyrics, let lyric = snapshot.currentLyric, !lyric.isEmpty {
            return lyric
        }
        return "\(snapshot.track) — \(snapshot.artist)"
    }

    private var textColor: Color {
        (preferLyrics && snapshot.currentLyric != nil) ? .green : .white
    }

    var body: some View {
        HStack(spacing: 8) {
            // Unified Player Capsule: Artwork + Track/Lyrics + Scrubber
            HStack(spacing: 7) {
                Group {
                    if let artwork = snapshot.artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            Color.white.opacity(0.08)
                            Image(systemName: snapshot.isPlaying ? "music.note" : "music.quarternote.3")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(snapshot.isPlaying ? .green : .white.opacity(0.5))
                        }
                    }
                }
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(snapshot.isPlaying ? Color.green.opacity(0.55) : Color.white.opacity(0.15), lineWidth: 1)
                )
                .onTapGesture {
                    preferLyrics.toggle()
                }

                VStack(alignment: .leading, spacing: 1) {
                    ZStack(alignment: .leading) {
                        MarqueeText(
                            text: displayedText,
                            font: fontManager.font(size: 10, bold: true),
                            color: textColor,
                            containerWidth: contentWidth
                        )
                        .id(displayedText)
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            )
                        )
                    }
                    .frame(width: contentWidth, height: 13, alignment: .leading)
                    .clipped()
                    .animation(.easeInOut(duration: 0.25), value: displayedText)
                    .onTapGesture {
                        preferLyrics.toggle()
                    }

                    TouchBarSlider(
                        value: smoothProgress,
                        tintColor: .systemGreen
                    ) { p in
                        if snapshot.duration > 0 {
                            let targetSec = snapshot.duration * p
                            anchorPosition = targetSec
                            anchorDate = Date()
                            smoothProgress = p
                            onSeek(targetSec)
                        }
                    }
                    .frame(width: contentWidth, height: 12)
                }
            }
            .padding(.leading, 3)
            .padding(.trailing, 7)
            .padding(.vertical, 2)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)
            .onAppear {
                syncAnchor(from: snapshot)
            }
            .onChange(of: snapshot.position) { _ in
                syncAnchor(from: snapshot)
            }
            .onChange(of: snapshot.track) { _ in
                syncAnchor(from: snapshot)
            }
            .onChange(of: snapshot.isPlaying) { _ in
                syncAnchor(from: snapshot)
            }
            .onReceive(smoothTimer) { now in
                guard snapshot.duration > 0 else {
                    smoothProgress += (0 - smoothProgress) * 0.35
                    if smoothProgress < 0.002 { smoothProgress = 0 }
                    return
                }
                let pos = snapshot.isPlaying
                    ? anchorPosition + now.timeIntervalSince(anchorDate)
                    : anchorPosition
                let target = min(1.0, max(0.0, pos / snapshot.duration))
                if abs(target - smoothProgress) > 0.02 {
                    smoothProgress += (target - smoothProgress) * 0.32
                } else {
                    smoothProgress = target
                }
            }

            // Transport controls
            HStack(spacing: 5) {
                Button(action: onPrevious) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 34, height: 24)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button(action: onPlayPause) {
                    Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.black)
                        .frame(width: 42, height: 24)
                        .background(Color.green)
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button(action: onNext) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 34, height: 24)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func syncAnchor(from snap: MusicSnapshot) {
        anchorPosition = snap.position
        anchorDate = Date()
    }
}
