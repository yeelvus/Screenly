import AppKit
import CoreGraphics
import Foundation
import ImageIO
import ServiceManagement

@MainActor
final class DisplayManager: ObservableObject {
    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var displayWallpapers: [CGDirectDisplayID: NSImage] = [:]
    @Published var presets: [SavedLayoutPreset] = []
    @Published var statusMessage: String?
    @Published var isErrorStatus: Bool = false
    @Published var launchAtLogin: Bool = false
    @Published var isAddingPreset: Bool = false
    @Published var newPresetName: String = ""
    @Published var hoveredMode: QuickLayoutMode?
    @Published var hoveredPresetID: UUID?
    @Published var hoveredDisplayID: CGDirectDisplayID?

    private let presetsStorageKey = "com.displaylayoutswitcher.savedPresets.v1"
    private var wallpaperCache: [URL: NSImage] = [:]
    private var screenObserver: NSObjectProtocol?
    private var clearStatusTask: Task<Void, Never>?

    init() {
        loadPresets()
        refreshDisplays()
        refreshLaunchAtLoginState()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDisplays()
            }
        }
    }

    deinit {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var isCurrentlyMirrored: Bool {
        displays.contains { $0.isMirrored }
    }

    var hasMultipleDisplays: Bool {
        displays.count >= 2
    }

    /// Reads all online displays from CoreGraphics and enriches them with AppKit localized names.
    func refreshDisplays() {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            displays = []
            return
        }

        var rawIDs = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetOnlineDisplayList(displayCount, &rawIDs, &displayCount) == .success else {
            displays = []
            return
        }

        let onlineIDs = Array(rawIDs.prefix(Int(displayCount)))

        // Build localized name map and wallpaper thumbnails from NSScreen
        var nameByID: [CGDirectDisplayID: String] = [:]
        var wallpapersByID: [CGDirectDisplayID: NSImage] = [:]
        for screen in NSScreen.screens {
            if let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                let id = CGDirectDisplayID(screenNumber.uint32Value)
                nameByID[id] = screen.localizedName
                if let wallpaper = loadWallpaperThumbnail(for: screen) {
                    wallpapersByID[id] = wallpaper
                }
            }
        }

        // Count duplicate vendor/model/serial combinations deterministically (sorted by display ID)
        let sortedIDs = onlineIDs.sorted()
        var duplicateCounter: [String: Int] = [:]
        var fingerprints: [CGDirectDisplayID: DisplayFingerprint] = [:]

        for id in sortedIDs {
            let vendor = CGDisplayVendorNumber(id)
            let model = CGDisplayModelNumber(id)
            let serial = CGDisplaySerialNumber(id)
            let builtin = CGDisplayIsBuiltin(id) != 0
            let baseKey = "\(vendor)-\(model)-\(serial)-\(builtin ? 1 : 0)"
            let idx = duplicateCounter[baseKey, default: 0]
            duplicateCounter[baseKey] = idx + 1
            fingerprints[id] = DisplayFingerprint(
                vendorNumber: vendor,
                modelNumber: model,
                serialNumber: serial,
                isBuiltin: builtin,
                duplicateIndex: idx
            )
        }

        var infos: [DisplayInfo] = []
        for id in sortedIDs {
            let bounds = CGDisplayBounds(id)
            let isMain = CGDisplayIsMain(id) != 0
            let isBuiltin = CGDisplayIsBuiltin(id) != 0
            let mirrorMaster = CGDisplayMirrorsDisplay(id)
            let mirrorMasterID: CGDirectDisplayID? = (mirrorMaster != kCGNullDirectDisplay && mirrorMaster != id) ? mirrorMaster : nil

            let defaultName = isBuiltin ? "Mac 内置屏幕" : "外接显示器 \(infos.count + 1)"
            let name = nameByID[id] ?? defaultName
            let fp = fingerprints[id]!

            infos.append(DisplayInfo(
                id: id,
                name: name,
                bounds: bounds,
                isMain: isMain,
                isBuiltin: isBuiltin,
                mirrorMasterID: mirrorMasterID,
                fingerprint: fp
            ))
        }

        // Sort so main display comes first, then left-to-right
        infos.sort { lhs, rhs in
            if lhs.isMain != rhs.isMain { return lhs.isMain }
            if lhs.bounds.minX != rhs.bounds.minX { return lhs.bounds.minX < rhs.bounds.minX }
            return lhs.bounds.minY < rhs.bounds.minY
        }

        self.displays = infos
        self.displayWallpapers = wallpapersByID
    }

    /// Directly sets a specific display as the primary (main) display.
    func setMainDisplay(_ targetID: CGDirectDisplayID) {
        refreshDisplays()

        guard displays.count >= 2 else {
            showStatus("当前仅检测到 1 台显示器", isError: true)
            return
        }

        guard let target = displays.first(where: { $0.id == targetID }) else { return }

        if target.isMain {
            showStatus("「\(target.name)」已是当前主屏幕", isError: false)
            return
        }

        var config: CGDisplayConfigRef?
        let beginErr = CGBeginDisplayConfiguration(&config)
        guard beginErr == .success, let config else {
            showStatus("无法初始化显示器配置 (错误码 \(beginErr.rawValue))", isError: true)
            return
        }

        if isCurrentlyMirrored {
            // Make target the mirror master so it becomes the primary display
            CGConfigureDisplayMirrorOfDisplay(config, target.id, kCGNullDirectDisplay)
            for other in displays where other.id != target.id {
                CGConfigureDisplayMirrorOfDisplay(config, other.id, target.id)
            }
        } else {
            // Shift all displays so target moves to (0, 0), making it the main display
            let shiftX = target.bounds.origin.x
            let shiftY = target.bounds.origin.y
            for d in displays {
                let newX = Int32((d.bounds.origin.x - shiftX).rounded())
                let newY = Int32((d.bounds.origin.y - shiftY).rounded())
                CGConfigureDisplayOrigin(config, d.id, newX, newY)
            }
        }

        let completeErr = CGCompleteDisplayConfiguration(config, .permanently)
        if completeErr == .success {
            showStatus("已将「\(target.name)」设为主屏幕", isError: false)
            schedulePostApplyRefresh()
        } else {
            CGCancelDisplayConfiguration(config)
            showStatus("切换主屏幕失败 (错误码 \(completeErr.rawValue))", isError: true)
        }
    }

    private func loadWallpaperThumbnail(for screen: NSScreen) -> NSImage? {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
        if let cached = wallpaperCache[url] {
            return cached
        }

        let resolvedURL: URL
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            guard let contents = try? FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ),
            let firstImage = contents.first(where: {
                ["jpg", "jpeg", "png", "heic", "tiff", "webp"].contains($0.pathExtension.lowercased())
            }) else {
                return nil
            }
            resolvedURL = firstImage
        } else {
            resolvedURL = url
        }

        if let cached = wallpaperCache[resolvedURL] {
            wallpaperCache[url] = cached
            return cached
        }

        guard let source = CGImageSourceCreateWithURL(resolvedURL as CFURL, nil) else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 360,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        wallpaperCache[url] = nsImage
        wallpaperCache[resolvedURL] = nsImage
        return nsImage
    }

    // MARK: - Quick Layouts

    func applyQuickLayout(_ mode: QuickLayoutMode) {
        refreshDisplays()

        guard displays.count >= 2 else {
            showStatus("当前仅检测到 1 台显示器，请连接外接显示器后使用", isError: true)
            return
        }

        // Choose anchor (built-in display if present, otherwise current main display)
        let anchor = displays.first(where: { $0.isBuiltin }) ?? displays.first(where: { $0.isMain }) ?? displays[0]
        let externals = displays.filter { $0.id != anchor.id }

        var config: CGDisplayConfigRef?
        let beginErr = CGBeginDisplayConfiguration(&config)
        guard beginErr == .success, let config else {
            showStatus("无法初始化显示器配置 (错误码 \(beginErr.rawValue))", isError: true)
            return
        }

        switch mode {
        case .mirror:
            let primary = displays.first(where: { $0.isMain }) ?? anchor
            // Ensure primary is not mirroring anything
            CGConfigureDisplayMirrorOfDisplay(config, primary.id, kCGNullDirectDisplay)
            for other in displays where other.id != primary.id {
                CGConfigureDisplayMirrorOfDisplay(config, other.id, primary.id)
            }

        case .swapMain:
            // Unmirror if mirrored, then make the next display the origin (0, 0) while preserving relative offsets
            if isCurrentlyMirrored {
                for d in displays {
                    CGConfigureDisplayMirrorOfDisplay(config, d.id, kCGNullDirectDisplay)
                }
                // Place them side-by-side with the non-main display as new main
                let newMain = externals.first ?? displays[1]
                CGConfigureDisplayOrigin(config, newMain.id, 0, 0)
                var currentX = Int32(newMain.bounds.width)
                for other in displays where other.id != newMain.id {
                    let centeredY = Int32((newMain.bounds.height - other.bounds.height) / 2.0)
                    CGConfigureDisplayOrigin(config, other.id, currentX, centeredY)
                    currentX += Int32(other.bounds.width)
                }
            } else {
                guard let currentMainIndex = displays.firstIndex(where: { $0.isMain }) else {
                    CGCancelDisplayConfiguration(config)
                    return
                }
                let nextMain = displays[(currentMainIndex + 1) % displays.count]
                let shiftX = nextMain.bounds.origin.x
                let shiftY = nextMain.bounds.origin.y
                for d in displays {
                    let newX = Int32((d.bounds.origin.x - shiftX).rounded())
                    let newY = Int32((d.bounds.origin.y - shiftY).rounded())
                    CGConfigureDisplayOrigin(config, d.id, newX, newY)
                }
            }

        case .externalLeft, .externalRight, .externalTop, .externalBottom:
            // First turn off any active mirroring
            for d in displays {
                CGConfigureDisplayMirrorOfDisplay(config, d.id, kCGNullDirectDisplay)
            }

            // Compute desired layout relative to anchor at (0, 0)
            var positions: [CGDirectDisplayID: CGPoint] = [anchor.id: .zero]
            let anchorW = anchor.bounds.width
            let anchorH = anchor.bounds.height

            switch mode {
            case .externalLeft:
                var edgeX: CGFloat = 0
                for ext in externals {
                    edgeX -= ext.bounds.width
                    let y = ((anchorH - ext.bounds.height) / 2.0).rounded()
                    positions[ext.id] = CGPoint(x: edgeX.rounded(), y: y)
                }
            case .externalRight:
                var edgeX: CGFloat = anchorW
                for ext in externals {
                    let y = ((anchorH - ext.bounds.height) / 2.0).rounded()
                    positions[ext.id] = CGPoint(x: edgeX.rounded(), y: y)
                    edgeX += ext.bounds.width
                }
            case .externalTop:
                var edgeY: CGFloat = 0
                for ext in externals {
                    edgeY -= ext.bounds.height
                    let x = ((anchorW - ext.bounds.width) / 2.0).rounded()
                    positions[ext.id] = CGPoint(x: x, y: edgeY.rounded())
                }
            case .externalBottom:
                var edgeY: CGFloat = anchorH
                for ext in externals {
                    let x = ((anchorW - ext.bounds.width) / 2.0).rounded()
                    positions[ext.id] = CGPoint(x: x, y: edgeY.rounded())
                    edgeY += ext.bounds.height
                }
            default:
                break
            }

            // Preserve whichever display was previously main by shifting coordinates so main stays at (0, 0)
            let preferredMain = displays.first(where: { $0.isMain }) ?? anchor
            let mainOffset = positions[preferredMain.id] ?? .zero

            for d in displays {
                let rawPos = positions[d.id] ?? .zero
                let finalX = Int32((rawPos.x - mainOffset.x).rounded())
                let finalY = Int32((rawPos.y - mainOffset.y).rounded())
                CGConfigureDisplayOrigin(config, d.id, finalX, finalY)
            }
        }

        let completeErr = CGCompleteDisplayConfiguration(config, .permanently)
        if completeErr == .success {
            showStatus("已切换为「\(mode.title)」", isError: false)
            schedulePostApplyRefresh()
        } else {
            CGCancelDisplayConfiguration(config)
            showStatus("切换失败 (错误码 \(completeErr.rawValue))", isError: true)
        }
    }

    /// Detects which quick layout roughly matches the current display arrangement (for UI highlight).
    func activeQuickLayout() -> QuickLayoutMode? {
        guard displays.count >= 2 else { return nil }
        if isCurrentlyMirrored { return .mirror }

        let anchor = displays.first(where: { $0.isBuiltin }) ?? displays[0]
        guard let ext = displays.first(where: { $0.id != anchor.id }) else { return nil }

        let dx = ext.bounds.midX - anchor.bounds.midX
        let dy = ext.bounds.midY - anchor.bounds.midY

        if abs(dx) >= abs(dy) {
            return dx < 0 ? .externalLeft : .externalRight
        } else {
            return dy < 0 ? .externalTop : .externalBottom
        }
    }

    // MARK: - Custom Presets

    func saveCurrentAsPreset(named rawName: String) {
        refreshDisplays()
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showStatus("请输入预设名称", isError: true)
            return
        }
        guard !displays.isEmpty else {
            showStatus("未检测到可用显示器", isError: true)
            return
        }

        let idToKey = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0.fingerprint.key) })

        let entries = displays.map { d in
            SavedDisplayEntry(
                fingerprint: d.fingerprint,
                name: d.name,
                originX: Int32(d.bounds.origin.x.rounded()),
                originY: Int32(d.bounds.origin.y.rounded()),
                width: Double(d.bounds.width),
                height: Double(d.bounds.height),
                isMain: d.isMain,
                mirrorMasterKey: d.mirrorMasterID.flatMap { idToKey[$0] }
            )
        }

        if let existingIdx = presets.firstIndex(where: { $0.name == trimmed }) {
            presets[existingIdx].entries = entries
            presets[existingIdx].createdAt = Date()
            showStatus("已更新预设「\(trimmed)」", isError: false)
        } else {
            let preset = SavedLayoutPreset(
                id: UUID(),
                name: trimmed,
                createdAt: Date(),
                entries: entries
            )
            presets.insert(preset, at: 0)
            showStatus("已保存预设「\(trimmed)」", isError: false)
        }

        persistPresets()
    }

    func applyPreset(_ preset: SavedLayoutPreset) {
        refreshDisplays()
        guard !displays.isEmpty else {
            showStatus("未检测到可用显示器", isError: true)
            return
        }

        // Match saved entries to currently online displays by fingerprint key, then fallback to builtin flag
        var matched: [(display: DisplayInfo, entry: SavedDisplayEntry)] = []
        var usedDisplayIDs = Set<CGDirectDisplayID>()

        for entry in preset.entries {
            if let exact = displays.first(where: { $0.fingerprint.key == entry.fingerprint.key && !usedDisplayIDs.contains($0.id) }) {
                matched.append((exact, entry))
                usedDisplayIDs.insert(exact.id)
            } else if let sameHardware = displays.first(where: {
                $0.fingerprint.vendorNumber == entry.fingerprint.vendorNumber &&
                $0.fingerprint.modelNumber == entry.fingerprint.modelNumber &&
                $0.fingerprint.isBuiltin == entry.fingerprint.isBuiltin &&
                !usedDisplayIDs.contains($0.id)
            }) {
                matched.append((sameHardware, entry))
                usedDisplayIDs.insert(sameHardware.id)
            }
        }

        guard !matched.isEmpty else {
            showStatus("当前连接的显示器与预设「\(preset.name)」不匹配", isError: true)
            return
        }

        var config: CGDisplayConfigRef?
        let beginErr = CGBeginDisplayConfiguration(&config)
        guard beginErr == .success, let config else {
            showStatus("无法初始化显示器配置 (错误码 \(beginErr.rawValue))", isError: true)
            return
        }

        // Clear all mirroring first
        for d in displays {
            CGConfigureDisplayMirrorOfDisplay(config, d.id, kCGNullDirectDisplay)
        }

        let keyToDisplayID = Dictionary(uniqueKeysWithValues: matched.map { ($0.entry.fingerprint.key, $0.display.id) })

        // Apply mirror relationships if any
        for item in matched {
            if let masterKey = item.entry.mirrorMasterKey,
               let masterID = keyToDisplayID[masterKey],
               masterID != item.display.id {
                CGConfigureDisplayMirrorOfDisplay(config, item.display.id, masterID)
            }
        }

        // Apply origins for non-mirrored displays
        for item in matched where item.entry.mirrorMasterKey == nil {
            CGConfigureDisplayOrigin(config, item.display.id, item.entry.originX, item.entry.originY)
        }

        let completeErr = CGCompleteDisplayConfiguration(config, .permanently)
        if completeErr == .success {
            showStatus("已恢复预设「\(preset.name)」", isError: false)
            schedulePostApplyRefresh()
        } else {
            CGCancelDisplayConfiguration(config)
            showStatus("恢复预设失败 (错误码 \(completeErr.rawValue))", isError: true)
        }
    }

    func deletePreset(_ preset: SavedLayoutPreset) {
        presets.removeAll { $0.id == preset.id }
        persistPresets()
        showStatus("已删除预设「\(preset.name)」", isError: false)
    }

    func isPresetActive(_ preset: SavedLayoutPreset) -> Bool {
        guard displays.count == preset.entries.count else { return false }
        let byKey = Dictionary(uniqueKeysWithValues: displays.map { ($0.fingerprint.key, $0) })
        let idToKey = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0.fingerprint.key) })

        for entry in preset.entries {
            guard let current = byKey[entry.fingerprint.key] else { return false }
            let currentMirrorKey = current.mirrorMasterID.flatMap { idToKey[$0] }
            if currentMirrorKey != entry.mirrorMasterKey { return false }
            if entry.mirrorMasterKey == nil {
                let dx = abs(Int32(current.bounds.origin.x.rounded()) - entry.originX)
                let dy = abs(Int32(current.bounds.origin.y.rounded()) - entry.originY)
                if dx > 4 || dy > 4 { return false }
            }
        }
        return true
    }

    // MARK: - System Utilities

    func openSystemDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func refreshLaunchAtLoginState() {
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginState()
            showStatus(enabled ? "已开启开机自启动" : "已关闭开机自启动", isError: false)
        } catch {
            refreshLaunchAtLoginState()
            showStatus("自启动设置需将 App 放入「应用程序」文件夹后生效", isError: true)
        }
    }

    // MARK: - Persistence & Helpers

    private func loadPresets() {
        if let data = UserDefaults.standard.data(forKey: presetsStorageKey),
           let decoded = try? JSONDecoder().decode([SavedLayoutPreset].self, from: data) {
            presets = decoded
            return
        }

        // One-time migration from legacy bundle identifier if present
        if let legacyDefaults = UserDefaults(suiteName: "com.local.displaylayoutswitcher"),
           let legacyData = legacyDefaults.data(forKey: presetsStorageKey),
           let decoded = try? JSONDecoder().decode([SavedLayoutPreset].self, from: legacyData) {
            presets = decoded
            persistPresets()
            return
        }

        presets = []
    }

    private func persistPresets() {
        if let data = try? JSONEncoder().encode(presets) {
            UserDefaults.standard.set(data, forKey: presetsStorageKey)
        }
    }

    private func schedulePostApplyRefresh() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            self.refreshDisplays()
        }
    }

    private func showStatus(_ message: String, isError: Bool) {
        statusMessage = message
        isErrorStatus = isError
        clearStatusTask?.cancel()
        clearStatusTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled {
                self.statusMessage = nil
            }
        }
    }
}
