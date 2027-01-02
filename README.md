<div align="center">

<img src="Resources/AppIcon-1024.png" width="128" alt="Trackpad Rotator icon">

# Trackpad Rotator

**Turn the trackpad. Keep your gestures.**

Use a Magic Trackpad turned 90°, 180° or 270°, and the pointer, scrolling and swipes still follow your fingers.<br>
A native macOS menu bar app, built with SwiftUI.

[![Latest release](https://img.shields.io/github/v/release/lazycatlabs/trackpad_rotator?label=release&color=0A84FF)](https://github.com/lazycatlabs/trackpad_rotator/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/lazycatlabs/trackpad_rotator/total?label=downloads&color=34C759)](https://github.com/lazycatlabs/trackpad_rotator/releases)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI + Observation](https://img.shields.io/badge/SwiftUI-Observation-0A84FF)
![Xcode](https://img.shields.io/badge/Xcode-ready-147EFB?logo=xcode&logoColor=white)

[**Download for Mac**](https://github.com/lazycatlabs/trackpad_rotator/releases/latest) · [Features](#features) · [Install](#install) · [Permissions](#permissions) · [How it works](#how-it-works) · [FAQ](#faq) · [Development](#development)

<br>

<img src="docs/demo.gif" alt="A Magic Trackpad turned 90°, with the pointer path drawn with and without Trackpad Rotator" width="608">

<sub>Trackpad turned 90°: the pink pointer is what macOS does on its own, the white one is with Trackpad Rotator.</sub>

</div>

## Features

**Every gesture, in your frame, not the trackpad's.**

<img src="docs/menu-bar.png" align="right" width="340" alt="The menu bar panel: on/off switch, orientation, touch point axes, remap toggles and speed sliders">

| | |
| --- | --- |
| 🖱️ **Pointer** | Move your finger "up" and the cursor goes up, whichever way the pad is turned. Distance still follows macOS's own tracking speed, times an optional multiplier. |
| 📜 **Two-finger scroll** | Scrolling follows your fingers too, including momentum, and respects Natural scrolling. |
| ↔️ **Swipe between pages** | Sideways swipes go back and forward in Safari, Finder and other apps. |
| 🔔 **Notification Center** | Two fingers left from *your* right edge open Notification Center. |
| 🔆 **Edge sliders** | Slide one finger along an edge to change something. Pick an action for each of *your* left, right, top and bottom edges: brightness, volume, keyboard brightness, microphone level, previous/next track, seeking in a video, zoom, switch tabs, switch apps, undo/redo or your own shortcuts. By default left is brightness and right is volume, with optional finer steps. Each step gives a haptic tick, which can be light, medium, strong or off. Microphone steps only tick when the level changes, so not at the end of its range. Turn it on for the built-in trackpad, the Magic Trackpad, or both: each has its own actions, area widths, speeds, directions, fine steps and haptic strength, so left can be brightness on one and zoom on the other. Set how far in from each edge a slide can start, from 4 to 20 mm: the touch preview shows the areas to scale and lights one up while your finger is in it. Or click an edge in the touch preview to set it up right there. The button after the width makes that edge slower or faster and can reverse its direction. Add an app to give it edges of its own, used while it's in front: the bottom edge can seek in a video editor and zoom in an image editor. Want nothing else? **Only use the edge sliders** leaves the pointer, scrolling and swipes to macOS. |
| 👆 **Double tap in a corner** | Tap twice with one finger in one of *your* four corners to mute, play or pause, press your own shortcut or open an app. Every corner is off until you pick an action, and the built-in trackpad and the Magic Trackpad each have their own. The touch preview shows where a tap counts in orange, next to the edge sliders' areas, and lights it up while your finger is in it. |
| 🪟 **Three- and four-finger swipes** | Mission Control, App Exposé and switching Spaces are turned to match. What each one does is still up to System Settings → Trackpad. |
| 🎯 **Only the trackpad** | External Magic Trackpads only by default, or all trackpads. A mouse is never touched. |

<br clear="right">

The **Touch Preview** window shows your fingers twice: as the trackpad reports them and after your orientation. When the right side moves the way your hand does, you're set. Swap X/Y and invert either axis for unusual setups.

<p align="center">
  <img src="docs/touch-preview.png" alt="The Touch Preview window: the raw pad on the left, the mapped pad on the right, orientation and axis controls" width="860">
</p>

> [!TIP]
> Every remap (pointer, scroll, page swipes, Notification Center, three/four-finger swipes) has its own toggle in the menu bar panel, plus speed sliders for pointer and scroll in 0.01 steps.

## Install

Requires macOS 14 Sonoma or later.

**Homebrew**

```bash
brew install --cask lazycatlabs/tap/trackpad-rotator
```

**Or download the DMG** from [Releases](https://github.com/lazycatlabs/trackpad_rotator/releases/latest), open it and drag **Trackpad Rotator** to Applications. A zip of the same app is there too.

Trackpad Rotator is signed with Developer ID and notarized by Apple, so it opens like any other app.

**Updating:** open the settings window's **About** tab and click **Update & Relaunch**. The app downloads the new version, checks its signature, replaces itself and reopens. (Versions up to 1.6.0 open the download page instead.)

> [!NOTE]
> **Upgrading from 1.3.0 or earlier.** 1.4.0 has a new bundle identifier. Your settings carry over, but macOS treats
> it as a new app: grant **Accessibility** and **Input Monitoring** again, and remove the old *Trackpad Rotator* entries
> from those lists in **System Settings → Privacy & Security**.

When the app runs from `/Applications` for the first time, it turns on **Launch at login**. You can turn that off in the settings window.

<details>
<summary><b>Build from source</b></summary>

**With Xcode**

```bash
open TrackpadRotator.xcodeproj
```

Choose the **TrackpadRotator** scheme and press **⌘R**. To install, use **Product → Archive → Distribute App → Copy App**, and put the app in `/Applications`. ⌘R runs a Debug build, which has its own bundle identifier and can't update itself; use the **Download** link there.

**Or from the command line** (no Xcode project needed)

```bash
./build.sh
```

```bash
cp -R "build/Trackpad Rotator.app" /Applications/
```

</details>

## Permissions

Trackpad Rotator needs two permissions. The tutorial that opens on first launch walks you through them (reopen it any time from the settings window's **About** tab):

| Permission | Why |
| --- | --- |
| **Accessibility** | Move the pointer and rewrite scroll and gesture events |
| **Input Monitoring** | Read raw finger data from the trackpad |

The **Permissions** section, in both the menu bar panel and the settings window, shows whether each one is granted and has a **Request** button.

> [!NOTE]
> macOS shows each permission prompt only once. After that, **Request** opens the right pane in **System Settings → Privacy & Security**.

> [!IMPORTANT]
> Permissions are tied to the code signature. Build with the same signing identity every time, or macOS forgets the grants after each rebuild.

## How it works

```mermaid
flowchart LR
    T([Magic Trackpad]) -->|raw finger frames| M[TouchMonitor<br><sub>which pad, finger travel</sub>]
    T -->|pointer, scroll, gestures| E[Event taps]
    M --> E
    C[Settings<br><sub>orientation, toggles, speed</sub>] --> E
    E -->|turned into your frame| O([macOS & apps])
```

1. `MultitouchSupport.framework` streams raw finger frames, so the app knows which trackpad is touched and which way your fingers moved.
2. Event taps catch the pointer, scroll and gesture events macOS makes from the trackpad.
3. Each event's direction is replaced with the finger travel turned by your orientation, then it is passed on.

<details>
<summary><b>Each gesture in detail</b></summary>

- **Pointer** (HID-level tap): macOS's own delta (so tracking speed and acceleration still apply) is turned by the orientation and multiplied by the pointer speed. Only events from the target trackpad are remapped. From the moment a finger lands, the cursor is detached from the hardware (`CGAssociateMouseAndMouseCursorPosition`) and placed with `CGWarpMouseCursorPosition`. macOS adds each warp to the next event's delta, in whole pixels, so that jump is taken back out first; otherwise every move would feed the next.
- **Scroll** (session-level tap): direction comes from finger travel turned by the orientation, with momentum keeping the last direction and Natural scrolling respected.
- **Swipe between pages**: AppKit decides on more than the scroll deltas, so the tap also turns the undocumented raw deltas, the companion gesture events, the `IOHIDEvent` attached to each event (via private SkyLight/IOKit calls) and the finger positions in the touch events.
- **Notification Center** (`EdgeSwipe.swift`): macOS looks for its edge swipe on the pad's own right edge, so the app recognises "two fingers left from your right edge" itself, opens Notification Center through its accessibility action and drops that scroll.
- **Edge sliders** (`EdgeSlider.swift`, `EdgeKeys.swift`): one finger that lands within 8 mm of one of your edges (each edge's width can be set from 4 to 20 mm) and then moves mostly along it becomes a slider, if that edge has an action on that trackpad. In a corner, the direction decides which edge it is. Up and right are more, unless you reverse the edge. Every step presses that action's key once (every 5 mm for volume, brightness and microphone level, 2.5 mm with fine steps, 10 mm for seeking, switching apps and shortcuts, 25 mm for tracks; twice that when the edge is set to slow, half when fast), with a haptic tick on Force Touch trackpads (sent straight to the trackpad, because macOS drops some of the ticks sent through its public API), and the pointer stays still while it slides. A move away from the edge is an ordinary pointer move. While an app with edges of its own is in front, a slide uses those instead; every other app uses the trackpad's normal edges. The app is recognised by its bundle identifier, and a slide keeps the edges it started with if another app comes to the front. Fine steps and haptics are the same in every app. Seeking presses ← and →, so it works in players that skip with the arrow keys, such as YouTube. Switching apps holds ⌘ from the first step until the slide ends, which keeps macOS's app switcher open: each step presses Tab, and lifting the finger opens the app you stopped on. The slide also ends when a second finger lands, when the edge's settings change, or when the trackpad hasn't sent anything for a second. Brightness keys reach the built-in display and Apple displays only. The microphone's level has no key, so the app sets it through Core Audio (`MicrophoneLevel.swift`) on the microphone macOS is using, in steps of 1/16 of its range, or 1/64 with fine steps. Such a step only ticks when the level changed: not at either end of the range, and not when a fine step is too small for the microphone. It never records, so it doesn't need the Microphone permission. Some microphones, such as virtual ones or an iPhone's, have no level control: sliding does nothing there, and the settings say so.
- **Double tap in a corner** (`CornerTap.swift`, `EdgeKeys.swift`): two one-finger taps within 15 mm of the same one of your corners. Each tap lasts at most 0.3 s, the second starts within 0.35 s after the finger lifts from the first, and the finger moves less than 3 mm, which is less than an edge slider needs to start, so a slide from a corner still slides. A second finger, a longer press or a tap elsewhere starts over. The haptic tick follows that trackpad's edge slider setting. It works without any remapping, as long as the app is enabled.
- **Three- and four-finger swipes** (`DockSwipe.swift`, HID-level tap): macOS recognises them on the pad's own axes and sends the Dock a "dock swipe" event with an axis and a progress. The tap turns those (and the attached `IOHIDEvent`, which is what the Dock acts on) into your frame. What each swipe does is still decided by System Settings → Trackpad → More Gestures.

</details>

## Limitations

- Pinch and rotate aren't touched; they don't depend on orientation.
- With **Tap to click** on in System Settings, macOS may also click where the pointer is when you double tap a corner. The app leaves those clicks alone: the first one arrives before a second tap can be expected, so holding it back would delay or lose ordinary taps.
- macOS still opens Notification Center from the pad's own right edge, wherever that edge now is.

> [!WARNING]
> The app relies on private frameworks and undocumented event fields, which may change in future macOS releases. If they do, swipe between pages and the three/four-finger swipes are the first things to stop working.

## FAQ

<details>
<summary><b>Does it work with the MacBook's built-in trackpad?</b></summary>

Yes. In the settings window, under **Apply to**, choose **All trackpads (incl. built-in)**. The default is external trackpads only.

</details>

<details>
<summary><b>The pointer goes the wrong way. What do I do?</b></summary>

Open **Touch Preview & Settings…** from the menu bar, put a finger on the trackpad and pick the orientation that makes the dot on the right move the way your finger does. If it's still off, use **Swap X ↔ Y** or **Invert X/Y**, or **Reset X/Y** to start over.

</details>

<details>
<summary><b>It stopped working after I rebuilt the app.</b></summary>

macOS ties permissions to the code signature. Rebuild with the same signing identity, or remove Trackpad Rotator from **Accessibility** and **Input Monitoring** in System Settings and grant it again.

</details>

<details>
<summary><b>Does it collect any data?</b></summary>

No. There are no analytics and no accounts. The app only contacts GitHub, to check for updates and download the ones you install. Finger data is only used in memory to remap events.

</details>

## Development

You'll need Xcode 16 or later. The app is built in the Swift 6 language mode with strict concurrency, and the project uses synchronized folders, so new files in `Sources/` are picked up automatically.

```bash
git clone https://github.com/lazycatlabs/trackpad_rotator.git
```

```bash
cd trackpad_rotator && open TrackpadRotator.xcodeproj
```

Or build without opening Xcode:

```bash
xcodebuild -project TrackpadRotator.xcodeproj -scheme TrackpadRotator build
```

<details>
<summary><b>Signing</b></summary>

- **Xcode**: the target uses automatic signing with the project owner's team. Contributors should pick their own team under *Signing & Capabilities*.
- **`build.sh`**: signs with the first "Apple Development: Mudassir" identity. Set `SIGN_IDENTITY` to use another one; without an identity it falls back to ad-hoc signing, which loses permissions on every rebuild.

</details>

<details>
<summary><b>Project layout</b></summary>

The UI is SwiftUI with MVVM: **Views → ViewModels → Repositories → Engine**. Views never call the engine or system APIs directly. ViewModels are `@MainActor @Observable` classes, passed down with `.environment(_:)`.

```
Sources/
  App.swift              @main: menu bar extra and settings window
  Models/                AxisTransform (rotation + swap/invert) and EngineConfig
  Repositories/
    SettingsRepository   UserDefaults, launch at login, the config snapshot the engine reads
    PermissionsRepository  Accessibility / Input Monitoring checks, prompts, Settings links
    TrackpadRepository   The UI's only entry point into the engine
    AppsRepository       The apps that can get edge sliders of their own
  ViewModels/            StatusViewModel (permissions, tap, devices) and SettingsViewModel
  Views/                 Menu bar panel, settings window, touch preview, shared controls
  Engine/
    MTBridge.c           Loads the private MultitouchSupport.framework with dlopen
    TouchMonitor.swift   Which device is touched, finger centroid travel (mm)
    EventTap.swift       Pointer, scroll and page-swipe remapping
    EdgeSwipe.swift      Notification Center swipe
    EdgeSlider.swift     Recognises a slide along one of your edges
    CornerTap.swift      Recognises a double tap in one of your corners
    EdgeKeys.swift       Presses the key for each step of a slide, or runs a corner's action
    MicrophoneLevel.swift  Sets the input level, which has no key
    DockSwipe.swift      Three- and four-finger swipes
    HIDEvent.swift       Reads and rewrites the IOHIDEvent attached to a CGEvent
TrackpadRotator.xcodeproj  Xcode project
build.sh                 swiftc build, no Xcode project needed
Scripts/                 App icon generator, notarized release build (release.sh)
docs/                    README images, captured from the landing page
```

</details>

<details>
<summary><b>Diagnostics</b></summary>

Logs go to the `com.lazycatlabs.trackpadrotator` subsystem:

```bash
/usr/bin/log show --last 5m --predicate 'subsystem == "com.lazycatlabs.trackpadrotator"'
```

Use the full path in zsh, where `log` is a shell builtin. A per-gesture scroll summary is logged at debug level; add `--debug` to see it.

</details>

<details>
<summary><b>App icon</b></summary>

```bash
./Scripts/make-icon.sh
```

Writes `Resources/AppIcon.icns` and `Resources/AppIcon-1024.png`. `build.sh` runs it automatically when the `.icns` is missing.

</details>

The landing page lives in a separate project (`~/Workspace/Web/trackpadrotator.lazycatlabs`).
