import SwiftUI
import QuartzCore
import CoreText

/// Card proportions (ISO ID-1) and the sizes that hang off its width.
enum CardMetrics {
    static let aspect: CGFloat = 85.6 / 53.98
    /// Where the chip sits on the front face, as a fraction of the face (y down).
    static let chipCentre = CGPoint(x: 0.80, y: 0.50)

    static func size(width: CGFloat) -> CGSize {
        CGSize(width: width, height: width / aspect)
    }
    /// One design point at the reference width of 320.
    static func unit(width: CGFloat) -> CGFloat { width / 320 }
    static func corner(width: CGFloat) -> CGFloat { width * 0.045 }
    static func thickness(width: CGFloat) -> CGFloat { width * 0.012 }
}

/// The card as a real object: two shaded faces and a core, placed in 3D with one
/// shared perspective transform and driven by `SilkCardController`.
struct SilkCard: View {
    let controller: SilkCardController
    let finish: CardFinish
    var name: String = ""
    var width: CGFloat = 320
    var isInteractive = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accessibilityText: String {
        name.isEmpty ? finish.name + " card" : finish.name + " card, " + name
    }

    var body: some View {
        let size = CardMetrics.size(width: width)
        let unit = CardMetrics.unit(width: width)
        let usesTilt = !reduceMotion

        TimelineView(.animation) { timeline in
            let pose = controller.step(
                at: timeline.date.timeIntervalSinceReferenceDate,
                floats: false,          // the card rests still until it is touched
                tilt: usesTilt ? MotionService.shared.tilt : .zero
            )
            SilkCardStage(pose: pose, finish: finish, engraving: controller.engraving,
                          numberReveal: controller.numberReveal, width: width)
                .scaleEffect(CGFloat(pose.scale))
                .offset(y: CGFloat(pose.lift) * unit)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onTapGesture {
            if isInteractive { controller.flip() }
        }
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in
                    controller.drag(translation: value.translation)
                }
                .onEnded { value in
                    controller.endDrag(velocity: value.velocity)
                },
            including: isInteractive ? .all : .subviews
        )
        .onAppear {
            Haptics.prepare()
            MotionService.shared.start()
        }
        .onDisappear {
            MotionService.shared.stop()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(isInteractive ? "Double tap to flip the card" : "")
    }
}

// MARK: - Stage

/// Draws the card for one pose. Stateless.
struct SilkCardStage: View {
    let pose: SilkCardController.Pose
    let finish: CardFinish
    let engraving: NameEngraving?
    let numberReveal: NameEngraving?
    let width: CGFloat

    var body: some View {
        let size = CardMetrics.size(width: width)
        let unit = CardMetrics.unit(width: width)
        let shape = RoundedRectangle(cornerRadius: CardMetrics.corner(width: width), style: .continuous)

        let yaw = pose.yaw * .pi / 180
        let pitch = pose.pitch * .pi / 180
        let showsFront = cos(yaw) >= 0
        let facing = abs(cos(yaw)) * abs(cos(pitch))

        let half = CardMetrics.thickness(width: width) / 2
        let frontTransform = Self.transform(size: size, yaw: yaw, pitch: pitch, lift: half)
        let backTransform = Self.transform(size: size, yaw: yaw + .pi, pitch: pitch, lift: half)
        let nearTransform = showsFront ? frontTransform : backTransform
        let farTransform = showsFront ? backTransform : frontTransform

        ZStack {
            // Contact shadow on the dark floor behind the card.
            shape
                .fill(Color.black)
                .frame(width: size.width, height: size.height)
                .projectionEffect(nearTransform)
                .blur(radius: 22 * unit)
                .opacity(0.35 + 0.25 * facing)
                .offset(y: 34 * unit)

            // The far face in plain core colour; the sliver that shows is the edge.
            shape
                .fill(finish.edge)
                .frame(width: size.width, height: size.height)
                .projectionEffect(farTransform)

            SilkFace(pose: pose, isBack: false, engraving: engraving, width: width,
                     view: CGPoint(x: sin(yaw), y: sin(pitch)), facing: facing)
                .opacity(showsFront ? 1 : 0)
                .projectionEffect(frontTransform)

            SilkFace(pose: pose, isBack: true, engraving: nil, width: width,
                     view: CGPoint(x: -sin(yaw), y: sin(pitch)), facing: facing)
                .opacity(showsFront ? 0 : 1)
                .projectionEffect(backTransform)

            // The powder that becomes the name: a fine stream from the chip to the name line,
            // riding just above the front face.
            if let engraving, pose.engraveTime >= 0, pose.engraveTime < engraving.total {
                EngravingDust(engraving: engraving, time: pose.engraveTime, unit: unit, tint: finish.swatch[0])
                    .frame(width: size.width, height: size.height)
                    .projectionEffect(Self.transform(size: size, yaw: yaw, pitch: pitch, lift: half + 1))
                    .opacity(showsFront ? 1 : 0)
                    .allowsHitTesting(false)
            }
            // The same powder again after activation, this time making the card number.
            if let numberReveal, pose.numberTime > -0.9, pose.numberTime < numberReveal.total {
                EngravingDust(engraving: numberReveal, time: pose.numberTime, unit: unit, tint: finish.swatch[0])
                    .frame(width: size.width, height: size.height)
                    .projectionEffect(Self.transform(size: size, yaw: yaw, pitch: pitch, lift: half + 1))
                    .opacity(showsFront ? 1 : 0)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Push a face out along its normal, rotate about the card's centre, then project.
    static func transform(size: CGSize, yaw: Double, pitch: Double, lift: CGFloat,
                          perspectiveWidth: CGFloat? = nil) -> ProjectionTransform {
        var t = CATransform3DIdentity
        t.m34 = -1 / ((perspectiveWidth ?? size.width) * 2.6)
        t = CATransform3DRotate(t, CGFloat(pitch), 1, 0, 0)
        t = CATransform3DRotate(t, CGFloat(yaw), 0, 1, 0)
        t = CATransform3DTranslate(t, 0, 0, lift)

        let toCentre = CATransform3DMakeTranslation(-size.width / 2, -size.height / 2, 0)
        let fromCentre = CATransform3DMakeTranslation(size.width / 2, size.height / 2, 0)
        return ProjectionTransform(CATransform3DConcat(CATransform3DConcat(toCentre, t), fromCentre))
    }
}

// MARK: - Faces

/// One face: the silk shader, then the printed marks on top of it.
struct SilkFace: View {
    let pose: SilkCardController.Pose
    let isBack: Bool
    let engraving: NameEngraving?
    let width: CGFloat
    /// How far this face is turned from the viewer (sin yaw, sin pitch).
    let view: CGPoint
    let facing: Double

    var body: some View {
        let size = CardMetrics.size(width: width)
        let shape = RoundedRectangle(cornerRadius: CardMetrics.corner(width: width), style: .continuous)

        ZStack {
            Rectangle()
                .fill(Color.white)
                .colorEffect(ShaderLibrary.silk(
                    .float2(size),
                    .float(pose.time),
                    .float(pose.from),
                    .float(pose.to),
                    .float(pose.progress),
                    .float2(view),
                    .float(pose.charge),
                    .float(pose.flash),
                    .float(pose.ripple),
                    .float2(CardMetrics.chipCentre),
                    .float(isBack ? 1.0 : 0.0)
                ))

            if isBack {
                CardBackMarks(width: width, isRevealed: pose.numberTime == .infinity)
            } else {
                CardFrontMarks(engraving: engraving, time: pose.engraveTime, numberTime: pose.numberTime,
                               width: width, chipGlow: pose.chipGlow)
            }

            // The face darkens as it turns away from the light.
            Color.black.opacity((1 - facing) * 0.38)

            // A fine bright rim where the bevel would catch.
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.55), Color.white.opacity(0.08), Color.white.opacity(0.25)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                lineWidth: max(0.75, width * 0.003)
            )
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
    }
}

private struct CardFrontMarks: View {
    let engraving: NameEngraving?
    let time: Double
    let numberTime: Double
    let width: CGFloat
    let chipGlow: Double

    var body: some View {
        let unit = CardMetrics.unit(width: width)
        let size = CardMetrics.size(width: width)
        let ink = Color.white.opacity(0.94)

        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8 * unit) {
                    Monogram()
                        .frame(width: 24 * unit, height: 24 * unit)
                    Text("apex")
                        .font(.system(size: 24 * unit, weight: .semibold))
                        .tracking(-0.5 * unit)
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 5 * unit) {
                        NumberRow(time: numberTime, unit: unit)
                        if let engraving {
                            NameRow(engraving: engraving, time: time, unit: unit)
                        }
                    }
                    Spacer(minLength: 8 * unit)
                    Image(systemName: "wave.3.right")
                        .font(.system(size: 18 * unit, weight: .medium))
                }
            }
            .foregroundStyle(ink)
            .shadow(color: Color.black.opacity(0.28), radius: 1.5 * unit, x: 0, y: 0.5 * unit)
            .padding(.horizontal, 22 * unit)
            .padding(.vertical, 20 * unit)

            Chip(glow: chipGlow)
                .frame(width: 43 * unit, height: 33.5 * unit)
                .position(x: size.width * CardMetrics.chipCentre.x,
                          y: size.height * CardMetrics.chipCentre.y)
        }
        .frame(width: size.width, height: size.height)
        .animation(.spring(duration: 0.7, bounce: 0.1), value: engraving == nil)
    }
}

/// The printed name. Each letter sits in a cell measured by `NameEngraving`, and has its
/// own opacity while the dust is settling into it.
private struct NameRow: View {
    let engraving: NameEngraving
    let time: Double
    let unit: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(engraving.letters.enumerated()), id: \.offset) { index, letter in
                Text(letter.text)
                    .fixedSize()
                    .frame(width: letter.width + engraving.kern, alignment: .leading)
                    .opacity(engraving.opacity(of: index, at: time))
            }
        }
        .font(Font(engraving.font as CTFont))
        .frame(height: engraving.lineHeight, alignment: .bottom)
        .fixedSize()
        // Laid out at the reference size, then scaled, so it matches the sampled ink exactly.
        .scaleEffect(unit, anchor: .bottomLeading)
        .frame(width: engraving.width * unit, height: engraving.lineHeight * unit, alignment: .bottomLeading)
    }
}

/// The card number. Its first twelve digits are dots until activation, when each dot
/// gives way to its digit as the powder lands on it.
private struct NumberRow: View {
    let time: Double
    let unit: CGFloat

    var body: some View {
        let number = NameEngraving.numberLayout
        HStack(spacing: 0) {
            ForEach(Array(number.letters.enumerated()), id: \.offset) { index, letter in
                let hidden = index < number.animatedCount && letter.text != " "
                let shown = hidden ? number.opacity(of: index, at: time) : 1
                ZStack {
                    if hidden {
                        Circle()
                            .frame(width: 3.2, height: 3.2)
                            .opacity(1 - shown)
                    }
                    Text(letter.text)
                        .fixedSize()
                        .opacity(shown)
                }
                .frame(width: letter.width + number.kern, alignment: .leading)
            }
        }
        .font(Font(number.font as CTFont))
        .frame(height: number.lineHeight, alignment: .bottom)
        .fixedSize()
        .scaleEffect(unit, anchor: .bottomLeading)
        .frame(width: number.width * unit, height: number.lineHeight * unit, alignment: .bottomLeading)
        .accessibilityHidden(true)
    }
}

/// Fine powder, tinted to the finish. One source, one path: every grain leaves the chip,
/// drops to the name line and runs along it to its place.
private struct EngravingDust: View {
    let engraving: NameEngraving
    let time: Double
    let unit: CGFloat
    let tint: Color

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, _ in
            let t = time
            let pale = tint.opacity(0.55)
            context.blendMode = .plusLighter

            for mote in engraving.motes {
                let s = mote.seed
                let travel = NameEngraving.travel - 0.2 + s * 0.2
                let k = min(max((t - mote.depart) / travel, 0), 1)
                guard k > 0 else { continue }
                let arrived = t - mote.depart - travel
                guard arrived < 0.5 else { continue }
                let e = k * k * (3 - 2 * k)

                // Quadratic curve: out of the chip, down to the baseline, then along it.
                let sx = Double(mote.start.x), sy = Double(mote.start.y)
                let tx = Double(mote.target.x), ty = Double(mote.target.y)
                let spread = s - 0.5
                let cx = tx + (sx - tx) * 0.62 + spread * 10
                let cy = ty - spread * 9
                let a = 1 - e
                let mid = sin(k * .pi)
                let x = a * a * sx + 2 * a * e * cx + e * e * tx + 1.2 * mid * sin(t * 3.1 + s * 31)
                let y = a * a * sy + 2 * a * e * cy + e * e * ty + 1.2 * mid * cos(t * 2.7 + s * 17)

                let born = Self.smooth(0, 0.12, k)
                let gone = 1 - Self.smooth(0.05, 0.5, arrived)
                let hot = Self.smooth(-0.08, 0, arrived) * (1 - Self.smooth(0, 0.35, arrived))
                let alpha = born * gone * (0.55 + 0.45 * hot)

                let grain = 0.75 + 0.5 * (s * 7.3).truncatingRemainder(dividingBy: 1)
                let r = CGFloat((0.85 - 0.35 * e) * grain) * unit
                let rect = CGRect(x: CGFloat(x) * unit - r, y: CGFloat(y) * unit - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: rect), with: .color(pale.opacity(alpha)))
                if hot > 0.05 {
                    context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(hot * 0.8)))
                }
            }
        }
    }

    private static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let k = min(max((x - a) / (b - a), 0), 1)
        return k * k * (3 - 2 * k)
    }
}

private struct CardBackMarks: View {
    let width: CGFloat
    /// Like the front, the back keeps the number and code hidden until the card is active.
    let isRevealed: Bool

    var body: some View {
        let unit = CardMetrics.unit(width: width)
        let size = CardMetrics.size(width: width)
        let ink = Color.white.opacity(0.92)

        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Color.black.opacity(0.86))
                .frame(height: 38 * unit)
                .padding(.top, 22 * unit)

            VStack(alignment: .leading, spacing: 12 * unit) {
                Text(isRevealed ? "9000 2468 1357 0042" : "\u{2022}\u{2022}\u{2022}\u{2022} \u{2022}\u{2022}\u{2022}\u{2022} \u{2022}\u{2022}\u{2022}\u{2022} 0042")
                    .font(.system(size: 17 * unit, weight: .medium, design: .monospaced))
                    .tracking(1.0 * unit)

                HStack(spacing: 26 * unit) {
                    labelled("VALID THRU", "12/31", unit: unit)
                    labelled("SECURITY CODE", isRevealed ? "042" : "\u{2022}\u{2022}\u{2022}", unit: unit)
                }

                Spacer(minLength: 0)

                Text("Design prototype. Not a payment card. All details are fictional.")
                    .font(.system(size: 7.5 * unit))
                    .opacity(0.75)
            }
            .foregroundStyle(ink)
            .shadow(color: Color.black.opacity(0.28), radius: 1.5 * unit, x: 0, y: 0.5 * unit)
            .padding(.horizontal, 22 * unit)
            .padding(.top, 20 * unit)
            .padding(.bottom, 16 * unit)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func labelled(_ label: String, _ value: String, unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3 * unit) {
            Text(label)
                .font(.system(size: 6.5 * unit, weight: .semibold))
                .tracking(0.9 * unit)
                .opacity(0.8)
            Text(value)
                .font(.system(size: 13 * unit, weight: .medium, design: .monospaced))
        }
    }
}

/// A ring with a meridian through it.
private struct Monogram: View {
    var body: some View {
        GeometryReader { geo in
            let line = geo.size.width * 0.085
            ZStack {
                Circle().strokeBorder(lineWidth: line)
                Ellipse()
                    .strokeBorder(lineWidth: line)
                    .frame(width: geo.size.width * 0.46)
            }
        }
    }
}

/// The contact pad: brushed silver, lit from within once the card is active.
private struct Chip: View {
    let glow: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let shape = RoundedRectangle(cornerRadius: w * 0.16, style: .continuous)
            let groove = Color.black.opacity(0.32)
            let warm = min(max(glow, 0), 1)

            ZStack {
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.96, green: 0.96, blue: 0.97),
                            Color(red: 0.66, green: 0.68, blue: 0.72),
                            Color(red: 0.90, green: 0.91, blue: 0.93),
                            Color(red: 0.55, green: 0.57, blue: 0.62)
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.34))
                    path.addLine(to: CGPoint(x: w * 0.32, y: h * 0.34))
                    path.move(to: CGPoint(x: 0, y: h * 0.66))
                    path.addLine(to: CGPoint(x: w * 0.32, y: h * 0.66))
                    path.move(to: CGPoint(x: w * 0.68, y: h * 0.34))
                    path.addLine(to: CGPoint(x: w, y: h * 0.34))
                    path.move(to: CGPoint(x: w * 0.68, y: h * 0.66))
                    path.addLine(to: CGPoint(x: w, y: h * 0.66))
                    path.addRoundedRect(
                        in: CGRect(x: w * 0.32, y: h * 0.18, width: w * 0.36, height: h * 0.64),
                        cornerSize: CGSize(width: w * 0.08, height: w * 0.08)
                    )
                }
                .stroke(groove, lineWidth: max(0.5, w * 0.02))

                shape.fill(Color.white.opacity(0.55 * warm))
                shape.strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5)
            }
            .clipShape(shape)
            .shadow(color: Color.white.opacity(0.75 * min(glow, 1.6) / 1.6), radius: w * 0.35 * CGFloat(min(glow, 1.6)))
            .shadow(color: Color.black.opacity(0.25), radius: 1, x: 0, y: 0.5)
        }
    }
}
