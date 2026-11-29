(() => {
  const LANGS = ["en", "zh", "ja"];
  const LANG_LABELS = { en: "EN", zh: "中文", ja: "日本語" };

  const I18N = {
    en: {
      nav_addr: "Address Bar", nav_gallery: "Screenshots", nav_features: "Features", nav_shortcuts: "Shortcuts", nav_download: "Download", nav_star: "Star", nav_get: "Get Arbor",
      hero_badge: "v0.6.0 · Pure Swift & AppKit · 20 Languages · Open Source",
      hero_t1: "File Explorer muscle memory.", hero_t2: "Built natively for macOS.",
      hero_sub: "Click the address bar to type paths or launch <span class=\"inline-code\">zsh</span>. Cut actually moves. Enter opens. F2 renames. Double-click <span class=\"inline-code\">.7z</span> &amp; <span class=\"inline-code\">.zip</span> archives to browse inside — in a 2.1 MB native Mac app.",
      hero_dl: "Download for macOS", hero_tf: "Join TestFlight", hero_gh: "Star on GitHub",
      hero_meta: "Notarized by Apple · macOS 14+ · Apple Silicon & Intel · MIT License",
      sim_prompt: "Try it right here:", sim_addr: "⌘L / F4 Direct Path", sim_cut: "⌘X Cut & Paste", sim_f2: "F2 Rename", sim_zip: "Browse .zip", sim_new: "+ New Folder",
      addr_hint: "Click or F4 to type path…",
      cmd_new: "+ New", cmd_cut: "Cut", cmd_paste: "Paste", cmd_rename: "Rename", cmd_details: "Details",
      col_name: "Name", col_mod: "Date modified", col_type: "Type", col_size: "Size",
      m1_l: "Pure Swift & AppKit", m1_d: "Zero Electron, zero Chromium, instant launch on Apple Silicon & Intel.",
      m2_l: "Explorer Layouts", m2_d: "Details, List, Tiles, Content, and 4 icon sizes — remembered per folder.",
      m3_l: "Archive Formats", m3_d: "7z, ZIP, and TAR* with a 7-Zip–style Add to Archive dialog & virtual browsing.",
      m4_l: "Native Languages", m4_d: "Switchable directly in Settings with authentic Windows 11 Explorer wording.",
      ab_eb: "Direct-Input Address Bar",
      ab_h2: "Click the bar. Type a path, UNC share, or shell command.",
      ab_sub: "Unlike Finder's hidden ⇧⌘G sheet, Arbor's breadcrumb bar turns directly into an inline path editor with one click — or <kbd>F4</kbd>, <kbd>⌘L</kbd>, or <kbd>⌥D</kbd>. Autocomplete nested folders with <kbd>Tab</kbd>, paste quoted paths, jump to <span class=\"code\">~/Downloads</span>, mount <span class=\"code\">\\\\nas\\media</span>, or type <span class=\"code\">cmd</span> / <span class=\"code\">zsh</span> to open Terminal right where you are.",
      ab_try: "Try in the live demo above:",
      ab_c1: "Inline folder autocomplete for POSIX paths, <span class=\"code\">~</span>, relative paths, and pasted quoted strings.",
      ab_c2: "Explorer's classic trick: type <span class=\"code\">cmd</span> or <span class=\"code\">zsh</span> to launch Terminal directly in the open folder.",
      ab_c3: "Enter Windows UNC shares or <span class=\"code\">smb://</span> / <span class=\"code\">afp://</span> URLs to connect and browse immediately.",
      gal_eb: "Real Native UI", gal_h2: "Every view, pane, and dialog — crafted in AppKit.",
      gal_sub: "Not mockups. Real 2× Retina captures of Arbor running natively on macOS in Light and Dark Mode.",
      tab_details: "Details + Pane", tab_dark: "Large Icons (Dark)", tab_grouped: "Collapsible Groups", tab_thismac: "This Mac", tab_settings: "Folder Options", tab_properties: "Properties",
      ft_eb: "Full Explorer Experience", ft_h2: "Everything you missed from Windows, plus macOS superpowers.",
      f1_h: "True Cut, Merge & Undo", f1_p: "<span class=\"code\">⌘X</span> dims items and moves on <span class=\"code\">⌘V</span> (<span class=\"code\">Esc</span> cancels). Folder copies merge subfolders cleanly, and app-wide <span class=\"code\">⌘Z</span> undoes moves, renames, deletes, and archives.",
      f2_h: "Dual-Pane, Tabs & Menu Bar", f2_p: "Split any window with <span class=\"code\">⌥⌘2</span> (<span class=\"code\">F6</span> jumps focus). Use native tabs with <span class=\"code\">⇧⌘T</span> reopen &amp; <span class=\"code\">⇧⌘D</span> duplicate — or turn tabs off and enable the classic in-window menu bar.",
      f3_h: "Built-In 7z, ZIP & TAR Manager", f3_p: "Compress to <span class=\"code\">.7z</span>, <span class=\"code\">.zip</span>, <span class=\"code\">.tar.gz</span>, <span class=\"code\">.tar.bz2</span>, <span class=\"code\">.tar.xz</span>, or <span class=\"code\">.tar</span> with a 7-Zip–style Add to Archive dialog (levels, LZMA2, split volumes, encryption), and double-click archives to browse inside.",
      f4_h: "Smart “New ▸” & Empty-Space UX", f4_p: "Always-ready <span class=\"code\">.txt</span>, <span class=\"code\">.md</span>, <span class=\"code\">.rtf</span>, <span class=\"code\">.sh</span>, <span class=\"code\">.zip</span>, plus auto-detected Word, Excel, PowerPoint, LibreOffice &amp; WPS templates only when installed. Right-click past the last column for the folder menu &amp; marquee drag.",
      f5_h: "Spotlight Filters & Direct Input", f5_p: "Search with <span class=\"code\">kind:image</span>, <span class=\"code\">ext:pdf</span>, <span class=\"code\">size:&gt;10MB</span>, or <span class=\"code\">modified:week</span>. Click the address bar or press <span class=\"code\">F4</span> to type paths directly or run <span class=\"code\">cmd</span> / <span class=\"code\">zsh</span>.",
      f6_h: "Trash, Finder Tags & Multi-Tab Properties", f6_p: "Browse Trash with Put Back &amp; Empty Trash, assign macOS Finder color tags with <span class=\"code\">tag:</span> search, and inspect EXIF, <strong>SHA-256 / MD5</strong> checksums, and POSIX <span class=\"code\">rwx</span> permissions.",
      sc_eb: "Muscle Memory Preserved", sc_h2: "Explorer keys and Mac keys, side by side.", sc_sub: "No relearning required. On a Mac keyboard, Alt is ⌥.",
      k1_t: "Open file, folder, or archive", k1_d: "Never accidentally renames on Enter",
      k2_t: "Inline & batch rename", k2_d: "Selects base filename, preserves extension",
      k3_t: "Real Cut, Copy & Paste", k3_d: "Press Esc anytime to cancel pending Cut",
      k4_t: "Back, Forward & Up", k4_d: "Backspace goes back (configurable)",
      k5_t: "Dual-Pane & switch focus", k5_d: "Two side-by-side panes in one window",
      k6_t: "Properties & Quick Look", k6_d: "Works even on files inside .zip / .7z archives",
      k7_t: "Direct address bar & Search", k7_d: "Autocomplete paths, cmd/zsh, filter syntax",
      k8_t: "8 Layouts & smooth zoom", k8_d: "Step cleanly from Details to Extra Large",
      dl_ver: "Version 0.6.0 · Signed & Notarized · 20 Languages · MIT Open Source",
      dl_zip: "Download ZIP (v0.6.0)", dl_tf: "Join TestFlight Beta", dl_rel: "All Releases",
      dl_req: "Requires macOS 14.0 Sonoma or later · Universal binary (Apple Silicon & Intel) · Zero telemetry",
      ed1_n: "Direct Download", ed1_b: "Recommended", ed1_d: "Apple notarized, Sparkle EdDSA auto-updates, full 7z CLI integration, and default folder viewer support.",
      ed2_n: "Arbor Files (App Store)", ed2_d: "Fully App Sandboxed edition with one-time security-scoped disk access grant.",
      dl_langs: "20 Languages:", copy: "Copy", copied: "Copied",
      faq_h2: "Questions & Answers",
      q1: "How is Arbor different from Finder?",
      a1: "Arbor recreates Windows 11 File Explorer natively in Swift & AppKit: Enter opens items, F2 renames, ⌘X/⌘V performs real Cut & Paste, Backspace goes back, the breadcrumb bar accepts direct path and cmd/zsh input, clicking past the last column acts as empty folder space, and 7z/ZIP archive browsing, Dual-Pane, and multi-tab Properties are built in.",
      q2: "Direct Download vs. Arbor Files (App Store / TestFlight)?",
      a2: "Both share the exact same open-source codebase. Direct Download is notarized by Apple, uses Sparkle automatic updates, and lets you set Arbor as your default folder viewer. Arbor Files runs inside macOS App Sandbox and requests disk access once.",
      q3: "Can I customize “New ▸”, tabs, language, or the menu bar?",
      a3: "Yes! Open Settings (⌘,) to switch between 20 languages, turn tabs on or off, or enable the classic in-window menu bar under the title bar. Drop any custom file into ~/Library/Application Support/Arbor/Templates/ to extend the “New ▸” menu.",
      q4: "Is Arbor free, private, and open source?",
      a4: "Completely. Arbor is MIT-licensed on GitHub with zero accounts, zero subscriptions, and zero analytics.",
    },
    zh: {
      nav_addr: "地址栏", nav_gallery: "截图", nav_features: "功能", nav_shortcuts: "快捷键", nav_download: "下载", nav_star: "Star", nav_get: "下载 Arbor",
      hero_badge: "v0.6.0 · 纯 Swift & AppKit · 20 种语言 · 免费开源",
      hero_t1: "熟悉的资源管理器手感，", hero_t2: "为 macOS 原生重生。",
      hero_sub: "点击地址栏直接输入路径或启动 <span class=\"inline-code\">zsh</span>；⌘X 真正剪切移动，回车打开，F2 重命名，双击直接浏览 <span class=\"inline-code\">.7z</span> / <span class=\"inline-code\">.zip</span> —— 仅 2.1 MB 的纯原生 Mac 应用。",
      hero_dl: "下载 macOS 版", hero_tf: "加入 TestFlight", hero_gh: "GitHub 开源",
      hero_meta: "Apple 官方公证 · macOS 14+ · Apple Silicon & Intel 通用 · MIT 开源",
      sim_prompt: "直接在这里试试：", sim_addr: "⌘L / F4 地址栏直输", sim_cut: "⌘X 剪切粘贴", sim_f2: "F2 重命名", sim_zip: "浏览 .zip", sim_new: "+ 新建文件夹",
      addr_hint: "点击或按 F4 输入路径…",
      cmd_new: "+ 新建", cmd_cut: "剪切", cmd_paste: "粘贴", cmd_rename: "重命名", cmd_details: "详细信息",
      col_name: "名称", col_mod: "修改日期", col_type: "类型", col_size: "大小",
      m1_l: "纯 Swift & AppKit", m1_d: "零 Electron、零网页套壳，Apple Silicon 与 Intel 秒级启动。",
      m2_l: "种经典布局", m2_d: "详细信息、列表、平铺、内容与 4 种图标尺寸，每个目录独立记忆。",
      m3_l: "种压缩包格式", m3_d: "支持 .7z / .zip / .tar.* 压缩解压、7-Zip 风格高级压缩对话框及直接浏览。",
      m4_l: "种原生语言", m4_d: "设置内随时切换，还原地道 Windows 11 资源管理器术语。",
      ab_eb: "地址栏直接输入",
      ab_h2: "轻点地址栏，直接键入路径、共享地址或终端命令。",
      ab_sub: "告别访达隐藏的 ⇧⌘G 弹窗。点击面包屑空白处，或按 <kbd>F4</kbd>、<kbd>⌘L</kbd>、<kbd>⌥D</kbd> 即可原位编辑路径：支持 <kbd>Tab</kbd> 自动补全、粘贴带引号路径、直达 <span class=\"code\">~/Downloads</span>、挂载 <span class=\"code\">\\\\nas\\media</span>，或输入 <span class=\"code\">cmd</span> / <span class=\"code\">zsh</span> 在当前目录秒开终端。",
      ab_try: "点击上方交互演示立即体验：",
      ab_c1: "支持 POSIX 路径、<span class=\"code\">~</span>、相对路径与粘贴带引号路径，按 Tab 实时自动补全子目录。",
      ab_c2: "还原资源管理器经典绝活：直接输入 <span class=\"code\">cmd</span> 或 <span class=\"code\">zsh</span> 就在当前目录打开终端。",
      ab_c3: "直接输入 Windows UNC 共享路径或 <span class=\"code\">smb://</span> / <span class=\"code\">afp://</span> 地址即可立即挂载浏览。",
      gal_eb: "真实原生界面", gal_h2: "每一处视图、窗格与对话框，均由 AppKit 精雕。",
      gal_sub: "非概念图 —— 全部为 Arbor 在 macOS 浅色与深色模式下的真实 2× Retina 截图。",
      tab_details: "详细信息 + 窗格", tab_dark: "深色大图标", tab_grouped: "可折叠分组", tab_thismac: "此 Mac", tab_settings: "文件夹选项", tab_properties: "属性",
      ft_eb: "完整资源管理器体验", ft_h2: "你怀念的 Windows 顺手体验，加上 macOS 原生能力。",
      f1_h: "真剪切、智能合并与全局撤销", f1_p: "<span class=\"code\">⌘X</span> 半透明高亮，<span class=\"code\">⌘V</span> 直接移动（<span class=\"code\">Esc</span> 取消）。同名文件夹静默合并子目录，全局 <span class=\"code\">⌘Z</span> 一键撤销。",
      f2_h: "双栏视图、标签页与窗口菜单栏", f2_p: "按 <span class=\"code\">⌥⌘2</span> 开启左右双栏（<span class=\"code\">F6</span> 切换焦点）；支持 <span class=\"code\">⇧⌘T</span> 恢复关闭标签与 <span class=\"code\">⇧⌘D</span> 复制标签，也可关闭标签或开启标题栏下方菜单栏。",
      f3_h: "内置 7z / ZIP / TAR 压缩浏览器", f3_p: "支持 <span class=\"code\">.7z</span>、<span class=\"code\">.zip</span>、<span class=\"code\">.tar.gz</span>、<span class=\"code\">.tar.bz2</span>、<span class=\"code\">.tar.xz</span>、<span class=\"code\">.tar</span>，配备 7-Zip 风格“添加到压缩包”高级对话框，并支持双击直接浏览压缩包内部。",
      f4_h: "智能“新建 ▸”与列外空白交互", f4_p: "内置 <span class=\"code\">.txt</span>、<span class=\"code\">.md</span>、<span class=\"code\">.rtf</span>、<span class=\"code\">.sh</span>、<span class=\"code\">.zip</span>，并仅在安装了 Word / Excel / PowerPoint / LibreOffice / WPS 时显示对应模板；最后一列外支持右键目录菜单与拉框多选。",
      f5_h: "Spotlight 筛选与地址栏直输", f5_p: "支持 <span class=\"code\">kind:image</span>、<span class=\"code\">ext:pdf</span>、<span class=\"code\">size:&gt;10MB</span>、<span class=\"code\">modified:week</span>；轻点地址栏或按 <span class=\"code\">F4</span> 即可直接输入路径或启动 <span class=\"code\">cmd</span> / <span class=\"code\">zsh</span>。",
      f6_h: "废纸篓、访达彩色标签与多标签属性", f6_p: "在侧边栏直接浏览废纸篓（支持放回原处与清倒），为文件添加 macOS 彩色标签并用 <span class=\"code\">tag:</span> 筛选，内置 EXIF、<strong>SHA-256 / MD5</strong> 与 POSIX <span class=\"code\">rwx</span> 权限。",
      sc_eb: "肌肉记忆无缝衔接", sc_h2: "Windows 与 Mac 快捷键双轨并行。", sc_sub: "无需重新适应。在 Mac 键盘上，Alt 即 ⌥。",
      k1_t: "打开文件、文件夹或压缩包", k1_d: "按回车直接打开，不再误触重命名",
      k2_t: "行内重命名与批量重命名", k2_d: "仅选中主文件名，完整保留扩展名",
      k3_t: "真正的剪切、复制与粘贴", k3_d: "按 Esc 随时取消待剪切状态",
      k4_t: "后退、前进与返回上级", k4_d: "Backspace 直接后退（可在设置中切换）",
      k5_t: "双栏视图与焦点切换", k5_d: "同一窗口左右独立双栏操作",
      k6_t: "属性与 Quick Look 预览", k6_d: "在 .zip / .7z 压缩包内部同样支持空格预览",
      k7_t: "地址栏直输与 Spotlight 搜索", k7_d: "路径自动补全、cmd/zsh 启动终端与筛选语法",
      k8_t: "8 种视图与平滑缩放", k8_d: "在详细信息与超大图标间自由步进",
      dl_ver: "版本 0.6.0 · Apple 签名公证 · 20 种语言 · MIT 开源",
      dl_zip: "下载 ZIP (v0.6.0)", dl_tf: "加入 TestFlight 公测", dl_rel: "全部版本",
      dl_req: "需要 macOS 14.0 Sonoma 或更高版本 · Apple Silicon & Intel 通用 · 零追踪",
      ed1_n: "GitHub 直装版", ed1_b: "推荐", ed1_d: "Apple 公证，Sparkle EdDSA 自动更新，支持完整 7z CLI 与设为默认文件夹查看器。",
      ed2_n: "Arbor Files (App Store)", ed2_d: "完整 App Sandbox 沙盒版，通过安全作用域书签一次授权磁盘访问。",
      dl_langs: "支持 20 种语言：", copy: "复制", copied: "已复制",
      faq_h2: "常见问题",
      q1: "Arbor 和 macOS 访达有什么不同？",
      a1: "Arbor 使用纯 Swift & AppKit 原生还原 Windows 11 文件资源管理器工作流：回车打开、F2 重命名、⌘X/⌘V 真剪切粘贴、退格返回、地址栏支持直接输入路径与 cmd/zsh 命令、列外空白区交互，并内置 7z/ZIP 压缩包浏览、双栏与多标签属性。",
      q2: "GitHub 直装版与 App Store（Arbor Files）如何选择？",
      a2: "两者基于同一份开源代码。GitHub 直装版支持 Sparkle 自动更新和设为默认文件夹查看器；TestFlight / App Store 版运行在完整 macOS 沙盒内，只需首次授权磁盘。",
      q3: "可以自定义“新建 ▸”、关闭标签、切换语言或显示菜单栏吗？",
      a3: "都可以！在设置 (⌘,) 中可自由切换 20 种语言、开关标签页、开启标题栏下方菜单栏；将任意文件放入 ~/Library/Application Support/Arbor/Templates/ 即可扩展“新建 ▸”菜单。",
      q4: "Arbor 真的完全免费且开源吗？",
      a4: "是的，Arbor 以 MIT 协议开源于 GitHub，无账号、无订阅、无任何数据收集。",
    },
    ja: {
      nav_addr: "アドレスバー", nav_gallery: "スクリーンショット", nav_features: "機能", nav_shortcuts: "ショートカット", nav_download: "ダウンロード", nav_star: "Star", nav_get: "入手",
      hero_badge: "v0.6.0 · 純粋な Swift & AppKit · 20 言語対応 · オープンソース",
      hero_t1: "エクスプローラーの操作感を、", hero_t2: "macOS ネイティブで。",
      hero_sub: "アドレスバーをクリックしてパス直接入力や <span class=\"inline-code\">zsh</span> 起動。⌘X で切り取り移動、Enter で開く、F2 でリネーム、<span class=\"inline-code\">.7z</span> / <span class=\"inline-code\">.zip</span> もそのまま閲覧 —— わずか 2.1 MB のネイティブ Mac アプリ。",
      hero_dl: "macOS 版をダウンロード", hero_tf: "TestFlight に参加", hero_gh: "GitHub でスター",
      hero_meta: "Apple 公証済み · macOS 14+ · Apple Silicon & Intel 対応 · MIT ライセンス",
      sim_prompt: "ここで試してみる：", sim_addr: "⌘L / F4 パス直接入力", sim_cut: "⌘X 切り取り＆貼り付け", sim_f2: "F2 名前変更", sim_zip: ".zip を閲覧", sim_new: "+ 新規フォルダー",
      addr_hint: "クリック / F4 でパスを入力…",
      cmd_new: "+ 新規", cmd_cut: "切り取り", cmd_paste: "貼り付け", cmd_rename: "名前の変更", cmd_details: "詳細",
      col_name: "名前", col_mod: "更新日時", col_type: "種類", col_size: "サイズ",
      m1_l: "純粋な Swift & AppKit", m1_d: "Electron も WebView もなし。Apple Silicon / Intel で一瞬起動。",
      m2_l: "種類の表示レイアウト", m2_d: "詳細・一覧・並べて表示・コンテンツと 4 種のアイコン。フォルダーごとに記憶。",
      m3_l: "種類のアーカイブ形式", m3_d: ".7z / .zip / .tar.* の圧縮・展開、7-Zip 風高度な圧縮ダイアログ、仮想フォルダー閲覧を内蔵。",
      m4_l: "言語に標準対応", m4_d: "設定からいつでも切替可能。Windows 11 エクスプローラーの自然な表現を採用。",
      ab_eb: "アドレスバー直接入力",
      ab_h2: "バーをクリックして、パス・共有・コマンドをそのまま入力。",
      ab_sub: "Finder の ⇧⌘G シートは不要です。パンくずの余白クリックや <kbd>F4</kbd>・<kbd>⌘L</kbd>・<kbd>⌥D</kbd> で即座に入力モードへ。<kbd>Tab</kbd> パス補完、<span class=\"code\">~/Downloads</span> 移動、<span class=\"code\">\\\\nas\\media</span> 接続、<span class=\"code\">cmd</span> / <span class=\"code\">zsh</span> でのターミナル起動に対応。",
      ab_try: "上のライブデモで試す：",
      ab_c1: "POSIX パス、<span class=\"code\">~</span>、相対パス、引用符付きパスに対応し、Tab で即座に補完。",
      ab_c2: "エクスプローラー定番ワザ：<span class=\"code\">cmd</span> または <span class=\"code\">zsh</span> と入力して現在のフォルダーでターミナル起動。",
      ab_c3: "Windows UNC パスや <span class=\"code\">smb://</span> / <span class=\"code\">afp://</span> をそのまま入力してマウント＆閲覧。",
      gal_eb: "リアルなネイティブ UI", gal_h2: "すべての表示・ペイン・ダイアログを AppKit で。",
      gal_sub: "モックアップではありません。macOS のライト＆ダークモードで動作する実際の 2× Retina キャプチャです。",
      tab_details: "詳細 + ペイン", tab_dark: "大アイコン (ダーク)", tab_grouped: "折りたたみグループ", tab_thismac: "この Mac", tab_settings: "フォルダー オプション", tab_properties: "プロパティ",
      ft_eb: "完全なエクスプローラー体験", ft_h2: "Windows の快適さと、macOS の底力をひとつに。",
      f1_h: "本当の切り取り・統合・元に戻す", f1_p: "<span class=\"code\">⌘X</span> で半透明表示、<span class=\"code\">⌘V</span> で移動（<span class=\"code\">Esc</span> で取消）。フォルダー統合やアプリ全体の <span class=\"code\">⌘Z</span> に対応。",
      f2_h: "デュアルペイン・タブ・メニューバー", f2_p: "<span class=\"code\">⌥⌘2</span> で左右分割（<span class=\"code\">F6</span> でフォーカス移動）。<span class=\"code\">⇧⌘T</span> 復元・<span class=\"code\">⇧⌘D</span> 複製、タブ無効化やウィンドウ内メニューバー表示も自在。",
      f3_h: "内蔵 7z / ZIP / TAR アーカイブ管理", f3_p: "<span class=\"code\">.7z</span> / <span class=\"code\">.zip</span> / <span class=\"code\">.tar.gz</span> / <span class=\"code\">.tar.bz2</span> / <span class=\"code\">.tar.xz</span> / <span class=\"code\">.tar</span> に対応。7-Zip 風「アーカイブに追加」ダイアログとアーカイブ内閲覧を搭載。",
      f4_h: "スマート「新規作成 ▸」＆余白操作", f4_p: "<span class=\"code\">.txt</span> / <span class=\"code\">.md</span> / <span class=\"code\">.rtf</span> / <span class=\"code\">.sh</span> / <span class=\"code\">.zip</span> は常時利用でき、Office / LibreOffice / WPS は導入時のみ表示。最終列の外側は空白領域として機能します。",
      f5_h: "Spotlight フィルター＆直接入力", f5_p: "<span class=\"code\">kind:image</span>、<span class=\"code\">ext:pdf</span>、<span class=\"code\">size:&gt;10MB</span>、<span class=\"code\">modified:week</span> に対応。アドレスバーや <span class=\"code\">F4</span> でパス直接入力や <span class=\"code\">cmd</span> / <span class=\"code\">zsh</span> 起動。",
      f6_h: "ゴミ箱・Finder タグ＆多タブプロパティ", f6_p: "サイドバーからゴミ箱を閲覧（戻す・空にする対応）、macOS カラータグ付与と <span class=\"code\">tag:</span> 検索、EXIF・<strong>SHA-256 / MD5</strong>・POSIX <span class=\"code\">rwx</span> 編集を搭載。",
      sc_eb: "身についた操作をそのまま", sc_h2: "Explorer キーも Mac キーも両方使える。", sc_sub: "覚え直す必要はありません。Mac キーボードの Alt は ⌥ です。",
      k1_t: "ファイル・フォルダー・アーカイブを開く", k1_d: "Enter で誤ってリネームになりません",
      k2_t: "インライン＆一括リネーム", k2_d: "拡張子を残してファイル名本体だけを選択",
      k3_t: "本当の切り取り・コピー・貼り付け", k3_d: "Esc キーでいつでも切り取りをキャンセル",
      k4_t: "戻る・進む・上の階層へ", k4_d: "Backspace で戻る（設定で変更可能）",
      k5_t: "デュアルペイン＆フォーカス移動", k5_d: "1 ウィンドウで左右 2 ペインを操作",
      k6_t: "プロパティ＆Quick Look", k6_d: ".zip / .7z アーカイブ内のファイルも Space でプレビュー",
      k7_t: "アドレスバー直接入力＆検索", k7_d: "パス補完・cmd/zsh・フィルター検索対応",
      k8_t: "8 種類のレイアウト＆ズーム", k8_d: "詳細表示から特大アイコンまで滑らかに切替",
      dl_ver: "バージョン 0.6.0 · 署名・Apple 公証済み · 20 言語 · MIT オープンソース",
      dl_zip: "ZIP をダウンロード (v0.6.0)", dl_tf: "TestFlight ベータに参加", dl_rel: "すべてのリリース",
      dl_req: "macOS 14.0 Sonoma 以降 · Universal (Apple Silicon & Intel) · テレメトリゼロ",
      ed1_n: "ダイレクト版 (GitHub)", ed1_b: "おすすめ", ed1_d: "Apple 公証済み、Sparkle 自動更新、7z CLI 連携、既定のフォルダービューアー設定に対応。",
      ed2_n: "Arbor Files (App Store)", ed2_d: "完全 App Sandbox 対応版。初回に一度だけディスクアクセスを許可します。",
      dl_langs: "対応 20 言語：", copy: "コピー", copied: "コピーしました",
      faq_h2: "よくある質問",
      q1: "Finder とどう違いますか？",
      a1: "Enter で開く、F2 でリネーム、⌘X/⌘V の切り取り移動、Backspace で戻る、パスや cmd/zsh を直接入力できるアドレスバー、最終列の右側余白クリック、7z/ZIP アーカイブ閲覧、デュアルペインを純粋な AppKit でネイティブ実装しています。",
      q2: "ダイレクト版と Arbor Files (App Store / TestFlight) の違いは？",
      a2: "同じオープンソースコードからビルドされています。ダイレクト版は Sparkle 自動更新と既定フォルダービューアー設定に対応、App Store 版は完全サンドボックスで動作します。",
      q3: "「新規作成 ▸」、タブ、言語、メニューバーはカスタマイズできますか？",
      a3: "はい。設定 (⌘,) で 20 言語の切替、タブのオン/オフ、タイトルバー直下のメニューバー表示を設定できます。~/Library/Application Support/Arbor/Templates/ に任意のテンプレートを追加可能です。",
      q4: "本当に無料・オープンソースですか？",
      a4: "はい。MIT ライセンスで GitHub に公開されており、アカウント登録・サブスクリプション・解析送信は一切ありません。",
    },
  };

  const SHOTS = {
    details: {
      en: ["Details View + Details Pane", "Sortable columns, pill breadcrumbs, command bar, and live EXIF & folder metadata."],
      zh: ["详细信息视图 + 详细信息窗格", "可排序列、统一圆角胶囊面包屑、命令栏，以及右侧实时 EXIF 与文件夹统计。"],
      ja: ["詳細表示 + 詳細ペイン", "並べ替え可能な列、カプセル型パンくずバー、コマンドバー、右側のリアルタイム詳細情報。"],
    },
    "photos-dark": {
      en: ["Large Icons in Dark Mode", "Native macOS Dark Mode with asynchronous Quick Look thumbnails and media details."],
      zh: ["深色模式大图标视图", "原生 macOS 深色模式，搭配异步缩略图加载与实时媒体详情面板。"],
      ja: ["ダークモード大アイコン", "ネイティブ macOS ダークモードで高速サムネイルと写真メタデータを快適に表示。"],
    },
    grouped: {
      en: ["Collapsible Groups", "Group by Type, Date modified, Name, or Size — fold or expand any group in one click."],
      zh: ["可折叠分组视图", "按类型、修改日期、名称或大小分组，点击标题一键折叠或展开。"],
      ja: ["折りたたみグループ", "種類・更新日時・名前・サイズでグループ化。見出しクリックで素早く開閉できます。"],
    },
    thismac: {
      en: ["This Mac Overview", "User folders, mounted drives with pill capacity bars, network shares, and Favorites."],
      zh: ["“此 Mac”总览页", "用户目录、带圆角容量条的磁盘驱动器、映射网络共享与星标收藏夹一览无余。"],
      ja: ["「この Mac」概要", "ユーザーフォルダー、容量バー付きドライブ、ネットワーク場所、お気に入りを一覧表示。"],
    },
    settings: {
      en: ["Explorer Folder Options", "Three-tab Settings dialog: 20-language picker, Enable Tabs toggle, Always Show Menus, and Advanced view options."],
      zh: ["经典的“文件夹选项”", "三标签页设置窗口：内置 20 种语言切换、开关标签页、始终显示菜单与全部高级视图选项。"],
      ja: ["フォルダー オプション", "20 言語切替、タブのオン/オフ、常にメニューを表示する等を備えた 3 タブ設定。"],
    },
    properties: {
      en: ["Multi-Tab Properties", "Full-width renameable filename input, Details with EXIF & SHA-256/MD5 checksums, and live POSIX Permissions."],
      zh: ["多标签“属性”窗口", "全宽可编辑文件名框、带 EXIF 与按需 SHA-256/MD5 校验和的详细信息，以及实时 POSIX 权限编辑。"],
      ja: ["多タブ プロパティ", "全幅リネーム対応ファイル名欄、EXIF＆SHA-256/MD5 チェックサム、POSIX アクセス権編集を 1 つに集約。"],
    },
  };

  // ================= LIVE INTERACTIVE ARBOR MINI-EXPLORER =================
  const FS = {
    home: {
      title: "Home",
      path: "/Users/alex",
      crumbs: ["This Mac", "Macintosh HD", "Users", "alex"],
      parent: null,
      items: [
        { id: "projects", name: "Projects", folder: true, icon: "📁", mod: "Today 12:40", type: "File folder", size: "" },
        { id: "photos", name: "Photos", folder: true, icon: "🖼️", mod: "Today 10:15", type: "File folder", size: "" },
        { id: "release_zip", name: "Arbor-0.6.0.zip", archive: true, icon: "🗜️", mod: "Today 11:02", type: "ZIP Archive", size: "2,620 KB", meta: "14 entries · Browse as folder" },
        { id: "roadmap", name: "Roadmap.md", icon: "📝", mod: "Yesterday", type: "Markdown Document", size: "14 KB", meta: "UTF-8 · 182 lines" },
        { id: "spec", name: "Architecture.pdf", icon: "📄", mod: "Nov 26", type: "PDF Document", size: "842 KB", meta: "12 pages · Quick Look ready" },
      ],
    },
    projects: {
      title: "Projects",
      path: "/Users/alex/Projects",
      crumbs: ["This Mac", "Macintosh HD", "Users", "alex", "Projects"],
      parent: "home",
      items: [
        { id: "arbor_src", name: "Arbor", folder: true, icon: "🌳", mod: "Today 12:55", type: "File folder", size: "" },
        { id: "build_sh", name: "release.sh", icon: "⚙️", mod: "Today 09:12", type: "Shell Script", size: "4 KB", meta: "POSIX 0755 · executable" },
        { id: "pkg_tar", name: "Assets.7z", archive: true, icon: "🗜️", mod: "Nov 25", type: "7z Archive", size: "3,410 KB", meta: "LZMA2 Solid · Double-click to browse" },
      ],
    },
    arbor_src: {
      title: "Arbor",
      path: "/Users/alex/Projects/Arbor",
      crumbs: ["This Mac", "Macintosh HD", "Users", "alex", "Projects", "Arbor"],
      parent: "projects",
      items: [
        { id: "app_del", name: "AppDelegate.swift", icon: "🕊️", mod: "Today 12:54", type: "Swift Source", size: "18 KB", meta: "Pure AppKit · No SwiftUI" },
        { id: "archive_svc", name: "ArchiveService.swift", icon: "🕊️", mod: "Today 03:18", type: "Swift Source", size: "16 KB", meta: "7z / ZIP / TAR virtual folder" },
        { id: "new_tpl", name: "NewItemTemplates.swift", icon: "🕊️", mod: "Today 12:51", type: "Swift Source", size: "9 KB", meta: "App-aware New ▸ templates" },
      ],
    },
    photos: {
      title: "Photos",
      path: "/Users/alex/Photos",
      crumbs: ["This Mac", "Macintosh HD", "Users", "alex", "Photos"],
      parent: "home",
      items: [
        { id: "kyoto", name: "Kyoto Autumn.jpg", icon: "🌄", mod: "Nov 24", type: "JPEG Image", size: "4,820 KB", meta: "4032 × 3024 px · f/1.8 · ISO 100" },
        { id: "desk", name: "Studio Desk.png", icon: "🖥️", mod: "Nov 22", type: "PNG Image", size: "2,190 KB", meta: "3840 × 2160 px · Display P3" },
        { id: "banner", name: "Hero Banner.heic", icon: "📷", mod: "Nov 20", type: "HEIF Image", size: "1,640 KB", meta: "Right-click → Rotate 90° / Wallpaper" },
      ],
    },
    release_zip: {
      title: "Arbor-0.6.0.zip",
      path: "/Users/alex/Arbor-0.6.0.zip",
      crumbs: ["This Mac", "Macintosh HD", "Users", "alex", "Arbor-0.6.0.zip"],
      parent: "home",
      isArchive: true,
      items: [
        { id: "z_app", name: "Arbor.app", icon: "🌳", mod: "Nov 29", type: "Application", size: "2,560 KB", meta: "Inside archive · Press Space for Quick Look" },
        { id: "z_readme", name: "README.md", icon: "📝", mod: "Nov 29", type: "Markdown Document", size: "13 KB", meta: "Inside archive · Extract single item" },
        { id: "z_lic", name: "LICENSE", icon: "📜", mod: "Nov 29", type: "Plain Text", size: "1 KB", meta: "MIT License" },
      ],
    },
    pkg_tar: {
      title: "Assets.7z",
      path: "/Users/alex/Projects/Assets.7z",
      crumbs: ["This Mac", "Macintosh HD", "Users", "alex", "Projects", "Assets.7z"],
      parent: "projects",
      isArchive: true,
      items: [
        { id: "t_ico", name: "AppIcon.icns", icon: "🎨", mod: "Nov 25", type: "Apple Icon", size: "512 KB", meta: "Inside .7z archive" },
        { id: "t_str", name: "Localizable.strings", icon: "🌐", mod: "Nov 25", type: "Strings File", size: "124 KB", meta: "20 languages" },
      ],
    },
  };

  const ADDR_SUGGESTIONS = [
    { value: "/Users/alex/Projects", desc: "Folder · Projects" },
    { value: "/Users/alex/Projects/Arbor", desc: "Folder · Swift source" },
    { value: "/Users/alex/Photos", desc: "Folder · Photos" },
    { value: "~/Arbor-0.6.0.zip", desc: "Archive · Browse inside" },
    { value: "zsh", desc: "Shell · Open Terminal here" },
    { value: "cmd", desc: "Shell · Open Terminal here" },
    { value: "\\\\nas\\media", desc: "Network · Mount SMB share" },
  ];

  let simDir = "home";
  let simHistory = ["home"];
  let simSelected = "release_zip";
  let simCut = null;
  let simFilter = "";
  let simDetailsOpen = true;
  let simRenaming = false;
  let simAddrEditing = false;
  let simSugIndex = 0;

  const elTabs = document.getElementById("simTabs");
  const elCrumbs = document.getElementById("simCrumbs");
  const elAddrPill = document.getElementById("simAddrPill");
  const elAddrInput = document.getElementById("simAddrInput");
  const elAddrEditBtn = document.getElementById("simAddrEditBtn");
  const elAddrSuggest = document.getElementById("simAddrSuggest");
  const elSidebar = document.getElementById("simSidebar");
  const elRows = document.getElementById("simRows");
  const elDetails = document.getElementById("simDetails");
  const elBody = document.getElementById("simBody");
  const elStatus = document.getElementById("simStatus");
  const elToast = document.getElementById("simToast");
  const elBack = document.getElementById("simBack");
  const elUp = document.getElementById("simUp");
  const elSearch = document.getElementById("simSearch");

  function toast(msg) {
    elToast.textContent = msg;
  }

  function simVisit(dirKey, push = true) {
    if (!FS[dirKey]) return;
    simDir = dirKey;
    simFilter = "";
    elSearch.value = "";
    simRenaming = false;
    closeAddrEdit();
    if (push && simHistory[simHistory.length - 1] !== dirKey) simHistory.push(dirKey);
    simSelected = FS[dirKey].items[0]?.id || null;
    renderSim();
  }

  function getSelectedObj() {
    return FS[simDir].items.find((x) => x.id === simSelected) || null;
  }

  // ---- Direct-Input Address Bar ----
  function getMatchingSuggestions(raw) {
    const q = raw.trim().toLowerCase();
    if (!q || q === FS[simDir].path.toLowerCase()) return ADDR_SUGGESTIONS;
    const norm = q.replace(/^~(?=\/|$)/, "/users/alex");
    return ADDR_SUGGESTIONS.filter((s) => {
      const sv = s.value.toLowerCase();
      const svNorm = sv.replace(/^~(?=\/|$)/, "/users/alex");
      return sv.includes(q) || svNorm.includes(norm) || s.desc.toLowerCase().includes(q);
    });
  }

  function renderAddrSuggestions() {
    if (!simAddrEditing) {
      elAddrSuggest.classList.remove("open");
      return;
    }
    const list = getMatchingSuggestions(elAddrInput.value);
    if (!list.length) {
      elAddrSuggest.classList.remove("open");
      return;
    }
    if (simSugIndex >= list.length) simSugIndex = 0;
    elAddrSuggest.innerHTML = list
      .map((s, idx) => `<button class="aw-sug-item ${idx === simSugIndex ? "active" : ""}" data-val="${s.value.replace(/"/g, "&quot;")}" type="button"><span class="aw-sug-path">${s.value}</span><span class="aw-sug-desc">${s.desc}</span></button>`)
      .join("");
    elAddrSuggest.classList.add("open");
    elAddrSuggest.querySelectorAll(".aw-sug-item").forEach((btn) => {
      btn.addEventListener("mousedown", (e) => {
        e.preventDefault();
        executeAddressInput(btn.dataset.val);
      });
    });
  }

  function openAddrEdit(prefill = null) {
    simAddrEditing = true;
    simSugIndex = 0;
    elAddrPill.classList.add("editing");
    elAddrInput.value = prefill !== null ? prefill : FS[simDir].path;
    elAddrInput.focus();
    if (prefill === null) elAddrInput.select();
    else elAddrInput.setSelectionRange(elAddrInput.value.length, elAddrInput.value.length);
    renderAddrSuggestions();
    toast("Type a path, ~/Photos, \\\\nas\\media, or cmd / zsh — Tab autocompletes");
  }

  function closeAddrEdit() {
    simAddrEditing = false;
    elAddrPill.classList.remove("editing");
    elAddrSuggest.classList.remove("open");
  }

  function executeAddressInput(rawInput) {
    const cleaned = rawInput.trim().replace(/^["']|["']$/g, "");
    closeAddrEdit();
    if (!cleaned) return;
    const low = cleaned.toLowerCase();

    if (["cmd", "zsh", "bash", "sh", "terminal", "powershell"].includes(low)) {
      toast(`Launched Terminal (${low}) in ${FS[simDir].path}`);
      return;
    }
    if (cleaned.startsWith("\\\\") || /^(smb|afp|nfs|ftp):\/\//i.test(cleaned)) {
      toast(`Connecting to network share ${cleaned}…`);
      return;
    }
    if (cleaned === "..") {
      if (FS[simDir].parent) {
        simVisit(FS[simDir].parent);
        toast(`Navigated up to ${FS[simDir].path}`);
      }
      return;
    }

    const expanded = low.replace(/^~(?=\/|$)/, "/users/alex").replace(/\/+$/, "");
    const targetMap = {
      "/users/alex": "home",
      "home": "home",
      "this mac": "home",
      "/users/alex/projects": "projects",
      "projects": "projects",
      "/users/alex/projects/arbor": "arbor_src",
      "arbor": "arbor_src",
      "/users/alex/photos": "photos",
      "photos": "photos",
      "/users/alex/arbor-0.6.0.zip": "release_zip",
      "arbor-0.6.0.zip": "release_zip",
      "/users/alex/projects/assets.7z": "pkg_tar",
      "assets.7z": "pkg_tar",
    };

    const dest = targetMap[expanded] || targetMap[low];
    if (dest) {
      simVisit(dest);
      toast(`Jumped directly to ${FS[dest].path}`);
    } else {
      toast(`Path “${cleaned}” not in demo — try ~/Photos, ~/Projects/Arbor, or zsh`);
    }
  }

  elAddrPill.addEventListener("click", (e) => {
    if (e.target.closest(".aw-crumb")) return;
    if (!simAddrEditing) openAddrEdit();
  });
  elAddrEditBtn.addEventListener("click", (e) => {
    e.stopPropagation();
    openAddrEdit();
  });
  elAddrInput.addEventListener("input", () => {
    simSugIndex = 0;
    renderAddrSuggestions();
  });
  elAddrInput.addEventListener("keydown", (e) => {
    const list = getMatchingSuggestions(elAddrInput.value);
    if (e.key === "Escape") {
      e.preventDefault();
      closeAddrEdit();
    } else if (e.key === "ArrowDown" && list.length) {
      e.preventDefault();
      simSugIndex = (simSugIndex + 1) % list.length;
      renderAddrSuggestions();
    } else if (e.key === "ArrowUp" && list.length) {
      e.preventDefault();
      simSugIndex = (simSugIndex - 1 + list.length) % list.length;
      renderAddrSuggestions();
    } else if (e.key === "Tab" && list.length) {
      e.preventDefault();
      elAddrInput.value = list[simSugIndex].value;
      renderAddrSuggestions();
    } else if (e.key === "Enter") {
      e.preventDefault();
      executeAddressInput(elAddrInput.value);
    }
  });
  elAddrInput.addEventListener("blur", () => {
    setTimeout(() => closeAddrEdit(), 120);
  });

  function renderSim() {
    const dir = FS[simDir];
    elBack.disabled = simHistory.length <= 1;
    elUp.disabled = !dir.parent;

    // Tabs
    const tabDefs = [
      { key: "home", icon: "🏠", label: "alex" },
      { key: "projects", icon: "📁", label: "Projects" },
      { key: "release_zip", icon: "🗜️", label: "Arbor-0.6.0.zip" },
    ];
    elTabs.innerHTML = tabDefs
      .map((t) => `<button class="aw-tab ${simDir === t.key ? "active" : ""}" data-tab="${t.key}" type="button"><span>${t.icon}</span><span>${t.label}</span></button>`)
      .join("");
    elTabs.querySelectorAll(".aw-tab").forEach((b) => b.addEventListener("click", () => simVisit(b.dataset.tab)));

    // Breadcrumbs
    elCrumbs.innerHTML = dir.crumbs
      .map((c, idx) => {
        const last = idx === dir.crumbs.length - 1;
        return `<button class="aw-crumb ${last ? "current" : ""}" data-ci="${idx}" type="button">${c}</button>${last ? "" : '<span class="aw-sep">›</span>'}`;
      })
      .join("");
    elCrumbs.querySelectorAll(".aw-crumb").forEach((b) => {
      b.addEventListener("click", (e) => {
        e.stopPropagation();
        const name = b.textContent;
        if (name === "alex") simVisit("home");
        else if (name === "Projects") simVisit("projects");
        else if (name === "Arbor") simVisit("arbor_src");
      });
    });

    // Sidebar
    const sideItems = [
      { key: "home", icon: "🏠", label: "Home" },
      { key: "projects", icon: "📁", label: "Projects" },
      { key: "photos", icon: "🖼️", label: "Photos" },
      { key: "release_zip", icon: "🗜️", label: "Arbor-0.6.0.zip" },
    ];
    elSidebar.innerHTML =
      `<div class="aw-side-sec">Quick access</div>` +
      sideItems
        .map((s) => `<button class="aw-side-item ${simDir === s.key ? "active" : ""}" data-dir="${s.key}" type="button"><span>${s.icon}</span><span>${s.label}</span></button>`)
        .join("");
    elSidebar.querySelectorAll(".aw-side-item").forEach((b) => b.addEventListener("click", () => simVisit(b.dataset.dir)));

    // Rows
    const filtered = dir.items.filter((it) => !simFilter || it.name.toLowerCase().includes(simFilter.toLowerCase()));
    elRows.innerHTML = filtered
      .map((it) => {
        const sel = it.id === simSelected;
        const isCut = simCut && simCut.item.id === it.id;
        const nameHtml =
          sel && simRenaming
            ? `<input class="aw-rename-input" id="simRenameInput" value="${it.name.replace(/"/g, "&quot;")}" />`
            : `<span>${it.name}</span>`;
        return `<div class="aw-row ${sel ? "selected" : ""} ${isCut ? "cut" : ""}" data-id="${it.id}">
          <span class="aw-name"><span>${it.icon}</span>${nameHtml}</span>
          <span class="aw-muted">${it.mod}</span>
          <span class="aw-muted">${it.type}</span>
          <span class="aw-muted">${it.size}</span>
        </div>`;
      })
      .join("");

    elRows.querySelectorAll(".aw-row").forEach((row) => {
      row.addEventListener("click", (e) => {
        if (e.target.tagName === "INPUT") return;
        simSelected = row.dataset.id;
        simRenaming = false;
        renderSim();
      });
      row.addEventListener("dblclick", () => {
        const item = dir.items.find((x) => x.id === row.dataset.id);
        if (!item) return;
        if (item.folder || item.archive) {
          simVisit(item.id);
          toast(item.archive ? `Browsing inside ${item.name} as a folder` : `Opened ${item.name}`);
        } else {
          toast(`Opened ${item.name}`);
        }
      });
    });

    if (simRenaming) {
      const inp = document.getElementById("simRenameInput");
      if (inp) {
        inp.focus();
        const dot = inp.value.lastIndexOf(".");
        inp.setSelectionRange(0, dot > 0 ? dot : inp.value.length);
        const commit = () => {
          const obj = getSelectedObj();
          const val = inp.value.trim();
          if (obj && val) {
            obj.name = val;
            toast(`Renamed to “${val}” (⌘Z Undoable)`);
          }
          simRenaming = false;
          renderSim();
        };
        inp.addEventListener("keydown", (e) => {
          if (e.key === "Enter") commit();
          if (e.key === "Escape") { simRenaming = false; renderSim(); }
        });
        inp.addEventListener("blur", commit);
      }
    }

    // Details Pane
    elBody.classList.toggle("no-details", !simDetailsOpen);
    document.getElementById("cmdDetails").classList.toggle("active", simDetailsOpen);
    const sel = getSelectedObj();
    if (sel) {
      elDetails.innerHTML = `
        <div class="aw-det-icon">${sel.icon}</div>
        <div class="aw-det-name">${sel.name}</div>
        <div class="aw-det-kind">${sel.type}</div>
        <div class="aw-det-meta">
          <div class="aw-det-row"><span class="aw-det-k">Date modified</span><span class="aw-det-v">${sel.mod}</span></div>
          ${sel.size ? `<div class="aw-det-row"><span class="aw-det-k">Size</span><span class="aw-det-v">${sel.size}</span></div>` : ""}
          ${sel.meta ? `<div class="aw-det-row"><span class="aw-det-k">Details</span><span class="aw-det-v">${sel.meta}</span></div>` : ""}
        </div>`;
    } else {
      elDetails.innerHTML = `
        <div class="aw-det-icon">📁</div>
        <div class="aw-det-name">${dir.title}</div>
        <div class="aw-det-kind">${dir.items.length} items</div>`;
    }

    elStatus.textContent = `${filtered.length} items${sel ? "  |  1 item selected" + (sel.size ? `  ${sel.size}` : "") : ""}`;
  }

  function doCut() {
    const obj = getSelectedObj();
    if (!obj || FS[simDir].isArchive) return;
    simCut = { fromDir: simDir, item: obj };
    toast(`Cut “${obj.name}” — switch folder and click Paste (Esc cancels)`);
    renderSim();
  }

  function doPaste() {
    if (!simCut || FS[simDir].isArchive) {
      toast("Select an item and click Cut first");
      return;
    }
    if (simCut.fromDir === simDir) {
      toast("Switch to another folder (e.g. Projects) to move the cut item");
      return;
    }
    FS[simCut.fromDir].items = FS[simCut.fromDir].items.filter((x) => x.id !== simCut.item.id);
    FS[simDir].items.push(simCut.item);
    simSelected = simCut.item.id;
    toast(`Moved “${simCut.item.name}” into ${FS[simDir].title}`);
    simCut = null;
    renderSim();
  }

  function doRename() {
    if (!getSelectedObj() || FS[simDir].isArchive) return;
    simRenaming = true;
    toast("Base name selected — extension stays protected");
    renderSim();
  }

  let newCounter = 1;
  function doNewFolder() {
    if (FS[simDir].isArchive) simVisit("home");
    const id = "new_" + Date.now();
    const name = newCounter === 1 ? "New folder" : `New folder (${newCounter})`;
    newCounter++;
    FS[simDir].items.unshift({ id, name, folder: false, icon: "📁", mod: "Just now", type: "File folder", size: "" });
    simSelected = id;
    simRenaming = true;
    toast(`Created “${name}” — type a name and press Enter`);
    renderSim();
  }

  elBack.addEventListener("click", () => {
    if (simHistory.length > 1) {
      simHistory.pop();
      simVisit(simHistory[simHistory.length - 1], false);
    }
  });
  elUp.addEventListener("click", () => {
    if (FS[simDir].parent) simVisit(FS[simDir].parent);
  });
  elSearch.addEventListener("input", () => {
    simFilter = elSearch.value;
    renderSim();
  });
  document.getElementById("cmdNew").addEventListener("click", doNewFolder);
  document.getElementById("cmdCut").addEventListener("click", doCut);
  document.getElementById("cmdPaste").addEventListener("click", doPaste);
  document.getElementById("cmdRename").addEventListener("click", doRename);
  document.getElementById("cmdDetails").addEventListener("click", () => {
    simDetailsOpen = !simDetailsOpen;
    renderSim();
  });

  // Hero "Try it" quick chips
  document.getElementById("tryAddrBtn").addEventListener("click", () => openAddrEdit());
  document.getElementById("tryCutBtn").addEventListener("click", () => {
    if (simDir !== "home") simVisit("home");
    simSelected = "roadmap";
    doCut();
    setTimeout(() => {
      simVisit("projects");
      setTimeout(() => doPaste(), 520);
    }, 650);
  });
  document.getElementById("tryRenameBtn").addEventListener("click", () => {
    if (FS[simDir].isArchive) simVisit("home");
    doRename();
  });
  document.getElementById("tryZipBtn").addEventListener("click", () => {
    simVisit("release_zip");
    toast("Opened Arbor-0.6.0.zip directly as a virtual folder");
  });
  document.getElementById("tryNewBtn").addEventListener("click", doNewFolder);

  // Spotlight "Try in the live demo above" pills
  document.querySelectorAll("[data-demo-path]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const cmd = btn.getAttribute("data-demo-path");
      document.getElementById("arborSim").scrollIntoView({ behavior: "smooth", block: "center" });
      setTimeout(() => {
        openAddrEdit(cmd);
        setTimeout(() => executeAddressInput(cmd), 650);
      }, 420);
    });
  });

  // Keyboard shortcuts inside the live preview
  document.getElementById("arborSim").addEventListener("keydown", (e) => {
    if (e.target.tagName === "INPUT") return;
    if (e.key === "F4" || ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "l") || (e.altKey && e.key.toLowerCase() === "d")) {
      e.preventDefault();
      openAddrEdit();
    } else if (e.key === "F2") { e.preventDefault(); doRename(); }
    else if (e.key === "Escape" && simCut) { simCut = null; toast("Cancelled Cut"); renderSim(); }
    else if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "x") { e.preventDefault(); doCut(); }
    else if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "v") { e.preventDefault(); doPaste(); }
    else if (e.key === "Enter") {
      const sel = getSelectedObj();
      if (sel && (sel.folder || sel.archive)) { e.preventDefault(); simVisit(sel.id); }
    } else if (e.key === "Backspace" && simHistory.length > 1) {
      e.preventDefault();
      simHistory.pop();
      simVisit(simHistory[simHistory.length - 1], false);
    }
  });

  // ================= LANGUAGE + GALLERY =================
  let lang = localStorage.getItem("arbor_lang");
  if (!LANGS.includes(lang)) {
    const nav = (navigator.language || "en").toLowerCase();
    lang = nav.startsWith("zh") ? "zh" : nav.startsWith("ja") ? "ja" : "en";
  }
  let currentShot = "details";

  const galleryImg = document.getElementById("galleryImg");
  const galleryCap = document.getElementById("galleryCap");
  const gtabs = document.querySelectorAll(".gtab");

  function preloadShots() {
    const imgLang = lang === "zh" ? "zh" : "en";
    Object.keys(SHOTS).forEach((k) => {
      const i = new Image();
      i.src = `assets/screenshots/${k}-${imgLang}.png`;
    });
  }

  function renderShot(key, animate = true) {
    currentShot = key;
    const imgLang = lang === "zh" ? "zh" : "en";
    const src = `assets/screenshots/${key}-${imgLang}.png`;
    const [title, desc] = SHOTS[key][lang];
    gtabs.forEach((b) => b.classList.toggle("active", b.dataset.shot === key));
    if (animate && galleryImg.getAttribute("src") !== src) {
      galleryImg.classList.add("fading");
      galleryImg.onload = () => galleryImg.classList.remove("fading");
      galleryImg.src = src;
      galleryImg.alt = title;
      setTimeout(() => galleryImg.classList.remove("fading"), 120);
    } else {
      galleryImg.src = src;
      galleryImg.alt = title;
    }
    galleryCap.innerHTML = `<strong>${title}</strong><span>${desc}</span>`;
  }
  gtabs.forEach((b) => b.addEventListener("click", () => renderShot(b.dataset.shot, true)));

  function applyLang() {
    const dict = I18N[lang];
    document.documentElement.lang = lang === "zh" ? "zh-Hans" : lang;
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const k = el.getAttribute("data-i18n");
      if (dict[k] !== undefined) el.innerHTML = dict[k];
    });
    const nextLabel = LANG_LABELS[LANGS[(LANGS.indexOf(lang) + 1) % LANGS.length]];
    document.getElementById("langBtn").textContent = nextLabel;
    document.getElementById("ftLangBtn").textContent = LANGS.filter((l) => l !== lang).map((l) => LANG_LABELS[l]).join(" / ");
    renderShot(currentShot, false);
    preloadShots();
  }

  function cycleLang() {
    lang = LANGS[(LANGS.indexOf(lang) + 1) % LANGS.length];
    localStorage.setItem("arbor_lang", lang);
    applyLang();
  }
  document.getElementById("langBtn").addEventListener("click", cycleLang);
  document.getElementById("ftLangBtn").addEventListener("click", cycleLang);

  // Copy Homebrew command
  const copyBrew = document.getElementById("copyBrew");
  copyBrew?.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(document.getElementById("brewCmd").textContent.trim());
      copyBrew.textContent = I18N[lang].copied;
      setTimeout(() => { copyBrew.textContent = I18N[lang].copy; }, 1600);
    } catch {}
  });

  // Scroll Reveal
  const io = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add("in");
        io.unobserve(entry.target);
      }
    });
  }, { threshold: 0.1 });
  document.querySelectorAll(".reveal").forEach((el) => io.observe(el));

  // Live GitHub Stars counter (cached in sessionStorage for 10 min)
  function formatStars(n) {
    if (n >= 10000) return `${(n / 1000).toFixed(0)}k`;
    if (n >= 1000) return `${(n / 1000).toFixed(1).replace(/\.0$/, "")}k`;
    return String(n);
  }
  function applyStars(count) {
    if (typeof count !== "number" || !Number.isFinite(count)) return;
    const text = formatStars(count);
    document.querySelectorAll("[data-gh-stars]").forEach((el) => {
      const num = el.querySelector(".gh-num");
      if (num) num.textContent = text;
      el.classList.remove("is-loading");
    });
  }
  async function loadGitHubStars() {
    const cacheKey = "arbor_gh_stars_v1";
    try {
      const cached = JSON.parse(sessionStorage.getItem(cacheKey) || "null");
      if (cached && Date.now() - cached.ts < 10 * 60 * 1000) {
        applyStars(cached.count);
        return;
      }
    } catch {}
    try {
      const res = await fetch("https://api.github.com/repos/iebb/arbor", {
        headers: { Accept: "application/vnd.github+json" },
      });
      if (!res.ok) return;
      const data = await res.json();
      if (typeof data.stargazers_count === "number") {
        applyStars(data.stargazers_count);
        try {
          sessionStorage.setItem(cacheKey, JSON.stringify({ count: data.stargazers_count, ts: Date.now() }));
        } catch {}
      }
    } catch {}
  }

  renderSim();
  applyLang();
  loadGitHubStars();
})();
