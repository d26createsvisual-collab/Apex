import SwiftUI

/// The main call to action: a white pill on the dark stage.
struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.tap()
            action()
        }) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Color.white, in: Capsule())
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// A quiet text button for Back and Start over.
struct QuietButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.tap()
            action()
        }) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.72))
                .frame(height: 56)
                .padding(.horizontal, 22)
                .background(Color.white.opacity(0.08), in: Capsule())
        }
        .buttonStyle(PressScaleStyle())
    }
}

struct PressScaleStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.35)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// Three round swatches; the chosen one wears a ring.
struct FinishPicker: View {
    let selection: CardFinish
    let onSelect: (CardFinish) -> Void

    var body: some View {
        HStack(spacing: 18) {
            ForEach(CardFinish.allCases) { finish in
                let isSelected = finish == selection
                Button {
                    onSelect(finish)
                } label: {
                    Circle()
                        .fill(LinearGradient(colors: finish.swatch, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 30, height: 30)
                        .padding(6)
                        .overlay(
                            Circle().strokeBorder(Color.white.opacity(isSelected ? 0.9 : 0), lineWidth: 1.5)
                        )
                        .scaleEffect(isSelected ? 1 : 0.88)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .animation(.spring(duration: 0.35, bounce: 0.3), value: isSelected)
                .accessibilityLabel(finish.name)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
    }
}

/// Swipe to activate. The thumb's position is the card's charge: drag it across and the
/// light crosses the card with it. Let go early and both spring back.
struct SwipeTrack: View {
    let controller: SilkCardController
    let tint: Color

    @State private var isDragging = false
    @State private var startCharge: Double = 0

    private let height: CGFloat = 56
    private let thumb: CGFloat = 48

    var body: some View {
        GeometryReader { geo in
            let travel = max(geo.size.width - height, 1)

            TimelineView(.animation) { _ in
                let charge = controller.charge
                let x = travel * CGFloat(charge)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.07))
                    Capsule()
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.04), Color.white.opacity(0.22)],
                            startPoint: .leading, endPoint: .trailing
                        ))
                        .frame(width: height + x)
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)

                    Text("Swipe to activate")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .opacity(max(0, 1 - charge * 2.2))
                        .frame(maxWidth: .infinity)

                    Circle()
                        .fill(Color.white)
                        .frame(width: thumb, height: thumb)
                        .overlay(
                            Image(systemName: "arrow.right")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Color.black)
                        )
                        .shadow(color: tint.opacity(0.9 * charge), radius: 14 * CGFloat(charge))
                        .scaleEffect(isDragging ? 0.94 : 1)
                        .offset(x: (height - thumb) / 2 + x)
                }
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isDragging {
                            isDragging = true
                            startCharge = controller.charge
                            Haptics.tap()
                        }
                        let moved = Double(value.translation.width / travel)
                        controller.swipeProgress = min(max(startCharge + moved, 0), 1)
                    }
                    .onEnded { _ in
                        isDragging = false
                        controller.swipeProgress = nil
                    }
            )
        }
        .frame(height: height)
        .animation(.spring(duration: 0.3), value: isDragging)
        .onDisappear {
            controller.swipeProgress = nil
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Swipe to activate")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            // VoiceOver can't drag the thumb; a double tap carries it across.
            controller.finishesItself = true
        }
    }
}
