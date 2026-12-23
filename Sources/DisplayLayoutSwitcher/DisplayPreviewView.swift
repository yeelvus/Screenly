import AppKit
import SwiftUI

/// Renders a macOS System Settings-style miniature diagram of the current physical display arrangement.
struct DisplayPreviewView: View {
    let displays: [DisplayInfo]
    let wallpapers: [CGDirectDisplayID: NSImage]
    let isMirrored: Bool
    let hoveredDisplayID: CGDirectDisplayID?
    let onHoverDisplay: (CGDirectDisplayID, Bool) -> Void
    let onDoubleClickDisplay: (CGDirectDisplayID) -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )

            if displays.isEmpty {
                Label("未检测到显示器", systemImage: "display.trianglebadge.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isMirrored {
                mirroredDiagram
            } else {
                extendedDiagram
            }

            if displays.count >= 2 && !isMirrored {
                Text("双击屏幕设为主屏")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 152)
    }

    private var mirroredDiagram: some View {
        let primary = displays.first(where: { $0.isMain }) ?? displays[0]
        return ZStack {
            // Back stacked card to visually indicate mirroring
            wallpaperSurface(for: primary.id, isMain: false)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                )
                .opacity(0.75)
                .frame(width: 150, height: 88)
                .offset(x: 9, y: -7)

            // Front main display card
            displayCard(
                displayID: primary.id,
                title: shortName(for: primary),
                subtitle: "镜像中 (\(displays.count) 台屏幕)",
                isMain: true,
                isHovered: false
            )
            .frame(width: 150, height: 88)
            .offset(x: -7, y: 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var extendedDiagram: some View {
        GeometryReader { geo in
            let horizontalPadding: CGFloat = 14
            let topPadding: CGFloat = 12
            let bottomPadding: CGFloat = 20
            let availableW = max(geo.size.width - horizontalPadding * 2, 10)
            let availableH = max(geo.size.height - topPadding - bottomPadding, 10)

            let minX = displays.map { $0.bounds.minX }.min() ?? 0
            let minY = displays.map { $0.bounds.minY }.min() ?? 0
            let maxX = displays.map { $0.bounds.maxX }.max() ?? 100
            let maxY = displays.map { $0.bounds.maxY }.max() ?? 100

            let totalW = max(maxX - minX, 1)
            let totalH = max(maxY - minY, 1)
            let scale = min(availableW / totalW, availableH / totalH)

            let scaledTotalW = totalW * scale
            let scaledTotalH = totalH * scale
            let offsetX = (geo.size.width - scaledTotalW) / 2
            let offsetY = topPadding + (availableH - scaledTotalH) / 2

            ZStack(alignment: .topLeading) {
                ForEach(displays) { display in
                    let w = max(display.bounds.width * scale - 1, 34)
                    let h = max(display.bounds.height * scale - 1, 24)
                    let x = offsetX + (display.bounds.minX - minX) * scale + 0.5
                    let y = offsetY + (display.bounds.minY - minY) * scale + 0.5

                    displayCard(
                        displayID: display.id,
                        title: shortName(for: display),
                        subtitle: display.resolutionLabel,
                        isMain: display.isMain,
                        isHovered: hoveredDisplayID == display.id
                    )
                    .frame(width: w, height: h)
                    .position(x: x + w / 2, y: y + h / 2)
                    .onHover { hovering in
                        onHoverDisplay(display.id, hovering)
                    }
                    .onTapGesture(count: 2) {
                        onDoubleClickDisplay(display.id)
                    }
                    .help(display.isMain ? "\(display.name)（当前主屏幕）" : "双击将「\(display.name)」设为主屏幕")
                }
            }
        }
    }

    @ViewBuilder
    private func wallpaperSurface(for displayID: CGDirectDisplayID, isMain: Bool) -> some View {
        if let image = wallpapers[displayID] {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        } else {
            // macOS-style fallback wallpaper gradient when wallpaper is dynamic video or solid color
            LinearGradient(
                colors: isMain
                    ? [Color(red: 0.20, green: 0.45, blue: 0.85), Color(red: 0.55, green: 0.35, blue: 0.78), Color(red: 0.90, green: 0.52, blue: 0.36)]
                    : [Color(red: 0.26, green: 0.48, blue: 0.78), Color(red: 0.48, green: 0.38, blue: 0.68), Color(red: 0.82, green: 0.54, blue: 0.42)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private func displayCard(
        displayID: CGDirectDisplayID,
        title: String,
        subtitle: String,
        isMain: Bool,
        isHovered: Bool
    ) -> some View {
        GeometryReader { cardGeo in
            ZStack(alignment: .top) {
                wallpaperSurface(for: displayID, isMain: isMain)
                    .frame(width: cardGeo.size.width, height: cardGeo.size.height)
                    .clipped()

                // Subtle bottom scrim so display name & resolution stay crisp on any wallpaper
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.18), Color.black.opacity(0.58)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // macOS System Settings-style translucent white menu bar strip on the primary display
                if isMain {
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(Color.white.opacity(0.86))
                            .frame(height: max(5, min(8, cardGeo.size.height * 0.13)))
                        Rectangle()
                            .fill(Color.black.opacity(0.18))
                            .frame(height: 0.5)
                    }
                }

                // Display label
                VStack(spacing: 0.5) {
                    Spacer(minLength: 0)
                    Text(title)
                        .font(.system(size: cardGeo.size.height < 42 ? 8.5 : 10, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.65), radius: 1.5, x: 0, y: 0.5)
                    if cardGeo.size.height >= 34 {
                        Text(subtitle)
                            .font(.system(size: 8))
                            .lineLimit(1)
                            .foregroundStyle(.white.opacity(0.88))
                            .shadow(color: .black.opacity(0.65), radius: 1.5, x: 0, y: 0.5)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(
                        isMain
                            ? Color.accentColor
                            : (isHovered ? Color.accentColor.opacity(0.75) : Color.black.opacity(0.25)),
                        lineWidth: (isMain || isHovered) ? 1.5 : 0.75
                    )
            )
            .shadow(color: Color.black.opacity(0.16), radius: 2.5, x: 0, y: 1)
        }
    }

    private func shortName(for display: DisplayInfo) -> String {
        if display.isBuiltin {
            return "内置屏幕"
        }
        return display.name
    }
}

/// Compact miniature layout thumbnail icon rendered for each saved preset row.
struct PresetThumbnailView: View {
    let preset: SavedLayoutPreset
    let isActive: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            isActive ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.1),
                            lineWidth: 1
                        )
                )

            if preset.entries.isEmpty {
                Image(systemName: "display")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            } else if preset.isMirroredPreset {
                mirroredThumbnail
            } else {
                extendedThumbnail
            }
        }
        .frame(width: 38, height: 26)
    }

    private var mirroredThumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(Color.secondary.opacity(0.25))
                .overlay(
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.55), lineWidth: 0.8)
                )
                .frame(width: 17, height: 11)
                .offset(x: 3.5, y: -2.5)

            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(isActive ? Color.accentColor.opacity(0.35) : Color.accentColor.opacity(0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 1)
                )
                .frame(width: 17, height: 11)
                .offset(x: -2.5, y: 2)
        }
    }

    private var extendedThumbnail: some View {
        GeometryReader { geo in
            let pad: CGFloat = 3.5
            let availW = max(geo.size.width - pad * 2, 4)
            let availH = max(geo.size.height - pad * 2, 4)

            let rects = preset.entries.map { entry in
                CGRect(
                    x: CGFloat(entry.originX),
                    y: CGFloat(entry.originY),
                    width: entry.effectiveWidth,
                    height: entry.effectiveHeight
                )
            }

            let minX = rects.map { $0.minX }.min() ?? 0
            let minY = rects.map { $0.minY }.min() ?? 0
            let maxX = rects.map { $0.maxX }.max() ?? 100
            let maxY = rects.map { $0.maxY }.max() ?? 100

            let totalW = max(maxX - minX, 1)
            let totalH = max(maxY - minY, 1)
            let scale = min(availW / totalW, availH / totalH)

            let scaledW = totalW * scale
            let scaledH = totalH * scale
            let offsetX = (geo.size.width - scaledW) / 2
            let offsetY = (geo.size.height - scaledH) / 2

            ZStack(alignment: .topLeading) {
                ForEach(Array(preset.entries.enumerated()), id: \.offset) { _, entry in
                    let rawW = entry.effectiveWidth * scale
                    let rawH = entry.effectiveHeight * scale
                    let w = max(rawW - 1, 5)
                    let h = max(rawH - 1, 4)
                    let x = offsetX + (CGFloat(entry.originX) - minX) * scale + 0.5
                    let y = offsetY + (CGFloat(entry.originY) - minY) * scale + 0.5

                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(
                                entry.isMain
                                    ? Color.accentColor.opacity(isActive ? 0.36 : 0.24)
                                    : Color.secondary.opacity(0.22)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .strokeBorder(
                                        entry.isMain ? Color.accentColor : Color.secondary.opacity(0.6),
                                        lineWidth: entry.isMain ? 1 : 0.75
                                    )
                            )

                        if entry.isMain {
                            Rectangle()
                                .fill(Color.accentColor)
                                .frame(height: 1.5)
                                .padding(.horizontal, 1.5)
                                .padding(.top, 1.2)
                        }
                    }
                    .frame(width: w, height: h)
                    .position(x: x + w / 2, y: y + h / 2)
                }
            }
        }
    }
}
