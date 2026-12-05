<div align="center">

# Arbor

**The Windows File Explorer experience, built natively for macOS.**

[![CI](https://github.com/PaddyDu/arbor/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/PaddyDu/arbor/actions/workflows/ci.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift + AppKit](https://img.shields.io/badge/Swift-AppKit-F05138?logo=swift&logoColor=white)
![Languages: 20](https://img.shields.io/badge/languages-20-2EA44F)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)
[![Website](https://img.shields.io/badge/website-arbor.ieb.app-ec4899)](https://arbor.ieb.app)

Real Cut & Paste (`⌘X` / `⌘V`) · `Enter` to open · `F2` to rename · Direct-input address bar · Built-in 7z/ZIP/TAR manager · Dual-Pane mode · Trash & Finder Tags · 20 languages · Native AppKit speed

<br/>

**[Upstream Project (`iebb/arbor`)](https://github.com/iebb/arbor)** · **[Upstream Releases](https://github.com/iebb/arbor/releases/latest)** · **[Original Website](https://arbor.ieb.app)** · **[Building This Fork](#building-from-source)**

```bash
# Install the original upstream release via Homebrew:
brew install --cask iebb/tap/arbor
```

<br/>

![Arbor Details view with Details pane](docs/screenshots/details-en.png)

</div>

---

## About This Fork

This repository ([`PaddyDu/arbor`](https://github.com/PaddyDu/arbor)) is an open-source fork of **[`iebb/arbor`](https://github.com/iebb/arbor)**, originally designed and created by **[ieb](https://github.com/iebb)**. Huge thanks to `ieb` for building Arbor from scratch in Swift & AppKit!

> 本仓库 ([`PaddyDu/arbor`](https://github.com/PaddyDu/arbor)) 是基于 **[ieb](https://github.com/iebb)** 原创项目 **[`iebb/arbor`](https://github.com/iebb/arbor)** 的开源衍生版本。衷心感谢原作者 `ieb` 使用纯原生 Swift & AppKit 打造出如此优秀的 macOS 文件管理器！

Key additions and refinements in this fork:
- **Finder-inspired UI polish**: refined sidebar and toolbar chrome, removing redundant inline file-action buttons (`New` / `Cut` / `Copy` / `Paste` / `Rename` / `Share` / `Delete`) in favor of right-click context menus and keyboard shortcuts.
- **Cleaner Quick Access & Sidebar**: deduplicated Favorites / iCloud Drive entries, opt-in frequent folders (disabled by default), and persistent remembering of unpinned removals.
- **Keyboard ergonomics**: added `⌘Delete` shortcut support, keyboard-layout-safe shortcut dispatch (e.g. Dvorak), and native shortcut passthrough while focused in side panes.
- **Reliability, security & layout hardening**: hardened `.zip`/`.7z`/`.tar` parsing and symlink/special-file validation, canonical POSIX path & case-insensitive APFS checks, Spotlight search cancellation safety, Dual-Pane pause/resume & title sync, dynamic Light/Dark appearance colors, zero Auto Layout constraint conflicts, and expanded unit test coverage (`108` tests).

---

## Why Arbor?

Switching from Windows to macOS often means relearning decades of file-management muscle memory. **Arbor** brings the full Windows 11 File Explorer workflow to Mac — written from scratch in **Swift and AppKit** (no Electron, no web views) so it stays fast, lightweight, and native with macOS tabs, Quick Look, Finder drag-and-drop, and Dark Mode.

- **Familiar muscle memory:** `⌘X` / `⌘V` really cuts and moves files (with dimmed cut items and `Esc` to cancel), `Enter` opens, `F2` renames (selecting only the base name), and `Backspace` goes back.
- **Full Explorer layout:** Folder tree on the left, clickable breadcrumb bar with direct path & `cmd`/`zsh` input, optional in-window menu bar, Dual-Pane mode (`⌥⌘2`), 8 icon/list/details/content layouts, collapsible groups, Preview & Details panes, and status bar.
- **Built-in archives & power tools:** Compress and extract `.7z`, `.zip`, `.tar.gz`, `.tar.bz2`, `.tar.xz`, and `.tar` with a 7-Zip–styled **Add to Archive** dialog, double-click archives to browse inside as folders, dynamic **New ▸** menu, and multi-tab **Properties** (editable filename, EXIF, SHA-256/MD5 checksums, POSIX permissions).
- **20 languages:** English, 简体中文, 繁體中文, 日本語, 한국어, Español, Français, Deutsch, Português (Brasil), Italiano, Русский, Nederlands, Polski, Türkçe, Українська, Tiếng Việt, ไทย, Bahasa Indonesia, Svenska, and العربية — switchable in Settings with authentic Windows 11 File Explorer wording.

---

## Screenshots

| Large Icons & Details Pane (Dark Mode) | Folder Options (Settings) |
| :---: | :---: |
| ![Arbor Dark Mode Photos](docs/screenshots/photos-dark-en.png) | ![Arbor Folder Options](docs/screenshots/settings-en.png) |

| Collapsible Groups | Properties Dialog |
| :---: | :---: |
| ![Arbor Collapsible Groups](docs/screenshots/grouped-en.png) | ![Arbor Properties](docs/screenshots/properties-en.png) |

<div align="center">

![Arbor This Mac view](docs/screenshots/thismac-en.png)

</div>

<details>
<summary><strong>简体中文界面截图 / Simplified Chinese Screenshots</strong></summary>

<br/>

| 详细信息与详细信息窗格 | 深色模式大图标 |
| :---: | :---: |
| ![Arbor 中文详细信息](docs/screenshots/details-zh.png) | ![Arbor 中文深色模式](docs/screenshots/photos-dark-zh.png) |

| 文件夹选项 | 文件属性 |
| :---: | :---: |
| ![Arbor 文件夹选项](docs/screenshots/settings-zh.png) | ![Arbor 属性](docs/screenshots/properties-zh.png) |

</details>

---

## Features

### Window & Navigation
- **Native macOS tabs & Dual-Pane mode** — `⌘T`, tab bar `+`, `⇧⌘T` Reopen Closed Tab, `⇧⌘D` Duplicate Tab, Close Other Tabs, or **middle-click** any folder; toggle tabs off in Settings if you prefer single-folder windows. Split any window side-by-side with `⌥⌘2` (`F6` switches focus), or enable the optional classic **in-window menu bar** below the title bar.
- **Direct-input breadcrumb address bar** — Back, Forward, Up, and Refresh buttons; clickable path segments with subfolder dropdowns; automatic `«` overflow menu; right-click Back/Forward for history. Click empty space (or press `⌘L` / `⌥D` / `F4`) to type paths with inline folder autocomplete (`~`, relative paths, quoted paths, `This Mac`, `Trash`, `\\server\share`, `smb://…`) or run `cmd` / `zsh` to open Terminal in the current folder.
- **Spotlight-backed search & filters** — Searches the current folder and subfolders as you type using Spotlight (`MDQuery`) with automatic filesystem fallback for unindexed volumes, hidden items, and ZIP archives. Supports wildcards (`*.pdf`, `IMG_????.jpg`) and filter syntax (`kind:image`, `ext:pdf`, `tag:Red`, `size:>10MB`, `modified:week`).
- **Navigation pane & Trash** — Home, iCloud Drive, pinned Quick access folders, frequent folders, This Mac › drives › folders, and **Trash** (browse deleted items, **Put Back** to original folder, drag-and-drop to trash, and **Empty Trash…**).
- **Streamlined toolbar & status bar** — `Sort ▾` · `View ▾` · `⋯` · Preview · Details (with file actions via right-click context menu and keyboard shortcuts), plus live item count, selection count/size, and quick Details / Large Icons toggles.

### Views & Panes
- **All 8 Explorer layouts** (`⌃⇧1`…`8`, smooth zoom with `⌘+` / `⌘−`) — Extra large, Large, Medium, and Small icons, List, **Details**, Tiles, and **Content**. Every folder remembers its own layout, sort order, and grouping.
- **Details view & empty-space UX** — Name (with native **Finder Tag color dots**), Date modified, Type, Size (in KB, like Explorer), Tags, Date created, and Folder (in search results). Natural sorting (`file2` before `file10`), folders grouped first, column show/hide, drag-to-reorder, and *Size All Columns to Fit*. Clicking, right-clicking, or marquee-dragging past the last column acts as empty folder space, just like Windows Explorer.
- **Collapsible groups** — Group by Name, Date modified (*Today*, *Yesterday*, *Last week*…), Type, or Size (*Tiny*, *Small*, *Medium*…). Click any group header to collapse/expand, or right-click to collapse/expand all.
- **Preview pane (`⌥P`) & Details pane (`⌥⇧P`)** — Quick Look preview pane, or Windows 11–style Details pane showing large thumbnails, file type, exact byte size, live folder size & item count, Finder tags, image/video dimensions, audio/video duration, PDF page count, dates, and location.
- **This Mac** — Quick overview of user folders, mounted drives with rounded capacity bars, mapped network locations, and Favorites.

### File Operations & Archives
- **True Cut, Copy & Paste** — Works with Finder through the system clipboard; cut items are dimmed until pasted (press `Esc` to cancel). Supports **Paste alias** and `name - Copy.ext` naming when pasting in place.
- **Smart conflict handling & folder merge** — Replace, Skip, or Keep Both with *Do this for all*. Existing folders can be merged (asks once at the top level; nested folders merge silently and only prompt on clashing files).
- **Drag and drop** — Same volume moves, different volume copies; hold `⌥` to copy or `⌘` to move. Works within Arbor, across tabs/panes, onto Trash in the sidebar, and with Finder.
- **Inline & batch rename** — `F2` or slow second click selects only the base name. Select multiple items and rename one to generate `Holiday (1).jpg`, `Holiday (2).jpg`… Warns before changing a visible extension.
- **Smart `New ▸` menu** — Always-available Text, Markdown, Rich Text, Shell Script, and ZIP Archive templates, plus auto-detected Word, Excel, PowerPoint, LibreOffice, and WPS templates shown only when installed, and custom user templates in `~/Library/Application Support/Arbor/Templates/`.
- **Built-in 7z, ZIP & TAR archive manager** — Double-click `.zip`, `.7z`, `.tar.gz`, `.tar.bz2`, `.tar.xz`, or `.tar` archives to browse inside as folders with Spacebar Quick Look and single-entry extraction. Compress with quick formats or a 7-Zip–style **Add to Archive…** dialog (compression level, LZMA2/PPMd, solid archives, split volumes, metadata exclusion, and AES-256 encryption).
- **Finder Tags & Multi-Tab Properties** — Assign macOS color tags (`Red`…`Gray` or custom tags) from the right-click **Tags ▸** menu, view color dots across all layouts, and filter with `tag:` in search. **Properties** (`⌥Return` / `⌘I`) features a full-width editable filename field, **General**, **Details** (EXIF + on-demand SHA-256/MD5 checksums), and live POSIX **Permissions**.
- **Safe delete, Trash & full Undo/Redo** — `Delete` / `⌘⌫` moves to Trash; `⇧Delete` / `⌥⌘⌫` deletes permanently after confirmation; `⇧⌘⌫` empties Trash. App-wide `⌘Z` / `⇧⌘Z` undoes and redoes copy, move, rename, delete, new folder/file, and compress operations.

### Network, Hotkey & Folder Options
- **Network shares** — Connect to Server (`⌘K`) and Map network drive for SMB, AFP, NFS, WebDAV, and FTP (`\\server\share` or `smb://server/share`), with optional reconnect at launch.
- **Open from anywhere** — Optional global hotkey (e.g. `⌥⌘E`, like `Win+E`) and *Open at login*.
- **Folder Options (`⌘,`)** — Explorer's 3-tab dialog (*General*, *View*, *Search*) with OK / Cancel / Apply and Restore Defaults: start location, single-click to open (with hover underline), item check boxes, compact view, hide extensions for known file types, hidden & protected OS files, restore previous windows at launch, Backspace behavior, type-into-search, and more.

---

## Keyboard Shortcuts

Explorer shortcuts work alongside standard Mac shortcuts (on a Mac keyboard, Alt is `⌥`):

| Action | Explorer | Mac |
| --- | --- | --- |
| Open selected item | `Enter` | `⌘↓` |
| Open folder in new tab | Middle-click | |
| Back / Forward | `⌥←` / `⌥→`, `Backspace` | `⌘[` / `⌘]` |
| Up one level | `⌥↑` | `⌘↑` |
| Rename | `F2` | |
| Cut / Copy / Paste | | `⌘X` / `⌘C` / `⌘V` |
| Cancel pending Cut | `Esc` | `Esc` |
| Copy as path | | `⌥⌘C` |
| Undo / Redo | | `⌘Z` / `⇧⌘Z` |
| Delete to Trash | `Delete (⌦)` | `⌘⌫` |
| Delete permanently | `⇧Delete` | `⌥⌘⌫` |
| Empty Trash | | `⇧⌘⌫` |
| New folder / New text file | `⌃⇧N` | `⇧⌘N` / `⌥⌘N` |
| Edit address bar | `⌥D`, `F4` | `⌘L`, `⇧⌘G` |
| Search | `F3` | `⌘F` |
| Refresh | `F5` | `⌘R` |
| Properties | `⌥Enter` | `⌘I` |
| Preview pane | `⌥P` | `⌥⌘P` |
| Details pane | `⌥⇧P` | `⇧⌥⌘P` |
| Dual-Pane / switch pane focus | `F6` | `⌥⌘2` |
| Quick Look | | `Space`, `⌘Y` |
| Switch layout (1…8) / zoom | `⌃⇧1`…`8` | `⌘+` / `⌘−` |
| Connect to Server | | `⌘K` |
| First / Last item | `Home` / `End` | |
| New / reopen / duplicate / close tab | | `⌘T` / `⇧⌘T` / `⇧⌘D` / `⌘W` |
| This Mac / Home / Hidden items | | `⇧⌘C` / `⇧⌘H` / `⇧⌘.` |

---

## Editions

Arbor builds two editions from the same codebase:

| | Direct Download (`Arbor`) | Mac App Store (`Arbor Files`) |
| --- | --- | --- |
| **Distribution** | GitHub Releases (notarized) | Mac App Store / TestFlight |
| **Sandbox** | No (uses standard macOS folder permissions / Full Disk Access) | Yes (grants disk access once via security-scoped bookmark) |
| **Updates** | Sparkle automatic updates | App Store |
| **Set as default folder viewer** | Yes | No (sandbox restriction) |

---

## Building from Source

**Requirements:** macOS 14+, Xcode 16+, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
make run      # generate Arbor.xcodeproj, build Debug, and launch Arbor
make test     # run all 108 unit tests
make app      # build Release Arbor.app into build/
```

Launch at a specific folder or language:

```bash
build/DerivedData/Build/Products/Debug/Arbor.app/Contents/MacOS/Arbor ~/Downloads
build/DerivedData/Build/Products/Debug/Arbor.app/Contents/MacOS/Arbor -AppleLanguages "(zh-Hans)"
```

### Architecture

```text
Arbor/
  App/            AppDelegate (windows, tabs, key monitor), MainMenu, BrowserWindowController
  Core/           Pure, unit-tested model: FileItem, Location, NavigationHistory, ViewSettings
                  & FileGrouping, NameGenerator, Format, PathResolver, Preferences
  Services/       DirectoryLoader, async DirectoryWatcher, Spotlight SearchService, VolumeService,
                  IconCache, ThumbnailProvider, FileClipboard, FileOperations, TransferPlanner,
                  NetworkLocations, GlobalHotKey, Distribution (Edition, SandboxAccess, Sparkle)
  UI/
    Browser/      BrowserViewController (+Commands, +Menus, +Delegates) — single command path
    AddressBar/   Breadcrumbs, path editing with autocomplete, search box
    CommandBar/   Command bar and status bar
    NavigationPane/ Lazy folder tree with auto-reveal and drag-and-drop
    Content/      ItemPresenter protocol, DetailsViewController, IconGridViewController (7 layouts),
                  ThisMacViewController, PreviewPaneController, DetailsPaneController
    Panels/       Properties, Folder Options, transfer progress
  Resources/      Assets, Info plists, 20 localizations (*.lproj)
ArborTests/       Unit tests for Core, Search, Grouping, Folder Merge, Network, and Clipboard
```

---

## Acknowledgments / 致谢

Arbor was originally created by **[ieb](https://github.com/iebb)** at **[`iebb/arbor`](https://github.com/iebb/arbor)** ([arbor.ieb.app](https://arbor.ieb.app)). Sincere thanks to the original author for open-sourcing such a clean, fast, native Swift/AppKit foundation under the MIT License — none of this fork's refinements would exist without that original work.

衷心感谢原作者 **[ieb](https://github.com/iebb)** 开源了 **[`iebb/arbor`](https://github.com/iebb/arbor)**（[arbor.ieb.app](https://arbor.ieb.app)），奠定了扎实且纯粹的原生 Swift + AppKit 架构基础。

---

## License

Arbor is open-source software released under the [MIT License](LICENSE).
