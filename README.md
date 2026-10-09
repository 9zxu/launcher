# Launcher

A small macOS launcher in native Swift, for personal use.

- **⌘Space**: open apps, evaluate math, place the front window.
- **⌘⇧V**: clipboard history (text and images), newest first.

Return runs the selected row, ↑/↓ move, Esc closes. While an input method is composing (注音 before a
candidate is chosen), the results do not change and Return/↑/↓/Esc go to the input method.

## What each part does

**Apps.** Scans `/Applications`, `/System/Applications`, `~/Applications`, `/System/Library/CoreServices/Applications` (Keychain Access and other system tools; each one folder deep) and Finder,
and rescans when FSEvents reports a change there. An app matches by its display name, bundle name, file name,
and Traditional Chinese name when the app ships one (`系統設定` finds System Settings). Matching is a
case-insensitive subsequence with bonuses for word starts and consecutive letters (`vsc` → Visual Studio Code).
Each launch adds to the app's usage score, which halves every 14 days, in
`~/Library/Application Support/Launcher/usage.json` (override with `LAUNCHER_USAGE`).

**Math.** `+ - * / % ^ ( )`, `×`/`x`/`÷`, digit grouping (`1,000`), exponents (`1.5e3`), `pi`, `e`, and
`sqrt abs ln log log2 sin cos tan floor ceil round`. `%` is the remainder. Return copies the result.
Up to 12 significant digits are shown, so `0.1+0.2` shows `0.3`. The parser is hand-written: `NSExpression`
raises an Objective-C exception on malformed input, which Swift cannot catch.

**Window placement.** `full`/`fill`, `left`, `right`, `up`/`top`, `down`/`bottom`, `upleft`, `upright`,
`downleft`, `downright` press the matching item in the front app's Window › Move & Resize menu (macOS 15+),
so macOS does the layout. Apps without a standard Window menu do not have these items; the launcher beeps.
Titles are matched in English; the halves and Fill are also found by their default fn⌃ shortcut.

**Clipboard.** Polls the pasteboard's change count every 0.5 s (macOS has no change notification).
Text is kept when present; otherwise PNG, JPEG or TIFF bytes. So an image copied together with a string
is recorded as the string (copying an image file in Finder records its name). At most 200 texts and 64 MB of images.
Anything marked `org.nspasteboard.ConcealedType` or `org.nspasteboard.TransientType` (password managers, see
nspasteboard.org) is never recorded. History lives in memory only: it is never written to disk and is gone
when Launcher quits or the Mac restarts. Return puts the entry back on the clipboard and sends ⌘V.
Type to filter texts; `image` or `圖` lists images.

**Launcher commands.** `Quit Launcher`, `Launch at Login`, `Clear Clipboard History`.

## Install

```sh
./scripts/install.sh          # builds, installs ~/Applications/Launcher.app, launches it
```

Needs only the Xcode Command Line Tools.

- ⌘Space must be free: turn off Spotlight's shortcut in System Settings › Keyboard › Keyboard Shortcuts › Spotlight.
- ⌘⇧V must be free: quit any other clipboard manager that uses it.
- Window placement and paste-after-choosing need System Settings › Privacy & Security › **Accessibility**.
  Without it, choosing a clipboard entry still puts it on the clipboard for a manual ⌘V.
  The grant is tied to the code signature, and the default ad-hoc signature changes on every build,
  so the install script signs with `SIGN_ID`, else the `me-dev` identity when the keychain has it.

Hotkeys use Carbon `RegisterEventHotKey`, which needs no permission.

## Layout

Each feature is a library another package can depend on (`.package(path: "../launcher")`).
Cores hold logic and own no global state (hotkeys, timers, windows); providers adapt a core to the search
list; the `Launcher` executable only composes them and owns the hotkeys, the panel and the clipboard timer.

| Target | Role |
|---|---|
| `LauncherCore` | `Item`, `Provider`, `Mode`, fuzzy matching, usage ranking |
| `CalcCore` | expression parser and formatter |
| `WindowCore` | pressing Window › Move & Resize items through the Accessibility API |
| `ClipboardCore` | in-memory clipboard history, ⌘V |
| `HotkeyKit` | Carbon global hotkeys |
| `AppsProvider`, `CalcProvider`, `WindowProvider`, `ClipboardProvider` | search rows for each core |
| `Launcher` | the app |
| `launcher-selftest` | `swift run launcher-selftest` |
| `launcher-bench` | `swift run -c release launcher-bench` |

## Performance

Measured on an Apple Silicon Mac (2560×1664 Retina), release build, 133 installed apps.

Per keystroke, without drawing (`launcher-bench`, median):

| Work | Time |
|---|---|
| search all apps + math, 1 letter | 233 µs |
| search all apps + math, 3+ letters | 64–74 µs |
| evaluate `sqrt(2)*(3+4)^2/7` | 2.7 µs |
| clipboard poll, nothing new | 0.8 µs |
| clipboard poll, new text (200 kept) | 128 µs |
| list or filter 200 clipboard texts | 216–269 µs |
| scan the app folders (launch and on change, off the main thread after launch) | 45 ms |

In the app (`LAUNCHER_BENCH=1 ~/Applications/Launcher.app/Contents/MacOS/Launcher`), through the panel's draw:

| Action | Median | p95 | Max |
|---|---|---|---|
| first show after launch | 30 ms | | |
| show (warm) | 2.1 ms | 3.7 ms | 5.2 ms |
| keystroke + redraw, first time a query is seen | 5.2 ms | 40 ms | 40 ms |
| keystroke + redraw, warm | 6.2 ms | 14.1 ms | 15.6 ms |

Warm keystrokes stay within one 60 Hz frame (16.7 ms). The first time each icon or row layout is drawn
costs more. A `sample` of the keystroke loop shows no single hot frame: the samples are spread across
SwiftUI's AttributeGraph and SwiftUICore.
