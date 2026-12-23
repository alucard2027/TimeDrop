<div align="center">

<img src="TimeDrop/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" height="128" alt="Time Drop App Icon" />

# Time Drop

**A minimal native macOS menu bar pull-down timer.**

Hold the menu bar icon and pull down to set a countdown effortlessly.

<p>
  <img src="https://img.shields.io/badge/macOS-26.0%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/Swift-6.4%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.4+" />
  <img src="https://img.shields.io/badge/Arch-Universal%20(arm64%20%7C%20x86__64)-4A90E2?style=flat-square" alt="Universal Binary" />
  <img src="https://img.shields.io/badge/License-MIT-34C759?style=flat-square" alt="MIT License" />
</p>

**English** · [简体中文](README.zh-CN.md)

</div>

---

## Features

- **Pull-Down Gesture**: Drag down directly from the menu bar icon to summon a glowing tether and dial, snapping smoothly from 1 minute up to 12 hours.
- **Two Dial Styles**: Switch between **Classic Dial** (native Liquid Glass lens) and **Soft Card** (neumorphic waveform card).
- **Appearance Modes**: Supports **System / Light / Dark** modes, keeping the dial, completion card, and preferences seamlessly in sync.
- **Tactile Sound Effects**: Built-in synthesized clockwork ticks and curated completion chimes with live preview in Preferences.
- **Completion Alert**: Borderless floating card with confetti burst, multi-screen aware positioning, drag support, and `ESC` / `⌘W` dismissal.
- **Low Energy Footprint**: Observation-driven menu bar updates (`@Observable`) with zero idle refresh timers; adaptive polling (30Hz idle / 60Hz dragging).
- **Launch at Login & Recovery**: Uses `SMAppService` for launch at login and keeps wall-clock accuracy across app restarts and Mac sleep/wake cycles.

## Install & Run

1. Download the latest **`TimeDrop-*-universal.dmg`** (or `.zip`) from [Releases](https://github.com/alucard2027/TimeDrop/releases).
2. Drag **`Time Drop.app`** into **Applications** (`/Applications`).
3. **First launch (Ad-hoc signed)**: This app is ad-hoc signed without Apple notarization. If macOS blocks it on the first open:
   - Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**; **or**
   - Run the following command in Terminal once:
     ```bash
     xattr -cr "/Applications/Time Drop.app"
     ```
4. **Usage**:
   - Hold the **timer icon** in the menu bar and **pull down** to set a duration (1 min – 12 hours). Release to start; pull back up or press `ESC` to cancel.
   - Right-click the menu bar icon to **Pause / Resume**, **Cancel**, open **Preferences**, or **Quit**.

## Requirements

- **OS**: macOS 26.0 or later (tailored for macOS 27)
- **Architecture**: Universal Binary (`arm64 + x86_64`, runs natively on both Apple Silicon and Intel Macs)
- **Toolchain**: Xcode 27.3+ (Swift 6.4+; macOS 27-only APIs are guarded with `#if compiler(>=6.3)` for Xcode 26 SDK compatibility)
- **Optional**: `xcodegen` (if installed, the build script regenerates the `.xcodeproj` from `project.yml` automatically)

## Build & Run

Build artifacts are stored in the global `~/Library/Developer/Xcode/DerivedData` directory—keeping the repository clean with zero local build clutter:

```bash
git clone https://github.com/alucard2027/TimeDrop.git
cd TimeDrop
./build_and_run.sh
```

The script automatically:
1. Detects the active Xcode (`DEVELOPER_DIR` → `xcode-select -p` → `Xcode.app` → `Xcode-beta.app`);
2. Builds the `Release` Universal Binary (`arm64 + x86_64`);
3. Closes any running instance and installs the app to `/Applications/Time Drop.app`;
4. Applies Ad-hoc code signing and launches the app.

## Project Structure

```text
TimeDrop/
├── TimeDropApp.swift                  # App entry point (menu-bar-only, no main window)
├── AppDelegate.swift                  # Lifecycle, appearance mode, and notification setup
├── Core/
│   ├── DragDistanceMapper.swift       # Pull distance to duration & snapping logic
│   ├── SoundManager.swift             # Synthesized clockwork & cached system sounds
│   └── TimerManager.swift             # Core countdown engine & wall-clock sync
├── StatusBar/
│   ├── StatusBarController.swift      # Status item, pull gesture tracking & context menu
│   ├── DragOverlayController.swift    # Full-screen pull tether overlay controller
│   ├── CompletionWindowController.swift # Multi-screen completion card controller
│   └── SettingsWindowController.swift # Borderless Preferences panel controller
├── Views/
│   ├── DragOverlayView.swift          # Dial views, appearance mode & shared palette
│   ├── CompletionView.swift           # Completion card & confetti burst animation
│   └── SettingsView.swift             # Preferences UI
└── Resources/
    ├── Info.plist
    └── Assets.xcassets
docs/                                  # Architecture & fix delivery reports (Chinese)
```

## License

Released under the [MIT License](LICENSE).
