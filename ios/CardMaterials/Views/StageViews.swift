import SwiftUI

/// The words beneath the card.
struct StageHead: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.system(size: 34, weight: .regular, design: .serif))
                .tracking(-0.4)
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .frame(maxWidth: 300)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 1. Choose

struct ChooseFoot: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 5) {
                Text(model.finish.name)
                    .font(.system(size: 26, design: .serif).italic())
                    .foregroundStyle(Color.white)
                Text(model.finish.blurb)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .frame(maxWidth: 300)
            }
            .id(model.finish)
            .transition(.opacity)

            FinishPicker(selection: model.finish) { finish in
                model.select(finish)
            }
            .padding(.top, 12)

            PrimaryButton(title: "Continue with " + model.finish.name) {
                model.go(to: .name)
            }
            .padding(.top, 16)
        }
    }
}

// MARK: - 2. Name

/// The field sits just beneath the card; both rise together when the keyboard appears.
/// Nothing is printed on the card while typing; that happens after Continue.
struct NameHead: View {
    @Bindable var model: AppModel
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 14) {
            StageHead(title: "Add your name.", detail: "We\u{2019}ll print it on the front of your " + model.finish.name + " card.")

            HStack(spacing: 8) {
                TextField(
                    "",
                    text: $model.name,
                    prompt: Text("Full name").foregroundStyle(Color.white.opacity(0.3))
                )
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.white)
                .tint(model.finish.glow)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isFocused)
                .onSubmit(confirm)

                Button(action: confirm) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 36, height: 36)
                        .background(Color.white, in: Circle())
                }
                .buttonStyle(PressScaleStyle())
                .disabled(!model.canContinue)
                .accessibilityLabel("Print my name")
            }
            .padding(.leading, 20)
            .padding(.trailing, 8)
            .frame(height: 56)
            .background(Color.white.opacity(0.07), in: Capsule())
            .overlay(
                Capsule().strokeBorder(Color.white.opacity(isFocused ? 0.35 : 0.12), lineWidth: 1)
            )
            .onChange(of: model.name) { _, newValue in
                if newValue.count > AppModel.nameLimit {
                    model.name = String(newValue.prefix(AppModel.nameLimit))
                }
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                isFocused = true
            }
        }
    }

    private func confirm() {
        guard model.canContinue else { return }
        isFocused = false
        Haptics.tap()
        model.confirmName()
    }
}

struct NameFoot: View {
    let model: AppModel

    var body: some View {
        PrimaryButton(title: "Print my name") {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            model.confirmName()
        }
        .disabled(!model.canContinue)
    }
}

// MARK: - 3. Activate

struct ActivateFoot: View {
    let model: AppModel

    var body: some View {
        SwipeTrack(controller: model.controller, tint: model.finish.glow)
    }
}

// MARK: - 4. Active

struct ActiveFoot: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            Text("Design prototype. This button restarts the demo.")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.38))
                .multilineTextAlignment(.center)
            PrimaryButton(title: "Add to wallet") {
                model.restart()
            }
        }
    }
}
