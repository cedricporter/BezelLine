<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="BezelLine 应用图标" />
</p>

<h1 align="center">BezelLine</h1>

<p align="center">
  <strong>跨过显示器物理边框直接对齐 macOS 多屏位置，零权限、零盲猜。</strong>
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-0b1320?style=flat-square&logo=apple" alt="macOS 13+" />
  <img src="https://img.shields.io/badge/swift-5.10%2B-f05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5.10+" />
  <img src="https://img.shields.io/badge/permissions-无需权限-24d3ee?style=flat-square" alt="无需权限" />
  <img src="https://img.shields.io/badge/license-MIT-2ea043?style=flat-square" alt="MIT License" />
</p>

<p align="center">
  <img src="docs/preview.svg" alt="BezelLine 双屏实屏对齐示意图" width="900" />
</p>

---

## 为什么做 BezelLine？

在 macOS 上使用两块不同高度、横竖混排（例如横屏 + 竖屏）或不同支架高度的显示器时，系统设置里的「显示器 → 排列」只能盲拖两个小方块，拖完再把鼠标划过屏幕边框试手感，上下错位一两厘米还得回去反复调。

**BezelLine** 会在鼠标所在高度画一条横跨所有显示器的光学准线，并高亮标出两块屏幕的共享接缝。直接按住屏幕边缘的青色 **`↕` / `↔`** 把手上下拖动，眼睛盯着显示器物理边框把两段线接成一条直线，松手即刻永久写入 macOS 系统排列。

## 核心特性

- **跨屏光学准线**：用每屏仅 `14pt` 宽的轻量悬浮条实时跟随鼠标（暗色外衬 + 冰白／青色核心 + 边框对准微箭头），黑白背景都清晰，100% 点击穿透。
- **接缝边条高亮 + 实屏直接拖动**：自动识别左右与上下排列的共享接缝（支持 3 屏及以上），青色标出可跨屏区间、淡红标出不可跨屏的悬空挡墙。拖动任意一侧青色接缝即可 60fps 零闪烁实时预览并显示 `pt / mm` 差值，松手通过 `CGConfigureDisplayOrigin` 一次性永久写入系统，并自动补偿鼠标坐标避免光标跳动。
- **悬浮栏滑块与 1px 即刻微调**：内置实时偏移滑块、即点即生效的 `±1pt` / `±10pt` 按钮、滚轮微调、键盘方向键精调（`Shift` 为 `10pt`，`Option` 为 `50pt`）以及一键「还原初始」（`⌘Z`）。鼠标移到顶部控制栏时，参考线会自动定在接缝中点，方便眼睛直视屏幕中缝对准。
- **双模式与四种准线样式**：支持在「校准模式」与「仅横线」之间一键切换，提供冰白青光、荧光青、高对比红、十字准星四种预设。
- **零权限、零依赖、原生双语**：纯 Swift / AppKit / CoreGraphics 构建，无需辅助功能、输入监控或录屏权限；界面自动随 macOS 系统语言切换简体中文／英文。
- **菜单栏常驻、用完即关**：采用 `LSUIElement` 隐藏 Dock 图标。对齐结果直接写入 macOS 系统配置，调完直接退出应用即可，重启依然生效。

## 安装与使用

### 从源码构建

环境要求：macOS 13.0+ 与 Xcode Command Line Tools（`swift`）。

```bash
git clone https://github.com/cedricporter/BezelLine.git
cd BezelLine

# 运行单元测试
swift test

# 编译、自签名并启动 dist/BezelLine.app
./script/build.sh --run
```

### 快速上手

1. 启动 `BezelLine.app`，屏幕上立即出现跨屏准线、青色接缝把手与顶部悬浮控制栏。
2. **最快对齐**：按住屏幕边缘的青色 **`↕`**（或 **`↔`**）把手直接拖动，把两块屏幕上的准线对成一条跨过物理边框的直线后松手，即刻永久保存。
3. **1px 精修**：拖动顶部滑块、点击 `↑1 / ↓1`、在控制栏上滚轮，或点中微调按钮后用键盘 `↑` / `↓` 精调。
4. 把鼠标左右划过屏幕边框验收手感，满意后点「退出」即可，设置已保存在系统中。

### 快捷键（控制栏获得焦点时）

| 快捷键 | 功能 |
|---|---|
| `↑` / `↓`（左右双屏）或 `←` / `→`（上下双屏） | 副屏微调 `1pt` |
| `Shift` + 方向键 | 副屏微调 `10pt` |
| `Option` + 方向键 | 副屏微调 `50pt` |
| `⌘Z` | 还原到本次启动前的屏幕排列 |
| `Esc` | 取消当前拖动，或隐藏悬浮层到菜单栏 |

### 混搭不同缩放比例屏幕的对齐提示（如 MacBook + 外接显示器）

如果两块显示器的逻辑像素密度（`mm/pt`）一致（例如两台同尺寸、同缩放的 27 寸显示器），只要对准接缝上的任意一点，整条边从顶到底都会 1:1 严丝合缝。

如果是混搭不同密度或缩放的屏幕，例如 27 寸外接显示器采用 `2560 × 1440` 缩放（约 `0.236 mm/pt`）配 16 寸 MacBook Pro 的 `1728 × 1117`（约 `0.199 mm/pt`），由于 macOS 原生排屏只按逻辑点（`pt`）平移坐标、不会按物理比例缩放跨屏移动，两屏只能在某一个高度完全重合，往最顶或最底端会产生线性的比例漂移：

- **对准最常用的跨屏高度**：把准线移到小屏幕中部附近（平时鼠标最常划过边框的高度），直接拖动青色接缝把手在该高度对成一条直线，日常跨屏手感最顺。
- **想实现整条边接近 1:1 对齐**：可在系统「显示器」设置里把两屏缩放调到接近的 `mm/pt`；例如把 16 寸 MacBook Pro 调到下一档偏大文字（`1496 × 967`，约 `0.230 mm/pt`），与 27 寸 `2560 × 1440` 仅差不到 3%，全屏上下误差可压到几毫米以内。

## 实现原理

1. **调用原生 CoreGraphics 排屏接口**：直接通过 `CGBeginDisplayConfiguration`、`CGConfigureDisplayOrigin` 与 `CGCompleteDisplayConfiguration(..., .permanently)` 持久化副屏坐标，和系统设置走同一套公开接口，不需要任何隐私授权。
2. **纯内存零闪烁预览**：拖动接缝或滑块期间不触发系统重排，而是在内存中计算虚拟偏移草稿 `AlignmentDraft`，以 60fps 仅平移轻量级窄条 `NSPanel`。
3. **双侧对称拖拽与光标补偿**：拖副屏侧时锁定主屏参照线、副屏线跟手走；拖主屏侧时锁定副屏线、主屏线跟手走。松手瞬间一次性提交系统坐标，并调用 `CGWarpMouseCursorPosition` 补回对应偏移，确保松手时鼠标与准线纹丝不动。

## 开发与发版打包

```bash
# 运行核心几何单测
swift test

# 打包并执行无副作用自检（不会改动真实屏幕位置）
./script/build.sh --verify

# 构建 Release 版本 .app
./script/build.sh --release

# 打包可上传 GitHub Release 的 .zip 与 SHA-256 校验文件
VERSION=1.0.0 ./script/build.sh --package
```

## 参与贡献

欢迎提交 Issue 或 Pull Request，详情见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 开源协议

[MIT License](LICENSE) © 2026 Cedric Porter
