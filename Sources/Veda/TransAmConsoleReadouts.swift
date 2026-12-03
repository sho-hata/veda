import AppKit
import SwiftUI

/// トランザム稼働中に下部ノッチへ横並びで表示する一時停止／再開・スタンバイ復帰コントロール
struct ActiveNotchControls: View {
    let uiScale: CGFloat
    let isPaused: Bool
    let isPauseHovered: Bool
    let isStandbyHovered: Bool
    let selectedControl: TransAmSettings.ActiveNotchControl?
    let onPauseHoverChanged: (Bool) -> Void
    let onStandbyHoverChanged: (Bool) -> Void
    let onFocusControlChanged: (TransAmSettings.ActiveNotchControl) -> Void
    let onTogglePause: () -> Void
    let onStandby: () -> Void

    @FocusState private var focusedControl: TransAmSettings.ActiveNotchControl?

    private var isPauseSelected: Bool {
        selectedControl == .pause || focusedControl == .pause
    }

    private var isStandbySelected: Bool {
        selectedControl == .standby || focusedControl == .standby
    }

    var body: some View {
        HStack(spacing: 4.5 * uiScale) {
            Button(action: onTogglePause) {
                HStack(spacing: 3.0 * uiScale) {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 5.8 * uiScale, weight: .bold))
                    Text(isPaused ? "RESUME" : "PAUSE")
                        .font(.system(size: 6.2 * uiScale, weight: .bold, design: .monospaced))
                        .tracking(0.55 * uiScale)
                }
                .lineLimit(1)
                .fixedSize()
            }
            .buttonStyle(
                NotchActionButtonStyle(
                    uiScale: uiScale,
                    isHovered: isPauseHovered,
                    isSelected: isPauseSelected,
                    tone: isPaused ? .cyan : .magenta
                )
            )
            .focusable()
            .focused($focusedControl, equals: .pause)
            .focusEffectDisabled()
            .onHover { hovering in
                onPauseHoverChanged(hovering)
            }
            .onDisappear {
                onPauseHoverChanged(false)
            }
            .help(isPaused ? "再開 (Space / Enter)" : "一時停止 (Space / Enter)")
            .accessibilityLabel(isPaused ? "トランザム再開" : "トランザム一時停止")

            Button(action: onStandby) {
                Text("STANDBY")
                    .font(.system(size: 6.2 * uiScale, weight: .bold, design: .monospaced))
                    .tracking(0.55 * uiScale)
                    .lineLimit(1)
                    .fixedSize()
            }
            .buttonStyle(
                NotchActionButtonStyle(
                    uiScale: uiScale,
                    isHovered: isStandbyHovered,
                    isSelected: isStandbySelected,
                    tone: .magenta
                )
            )
            .focusable()
            .focused($focusedControl, equals: .standby)
            .focusEffectDisabled()
            .onHover { hovering in
                onStandbyHoverChanged(hovering)
            }
            .onDisappear {
                onStandbyHoverChanged(false)
            }
            .help("スタンバイへ復帰 (Esc)")
            .accessibilityLabel("スタンバイへ復帰")
        }
        .onAppear {
            syncFocus(to: selectedControl)
        }
        .task(id: selectedControl) {
            await Task.yield()
            syncFocus(to: selectedControl)
        }
        .onChange(of: selectedControl) { _, newControl in
            syncFocus(to: newControl)
        }
        .onChange(of: focusedControl) { _, newFocus in
            if let newFocus, newFocus != selectedControl {
                onFocusControlChanged(newFocus)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard notification.object is TransAmConsoleWindow else { return }
            syncFocus(to: selectedControl)
        }
    }

    private func syncFocus(to control: TransAmSettings.ActiveNotchControl?) {
        guard focusedControl != control else { return }
        focusedControl = control
    }
}

private struct NotchActionButtonStyle: ButtonStyle {
    enum Tone {
        case magenta
        case cyan
    }

    let uiScale: CGFloat
    let isHovered: Bool
    let isSelected: Bool
    let tone: Tone

    func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = isHovered || isSelected || configuration.isPressed
        let accent: Color
        let bgColor: Color
        let shadowColor: Color

        switch tone {
        case .magenta:
            accent = Color(red: 0.96, green: 0.34, blue: 0.74)
            bgColor =
                isHighlighted
                ? Color(red: 0.15, green: 0.028, blue: 0.20)
                : Color(red: 0.09, green: 0.018, blue: 0.14)
            shadowColor = Color(red: 0.85, green: 0.16, blue: 0.62)
        case .cyan:
            accent = Color(red: 0.34, green: 0.94, blue: 0.96)
            bgColor =
                isHighlighted
                ? Color(red: 0.03, green: 0.16, blue: 0.21)
                : Color(red: 0.018, green: 0.10, blue: 0.15)
            shadowColor = Color(red: 0.16, green: 0.82, blue: 0.86)
        }

        let labelOpacity = isSelected ? 0.96 : (isHovered || configuration.isPressed ? 0.90 : 0.68)
        let borderOpacity = isSelected ? 0.82 : (isHovered || configuration.isPressed ? 0.72 : 0.36)

        return configuration.label
            .foregroundStyle(accent.opacity(labelOpacity))
            .padding(.horizontal, 6.0 * uiScale)
            .padding(.vertical, 3.4 * uiScale)
            .background(
                bgColor.opacity(isHighlighted ? 0.88 : 0.78),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        accent.opacity(borderOpacity),
                        lineWidth: (isSelected ? 1.0 : (isHighlighted ? 0.95 : 0.8)) * uiScale
                    )
            )
            .shadow(
                color: shadowColor.opacity(isSelected ? 0.36 : (isHighlighted ? 0.30 : 0.14)),
                radius: (isSelected ? 4.5 : (isHighlighted ? 4.0 : 3.0)) * uiScale
            )
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isHighlighted)
            .animation(.easeOut(duration: 0.12), value: isSelected)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// 5 分間ノーマルモード休憩時に下部ノッチへ表示するカウントダウン HUD
struct StandbyRestReadout: View {
    let countdownText: String
    let breath: Double
    let uiScale: CGFloat

    var body: some View {
        let greenBright = Color(red: 0.66, green: 1.0, blue: 0.50)
        let greenCore = Color(red: 0.24, green: 0.88, blue: 0.28)

        VStack(spacing: 2.2 * uiScale) {
            Text("REST")
                .font(.system(size: 6.0 * uiScale, weight: .bold, design: .monospaced))
                .tracking(1.6 * uiScale)
                .foregroundStyle(Color(red: 0.76, green: 1.0, blue: 0.66).opacity(0.84))

            HStack(spacing: 4.0 * uiScale) {
                Rectangle()
                    .fill(greenBright.opacity(0.45))
                    .frame(width: 6 * uiScale, height: max(1.0, 1.0 * uiScale))
                MechaVectorText(
                    text: countdownText,
                    charWidth: 5.0 * uiScale,
                    charHeight: 8.0 * uiScale,
                    spacing: 1.7 * uiScale,
                    strokeWidth: 1.25 * uiScale,
                    coreColor: greenBright,
                    highlightColor: greenBright,
                    glowColor: greenCore,
                    glowRadius: (3.6 + CGFloat(breath) * 1.2) * uiScale
                )
                Rectangle()
                    .fill(greenBright.opacity(0.45))
                    .frame(width: 6 * uiScale, height: max(1.0, 1.0 * uiScale))
            }
        }
        .padding(.horizontal, 8 * uiScale)
        .padding(.vertical, 4 * uiScale)
        .background(
            Color(red: 0.015, green: 0.11, blue: 0.032).opacity(0.88),
            in: RoundedRectangle(cornerRadius: 7 * uiScale, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7 * uiScale, style: .continuous)
                .strokeBorder(
                    Color(red: 0.45, green: 1.0, blue: 0.36).opacity(0.58),
                    lineWidth: 0.9 * uiScale
                )
        )
        .shadow(color: Color(red: 0.24, green: 0.96, blue: 0.28).opacity(0.36), radius: 6 * uiScale)
    }
}

/// ガンダム00 コックピット表示準拠の均等線幅ジオメトリックサンセリフ「TRANS-AM」ベクターロゴ
struct TransAmLogoText: View {
    let charWidth: CGFloat
    let charHeight: CGFloat
    let spacing: CGFloat
    let coreColor: Color
    let highlightColor: Color
    let glowColor: Color
    let glowRadius: CGFloat
    let rimWidth: CGFloat

    private let characters: [Character] = Array("TRANS-AM")

    private var strokeWidth: CGFloat {
        max(1.2, charHeight * 0.142)
    }

    private var totalWidth: CGFloat {
        var sum: CGFloat = 0
        for (idx, ch) in characters.enumerated() {
            sum += widthFactor(for: ch) * charWidth
            if idx + 1 < characters.count {
                sum += spacing
            }
        }
        return max(1, sum)
    }

    var body: some View {
        let sw = strokeWidth
        let pad = glowRadius * 1.5 + sw + rimWidth + 2
        let w = totalWidth
        let h = charHeight

        Canvas { ctx, _ in
            var fullPath = Path()
            var cursorX = pad
            let originY = pad

            for (idx, ch) in characters.enumerated() {
                let cw = widthFactor(for: ch) * charWidth
                addStrokedGlyph(
                    ch,
                    in: CGRect(x: cursorX, y: originY, width: cw, height: h),
                    strokeWidth: sw,
                    to: &fullPath
                )
                cursorX += cw
                if idx + 1 < characters.count {
                    cursorX += spacing
                }
            }

            let clipRect = Path(CGRect(x: 0, y: originY, width: w + pad * 2, height: h))
            let strokeStyle = StrokeStyle(lineWidth: sw, lineCap: .butt, lineJoin: .miter, miterLimit: 2.2)
            let glowStyle = StrokeStyle(lineWidth: sw * 1.35, lineCap: .butt, lineJoin: .miter, miterLimit: 2.2)

            // 1. 控えめなマゼンタグロー
            ctx.drawLayer { layerCtx in
                layerCtx.addFilter(.blur(radius: glowRadius))
                layerCtx.drawLayer { clipped in
                    clipped.clip(to: clipRect)
                    clipped.stroke(fullPath, with: .color(glowColor.opacity(0.72)), style: glowStyle)
                }
            }

            // 2. 白抜きなしの落ち着いた均等線幅マゼンタピンク本体
            ctx.drawLayer { clipped in
                clipped.clip(to: clipRect)
                clipped.stroke(
                    fullPath,
                    with: .linearGradient(
                        Gradient(colors: [coreColor, glowColor]),
                        startPoint: CGPoint(x: pad, y: originY),
                        endPoint: CGPoint(x: pad, y: originY + h)
                    ),
                    style: strokeStyle
                )
            }

            // 3. リム幅が指定された場合のみハイライト芯線を描画
            if rimWidth > 0.01 {
                ctx.drawLayer { clipped in
                    clipped.clip(to: clipRect)
                    clipped.stroke(
                        fullPath,
                        with: .color(highlightColor.opacity(0.35)),
                        style: StrokeStyle(lineWidth: rimWidth, lineCap: .butt, lineJoin: .miter, miterLimit: 2.2)
                    )
                }
            }
        }
        .frame(width: w + pad * 2, height: h + pad * 2)
        .padding(-pad)
    }

    private func widthFactor(for ch: Character) -> CGFloat {
        switch ch {
        case "T": return 0.92
        case "R": return 0.96
        case "A": return 1.02
        case "N": return 0.98
        case "S": return 0.92
        case "-": return 0.62
        case "M": return 1.16
        default: return 1.0
        }
    }

    private func addStrokedGlyph(_ ch: Character, in rect: CGRect, strokeWidth sw: CGFloat, to path: inout Path) {
        let hx = (sw * 0.5) / max(1, rect.width)
        let hy = (sw * 0.5) / max(1, rect.height)

        func p(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * nx, y: rect.minY + rect.height * ny)
        }

        switch ch {
        case "T":
            // 均等線幅のシャープな水平バー＋中央縦柱
            path.move(to: p(0.00, hy))
            path.addLine(to: p(1.00, hy))
            path.move(to: p(0.50, hy))
            path.addLine(to: p(0.50, 1.00))

        case "R":
            // 均等線幅の縦柱＋滑らかな上部ボウル＋右斜め下へ伸びる直線脚
            path.move(to: p(hx, 1.00))
            path.addLine(to: p(hx, hy))
            path.addLine(to: p(0.56, hy))
            path.addCurve(to: p(1.00 - hx, 0.30), control1: p(0.82, hy), control2: p(1.00 - hx, 0.14))
            path.addCurve(to: p(0.56, 0.53), control1: p(1.00 - hx, 0.45), control2: p(0.82, 0.53))
            path.addLine(to: p(hx, 0.53))

            path.move(to: p(0.55, 0.53))
            path.addLine(to: p(0.95, 1.06))

        case "A":
            // 鋭角な三角シルエットの均等線幅 A（フラット頂点＆直線脚＋横バー）
            path.move(to: p(0.04, 1.06))
            path.addLine(to: p(0.44, hy))
            path.addLine(to: p(0.56, hy))
            path.addLine(to: p(0.96, 1.06))

            path.move(to: p(0.19, 0.69))
            path.addLine(to: p(0.81, 0.69))

        case "N":
            // シャープな左右縦柱＋対角ストローク
            path.move(to: p(hx, 1.00))
            path.addLine(to: p(hx, hy))
            path.addLine(to: p(hx + 0.06, hy))
            path.addLine(to: p(1.00 - hx - 0.06, 1.00 - hy))
            path.addLine(to: p(1.00 - hx, 1.00 - hy))
            path.addLine(to: p(1.00 - hx, 0.00))

        case "S":
            // 滑らかな流線曲線のジオメトリックサンセリフ S
            path.move(to: p(0.90, 0.21))
            path.addCurve(to: p(0.50, hy), control1: p(0.86, 0.09), control2: p(0.71, hy))
            path.addCurve(to: p(hx + 0.02, 0.27), control1: p(0.24, hy), control2: p(hx + 0.02, 0.13))
            path.addCurve(to: p(0.52, 0.49), control1: p(hx + 0.02, 0.41), control2: p(0.22, 0.45))
            path.addCurve(to: p(1.00 - hx - 0.01, 0.74), control1: p(0.82, 0.53), control2: p(1.00 - hx - 0.01, 0.59))
            path.addCurve(to: p(0.49, 1.00 - hy), control1: p(1.00 - hx - 0.01, 0.90), control2: p(0.78, 1.00 - hy))
            path.addCurve(to: p(0.08, 0.79), control1: p(0.24, 1.00 - hy), control2: p(0.11, 0.91))

        case "-":
            path.move(to: p(0.10, 0.54))
            path.addLine(to: p(0.90, 0.54))

        case "M":
            // 均等線幅の左右縦柱＋底付近までシャープに落ちる中央 V
            path.move(to: p(hx, 1.00))
            path.addLine(to: p(hx, hy))
            path.addLine(to: p(hx + 0.08, hy))
            path.addLine(to: p(0.47, 0.87))
            path.addLine(to: p(0.53, 0.87))
            path.addLine(to: p(1.00 - hx - 0.08, hy))
            path.addLine(to: p(1.00 - hx, hy))
            path.addLine(to: p(1.00 - hx, 1.00))

        default:
            break
        }
    }
}

/// ガンダム00 コックピット表示準拠の角張ったシャープなベクター文字描画ビュー（タイマー数値用）
struct MechaVectorText: View {
    let text: String
    let charWidth: CGFloat
    let charHeight: CGFloat
    let spacing: CGFloat
    let strokeWidth: CGFloat
    let coreColor: Color
    let highlightColor: Color
    let glowColor: Color
    let glowRadius: CGFloat

    private var characters: [Character] { Array(text) }

    private var totalWidth: CGFloat {
        var sum: CGFloat = 0
        for (idx, ch) in characters.enumerated() {
            sum += widthFactor(for: ch) * charWidth
            if idx + 1 < characters.count {
                sum += spacing
            }
        }
        return max(1, sum)
    }

    var body: some View {
        let pad = glowRadius * 1.4 + strokeWidth
        let w = totalWidth
        let h = charHeight

        Canvas { ctx, _ in
            var fullPath = Path()
            var cursorX = pad
            let originY = pad

            for (idx, ch) in characters.enumerated() {
                let cw = widthFactor(for: ch) * charWidth
                addGlyph(ch, in: CGRect(x: cursorX, y: originY, width: cw, height: h), to: &fullPath)
                cursorX += cw
                if idx + 1 < characters.count {
                    cursorX += spacing
                }
            }

            let style = StrokeStyle(lineWidth: strokeWidth, lineCap: .butt, lineJoin: .miter, miterLimit: 2.4)

            // 1. 控えめなグロー
            ctx.drawLayer { layerCtx in
                layerCtx.addFilter(.blur(radius: glowRadius))
                layerCtx.stroke(
                    fullPath, with: .color(glowColor.opacity(0.72)),
                    style: StrokeStyle(
                        lineWidth: strokeWidth * 1.5,
                        lineCap: .butt,
                        lineJoin: .miter,
                        miterLimit: 2.4
                    ))
            }

            // 2. 白抜きなしの落ち着いたストローク
            ctx.stroke(
                fullPath,
                with: .linearGradient(
                    Gradient(colors: [coreColor, glowColor]),
                    startPoint: CGPoint(x: pad, y: originY),
                    endPoint: CGPoint(x: pad, y: originY + h)
                ),
                style: style
            )
        }
        .frame(width: w + pad * 2, height: h + pad * 2)
        .padding(-pad)
    }

    private func widthFactor(for ch: Character) -> CGFloat {
        switch ch {
        case "-", ":", ".": return ch == "-" ? 0.62 : 0.36
        case "M": return 1.12
        default: return 1.0
        }
    }

    private func addGlyph(_ ch: Character, in rect: CGRect, to path: inout Path) {
        func p(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * nx, y: rect.minY + rect.height * ny)
        }

        func seg(_ pts: [(CGFloat, CGFloat)]) {
            guard let first = pts.first else { return }
            path.move(to: p(first.0, first.1))
            for pt in pts.dropFirst() {
                path.addLine(to: p(pt.0, pt.1))
            }
        }

        switch ch {
        case "T":
            seg([(0.0, 0.04), (1.0, 0.04)])
            seg([(0.50, 0.04), (0.50, 1.0)])

        case "R":
            seg([(0.06, 1.0), (0.06, 0.04), (0.78, 0.04), (0.94, 0.18), (0.94, 0.40), (0.78, 0.54), (0.06, 0.54)])
            seg([(0.58, 0.54), (0.94, 1.0)])

        case "A":
            seg([(0.04, 1.0), (0.38, 0.04), (0.62, 0.04), (0.96, 1.0)])
            seg([(0.19, 0.66), (0.81, 0.66)])

        case "N":
            seg([(0.06, 1.0), (0.06, 0.04), (0.14, 0.04), (0.86, 0.96), (0.94, 0.96), (0.94, 0.0)])

        case "S":
            seg([
                (0.94, 0.16), (0.80, 0.04), (0.18, 0.04), (0.06, 0.16),
                (0.06, 0.37), (0.18, 0.49), (0.82, 0.49), (0.94, 0.61),
                (0.94, 0.85), (0.80, 0.97), (0.18, 0.97), (0.06, 0.85),
            ])

        case "-":
            seg([(0.08, 0.52), (0.92, 0.52)])

        case "M":
            seg([(0.05, 1.0), (0.05, 0.04), (0.13, 0.04), (0.50, 0.72), (0.87, 0.04), (0.95, 0.04), (0.95, 1.0)])

        case "0":
            seg([
                (0.18, 0.04), (0.82, 0.04), (0.94, 0.16), (0.94, 0.85),
                (0.82, 0.97), (0.18, 0.97), (0.06, 0.85), (0.06, 0.16), (0.18, 0.04),
            ])

        case "1":
            seg([(0.24, 0.16), (0.56, 0.04), (0.56, 0.98)])
            seg([(0.18, 0.97), (0.90, 0.97)])

        case "2":
            seg([
                (0.06, 0.18), (0.18, 0.04), (0.82, 0.04), (0.94, 0.16),
                (0.94, 0.40), (0.82, 0.50), (0.18, 0.50), (0.06, 0.62),
                (0.06, 0.97), (0.96, 0.97),
            ])

        case "3":
            seg([
                (0.08, 0.04), (0.82, 0.04), (0.94, 0.16), (0.94, 0.38),
                (0.82, 0.49), (0.28, 0.49),
            ])
            seg([
                (0.82, 0.49), (0.94, 0.61), (0.94, 0.85), (0.82, 0.97), (0.08, 0.97),
            ])

        case "4":
            seg([(0.10, 0.04), (0.10, 0.54), (0.94, 0.54)])
            seg([(0.78, 0.04), (0.78, 1.0)])

        case "5":
            seg([
                (0.94, 0.04), (0.08, 0.04), (0.08, 0.48), (0.82, 0.48),
                (0.94, 0.60), (0.94, 0.85), (0.82, 0.97), (0.08, 0.97),
            ])

        case "6":
            seg([
                (0.92, 0.04), (0.18, 0.04), (0.06, 0.16), (0.06, 0.85),
                (0.18, 0.97), (0.82, 0.97), (0.94, 0.85), (0.94, 0.60),
                (0.82, 0.49), (0.06, 0.49),
            ])

        case "7":
            seg([(0.06, 0.04), (0.94, 0.04), (0.46, 1.0)])

        case "8":
            seg([
                (0.18, 0.04), (0.82, 0.04), (0.94, 0.16), (0.94, 0.38),
                (0.82, 0.49), (0.18, 0.49), (0.06, 0.38), (0.06, 0.16), (0.18, 0.04),
            ])
            seg([
                (0.18, 0.49), (0.06, 0.61), (0.06, 0.85), (0.18, 0.97),
                (0.82, 0.97), (0.94, 0.85), (0.94, 0.61), (0.82, 0.49),
            ])

        case ":":
            seg([(0.50, 0.23), (0.50, 0.39)])
            seg([(0.50, 0.63), (0.50, 0.79)])

        case ".":
            seg([(0.50, 0.81), (0.50, 0.97)])

        case "9":
            seg([
                (0.94, 0.49), (0.18, 0.49), (0.06, 0.38), (0.06, 0.16),
                (0.18, 0.04), (0.82, 0.04), (0.94, 0.16), (0.94, 0.85),
                (0.82, 0.97), (0.12, 0.97),
            ])

        default:
            break
        }
    }
}
