
<p align="center">
  <a href="https://ikemen-engine.github.io/">
    <img src="https://github.com/user-attachments/assets/0dcd7ae1-5c9d-44e1-aa32-9ec4b9ed3952" style="width: 699px; alt="IKEMEN GO Logo"/>
  </a>
</p>

> **Note for Intel Mac users (beterhans fork):** The original author only provides ready-to-use builds for Apple Silicon macOS — no official Intel (x86_64) build exists. The main obstacle is Apple's deprecated OpenGL driver on Intel Macs (e.g. Intel UHD 630), which is buggy and can crash the engine's default OpenGL 3.3 renderer. This `beterhans` fork will try to provide Intel macOS builds as long as we can: on macOS, fresh configs now default to **Vulkan 1.3** (via bundled MoltenVK), which bypasses the broken OpenGL driver and runs stably on Intel hardware.

Ikemen GO is an open source fighting game engine that supports resources from the [M.U.G.E.N](https://en.wikipedia.org/wiki/Mugen_(game_engine)) engine, written in Google’s programming language, [Go](https://go.dev/). It is a complete rewrite of a prior engine known simply as Ikemen.

## Features
Ikemen GO aims for backwards-compatibility on par with M.U.G.E.N version 1.1 Beta, while simultaneously expanding on its features in a variety of ways.

This does not mean bug-for-bug emulation. Behavior may intentionally differ when matching M.U.G.E.N would mean preserving bugs, quirks, or unnecessarily limiting the engine.

Refer to [our wiki](https://github.com/ikemen-engine/Ikemen-GO/wiki) to see a comprehensive list of new features that have been added in Ikemen GO.

## Fork features (beterhans)

This fork adds a few things on top of upstream Ikemen GO.

### Scrollable character-select grid
In the motif's `system.def`, `[Select Info]`:
- `rows` / `columns` — the **visible** viewport.
- `totalrows` / `totalcols` — the **full** (scrollable) grid size (`0`/omitted → = `rows`/`columns`).
- `scroll` — `none` (default) | `vertical` | `horizontal` | `both`.

The viewport scrolls automatically to keep the cursor visible. Cells keep their
shape while scrolling (the 3-D projection is position-dependent, so scrolling
changes each cell's *content*, not its geometry).

```ini
[Select Info]
rows = 10
columns = 8
totalcols = 24       ; full grid = 10 x 24; 8 columns visible, scrolls horizontally
scroll = horizontal
```

### select.def keywords
Put these on their own line under `[Characters]` (each occupies one grid cell):
- `randomselect` — the "?" random slot.
- `dummyslot` — empty cell (cursor can land on it; background drawn).
- `skipslot` — skipped cell (cursor can't land; no background).
- `dummyrow` — fill the rest of the current row with empty cells.
- `skiprow` — fill the rest of the current row with skipped cells.

`dummyrow` / `skiprow` put the next character at column 1 of the next row
(like pressing Enter), handy to align the roster to a fixed grid/background.

### Faster startup with large rosters
`[Config] BootLoadingMode` in `save/config.ini`:
- `0` = Off — load every character portrait at boot (slow with many characters).
- `1` = Wait — load in the background, but wait before the select screen.
- `2` = Immediate — enter menus/select immediately and load portraits, palettes
  and stage previews in the background.

Fresh configs default to **`2`**.

### Versioned macOS builds
```sh
APP_VERSION=1.0-b1 bash build/build_macos.sh universal --deploy
```
The release string is baked into the binary (in-game version) and the app
bundle's `Info.plist`.

## Installing
Ready-to-use builds are available in the [releases section](https://github.com/ikemen-engine/Ikemen-GO/releases). Stable releases use tags such as `v1.0.0`, while release candidates use tags such as `v1.0.0-rc.1` and are marked as pre-releases. [Nightly builds](https://github.com/ikemen-engine/Ikemen-GO/releases/tag/nightly) are updated after each commit to `develop` and may be less stable.

### System requirements
| Platform | Minimum |
|---|---|
| Windows | Windows 10 (64-bit) |
| macOS | macOS 13 Ventura (Apple Silicon) |
| Linux | x86-64 with glibc 2.35+, e.g. Ubuntu 22.04, Debian 12, Fedora 36 |
| Android | Android 13 (API 33, arm64) |
| iOS / iPadOS | iOS 17 (arm64 device; no simulator) |

A GPU supporting OpenGL 3.3, OpenGL ES 3.2 or Vulkan is required.

> Windows 7/8 and 32-bit Windows are no longer supported; use an older release if
> you need them. Intel macOS (x86_64) builds are provided by this fork — they use
> Vulkan 1.3 via bundled MoltenVK, since Apple's deprecated Intel OpenGL driver is
> buggy; fresh configs on macOS default to Vulkan 1.3 automatically.

## Running
Download the ZIP archive that matches your operating system and extract its contents to your preferred location.

On Windows, double-click `Ikemen_GO.exe`.
On macOS or Linux, double-click `Ikemen_GO.command`.
On Android, install `ikemen-go.apk` from the Android archive.
On iOS / iPadOS, sideload `Ikemen_GO-<version>-ios.ipa` with [AltStore](https://altstore.io/) / [SideStore](https://sidestore.io/) (for updates, add the `altstore-source.json` link from the same release as a source) or [Sideloadly](https://sideloadly.io/), which sign it with your Apple ID. Free Apple IDs require refreshing the app every 7 days. Jailbroken and [TrollStore](https://github.com/opa334/TrollStore) devices can install it directly.

## Developing
These instructions are for those interested in developing the Ikemen GO engine itself. Instructions for creating custom stages, fonts, characters and other resources can be found in the community forum.

### Building
For setup and platform-specific steps, see [BUILDING.md](./BUILDING.md).
It covers Windows, Linux, macOS, Android, and iOS.

### Debugging
In order to run the compiled Ikemen GO executable, you will need to download the [engine dependencies](https://github.com/ikemen-engine/Ikemen-GO-Screenpack) and unpack them into the Ikemen-GO source directory. After that, you can use [Goland](https://www.jetbrains.com/go/) or [Visual Studio Code](https://code.visualstudio.com/) to debug.

## Troubleshooting
If you run into any issues with Ikemen Go, you can report it on our [issue tracker](https://github.com/ikemen-engine/Ikemen-GO/issues). It is recommend to read [this page](https://github.com/ikemen-engine/Ikemen-GO/blob/develop/CONTRIBUTING.md) before submitting a bug report.

## References
- [The original reposity of Ikemen GO.](https://osdn.net/users/supersuehiro/pf/ikemen_go/) This project was forked from this repository due to its original author seemingly abandoning the project.

- [The default motif bundled with the engine.](https://github.com/ikemen-engine/Ikemen-GO-Screenpack) Note that this motif is licensed under CC-BY 3 rather than Ikemen GO's source, which is MIT.

## Name
"Ikemen" is an acronym of:

**い**つまでも **完**成しない **永**遠に **未**完成 **エン**ジン  
**I**tsu made mo **K**ansei shinai **E**ien ni **M**ikansei **EN**gine

## License
Ikemen GO engine is under the MIT License.
Bundled screenpack assets are under Creative Commons licenses.
See [LICENCE.txt](LICENCE.txt) for more details.
This program dynamically links FFmpeg (LGPL v2.1); the iOS build links it statically, and the full source of the engine and the iOS app is public so it can be relinked.

The exact corresponding source for the FFmpeg build is provided on the [release page](https://github.com/ikemen-engine/Ikemen-GO/releases/latest) as `src_ffmpeg.tar.gz`. You may rebuild this application against a modified FFmpeg.
