import AppKit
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

final class AppActionsService {
    func profile(for appName: String, bundleID: String) -> AppActionsProfile {
        let key = "\(appName.lowercased()) \(bundleID.lowercased())"

        if (key.contains("chrome") || key.contains("safari") || key.contains("arc") || key.contains("firefox") || key.contains("brave") || key.contains("yandex"))
            && !key.contains("music") && !key.contains("музыка") {
            return browserProfile(appName: appName)
        }
        if key.contains("terminal") || key.contains("iterm") || key.contains("warp") || key.contains("kitty") || key.contains("alacritty") {
            return terminalProfile(appName: appName)
        }
        if key.contains("xcode") || key.contains("vscode") || key.contains("cursor") || key.contains("antigravity") || key.contains("zed") || key.contains("jetbrains") {
            return ideProfile(appName: appName)
        }
        if key.contains("finder") {
            return finderProfile()
        }
        if key.contains("telegram") || key.contains("discord") || key.contains("slack") {
            return chatProfile(appName: appName)
        }

        return globalProfile(appName: appName)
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

    private func terminalProfile(appName: String) -> AppActionsProfile {
        AppActionsProfile(
            appLabel: shortLabel(appName),
            accentName: "green",
            actions: [
                AppQuickAction(id: "ctrlc", title: "Ctrl+C", icon: "stop.circle.fill", tint: "red") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_C), flags: .maskControl)
                },
                AppQuickAction(id: "clear", title: "Clear", icon: "sparkles", tint: "cyan") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_K), flags: .maskCommand)
                },
                AppQuickAction(id: "tab", title: "+Tab", icon: "plus.rectangle", tint: "green") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_T), flags: .maskCommand)
                },
                AppQuickAction(id: "split", title: "Split", icon: "rectangle.split.2x1", tint: "purple") {
                    Self.sendShortcut(keyCode: UInt16(kVK_ANSI_D), flags: .maskCommand)
                },
                AppQuickAction(id: "gitst", title: "git st", icon: "arrow.triangle.branch", tint: "orange") {
                    Self.typeCommand("git status\n")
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
        let previous = pb.string(forType: .string)
        pb.clearContents()
        pb.setString(text, forType: .string)
        sendShortcut(keyCode: UInt16(kVK_ANSI_V), flags: .maskCommand)
        if let previous = previous {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                pb.clearContents()
                pb.setString(previous, forType: .string)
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
        DispatchQueue.global(qos: .utility).async {
            let script = """
            tell application "Finder"
                set p to POSIX path of (insertion location as alias)
            end tell
            tell application "Terminal"
                activate
                do script "cd " & quoted form of p
            end tell
            """
            var err: NSDictionary?
            _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
        }
    }
}
