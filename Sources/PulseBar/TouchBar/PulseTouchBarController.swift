import AppKit
import SwiftUI

final class PulseTouchHostingView<Content: View>: NSHostingView<Content> {
    var onTwoFingerSwipe: ((Bool) -> Void)?
    var onRightZoneSwipe: ((Bool) -> Void)?
    var onAnyTouch: (() -> Void)?

    private var initialTouches: [ObjectIdentifier: NSPoint] = [:]
    private var latestTouches: [ObjectIdentifier: NSPoint] = [:]
    private var peakTouchCount: Int = 0

    required init(rootView: Content) {
        super.init(rootView: rootView)
        allowedTouchTypes = [.direct]
        wantsRestingTouches = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        allowedTouchTypes = [.direct]
        wantsRestingTouches = false
    }

    override func touchesBegan(with event: NSEvent) {
        onAnyTouch?()
        let wasEmpty = initialTouches.isEmpty
        let active = event.touches(matching: .touching, in: self)
        peakTouchCount = max(peakTouchCount, active.count)
        for t in active {
            let key = ObjectIdentifier(t.identity as AnyObject)
            let pt = t.location(in: self)
            if initialTouches[key] == nil {
                initialTouches[key] = pt
            }
            latestTouches[key] = pt
        }
        if wasEmpty && active.count == 1 {
            PulseFeedbackService.shared.playTap()
        }
        super.touchesBegan(with: event)
    }

    override func touchesMoved(with event: NSEvent) {
        let active = event.touches(matching: .touching, in: self)
        peakTouchCount = max(peakTouchCount, active.count)
        for t in active {
            latestTouches[ObjectIdentifier(t.identity as AnyObject)] = t.location(in: self)
        }
        if peakTouchCount < 2 {
            super.touchesMoved(with: event)
        }
    }

    override func touchesEnded(with event: NSEvent) {
        for t in event.touches(matching: .ended, in: self) {
            latestTouches[ObjectIdentifier(t.identity as AnyObject)] = t.location(in: self)
        }

        let remaining = event.touches(matching: .touching, in: self)
        if remaining.isEmpty {
            evaluateGesture()
            initialTouches.removeAll()
            latestTouches.removeAll()
            peakTouchCount = 0
        }
        super.touchesEnded(with: event)
    }

    override func touchesCancelled(with event: NSEvent) {
        initialTouches.removeAll()
        latestTouches.removeAll()
        peakTouchCount = 0
        super.touchesCancelled(with: event)
    }

    private func evaluateGesture() {
        guard let (firstKey, startPt) = initialTouches.first,
              let endPt = latestTouches[firstKey] else {
            return
        }
        let dx = endPt.x - startPt.x
        let dy = endPt.y - startPt.y
        guard abs(dx) > abs(dy) * 1.2 else { return }

        if peakTouchCount >= 2 && abs(dx) > 34 {
            onTwoFingerSwipe?(dx < 0)
        } else if peakTouchCount == 1 && startPt.x > max(0, bounds.width - 155) && abs(dx) > 26 {
            onRightZoneSwipe?(dx > 0)
        }
    }
}

final class TouchBarState: ObservableObject {
    @Published var timeString: String = "--:--:--"
    @Published var hudSnapshot = SystemHUDSnapshot()
    @Published var powerSnapshot = PulseHardwareSensors.readSnapshot()
    @Published var musicSnapshot = MusicSnapshot()
    @Published var bluetoothSnapshot = BluetoothSnapshot()
    @Published var mixerSnapshot = MixerSnapshot()
    @Published var vpnSnapshot = VPNSnapshot()
    @Published var serverStatuses: [ServerStatus] = []
    @Published var notificationBadges: [AppBadgeNotification] = []
    @Published var capturedNotifications: [CapturedNotification] = []
    @Published var appProfile = AppActionsProfile(appLabel: "MACOS", accentName: "yellow", actions: [])
    @Published var weatherFinance = WeatherFinanceSnapshot()
    @Published var storageWiFi = StorageWiFiSnapshot()
    @Published var downloadRadar = DownloadRadarSnapshot()
    @Published var isIdleSaverActive: Bool = false
    @Published var idleSaverEnabled: Bool = true
    @Published var idleSaverTimeout: Double = 30.0
    @Published var screensaverEffect: ScreensaverEffect = .plasmaWave
    var lastInteractionDate: Date = Date()

    func registerInteraction() {
        lastInteractionDate = Date()
        if isIdleSaverActive {
            withAnimation(.easeInOut(duration: 0.2)) {
                isIdleSaverActive = false
            }
        }
    }
}

struct PulseMainTouchBarView: View {
    @ObservedObject var state: TouchBarState
    @ObservedObject var context: ContextEngine
    @ObservedObject var audioSpectrum: AudioSpectrumService
    @ObservedObject var sleepPrivacy: SleepAndPrivacyService
    @ObservedObject var cyberPet: CyberPetService
    @ObservedObject var gitService: GitModuleService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    var onModeSelected: (PulseMode) -> Void
    var onMusicPlayPause: () -> Void
    var onMusicNext: () -> Void
    var onMusicPrev: () -> Void
    var onMusicSeek: (TimeInterval) -> Void
    var onMusicToggleLike: () -> Void
    var onMusicToggleShuffle: () -> Void
    var onMusicToggleRepeat: () -> Void
    var onBluetoothCycleOutput: () -> Void
    var onMixerSetVolume: (String, Double) -> Void
    var onMixerToggleMute: (String, Bool) -> Void
    var onVPNRefresh: () -> Void
    var onVPNToggle: () -> Void
    var onServersRefresh: () -> Void
    var onToggleNotificationsDrawer: () -> Void
    var onActivateApp: (String) -> Void
    var onEmptyTrash: () -> Void
    var onStartDownload: (String) -> Void
    var onCancelDownload: () -> Void
    var onOpenDownloadedFile: (URL) -> Void
    var onRevealDownloadedFile: (URL) -> Void
    var onDownloadToggleFormat: () -> Void

    @State private var isMenuOpen = false
    @State private var showRatesInsteadOfWeather = false

    var body: some View {
        Group {
            if state.isIdleSaverActive && !isMenuOpen {
                OLEDScreensaverView(
                    timeString: state.timeString,
                    weatherIcon: state.weatherFinance.weatherIcon,
                    tempText: state.weatherFinance.tempText,
                    spectrum: audioSpectrum,
                    effect: $state.screensaverEffect,
                    accentColor: themeManager.accent(for: context.currentMode.accent),
                    onWake: {
                        state.registerInteraction()
                    }
                )
            } else {
                activeContent
            }
        }
        .simultaneousGesture(
            TapGesture().onEnded {
                state.registerInteraction()
            }
        )
    }

    private var activeContent: some View {
        HStack(spacing: 6) {
            if isMenuOpen {
                // Expanded Touch Bar Drawer Menu
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isMenuOpen = false
                    }
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 24, height: 22)
                        .background(Color.white.opacity(0.12))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 3) {
                        ForEach(themeManager.visibleModes) { mode in
                            let isSelected = context.currentMode == mode
                            let tint = themeManager.accent(for: mode.accent)
                            Button(action: {
                                onModeSelected(mode)
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    isMenuOpen = false
                                }
                            }) {
                                HStack(spacing: 2) {
                                    Image(systemName: mode.icon)
                                        .font(.system(size: 8, weight: .bold))
                                    Text(mode.rawValue)
                                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                                }
                                .foregroundColor(isSelected ? .black : .white.opacity(0.85))
                                .padding(.horizontal, 3.5)
                                .frame(height: 22)
                                .background(isSelected ? tint : Color.white.opacity(0.09))
                                .cornerRadius(5)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer(minLength: 2)

                Button(action: { context.autoMorphEnabled.toggle() }) {
                    HStack(spacing: 3) {
                        Circle()
                            .fill(context.autoMorphEnabled ? Color.black : Color.white.opacity(0.4))
                            .frame(width: 5, height: 5)
                        Text("AUTO")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                    }
                    .foregroundColor(context.autoMorphEnabled ? .black : .white.opacity(0.6))
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(context.autoMorphEnabled ? Color.green : Color.white.opacity(0.08))
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)
            } else {
                // Single compact menu trigger pill
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isMenuOpen = true
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: context.currentMode.icon)
                            .font(.system(size: 10, weight: .bold))
                        Text(context.currentMode.rawValue)
                            .font(fontManager.font(size: 10, bold: true))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .opacity(0.65)
                    }
                    .foregroundColor(.black)
                    .frame(width: 66, height: 22)
                    .background(themeManager.accent(for: context.currentMode.accent))
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .fixedSize()

                // Active Module Content
                ZStack(alignment: .leading) {
                    switch context.currentMode {
                    case .hud:
                        HUDModuleView(snapshot: state.hudSnapshot)
                    case .power:
                        PowerModuleView(snapshot: state.powerSnapshot)
                    case .music:
                        MusicModuleView(
                            snapshot: state.musicSnapshot,
                            onPlayPause: onMusicPlayPause,
                            onNext: onMusicNext,
                            onPrevious: onMusicPrev,
                            onSeek: onMusicSeek,
                            onToggleLike: onMusicToggleLike,
                            onToggleShuffle: onMusicToggleShuffle,
                            onToggleRepeat: onMusicToggleRepeat
                        )
                    case .bluetooth:
                        BluetoothModuleView(
                            snapshot: state.bluetoothSnapshot,
                            onCycleOutput: onBluetoothCycleOutput
                        )
                    case .mixer:
                        MixerModuleView(
                            snapshot: state.mixerSnapshot,
                            onSetVolume: onMixerSetVolume,
                            onToggleMute: onMixerToggleMute
                        )
                    case .vpn:
                        VPNModuleView(snapshot: state.vpnSnapshot, onRefresh: onVPNRefresh, onToggleVPN: onVPNToggle)
                    case .servers:
                        ServersModuleView(servers: state.serverStatuses, onRefresh: onServersRefresh)
                    case .notifications:
                        NotificationsModuleView(
                            badges: state.notificationBadges,
                            capturedCount: state.capturedNotifications.count,
                            latestNotification: state.capturedNotifications.first,
                            onToggleDrawer: onToggleNotificationsDrawer,
                            onActivateApp: onActivateApp
                        )
                    case .apps:
                        AppActionsModuleView(profile: state.appProfile)
                    case .disk:
                        DiskWiFiModuleView(snapshot: state.storageWiFi, onEmptyTrash: onEmptyTrash)
                    case .downloads:
                        DownloaderModuleView(
                            snapshot: state.downloadRadar,
                            onStartDownload: onStartDownload,
                            onCancelDownload: onCancelDownload,
                            onOpenFile: onOpenDownloadedFile,
                            onRevealFile: onRevealDownloadedFile,
                            onToggleFormat: onDownloadToggleFormat
                        )
                    case .visualizer:
                        VisualizerModuleView(
                            spectrum: audioSpectrum,
                            accentColor: themeManager.accent(for: context.currentMode.accent)
                        )
                    case .pet:
                        CyberPetModuleView(
                            pet: cyberPet,
                            spectrum: audioSpectrum
                        )
                    case .git:
                        GitModuleView(service: gitService)
                    case .meme:
                        MemeMonitorView(
                            cpuPercent: state.hudSnapshot.cpuUsagePercent,
                            cpuTemp: state.powerSnapshot.cpuTempCelsius,
                            batteryPercent: state.powerSnapshot.batteryPercent,
                            isCharging: state.powerSnapshot.isCharging,
                            wifiConnected: state.storageWiFi.wifiConnected,
                            pet: cyberPet
                        )
                    case .lava:
                        NeonLavaView(spectrum: audioSpectrum)
                    case .stick:
                        StickmanFightView()
                    case .sleep:
                        SleepPrivacyModuleView(service: sleepPrivacy)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()

                // Live Privacy / Sleep Timer indicator dot
                if sleepPrivacy.privacy.anyActive || sleepPrivacy.sleepTargetDate != nil {
                    HStack(spacing: 4) {
                        if sleepPrivacy.privacy.anyActive {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 6, height: 6)
                        }
                        if sleepPrivacy.sleepTargetDate != nil {
                            Text("💤\(sleepPrivacy.remainingSeconds / 60)m")
                                .font(fontManager.font(size: 9, bold: true))
                                .foregroundColor(.indigo)
                        }
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.07))
                    .cornerRadius(5)
                    .fixedSize()
                }

                // Weather / Currency Pill (tap to toggle)
                Button(action: { showRatesInsteadOfWeather.toggle() }) {
                    HStack(spacing: 4) {
                        if showRatesInsteadOfWeather {
                            Text(state.weatherFinance.combinedRatesText)
                                .font(fontManager.font(size: 10, bold: true))
                                .monospacedDigit()
                                .foregroundColor(.yellow)
                        } else {
                            Text(state.weatherFinance.weatherIcon)
                                .font(.system(size: 11))
                            Text(state.weatherFinance.tempText)
                                .font(fontManager.font(size: 10, bold: true))
                                .monospacedDigit()
                                .foregroundColor(.white.opacity(0.9))
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.07))
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .fixedSize()

                // Time flush on the right edge next to Control Strip (double-tap for screensaver)
                Text(state.timeString)
                    .font(fontManager.font(size: 11, bold: true))
                    .monospacedDigit()
                    .foregroundColor(themeManager.accent(for: context.currentMode.accent))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(5)
                    .fixedSize()
                    .onTapGesture(count: 2) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            state.isIdleSaverActive = true
                        }
                    }
            }
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, maxHeight: 30)
        .background(Color.black)
    }
}

final class PulseTouchBarController: NSObject, NSTouchBarDelegate {
    private let modalTouchBar = NSTouchBar()
    private let mainItemIdentifier = NSTouchBarItem.Identifier("com.pulsebar.main")
    private let escItemIdentifier = NSTouchBarItem.Identifier("com.pulsebar.esc")
    private let trayItemIdentifier = NSTouchBarItem.Identifier("com.pulsebar.tray")

    private var trayItem: NSCustomTouchBarItem?
    private let state = TouchBarState()
    private let context = ContextEngine()

    private let hudService = SystemHUDService()
    private let musicService = MusicService()
    private let bluetoothService = BluetoothService()
    private let mixerService = AudioMixerService()
    private let vpnService = VPNRadarService()
    private let serverService = ServerMonitorService()
    private let notificationService = NotificationFeedService()
    private let notificationDrawer = NotificationDrawerController()
    private let appActionsService = AppActionsService()
    private let weatherFinanceService = WeatherFinanceService()
    private let storageWiFiService = StorageWiFiService()
    private let downloaderService = VideoDownloaderService()
    private let audioSpectrum = AudioSpectrumService()
    private let sleepPrivacyService = SleepAndPrivacyService()
    private let cyberPetService = CyberPetService()
    private let gitService = GitModuleService()

    private var timer: Timer?
    private var appObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    private(set) var isPresented = false
    private var userWantsPresented = true

    private let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()

    override init() {
        super.init()
        modalTouchBar.delegate = self
        modalTouchBar.defaultItemIdentifiers = [mainItemIdentifier]
        modalTouchBar.escapeKeyReplacementItemIdentifier = escItemIdentifier
    }

    func start() {
        registerTrayItem()
        startMonitoring()
        presentModal()
    }

    func stop() {
        dismissModal()
        unregisterTrayItem()
        stopMonitoring()
    }

    func toggle() {
        if isPresented {
            userWantsPresented = false
            dismissModal()
        } else {
            userWantsPresented = true
            presentModal()
        }
    }

    func currentWeatherFinanceSettings() -> PulseBarSettings {
        weatherFinanceService.loadSettings()
    }

    func updateWeatherFinanceSettings(_ settings: PulseBarSettings) {
        if let eff = ScreensaverEffect(rawValue: settings.screensaverEffect) {
            state.screensaverEffect = eff
        }
        state.idleSaverTimeout = settings.idleSaverTimeout
        state.idleSaverEnabled = settings.idleSaverTimeout > 0
        UserDefaults.standard.set(settings.rtaPeakHold, forKey: "pulsebar.rta.peakHold")
        UserDefaults.standard.set(settings.preferredTerminal, forKey: "pulsebar.preferredTerminal")
        UserDefaults.standard.set(settings.memeSFW, forKey: "pulsebar.meme.sfw")
        UserDefaults.standard.set(settings.voiceDuckingEnabled, forKey: "pulsebar.mixer.voiceDucking")
        if !PulseThemeManager.shared.visibleModes.contains(context.currentMode) {
            context.selectManualMode(PulseThemeManager.shared.visibleModes.first ?? .hud)
        }
        weatherFinanceService.saveSettings(settings)
        weatherFinanceService.fetchIfNeeded(force: true) { [weak self] snap in
            self?.state.weatherFinance = snap
        }
    }

    func currentServerEntries() -> [ServerConfigEntry] {
        serverService.loadEntries()
    }

    func updateServerEntries(_ entries: [ServerConfigEntry]) {
        serverService.saveEntries(entries)
        serverService.fetchStatuses(force: true) { [weak self] list in
            self?.state.serverStatuses = list
        }
    }

    func triggerScreensaverNow() {
        audioSpectrum.start()
        withAnimation(.easeInOut(duration: 0.3)) {
            state.isIdleSaverActive = true
        }
    }

    func presentModal() {
        PulseTouchBarBridge.setSystemModalShowsCloseBox(false)
        modalTouchBar.escapeKeyReplacementItemIdentifier = escItemIdentifier
        let ok = PulseTouchBarBridge.presentSystemModalTouchBar(modalTouchBar, identifier: trayItemIdentifier)
        isPresented = ok
    }

    func dismissModal() {
        guard isPresented else { return }
        PulseTouchBarBridge.dismissSystemModalTouchBar(modalTouchBar)
        isPresented = false
    }

    private func reinforcePresenceIfNeeded() {
        guard userWantsPresented else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self = self, self.userWantsPresented else { return }
            self.presentModal()
        }
    }

    private func registerTrayItem() {
        guard trayItem == nil else { return }
        let item = NSCustomTouchBarItem(identifier: trayItemIdentifier)
        let button = NSButton(
            image: NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "PulseBar") ?? NSImage(),
            target: self,
            action: #selector(trayButtonTapped)
        )
        button.bezelColor = .systemCyan
        item.view = button
        trayItem = item
        _ = PulseTouchBarBridge.addSystemTrayItem(item, identifier: trayItemIdentifier)
    }

    private func unregisterTrayItem() {
        guard let item = trayItem else { return }
        PulseTouchBarBridge.removeSystemTrayItem(item, identifier: trayItemIdentifier)
        trayItem = nil
    }

    @objc private func trayButtonTapped() {
        toggle()
    }

    @objc private func escTapped() {
        PulseFeedbackService.shared.playTap()
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(options)
            return
        }
        let src = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: 0x35, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: 0x35, keyDown: false)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func startMonitoring() {
        if let frontApp = NSWorkspace.shared.frontmostApplication {
            context.handleFrontAppChanged(
                name: frontApp.localizedName ?? "macOS",
                bundleID: frontApp.bundleIdentifier ?? ""
            )
        }
        updateMetrics()

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateMetrics()
        }

        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            self?.context.handleFrontAppChanged(
                name: app.localizedName ?? "macOS",
                bundleID: app.bundleIdentifier ?? ""
            )
            self?.state.registerInteraction()
            self?.updateMetrics()
            self?.reinforcePresenceIfNeeded()
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reinforcePresenceIfNeeded()
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reinforcePresenceIfNeeded()
        }
    }

    private func stopMonitoring() {
        timer?.invalidate()
        timer = nil
        for obs in [appObserver, spaceObserver, wakeObserver].compactMap({ $0 }) {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        appObserver = nil
        spaceObserver = nil
        wakeObserver = nil
    }

    private func updateMetrics() {
        state.timeString = timeFormatter.string(from: Date())

        // Always poll macOS Notification Center banners in background
        notificationService.pollBannersIfTrusted()
        state.capturedNotifications = notificationService.getCapturedNotifications()

        weatherFinanceService.fetchIfNeeded { [weak self] snap in
            self?.state.weatherFinance = snap
        }

        sleepPrivacyService.tick()

        if state.idleSaverEnabled && state.idleSaverTimeout > 0 && !state.isIdleSaverActive && Date().timeIntervalSince(state.lastInteractionDate) >= state.idleSaverTimeout {
            withAnimation(.easeInOut(duration: 0.4)) {
                state.isIdleSaverActive = true
            }
        }

        let needsAudio = (context.currentMode == .visualizer || context.currentMode == .pet || context.currentMode == .lava || state.isIdleSaverActive)
        if needsAudio {
            audioSpectrum.start()
        } else {
            audioSpectrum.stop()
        }

        if (context.currentMode == .pet || context.currentMode == .meme) && !state.isIdleSaverActive {
            cyberPetService.startMonitoring()
        } else {
            cyberPetService.stopMonitoring()
        }

        switch context.currentMode {
        case .hud:
            state.hudSnapshot = hudService.sample()
        case .power:
            let power = PulseHardwareSensors.readSnapshot()
            state.powerSnapshot = power
            context.evaluateTelemetry(
                cpuTemp: power.cpuTempCelsius,
                watts: power.batteryWatts,
                fanRPM: Int(power.fan1RPM)
            )
        case .music:
            musicService.fetchSnapshot { [weak self] snap in
                self?.state.musicSnapshot = snap
            }
        case .bluetooth:
            bluetoothService.fetchSnapshot { [weak self] snap in
                self?.state.bluetoothSnapshot = snap
            }
        case .mixer:
            mixerService.fetchSnapshot { [weak self] snap in
                self?.state.mixerSnapshot = snap
            }
        case .vpn:
            vpnService.fetchSnapshot { [weak self] snap in
                self?.state.vpnSnapshot = snap
            }
        case .servers:
            serverService.fetchStatuses { [weak self] list in
                self?.state.serverStatuses = list
            }
        case .notifications:
            notificationService.fetchBadges { [weak self] list in
                self?.state.notificationBadges = list
            }
        case .apps:
            state.appProfile = appActionsService.profile(
                for: context.activeAppName,
                bundleID: context.activeBundleID
            )
        case .disk:
            storageWiFiService.fetchSnapshot { [weak self] snap in
                self?.state.storageWiFi = snap
            }
        case .downloads:
            downloaderService.fetchSnapshot { [weak self] snap in
                self?.state.downloadRadar = snap
            }
        case .visualizer:
            musicService.fetchSnapshot { [weak self] snap in
                self?.state.musicSnapshot = snap
            }
        case .pet:
            break
        case .git:
            gitService.refresh()
        case .meme:
            let power = PulseHardwareSensors.readSnapshot()
            state.hudSnapshot = hudService.sample()
            state.powerSnapshot = power
            context.evaluateTelemetry(cpuTemp: power.cpuTempCelsius, watts: power.batteryWatts, fanRPM: Int(power.fan1RPM))
            storageWiFiService.fetchSnapshot { [weak self] snap in
                self?.state.storageWiFi = snap
            }
        case .lava, .stick:
            break
        case .sleep:
            break
        }

        if context.currentMode != .power {
            let power = PulseHardwareSensors.readSnapshot()
            context.evaluateTelemetry(
                cpuTemp: power.cpuTempCelsius,
                watts: power.batteryWatts,
                fanRPM: Int(power.fan1RPM)
            )
        }
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        if identifier == escItemIdentifier {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let button = NSButton(title: "esc", target: self, action: #selector(escTapped))
            button.translatesAutoresizingMaskIntoConstraints = false
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.widthAnchor.constraint(equalToConstant: 64).isActive = true
            item.view = button
            return item
        }
        guard identifier == mainItemIdentifier else { return nil }
        let item = NSCustomTouchBarItem(identifier: identifier)
        let hostingView = PulseTouchHostingView(
            rootView: PulseMainTouchBarView(
                state: state,
                context: context,
                audioSpectrum: audioSpectrum,
                sleepPrivacy: sleepPrivacyService,
                cyberPet: cyberPetService,
                gitService: gitService,
                onModeSelected: { [weak self] mode in
                    PulseFeedbackService.shared.playTap()
                    self?.context.selectManualMode(mode)
                    self?.updateMetrics()
                },
                onMusicPlayPause: { [weak self] in
                    guard let self = self else { return }
                    self.musicService.togglePlayPause(app: self.state.musicSnapshot.activeApp)
                },
                onMusicNext: { [weak self] in
                    guard let self = self else { return }
                    self.musicService.nextTrack(app: self.state.musicSnapshot.activeApp)
                },
                onMusicPrev: { [weak self] in
                    guard let self = self else { return }
                    self.musicService.previousTrack(app: self.state.musicSnapshot.activeApp)
                },
                onMusicSeek: { [weak self] seconds in
                    guard let self = self else { return }
                    self.musicService.seek(app: self.state.musicSnapshot.activeApp, to: seconds)
                },
                onMusicToggleLike: { [weak self] in
                    guard let self = self else { return }
                    self.musicService.toggleLike(app: self.state.musicSnapshot.activeApp)
                },
                onMusicToggleShuffle: { [weak self] in
                    guard let self = self else { return }
                    self.musicService.toggleShuffle(app: self.state.musicSnapshot.activeApp)
                },
                onMusicToggleRepeat: { [weak self] in
                    guard let self = self else { return }
                    self.musicService.toggleRepeat(app: self.state.musicSnapshot.activeApp)
                },
                onBluetoothCycleOutput: { [weak self] in
                    guard let self = self else { return }
                    self.bluetoothService.cycleAudioOutput(devices: self.state.bluetoothSnapshot.audioOutputs)
                    self.bluetoothService.fetchSnapshot { snap in
                        self.state.bluetoothSnapshot = snap
                    }
                },
                onMixerSetVolume: { [weak self] id, vol in
                    self?.mixerService.setVolume(channelID: id, volume: vol)
                },
                onMixerToggleMute: { [weak self] id, muted in
                    self?.mixerService.toggleMute(channelID: id, currentMuted: muted)
                    self?.mixerService.fetchSnapshot { snap in
                        self?.state.mixerSnapshot = snap
                    }
                },
                onVPNRefresh: { [weak self] in
                    self?.vpnService.fetchSnapshot(forceRefresh: true) { snap in
                        self?.state.vpnSnapshot = snap
                    }
                },
                onVPNToggle: { [weak self] in
                    VPNRadarService.togglePrimaryVPN { _ in
                        self?.vpnService.fetchSnapshot(forceRefresh: true) { snap in
                            self?.state.vpnSnapshot = snap
                        }
                    }
                },
                onServersRefresh: { [weak self] in
                    self?.serverService.fetchStatuses(force: true) { list in
                        self?.state.serverStatuses = list
                    }
                },
                onToggleNotificationsDrawer: { [weak self] in
                    guard let self = self else { return }
                    self.notificationDrawer.toggle(
                        state: self.state,
                        onClear: {
                            self.notificationService.clearCaptured()
                            self.state.capturedNotifications = []
                        },
                        onTest: {
                            self.notificationService.addTestNotification()
                            self.state.capturedNotifications = self.notificationService.getCapturedNotifications()
                        },
                        onActivateApp: { bundleID in
                            self.notificationService.activateApp(bundleID: bundleID)
                        }
                    )
                },
                onActivateApp: { [weak self] bundleID in
                    self?.notificationService.activateApp(bundleID: bundleID)
                },
                onEmptyTrash: { [weak self] in
                    self?.storageWiFiService.emptyTrash {
                        self?.storageWiFiService.fetchSnapshot { snap in
                            self?.state.storageWiFi = snap
                        }
                    }
                },
                onStartDownload: { [weak self] url in
                    self?.downloaderService.startDownload(url: url) {
                        self?.downloaderService.fetchSnapshot { snap in
                            self?.state.downloadRadar = snap
                        }
                    }
                },
                onCancelDownload: { [weak self] in
                    self?.downloaderService.cancelDownload()
                    self?.downloaderService.fetchSnapshot { snap in
                        self?.state.downloadRadar = snap
                    }
                },
                onOpenDownloadedFile: { [weak self] url in
                    self?.downloaderService.openFile(url)
                },
                onRevealDownloadedFile: { [weak self] url in
                    self?.downloaderService.revealInFinder(url)
                },
                onDownloadToggleFormat: { [weak self] in
                    self?.downloaderService.toggleFormat()
                    self?.downloaderService.fetchSnapshot { snap in
                        self?.state.downloadRadar = snap
                    }
                }
            )
        )
        hostingView.onAnyTouch = { [weak self] in
            self?.state.registerInteraction()
        }
        hostingView.onTwoFingerSwipe = { [weak self] forward in
            guard let self = self else { return }
            PulseFeedbackService.shared.playSwipe()
            let visible = PulseThemeManager.shared.visibleModes
            guard let idx = visible.firstIndex(of: self.context.currentMode) else {
                if let first = visible.first {
                    self.context.selectManualMode(first)
                    self.updateMetrics()
                }
                return
            }
            let nextIdx = forward
                ? (idx + 1) % visible.count
                : (idx - 1 + visible.count) % visible.count
            self.context.selectManualMode(visible[nextIdx])
            self.updateMetrics()
        }
        hostingView.onRightZoneSwipe = { [weak self] isNext in
            guard let self = self else { return }
            PulseFeedbackService.shared.playSwipe()
            if self.state.musicSnapshot.isPlaying || self.context.currentMode == .music {
                if isNext {
                    self.musicService.nextTrack(app: self.state.musicSnapshot.activeApp)
                } else {
                    self.musicService.previousTrack(app: self.state.musicSnapshot.activeApp)
                }
            } else {
                self.context.cycleMode(forward: isNext)
                self.updateMetrics()
            }
        }
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        let widthConstraint = hostingView.widthAnchor.constraint(equalToConstant: 2000)
        widthConstraint.priority = .defaultLow
        widthConstraint.isActive = true
        item.view = hostingView
        return item
    }
}
