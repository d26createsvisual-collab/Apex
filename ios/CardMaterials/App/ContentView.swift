import SwiftUI

/// One dark stage. The card stays on it throughout and moves between steps;
/// only the words and controls beneath it change.
struct ContentView: View {
    @Bindable var model: AppModel
    /// While the keyboard is up, the card and the name field rise together to stay clear of it.
    @State private var keyboardLift: CGFloat = 0

    var body: some View {
        ZStack {
            Backdrop(finish: model.finish, stage: model.stage)

            // The card and the words beneath it sit together in the vertical centre of the screen.
            GeometryReader { geo in
                let width = min(geo.size.width - 48, 360)
                SilkCard(
                    controller: model.controller,
                    finish: model.finish,
                    name: model.stage == .choose || model.stage == .name ? "" : model.printedName,
                    width: width,
                    isInteractive: model.stage == .choose || model.stage == .active
                )
                .position(x: geo.size.width / 2, y: geo.size.height * Self.cardY)
            }
            .ignoresSafeArea()
            .offset(y: -keyboardLift)

            // The card sits at the top; the words (and the name field) come directly beneath
            // it, and the one control sits at the foot. Nothing moves for the keyboard.
            GeometryReader { geo in
                let cardHeight = min(geo.size.width - 48, 360) / CardMetrics.aspect
                let screen = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
                let cardBottom = screen * Self.cardY + cardHeight / 2 - geo.safeAreaInsets.top
                let gap: CGFloat = model.stage == .engrave ? 50 : 30
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: max(cardBottom + gap, 0))
                    head
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity)
                        .offset(y: -keyboardLift)
                    Spacer(minLength: 0)
                    foot
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)
                }
            }
            .ignoresSafeArea(.keyboard)

            BackBar(model: model)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.spring(duration: 0.5, bounce: 0.1)) { keyboardLift = 170 }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.spring(duration: 0.5, bounce: 0.1)) { keyboardLift = 0 }
        }
    }

    /// Vertical centre of the card, as a fraction of the full screen height.
    private static let cardY: CGFloat = 0.42

    @ViewBuilder
    private var head: some View {
        switch model.stage {
        case .choose:
            StageHead(title: "Choose your material.", detail: "Drag the card to see how it catches the light.")
                .transition(Self.panelTransition)
        case .name:
            NameHead(model: model).transition(Self.panelTransition)
        case .engrave:
            StageHead(title: "Made for " + model.firstName + ".", detail: nil)
                .transition(Self.panelTransition)
        case .activate:
            StageHead(title: "Activate your card.", detail: "Swipe across to switch it on.")
                .transition(Self.panelTransition)
        case .active:
            StageHead(title: "Your card is active.", detail: model.activeMessage)
                .transition(Self.panelTransition)
        }
    }

    @ViewBuilder
    private var foot: some View {
        switch model.stage {
        case .choose:
            ChooseFoot(model: model).transition(Self.panelTransition)
        case .name:
            NameFoot(model: model).transition(Self.panelTransition)
        case .engrave:
            EmptyView()
        case .activate:
            ActivateFoot(model: model).transition(Self.panelTransition)
        case .active:
            ActiveFoot(model: model).transition(Self.panelTransition)
        }
    }

    private static let panelTransition: AnyTransition = .asymmetric(
        insertion: .opacity.combined(with: .offset(y: 18)),
        removal: .opacity
    )
}

// MARK: - Chrome

/// A back chevron on the steps that have somewhere to go back to.
private struct BackBar: View {
    let model: AppModel

    var body: some View {
        HStack {
            if model.stage == .name || model.stage == .activate {
                Button {
                    Haptics.tap()
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    model.go(to: model.stage == .name ? .choose : .name)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel("Back")
                .transition(.opacity)
            }
            Spacer()
        }
        .frame(height: 44)
        .padding(.horizontal, 12)
    }
}

/// Near-black, with the chosen finish glowing softly behind the card.
private struct Backdrop: View {
    let finish: CardFinish
    let stage: AppModel.Stage

    var body: some View {
        ZStack {
            Color(red: 0.027, green: 0.027, blue: 0.035)

            GeometryReader { geo in
                let side = max(geo.size.width, geo.size.height)
                RadialGradient(
                    colors: [finish.glow.opacity(finish.glowStrength * (stage == .active ? 1.5 : 1)), .clear],
                    center: UnitPoint(x: 0.5, y: 0.42),
                    startRadius: 0,
                    endRadius: side * 0.55
                )
                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.55)],
                    startPoint: .center, endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
    }
}

#Preview {
    ContentView(model: AppModel())
        .preferredColorScheme(.dark)
}
