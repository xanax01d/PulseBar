import CoreMIDI
import Foundation
import SwiftUI

enum MidiRibbonMode: Int, CaseIterable {
    case ccFilter = 0
    case ccMod = 1
    case pitchBend = 2
    case notes = 3

    var title: String {
        switch self {
        case .ccFilter: return "CC74"
        case .ccMod: return "MOD"
        case .pitchBend: return "PITCH"
        case .notes: return "NOTE"
        }
    }

    var accentColor: Color {
        switch self {
        case .ccFilter: return .cyan
        case .ccMod: return .purple
        case .pitchBend: return .pink
        case .notes: return .mint
        }
    }
}

final class MidiRibbonService: ObservableObject {
    static let shared = MidiRibbonService()

    @Published var mode: MidiRibbonMode = .ccFilter {
        didSet {
            if mode != oldValue {
                releaseActiveNoteIfNeeded()
                updateIdleLabel()
            }
        }
    }
    @Published var channel: Int = 1 {
        didSet {
            let clamped = max(1, min(16, channel))
            if channel != clamped { channel = clamped }
        }
    }
    @Published var normalizedPosition: CGFloat = 0.5
    @Published var lastSentLabel: String = "CC74: 64"
    @Published var isTouching: Bool = false
    @Published private(set) var isReady: Bool = false

    private var midiClient: MIDIClientRef = 0
    private var virtualSource: MIDIEndpointRef = 0
    private var activeNote: UInt8? = nil
    private var lastSentByteValue: Int? = nil

    /// C major pentatonic scale spanning C3 (48) through C5 (72).
    private static let pentatonicNotes: [UInt8] = [48, 50, 52, 55, 57, 60, 62, 64, 67, 69, 72]

    init() {
        var client: MIDIClientRef = 0
        let clientStatus = MIDIClientCreateWithBlock("PulseBar MIDI Client" as CFString, &client) { _ in }
        guard clientStatus == noErr else { return }
        midiClient = client

        var source: MIDIEndpointRef = 0
        let sourceStatus = MIDISourceCreate(midiClient, "PulseBar Ribbon" as CFString, &source)
        if sourceStatus == noErr {
            virtualSource = source
            isReady = true
        }
    }

    deinit {
        releaseActiveNoteIfNeeded()
        if virtualSource != 0 {
            MIDIEndpointDispose(virtualSource)
        }
        if midiClient != 0 {
            MIDIClientDispose(midiClient)
        }
    }

    func cycleMode() {
        let all = MidiRibbonMode.allCases
        let idx = all.firstIndex(of: mode) ?? 0
        mode = all[(idx + 1) % all.count]
    }

    func cycleChannel() {
        channel = (channel % 16) + 1
    }

    func touchChanged(normalizedX: CGFloat) {
        let x = min(1.0, max(0.0, normalizedX))
        let justStarted = !isTouching
        isTouching = true
        normalizedPosition = x

        let ch = UInt8(max(0, min(15, channel - 1)))

        switch mode {
        case .ccFilter:
            let val = Int((x * 127.0).rounded())
            if justStarted || lastSentByteValue != val {
                lastSentByteValue = val
                sendBytes([0xB0 | ch, 74, UInt8(val)])
                lastSentLabel = "CC74: \(val)"
            }

        case .ccMod:
            let val = Int((x * 127.0).rounded())
            if justStarted || lastSentByteValue != val {
                lastSentByteValue = val
                sendBytes([0xB0 | ch, 1, UInt8(val)])
                lastSentLabel = "MOD: \(val)"
            }

        case .pitchBend:
            let bend14 = Int((x * 16383.0).rounded())
            if justStarted || lastSentByteValue != bend14 {
                lastSentByteValue = bend14
                let lsb = UInt8(bend14 & 0x7F)
                let msb = UInt8((bend14 >> 7) & 0x7F)
                sendBytes([0xE0 | ch, lsb, msb])
                let signed = bend14 - 8192
                lastSentLabel = String(format: "PB: %+d", signed)
            }

        case .notes:
            let count = Self.pentatonicNotes.count
            let idx = min(count - 1, max(0, Int(x * CGFloat(count))))
            let note = Self.pentatonicNotes[idx]
            if activeNote != note {
                if let prev = activeNote {
                    sendBytes([0x80 | ch, prev, 0])
                }
                sendBytes([0x90 | ch, note, 108])
                activeNote = note
                lastSentLabel = Self.noteName(for: note)
            }
        }
    }

    func touchEnded() {
        isTouching = false
        lastSentByteValue = nil
        releaseActiveNoteIfNeeded()

        if mode == .pitchBend {
            normalizedPosition = 0.5
            let ch = UInt8(max(0, min(15, channel - 1)))
            let center = 8192
            sendBytes([0xE0 | ch, UInt8(center & 0x7F), UInt8((center >> 7) & 0x7F)])
            lastSentLabel = "PB: +0"
        }
    }

    private func releaseActiveNoteIfNeeded() {
        guard let prev = activeNote else { return }
        let ch = UInt8(max(0, min(15, channel - 1)))
        sendBytes([0x80 | ch, prev, 0])
        activeNote = nil
    }

    private func updateIdleLabel() {
        lastSentByteValue = nil
        switch mode {
        case .ccFilter:
            let val = Int((normalizedPosition * 127.0).rounded())
            lastSentLabel = "CC74: \(val)"
        case .ccMod:
            let val = Int((normalizedPosition * 127.0).rounded())
            lastSentLabel = "MOD: \(val)"
        case .pitchBend:
            let bend14 = Int((normalizedPosition * 16383.0).rounded())
            lastSentLabel = String(format: "PB: %+d", bend14 - 8192)
        case .notes:
            let count = Self.pentatonicNotes.count
            let idx = min(count - 1, max(0, Int(normalizedPosition * CGFloat(count))))
            lastSentLabel = Self.noteName(for: Self.pentatonicNotes[idx])
        }
    }

    private func sendBytes(_ bytes: [UInt8]) {
        guard virtualSource != 0, !bytes.isEmpty else { return }
        var packetList = MIDIPacketList()
        let packet = MIDIPacketListInit(&packetList)
        let timestamp = mach_absolute_time()
        _ = bytes.withUnsafeBufferPointer { buf -> UnsafeMutablePointer<MIDIPacket>? in
            guard let base = buf.baseAddress else { return nil }
            return MIDIPacketListAdd(
                &packetList,
                MemoryLayout<MIDIPacketList>.size,
                packet,
                timestamp,
                buf.count,
                base
            )
        }
        MIDIReceived(virtualSource, &packetList)
    }

    private static func noteName(for midiNote: UInt8) -> String {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let note = Int(midiNote)
        let name = names[note % 12]
        let octave = (note / 12) - 1
        return "\(name)\(octave)"
    }
}
