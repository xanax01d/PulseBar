import Foundation

enum RTAUnit: Int, CaseIterable {
    case dbfs = 0
    case lufs = 1
    case lkfs = 2
    case dbu = 3
    case dbv = 4

    var title: String {
        switch self {
        case .dbfs: return "dBFS"
        case .lufs: return "LUFS"
        case .lkfs: return "LKFS"
        case .dbu: return "dBu"
        case .dbv: return "dBV"
        }
    }

    // Belarusian / EBU broadcast standards (EBU R128 -23 LUFS / -1 dBTP, EBU R68 +18 dBu, DIN 45406)
    var availableScales: [RTAScaleStandard] {
        switch self {
        case .dbfs:
            return [
                RTAScaleStandard(id: "dbfs_ebu60", title: "EBU Broadcast (-60..0 dBFS)", minVal: -60, maxVal: 0, offsetFromDbFS: 0),
                RTAScaleStandard(id: "dbfs_ebu50", title: "EBU Tech 3341 (-50..0 dBFS)", minVal: -50, maxVal: 0, offsetFromDbFS: 0),
                RTAScaleStandard(id: "dbfs_ebu36", title: "EBU Ref -18 (-36..0 dBFS)", minVal: -36, maxVal: 0, offsetFromDbFS: 0)
            ]
        case .lufs:
            return [
                RTAScaleStandard(id: "lufs_ebu9", title: "EBU R128 +9 (-41..-14 LUFS)", minVal: -41, maxVal: -14, offsetFromDbFS: 0),
                RTAScaleStandard(id: "lufs_ebu18", title: "EBU R128 +18 (-59..-5 LUFS)", minVal: -59, maxVal: -5, offsetFromDbFS: 0)
            ]
        case .lkfs:
            return [
                RTAScaleStandard(id: "lkfs_ebu9", title: "ITU-R BS.1770 +9 (-41..-14 LKFS)", minVal: -41, maxVal: -14, offsetFromDbFS: 0),
                RTAScaleStandard(id: "lkfs_ebu18", title: "ITU-R BS.1770 +18 (-59..-5 LKFS)", minVal: -59, maxVal: -5, offsetFromDbFS: 0)
            ]
        case .dbu:
            return [
                RTAScaleStandard(id: "dbu_ebu68", title: "EBU R68 (+18 dBu = 0 dBFS)", minVal: -42, maxVal: 18, offsetFromDbFS: 18.0),
                RTAScaleStandard(id: "dbu_din", title: "DIN 45406 (+15 dBu = 0 dBFS)", minVal: -45, maxVal: 15, offsetFromDbFS: 15.0)
            ]
        case .dbv:
            return [
                RTAScaleStandard(id: "dbv_ebu", title: "EBU R68 (+15.8 dBV = 0 dBFS)", minVal: -44, maxVal: 16, offsetFromDbFS: 15.78),
                RTAScaleStandard(id: "dbv_din", title: "DIN 45406 (+12.8 dBV = 0 dBFS)", minVal: -47, maxVal: 13, offsetFromDbFS: 12.78)
            ]
        }
    }

    func resolveScale(id: String) -> RTAScaleStandard {
        availableScales.first(where: { $0.id == id }) ?? availableScales[0]
    }
}

struct RTAScaleStandard: Identifiable, Hashable {
    let id: String
    let title: String
    let minVal: Float
    let maxVal: Float
    let offsetFromDbFS: Float

    var span: Float { max(1.0, maxVal - minVal) }

    var labels: (top: String, mid: String, bot: String) {
        let topI = Int(round(maxVal))
        let botI = Int(round(minVal))
        let midI = (topI + botI) / 2
        func fmt(_ v: Int) -> String { v > 0 ? "+\(v)" : "\(v)" }
        return (fmt(topI), fmt(midI), fmt(botI))
    }

    func value(unit: RTAUnit, peakDbFS: Float, rmsDbFS: Float, lufs: Float) -> Float {
        switch unit {
        case .dbfs: return peakDbFS
        case .lufs, .lkfs: return lufs
        case .dbu, .dbv: return rmsDbFS + offsetFromDbFS
        }
    }

    func normalized(unit: RTAUnit, peakDbFS: Float, rmsDbFS: Float, lufs: Float) -> Float {
        let v = value(unit: unit, peakDbFS: peakDbFS, rmsDbFS: rmsDbFS, lufs: lufs)
        return min(1.0, max(0.0, (v - minVal) / span))
    }

    func normalizedBand(rawDbFS: Float) -> Float {
        let v = rawDbFS + offsetFromDbFS
        return min(1.0, max(0.0, (v - minVal) / span))
    }
}
