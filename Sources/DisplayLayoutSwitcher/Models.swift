import Foundation
import CoreGraphics

/// Stable identifier for a physical display across reconnects.
struct DisplayFingerprint: Codable, Hashable, Sendable {
    let vendorNumber: UInt32
    let modelNumber: UInt32
    let serialNumber: UInt32
    let isBuiltin: Bool
    /// Disambiguates identical monitors with the same vendor/model/serial.
    let duplicateIndex: Int

    var key: String {
        "\(vendorNumber)-\(modelNumber)-\(serialNumber)-\(isBuiltin ? 1 : 0)-\(duplicateIndex)"
    }
}

/// Snapshot of a currently online display.
struct DisplayInfo: Identifiable, Hashable, Sendable {
    let id: CGDirectDisplayID
    let name: String
    let bounds: CGRect
    let isMain: Bool
    let isBuiltin: Bool
    let mirrorMasterID: CGDirectDisplayID?
    let fingerprint: DisplayFingerprint

    var isMirrored: Bool {
        mirrorMasterID != nil
    }

    var resolutionLabel: String {
        "\(Int(bounds.width))×\(Int(bounds.height))"
    }
}

/// Built-in quick display arrangement presets.
enum QuickLayoutMode: String, CaseIterable, Identifiable, Sendable {
    case externalLeft
    case externalRight
    case externalTop
    case externalBottom
    case mirror
    case swapMain

    var id: String { rawValue }

    var title: String {
        switch self {
        case .externalLeft: return "外接在左"
        case .externalRight: return "外接在右"
        case .externalTop: return "外接在上"
        case .externalBottom: return "外接在下"
        case .mirror: return "镜像显示"
        case .swapMain: return "切换主屏"
        }
    }

    var subtitle: String {
        switch self {
        case .externalLeft: return "外接屏放左侧"
        case .externalRight: return "外接屏放右侧"
        case .externalTop: return "外接屏放上方"
        case .externalBottom: return "外接屏放下方"
        case .mirror: return "所有屏幕同显"
        case .swapMain: return "更换菜单栏主屏"
        }
    }

    var symbolName: String {
        switch self {
        case .externalLeft: return "rectangle.lefthalf.inset.filled"
        case .externalRight: return "rectangle.righthalf.inset.filled"
        case .externalTop: return "rectangle.tophalf.inset.filled"
        case .externalBottom: return "rectangle.bottomhalf.inset.filled"
        case .mirror: return "rectangle.on.rectangle"
        case .swapMain: return "arrow.left.arrow.right.square"
        }
    }
}

/// Stored configuration for a single display inside a custom preset.
struct SavedDisplayEntry: Codable, Hashable, Sendable {
    let fingerprint: DisplayFingerprint
    let name: String
    let originX: Int32
    let originY: Int32
    let width: Double?
    let height: Double?
    let isMain: Bool
    let mirrorMasterKey: String?

    var effectiveWidth: CGFloat {
        CGFloat(width ?? 1920)
    }

    var effectiveHeight: CGFloat {
        CGFloat(height ?? 1080)
    }
}

/// User-saved custom display arrangement preset.
struct SavedLayoutPreset: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var createdAt: Date
    var entries: [SavedDisplayEntry]

    var isMirroredPreset: Bool {
        entries.contains { $0.mirrorMasterKey != nil }
    }
}
