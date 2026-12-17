import Foundation

/// Lightweight automatic localization (Simplified Chinese when macOS preferred language starts with `zh`, English otherwise).
enum L10n {
    static let isChinese: Bool = {
        Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") ?? false
    }()

    static func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    static var appTooltip: String { t("BezelLine · 多屏实屏对齐准线", "BezelLine · Multi-Display Alignment") }
    static var modeAlign: String { t("校准模式", "Align") }
    static var modeGuideOnly: String { t("仅横线", "Line Only") }
    static var styleOpticalCyan: String { t("冰白青光", "Optical Cyan") }
    static var styleNeonCyan: String { t("荧光青", "Neon Cyan") }
    static var styleCrimson: String { t("高对比红", "Crimson") }
    static var styleCrosshair: String { t("十字准星", "Crosshair") }

    static var offsetLabel: String { t("副屏微调", "Offset") }
    static var resetButton: String { t("还原初始", "Reset") }
    static var hideButton: String { t("隐藏", "Hide") }
    static var quitButton: String { t("退出", "Quit") }
    static var nextSeamButton: String { t("切换接缝", "Next Seam") }

    static var singleDisplayInfo: String {
        t("仅检测到单块显示器 · 已开启鼠标横线预览", "Single display detected · Mouse guide line active")
    }
    static var singleDisplayHint: String {
        t("接入第二块屏幕后自动出现青色接缝与像素微调 · Esc 隐藏到菜单栏", "Connect a second display to enable seam dragging & fine adjustment · Esc to hide")
    }
    static var noSecondaryName: String { t("未检测到副屏", "No secondary display") }

    static func alignHint(up: String, down: String) -> String {
        t(
            "① 按住两屏边缝青色「↕」把手直接拖动（松手生效）  ② 拖上方滑块或点 \(up)/\(down) 即刻 1px 精调（操作时横线定在屏幕中缝）",
            "1) Drag the cyan seam handle directly (applies on release)  2) Use slider, \(up)/\(down) buttons, scroll wheel, or arrow keys"
        )
    }

    static var guideOnlyHint: String {
        t(
            "仅横线模式：100% 点击穿透，可直接配合「系统设置 → 显示器 → 排列」对照对齐 · Esc 隐藏到菜单栏",
            "Line-only mode: 100% click-through overlay for System Settings → Displays → Arrange · Esc to hide"
        )
    }

    static var menuHideOverlay: String { t("隐藏对齐准线", "Hide Alignment Overlay") }
    static var menuShowOverlay: String { t("显示对齐准线", "Show Alignment Overlay") }
    static var menuSwitchToGuideOnly: String { t("切换为仅横线模式", "Switch to Line-Only Mode") }
    static var menuSwitchToAlign: String { t("切换为校准模式（含接缝拖拽与滑块）", "Switch to Align Mode (Seam Drag + Slider)") }
    static var menuStyleHeader: String { t("准线样式", "Guide Style") }
    static var menuActiveSeamHeader: String { t("当前接缝", "Active Seam") }
    static var menuRestoreInitial: String { t("还原启动前屏幕位置", "Reset to Initial Layout") }
    static var menuOpenDisplaySettings: String { t("打开系统「显示器」设置…", "Open System Display Settings…") }
    static var menuQuit: String { t("退出 BezelLine", "Quit BezelLine") }
}
