<div align="center">

# Arbor

**原汁原味的 Windows 文件资源管理器体验，纯原生 macOS Swift + AppKit 打造。**

**简体中文** · [English](README.en.md)

[![CI](https://github.com/PaddyDu/arbor/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/PaddyDu/arbor/actions/workflows/ci.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift + AppKit](https://img.shields.io/badge/Swift-AppKit-F05138?logo=swift&logoColor=white)
![支持语言: 20](https://img.shields.io/badge/languages-20-2EA44F)
![开源协议: MIT](https://img.shields.io/badge/license-MIT-blue)
[![原项目官网](https://img.shields.io/badge/website-arbor.ieb.app-ec4899)](https://arbor.ieb.app)

真实剪切与粘贴（`⌘X` / `⌘V`）· `Enter` 打开 · `F2` 重命名 · 可直接输入路径的地址栏 · 内置 7z/ZIP/TAR 压缩管理器 · 双栏模式 · 废纸篓与访达标签 · 20 种语言 · 原生 AppKit 极速响应

<br/>

**[原项目（`iebb/arbor`）](https://github.com/iebb/arbor)** · **[原项目 Releases](https://github.com/iebb/arbor/releases/latest)** · **[原项目官网](https://arbor.ieb.app)** · **[从源码构建本分支](#从源码构建)**

```bash
# 通过 Homebrew 安装上游原版：
brew install --cask iebb/tap/arbor
```

<br/>

![Arbor 详细信息与详细信息窗格](docs/screenshots/details-zh.png)

</div>

---

## 关于本分支

本仓库（[`PaddyDu/arbor`](https://github.com/PaddyDu/arbor)）是基于 **[ieb](https://github.com/iebb)** 原创项目 **[`iebb/arbor`](https://github.com/iebb/arbor)** 的开源衍生分支。衷心感谢原作者 `ieb` 从零使用纯原生 Swift 与 AppKit 打造出如此优秀的 macOS 文件管理器！

本分支在原版基础上的主要改进：
- **参考 Finder 的界面打磨**：优化侧边栏与顶部工具栏视觉风格，移除工具栏中冗余的内联文件操作按钮（新建 / 剪切 / 复制 / 粘贴 / 重命名 / 共享 / 删除），统一使用右键上下文菜单与快捷键操作。
- **更干净的快速访问与侧边栏**：消除个人收藏与 `iCloud 云盘` 重复条目，默认关闭自动推荐常用文件夹，并持久化记住用户取消固定的项目。
- **键盘与交互体验增强**：新增 `⌘Delete` 删除快捷键、跨键盘布局安全的快捷键分发（如 Dvorak 布局），以及焦点位于预览/详情侧栏时的原生快捷键透传。
- **可靠性、安全性与布局加固**：加固 `.zip` / `.7z` / `.tar` 压缩包解析与符号链接/特殊文件校验，统一规范化 POSIX 路径与大小写不敏感 APFS 判断，完善 Spotlight 搜索取消竞争防护、双栏暂停恢复与标题同步、浅/深色外观动态颜色，消除全部 Auto Layout 约束冲突，并扩展至 `108` 项单元测试。

---

## 为什么选择 Arbor？

从 Windows 切换到 macOS，最难适应的往往是几十年积累下来的文件管理肌肉记忆。**Arbor** 将完整的 Windows 11 文件资源管理器工作流带到 Mac —— 全程基于 **Swift 和 AppKit** 原生编写（无 Electron、无 WebView），轻量流畅，并原生支持 macOS 标签页、快速查看（Quick Look）、与访达相互拖拽以及深色模式。

- **熟悉的肌肉记忆：** `⌘X` / `⌘V` 真正实现文件剪切与移动（被剪切项会半透明置灰，按 `Esc` 取消），`Enter` 直接打开，`F2` 重命名仅选中主文件名，`Backspace` 返回上一级。
- **完整的资源管理器布局：** 左侧文件夹树、支持点击与直接输入路径/`cmd`/`zsh` 的面包屑地址栏、可选窗口内菜单栏、双栏模式（`⌥⌘2`）、8 种图标/列表/详细信息/内容视图、可折叠分组、预览窗格与详细信息窗格、以及底部状态栏。
- **内置压缩包与效率工具：** 内置 `.7z`、`.zip`、`.tar.gz`、`.tar.bz2`、`.tar.xz`、`.tar` 解压与 7-Zip 风格“添加到压缩文件”弹窗，双击压缩包可直接像文件夹一样浏览内容；支持动态**新建 ▸** 菜单与多选项卡**属性**窗口（可编辑文件名、EXIF、按需计算 SHA-256/MD5 校验值、POSIX 权限修改）。
- **支持 20 种语言：** 简体中文、繁體中文、English、日本語、한국어、Español、Français、Deutsch、Português (Brasil)、Italiano、Русский、Nederlands、Polski、Türkçe、Українська、Tiếng Việt、ไทย、Bahasa Indonesia、Svenska 与 العربية —— 可在设置中随时切换，采用地道 Windows 11 文件资源管理器译文。

---

## 界面截图

| 深色模式大图标与详细信息窗格 | 文件夹选项（设置） |
| :---: | :---: |
| ![Arbor 中文深色模式](docs/screenshots/photos-dark-zh.png) | ![Arbor 文件夹选项](docs/screenshots/settings-zh.png) |

| 可折叠分组视图 | 文件属性对话框 |
| :---: | :---: |
| ![Arbor 分组视图](docs/screenshots/grouped-zh.png) | ![Arbor 属性](docs/screenshots/properties-zh.png) |

<div align="center">

![Arbor 此 Mac 视图](docs/screenshots/thismac-zh.png)

</div>

<details>
<summary><strong>English Interface Screenshots / 英文界面截图</strong></summary>

<br/>

| Details View & Details Pane | Dark Mode Large Icons |
| :---: | :---: |
| ![Arbor Details View EN](docs/screenshots/details-en.png) | ![Arbor Dark Mode EN](docs/screenshots/photos-dark-en.png) |

| Folder Options | Properties Dialog |
| :---: | :---: |
| ![Arbor Folder Options EN](docs/screenshots/settings-en.png) | ![Arbor Properties EN](docs/screenshots/properties-en.png) |

</details>

---

## 功能特性

### 窗口与导航
- **原生 macOS 标签页与双栏模式** — `⌘T` 新建标签页、标签栏 `+`、`⇧⌘T` 重新打开关闭的标签页、`⇧⌘D` 复制标签页、关闭其他标签页，或**中键点击**任意文件夹在新标签页打开；也可在设置中关闭标签页回归单窗口模式。支持 `⌥⌘2` 并排双栏（`F6` 切换焦点），以及标题栏下方可选的经典**窗口内菜单栏**。
- **可直接输入路径的面包屑地址栏** — 后退、前进、上移、刷新按钮；可点击路径段及子文件夹下拉菜单；空间不足时自动收纳为 `«` 溢出菜单；右键点击后退/前进可查看历史记录。点击空白处（或按 `⌘L` / `⌥D` / `F4`）即可输入路径并享受行内自动补全（支持 `~`、相对路径、引号路径、`此 Mac`、`废纸篓`、`\\server\share`、`smb://…`），或直接输入 `cmd` / `zsh` 在当前目录打开终端。
- **基于 Spotlight 的实时搜索与筛选** — 输入即通过 Spotlight（`MDQuery`）检索当前目录及子目录，对未建立索引的卷、隐藏项目及 ZIP 压缩包自动回退为文件系统遍历。支持通配符（`*.pdf`、`IMG_????.jpg`）及筛选语法（`kind:image`、`ext:pdf`、`tag:Red`、`size:>10MB`、`modified:week`）。
- **导航窗格与废纸篓** — 包含主目录、iCloud 云盘、快速访问固定文件夹、可选常用文件夹、此 Mac › 磁盘驱动器 › 文件夹树，以及**废纸篓**（查看已删除项目、**放回原处**、拖拽到废纸篓删除、**清倒废纸篓…**）。
- **精简工具栏与状态栏** — 顶部提供 `排序 ▾` · `查看 ▾` · `⋯` · 预览 · 详细信息（文件新建、剪切、复制、粘贴、重命名、共享、删除等操作通过右键上下文菜单与快捷键完成），底部实时显示项目总数、选中数量/大小，以及详细信息/大图标快捷切换按钮。

### 视图与窗格
- **全部 8 种资源管理器视图布局**（`⌃⇧1`…`8`，支持 `⌘+` / `⌘−` 平滑缩放）— 超大图标、大图标、中等图标、小图标、列表、**详细信息**、平铺和**内容**。每个文件夹独立记忆其视图布局、排序方式与分组设置。
- **详细信息视图与空白区交互** — 支持名称（带原生 **Finder 彩色标签圆点**）、修改日期、类型、大小（如资源管理器按 KB 显示）、标签、创建日期以及文件夹（搜索结果中显示）。支持自然排序（`file2` 排在 `file10` 前）、文件夹置顶、列显隐、拖拽调序及*自动调整所有列宽*。在最后一列右侧点击、右键或框选，会像 Windows 资源管理器一样准确触发空白区操作。
- **可折叠分组** — 按名称、修改日期（*今天*、*昨天*、*上周*…）、类型或大小（*微小*、*小*、*中*…）分组。点击任意分组标题即可折叠/展开，右键可全部折叠或全部展开。
- **预览窗格（`⌥P`）与详细信息窗格（`⌥⇧P`）** — 内置 Quick Look 预览窗格，以及 Windows 11 风格详细信息窗格：展示大缩略图、文件类型、精确字节大小、实时文件夹总大小与项目数、访达标签、图片/视频分辨率、音视频时长、PDF 页数、时间与位置信息。
- **此 Mac** — 一览常用个人文件夹、带圆角容量条的已挂载磁盘、已映射网络位置与个人收藏。

### 文件操作与压缩包
- **真正的剪切、复制与粘贴** — 通过系统剪贴板与访达互通；剪切项目会半透明显示直到粘贴完成（按 `Esc` 取消）。支持**粘贴替身**，并在同目录原地粘贴时自动命名为 `文件名 - 副本.后缀`。
- **智能冲突处理与文件夹合并** — 支持替换、跳过或保留两者，并提供*为所有冲突执行此操作*。同名文件夹支持合并（仅在顶层询问一次，子目录静默合并，仅在同名文件冲突时提示）。
- **拖放操作** — 同卷拖拽自动移动、跨卷拖拽自动复制；按住 `⌥` 强制复制，按住 `⌘` 强制移动。支持 Arbor 内部、跨标签页/双栏、拖至侧边栏废纸篓以及与访达相互拖拽。
- **行内与批量重命名** — 按 `F2` 或慢速双击仅选中主文件名。选中多个项目并重命名其中一项时，自动批量编号为 `Holiday (1).jpg`、`Holiday (2).jpg`…；修改可见扩展名时会自动提醒。
- **智能 `新建 ▸` 菜单** — 内置文本、Markdown、富文本、Shell 脚本与 ZIP 压缩包模板；自动检测并展示本机已安装的 Word、Excel、PowerPoint、LibreOffice、WPS 模板；同时支持读取 `~/Library/Application Support/Arbor/Templates/` 中的自定义模板。
- **内置 7z、ZIP 与 TAR 压缩管理器** — 双击 `.zip`、`.7z`、`.tar.gz`、`.tar.bz2`、`.tar.xz`、`.tar` 压缩包可像目录一样浏览，支持空格 Quick Look 预览及单文件提取。支持快捷压缩或打开 7-Zip 风格**添加到压缩文件…**窗口（压缩等级、LZMA2/PPMd、固实压缩、分卷大小、排除元数据及 AES-256 加密）。
- **访达标签与多选项卡属性** — 通过右键**标签 ▸** 菜单分配 macOS 彩色标签（红/橙/黄/绿/蓝/紫/灰或自定义标签），在所有视图展示标签圆点，并支持搜索 `tag:` 筛选。**属性**（`⌥Enter` / `⌘I`）包含全宽可编辑文件名、**常规**、**详细信息**（EXIF 与按需计算的 SHA-256/MD5 校验值）和实时 POSIX **权限**设置。
- **安全删除、废纸篓与完整撤销/重做** — `Delete` / `⌘⌫` 移到废纸篓；`⇧Delete` / `⌥⌘⌫` 经确认后永久删除；`⇧⌘⌫` 清倒废纸篓。应用全局支持 `⌘Z` / `⇧⌘Z` 撤销和重做复制、移动、重命名、删除、新建及压缩等操作。

### 网络、全局快捷键与文件夹选项
- **网络共享** — 支持连接服务器（`⌘K`）与映射网络驱动器，涵盖 SMB、AFP、NFS、WebDAV 与 FTP（兼容 `\\server\share` 与 `smb://server/share`），支持启动时自动重新连接。
- **随时一键呼出** — 支持设置全局快捷键（如 `⌥⌘E`，类似 `Win+E`）以及*登录时打开*。
- **文件夹选项（`⌘,`）** — 还原 Windows 资源管理器三选项卡对话框（*常规*、*查看*、*搜索*），支持确定 / 取消 / 应用与还原默认：默认打开位置、单击打开（悬停下划线）、复选框、紧凑视图、隐藏已知文件类型扩展名、隐藏/受保护系统文件、启动时恢复上次窗口、退格键行为、键入直接搜索等。

---

## 快捷键一览

Windows 资源管理器快捷键与 macOS 原生快捷键并行生效（Mac 键盘上的 Alt 即 `⌥`）：

| 操作 | 资源管理器风格 | Mac 风格 |
| --- | --- | --- |
| 打开选中项目 | `Enter` | `⌘↓` |
| 在新标签页打开文件夹 | 鼠标中键点击 | |
| 后退 / 前进 | `⌥←` / `⌥→`, `Backspace` | `⌘[` / `⌘]` |
| 返回上一级 | `⌥↑` | `⌘↑` |
| 重命名 | `F2` | |
| 剪切 / 复制 / 粘贴 | | `⌘X` / `⌘C` / `⌘V` |
| 取消待剪切状态 | `Esc` | `Esc` |
| 复制文件地址 | | `⌥⌘C` |
| 撤销 / 重做 | | `⌘Z` / `⇧⌘Z` |
| 移到废纸篓 | `Delete (⌦)` | `⌘⌫` |
| 永久删除 | `⇧Delete` | `⌥⌘⌫` |
| 清倒废纸篓 | | `⇧⌘⌫` |
| 新建文件夹 / 新建文本文档 | `⌃⇧N` | `⇧⌘N` / `⌥⌘N` |
| 编辑地址栏路径 | `⌥D`, `F4` | `⌘L`, `⇧⌘G` |
| 搜索 | `F3` | `⌘F` |
| 刷新 | `F5` | `⌘R` |
| 属性 | `⌥Enter` | `⌘I` |
| 预览窗格 | `⌥P` | `⌥⌘P` |
| 详细信息窗格 | `⌥⇧P` | `⇧⌥⌘P` |
| 开关双栏 / 切换焦点窗格 | `F6` | `⌥⌘2` |
| 快速查看 (Quick Look) | | `Space`, `⌘Y` |
| 切换视图布局 (1…8) / 缩放 | `⌃⇧1`…`8` | `⌘+` / `⌘−` |
| 连接服务器 | | `⌘K` |
| 跳转到第一项 / 最后一项 | `Home` / `End` | |
| 新建 / 恢复 / 复制 / 关闭标签页 | | `⌘T` / `⇧⌘T` / `⇧⌘D` / `⌘W` |
| 此 Mac / 主目录 / 切换显示隐藏文件 | | `⇧⌘C` / `⇧⌘H` / `⇧⌘.` |

---

## 版本对比

同一套源码支持构建以下两个版本：

| | 直接下载版（`Arbor`） | Mac App Store 版（`Arbor Files`） |
| --- | --- | --- |
| **分发渠道** | GitHub Releases（公证版） | Mac App Store / TestFlight |
| **应用沙盒** | 否（使用标准 macOS 文件夹权限 / 完全磁盘访问权限） | 是（通过安全作用域书签一次性授权访问） |
| **应用更新** | Sparkle 自动更新 | App Store |
| **设为默认文件夹查看器** | 支持 | 不支持（受沙盒限制） |

---

## 从源码构建

**环境要求：** macOS 14+、Xcode 16+ 以及 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）。

```bash
make run      # 生成 Arbor.xcodeproj，构建 Debug 版本并启动 Arbor
make test     # 运行全部 108 项单元测试
make app      # 构建 Release 版本 Arbor.app 至 build/
```

从指定目录或语言启动：

```bash
build/DerivedData/Build/Products/Debug/Arbor.app/Contents/MacOS/Arbor ~/Downloads
build/DerivedData/Build/Products/Debug/Arbor.app/Contents/MacOS/Arbor -AppleLanguages "(zh-Hans)"
```

### 目录结构

```text
Arbor/
  App/            AppDelegate（窗口、标签页、按键监听）、MainMenu、BrowserWindowController
  Core/           纯核心模型与单测层：FileItem、Location、NavigationHistory、ViewSettings
                  & FileGrouping、NameGenerator、Format、PathResolver、Preferences
  Services/       DirectoryLoader、异步 DirectoryWatcher、Spotlight SearchService、VolumeService、
                  IconCache、ThumbnailProvider、FileClipboard、FileOperations、TransferPlanner、
                  NetworkLocations、GlobalHotKey、Distribution（Edition、SandboxAccess、Sparkle）
  UI/
    Browser/      BrowserViewController (+Commands, +Menus, +Delegates) —— 统一命令通道
    AddressBar/   面包屑导航、带自动补全的路径编辑框、搜索框
    CommandBar/   工具栏与状态栏
    NavigationPane/ 懒加载文件夹树（自动定位与拖放）
    Content/      ItemPresenter 协议、DetailsViewController、IconGridViewController（7 种图标布局）、
                  ThisMacViewController、PreviewPaneController、DetailsPaneController
    Panels/       属性、文件夹选项、文件传输进度窗口
  Resources/      应用资源、Info Plist、20 种语言本地化文件（*.lproj）
ArborTests/       覆盖核心逻辑、搜索、分组、文件夹合并、网络共享、压缩包与剪贴板的单元测试
```

---

## 致谢

- Arbor 原创项目由 **[ieb](https://github.com/iebb)** 开发并开源于 **[`iebb/arbor`](https://github.com/iebb/arbor)**（[arbor.ieb.app](https://arbor.ieb.app)）。衷心感谢原作者 **[ieb](https://github.com/iebb)** 以 MIT 协议开源了如此干净、极速且纯正的原生 Swift + AppKit 架构基础 —— 本衍生分支的所有界面打磨与功能加固均建立在原作者卓越的底层工作之上。
- 感谢 [LINUX DO](https://linux.do) 社区 —— 新的理想型社区，提供优质的开源交流氛围与展示平台；本项目认可并支持 LINUX DO 社区的开源分享精神。

---

## 开源协议

Arbor 基于 [MIT License](LICENSE) 开源发布。
