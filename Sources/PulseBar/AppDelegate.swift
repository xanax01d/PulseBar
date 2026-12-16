import AppKit
import Carbon
import ServiceManagement
import SwiftUI

struct ExportedPulseBarBackup: Codable {
    var settings: PulseBarSettings
    var servers: [ServerConfigEntry]
    var rtaUnitRaw: Int
    var rtaScaleId: String
    var rtaClipOffsetDb: Double
}

struct EditableServerRow: Identifiable {
    let id = UUID()
    var name: String
    var host: String
    var port: String
    var sshUser: String
}

struct SettingsWindowView: View {
    @State var selectedTab: Int = 0
    @State var city: String
    @State var pair1First: String
    @State var pair1Second: String
    @State var pair2First: String
    @State var pair2Second: String
    @State var fontPreset: String
    @State var themePreset: String
    @State var screensaverEffect: String
    @State var feedbackMode: String
    @State var launchAtLogin: Bool
    @State var idleSaverTimeout: Double
    @State var rtaPeakHold: Bool
    @State var preferredTerminal: String
    @State var memeSFW: Bool
    @State var globalHotKeyEnabled: Bool
    @State var voiceDuckingEnabled: Bool
    @State var rtaUnitRaw: Int
    @State var rtaScaleId: String
    @State var rtaClipOffsetDb: Double
    @StateObject private var sigGen = SignalGeneratorService()

    private var selectedRTAUnit: RTAUnit {
        RTAUnit(rawValue: rtaUnitRaw) ?? .dbfs
    }
    @State var enabledModes: Set<String>
    @State var serverRows: [EditableServerRow]

    var onSave: (PulseBarSettings, [ServerConfigEntry], Int, String, Double) -> Void
    var onCancel: () -> Void
    var onImportBackup: ((ExportedPulseBarBackup) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $selectedTab) {
                Text("Общее").tag(0)
                Text("Звук / RTA").tag(1)
                Text("Погода").tag(2)
                Text("Модули").tag(3)
                Text("Серверы").tag(4)
            }
            .pickerStyle(.segmented)

            if selectedTab == 0 {
                generalTab
            } else if selectedTab == 1 {
                rtaTab
            } else if selectedTab == 2 {
                weatherTab
            } else if selectedTab == 3 {
                modulesTab
            } else {
                serversTab
            }

            Spacer(minLength: 4)

            HStack {
                Button("Экспорт JSON") { exportBackup() }
                Button("Импорт JSON") { importBackup() }
                Spacer()
                Button("Отмена") {
                    sigGen.stop()
                    onCancel()
                }
                Button("Сохранить") {
                    sigGen.stop()
                    let settings = currentSettingsSnapshot()
                    let servers = currentServerEntries()
                    onSave(settings, servers, rtaUnitRaw, rtaScaleId, rtaClipOffsetDb)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 520, height: 450)
    }

    private func currentSettingsSnapshot() -> PulseBarSettings {
        PulseBarSettings(
            weatherCity: city,
            pair1First: pair1First,
            pair1Second: pair1Second,
            pair2First: pair2First,
            pair2Second: pair2Second,
            fontPreset: fontPreset,
            themePreset: themePreset,
            screensaverEffect: screensaverEffect,
            feedbackMode: feedbackMode,
            enabledModes: Array(enabledModes),
            launchAtLogin: launchAtLogin,
            idleSaverTimeout: idleSaverTimeout,
            rtaPeakHold: rtaPeakHold,
            preferredTerminal: preferredTerminal,
            memeSFW: memeSFW,
            globalHotKeyEnabled: globalHotKeyEnabled,
            voiceDuckingEnabled: voiceDuckingEnabled
        )
    }

    private func currentServerEntries() -> [ServerConfigEntry] {
        serverRows.compactMap { row -> ServerConfigEntry? in
            let name = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let host = row.host.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !host.isEmpty else { return nil }
            let port = UInt16(row.port.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 443
            let ssh = row.sshUser.trimmingCharacters(in: .whitespacesAndNewlines)
            return ServerConfigEntry(name: name, host: host, port: port, sshUser: ssh.isEmpty ? nil : ssh)
        }
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "pulsebar-backup.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            let backup = ExportedPulseBarBackup(
                settings: currentSettingsSnapshot(),
                servers: currentServerEntries(),
                rtaUnitRaw: rtaUnitRaw,
                rtaScaleId: rtaScaleId,
                rtaClipOffsetDb: rtaClipOffsetDb
            )
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? enc.encode(backup) {
                try? data.write(to: url)
            }
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url,
           let data = try? Data(contentsOf: url),
           let backup = try? JSONDecoder().decode(ExportedPulseBarBackup.self, from: data) {
            city = backup.settings.weatherCity
            pair1First = backup.settings.pair1First
            pair1Second = backup.settings.pair1Second
            pair2First = backup.settings.pair2First
            pair2Second = backup.settings.pair2Second
            fontPreset = backup.settings.fontPreset
            themePreset = backup.settings.themePreset
            screensaverEffect = backup.settings.screensaverEffect
            feedbackMode = backup.settings.feedbackMode
            enabledModes = Set(backup.settings.enabledModes)
            launchAtLogin = backup.settings.launchAtLogin
            idleSaverTimeout = backup.settings.idleSaverTimeout
            rtaPeakHold = backup.settings.rtaPeakHold
            preferredTerminal = backup.settings.preferredTerminal
            memeSFW = backup.settings.memeSFW
            globalHotKeyEnabled = backup.settings.globalHotKeyEnabled
            voiceDuckingEnabled = backup.settings.voiceDuckingEnabled
            rtaUnitRaw = backup.rtaUnitRaw
            rtaScaleId = backup.rtaScaleId
            rtaClipOffsetDb = backup.rtaClipOffsetDb
            serverRows = backup.servers.map {
                EditableServerRow(name: $0.name, host: $0.host, port: "\($0.port)", sshUser: $0.sshUser ?? "")
            }
            onImportBackup?(backup)
        }
    }

    private var generalTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Шрифт:")
                        .frame(width: 90, alignment: .trailing)
                    Picker("", selection: $fontPreset) {
                        ForEach(PulseFontPreset.allCases, id: \.rawValue) { preset in
                            Text(preset.rawValue).tag(preset.rawValue)
                        }
                    }
                    .labelsHidden()
                }

                HStack {
                    Text("Тема:")
                        .frame(width: 90, alignment: .trailing)
                    Picker("", selection: $themePreset) {
                        ForEach(PulseThemePreset.allCases, id: \.rawValue) { theme in
                            Text(theme.rawValue).tag(theme.rawValue)
                        }
                    }
                    .labelsHidden()
                }

                HStack {
                    Text("Заставка:")
                        .frame(width: 90, alignment: .trailing)
                    Picker("", selection: $screensaverEffect) {
                        ForEach(ScreensaverEffect.allCases, id: \.rawValue) { eff in
                            Text(eff.rawValue).tag(eff.rawValue)
                        }
                    }
                    .labelsHidden()
                    Picker("", selection: $idleSaverTimeout) {
                        Text("Выкл").tag(0.0)
                        Text("15с").tag(15.0)
                        Text("30с").tag(30.0)
                        Text("60с").tag(60.0)
                        Text("120с").tag(120.0)
                    }
                    .frame(width: 85)
                    .labelsHidden()
                }

                HStack {
                    Text("Отклик:")
                        .frame(width: 90, alignment: .trailing)
                    Picker("", selection: $feedbackMode) {
                        ForEach(PulseFeedbackMode.allCases, id: \.rawValue) { mode in
                            Text(mode.rawValue).tag(mode.rawValue)
                        }
                    }
                    .labelsHidden()
                }

                HStack {
                    Text("Терминал:")
                        .frame(width: 90, alignment: .trailing)
                    Picker("", selection: $preferredTerminal) {
                        Text("Terminal").tag("Terminal")
                        Text("iTerm2").tag("iTerm2")
                        Text("Warp").tag("Warp")
                        Text("Ghostty").tag("Ghostty")
                    }
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Запускать при входе в macOS (Launch at Login)", isOn: $launchAtLogin)
                    Toggle("Глобальный хоткей ⌘⇧Space (показ/скрытие Touch Bar)", isOn: $globalHotKeyEnabled)
                    Toggle("SFW-режим мемов (без мата)", isOn: $memeSFW)
                    Toggle("Ducking музыки при активном микрофоне", isOn: $voiceDuckingEnabled)
                }
                .padding(.leading, 96)
                .padding(.top, 2)
            }
            .padding(.top, 4)
        }
    }

    private var rtaTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("RTA ед.:")
                        .frame(width: 80, alignment: .trailing)
                    Picker("", selection: $rtaUnitRaw) {
                        ForEach(RTAUnit.allCases, id: \.rawValue) { unit in
                            Text(unit.title).tag(unit.rawValue)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: rtaUnitRaw) { newVal in
                        let unit = RTAUnit(rawValue: newVal) ?? .dbfs
                        if !unit.availableScales.contains(where: { $0.id == rtaScaleId }) {
                            rtaScaleId = unit.availableScales[0].id
                        }
                    }
                }

                HStack {
                    Text("Шкала:")
                        .frame(width: 80, alignment: .trailing)
                    Picker("", selection: $rtaScaleId) {
                        ForEach(selectedRTAUnit.availableScales) { scale in
                            Text(scale.title).tag(scale.id)
                        }
                    }
                    .labelsHidden()
                    .onAppear {
                        if !selectedRTAUnit.availableScales.contains(where: { $0.id == rtaScaleId }) {
                            rtaScaleId = selectedRTAUnit.availableScales[0].id
                        }
                    }
                }

                HStack {
                    Text("Зашкал:")
                        .frame(width: 80, alignment: .trailing)
                    Picker("", selection: $rtaClipOffsetDb) {
                        Text("-1 dB (EBU R128 True Peak)").tag(-1.0)
                        Text("-3 dB").tag(-3.0)
                        Text("-6 dB").tag(-6.0)
                        Text("-9 dB").tag(-9.0)
                        Text("-12 dB").tag(-12.0)
                    }
                    .labelsHidden()
                }

                Toggle("Peak Hold (засечки максимумов на 28 полосах RTA)", isOn: $rtaPeakHold)
                    .padding(.leading, 86)

                Divider().padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Генератор сигналов")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        Button(sigGen.isRunning ? "⏹ Стоп" : "▶ Включить") {
                            sigGen.toggle()
                        }
                    }

                    HStack {
                        Text("Сигнал:")
                            .frame(width: 80, alignment: .trailing)
                        Picker("", selection: $sigGen.waveform) {
                            ForEach(SignalWaveform.allCases) { wf in
                                Text(wf.rawValue).tag(wf)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    if sigGen.waveform == .sine {
                        HStack {
                            Text("Частота:")
                                .frame(width: 80, alignment: .trailing)
                            Slider(value: $sigGen.frequencyHz, in: 20...16000)
                            Text("\(Int(sigGen.frequencyHz)) Гц")
                                .font(.system(size: 11, design: .monospaced))
                                .frame(width: 62, alignment: .trailing)
                        }
                        HStack(spacing: 4) {
                            Spacer().frame(width: 86)
                            ForEach([60.0, 100.0, 440.0, 1000.0, 4000.0, 10000.0], id: \.self) { hz in
                                Button(hz >= 1000 ? "\(Int(hz/1000))k" : "\(Int(hz))") {
                                    sigGen.frequencyHz = hz
                                }
                                .font(.system(size: 10, design: .monospaced))
                            }
                        }
                    }

                    HStack {
                        Text("Уровень:")
                            .frame(width: 80, alignment: .trailing)
                        Picker("", selection: $sigGen.levelDbFS) {
                            Text("0 dBFS").tag(0.0)
                            Text("-3 dBFS").tag(-3.0)
                            Text("-6 dBFS").tag(-6.0)
                            Text("-9 dBFS").tag(-9.0)
                            Text("-18 dBFS").tag(-18.0)
                            Text("-24 dBFS").tag(-24.0)
                            Text("-36 dBFS").tag(-36.0)
                        }
                        .labelsHidden()
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    private var weatherTab: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack {
                Text("Город:")
                    .frame(width: 70, alignment: .trailing)
                TextField("Авто по IP (или Minsk, Moscow)", text: $city)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Text("Курс 1:")
                    .frame(width: 70, alignment: .trailing)
                Picker("", selection: $pair1First) {
                    ForEach(WeatherFinanceService.supportedCurrencies, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                Text("в 1").foregroundColor(.secondary)
                Picker("", selection: $pair1Second) {
                    ForEach(WeatherFinanceService.supportedCurrencies, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
            }

            HStack {
                Text("Курс 2:")
                    .frame(width: 70, alignment: .trailing)
                Picker("", selection: $pair2First) {
                    ForEach(WeatherFinanceService.optionalCurrencies, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                Text("в 1").foregroundColor(.secondary)
                Picker("", selection: $pair2Second) {
                    ForEach(WeatherFinanceService.optionalCurrencies, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
            }
        }
    }

    private var modulesTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Выбери модули, которые будут видны в меню тачбара:")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(PulseMode.allCases) { mode in
                    let isOn = Binding<Bool>(
                        get: { enabledModes.contains(mode.rawValue) },
                        set: { newVal in
                            if newVal {
                                enabledModes.insert(mode.rawValue)
                            } else if enabledModes.count > 1 {
                                enabledModes.remove(mode.rawValue)
                            }
                        }
                    )
                    Toggle(isOn: isOn) {
                        HStack(spacing: 4) {
                            Image(systemName: mode.icon)
                                .font(.system(size: 11))
                            Text(mode.rawValue)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }
            .padding(.top, 4)

            Divider().padding(.vertical, 6)

            HStack {
                Text("Кастомные шорткаты APP:")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Button("Открыть app_actions.json") {
                    let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/pulsebar", isDirectory: true)
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let file = dir.appendingPathComponent("app_actions.json")
                    if !FileManager.default.fileExists(atPath: file.path) {
                        try? "[]\n".data(using: .utf8)?.write(to: file)
                    }
                    NSWorkspace.shared.open(file)
                }
            }
        }
    }

    private var serversTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Серверы и сайты для вкладки SRV:")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Button("+ Добавить") {
                    serverRows.append(EditableServerRow(name: "Server", host: "1.1.1.1", port: "443", sshUser: ""))
                }
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach($serverRows) { $row in
                        HStack(spacing: 6) {
                            TextField("Имя", text: $row.name)
                                .frame(width: 80)
                            TextField("Хост / IP", text: $row.host)
                                .frame(width: 130)
                            TextField("Порт", text: $row.port)
                                .frame(width: 50)
                            TextField("SSH user", text: $row.sshUser)
                                .frame(width: 80)
                            Button(action: {
                                serverRows.removeAll { $0.id == row.id }
                            }) {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.plain)
                        }
                        .textFieldStyle(.roundedBorder)
                    }
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let touchBarController = PulseTouchBarController()
    private var toggleMenuItem: NSMenuItem!
    private var settingsWindow: NSWindow?
    private var previousAppBeforeSettings: NSRunningApplication?
    private var settingsCloseObserver: NSObjectProtocol?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let saved = touchBarController.currentWeatherFinanceSettings()
        if let preset = PulseFontPreset(rawValue: saved.fontPreset) {
            PulseFontManager.shared.currentPreset = preset
        }
        PulseThemeManager.shared.apply(themeRaw: saved.themePreset, enabledList: saved.enabledModes)
        if let fb = PulseFeedbackMode(rawValue: saved.feedbackMode) {
            PulseFeedbackService.shared.mode = fb
        }
        touchBarController.updateWeatherFinanceSettings(saved)
        applyGlobalHotKey(enabled: saved.globalHotKeyEnabled)
        setupMenuBar()
        touchBarController.start()
        updateToggleTitle()
    }

    func applicationWillTerminate(_ notification: Notification) {
        unregisterGlobalHotKey()
        touchBarController.stop()
    }

    private func applyGlobalHotKey(enabled: Bool) {
        unregisterGlobalHotKey()
        guard enabled else { return }

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData = userData else { return noErr }
                let appDelegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    appDelegate.toggleTouchBar()
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &hotKeyHandler
        )

        let hotKeyID = EventHotKeyID(signature: OSType(0x5042484B), id: 1) // 'PBHK'
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(cmdKey | shiftKey), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    private func unregisterGlobalHotKey() {
        if let hk = hotKeyRef {
            UnregisterEventHotKey(hk)
            hotKeyRef = nil
        }
        if let handler = hotKeyHandler {
            RemoveEventHandler(handler)
            hotKeyHandler = nil
        }
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                // Non-fatal if app is launched outside /Applications
            }
        }
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "PulseBar")
            image?.isTemplate = true
            button.image = image
        }

        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "PulseBar v1.0", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        menu.addItem(.separator())

        toggleMenuItem = NSMenuItem(title: "Скрыть с Touch Bar", action: #selector(toggleTouchBar), keyEquivalent: "t")
        toggleMenuItem.target = self
        menu.addItem(toggleMenuItem)

        let refreshItem = NSMenuItem(title: "Перезапустить полоску", action: #selector(restartTouchBar), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let settingsItem = NSMenuItem(title: "Настройки (темы, шрифт, модули, серверы)…", action: #selector(openSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let saverItem = NSMenuItem(title: "Включить скринсейвер сейчас", action: #selector(triggerScreensaver), keyEquivalent: "s")
        saverItem.target = self
        menu.addItem(saverItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Выйти", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func toggleTouchBar() {
        touchBarController.toggle()
        updateToggleTitle()
    }

    @objc private func restartTouchBar() {
        touchBarController.stop()
        touchBarController.start()
        updateToggleTitle()
    }

    @objc private func triggerScreensaver() {
        touchBarController.triggerScreensaverNow()
    }

    @objc private func openSettingsWindow() {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousAppBeforeSettings = front
        }

        let current = touchBarController.currentWeatherFinanceSettings()
        let currentServers = touchBarController.currentServerEntries()
        let initialModes = current.enabledModes.isEmpty
            ? Set(PulseMode.allCases.map { $0.rawValue })
            : Set(current.enabledModes)

        if let existing = settingsWindow {
            existing.close()
        }
        if let obs = settingsCloseObserver {
            NotificationCenter.default.removeObserver(obs)
            settingsCloseObserver = nil
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 450),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Настройки PulseBar"
        win.isReleasedWhenClosed = false
        win.touchBar = nil
        win.center()

        settingsCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: win,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            let prev = self.previousAppBeforeSettings
            self.previousAppBeforeSettings = nil
            DispatchQueue.main.async {
                NSApp.hide(nil)
                prev?.activate(options: [.activateIgnoringOtherApps])
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.touchBarController.dismissModal()
                self.touchBarController.presentModal()
            }
        }

        let rows = currentServers.map {
            EditableServerRow(name: $0.name, host: $0.host, port: "\($0.port)", sshUser: $0.sshUser ?? "")
        }

        let ud = UserDefaults.standard
        let initRtaUnit = ud.object(forKey: "pulsebar.rta.unit") as? Int ?? RTAUnit.dbfs.rawValue
        let initRtaScale = ud.string(forKey: "pulsebar.rta.scaleId") ?? ""
        let initRtaClip = ud.object(forKey: "pulsebar.rta.clipDb") as? Double ?? -6.0

        let view = SettingsWindowView(
            city: current.weatherCity,
            pair1First: current.pair1First,
            pair1Second: current.pair1Second,
            pair2First: current.pair2First,
            pair2Second: current.pair2Second,
            fontPreset: current.fontPreset,
            themePreset: current.themePreset,
            screensaverEffect: current.screensaverEffect,
            feedbackMode: current.feedbackMode,
            launchAtLogin: current.launchAtLogin,
            idleSaverTimeout: current.idleSaverTimeout,
            rtaPeakHold: current.rtaPeakHold,
            preferredTerminal: current.preferredTerminal,
            memeSFW: current.memeSFW,
            globalHotKeyEnabled: current.globalHotKeyEnabled,
            voiceDuckingEnabled: current.voiceDuckingEnabled,
            rtaUnitRaw: initRtaUnit,
            rtaScaleId: initRtaScale,
            rtaClipOffsetDb: initRtaClip,
            enabledModes: initialModes,
            serverRows: rows,
            onSave: { [weak self, weak win] updated, updatedServers, rtaUnit, rtaScale, rtaClip in
                ud.set(rtaUnit, forKey: "pulsebar.rta.unit")
                ud.set(rtaScale, forKey: "pulsebar.rta.scaleId")
                ud.set(rtaClip, forKey: "pulsebar.rta.clipDb")
                if let preset = PulseFontPreset(rawValue: updated.fontPreset) {
                    PulseFontManager.shared.currentPreset = preset
                }
                PulseThemeManager.shared.apply(themeRaw: updated.themePreset, enabledList: updated.enabledModes)
                if let fb = PulseFeedbackMode(rawValue: updated.feedbackMode) {
                    PulseFeedbackService.shared.mode = fb
                }
                self?.applyLaunchAtLogin(updated.launchAtLogin)
                self?.applyGlobalHotKey(enabled: updated.globalHotKeyEnabled)
                self?.touchBarController.updateWeatherFinanceSettings(updated)
                self?.touchBarController.updateServerEntries(updatedServers)
                win?.close()
            },
            onCancel: { [weak win] in
                win?.close()
            }
        )
        win.contentView = NSHostingView(rootView: view)
        settingsWindow = win

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func updateToggleTitle() {
        toggleMenuItem.title = touchBarController.isPresented
            ? "Скрыть с Touch Bar"
            : "Показать на Touch Bar"
    }
}
