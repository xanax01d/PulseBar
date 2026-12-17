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

// MARK: - Large Artwork + Synced Lyrics Popup

final class LyricsPopupState: ObservableObject {
    static let shared = LyricsPopupState()

    @Published var isVisible: Bool = false
    @Published var snapshot: MusicSnapshot = MusicSnapshot()
    @Published var currentPosition: TimeInterval = 0

    private let lyricsHelper = LyricsService()

    var activeLineIndex: Int? {
        lyricsHelper.currentLineIndex(in: snapshot.lyricLines, at: currentPosition)
    }
}

final class LyricsPopupController {
    static let shared = LyricsPopupController()
    private var panel: NSPanel?

    func toggle(snapshot: MusicSnapshot, position: TimeInterval) {
        if let p = panel, p.isVisible {
            close()
        } else {
            show(snapshot: snapshot, position: position)
        }
    }

    func show(snapshot: MusicSnapshot, position: TimeInterval) {
        LyricsPopupState.shared.snapshot = snapshot
        LyricsPopupState.shared.currentPosition = position
        LyricsPopupState.shared.isVisible = true

        if let p = panel {
            p.orderFrontRegardless()
            return
        }

        let contentView = NSHostingView(rootView: LyricsPopupView(onClose: { [weak self] in
            self?.close()
        }))

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 340),
            styleMask: [.nonactivatingPanel, .titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.96)
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = contentView

        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            let x = frame.midX - 210
            let y = frame.minY + 80
            p.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            p.center()
        }

        p.orderFrontRegardless()
        self.panel = p
    }

    func close() {
        LyricsPopupState.shared.isVisible = false
        panel?.orderOut(nil)
    }
}

struct LyricsPopupView: View {
    var onClose: () -> Void
    @ObservedObject private var state = LyricsPopupState.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @ObservedObject private var fontManager = PulseFontManager.shared

    private var accentColor: Color {
        themeManager.accent(for: .green)
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Group {
                    if let art = state.snapshot.artwork {
                        Image(nsImage: art)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            Color.white.opacity(0.08)
                            Image(systemName: "music.note")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundColor(accentColor)
                        }
                    }
                }
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(accentColor.opacity(0.45), lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 5) {
                    if state.snapshot.activeApp != .none {
                        Text(state.snapshot.activeApp.rawValue.uppercased())
                            .font(fontManager.font(size: 9, bold: true))
                            .foregroundColor(accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accentColor.opacity(0.15))
                            .cornerRadius(4)
                    }

                    Text(state.snapshot.hasTrack ? state.snapshot.track : "No Active Track")
                        .font(fontManager.font(size: 15, bold: true))
                        .foregroundColor(.white)
                        .lineLimit(2)

                    Text(state.snapshot.artist.isEmpty ? "—" : state.snapshot.artist)
                        .font(fontManager.font(size: 12, bold: false))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)
                }

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }

            Divider().background(Color.white.opacity(0.12))

            if state.snapshot.lyricLines.isEmpty {
                Spacer()
                Text(state.snapshot.hasTrack ? "No synced lyrics found for this track" : "Play a track to view synced lyrics")
                    .font(fontManager.font(size: 12, bold: false))
                    .foregroundColor(.white.opacity(0.45))
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            let activeIdx = state.activeLineIndex
                            ForEach(Array(state.snapshot.lyricLines.enumerated()), id: \.element.id) { idx, line in
                                let isActive = (idx == activeIdx)
                                Text(line.text.isEmpty ? "♪" : line.text)
                                    .font(fontManager.font(size: isActive ? 14 : 12, bold: isActive))
                                    .foregroundColor(isActive ? accentColor : .white.opacity(idx < (activeIdx ?? 0) ? 0.38 : 0.65))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 2)
                                    .id(idx)
                                    .animation(.easeInOut(duration: 0.2), value: activeIdx)
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                    .onChange(of: state.activeLineIndex) { newIdx in
                        if let idx = newIdx {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                proxy.scrollTo(idx, anchor: .center)
                            }
                        }
                    }
                    .onAppear {
                        if let idx = state.activeLineIndex {
                            proxy.scrollTo(idx, anchor: .center)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 420, height: 340)
        .background(Color(NSColor(calibratedWhite: 0.08, alpha: 0.96)))
    }
}

// MARK: - Touch Bar Music Module View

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

    @State private var optimisticLiked: Bool? = nil
    @State private var optimisticShuffled: Bool? = nil
    @State private var optimisticRepeat: MusicRepeatMode? = nil

    @AppStorage(MusicService.preferredPlayerDefaultsKey) private var preferredPlayerRaw: String = MusicPreferredPlayer.auto.rawValue
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @ObservedObject private var lyricsPopupState = LyricsPopupState.shared

    private let contentWidth: CGFloat = 154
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

    private var effectiveLiked: Bool {
        optimisticLiked ?? snapshot.isLiked
    }

    private var effectiveShuffled: Bool {
        optimisticShuffled ?? snapshot.isShuffled
    }

    private var effectiveRepeat: MusicRepeatMode {
        optimisticRepeat ?? snapshot.repeatMode
    }

    private var displayedText: String {
        if !snapshot.hasTrack {
            switch preferredPlayer {
            case .spotify: return "Spotify (stopped)"
            case .appleMusic: return "Apple Music (stopped)"
            case .yandexMusic: return "Yandex Music (stopped)"
            case .auto: return "No active track"
            }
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
        HStack(spacing: 5) {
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
                    let currentPos = snapshot.duration > 0 ? smoothProgress * snapshot.duration : snapshot.position
                    LyricsPopupController.shared.toggle(snapshot: snapshot, position: currentPos)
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
                    .frame(width: contentWidth + 56, height: 12)
                }
            }
            .padding(.leading, 3)
            .padding(.trailing, 6)
            .padding(.vertical, 2)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)
            .onAppear {
                syncAnchor(from: snapshot)
                if lyricsPopupState.isVisible {
                    lyricsPopupState.snapshot = snapshot
                    lyricsPopupState.currentPosition = snapshot.position
                }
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
                smoothProgress = snapshot.duration > 0
                    ? min(1.0, max(0.0, snapshot.position / snapshot.duration))
                    : 0
                optimisticLiked = nil
                optimisticShuffled = nil
                optimisticRepeat = nil
                if lyricsPopupState.isVisible {
                    lyricsPopupState.snapshot = snapshot
                    lyricsPopupState.currentPosition = snapshot.position
                }
            }
            .onChange(of: snapshot.isPlaying) { _ in
                syncAnchor(from: snapshot)
                if lyricsPopupState.isVisible {
                    lyricsPopupState.snapshot = snapshot
                }
            }
            .onChange(of: snapshot.isLiked) { newVal in
                if optimisticLiked == newVal { optimisticLiked = nil }
            }
            .onChange(of: snapshot.isShuffled) { newVal in
                if optimisticShuffled == newVal { optimisticShuffled = nil }
            }
            .onChange(of: snapshot.repeatMode) { newVal in
                if optimisticRepeat == newVal { optimisticRepeat = nil }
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

                if lyricsPopupState.isVisible {
                    lyricsPopupState.snapshot = snapshot
                    lyricsPopupState.currentPosition = pos
                }
            }

            // Transport controls
            HStack(spacing: 4) {
                Button(action: onPrevious) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 26, height: 24)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button(action: onPlayPause) {
                    Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.black)
                        .frame(width: 32, height: 24)
                        .background(accentColor)
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button(action: onNext) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 26, height: 24)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }

            // Secondary actions: Like, Shuffle, Repeat, Lyrics Popup, Preferred Player
            HStack(spacing: 3) {
                Button(action: {
                    guard snapshot.supportsLike else { return }
                    PulseFeedbackService.shared.playTap()
                    optimisticLiked = !effectiveLiked
                    if let onToggleLike = onToggleLike {
                        onToggleLike()
                    } else {
                        MusicService.toggleLike(app: snapshot.activeApp, track: snapshot.track, artist: snapshot.artist)
                    }
                }) {
                    Image(systemName: effectiveLiked ? "heart.fill" : "heart")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(
                            !snapshot.supportsLike
                                ? .white.opacity(0.25)
                                : (effectiveLiked ? .pink : .white.opacity(0.75))
                        )
                        .frame(width: 22, height: 24)
                        .background(
                            !snapshot.supportsLike
                                ? Color.white.opacity(0.04)
                                : (effectiveLiked ? Color.pink.opacity(0.18) : Color.white.opacity(0.08))
                        )
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .disabled(!snapshot.supportsLike)

                Button(action: {
                    guard snapshot.supportsShuffleRepeat else { return }
                    PulseFeedbackService.shared.playTap()
                    optimisticShuffled = !effectiveShuffled
                    if let onToggleShuffle = onToggleShuffle {
                        onToggleShuffle()
                    } else {
                        MusicService.toggleShuffle(app: snapshot.activeApp)
                    }
                }) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(
                            !snapshot.supportsShuffleRepeat
                                ? .white.opacity(0.25)
                                : (effectiveShuffled ? accentColor : .white.opacity(0.7))
                        )
                        .frame(width: 22, height: 24)
                        .background(
                            !snapshot.supportsShuffleRepeat
                                ? Color.white.opacity(0.04)
                                : (effectiveShuffled ? accentColor.opacity(0.18) : Color.white.opacity(0.08))
                        )
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .disabled(!snapshot.supportsShuffleRepeat)

                Button(action: {
                    guard snapshot.supportsShuffleRepeat else { return }
                    PulseFeedbackService.shared.playTap()
                    switch effectiveRepeat {
                    case .off: optimisticRepeat = .all
                    case .all: optimisticRepeat = snapshot.activeApp == .appleMusic ? .one : .off
                    case .one: optimisticRepeat = .off
                    }
                    if let onToggleRepeat = onToggleRepeat {
                        onToggleRepeat()
                    } else {
                        MusicService.toggleRepeat(app: snapshot.activeApp)
                    }
                }) {
                    Image(systemName: effectiveRepeat == .one ? "repeat.1" : "repeat")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(
                            !snapshot.supportsShuffleRepeat
                                ? .white.opacity(0.25)
                                : (effectiveRepeat != .off ? accentColor : .white.opacity(0.7))
                        )
                        .frame(width: 22, height: 24)
                        .background(
                            !snapshot.supportsShuffleRepeat
                                ? Color.white.opacity(0.04)
                                : (effectiveRepeat != .off ? accentColor.opacity(0.18) : Color.white.opacity(0.08))
                        )
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .disabled(!snapshot.supportsShuffleRepeat)

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    let currentPos = snapshot.duration > 0 ? smoothProgress * snapshot.duration : snapshot.position
                    LyricsPopupController.shared.toggle(snapshot: snapshot, position: currentPos)
                }) {
                    Text("LYR")
                        .font(fontManager.font(size: 8, bold: true))
                        .foregroundColor(lyricsPopupState.isVisible ? .black : .white.opacity(0.8))
                        .padding(.horizontal, 4)
                        .frame(height: 24)
                        .background(lyricsPopupState.isVisible ? accentColor : Color.white.opacity(0.08))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                if snapshot.hasMultiplePlayers || preferredPlayer != .auto {
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        let next = preferredPlayer.next
                        preferredPlayerRaw = next.rawValue
                        MusicService.preferredPlayer = next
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
