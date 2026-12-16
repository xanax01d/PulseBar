import AppKit
import SwiftUI

struct MarqueeText: View {
    let text: String
    let font: Font
    let color: Color
    let containerWidth: CGFloat

    @State private var textWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var pendingWorkItem: DispatchWorkItem?
    @State private var animationGeneration: Int = 0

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
        .onDisappear { cancelPendingAnimation() }
        .onChange(of: text) { _ in
            startAnimationIfNeeded()
        }
        .onChange(of: textWidth) { _ in
            startAnimationIfNeeded()
        }
    }

    private func cancelPendingAnimation() {
        pendingWorkItem?.cancel()
        pendingWorkItem = nil
        animationGeneration += 1
        withAnimation(.linear(duration: 0)) {
            offset = 0
        }
    }

    private func startAnimationIfNeeded() {
        cancelPendingAnimation()

        let overflow = textWidth - containerWidth
        guard overflow > 4 else { return }

        let gen = animationGeneration
        let duration = max(2.2, Double(overflow) / 28.0)
        let workItem = DispatchWorkItem {
            guard gen == animationGeneration else { return }
            withAnimation(.linear(duration: duration).repeatForever(autoreverses: true)) {
                offset = -(overflow + 8)
            }
        }
        pendingWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: workItem)
    }
}

struct AudioVisualizerView: View {
    let isPlaying: Bool
    @State private var phase: Double = 0
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private let barCount = 7
    private let timer = Timer.publish(every: 0.14, on: .main, in: .common).autoconnect()

    var body: some View {
        let accent = themeManager.accent(for: .green)
        HStack(spacing: 2) {
            ForEach(0..<barCount, id: \.self) { idx in
                let heightRatio = isPlaying
                    ? 0.25 + 0.75 * abs(sin(phase + Double(idx) * 0.85))
                    : 0.2
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(isPlaying ? accent : Color.white.opacity(0.35))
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
    var onToggleLike: (() -> Void)? = nil
    var onToggleShuffle: (() -> Void)? = nil
    var onToggleRepeat: (() -> Void)? = nil

    @State private var preferLyrics: Bool = true
    @State private var anchorPosition: TimeInterval = 0
    @State private var anchorDate: Date = Date()
    @State private var smoothProgress: Double = 0

    @State private var isDraggingSlider: Bool = false
    @State private var seekCooldownUntil: Date = .distantPast
    @State private var optimisticPosition: TimeInterval = 0
    @State private var lastSeekDispatchDate: Date = .distantPast

    @AppStorage(MusicService.preferredPlayerDefaultsKey) private var preferredPlayerRaw: String = MusicPreferredPlayer.auto.rawValue
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private let contentWidth: CGFloat = 176
    private let smoothTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var accentColor: Color {
        themeManager.accent(for: .green)
    }

    private var nsAccentColor: NSColor {
        switch themeManager.currentTheme {
        case .neon, .matrix: return .systemGreen
        case .amber: return .systemOrange
        case .monochrome: return .white
        }
    }

    private var preferredPlayer: MusicPreferredPlayer {
        MusicPreferredPlayer(rawValue: preferredPlayerRaw) ?? .auto
    }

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
        (preferLyrics && snapshot.currentLyric != nil) ? accentColor : .white
    }

    private var timeReadout: String {
        guard snapshot.duration > 0 else { return "--:--/--:--" }
        let currentSec = isDraggingSlider ? optimisticPosition : (smoothProgress * snapshot.duration)
        return "\(formatTime(currentSec))/\(formatTime(snapshot.duration))"
    }

    var body: some View {
        HStack(spacing: 6) {
            // Unified Player Capsule: Artwork + Track/Lyrics + Time + Scrubber
            HStack(spacing: 6) {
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
                                .foregroundColor(snapshot.isPlaying ? accentColor : .white.opacity(0.5))
                        }
                    }
                }
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(snapshot.isPlaying ? accentColor.opacity(0.55) : Color.white.opacity(0.15), lineWidth: 1)
                )
                .onTapGesture {
                    PulseFeedbackService.shared.playTap()
                    preferLyrics.toggle()
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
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
                            PulseFeedbackService.shared.playTap()
                            preferLyrics.toggle()
                        }

                        Text(timeReadout)
                            .font(fontManager.font(size: 8, bold: true))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.65))
                            .fixedSize()
                    }

                    TouchBarSlider(
                        value: smoothProgress,
                        tintColor: nsAccentColor,
                        onEditingChanged: { editing in
                            if editing {
                                isDraggingSlider = true
                            } else {
                                isDraggingSlider = false
                                seekCooldownUntil = Date().addingTimeInterval(1.8)
                                anchorPosition = optimisticPosition
                                anchorDate = Date()
                                if snapshot.duration > 0 {
                                    smoothProgress = min(1.0, max(0.0, optimisticPosition / snapshot.duration))
                                    onSeek(optimisticPosition)
                                }
                            }
                        }
                    ) { p in
                        guard snapshot.duration > 0 else { return }
                        isDraggingSlider = true
                        let targetSec = snapshot.duration * p
                        optimisticPosition = targetSec
                        anchorPosition = targetSec
                        anchorDate = Date()
                        smoothProgress = p
                        seekCooldownUntil = Date().addingTimeInterval(1.8)

                        let now = Date()
                        if now.timeIntervalSince(lastSeekDispatchDate) >= 0.15 {
                            lastSeekDispatchDate = now
                            onSeek(targetSec)
                        }
                    }
                    .frame(width: contentWidth + 58, height: 12)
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
                isDraggingSlider = false
                seekCooldownUntil = .distantPast
                optimisticPosition = snapshot.position
                anchorPosition = snapshot.position
                anchorDate = Date()
            }
            .onChange(of: snapshot.isPlaying) { _ in
                syncAnchor(from: snapshot)
            }
            .onReceive(smoothTimer) { now in
                guard snapshot.duration > 0 else {
                    if !isDraggingSlider {
                        smoothProgress += (0 - smoothProgress) * 0.35
                        if smoothProgress < 0.002 { smoothProgress = 0 }
                    }
                    return
                }

                if isDraggingSlider {
                    smoothProgress = min(1.0, max(0.0, optimisticPosition / snapshot.duration))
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
            HStack(spacing: 4) {
                Button(action: onPrevious) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 28, height: 24)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button(action: onPlayPause) {
                    Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.black)
                        .frame(width: 34, height: 24)
                        .background(accentColor)
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button(action: onNext) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 28, height: 24)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }

            // Secondary actions: Like, Shuffle, Repeat, Preferred Player
            HStack(spacing: 3) {
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    if let onToggleLike = onToggleLike {
                        onToggleLike()
                    } else {
                        MusicService.toggleLike(app: snapshot.activeApp)
                    }
                }) {
                    Image(systemName: snapshot.isLiked ? "heart.fill" : "heart")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(snapshot.isLiked ? .pink : .white.opacity(0.75))
                        .frame(width: 22, height: 24)
                        .background(snapshot.isLiked ? Color.pink.opacity(0.18) : Color.white.opacity(0.08))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    if let onToggleShuffle = onToggleShuffle {
                        onToggleShuffle()
                    } else {
                        MusicService.toggleShuffle(app: snapshot.activeApp)
                    }
                }) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(snapshot.isShuffled ? accentColor : .white.opacity(0.7))
                        .frame(width: 22, height: 24)
                        .background(snapshot.isShuffled ? accentColor.opacity(0.18) : Color.white.opacity(0.08))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    if let onToggleRepeat = onToggleRepeat {
                        onToggleRepeat()
                    } else {
                        MusicService.toggleRepeat(app: snapshot.activeApp)
                    }
                }) {
                    Image(systemName: snapshot.repeatMode == .one ? "repeat.1" : "repeat")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(snapshot.repeatMode != .off ? accentColor : .white.opacity(0.7))
                        .frame(width: 22, height: 24)
                        .background(snapshot.repeatMode != .off ? accentColor.opacity(0.18) : Color.white.opacity(0.08))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                if snapshot.hasMultiplePlayers || preferredPlayer != .auto {
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        preferredPlayerRaw = preferredPlayer.next.rawValue
                    }) {
                        Text(preferredPlayer.label)
                            .font(fontManager.font(size: 8, bold: true))
                            .foregroundColor(preferredPlayer == .auto ? .white.opacity(0.8) : .black)
                            .padding(.horizontal, 5)
                            .frame(height: 24)
                            .background(preferredPlayer == .auto ? Color.white.opacity(0.10) : accentColor)
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func syncAnchor(from snap: MusicSnapshot) {
        guard !isDraggingSlider, Date() >= seekCooldownUntil else { return }
        anchorPosition = snap.position
        anchorDate = Date()
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let clamped = max(0, Int(seconds.rounded(.down)))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
