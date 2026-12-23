# Screenly

[中文](#中文) | [English](#english)

---

## 中文

**Screenly** 是一个轻量级原生 macOS 菜单栏应用，无需额外辅助功能权限，点击顶部菜单栏图标即可一键切换多台外接显示器的排列方式或恢复自定义屏幕布局预设。

### 主要功能

- **顶部菜单栏常驻**：运行后顶部菜单栏会出现双屏图标（不占 Dock 栏），点击弹出可视化面板。
- **实时屏幕预览图（支持双击切换主屏）**：仿照 macOS 系统「排列显示器」风格，直接展示各台显示器的当前桌面壁纸、相对位置、分辨率、白色主屏菜单栏条及镜像状态；双击预览图中的任意屏幕即可直接将其设为主屏幕。
- **6 种快捷一键切换**：`外接在左`、`外接在右`、`外接在上`、`外接在下`、`镜像显示`、`切换主屏`。
- **自定义场景预设（带布局预览小图标）**：在系统设置中微调好任意位置后，点右上角「保存当前排列」起名保存（如“办公桌”、“会议室”），每条预设都会自动生成对应的屏幕排列预览缩略小图标，之后点一下即可精准还原。
- **开机自启动 & 系统设置直达**：面板底部可快速打开 macOS 显示器设置，将 App 拖入 `/Applications` 后即可勾选开机自启动。

### 使用方式

1. 在访达中打开 `/Users/wyattsun/Documents/mac屏幕排列`，直接双击 **`Screenly.app`** 即可启动。
2. 如需长期使用，直接将 **`Screenly.app`** 拖进「应用程序」（`/Applications`）文件夹即可，随后可在面板底部勾选「开机自启动」。

### 重新编译打包

```zsh
chmod +x build_app.sh
./build_app.sh
```

编译完成后会在当前目录生成已签名的 `Screenly.app`。

---

## English

**Screenly** is a lightweight native macOS menu bar app for switching multi-monitor display arrangements and restoring custom screen layout presets with a single click—no Accessibility permissions required.

### Key Features

- **Menu Bar Resident**: Lives quietly in the macOS menu bar with a dual-display icon (no Dock icon); click it to open a clean visual control popover.
- **Live Display Preview (Double-Click to Set Primary)**: Styled after macOS System Settings' Display Arrangement, showing each display's live desktop wallpaper, relative position, resolution, primary menu bar strip, and mirror status; double-click any screen in the preview to make it the primary display.
- **6 One-Click Quick Layouts**: `External Left`, `External Right`, `External Top`, `External Bottom`, `Mirror Displays`, and `Swap Primary Display`.
- **Custom Scene Presets (with Layout Thumbnail Icons)**: Fine-tune any monitor arrangement in System Settings, click **Save Current Layout** to name and store it (e.g., *Office Desk*, *Meeting Room*), and restore it with one click. Each saved preset automatically displays a miniature preview icon matching its exact screen arrangement.
- **Launch at Login & Quick System Settings**: Open macOS Display Settings directly from the footer, and enable **Launch at Login** after moving the app into `/Applications`.

### How to Use

1. Open `/Users/wyattsun/Documents/mac屏幕排列` in Finder and double-click **`Screenly.app`** to launch.
2. For daily use, drag **`Screenly.app`** into the `/Applications` folder, then enable **Launch at Login** at the bottom of the popover.

### Build from Source

```zsh
chmod +x build_app.sh
./build_app.sh
```

This compiles the release binary and packages a signed `Screenly.app` bundle in the project directory.
