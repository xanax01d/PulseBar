import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation

struct AppQuickAction: Identifiable {
    let id: String
    let title: String
    let icon: String
    let tint: String // "cyan", "green", "orange", "pink", "yellow", "purple", "red"
    let perform: () -> Void
}

struct AppActionsProfile {
    let appLabel: String
    let accentName: String
    let actions: [AppQuickAction]
}

struct CustomAppActionConfig: Codable {
    var id: String
    var title: String
    var icon: String
    var tint: String
    var key: String?
    var modifiers: [String]?
    var command: String?
}

struct CustomAppProfileConfig: Codable {
    var match: String
    var appLabel: String?
    var accentName: String?
    var actions: [CustomAppActionConfig]
}

final class AppActionsService {
    static let customConfigURL: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/pulsebar/app_actions.json")
    }()

    func profile(for appName: String, bundleID: String) -> AppActionsProfile {
        let key = "\(appName.lowercased()) \(bundleID.lowercased())"

        if let custom = loadCustomProfiles().first(where: {
            let m = $0.match.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return !m.isEmpty && key.contains(m)
        }) {
            return buildCustomProfile(custom, fallbackAppName: appName)
        }

        if (key.contains("chrome") || key.contains("safari") || key.contains("arc") || key.contains("firefox") || key.contains("brave") || key.contains("yandex"))
            && !key.contains("music") && !key.contains("музыка") {
            return browserProfile(appName: appName)
        }
        if key.contains("terminal") || key.contains("iterm") || key.contains("warp") || key.contains("kitty") || key.contains("alacritty") || key.contains("ghostty") {
            return terminalProfile(appName: appName, key: key)
        }
        if isJetBrains(key) {
            return jetbrainsProfile(appName: appName)
        }
        if key.contains("xcode") || key.contains("vscode") || key.contains("cursor") || key.contains("antigravity") || key.contains("zed") {
            return ideProfile(appName: appName)
        }
        if key.contains("finder") {
            return finderProfile()
        }
        if key.contains("spotify") || key.contains("com.apple.music") || key.contains("yandex music") || key.contains("яндекс музыка") || appName.lowercased() == "music" || appName.lowercased() == "музыка" {
            return musicProfile(appName: appName)
        }
        if key.contains("figma") {
            return figmaProfile()
        }
        if key.contains("notion") || key.contains("com.apple.notes") || appName.lowercased() == "notes" || appName.lowercased() == "заметки" {
            return notesProfile(appName: appName, isNotion: key.contains("notion"))
        }
        if key.contains("com.apple.preview") || appName.lowercased() == "preview" || appName.lowercased() == "просмотр" {
            return previewProfile()
        }
        if key.contains("telegram") || key.contains("discord") || key.contains("slack") {
            return chatProfile(appName: appName)
        }

        return globalProfile(appName: appName)
    }

    func loadCustomProfiles() -> [CustomAppProfileConfig] {
        guard
            let data = try? Data(contentsOf: Self.customConfigURL),
            let decoded = try? JSONDecoder().decode([CustomAppProfileConfig].self, from: data)
        else {
            return []
        }
        return decoded
    }

    func saveCustomProfiles(_ profiles: [CustomAppProfileConfig]) {
        let dir = Self.customConfigURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(profiles) {
            try? data.write(to: Self.customConfigURL)
        }
    }

    private func buildCustomProfile(_ cfg: CustomAppProfileConfig, fallbackAppName: String) -> AppActionsProfile {
        let label = shortLabel(cfg.appLabel?.isEmpty == false ? cfg.appLabel! : fallbackAppName)
        let accent = cfg.accentName ?? "cyan"
        let actions = cfg.actions.map { item -> AppQuickAction in
            AppQuickAction(id: item.id, title: item.title, icon: item.icon, tint: item.tint) {
                if let cmd = item.command, !cmd.isEmpty {
                    Self.typeCommand(cmd)
                } else if let keyStr = item.key, let code = Self.keyCode(for: keyStr) {
                    let flags = Self.modifierFlags(from: item.modifiers ?? [])
                    Self.sendShortcut(keyCode: code, flags: flags)
                }
            }
        }
        return AppActionsProfile(appLabel: label, accentName: accent, actions: actions)
    }

    private func isJetBrains(_ key: String) -> Bool {
        let markers = ["jetbrains", "intellij", "pycharm", "webstorm", "clion", "goland", "rider", "phpstorm", "rubymine", "datagrip", "android studio"]
        return markers.contains { key.contains($0) }
    }

    private func browserProfile(appName: String) -> AppActionsProfile {
        AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "cyan",
            actions: [
                AppQuickAction(id: "back", title: "◀", icon: "chevron.left", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_LeftBracket), flags: .maskCommand)
                },
                AppQuickAction(id: "fwd", title: "▶", icon: "chevron.right", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_RightBracket), flags: .maskCommand)
                },
                AppQuickAction(id: "addr", title: "URL", icon: "magnifyingglass", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_L), flags: .maskCommand)
                },
                AppQuickAction(id: "newtab", title: "+Таб", icon: "plus", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_T), flags: .maskCommand)
                },
                AppQuickAction(id: "reopen", title: "Вернуть", icon: "arrow.uturn.backward", tint: "yellow") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_T), flags: [.maskCommand, .maskShift])
                },
                AppQuickAction(id: "closetab", title: "✕", icon: "xmark", tint: "red") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_W), flags: .maskCommand)
                }
            ]
        )
    }

    private func terminalProfile(appName: String, key: String) -> AppActionsProfile {
        let isAlacritty = key.contains("alacritty")
        let isKitty = key.contains("kitty")

        var actions: [AppQuickAction] = [
            AppQuickAction(id: "ctrlc", title: "Ctrl+C", icon: "stop.circle.fill", tint: "red") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_C), flags: .maskControl)
            }
        ]

        if isAlacritty || isKitty {
            actions.append(AppQuickAction(id: "clear", title: "Clear", icon: "sparkles", tint: "cyan") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_L), flags: .maskControl)
            })
        } else {
            actions.append(AppQuickAction(id: "clear", title: "Clear", icon: "sparkles", tint: "cyan") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_K), flags: .maskCommand)
            })
        }

        if isAlacritty {
            actions.append(AppQuickAction(id: "newwin", title: "+Win", icon: "plus.rectangle", tint: "green") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_N), flags: .maskCommand)
            })
            actions.append(AppQuickAction(id: "find", title: "Поиск", icon: "magnifyingglass", tint: "purple") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_F), flags: .maskCommand)
            })
        } else if isKitty {
            actions.append(AppQuickAction(id: "tab", title: "+Tab", icon: "plus.rectangle", tint: "green") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_T), flags: .maskCommand)
            })
            actions.append(AppQuickAction(id: "split", title: "Split", icon: "rectangle.split.2x1", tint: "purple") {
                Self.sendShortcut(keyCode: UInt16(kVK_Return), flags: .maskCommand)
            })
        } else {
            actions.append(AppQuickAction(id: "tab", title: "+Tab", icon: "plus.rectangle", tint: "green") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_T), flags: .maskCommand)
            })
            actions.append(AppQuickAction(id: "split", title: "Split", icon: "rectangle.split.2x1", tint: "purple") {
                Self.sendShortcut(keyCode: UInt16(kVK_ANSI_D), flags: .maskCommand)
            })
        }

        actions.append(AppQuickAction(id: "gitst", title: "git st", icon: "arrow.triangle.branch", tint: "orange") {
            Self.typeCommand("git status\n")
        })

        return AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "green",
            actions: actions
        )
    }

    private func jetbrainsProfile(appName: String) -> AppActionsProfile {
        AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "purple",
            actions: [
                AppQuickAction(id: "jbfiles", title: "Файлы", icon: "magnifyingglass", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_O), flags: .maskCommand)
                },
                AppQuickAction(id: "jbsearch", title: "Поиск", icon: "doc.text.magnifyingglass", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_F), flags: [.maskCommand, .maskShift])
                },
                AppQuickAction(id: "jbcomment", title: "//", icon: "text.quote", tint: "yellow") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Slash), flags: .maskCommand)
                },
                AppQuickAction(id: "jbrun", title: "Run", icon: "play.fill", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_R), flags: .maskControl)
                },
                AppQuickAction(id: "jbterm", title: "Term", icon: "terminal", tint: "orange") {
                    Self.sendShortcut(keyCode: UInt16(kVK_F12), flags: .maskAlternate)
                }
            ]
        )
    }

    private func ideProfile(appName: String) -> AppActionsProfile {
        if appName.lowercased().contains("xcode") {
            return AppActionsProfile(
                appLabel: "XCODE",
                accentName: "cyan",
                actions: [
                    AppQuickAction(id: "openquickly", title: "Файлы", icon: "magnifyingglass", tint: "cyan") {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_O), flags: [.maskCommand, .maskShift])
                    },
                    AppQuickAction(id: "build", title: "Build", icon: "hammer.fill", tint: "orange") {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_B), flags: .maskCommand)
                    },
                    AppQuickAction(id: "run", title: "Run", icon: "play.fill", tint: "green") {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_R), flags: .maskCommand)
                    },
                    AppQuickAction(id: "comment", title: "//", icon: "text.quote", tint: "yellow") {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Slash), flags: .maskCommand)
                    }
                ]
            )
        }

        return AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "purple",
            actions: [
                AppQuickAction(id: "quickopen", title: "Файлы", icon: "magnifyingglass", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_P), flags: .maskCommand)
                },
                AppQuickAction(id: "search", title: "Поиск", icon: "doc.text.magnifyingglass", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_F), flags: [.maskCommand, .maskShift])
                },
                AppQuickAction(id: "comment", title: "//", icon: "text.quote", tint: "yellow") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Slash), flags: .maskCommand)
                },
                AppQuickAction(id: "save", title: "Save", icon: "tray.and.arrow.down", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_S), flags: .maskCommand)
                },
                AppQuickAction(id: "term", title: "Term", icon: "terminal", tint: "orange") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Grave), flags: .maskControl)
                }
            ]
        )
    }

    private func finderProfile() -> AppActionsProfile {
        AppActionsProfile(
            appLabel: "FINDER",
            accentName: "cyan",
            actions: [
                AppQuickAction(id: "hidden", title: "Скрытые", icon: "eye", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Period), flags: [.maskCommand, .maskShift])
                },
                AppQuickAction(id: "newfolder", title: "+Папка", icon: "folder.badge.plus", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_N), flags: [.maskCommand, .maskShift])
                },
                AppQuickAction(id: "copypath", title: "Путь", icon: "doc.on.doc", tint: "yellow") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_C), flags: [.maskCommand, .maskAlternate])
                },
                AppQuickAction(id: "openterm", title: "В Терминал", icon: "terminal", tint: "orange") {
                    Self.openFinderFolderInTerminal()
                }
            ]
        )
    }

    private func musicProfile(appName: String) -> AppActionsProfile {
        AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "pink",
            actions: [
                AppQuickAction(id: "prev", title: "Prev", icon: "backward.fill", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_LeftArrow), flags: .maskCommand)
                },
                AppQuickAction(id: "playpause", title: "Play", icon: "playpause.fill", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_Space), flags: [])
                },
                AppQuickAction(id: "next", title: "Next", icon: "forward.fill", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_RightArrow), flags: .maskCommand)
                },
                AppQuickAction(id: "search", title: "Поиск", icon: "magnifyingglass", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_L), flags: .maskCommand)
                }
            ]
        )
    }

    private func figmaProfile() -> AppActionsProfile {
        AppActionsProfile(
            appLabel: "FIGMA",
            accentName: "purple",
            actions: [
                AppQuickAction(id: "move", title: "Move", icon: "cursorarrow", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_V), flags: [])
                },
                AppQuickAction(id: "frame", title: "Frame", icon: "rectangle.dashed", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_F), flags: [])
                },
                AppQuickAction(id: "text", title: "Text", icon: "textformat", tint: "yellow") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_T), flags: [])
                },
                AppQuickAction(id: "actions", title: "Actions", icon: "magnifyingglass", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_K), flags: .maskCommand)
                },
                AppQuickAction(id: "fit", title: "Fit", icon: "arrow.up.left.and.arrow.down.right", tint: "orange") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_1), flags: .maskShift)
                }
            ]
        )
    }

    private func notesProfile(appName: String, isNotion: Bool) -> AppActionsProfile {
        AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "yellow",
            actions: [
                AppQuickAction(id: "newnote", title: "+Зам", icon: "square.and.pencil", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_N), flags: .maskCommand)
                },
                AppQuickAction(id: "search", title: "Поиск", icon: "magnifyingglass", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(isNotion ? kVK_ANSI_P : kVK_ANSI_F), flags: .maskCommand)
                },
                AppQuickAction(id: "bold", title: "Bold", icon: "bold", tint: "yellow") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_B), flags: .maskCommand)
                },
                AppQuickAction(id: "check", title: "Список", icon: "checklist", tint: "purple") {
                    if isNotion {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_4), flags: [.maskCommand, .maskAlternate])
                    } else {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_L), flags: [.maskCommand, .maskShift])
                    }
                }
            ]
        )
    }

    private func previewProfile() -> AppActionsProfile {
        AppActionsProfile(
            appLabel: "PREVIEW",
            accentName: "cyan",
            actions: [
                AppQuickAction(id: "zoomin", title: "+", icon: "plus.magnifyingglass", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Equal), flags: .maskCommand)
                },
                AppQuickAction(id: "zoomout", title: "-", icon: "minus.magnifyingglass", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Minus), flags: .maskCommand)
                },
                AppQuickAction(id: "fit", title: "Fit", icon: "arrow.up.left.and.arrow.down.right", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_9), flags: .maskCommand)
                },
                AppQuickAction(id: "rotate", title: "Rotate", icon: "rotate.right", tint: "orange") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_R), flags: .maskCommand)
                },
                AppQuickAction(id: "markup", title: "Markup", icon: "pencil.tip", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_A), flags: [.maskCommand, .maskShift])
                }
            ]
        )
    }

    private func chatProfile(appName: String) -> AppActionsProfile {
        if appName.lowercased().contains("telegram") {
            return AppActionsProfile(
                appLabel: "TELEGRAM",
                accentName: "cyan",
                actions: [
                    AppQuickAction(id: "searchchat", title: "Чаты", icon: "magnifyingglass", tint: "cyan") {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_K), flags: .maskCommand)
                    },
                    AppQuickAction(id: "findinchat", title: "В чате", icon: "text.magnifyingglass", tint: "purple") {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_F), flags: .maskCommand)
                    },
                    AppQuickAction(id: "prevchat", title: "⬆Чат", icon: "chevron.up", tint: "yellow") {
                        Self.sendShortcut(keyCode: UInt16(kVK_UpArrow), flags: .maskAlternate)
                    },
                    AppQuickAction(id: "nextchat", title: "⬇Чат", icon: "chevron.down", tint: "yellow") {
                        Self.sendShortcut(keyCode: UInt16(kVK_DownArrow), flags: .maskAlternate)
                    },
                    AppQuickAction(id: "shotclip", title: "Скрин→Буфер", icon: "camera.viewfinder", tint: "green") {
                        Self.sendShortcut(keyCode: UInt16(kVK_ANSI_4), flags: [.maskCommand, .maskControl, .maskShift])
                    }
                ]
            )
        }

        return AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "pink",
            actions: [
                AppQuickAction(id: "searchchat", title: "Чаты", icon: "magnifyingglass", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_K), flags: .maskCommand)
                },
                AppQuickAction(id: "findinchat", title: "Поиск", icon: "text.magnifyingglass", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_F), flags: .maskCommand)
                },
                AppQuickAction(id: "shotclip", title: "Скрин→Буфер", icon: "camera.viewfinder", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_4), flags: [.maskCommand, .maskControl, .maskShift])
                }
            ]
        )
    }

    private func globalProfile(appName: String) -> AppActionsProfile {
        AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "yellow",
            actions: [
                AppQuickAction(id: "shotclip", title: "Скрин→Буфер", icon: "camera.viewfinder", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_4), flags: [.maskCommand, .maskControl, .maskShift])
                },
                AppQuickAction(id: "theme", title: "Тема", icon: "circle.lefthalf.filled", tint: "purple") {
                    Self.toggleSystemAppearance()
                },
                AppQuickAction(id: "hideothers", title: "Фокус", icon: "macwindow", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_H), flags: [.maskCommand, .maskAlternate])
                },
                AppQuickAction(id: "lock", title: "Лок", icon: "lock.fill", tint: "red") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_Q), flags: [.maskCommand, .maskControl])
                }
            ]
        )
    }

    private func shortLabel(_ name: String) -> String {
        let upper = name.uppercased()
        return upper.count > 16 ? String(upper.prefix(16)) : upper
    }

    private static func sendShortcut(keyCode: UInt16, flags: CGEventFlags) {
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(options)
            return
        }
        let src = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private static func typeCommand(_ text: String) {
        let pb = NSPasteboard.general
        let savedItems: [[NSPasteboard.PasteboardType: Data]] = (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            return dict
        }

        pb.clearContents()
        pb.setString(text, forType: .string)
        sendShortcut(keyCode: UInt16(kVK_ANSI_V), flags: .maskCommand)

        if !savedItems.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                pb.clearContents()
                let restored: [NSPasteboardItem] = savedItems.map { dict in
                    let item = NSPasteboardItem()
                    for (type, data) in dict {
                        item.setData(data, forType: type)
                    }
                    return item
                }
                pb.writeObjects(restored)
            }
        }
    }

    private static func toggleSystemAppearance() {
        DispatchQueue.global(qos: .utility).async {
            let script = """
            tell application "System Events"
                tell appearance preferences
                    set dark mode to not dark mode
                end tell
            end tell
            """
            var err: NSDictionary?
            _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
        }
    }

    private static func openFinderFolderInTerminal() {
        let preferred = (UserDefaults.standard.string(forKey: "pulsebar.preferredTerminal") ?? "Terminal").lowercased()

        DispatchQueue.global(qos: .utility).async {
            let finderScript = """
            tell application "Finder"
                return POSIX path of (insertion location as alias)
            end tell
            """
            var err: NSDictionary?
            guard let res = NSAppleScript(source: finderScript)?.executeAndReturnError(&err),
                  let path = res.stringValue, !path.isEmpty else {
                return
            }

            if preferred.contains("iterm") {
                let escaped = path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
                let script = """
                tell application "iTerm"
                    activate
                    if (count of windows) = 0 then
                        create window with default profile
                    end if
                    tell current session of current window
                        write text "cd " & quoted form of "\(escaped)"
                    end tell
                end tell
                """
                _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
            } else if preferred.contains("warp") {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                proc.arguments = ["-a", "Warp", path]
                try? proc.run()
            } else if preferred.contains("ghostty") {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                proc.arguments = ["-a", "Ghostty", path]
                try? proc.run()
            } else if preferred.contains("kitty") {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                proc.arguments = ["-a", "kitty", path]
                try? proc.run()
            } else if preferred.contains("alacritty") {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                proc.arguments = ["-a", "Alacritty", "--args", "--working-directory", path]
                try? proc.run()
            } else {
                let escaped = path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
                let script = """
                tell application "Terminal"
                    activate
                    do script "cd " & quoted form of "\(escaped)"
                end tell
                """
                _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
            }
        }
    }

    private static func modifierFlags(from list: [String]) -> CGEventFlags {
        var flags: CGEventFlags = []
        for mod in list.map({ $0.lowercased() }) {
            switch mod {
            case "cmd", "command": flags.insert(.maskCommand)
            case "shift": flags.insert(.maskShift)
            case "opt", "option", "alt": flags.insert(.maskAlternate)
            case "ctrl", "control": flags.insert(.maskControl)
            default: break
            }
        }
        return flags
    }

    private static func keyCode(for name: String) -> UInt16? {
        let map: [String: Int] = [
            "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D,
            "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H,
            "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L,
            "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P,
            "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T,
            "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
            "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
            "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3,
            "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7,
            "8": kVK_ANSI_8, "9": kVK_ANSI_9,
            "space": kVK_Space, "return": kVK_Return, "enter": kVK_Return,
            "tab": kVK_Tab, "esc": kVK_Escape, "escape": kVK_Escape,
            "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
            "slash": kVK_ANSI_Slash, "/": kVK_ANSI_Slash,
            "period": kVK_ANSI_Period, ".": kVK_ANSI_Period,
            "minus": kVK_ANSI_Minus, "-": kVK_ANSI_Minus,
            "equal": kVK_ANSI_Equal, "=": kVK_ANSI_Equal,
            "grave": kVK_ANSI_Grave, "`": kVK_ANSI_Grave,
            "lbracket": kVK_ANSI_LeftBracket, "[": kVK_ANSI_LeftBracket,
            "rbracket": kVK_ANSI_RightBracket, "]": kVK_ANSI_RightBracket,
            "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4,
            "f5": kVK_F5, "f6": kVK_F6, "f7": kVK_F7, "f8": kVK_F8,
            "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12
        ]
        guard let code = map[name.lowercased()] else { return nil }
        return UInt16(code)
    }
}
