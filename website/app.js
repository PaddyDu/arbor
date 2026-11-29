(() => {
  const LANGS = ["en", "zh", "ja"];
  const LANG_LABELS = { en: "EN", zh: "中文", ja: "日本語" };

  const I18N = {
    en: {
      nav_highlights: "Highlights",
      nav_familiar: "Explorer Feel",
      nav_views: "Views",
      nav_shortcuts: "Shortcuts",
      nav_power: "Power Tools",
      nav_faq: "FAQ",
      nav_download: "Download",
      notes_title: "Notes",
      notes_heading: "Why switch to Arbor",
      notes_1: "⌘X / ⌘V real Cut & Paste",
      notes_2: "Enter opens, F2 renames",
      notes_3: "Browse .zip & .tar.gz as folders",
      notes_4: "Dual-Pane file management",
      hero_pill: "v0.4.0 · Free & Open Source · macOS 14+",
      hero_tag: "Windows File Explorer, reborn natively for macOS.",
      hero_sub: "Real Cut & Paste, F2 rename, editable breadcrumbs, collapsible folder tree, archive browsing, and Dual-Pane mode — built from scratch in pure Swift & AppKit.",
      hero_dl: "Download for Mac",
      hero_tf: "Join TestFlight",
      hero_meta: "Notarized by Apple · 2.5 MB · Universal (Apple Silicon & Intel)",
      hero_cap_1: "Pure Swift & AppKit.",
      hero_cap_2: " Instant launch, native speed, familiar muscle memory.",
      hl_eyebrow: "Built Native",
      hl_title_1: "Explorer muscle memory.",
      hl_title_2: "Mac-native speed.",
      hl_lead: "No Electron wrappers. No sluggish web views. Arbor talks directly to <strong>AppKit, Spotlight, and Quick Look</strong> so your Mac feels fast — and your hands feel right at home.",
      p1_top: "Pure Swift & AppKit",
      p1_title: "Web views or Electron",
      p1_desc: "A 2.5 MB native binary with instant startup, asynchronous icons & thumbnails, Spotlight search, and true Dark Mode.",
      p2_top: "Per-Folder Memory",
      p2_title: "Classic Explorer layouts",
      p2_desc: "Details, List, Small to Extra Large icons, Tiles, and Content — each folder remembers its own view, sort, and groups.",
      p3_top: "Authentic Wording",
      p3_title: "Built-in languages",
      p3_desc: "English, 简体中文, 繁體中文, 日本語, 한국어, Español, Français, Deutsch, Português, Italiano, and Русский — switchable right in Settings.",
      learn_more: "Learn more ›",
      see_views: "Explore views ›",
      dl_now: "Download ›",
      bw1_label: "True Cut, Copy & Paste",
      bw1_desc: "<strong>Cut actually moves files.</strong> Cut items dim cleanly until pasted, press <strong>Esc</strong> to cancel, and every move, copy, rename, or delete supports app-wide <strong>⌘Z Undo</strong>.",
      bw2_label: "Built-In Archive Browser & Zipper",
      bw2_mid: "Browse as Folder",
      bw2_end: "Quick Look & Extract",
      bw2_desc: "<strong>Open archives without extracting first.</strong> Double-click .zip, .tar.gz, .tar.bz2, .tar.xz, or .tar to browse inside, preview with Space, or compress to 5 formats.",
      cmp_eyebrow: "Familiar by Design",
      cmp_title: "Stop fighting Finder.",
      cmp_lead: "Switching from Windows to Mac shouldn’t erase decades of muscle memory. Arbor keeps every detail that makes Windows 11 File Explorer effortless, while feeling <strong>100% native to macOS</strong>.",
      cmp_old_k: "Default macOS friction",
      cmp_old_h: "Constant paper cuts",
      cmp_old_1: "Pressing Enter renames a file instead of opening it",
      cmp_old_2: "⌘X doesn’t cut files — you have to remember ⌥⌘V later",
      cmp_old_3: "No collapsible folder tree or clickable editable address bar",
      cmp_old_4: "No right-click “New document”, no archive browsing, no Dual-Pane",
      cmp_new_k: "The Arbor way",
      cmp_new_h: "Effortless from day one",
      cmp_new_1: "Enter opens, F2 renames base name, Backspace goes back",
      cmp_new_2: "⌘X cuts with dimmed preview, ⌘V moves, Esc cancels",
      cmp_new_3: "Full folder tree, breadcrumb bar, marquee drag past last column",
      cmp_new_4: "Smart New ▸ menu, built-in zipper/unzipper, optional Dual-Pane & menu bar",
      c3_1_h: "Address bar that speaks paths",
      c3_1_p: "Click empty space or press <span class=\"code-chip\">⌘L</span> / <span class=\"code-chip\">F4</span> to type <span class=\"code-chip\">~/Downloads</span>, <span class=\"code-chip\">\\\\nas\\share</span>, or even type <span class=\"code-chip\">cmd</span> / <span class=\"code-chip\">zsh</span> to open Terminal right here.",
      c3_2_h: "Folder merge done right",
      c3_2_p: "Copying into an existing folder asks once at the top level, merges subfolders silently, and only prompts on clashing files — with Replace, Skip, or Keep Both.",
      c3_3_h: "Right-click empty space, naturally",
      c3_3_p: "Click or drag past the last column in Details view to deselect, marquee-select rows, or pull up the folder’s own context menu — just like Windows Explorer.",
      vw_eyebrow: "Views & Panes",
      vw_title: "Every view. Every pane.",
      vw_lead: "Switch between 8 Explorer layouts with <strong>⌃⇧1–8</strong> or zoom smoothly with <strong>⌘+ / ⌘−</strong>. Toggle Preview, Details, Dual-Pane, Tabs, or even an in-window Menu Bar.",
      tab_details: "Details + Pane",
      tab_dark: "Large Icons (Dark)",
      tab_grouped: "Collapsible Groups",
      tab_thismac: "This Mac",
      tab_settings: "Folder Options",
      tab_properties: "Properties",
      vw_c1_h: "Dual-Pane Mode (⌥⌘2)",
      vw_c1_p: "Split any window into two independent panes side by side. Press <span class=\"code-chip\">F6</span> to jump focus between panes for fast drag-and-drop or comparison.",
      vw_c2_h: "Tabs — On or Off",
      vw_c2_p: "Native macOS tabs with middle-click open, <span class=\"code-chip\">⇧⌘T</span> Reopen Closed Tab, and <span class=\"code-chip\">⇧⌘D</span> Duplicate Tab — or disable tabs altogether in Settings.",
      vw_c3_h: "Optional In-Window Menu Bar",
      vw_c3_p: "Prefer File · Edit · View · Go directly under the title bar? Turn on “Always show menus” in Folder Options (off by default).",
      kb_eyebrow: "Keyboard First",
      kb_title: "Hands stay on the keyboard.",
      kb_lead: "Both Windows Explorer and native macOS shortcuts work seamlessly side by side. Click any key pair to inspect what it does inside Arbor.",
      pw_eyebrow: "Built for Power Users",
      pw_title: "More than a file browser.",
      pw_lead: "Archive compression & virtual folder browsing, smart <strong>New ▸</strong> templates, multi-tab Properties with checksums, and Spotlight search filters — all built in.",
      nd1_t: "Zipper, Unzipper & Browser",
      nd1_d: "Compress to .zip, .tar.gz, .tar.bz2, .tar.xz, or .tar. Extract All, Extract Here, or double-click to browse & Quick Look files inside.",
      nd2_t: "Smart Document Creation",
      nd2_d: "Always-ready .txt, .md, .rtf, .sh, .zip — plus auto-detected Word, Excel, PowerPoint, LibreOffice & WPS templates only when installed.",
      nd3_t: "General · Details · Permissions",
      nd3_d: "Inspect EXIF camera data, compute SHA-256 & MD5 checksums on demand with one-click copy, and edit POSIX rwx permissions live.",
      pw_c1_h: "Spotlight Search Filters",
      pw_c1_p: "Type <span class=\"code-chip\">kind:image</span>, <span class=\"code-chip\">ext:pdf</span>, <span class=\"code-chip\">size:&gt;10MB</span>, or <span class=\"code-chip\">modified:week</span> alongside wildcards like <span class=\"code-chip\">IMG_????.jpg</span>.",
      pw_c2_h: "Image Quick Actions",
      pw_c2_p: "Right-click photos to Rotate Right / Left 90° losslessly via macOS imaging tools or Set as Desktop Background in one click.",
      pw_c3_h: "Create Alias & Send to ▸",
      pw_c3_p: "Create Finder-compatible aliases, Paste alias, or Send to Desktop, Compressed ZIP, and any mounted external drive.",
      ev_eyebrow: "Everyday Polish",
      ev_title: "Thought through to the last pixel.",
      ev1_h: "Network Drives & This Mac",
      ev1_p: "Connect to SMB, AFP, NFS, and WebDAV shares with <span class=\"code-chip\">\\\\server\\share</span> or <span class=\"code-chip\">smb://</span>, reconnect automatically at launch, and see all drives & Favorites at a glance on This Mac.",
      ev2_h: "Open from Anywhere",
      ev2_p: "Set a system-wide global hotkey like Windows’ Win+E to open a fresh Arbor window from any app, and optionally set Arbor as your Mac’s default folder viewer.",
      ev3_h: "Batch Rename & Safe Extensions",
      ev3_p: "Select twenty photos, press F2, and rename them all to Holiday (1).jpg, Holiday (2).jpg in one shot — with extension warnings and instant Undo.",
      ev4_h: "Quick Access & Favorites",
      ev4_p: "Pin favorite folders to the sidebar, star files to This Mac Favorites, and jump back to Recent Files or frequent folders whenever you want.",
      pr_eyebrow: "Open & Trustworthy",
      pr_title: "Open source.<br />Zero telemetry.",
      pr_lead: "A file manager touches everything you care about. Arbor stays completely local, transparent, and MIT-licensed.",
      pr1_h: "100% Open Source (MIT)",
      pr1_p: "Every line of Swift is public on GitHub. Audit it, customize it, or build it yourself with XcodeGen in seconds.",
      pr2_h: "Apple Notarized & App Store Sandboxed",
      pr2_p: "Direct GitHub releases are signed with Developer ID and notarized by Apple with Sparkle EdDSA updates. Prefer full App Sandbox? Install Arbor Files via TestFlight / App Store.",
      pr3_h: "Zero Analytics, Zero Accounts",
      pr3_p: "No sign-in, no subscription, no background telemetry. Arbor never phones home except when checking signed Sparkle release feeds.",
      pr4_h: "Respects macOS Safety",
      pr4_p: "Normal Delete moves safely to macOS Trash, permanent delete confirms first, and every file change is recorded as reversible Undo data.",
      dl_title: "Arbor for macOS",
      dl_ver: "Version 0.4.0 · Signed & Notarized",
      dl_btn: "Download ZIP (2.5 MB)",
      dl_tf: "TestFlight Beta",
      dl_req: "Requires macOS 14.0 Sonoma or later · Universal (Apple Silicon & Intel)",
      ed1_n: "Direct Download",
      ed1_b: "Recommended",
      ed1_d: "Apple notarized, Sparkle auto-updates, supports setting Arbor as your default folder viewer.",
      ed2_n: "Arbor Files (App Store)",
      ed2_d: "Fully App Sandboxed edition with one-time disk access grant via security-scoped bookmarks.",
      copy: "Copy",
      copied: "Copied",
      dl_langs: "Available in English, 简体中文, 繁體中文, 日本語, 한국어, Español, Français, Deutsch, Português (Brasil), Italiano, and Русский.",
      faq_title: "Frequently Asked Questions",
      q1: "How is Arbor different from Finder?",
      a1: "Arbor recreates the Windows 11 File Explorer workflow natively in Swift & AppKit: Enter opens items, F2 renames, ⌘X/⌘V performs real Cut & Paste, Backspace navigates back, breadcrumbs are clickable and editable, and built-in archive browsing, Dual-Pane mode, and multi-tab Properties are included out of the box.",
      q2: "Direct Download vs. App Store (Arbor Files) — which should I choose?",
      a2: "Both are built from the exact same open-source codebase. Direct Download is signed & notarized by Apple, includes Sparkle automatic updates, and lets you set Arbor as your Mac’s default folder viewer. Arbor Files on TestFlight / Mac App Store runs inside macOS App Sandbox and asks once for disk access.",
      q3: "Can I browse ZIP and TAR archives without extracting them?",
      a3: "Yes! Double-click any .zip, .tar, .tar.gz, .tar.bz2, or .tar.xz file to browse inside like a normal folder. You can preview files inside archives with Spacebar Quick Look, extract single items, or compress selected files into any of the 5 formats.",
      q4: "Can I customize the right-click “New ▸” menu?",
      a4: "Yes. Plain text (.txt), Markdown (.md), Rich Text (.rtf), Shell Script (.sh), and ZIP are always available; Microsoft Office, LibreOffice, and WPS document templates appear automatically only when those apps are installed. Drop any custom file into ~/Library/Application Support/Arbor/Templates/ to add your own templates.",
      q5: "Can I turn off tabs or show a classic in-window menu bar?",
      a5: "Both are configurable in Settings (⌘,). Turn off “Enable tabs” under General if you prefer single-window browsing, or turn on “Always show menus” under View to display a classic File · Edit · View · Go menu bar directly under the title bar.",
      q6: "Is Arbor really free and open source?",
      a6: "Yes — Arbor is released under the permissive MIT License with full source code on GitHub, zero tracking, and zero subscriptions.",
      ft_dl: "Download v0.4.0",
      ft_note: "macOS, Finder, Quick Look, and Spotlight are trademarks of Apple Inc. Windows and File Explorer are trademarks of Microsoft Corporation. Arbor is an independent open-source project.",
      ft_mit: "MIT License",
    },
    zh: {
      nav_highlights: "亮点",
      nav_familiar: "顺手体验",
      nav_views: "视图",
      nav_shortcuts: "快捷键",
      nav_power: "效率工具",
      nav_faq: "问答",
      nav_download: "下载",
      notes_title: "备忘录",
      notes_heading: "为什么换用 Arbor",
      notes_1: "⌘X / ⌘V 真正的剪切与粘贴",
      notes_2: "回车打开，F2 直接重命名",
      notes_3: "像文件夹一样直接浏览 .zip / .tar.gz",
      notes_4: "双栏视图并行管理文件",
      hero_pill: "v0.4.0 · 免费开源 · macOS 14+",
      hero_tag: "原生重构于 macOS 的 Windows 文件资源管理器。",
      hero_sub: "真正的剪切粘贴、F2 重命名、可编辑面包屑地址栏、文件夹树、内置压缩包浏览与双栏模式 —— 纯 Swift & AppKit 从零打造。",
      hero_dl: "下载 Mac 版",
      hero_tf: "加入 TestFlight",
      hero_meta: "Apple 官方公证 · 2.5 MB · Apple Silicon & Intel 通用",
      hero_cap_1: "纯 Swift & AppKit 原生打造。",
      hero_cap_2: " 秒开零延迟，Mac 的丝滑速度，Windows 的肌肉记忆。",
      hl_eyebrow: "纯原生架构",
      hl_title_1: "熟悉的资源管理器手感，",
      hl_title_2: "原生的 Mac 速度。",
      hl_lead: "没有 Electron 套壳，没有迟缓的网页视图。Arbor 直接构建于 <strong>AppKit、Spotlight 与 Quick Look</strong> 之上，让 Mac 保持轻快，让双手立刻顺手。",
      p1_top: "纯 Swift & AppKit",
      p1_title: "Electron 或网页套壳",
      p1_desc: "仅 2.5 MB 的原生应用，启动即开，异步图标与缩略图加载，Spotlight 极速搜索，完美支持深色模式。",
      p2_top: "每文件夹独立记忆",
      p2_title: "种经典资源管理器布局",
      p2_desc: "详细信息、列表、小/中/大/超大图标、平铺与内容 —— 每个文件夹独立记忆布局、排序与分组方式。",
      p3_top: "地道原生术语",
      p3_title: "种内置界面语言",
      p3_desc: "支持简体中文、繁體中文、English、日本語、한국어、Español、Français、Deutsch、Português、Italiano 与 Русский，设置内一键切换。",
      learn_more: "了解更多 ›",
      see_views: "查看全部视图 ›",
      dl_now: "立即下载 ›",
      bw1_label: "真正的剪切、复制与粘贴",
      bw1_desc: "<strong>剪切即移动文件。</strong>被剪切的项目自动半透明提示，按 <strong>Esc</strong> 即可取消；所有移动、复制、重命名与删除均支持全局 <strong>⌘Z 撤销</strong>。",
      bw2_label: "内置压缩解压与虚拟目录浏览",
      bw2_mid: "直接浏览内部",
      bw2_end: "空格预览 / 解压",
      bw2_desc: "<strong>无需先解压即可查看压缩包。</strong>双击 .zip、.tar.gz、.tar.bz2、.tar.xz、.tar 直接进入浏览，支持空格 Quick Look 预览与 5 种格式压缩。",
      cmp_eyebrow: "符合直觉",
      cmp_title: "不再和访达较劲。",
      cmp_lead: "从 Windows 换到 Mac，不该被迫重学几十年养成的操作习惯。Arbor 保留 Windows 11 文件资源管理器的每一处顺手细节，同时保持 <strong>100% macOS 原生质感</strong>。",
      cmp_old_k: "默认访达的别扭之处",
      cmp_old_h: "处处反直觉",
      cmp_old_1: "按下回车键变成了重命名，而不是打开文件",
      cmp_old_2: "⌘X 无法剪切文件，还要记着粘贴时按 ⌥⌘V",
      cmp_old_3: "没有可折叠的左侧文件夹树，也没有可键入路径的地址栏",
      cmp_old_4: "右键不能新建常用文档，不能浏览压缩包，也没有双栏",
      cmp_new_k: "换用 Arbor 之后",
      cmp_new_h: "上手即顺手",
      cmp_new_1: "回车打开，F2 仅选中文件名重命名，退格键直接返回",
      cmp_new_2: "⌘X 剪切并半透明高亮，⌘V 移动，Esc 取消",
      cmp_new_3: "完整文件夹树、面包屑导航、最后一列外点击呼出目录菜单并支持框选",
      cmp_new_4: "智能“新建 ▸”菜单、内置压缩解压浏览、可选双栏与窗口内菜单栏",
      c3_1_h: "能直接敲路径和命令的地址栏",
      c3_1_p: "点击空白或按 <span class=\"code-chip\">⌘L</span> / <span class=\"code-chip\">F4</span> 即可输入 <span class=\"code-chip\">~/Downloads</span>、<span class=\"code-chip\">\\\\nas\\share</span>，甚至输入 <span class=\"code-chip\">cmd</span> / <span class=\"code-chip\">zsh</span> 在当前目录打开终端。",
      c3_2_h: "真正好用的文件夹合并",
      c3_2_p: "复制同名文件夹时仅顶层询问一次，子目录静默合并，只针对冲突文件弹出替换、跳过或保留两者。",
      c3_3_h: "最后一列右侧即是目录空白",
      c3_3_p: "在详细信息视图中，点击或拖动最后一列右侧的空白区域，可直接取消选择、拉框多选或右键打开文件夹菜单。",
      vw_eyebrow: "视图与窗格",
      vw_title: "每种视图，恰到好处。",
      vw_lead: "使用 <strong>⌃⇧1–8</strong> 秒切 8 种布局，或用 <strong>⌘+ / ⌘−</strong> 平滑缩放。随时开关预览窗格、详细信息窗格、双栏视图、标签页与窗口内菜单栏。",
      tab_details: "详细信息 + 窗格",
      tab_dark: "深色模式大图标",
      tab_grouped: "可折叠分组",
      tab_thismac: "此 Mac",
      tab_settings: "文件夹选项",
      tab_properties: "多标签属性",
      vw_c1_h: "双栏视图 (⌥⌘2)",
      vw_c1_p: "一键将窗口拆分为左右独立双栏，按 <span class=\"code-chip\">F6</span> 快速切换焦点，跨目录拖拽和对比文件效率翻倍。",
      vw_c2_h: "标签页自由开关",
      vw_c2_p: "支持原生 macOS 标签页、中键新标签打开、<span class=\"code-chip\">⇧⌘T</span> 恢复关闭标签与 <span class=\"code-chip\">⇧⌘D</span> 复制标签 —— 也可在设置中一键关闭标签功能。",
      vw_c3_h: "可选窗口内菜单栏",
      vw_c3_p: "习惯标题栏下方显示「文件 · 编辑 · 视图 · 前往」？在文件夹选项中勾选“始终显示菜单”即可开启（默认关闭）。",
      kb_eyebrow: "键盘优先",
      kb_title: "双手无需离开键盘。",
      kb_lead: "Windows 资源管理器与 macOS 原生快捷键双轨并行。点击下方任意按键组合查看在 Arbor 中的效果。",
      pw_eyebrow: "为进阶用户打造",
      pw_title: "远不止文件浏览器。",
      pw_lead: "内置多格式压缩解压与目录化浏览、智能<strong>新建 ▸</strong> 模板、带校验和与权限的多标签属性窗口、Spotlight 语法筛选搜索，开箱即用。",
      nd1_t: "压缩、解压与压缩包浏览",
      nd1_d: "支持压缩为 .zip、.tar.gz、.tar.bz2、.tar.xz、.tar；支持解压到当前位置/指定目录，双击压缩包直接浏览并用空格预览内部文件。",
      nd2_t: "智能“新建 ▸”菜单",
      nd2_d: "内置 .txt、.md、.rtf、.sh、.zip；仅在已安装 Word、Excel、PowerPoint、LibreOffice 或 WPS 时才显示对应文档模板，并支持自定义模板文件夹。",
      nd3_t: "常规 · 详细信息 · 权限",
      nd3_d: "查看照片 EXIF 拍摄参数，按需计算 SHA-256 与 MD5 校验和并一键复制，直接可视化修改 POSIX rwx 权限。",
      pw_c1_h: "Spotlight 高级搜索语法",
      pw_c1_p: "支持 <span class=\"code-chip\">kind:image</span>、<span class=\"code-chip\">ext:pdf</span>、<span class=\"code-chip\">size:&gt;10MB</span>、<span class=\"code-chip\">modified:week</span> 以及通配符 <span class=\"code-chip\">IMG_????.jpg</span>。",
      pw_c2_h: "图片快捷操作",
      pw_c2_p: "右键图片即可向左/向右旋转 90°，或一键设为桌面背景，无需打开第三方软件。",
      pw_c3_h: "创建替身与发送到 ▸",
      pw_c3_p: "一键创建访达兼容替身、粘贴替身，或直接发送到桌面、压缩为 ZIP 或拷贝到外接移动硬盘。",
      ev_eyebrow: "日常打磨",
      ev_title: "把每个高频细节做到极致。",
      ev1_h: "网络驱动器与“此 Mac”",
      ev1_p: "支持通过 <span class=\"code-chip\">\\\\server\\share</span> 或 <span class=\"code-chip\">smb://</span> 连接 SMB/AFP/NFS/WebDAV，启动自动重连，在“此 Mac”直观查看所有磁盘容量条与收藏夹。",
      ev2_h: "全局快捷键随叫随到",
      ev2_p: "可配置类似 Win+E 的全局快捷键（如 ⌥⌘E）在任意 App 中秒开新窗口，直装版还支持设为系统默认文件夹查看器。",
      ev3_h: "批量重命名与扩展名保护",
      ev3_p: "选中多张照片按 F2 即可批量重命名为 Holiday (1).jpg、Holiday (2).jpg，修改可见扩展名时温和提醒，随时 ⌘Z 撤销。",
      ev4_h: "快速访问与文件收藏夹",
      ev4_p: "常用文件夹固定到侧栏快速访问，重要文件星标至“此 Mac”收藏夹，搭配最近使用的文件与常用文件夹记录。",
      pr_eyebrow: "开放透明",
      pr_title: "完全开源。<br />零数据追踪。",
      pr_lead: "文件管理器触及你电脑上最私密的一切。Arbor 完全离线运行，代码以 MIT 协议公开。",
      pr1_h: "100% MIT 开源",
      pr1_p: "全部 Swift 源码公开托管于 GitHub，随时审计、修改或使用 XcodeGen 本地秒级构建。",
      pr2_h: "Apple 官方公证 + App Store 沙盒版",
      pr2_p: "GitHub 直装版经 Developer ID 签名与 Apple 公证，支持 Sparkle 签名自动更新；偏好严格沙盒可选 TestFlight / App Store 版（Arbor Files）。",
      pr3_h: "无账号、无订阅、无遥测",
      pr3_p: "无需登录，没有付费墙，不收集任何使用统计，除检查签名更新外不主动发起任何网络请求。",
      pr4_h: "尊重 macOS 文件安全机制",
      pr4_p: "普通删除安全移入废纸篓，永久删除二次确认，每次文件变动均记录为可逆的撤销栈。",
      dl_title: "Arbor for macOS",
      dl_ver: "版本 0.4.0 · 已通过 Apple 签名公证",
      dl_btn: "下载 ZIP (2.5 MB)",
      dl_tf: "TestFlight 公测",
      dl_req: "需要 macOS 14.0 Sonoma 或更高版本 · Apple Silicon & Intel 通用",
      ed1_n: "GitHub 直装版",
      ed1_b: "推荐",
      ed1_d: "Apple 公证，支持 Sparkle 自动更新及设为默认文件夹查看器。",
      ed2_n: "Arbor Files (App Store)",
      ed2_d: "完整 App Sandbox 沙盒版本，通过安全作用域书签一次授权磁盘访问。",
      copy: "复制",
      copied: "已复制",
      dl_langs: "内置支持 简体中文、繁體中文、English、日本語、한국어、Español、Français、Deutsch、Português (Brasil)、Italiano 与 Русский。",
      faq_title: "常见问题",
      q1: "Arbor 和 macOS 自带的访达有什么区别？",
      a1: "Arbor 使用纯 Swift & AppKit 原生还原 Windows 11 文件资源管理器的核心工作流：回车打开、F2 重命名、⌘X/⌘V 真剪切粘贴、退格返回、可点击和输入路径的面包屑地址栏，并内置压缩包直接浏览、双栏视图和多标签属性窗口。",
      q2: "GitHub 直装版和 App Store（Arbor Files）该选哪个？",
      a2: "两者来自完全相同的开源代码库。GitHub 直装版经 Apple 公证、支持 Sparkle 自动更新，并可将 Arbor 设为默认文件夹查看器；TestFlight / Mac App Store 版运行在完整的 App Sandbox 沙盒环境中，只需首次授权磁盘即可使用。",
      q3: "可以不解压直接浏览 ZIP 和 TAR 压缩包吗？",
      a3: "可以！双击 .zip、.tar、.tar.gz、.tar.bz2 或 .tar.xz 即可像普通文件夹一样进入浏览，支持空格 Quick Look 预览内部文件、提取单个条目，也支持右键将文件压缩为 5 种格式。",
      q4: "右键“新建 ▸”菜单可以自定义吗？",
      a4: "可以。纯文本 (.txt)、Markdown (.md)、富文本 (.rtf)、Shell 脚本 (.sh) 与 ZIP 始终可用；Microsoft Office、LibreOffice 与 WPS 文档模板仅在检测到本机安装了对应软件时才会显示。将任意文件放入 ~/Library/Application Support/Arbor/Templates/ 还可添加个人模板。",
      q5: "可以关闭标签页，或显示传统窗口内菜单栏吗？",
      a5: "都可以！在设置 (⌘,) 的「常规」中可随时关闭“启用标签页”；在「查看」中勾选“始终显示菜单”即可在窗口标题栏下方显示经典菜单栏。",
      q6: "Arbor 真的免费且开源吗？",
      a6: "是的，Arbor 采用宽松的 MIT 协议在 GitHub 开源，永久免费、无广告、无追踪。",
      ft_dl: "下载 v0.4.0",
      ft_note: "macOS、Finder、Quick Look 与 Spotlight 为 Apple Inc. 商标；Windows 与 File Explorer 为 Microsoft Corporation 商标。Arbor 为独立开源项目。",
      ft_mit: "MIT 开源许可",
    },
    ja: {
      nav_highlights: "特長",
      nav_familiar: "使い心地",
      nav_views: "表示",
      nav_shortcuts: "ショートカット",
      nav_power: "高機能",
      nav_faq: "FAQ",
      nav_download: "ダウンロード",
      notes_title: "メモ",
      notes_heading: "Arbor を選ぶ理由",
      notes_1: "⌘X / ⌘V で本当の切り取り＆貼り付け",
      notes_2: "Enter で開く、F2 で名前変更",
      notes_3: ".zip / .tar.gz をフォルダーのように閲覧",
      notes_4: "デュアルペインで並行作業",
      hero_pill: "v0.4.0 · 無料・オープンソース · macOS 14+",
      hero_tag: "Windows エクスプローラーの体験を、macOS ネイティブで。",
      hero_sub: "切り取り＆貼り付け、F2 リネーム、編集可能なパンくずバー、フォルダーツリー、アーカイブ閲覧、デュアルペインを純粋な Swift & AppKit で構築。",
      hero_dl: "Mac 版をダウンロード",
      hero_tf: "TestFlight に参加",
      hero_meta: "Apple 公証済み · 2.5 MB · Apple Silicon & Intel 対応",
      hero_cap_1: "純粋な Swift & AppKit 製。",
      hero_cap_2: " 一瞬で起動、Mac の速さ、使い慣れた操作感。",
      hl_eyebrow: "完全ネイティブ",
      hl_title_1: "エクスプローラーの操作感、",
      hl_title_2: "Mac ネイティブの速さ。",
      hl_lead: "Electron も WebView も一切なし。<strong>AppKit、Spotlight、Quick Look</strong> に直接統合し、軽快な動作と自然な使い心地を両立しました。",
      p1_top: "純粋な Swift & AppKit",
      p1_title: "Electron・WebView ゼロ",
      p1_desc: "わずか 2.5 MB のネイティブバイナリ。高速起動、非同期サムネイル、Spotlight 検索、完全ダークモード対応。",
      p2_top: "フォルダーごとに記憶",
      p2_title: "種類のクラシック表示",
      p2_desc: "詳細、一覧、小〜特大アイコン、並べて表示、コンテンツ。各フォルダーの表示・並べ替え・グループを記憶します。",
      p3_top: "自然な日本語表現",
      p3_title: "言語に標準対応",
      p3_desc: "日本語、English、简体中文、繁體中文、한국어 など 11 言語を内蔵。設定画面からいつでも切り替え可能です。",
      learn_more: "詳しく見る ›",
      see_views: "表示モードを見る ›",
      dl_now: "ダウンロード ›",
      bw1_label: "本当の切り取り・コピー・貼り付け",
      bw1_desc: "<strong>切り取りでそのまま移動。</strong>切り取った項目は半透明になり、<strong>Esc</strong> でキャンセル可能。すべての操作は <strong>⌘Z</strong> で元に戻せます。",
      bw2_label: "アーカイブ閲覧＆圧縮・展開",
      bw2_mid: "フォルダーとして閲覧",
      bw2_end: "Quick Look・展開",
      bw2_desc: "<strong>展開せずに中身を確認。</strong>.zip / .tar.gz / .tar.bz2 / .tar.xz / .tar をダブルクリックで閲覧でき、Space でプレビューや 5 形式への圧縮に対応。",
      cmp_eyebrow: "迷わない設計",
      cmp_title: "もう Finder で迷わない。",
      cmp_lead: "Windows から Mac へ移行しても、長年身についた操作感はそのまま。Windows 11 エクスプローラーの快適さを <strong>100% macOS ネイティブ</strong> で届けます。",
      cmp_old_k: "標準 Finder のストレス",
      cmp_old_h: "小さな違和感の積み重ね",
      cmp_old_1: "Enter キーで開かず名前変更になってしまう",
      cmp_old_2: "⌘X でファイルを切り取れず、⌥⌘V を覚える必要がある",
      cmp_old_3: "折りたたみフォルダーツリーや編集できるアドレスバーがない",
      cmp_old_4: "右クリック新規作成・アーカイブ閲覧・デュアルペインがない",
      cmp_new_k: "Arbor なら",
      cmp_new_h: "初日から手に馴染む",
      cmp_new_1: "Enter で開く、F2 でベース名リネーム、Backspace で戻る",
      cmp_new_2: "⌘X で半透明切り取り、⌘V で移動、Esc で取り消し",
      cmp_new_3: "フォルダーツリー、パンくずバー、最終列の右側クリックで空白メニュー＆範囲選択",
      cmp_new_4: "スマート新規作成、圧縮・展開ブラウザ、デュアルペイン＆ウィンドウ内メニューバー",
      c3_1_h: "パスもコマンドも打てるアドレスバー",
      c3_1_p: "空白クリックまたは <span class=\"code-chip\">⌘L</span> / <span class=\"code-chip\">F4</span> で <span class=\"code-chip\">~/Downloads</span> や <span class=\"code-chip\">\\\\nas\\share</span> を入力。<span class=\"code-chip\">cmd</span> / <span class=\"code-chip\">zsh</span> でターミナル起動も可能。",
      c3_2_h: "賢いフォルダー統合",
      c3_2_p: "既存フォルダーへのコピー時は最上位で一度だけ確認。サブフォルダーは自動統合し、重複ファイルだけ置換・スキップ・両方保持を選べます。",
      c3_3_h: "列の外側は自然な空白領域",
      c3_3_p: "詳細表示で最終列の右側をクリックまたはドラッグすると、選択解除、矩形選択、フォルダーのコンテキストメニュー表示が行えます。",
      vw_eyebrow: "表示とペイン",
      vw_title: "あらゆる表示を自在に。",
      vw_lead: "<strong>⌃⇧1–8</strong> で 8 種類のレイアウトを瞬時に切り替え、<strong>⌘+ / ⌘−</strong> で拡大縮小。プレビュー、詳細、デュアルペイン、タブ、メニューバーも自由に設定。",
      tab_details: "詳細 + 詳細ペイン",
      tab_dark: "大アイコン (ダーク)",
      tab_grouped: "折りたたみグループ",
      tab_thismac: "この Mac",
      tab_settings: "フォルダー オプション",
      tab_properties: "プロパティ",
      vw_c1_h: "デュアルペイン (⌥⌘2)",
      vw_c1_p: "1 つのウィンドウを左右 2 ペインに分割。<span class=\"code-chip\">F6</span> でフォーカスを切り替え、ファイル移動や比較を快適に。",
      vw_c2_h: "タブのオン / オフ",
      vw_c2_p: "中クリックで新しいタブ、<span class=\"code-chip\">⇧⌘T</span> で閉じたタブを復元、<span class=\"code-chip\">⇧⌘D</span> で複製。設定からタブ機能自体をオフにもできます。",
      vw_c3_h: "ウィンドウ内メニューバー（任意）",
      vw_c3_p: "タイトルバー直下に「ファイル・編集・表示・移動」を表示したい場合は、フォルダー オプションで「常にメニューを表示する」をオンにできます。",
      kb_eyebrow: "キーボード中心",
      kb_title: "手を離さず、すべて完結。",
      kb_lead: "Windows エクスプローラーと macOS 標準のショートカットが両方使えます。下のキーをクリックして動作を確認できます。",
      pw_eyebrow: "パワーユーザー機能",
      pw_title: "単なるファイラーを超えて。",
      pw_lead: "アーカイブ圧縮・展開＆閲覧、スマート<strong>新規作成 ▸</strong>、チェックサム付き多タブプロパティ、Spotlight フィルター検索をすべて内蔵。",
      nd1_t: "圧縮・展開＆アーカイブ閲覧",
      nd1_d: ".zip / .tar.gz / .tar.bz2 / .tar.xz / .tar への圧縮と展開に対応。ダブルクリックで中身を閲覧し、Space で Quick Look プレビュー。",
      nd2_t: "スマート新規作成メニュー",
      nd2_d: ".txt / .md / .rtf / .sh / .zip は常時利用可能。Word・Excel・PowerPoint・LibreOffice・WPS はインストール時のみ自動表示されます。",
      nd3_t: "全般・詳細・アクセス権",
      nd3_d: "写真 EXIF 情報、オンデマンド SHA-256 / MD5 チェックサム計算＆コピー、POSIX rwx 権限のライブ編集に対応。",
      pw_c1_h: "Spotlight 検索フィルター",
      pw_c1_p: "<span class=\"code-chip\">kind:image</span>、<span class=\"code-chip\">ext:pdf</span>、<span class=\"code-chip\">size:&gt;10MB</span>、<span class=\"code-chip\">modified:week</span> やワイルドカード検索に対応。",
      pw_c2_h: "画像クイック操作",
      pw_c2_p: "右クリックから画像を 90° 左右回転したり、ワンクリックでデスクトップ背景に設定できます。",
      pw_c3_h: "エイリアス作成＆送る ▸",
      pw_c3_p: "Finder 互換エイリアス作成、エイリアス貼り付け、デスクトップ・ZIP 圧縮・外付けドライブへの「送る」メニューを搭載。",
      ev_eyebrow: "日々の快適さ",
      ev_title: "細部まで、妥協なく。",
      ev1_h: "ネットワークドライブ＆この Mac",
      ev1_p: "<span class=\"code-chip\">\\\\server\\share</span> や <span class=\"code-chip\">smb://</span> で SMB/AFP/NFS/WebDAV に接続。起動時自動再接続やドライブ容量バー、お気に入り一覧を表示。",
      ev2_h: "どこからでも即起動",
      ev2_p: "Windows の Win+E のようにグローバルショートカット (⌥⌘E など) で任意のアプリから新しいウィンドウを開けます。",
      ev3_h: "一括リネーム＆拡張子保護",
      ev3_p: "複数ファイルを選んで F2 を押すだけで連番リネーム。拡張子変更時の確認ダイアログと ⌘Z による元に戻すも完備。",
      ev4_h: "クイック アクセス＆お気に入り",
      ev4_p: "よく使うフォルダーをサイドバーにピン留めし、大切なファイルをお気に入りに追加。最近使ったファイルにもすぐ戻れます。",
      pr_eyebrow: "透明性と安心",
      pr_title: "オープンソース。<br />テレメトリゼロ。",
      pr_lead: "大切なファイルを扱うアプリだからこそ、完全ローカル動作・MIT ライセンスで公開しています。",
      pr1_h: "100% MIT オープンソース",
      pr1_p: "すべての Swift ソースコードを GitHub で公開。監査もカスタマイズも XcodeGen によるローカルビルドも自由です。",
      pr2_h: "Apple 公証版 & App Store サンドボックス版",
      pr2_p: "GitHub 版は Developer ID 署名＆Apple 公証済み（Sparkle 自動更新付き）。App Sandbox を好む場合は TestFlight / App Store 版（Arbor Files）を選べます。",
      pr3_h: "アカウント不要・追跡なし",
      pr3_p: "ログインもサブスクリプションも解析送信も一切なし。署名済み更新フィードの確認以外は通信しません。",
      pr4_h: "macOS の安全設計を尊重",
      pr4_p: "通常の削除は安全にゴミ箱へ移動。完全削除は確認を挟み、すべての変更が元に戻せる設計です。",
      dl_title: "Arbor for macOS",
      dl_ver: "バージョン 0.4.0 · 署名・Apple 公証済み",
      dl_btn: "ZIP をダウンロード (2.5 MB)",
      dl_tf: "TestFlight ベータ",
      dl_req: "macOS 14.0 Sonoma 以降 · Universal (Apple Silicon & Intel)",
      ed1_n: "ダイレクト版 (GitHub)",
      ed1_b: "おすすめ",
      ed1_d: "Apple 公証済み、Sparkle 自動更新、デフォルトのフォルダービューアー設定に対応。",
      ed2_n: "Arbor Files (App Store)",
      ed2_d: "完全 App Sandbox 対応版。初回にディスクアクセスを一度だけ許可して利用します。",
      copy: "コピー",
      copied: "コピーしました",
      dl_langs: "日本語、English、简体中文、繁體中文、한국어、Español、Français、Deutsch、Português (Brasil)、Italiano、Русский に対応。",
      faq_title: "よくある質問",
      q1: "Finder との違いは何ですか？",
      a1: "Arbor は Windows 11 エクスプローラーの操作体系を Swift & AppKit でネイティブ再現しています。Enter で開く、F2 リネーム、⌘X/⌘V の切り取り移動、Backspace で戻る、編集できるパンくずバー、アーカイブ閲覧、デュアルペインを標準搭載しています。",
      q2: "ダイレクト版と App Store 版（Arbor Files）はどちらを選ぶべき？",
      a2: "どちらも同じオープンソースコードからビルドされています。Sparkle 自動更新や既定のフォルダービューアー設定を使いたい場合はダイレクト版、完全な App Sandbox 環境を重視する場合は TestFlight / App Store 版をおすすめします。",
      q3: "ZIP や TAR アーカイブを展開せずに閲覧できますか？",
      a3: "はい。.zip / .tar / .tar.gz / .tar.bz2 / .tar.xz をダブルクリックすると通常のフォルダーのように中身を閲覧でき、Space キーで Quick Look プレビューや個別展開が行えます。",
      q4: "右クリックの「新規作成 ▸」メニューはカスタマイズできますか？",
      a4: "はい。.txt / .md / .rtf / .sh / .zip は常に利用でき、Microsoft Office・LibreOffice・WPS はインストール済みの場合のみ自動表示されます。~/Library/Application Support/Arbor/Templates/ に置いたファイルも追加されます。",
      q5: "タブを無効にしたり、ウィンドウ内メニューバーを表示できますか？",
      a5: "どちらも設定 (⌘,) から切り替えられます。「全般」でタブの有効/無効を、「表示」で「常にメニューを表示する」をオン/オフできます。",
      q6: "本当に無料・オープンソースですか？",
      a6: "はい、MIT ライセンスの完全無料オープンソースソフトウェアです。広告もサブスクリプションもありません。",
      ft_dl: "v0.4.0 をダウンロード",
      ft_note: "macOS、Finder、Quick Look、Spotlight は Apple Inc. の商標です。Windows、File Explorer は Microsoft Corporation の商標です。Arbor は独立したオープンソースプロジェクトです。",
      ft_mit: "MIT ライセンス",
    },
  };

  const SHOTS = {
    details: {
      en: ["Details View + Details Pane", "Sortable columns, pill breadcrumbs, command bar, and live EXIF & folder metadata on the right."],
      zh: ["详细信息视图 + 详细信息窗格", "可排序列、圆角胶囊面包屑地址栏、命令栏，以及右侧实时 EXIF 与目录统计窗格。"],
      ja: ["詳細表示 + 詳細ペイン", "並べ替え可能な列、カプセル型パンくずバー、コマンドバー、右側のリアルタイム詳細ペイン。"],
    },
    "photos-dark": {
      en: ["Large Icons in Dark Mode", "Native macOS Dark Mode with asynchronous Quick Look thumbnails and live image details."],
      zh: ["深色模式大图标视图", "原生 macOS 深色模式，搭配异步高清缩略图加载与实时图片信息面板。"],
      ja: ["ダークモード大アイコン", "ネイティブ macOS ダークモードで高速サムネイルと写真メタデータを快適に表示。"],
    },
    grouped: {
      en: ["Collapsible Groups", "Group by Type, Date modified, Name, or Size — click any group header to fold or expand."],
      zh: ["可折叠分组视图", "按类型、修改日期、名称或大小分组，点击任意分组标题即可一键折叠或展开。"],
      ja: ["折りたたみグループ", "種類・更新日時・名前・サイズでグループ化。見出しクリックで素早く開閉できます。"],
    },
    thismac: {
      en: ["This Mac Overview", "User folders, mounted drives with rounded capacity bars, mapped network shares, and Favorites."],
      zh: ["“此 Mac”总览页", "常用用户目录、带圆角容量条的磁盘驱动器、映射网络位置与文件收藏夹一目了然。"],
      ja: ["「この Mac」概要", "ユーザーフォルダー、容量バー付きドライブ、ネットワーク場所、お気に入りを一覧表示。"],
    },
    settings: {
      en: ["Explorer Folder Options", "Three-tab Settings dialog with Enable Tabs, Language selector, Always Show Menus, and Advanced view options."],
      zh: ["经典的“文件夹选项”", "三标签页设置窗口，支持开关标签页、切换 11 种语言、开启窗口内菜单栏及完整高级选项。"],
      ja: ["フォルダー オプション", "タブ切替、11 言語選択、ウィンドウ内メニューバー表示など Explorer 流の 3 タブ設定。"],
    },
    properties: {
      en: ["Multi-Tab Properties Dialog", "General stats, Details with EXIF & on-demand SHA-256/MD5 checksums, and live POSIX Permissions editor."],
      zh: ["多标签“属性”窗口", "包含常规统计、带 EXIF 与 SHA-256/MD5 校验和的详细信息，以及可视化 POSIX 权限编辑。"],
      ja: ["多タブ プロパティ", "全般統計、EXIF＆SHA-256/MD5 チェックサム、POSIX アクセス権編集を 1 つに集約。"],
    },
  };

  const SHORTCUTS = [
    {
      caps: ["↵ Enter"],
      en: ["Open files, folders & archives", "Press Enter to launch files, enter folders, or step directly inside .zip and .tar.gz archives — never accidentally rename."],
      zh: ["打开文件、文件夹与压缩包", "按下回车即可打开文件、进入文件夹或直接浏览 .zip / .tar.gz 压缩包，再也不会误触重命名。"],
      ja: ["ファイル・フォルダー・アーカイブを開く", "Enter で開く自然な操作。アーカイブの中身もそのまま閲覧できます。"],
    },
    {
      caps: ["F2"],
      en: ["Inline & Batch Rename", "Highlights only the base filename so you keep the extension intact. Select multiple files to rename them sequentially."],
      zh: ["行内重命名与批量重命名", "自动仅选中主文件名保留扩展名；多选文件后按 F2 即可自动编号批量重命名。"],
      ja: ["インライン＆一括リネーム", "拡張子を除いたファイル名のみを選択。複数選択時は連番で一括変更します。"],
    },
    {
      caps: ["⌘", "+", "X", "→", "⌘", "+", "V"],
      en: ["Real Cut & Paste (Esc cancels)", "Cuts files with a visual dimmed state, moves them on Paste, works with Finder, and cancels cleanly with Esc."],
      zh: ["真正的剪切与粘贴（Esc 取消）", "剪切后图标半透明显示，粘贴即移动，兼容访达剪贴板，按 Esc 随时取消。"],
      ja: ["切り取り＆貼り付け (Esc で取消)", "切り取り項目を半透明表示し、貼り付けで移動。Finder とも連携し Esc で取り消せます。"],
    },
    {
      caps: ["⌥", "+", "←", "/", "⌥", "+", "↑"],
      en: ["Back, Forward & Up One Level", "Navigate history with ⌥← / ⌥→ or Backspace, and jump to the parent folder with ⌥↑ — selecting the folder you came from."],
      zh: ["后退、前进与返回上一级", "用 ⌥← / ⌥→ 或 Backspace 浏览历史，按 ⌥↑ 返回上级目录并自动选中刚才离开的文件夹。"],
      ja: ["戻る・進む・上の階層へ", "⌥← / ⌥→ や Backspace で履歴移動、⌥↑ で親フォルダーへ戻り元の項目を選択します。"],
    },
    {
      caps: ["⌥", "+", "Enter"],
      en: ["Multi-Tab Properties", "Instantly open General, Details (EXIF + SHA-256/MD5 checksums), and POSIX Permissions for any selection."],
      zh: ["打开多标签属性窗口", "随时查看常规信息、EXIF 与 SHA-256/MD5 校验和，以及可视化修改 POSIX 权限。"],
      ja: ["多タブ プロパティを開く", "全般、詳細 (EXIF・SHA-256/MD5)、アクセス権を瞬時に確認・編集できます。"],
    },
    {
      caps: ["⌥", "+", "⌘", "+", "2"],
      en: ["Dual-Pane Split & F6 Focus", "Open two side-by-side Explorer panes in the same window and press F6 to jump focus between them."],
      zh: ["双栏视图与 F6 切换焦点", "在同一窗口开启左右独立双栏，按 F6 在左右窗格之间瞬间切换键盘焦点。"],
      ja: ["デュアルペイン＆F6 フォーカス移動", "左右 2 ペインを並べて表示し、F6 キーで素早くフォーカスを切り替えられます。"],
    },
    {
      caps: ["Space"],
      en: ["Quick Look (Even Inside Archives)", "Preview photos, PDFs, videos, code — and even individual files nested inside .zip or .tar.gz archives."],
      zh: ["空格 Quick Look（压缩包内也可用）", "瞬间预览图片、PDF、视频和代码 —— 甚至在 .zip / .tar.gz 压缩包内部也能直接空格预览。"],
      ja: ["Quick Look（アーカイブ内も対応）", "写真・PDF・動画・コードに加え、圧縮アーカイブ内部のファイルも Space で即プレビュー。"],
    },
    {
      caps: ["F3"],
      en: ["Spotlight Search + Filter Syntax", "Focus the search box instantly and combine text with kind:image, ext:pdf, size:>10MB, or modified:week."],
      zh: ["Spotlight 搜索与高级筛选语法", "瞬间聚焦搜索框，组合使用 kind:image、ext:pdf、size:>10MB、modified:week 精准定位文件。"],
      ja: ["Spotlight 検索＆フィルター構文", "検索ボックスへ即移動。kind:image や size:>10MB、modified:week で高速絞り込み。"],
    },
  ];

  // State
  let lang = localStorage.getItem("arbor_lang");
  if (!LANGS.includes(lang)) {
    const nav = (navigator.language || "en").toLowerCase();
    lang = nav.startsWith("zh") ? "zh" : nav.startsWith("ja") ? "ja" : "en";
  }
  let currentShot = "details";
  let currentKb = 0;

  function applyLang() {
    const dict = I18N[lang];
    document.documentElement.lang = lang === "zh" ? "zh-Hans" : lang;
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const k = el.getAttribute("data-i18n");
      if (dict[k] !== undefined) el.innerHTML = dict[k];
    });
    const nextLabel = LANG_LABELS[LANGS[(LANGS.indexOf(lang) + 1) % LANGS.length]];
    document.getElementById("navLangBtn").textContent = nextLabel;
    document.getElementById("mbLangBtn").textContent = nextLabel;
    document.getElementById("ftLangBtn").textContent = LANGS.filter((l) => l !== lang).map((l) => LANG_LABELS[l]).join(" / ");
    renderShot(currentShot, false);
    renderShortcut(currentKb);
    tickClock();
    preloadShots();
  }

  function preloadShots() {
    const imgLang = lang === "zh" ? "zh" : "en";
    Object.keys(SHOTS).forEach((k) => {
      const img = new Image();
      img.src = `assets/screenshots/${k}-${imgLang}.png`;
    });
  }

  function cycleLang() {
    lang = LANGS[(LANGS.indexOf(lang) + 1) % LANGS.length];
    localStorage.setItem("arbor_lang", lang);
    applyLang();
  }

  ["navLangBtn", "mbLangBtn", "ftLangBtn"].forEach((id) => {
    document.getElementById(id)?.addEventListener("click", cycleLang);
  });

  // Live macOS Clock
  function tickClock() {
    const now = new Date();
    const locale = lang === "zh" ? "zh-CN" : lang === "ja" ? "ja-JP" : "en-US";
    const str = now.toLocaleTimeString(locale, { weekday: "short", hour: "2-digit", minute: "2-digit", hour12: false });
    const el = document.getElementById("macClock");
    if (el) el.textContent = str;
  }
  tickClock();
  setInterval(tickClock, 15000);

  // Scroll-Driven Hero Morph (Mirra-style macOS Desktop -> Framed Display)
  const stage = document.getElementById("top");
  const bezel = document.getElementById("macBezel");
  const camera = document.getElementById("macCamera");
  const caption = document.getElementById("heroCaption");
  const localnav = document.getElementById("localnav");
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  function updateHeroScroll() {
    const rect = stage.getBoundingClientRect();
    const scrollable = Math.max(1, stage.offsetHeight - window.innerHeight);
    const p = Math.min(1, Math.max(0, -rect.top / scrollable));

    if (!reducedMotion && window.innerWidth > 680) {
      const ease = p < 0.5 ? 2 * p * p : 1 - Math.pow(-2 * p + 2, 2) / 2;
      const targetW = Math.min(window.innerWidth * 0.78, 980);
      const targetH = Math.min(window.innerHeight * 0.68, 610);
      const w = window.innerWidth + (targetW - window.innerWidth) * ease;
      const h = window.innerHeight + (targetH - window.innerHeight) * ease;
      bezel.style.width = `${w}px`;
      bezel.style.height = `${h}px`;
      bezel.style.borderRadius = `${22 * ease}px`;
      bezel.style.padding = `${10 * ease}px`;
      bezel.style.transform = `translateY(${-18 * ease}px)`;
      camera.style.opacity = ease > 0.55 ? String((ease - 0.55) / 0.45) : "0";
    } else {
      bezel.style.width = "100vw";
      bezel.style.height = "100vh";
      bezel.style.borderRadius = "0px";
      bezel.style.padding = "0px";
      bezel.style.transform = "none";
      camera.style.opacity = "0";
    }

    caption.classList.toggle("show", p > 0.58);
    localnav.classList.toggle("visible", p > 0.42);
  }
  window.addEventListener("scroll", () => requestAnimationFrame(updateHeroScroll), { passive: true });
  window.addEventListener("resize", () => requestAnimationFrame(updateHeroScroll), { passive: true });
  updateHeroScroll();

  // Scroll Reveal Observer
  const io = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add("in");
        io.unobserve(entry.target);
      }
    });
  }, { threshold: 0.12 });
  document.querySelectorAll(".reveal").forEach((el) => io.observe(el));

  // Interactive Views Switcher
  const showcaseImg = document.getElementById("showcaseImg");
  const showcaseCap = document.getElementById("showcaseCap");
  const segBtns = document.querySelectorAll(".seg-btn");

  function renderShot(key, animate = true) {
    currentShot = key;
    const imgLang = lang === "zh" ? "zh" : "en";
    const src = `assets/screenshots/${key}-${imgLang}.png`;
    const [title, desc] = SHOTS[key][lang];
    segBtns.forEach((b) => {
      const active = b.dataset.shot === key;
      b.classList.toggle("active", active);
      b.setAttribute("aria-selected", String(active));
    });
    if (animate && showcaseImg.getAttribute("src") !== src) {
      showcaseImg.classList.add("fading");
      setTimeout(() => {
        showcaseImg.src = src;
        showcaseImg.alt = title;
        showcaseImg.onload = () => showcaseImg.classList.remove("fading");
        setTimeout(() => showcaseImg.classList.remove("fading"), 120);
      }, 150);
    } else {
      showcaseImg.src = src;
      showcaseImg.alt = title;
    }
    showcaseCap.innerHTML = `<strong>${title}</strong> <span>${desc}</span>`;
  }
  segBtns.forEach((btn) => btn.addEventListener("click", () => renderShot(btn.dataset.shot, true)));

  // Interactive Keyboard Showcase
  const kbdPills = document.querySelectorAll(".kbd-pick");
  const kbdActiveCaps = document.getElementById("kbdActiveCaps");
  const kbdActionTitle = document.getElementById("kbdActionTitle");
  const kbdActionDesc = document.getElementById("kbdActionDesc");

  function renderShortcut(idx) {
    currentKb = idx;
    const item = SHORTCUTS[idx];
    kbdPills.forEach((p, i) => p.classList.toggle("active", i === idx));
    kbdActiveCaps.innerHTML = item.caps
      .map((c) => (c === "+" || c === "→" || c === "/" ? `<span class="key-plus">${c}</span>` : `<span class="keycap">${c}</span>`))
      .join("");
    const [t, d] = item[lang];
    kbdActionTitle.textContent = t;
    kbdActionDesc.textContent = d;
  }

  let kbdTimer = setInterval(() => renderShortcut((currentKb + 1) % SHORTCUTS.length), 4200);
  kbdPills.forEach((pill) => {
    pill.addEventListener("click", () => {
      clearInterval(kbdTimer);
      renderShortcut(Number(pill.dataset.kb));
    });
  });

  // Subtle Bento Keycap Press Pulse
  const bentoCaps = document.querySelectorAll("#bentoKeycaps .keycap");
  if (!reducedMotion && bentoCaps.length >= 4) {
    let phase = 0;
    setInterval(() => {
      bentoCaps.forEach((c) => c.classList.remove("pressed"));
      if (phase === 0) { bentoCaps[0].classList.add("pressed"); bentoCaps[1].classList.add("pressed"); }
      if (phase === 2) { bentoCaps[2].classList.add("pressed"); bentoCaps[3].classList.add("pressed"); }
      phase = (phase + 1) % 4;
    }, 900);
  }

  // Copy SHA-256
  const copyBtn = document.getElementById("copyShaBtn");
  copyBtn?.addEventListener("click", async () => {
    const sha = document.getElementById("shaValue").textContent.trim();
    try {
      await navigator.clipboard.writeText(sha);
      copyBtn.textContent = I18N[lang].copied;
      setTimeout(() => { copyBtn.textContent = I18N[lang].copy; }, 1800);
    } catch {}
  });

  // Initial render
  applyLang();
})();
