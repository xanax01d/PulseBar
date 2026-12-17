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
    var morphRules: [AppMorphRule]?
    var moduleOrder: [String]?
}

struct EditableServerRow: Identifiable {
    let id = UUID()
    var name: String
    var host: String
    var port: String
    var sshUser: String
}

struct EditableModuleRow: Identifiable, Equatable {
    let id: String // PulseMode.rawValue
    var isEnabled: Bool
}

struct EditableAppActionRow: Identifiable {
    let id = UUID()
    var actionId: String
    var title: String
    var icon: String
    var tint: String
    var isCommand: Bool
    var key: String
    var cmd: Bool
    var shift: Bool
    var opt: Bool
    var ctrl: Bool
    var commandText: String
}

struct EditableAppProfileRow: Identifiable {
    let id = UUID()
    var match: String
    var appLabel: String
    var accentName: String
    var actions: [EditableAppActionRow]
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
    @State var keySparkEnabled: Bool
    @State var dayNightPetEnabled: Bool
    @State var autoPauseOnCallEnabled: Bool
    @State var safeVolumeGuardEnabled: Bool
    @State var rtaUnitRaw: Int
    @State var rtaScaleId: String
    @State var rtaClipOffsetDb: Double
    @ObservedObject var sigGen: SignalGeneratorService

    @State var moduleRows: [EditableModuleRow]
    @State var serverRows: [EditableServerRow]
    @State var appProfiles: [EditableAppProfileRow]
    @State var morphRules: [AppMorphRule]
    @State var gitRoots: [String]
    @State var hiddenMemes: Set<Int>
    @State var favoriteMemes: Set<Int>

    private var selectedRTAUnit: RTAUnit {
        RTAUnit(rawValue: rtaUnitRaw) ?? .dbfs
    }

    var onSave: (PulseBarSettings, [ServerConfigEntry], Int, String, Double, [EditableAppProfileRow], [AppMorphRule], [String], Set<Int>, Set<Int>, [String]) -> Void
    var onCancel: () -> Void
    var onImportBackup: ((ExportedPulseBarBackup) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $selectedTab) {
                Text("Общее").tag(0)
                Text("RTA").tag(1)
                Text("Погода").tag(2)
                Text("Модули").tag(3)
                Text("APP / AUTO").tag(4)
                Text("GIT / Мемы").tag(5)
                Text("Серверы").tag(6)
            }
            .pickerStyle(.segmented)

            Group {
                switch selectedTab {
                case 0: generalTab
                case 1: rtaTab
                case 2: weatherTab
                case 3: modulesTab
                case 4: appAndAutoTab
                case 5: gitAndMemesTab
                default: serversTab
                }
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
                    let fullOrder = moduleRows.map { $0.id }
                    onSave(settings, servers, rtaUnitRaw, rtaScaleId, rtaClipOffsetDb, appProfiles, morphRules, gitRoots, hiddenMemes, favoriteMemes, fullOrder)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 640, height: 520)
        .onDisappear {
            sigGen.stop()
        }
    }

    private func currentSettingsSnapshot() -> PulseBarSettings {
        let orderedEnabled = moduleRows.filter { $0.isEnabled }.map { $0.id }
        let safeEnabled = orderedEnabled.isEmpty ? [PulseMode.hud.rawValue] : orderedEnabled
        return PulseBarSettings(
            weatherCity: city,
            pair1First: pair1First,
            pair1Second: pair1Second,
            pair2First: pair2First,
            pair2Second: pair2Second,
            fontPreset: fontPreset,
            themePreset: themePreset,
            screensaverEffect: screensaverEffect,
            feedbackMode: feedbackMode,
            enabledModes: safeEnabled,
            launchAtLogin: launchAtLogin,
            idleSaverTimeout: idleSaverTimeout,
            rtaPeakHold: rtaPeakHold,
            preferredTerminal: preferredTerminal,
            memeSFW: memeSFW,
            globalHotKeyEnabled: globalHotKeyEnabled,
            voiceDuckingEnabled: voiceDuckingEnabled,
            keySparkEnabled: keySparkEnabled,
            dayNightPetEnabled: dayNightPetEnabled,
            autoPauseOnCallEnabled: autoPauseOnCallEnabled,
            safeVolumeGuardEnabled: safeVolumeGuardEnabled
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
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let backup = ExportedPulseBarBackup(
            settings: currentSettingsSnapshot(),
            servers: currentServerEntries(),
            rtaUnitRaw: rtaUnitRaw,
            rtaScaleId: rtaScaleId,
            rtaClipOffsetDb: rtaClipOffsetDb,
            morphRules: morphRules,
            moduleOrder: moduleRows.map { $0.id }
        )
        do {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try enc.encode(backup)
            try data.write(to: url)
        } catch {
            Self.presentAlert(title: "Ошибка экспорта JSON", message: error.localizedDescription)
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            let backup = try JSONDecoder().decode(ExportedPulseBarBackup.self, from: data)

            city = backup.settings.weatherCity
            pair1First = backup.settings.pair1First
            pair1Second = backup.settings.pair1Second
            pair2First = backup.settings.pair2First
            pair2Second = backup.settings.pair2Second
            fontPreset = backup.settings.fontPreset
            themePreset = backup.settings.themePreset
            screensaverEffect = backup.settings.screensaverEffect
            feedbackMode = backup.settings.feedbackMode
            launchAtLogin = backup.settings.launchAtLogin
            idleSaverTimeout = backup.settings.idleSaverTimeout
            rtaPeakHold = backup.settings.rtaPeakHold
            preferredTerminal = backup.settings.preferredTerminal
            memeSFW = backup.settings.memeSFW
            globalHotKeyEnabled = backup.settings.globalHotKeyEnabled
            voiceDuckingEnabled = backup.settings.voiceDuckingEnabled
            keySparkEnabled = backup.settings.keySparkEnabled
            dayNightPetEnabled = backup.settings.dayNightPetEnabled
            autoPauseOnCallEnabled = backup.settings.autoPauseOnCallEnabled
            safeVolumeGuardEnabled = backup.settings.safeVolumeGuardEnabled

            let importedEnabled = backup.settings.enabledModes.isEmpty
                ? PulseMode.allCases.map { $0.rawValue }
                : backup.settings.enabledModes
            let orderSource = backup.moduleOrder ?? importedEnabled
            moduleRows = Self.buildModuleRows(order: orderSource, enabledList: importedEnabled)

            let unit = RTAUnit(rawValue: backup.rtaUnitRaw) ?? .dbfs
            rtaUnitRaw = unit.rawValue
            rtaScaleId = unit.resolveScale(id: backup.rtaScaleId).id
            rtaClipOffsetDb = backup.rtaClipOffsetDb
            serverRows = backup.servers.map {
                EditableServerRow(name: $0.name, host: $0.host, port: "\($0.port)", sshUser: $0.sshUser ?? "")
            }
            if let rules = backup.morphRules {
                morphRules = rules
            }
            onImportBackup?(backup)
        } catch {
            Self.presentAlert(title: "Ошибка импорта JSON", message: error.localizedDescription)
        }
    }

    static func buildModuleRows(order: [String], enabledList: [String]) -> [EditableModuleRow] {
        let validIds = Set(PulseMode.allCases.map { $0.rawValue })
        let enabledSet = enabledList.isEmpty ? validIds : Set(enabledList)
        var seen = Set<String>()
        var rows: [EditableModuleRow] = []

        for id in order where validIds.contains(id) && !seen.contains(id) {
            seen.insert(id)
            rows.append(EditableModuleRow(id: id, isEnabled: enabledSet.contains(id)))
        }
        for mode in PulseMode.allCases where !seen.contains(mode.rawValue) {
            seen.insert(mode.rawValue)
            rows.append(EditableModuleRow(id: mode.rawValue, isEnabled: enabledSet.contains(mode.rawValue)))
        }
        return rows
    }

    private static func presentAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    // MARK: - Tabs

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

                Divider().padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Запускать при входе в macOS (Launch at Login)", isOn: $launchAtLogin)
                    Toggle("Глобальный хоткей ⌘⇧Space (показ/скрытие Touch Bar)", isOn: $globalHotKeyEnabled)
                    Toggle("SFW-режим мемов (без мата)", isOn: $memeSFW)
                    Toggle("Ducking музыки при активном микрофоне", isOn: $voiceDuckingEnabled)
                    Toggle("Key Spark (искры при наборе текста)", isOn: $keySparkEnabled)
                    Toggle("Day/Night Pet (смена фона питомца по времени суток)", isOn: $dayNightPetEnabled)
                    Toggle("Auto-Pause on Call (пауза музыки при звонке)", isOn: $autoPauseOnCallEnabled)
                    Toggle("Safe Volume Guard (защита от резких скачков громкости)", isOn: $safeVolumeGuardEnabled)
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
            Spacer()
        }
        .padding(.top, 6)
    }

    private var modulesTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Порядок и видимость модулей Touch Bar:")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Button("Сбросить порядок") {
                    moduleRows = PulseMode.allCases.map { EditableModuleRow(id: $0.rawValue, isEnabled: true) }
                }
                .font(.system(size: 11))
            }

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(moduleRows.enumerated()), id: \.element.id) { index, row in
                        let mode = PulseMode(rawValue: row.id)
                        HStack(spacing: 8) {
                            Toggle("", isOn: Binding(
                                get: { row.isEnabled },
                                set: { newVal in
                                    let enabledCount = moduleRows.filter { $0.isEnabled }.count
                                    if !newVal && enabledCount <= 1 { return }
                                    moduleRows[index].isEnabled = newVal
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)

                            Image(systemName: mode?.icon ?? "square")
                                .font(.system(size: 11))
                                .frame(width: 16)
                                .foregroundColor(mode?.accent ?? .secondary)

                            Text(row.id)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .frame(width: 48, alignment: .leading)

                            Spacer()

                            Button(action: {
                                guard index > 0 else { return }
                                moduleRows.swapAt(index, index - 1)
                            }) {
                                Image(systemName: "chevron.up")
                            }
                            .disabled(index == 0)

                            Button(action: {
                                guard index < moduleRows.count - 1 else { return }
                                moduleRows.swapAt(index, index + 1)
                            }) {
                                Image(systemName: "chevron.down")
                            }
                            .disabled(index == moduleRows.count - 1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.05))
                        .cornerRadius(6)
                    }
                }
            }
        }
    }

    private var appAndAutoTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Custom AUTO-Morph Rules Editor
                HStack {
                    Text("Правила AUTO-Morph (приложение → модуль):")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Button("+ Правило") {
                        morphRules.append(AppMorphRule(match: "", modeRaw: PulseMode.apps.rawValue))
                    }
                }

                if morphRules.isEmpty {
                    Text("Нет кастомных правил — работают встроенные.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                } else {
                    VStack(spacing: 6) {
                        ForEach($morphRules) { $rule in
                            HStack(spacing: 6) {
                                TextField("Bundle ID или имя (напр. figma)", text: $rule.match)
                                    .textFieldStyle(.roundedBorder)
                                Picker("", selection: $rule.modeRaw) {
                                    ForEach(PulseMode.allCases) { m in
                                        Text(m.rawValue).tag(m.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 90)
                                Button(action: {
                                    morphRules.removeAll { $0.id == rule.id }
                                }) {
                                    Image(systemName: "trash").foregroundColor(.red)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Divider().padding(.vertical, 4)

                // Visual APP Shortcut Editor
                HStack {
                    Text("Кастомные шорткаты APP (app_actions.json):")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Button("+ Профиль") {
                        appProfiles.append(EditableAppProfileRow(
                            match: "xcode",
                            appLabel: "XCODE",
                            accentName: "cyan",
                            actions: [
                                EditableAppActionRow(
                                    actionId: UUID().uuidString.prefix(6).lowercased(),
                                    title: "Build",
                                    icon: "hammer.fill",
                                    tint: "orange",
                                    isCommand: false,
                                    key: "b",
                                    cmd: true,
                                    shift: false,
                                    opt: false,
                                    ctrl: false,
                                    commandText: ""
                                )
                            ]
                        ))
                    }
                }

                ForEach($appProfiles) { $profile in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            TextField("Match (напр. safari)", text: $profile.match)
                                .textFieldStyle(.roundedBorder)
                            TextField("Метка", text: $profile.appLabel)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 90)
                            Picker("", selection: $profile.accentName) {
                                ForEach(["cyan", "green", "orange", "pink", "yellow", "purple", "red"], id: \.self) {
                                    Text($0).tag($0)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 85)
                            Button("+ Кнопка") {
                                profile.actions.append(EditableAppActionRow(
                                    actionId: String(UUID().uuidString.prefix(6)).lowercased(),
                                    title: "Action",
                                    icon: "bolt.fill",
                                    tint: "cyan",
                                    isCommand: false,
                                    key: "k",
                                    cmd: true,
                                    shift: false,
                                    opt: false,
                                    ctrl: false,
                                    commandText: ""
                                ))
                            }
                            Button(action: {
                                appProfiles.removeAll { $0.id == profile.id }
                            }) {
                                Image(systemName: "trash").foregroundColor(.red)
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach($profile.actions) { $act in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    TextField("Название", text: $act.title)
                                        .frame(width: 80)
                                    TextField("SF Symbol", text: $act.icon)
                                        .frame(width: 110)
                                    Picker("", selection: $act.tint) {
                                        ForEach(["cyan", "green", "orange", "pink", "yellow", "purple", "red"], id: \.self) {
                                            Text($0).tag($0)
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(width: 75)
                                    Toggle("Команда", isOn: $act.isCommand)
                                        .toggleStyle(.checkbox)
                                    Spacer()
                                    Button(action: {
                                        profile.actions.removeAll { $0.id == act.id }
                                    }) {
                                        Image(systemName: "minus.circle").foregroundColor(.red)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .textFieldStyle(.roundedBorder)

                                if act.isCommand {
                                    TextField("Текст команды (напр. git status\\n)", text: $act.commandText)
                                        .textFieldStyle(.roundedBorder)
                                } else {
                                    HStack(spacing: 8) {
                                        TextField("Клавиша (напр. b, space)", text: $act.key)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 140)
                                        Toggle("⌘", isOn: $act.cmd).toggleStyle(.checkbox)
                                        Toggle("⇧", isOn: $act.shift).toggleStyle(.checkbox)
                                        Toggle("⌥", isOn: $act.opt).toggleStyle(.checkbox)
                                        Toggle("⌃", isOn: $act.ctrl).toggleStyle(.checkbox)
                                    }
                                }
                            }
                            .padding(6)
                            .background(Color.primary.opacity(0.04))
                            .cornerRadius(6)
                        }
                    }
                    .padding(8)
                    .background(Color.primary.opacity(0.05))
                    .cornerRadius(8)
                }
            }
        }
    }

    private var gitAndMemesTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Папки сканирования Git (git_roots.json):")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Button("+ Выбрать папку…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.allowsMultipleSelection = true
                        if panel.runModal() == .OK {
                            for url in panel.urls {
                                let path = url.path
                                if !gitRoots.contains(path) {
                                    gitRoots.append(path)
                                }
                            }
                        }
                    }
                }

                if gitRoots.isEmpty {
                    Text("Используются стандартные папки (~/Documents/projects, ~/Projects, ~/Developer, ~/Documents).")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                } else {
                    VStack(spacing: 4) {
                        ForEach(gitRoots, id: \.self) { root in
                            HStack {
                                Image(systemName: "folder.fill")
                                    .foregroundColor(.orange)
                                Text(root)
                                    .font(.system(size: 11, design: .monospaced))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button(action: {
                                    gitRoots.removeAll { $0 == root }
                                }) {
                                    Image(systemName: "trash").foregroundColor(.red)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.05))
                            .cornerRadius(6)
                        }
                    }
                }

                Divider().padding(.vertical, 4)

                HStack {
                    Text("Мемы (скрыть / избранное):")
                        .font(.system(size: 12, weight: .bold))
                    Spacer()
                    Button("Сбросить скрытые") {
                        hiddenMemes.removeAll()
                    }
                    .font(.system(size: 11))
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(1...60, id: \.self) { idx in
                        let isHidden = hiddenMemes.contains(idx)
                        let isFav = favoriteMemes.contains(idx)
                        HStack(spacing: 6) {
                            Text("#\(idx)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .frame(width: 32, alignment: .leading)
                            Spacer()
                            Button(action: {
                                if isFav { favoriteMemes.remove(idx) } else { favoriteMemes.insert(idx) }
                            }) {
                                Image(systemName: isFav ? "star.fill" : "star")
                                    .foregroundColor(isFav ? .yellow : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Избранный мем")

                            Button(action: {
                                if isHidden { hiddenMemes.remove(idx) } else { hiddenMemes.insert(idx) }
                            }) {
                                Image(systemName: isHidden ? "eye.slash.fill" : "eye")
                                    .foregroundColor(isHidden ? .red : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Скрыть мем")
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(isHidden ? 0.02 : 0.06))
                        .cornerRadius(6)
                    }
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
                                .frame(width: 90)
                            TextField("Хост / IP", text: $row.host)
                                .frame(width: 180)
                            TextField("Порт", text: $row.port)
                                .frame(width: 55)
                            TextField("SSH user", text: $row.sshUser)
                                .frame(width: 95)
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

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let touchBarController = PulseTouchBarController()
    private var toggleMenuItem: NSMenuItem!
    private var settingsWindow: NSWindow?
    private var previousAppBeforeSettings: NSRunningApplication?
    private var shouldRestoreTouchBarOnSettingsClose: Bool = false
    private let signalGenerator = SignalGeneratorService()
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandler: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        var saved = touchBarController.currentWeatherFinanceSettings()

        // Reconcile Launch at Login state (SMAppService + LaunchAgent fallback)
        if #available(macOS 13.0, *) {
            let smEnabled = (SMAppService.mainApp.status == .enabled)
            let agentEnabled = FileManager.default.fileExists(atPath: launchAgentPlistURL.path)
            let osEnabled = smEnabled || agentEnabled
            if saved.launchAtLogin && !osEnabled {
                applyLaunchAtLogin(true, silent: true)
            } else if !saved.launchAtLogin && osEnabled {
                saved.launchAtLogin = true
                touchBarController.updateWeatherFinanceSettings(saved)
            }
        }

        // Initialize rtaScaleId properly on launch instead of ""
        let ud = UserDefaults.standard
        let initUnitRaw = ud.object(forKey: "pulsebar.rta.unit") as? Int ?? RTAUnit.dbfs.rawValue
        let initUnit = RTAUnit(rawValue: initUnitRaw) ?? .dbfs
        let storedScale = ud.string(forKey: "pulsebar.rta.scaleId") ?? ""
        let resolvedScale = initUnit.resolveScale(id: storedScale).id
        if storedScale != resolvedScale {
            ud.set(resolvedScale, forKey: "pulsebar.rta.scaleId")
        }

        syncGlobalFeatureFlags(from: saved)

        if let preset = PulseFontPreset(rawValue: saved.fontPreset) {
            PulseFontManager.shared.currentPreset = preset
        }
        PulseThemeManager.shared.apply(themeRaw: saved.themePreset, enabledList: saved.enabledModes)
        if let fb = PulseFeedbackMode(rawValue: saved.feedbackMode) {
            PulseFeedbackService.shared.mode = fb
        }
        touchBarController.updateWeatherFinanceSettings(saved)
        applyGlobalHotKey(enabled: saved.globalHotKeyEnabled, showAlertOnError: false)
        setupMenuBar()
        touchBarController.start()
        updateToggleTitle()
    }

    func applicationWillTerminate(_ notification: Notification) {
        signalGenerator.stop()
        unregisterGlobalHotKey()
        touchBarController.stop()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? NSWindow, closed === settingsWindow else { return }
        signalGenerator.stop()
        settingsWindow = nil
        closed.contentView = nil

        let prev = previousAppBeforeSettings
        previousAppBeforeSettings = nil
        let restoreBar = shouldRestoreTouchBarOnSettingsClose
        shouldRestoreTouchBarOnSettingsClose = false

        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.settingsWindow == nil else { return }
            NSApp.hide(nil)
            prev?.activate(options: [.activateIgnoringOtherApps])
        }

        if restoreBar {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self = self, self.settingsWindow == nil else { return }
                self.touchBarController.dismissModal()
                self.touchBarController.presentModal()
            }
        }
    }

    private func syncGlobalFeatureFlags(from settings: PulseBarSettings) {
        let ud = UserDefaults.standard
        ud.set(settings.keySparkEnabled, forKey: "pulsebar.keySpark")
        ud.set(settings.dayNightPetEnabled, forKey: "pulsebar.pet.autoSkin")
        ud.set(settings.autoPauseOnCallEnabled, forKey: AudioMixerService.autoPauseOnCallDefaultsKey)
        ud.set(settings.safeVolumeGuardEnabled, forKey: AudioMixerService.safeVolumeGuardDefaultsKey)
    }

    private func applyGlobalHotKey(enabled: Bool, showAlertOnError: Bool = true) {
        unregisterGlobalHotKey()
        guard enabled else { return }

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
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
        guard installStatus == noErr else {
            unregisterGlobalHotKey()
            if showAlertOnError {
                showErrorAlert(title: "Ошибка хоткея", message: "Не удалось установить обработчик (OSStatus \(installStatus)).")
            }
            return
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x5042484B), id: 1) // 'PBHK'
        let regStatus = RegisterEventHotKey(UInt32(kVK_Space), UInt32(cmdKey | shiftKey), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        if regStatus != noErr {
            unregisterGlobalHotKey()
            if showAlertOnError {
                showErrorAlert(title: "Конфликт хоткея ⌘⇧Space", message: "Не удалось зарегистрировать глобальный хоткей (OSStatus \(regStatus)).")
            }
        }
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

    private var launchAgentPlistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.pulsebar.app.plist")
    }

    private func applyLaunchAtLogin(_ enabled: Bool, silent: Bool = false) {
        if #available(macOS 13.0, *) {
            if enabled {
                if SMAppService.mainApp.status == .enabled {
                    return
                }
                do {
                    try SMAppService.mainApp.register()
                    return
                } catch {
                    // Self-signed / local builds often fail SMAppService with EPERM ("Operation not permitted");
                    // fall back cleanly to a user LaunchAgent plist.
                    do {
                        try installLaunchAgentPlist()
                        return
                    } catch let agentError {
                        if !silent {
                            showErrorAlert(
                                title: "Launch at Login",
                                message: "Не удалось обновить автозапуск: \(agentError.localizedDescription)"
                            )
                        }
                    }
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try? SMAppService.mainApp.unregister()
                }
                try? FileManager.default.removeItem(at: launchAgentPlistURL)
            }
        }
    }

    private func installLaunchAgentPlist() throws {
        let dir = launchAgentPlistURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let bundlePath = Bundle.main.bundlePath
        let plist: [String: Any] = [
            "Label": "com.pulsebar.app",
            "ProgramArguments": ["/usr/bin/open", "-a", bundlePath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: launchAgentPlistURL, options: .atomic)
    }

    private func showErrorAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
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
        shouldRestoreTouchBarOnSettingsClose = touchBarController.isPresented

        let current = touchBarController.currentWeatherFinanceSettings()
        let currentServers = touchBarController.currentServerEntries()

        if let existing = settingsWindow {
            existing.delegate = nil
            existing.close()
            settingsWindow = nil
        }
        signalGenerator.stop()

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 520),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Настройки PulseBar"
        win.isReleasedWhenClosed = false
        win.touchBar = nil
        win.delegate = self
        win.center()

        let rows = currentServers.map {
            EditableServerRow(name: $0.name, host: $0.host, port: "\($0.port)", sshUser: $0.sshUser ?? "")
        }

        let ud = UserDefaults.standard
        let initRtaUnit = ud.object(forKey: "pulsebar.rta.unit") as? Int ?? RTAUnit.dbfs.rawValue
        let resolvedUnit = RTAUnit(rawValue: initRtaUnit) ?? .dbfs
        let storedScale = ud.string(forKey: "pulsebar.rta.scaleId") ?? ""
        let initRtaScale = resolvedUnit.resolveScale(id: storedScale).id
        let initRtaClip = ud.object(forKey: "pulsebar.rta.clipDb") as? Double ?? -6.0

        let savedOrder = ud.stringArray(forKey: "pulsebar.moduleOrder") ?? current.enabledModes
        let initModuleRows = SettingsWindowView.buildModuleRows(order: savedOrder, enabledList: current.enabledModes)

        let initAppProfiles = Self.loadEditableAppProfiles()
        let initMorphRules = ContextEngine.loadCustomMorphRules()
        let initGitRoots = Self.loadGitRoots()
        let initHiddenMemes = Set(ud.array(forKey: "pulsebar.meme.hiddenIndices") as? [Int] ?? [])
        let initFavMemes = Set(ud.array(forKey: "pulsebar.meme.favoriteIndices") as? [Int] ?? [])

        let applyImportedBackup: (ExportedPulseBarBackup) -> Void = { [weak self] backup in
            guard let self = self else { return }
            let unit = RTAUnit(rawValue: backup.rtaUnitRaw) ?? .dbfs
            let scaleId = unit.resolveScale(id: backup.rtaScaleId).id
            ud.set(unit.rawValue, forKey: "pulsebar.rta.unit")
            ud.set(scaleId, forKey: "pulsebar.rta.scaleId")
            ud.set(backup.rtaClipOffsetDb, forKey: "pulsebar.rta.clipDb")

            if let order = backup.moduleOrder {
                ud.set(order, forKey: "pulsebar.moduleOrder")
            }
            if let rules = backup.morphRules {
                ContextEngine.saveCustomMorphRules(rules)
            }
            self.syncGlobalFeatureFlags(from: backup.settings)

            if let preset = PulseFontPreset(rawValue: backup.settings.fontPreset) {
                PulseFontManager.shared.currentPreset = preset
            }
            let effectiveModes = backup.settings.enabledModes.isEmpty
                ? PulseMode.allCases.map { $0.rawValue }
                : backup.settings.enabledModes
            PulseThemeManager.shared.apply(themeRaw: backup.settings.themePreset, enabledList: effectiveModes)
            if let fb = PulseFeedbackMode(rawValue: backup.settings.feedbackMode) {
                PulseFeedbackService.shared.mode = fb
            }
            self.applyLaunchAtLogin(backup.settings.launchAtLogin)
            self.applyGlobalHotKey(enabled: backup.settings.globalHotKeyEnabled)
            self.touchBarController.updateWeatherFinanceSettings(backup.settings)
            self.touchBarController.updateServerEntries(backup.servers)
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
            launchAtLogin: current.launchAtLogin,
            idleSaverTimeout: current.idleSaverTimeout,
            rtaPeakHold: current.rtaPeakHold,
            preferredTerminal: current.preferredTerminal,
            memeSFW: current.memeSFW,
            globalHotKeyEnabled: current.globalHotKeyEnabled,
            voiceDuckingEnabled: current.voiceDuckingEnabled,
            keySparkEnabled: current.keySparkEnabled,
            dayNightPetEnabled: current.dayNightPetEnabled,
            autoPauseOnCallEnabled: current.autoPauseOnCallEnabled,
            safeVolumeGuardEnabled: current.safeVolumeGuardEnabled,
            rtaUnitRaw: initRtaUnit,
            rtaScaleId: initRtaScale,
            rtaClipOffsetDb: initRtaClip,
            sigGen: signalGenerator,
            moduleRows: initModuleRows,
            serverRows: rows,
            appProfiles: initAppProfiles,
            morphRules: initMorphRules,
            gitRoots: initGitRoots,
            hiddenMemes: initHiddenMemes,
            favoriteMemes: initFavMemes,
            onSave: { [weak self, weak win] updated, updatedServers, rtaUnit, rtaScale, rtaClip, editedProfiles, editedRules, editedRoots, hidden, favs, fullOrder in
                ud.set(rtaUnit, forKey: "pulsebar.rta.unit")
                ud.set(rtaScale, forKey: "pulsebar.rta.scaleId")
                ud.set(rtaClip, forKey: "pulsebar.rta.clipDb")
                ud.set(fullOrder, forKey: "pulsebar.moduleOrder")
                ud.set(Array(hidden).sorted(), forKey: "pulsebar.meme.hiddenIndices")
                ud.set(Array(favs).sorted(), forKey: "pulsebar.meme.favoriteIndices")

                self?.syncGlobalFeatureFlags(from: updated)
                Self.saveEditableAppProfiles(editedProfiles)
                ContextEngine.saveCustomMorphRules(editedRules)
                Self.saveGitRoots(editedRoots)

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
            },
            onImportBackup: applyImportedBackup
        )
        win.contentView = NSHostingView(rootView: view)
        settingsWindow = win

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    // MARK: - UX Builders Persistence Helpers

    private static func loadEditableAppProfiles() -> [EditableAppProfileRow] {
        let profiles = AppActionsService().loadCustomProfiles()
        return profiles.map { p in
            EditableAppProfileRow(
                match: p.match,
                appLabel: p.appLabel ?? "",
                accentName: p.accentName ?? "cyan",
                actions: p.actions.map { a in
                    let mods = Set((a.modifiers ?? []).map { $0.lowercased() })
                    return EditableAppActionRow(
                        actionId: a.id,
                        title: a.title,
                        icon: a.icon,
                        tint: a.tint,
                        isCommand: (a.command?.isEmpty == false),
                        key: a.key ?? "",
                        cmd: mods.contains("cmd") || mods.contains("command"),
                        shift: mods.contains("shift"),
                        opt: mods.contains("opt") || mods.contains("option") || mods.contains("alt"),
                        ctrl: mods.contains("ctrl") || mods.contains("control"),
                        commandText: a.command ?? ""
                    )
                }
            )
        }
    }

    private static func saveEditableAppProfiles(_ rows: [EditableAppProfileRow]) {
        let configs: [CustomAppProfileConfig] = rows.compactMap { row in
            let match = row.match.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !match.isEmpty else { return nil }
            let actions: [CustomAppActionConfig] = row.actions.map { act in
                var mods: [String] = []
                if act.cmd { mods.append("cmd") }
                if act.shift { mods.append("shift") }
                if act.opt { mods.append("opt") }
                if act.ctrl { mods.append("ctrl") }
                return CustomAppActionConfig(
                    id: act.actionId.isEmpty ? UUID().uuidString : act.actionId,
                    title: act.title,
                    icon: act.icon.isEmpty ? "bolt.fill" : act.icon,
                    tint: act.tint,
                    key: act.isCommand ? nil : act.key.trimmingCharacters(in: .whitespacesAndNewlines),
                    modifiers: act.isCommand ? nil : mods,
                    command: act.isCommand ? act.commandText : nil
                )
            }
            let lbl = row.appLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            return CustomAppProfileConfig(
                match: match,
                appLabel: lbl.isEmpty ? nil : lbl,
                accentName: row.accentName,
                actions: actions
            )
        }
        AppActionsService().saveCustomProfiles(configs)
    }

    private static func loadGitRoots() -> [String] {
        guard
            let data = try? Data(contentsOf: GitModuleService.customRootsURL),
            let decoded = try? JSONDecoder().decode([String].self, from: data)
        else {
            return []
        }
        return decoded
    }

    private static func saveGitRoots(_ roots: [String]) {
        let dir = GitModuleService.customRootsURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let clean = roots.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(clean) {
            try? data.write(to: GitModuleService.customRootsURL)
        }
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
