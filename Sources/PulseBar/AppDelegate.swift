import AppKit
import SwiftUI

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
    @AppStorage("pulsebar.rta.unit") private var rtaUnitRaw: Int = RTAUnit.dbfs.rawValue
    @AppStorage("pulsebar.rta.scaleId") private var rtaScaleId: String = ""
    @AppStorage("pulsebar.rta.clipDb") private var rtaClipOffsetDb: Double = -6.0

    private var selectedRTAUnit: RTAUnit {
        RTAUnit(rawValue: rtaUnitRaw) ?? .dbfs
    }
    @State var enabledModes: Set<String>
    @State var serverRows: [EditableServerRow]

    var onSave: (PulseBarSettings, [ServerConfigEntry]) -> Void
    var onCancel: () -> Void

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
                Spacer()
                Button("Отмена", action: onCancel)
                Button("Сохранить") {
                    let settings = PulseBarSettings(
                        weatherCity: city,
                        pair1First: pair1First,
                        pair1Second: pair1Second,
                        pair2First: pair2First,
                        pair2Second: pair2Second,
                        fontPreset: fontPreset,
                        themePreset: themePreset,
                        screensaverEffect: screensaverEffect,
                        feedbackMode: feedbackMode,
                        enabledModes: Array(enabledModes)
                    )
                    let servers = serverRows.compactMap { row -> ServerConfigEntry? in
                        let name = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let host = row.host.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty, !host.isEmpty else { return nil }
                        let port = UInt16(row.port.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 443
                        let ssh = row.sshUser.trimmingCharacters(in: .whitespacesAndNewlines)
                        return ServerConfigEntry(name: name, host: host, port: port, sshUser: ssh.isEmpty ? nil : ssh)
                    }
                    onSave(settings, servers)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 480, height: 340)
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Шрифт:")
                    .frame(width: 70, alignment: .trailing)
                Picker("", selection: $fontPreset) {
                    ForEach(PulseFontPreset.allCases, id: \.rawValue) { preset in
                        Text(preset.rawValue).tag(preset.rawValue)
                    }
                }
                .labelsHidden()
            }

            HStack {
                Text("Тема:")
                    .frame(width: 70, alignment: .trailing)
                Picker("", selection: $themePreset) {
                    ForEach(PulseThemePreset.allCases, id: \.rawValue) { theme in
                        Text(theme.rawValue).tag(theme.rawValue)
                    }
                }
                .labelsHidden()
            }

            HStack {
                Text("Заставка:")
                    .frame(width: 70, alignment: .trailing)
                Picker("", selection: $screensaverEffect) {
                    ForEach(ScreensaverEffect.allCases, id: \.rawValue) { eff in
                        Text(eff.rawValue).tag(eff.rawValue)
                    }
                }
                .labelsHidden()
            }

            HStack {
                Text("Отклик:")
                    .frame(width: 70, alignment: .trailing)
                Picker("", selection: $feedbackMode) {
                    ForEach(PulseFeedbackMode.allCases, id: \.rawValue) { mode in
                        Text(mode.rawValue).tag(mode.rawValue)
                    }
                }
                .labelsHidden()
            }
        }
        .padding(.top, 4)
    }

    private var rtaTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("RTA ед.:")
                    .frame(width: 70, alignment: .trailing)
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
                    .frame(width: 70, alignment: .trailing)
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
                    .frame(width: 70, alignment: .trailing)
                Picker("", selection: $rtaClipOffsetDb) {
                    Text("-1 dB (EBU R128 True Peak)").tag(-1.0)
                    Text("-3 dB").tag(-3.0)
                    Text("-6 dB").tag(-6.0)
                    Text("-9 dB").tag(-9.0)
                    Text("-12 dB").tag(-12.0)
                }
                .labelsHidden()
            }

            Text("Стандарты вещания РБ / EBU: EBU R128 (-23 LUFS, -1 dBTP), EBU R68 (+18 dBu = 0 dBFS), DIN 45406 (+15 dBu = 0 dBFS).")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.leading, 76)
        }
        .padding(.top, 4)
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
        setupMenuBar()
        touchBarController.start()
        updateToggleTitle()
    }

    func applicationWillTerminate(_ notification: Notification) {
        touchBarController.stop()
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

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Настройки PulseBar"
        win.isReleasedWhenClosed = false
        win.touchBar = nil
        win.center()

        NotificationCenter.default.addObserver(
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
            enabledModes: initialModes,
            serverRows: rows,
            onSave: { [weak self, weak win] updated, updatedServers in
                if let preset = PulseFontPreset(rawValue: updated.fontPreset) {
                    PulseFontManager.shared.currentPreset = preset
                }
                PulseThemeManager.shared.apply(themeRaw: updated.themePreset, enabledList: updated.enabledModes)
                if let fb = PulseFeedbackMode(rawValue: updated.feedbackMode) {
                    PulseFeedbackService.shared.mode = fb
                }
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
