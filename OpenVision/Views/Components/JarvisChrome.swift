// Shared Jarvis shell pieces: the cream wash, the talking blob, and the type control.

import SwiftUI

struct JarvisBackground: View {
    var body: some View {
        ZStack {
            Theme.cream
            RadialGradient(colors: [Theme.peach, .clear], center: UnitPoint(x: 0.18, y: 0.08), startRadius: 0, endRadius: 280)
            RadialGradient(colors: [Theme.lavender, .clear], center: UnitPoint(x: 0.92, y: 0.04), startRadius: 0, endRadius: 240)
        }
        .ignoresSafeArea()
    }
}

struct BlobShape: Shape {
    var wobble: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.52, y: h * 0.02))
        path.addCurve(
            to: CGPoint(x: w * 0.98, y: h * 0.48),
            control1: CGPoint(x: w * (0.86 + wobble * 0.04), y: h * 0.00),
            control2: CGPoint(x: w * 1.02, y: h * 0.22)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.98),
            control1: CGPoint(x: w * 0.96, y: h * (0.78 - wobble * 0.04)),
            control2: CGPoint(x: w * 0.78, y: h * 1.02)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.02, y: h * 0.46),
            control1: CGPoint(x: w * 0.20, y: h * 0.96),
            control2: CGPoint(x: w * -0.02, y: h * 0.72)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.52, y: h * 0.02),
            control1: CGPoint(x: w * 0.06, y: h * 0.18),
            control2: CGPoint(x: w * (0.24 - wobble * 0.03), y: h * 0.04)
        )
        return path
    }
}

struct TalkOrb: View {
    var title: String
    var symbol: String
    var active: Bool = false
    var size: CGFloat = 156
    var action: () -> Void

    @State private var breathe = false

    var body: some View {
        Button(action: action) {
            ZStack {
                BlobShape(wobble: active ? 1 : 0)
                    .fill(Theme.ink)
                    .frame(width: size, height: size)
                    .shadow(color: Theme.lime.opacity(0.55), radius: 0, x: 0, y: 0)
                    .overlay(
                        BlobShape(wobble: active ? 1 : 0)
                            .stroke(Theme.lime.opacity(0.42), lineWidth: size * 0.1)
                            .frame(width: size, height: size)
                    )
                    .scaleEffect(breathe ? 1.04 : 1)
                Image(systemName: symbol)
                    .font(.system(size: size * 0.22, weight: .medium))
                    .foregroundColor(Theme.lime)
                    .offset(y: -size * 0.04)
                Text(title)
                    .font(.jarvis(size < 120 ? 11 : 13))
                    .foregroundColor(Theme.ink)
                    .offset(y: size * 0.59)
            }
            .frame(width: size + 24, height: size + 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
    }
}

struct TypeButton: View {
    var size: CGFloat = 52
    var action: () -> Void
    @State private var caretOn = true

    var body: some View {
        Button(action: action) {
            HStack(spacing: 1) {
                Text("Aa")
                    .font(.jarvis(size * 0.35, weight: .semibold))
                Rectangle()
                    .fill(Theme.ink)
                    .frame(width: 1.5, height: size * 0.31)
                    .opacity(caretOn ? 1 : 0)
            }
            .foregroundColor(Theme.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.paper.opacity(0.88)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Type")
        .onAppear {
            withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: true)) {
                caretOn = false
            }
        }
    }
}

struct JarvisMark: View {
    var size: CGFloat = 120

    var body: some View {
        Canvas { context, canvas in
            let scale = canvas.width / 120
            context.scaleBy(x: scale, y: scale)
            var j = Path()
            j.move(to: CGPoint(x: 68, y: 40))
            j.addCurve(to: CGPoint(x: 80, y: 28), control1: CGPoint(x: 68, y: 33), control2: CGPoint(x: 73, y: 28))
            j.addLine(to: CGPoint(x: 84, y: 28))
            j.addCurve(to: CGPoint(x: 96, y: 40), control1: CGPoint(x: 91, y: 28), control2: CGPoint(x: 96, y: 33))
            j.addLine(to: CGPoint(x: 96, y: 82))
            j.addCurve(to: CGPoint(x: 58, y: 116), control1: CGPoint(x: 96, y: 104), control2: CGPoint(x: 80, y: 116))
            j.addCurve(to: CGPoint(x: 24, y: 84), control1: CGPoint(x: 38, y: 116), control2: CGPoint(x: 24, y: 102))
            j.addLine(to: CGPoint(x: 46, y: 84))
            j.addCurve(to: CGPoint(x: 58, y: 96), control1: CGPoint(x: 46, y: 92), control2: CGPoint(x: 52, y: 96))
            j.addCurve(to: CGPoint(x: 72, y: 80), control1: CGPoint(x: 66, y: 96), control2: CGPoint(x: 72, y: 90))
            j.closeSubpath()
            context.fill(j, with: .color(Theme.ink))
            bubble(&context, center: CGPoint(x: 94, y: 20), radius: 12, color: Theme.lavender, tail: CGPoint(x: 86, y: 36))
            bubble(&context, center: CGPoint(x: 50, y: 58), radius: 13, color: Theme.limeDeep, tail: CGPoint(x: 42, y: 74))
            bubble(&context, center: CGPoint(x: 30, y: 80), radius: 13, color: Theme.peach, tail: CGPoint(x: 42, y: 92))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func bubble(_ context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color, tail: CGPoint) {
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
        var path = Path()
        path.move(to: CGPoint(x: center.x - radius * 0.3, y: center.y + radius * 0.6))
        path.addLine(to: tail)
        path.addLine(to: CGPoint(x: center.x + radius * 0.2, y: center.y + radius * 0.7))
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }
}

struct JarvisTabIcon: View {
    let tab: MainTabView.Tab
    let selected: Bool

    var body: some View {
        Image(systemName: tab.icon)
            .font(.system(size: 20, weight: selected ? .semibold : .regular))
            .foregroundColor(selected ? Theme.ink : Color(red: 0.54, green: 0.51, blue: 0.47))
    }
}
