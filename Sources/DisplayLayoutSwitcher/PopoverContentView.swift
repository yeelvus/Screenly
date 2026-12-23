import SwiftUI

struct PopoverContentView: View {
    @ObservedObject var manager: DisplayManager

    private let gridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            DisplayPreviewView(
                displays: manager.displays,
                wallpapers: manager.displayWallpapers,
                isMirrored: manager.isCurrentlyMirrored,
                hoveredDisplayID: manager.hoveredDisplayID,
                onHoverDisplay: { id, hovering in
                    if hovering {
                        manager.hoveredDisplayID = id
                    } else if manager.hoveredDisplayID == id {
                        manager.hoveredDisplayID = nil
                    }
                },
                onDoubleClickDisplay: { id in
                    manager.setMainDisplay(id)
                }
            )

            if !manager.hasMultipleDisplays {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text("当前仅检测到 \(manager.displays.count) 台显示器，连接外接屏幕后即可一键切换排列")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 2)
            }

            quickLayoutsSection
            Divider()
            customPresetsSection

            if let status = manager.statusMessage {
                statusBanner(status, isError: manager.isErrorStatus)
            }

            Divider()
            footerSection
        }
        .padding(14)
        .frame(width: 340)
        .onAppear {
            manager.refreshDisplays()
            manager.refreshLaunchAtLoginState()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: "display.2")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("Screenly")
                    .font(.headline)
            }

            Spacer()

            Text("\(manager.displays.count) 台屏幕")
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.secondary.opacity(0.14), in: Capsule())
                .foregroundStyle(.secondary)

            Button {
                manager.refreshDisplays()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help("刷新显示器状态")
        }
    }

    // MARK: - Quick Layouts

    private var quickLayoutsSection: some View {
        let activeMode = manager.activeQuickLayout()

        return VStack(alignment: .leading, spacing: 8) {
            Text("快捷排列方式")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(QuickLayoutMode.allCases) { mode in
                    let isSelected = (activeMode == mode)
                    QuickLayoutButton(
                        mode: mode,
                        isSelected: isSelected,
                        isEnabled: manager.hasMultipleDisplays,
                        isHovering: manager.hoveredMode == mode,
                        onHoverChange: { hovering in
                            if hovering {
                                manager.hoveredMode = mode
                            } else if manager.hoveredMode == mode {
                                manager.hoveredMode = nil
                            }
                        }
                    ) {
                        manager.applyQuickLayout(mode)
                    }
                }
            }
        }
    }

    // MARK: - Custom Presets

    private var customPresetsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("自定义场景预设")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        manager.isAddingPreset.toggle()
                        if manager.isAddingPreset {
                            manager.newPresetName = defaultPresetName()
                        }
                    }
                } label: {
                    Label(manager.isAddingPreset ? "取消" : "保存当前排列", systemImage: manager.isAddingPreset ? "xmark" : "plus")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }

            if manager.isAddingPreset {
                HStack(spacing: 6) {
                    TextField("预设名称（如：办公桌、会议室）", text: $manager.newPresetName)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .onSubmit {
                            savePreset()
                        }

                    Button("保存") {
                        savePreset()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(manager.newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if manager.presets.isEmpty {
                Text("在系统设置中调好任意排列后，点击右上角「保存当前排列」，即可在这里一键还原。")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(manager.presets) { preset in
                        PresetRowView(
                            preset: preset,
                            isActive: manager.isPresetActive(preset),
                            isHovering: manager.hoveredPresetID == preset.id,
                            onHoverChange: { hovering in
                                if hovering {
                                    manager.hoveredPresetID = preset.id
                                } else if manager.hoveredPresetID == preset.id {
                                    manager.hoveredPresetID = nil
                                }
                            },
                            onApply: { manager.applyPreset(preset) },
                            onDelete: { manager.deletePreset(preset) }
                        )
                    }
                }
            }
        }
    }

    // MARK: - Status Banner

    private func statusBanner(_ text: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.caption)
            Text(text)
                .font(.caption)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .foregroundStyle(isError ? Color.orange : Color.green)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            (isError ? Color.orange : Color.green).opacity(0.12),
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
    }

    // MARK: - Footer

    private var footerSection: some View {
        VStack(spacing: 8) {
            HStack {
                Toggle("开机自启动", isOn: Binding(
                    get: { manager.launchAtLogin },
                    set: { manager.setLaunchAtLogin($0) }
                ))
                .toggleStyle(.checkbox)
                .font(.caption)
                .foregroundStyle(.secondary)

                Spacer()

                Button {
                    manager.openSystemDisplaySettings()
                } label: {
                    Label("显示器设置", systemImage: "gearshape")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)

                Text("·")
                    .foregroundStyle(.quaternary)

                Button("退出") {
                    NSApplication.shared.terminate(nil)
                }
                .font(.caption)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Helpers

    private func savePreset() {
        manager.saveCurrentAsPreset(named: manager.newPresetName)
        withAnimation(.easeInOut(duration: 0.15)) {
            manager.isAddingPreset = false
            manager.newPresetName = ""
        }
    }

    private func defaultPresetName() -> String {
        if manager.isCurrentlyMirrored {
            return "镜像方案"
        }
        return "方案 \(manager.presets.count + 1)"
    }
}

private struct QuickLayoutButton: View {
    let mode: QuickLayoutMode
    let isSelected: Bool
    let isEnabled: Bool
    let isHovering: Bool
    let onHoverChange: (Bool) -> Void
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: mode.symbolName)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                Text(mode.title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1.0 : 0.45)
        .onHover { hovering in
            onHoverChange(hovering)
        }
        .help(mode.subtitle)
    }

    private var backgroundColor: Color {
        if isSelected {
            return Color.accentColor.opacity(0.15)
        }
        if isHovering && isEnabled {
            return Color.primary.opacity(0.08)
        }
        return Color.primary.opacity(0.04)
    }

    private var borderColor: Color {
        isSelected ? Color.accentColor.opacity(0.8) : Color.primary.opacity(0.08)
    }
}

private struct PresetRowView: View {
    let preset: SavedLayoutPreset
    let isActive: Bool
    let isHovering: Bool
    let onHoverChange: (Bool) -> Void
    let onApply: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onApply) {
                HStack(spacing: 9) {
                    PresetThumbnailView(preset: preset, isActive: isActive)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(preset.name)
                            .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(.primary)
                        Text("\(preset.entries.count) 台屏幕 · \(preset.isMirroredPreset ? "镜像" : "扩展")")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if isActive {
                        Text("当前")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .opacity(isHovering ? 1.0 : 0.35)
            .help("删除预设")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            isHovering ? Color.primary.opacity(0.07) : Color.primary.opacity(0.035),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isActive ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.06), lineWidth: 1)
        )
        .onHover { hovering in
            onHoverChange(hovering)
        }
    }
}
