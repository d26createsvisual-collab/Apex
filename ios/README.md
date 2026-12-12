# Card Materials (SwiftUI)

A native SwiftUI build of the card activation concept: choose a material, put your name on it,
swipe to activate.

- **Finishes:** Graphite, Ember, Jade. One Metal shader (`Shaders/Silk.metal`) draws all three.
- **Card:** two shaded faces and a core, placed in 3D with a shared perspective transform.
  Drag to turn, tap to flip, fling to spin. It rests still until touched and leans with the device on real hardware.
- **Activation:** the card number sits as dots until the swipe completes, then the same powder
  turns each dot into its digit.
- **Flow:** Choose your material → Make it yours → the name forms on the card from dust, letter
  by letter → Swipe to activate → Your card is active.
- **Layout:** the card stays at the exact centre of the screen; words sit above it, controls below.

## Run it

1. Open `CardMaterials.xcodeproj` in Xcode 16 or later.
2. Pick an iPhone simulator on iOS 17 or later (or your own phone, after choosing a team under
   Signing & Capabilities).
3. Press Run.

Haptics and device tilt only happen on a real phone.

## Layout

| Path | What it holds |
| --- | --- |
| `App/` | App entry, `AppModel` (the flow), `ContentView` (stage, card placement) |
| `Models/CardFinish.swift` | The three finishes: names, copy, colours |
| `Shaders/Silk.metal` | The surface shader, finish wash, activation light |
| `Services/SilkCardController.swift` | Per-frame physics, charge, engraving and activation timelines |
| `Services/NameEngraving.swift` | Letter positions and the particles that become the name |
| `Components/SilkCard.swift` | The 3D card and its printed marks |
| `Components/Controls.swift` | Buttons, finish picker, swipe track |
| `Views/StageViews.swift` | The four steps |

## Notes

- No third-party packages. No network. The name you type is drawn on the card and nowhere else.
- Every number on the card is fictional.
- Tuning lives at the top of `SilkCardController` (spring, swipe feel) and in the palettes at the
  top of `Silk.metal`.
