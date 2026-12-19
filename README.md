# Launcher

A minimalist, blazing-fast launcher. Built natively for macOS with zero animation overhead.

- `Cmd + Space` — Open apps, evaluate math, tile the front window
- `Cmd + Shift + V` — Open clipboard history

![](figs/launcher.gif)

## Features

### App Search
Fuzzy matching on app names. Apps you launch often rank higher.

### Quick Math
Type an expression; press `Enter` to copy the result.

| Input | Result |
|---|---|
| `1,200 × 1.05` | `1260` |
| `12 x 3` | `36` |
| `1.5e3 ÷ 4` | `375` |
| `(3 + 4) ^ 2 / 7` | `7` |
| `17 % 5` (remainder) | `2` |
| `2 * pi * 3` | `18.8495559215` |
| `sqrt(2) * 10` | `14.1421356237` |
| `sin(pi / 6)` | `0.5` |
| `ln(e^3)` | `3` |
| `log(1000)` | `3` |
| `log2(1024)` | `10` |
| `round(2.6) + floor(-1.5)` | `1` |
| `0.1 + 0.2` | `0.3` |

Supported Operators: `+ - * / % ^ ( )`, `×` / `x` / `÷`. Constants: `pi`, `e`.
Supported Functions: `sqrt abs ln log log2 sin cos tan floor ceil round`.

### Window Tiling
9 tiling modes to organize your screen (macOS 15+):
- Fill (`full` / `fill`)
- Top / Bottom (`up` / `top`, `down` / `bottom`)
- Left / Right (`left`, `right`)
- Corners (`upleft`, `upright`, `downleft`, `downright`)

![](figs/windows.gif)

### Clipboard History
- `Cmd + Shift + V` — Open clipboard history
- `Cmd + S` — Save the selected image to a file (Finder's current folder if Finder is in front, else `~/Downloads`)
- Search `"clear clipboard history"` — Wipe all saved history

## Installation

Requires macOS 14+ (window tiling needs macOS 15).

```sh
brew install --cask 9zxu/tap/launcher
```

Or build from source (needs the Xcode Command Line Tools):

```sh
scripts/install.sh
```

Then:
- Free `Cmd + Space`: turn off Spotlight's shortcut in System Settings › Keyboard › Keyboard Shortcuts › Spotlight.
- Grant **Accessibility** in System Settings › Privacy & Security, needed for window tiling and pasting a clipboard entry.
  The Homebrew build is ad-hoc signed, so macOS may drop this grant after each upgrade; grant it again if tiling stops working.

## License

[GPL-3.0](LICENSE)
