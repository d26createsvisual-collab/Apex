import UIKit
import CoreText

/// The cardholder name as the card prints it: where each letter sits, and (for the
/// engraving moment) a stream of fine grains that leave the chip and each know which bit
/// of ink they will become.
///
/// Everything is measured for a card 320 points wide; the card scales it from there.
/// Letters are placed by hand from CoreText metrics so the motes, which are sampled
/// from a CoreText rendering, land exactly on the letters SwiftUI then draws.
final class NameEngraving {
    struct Letter {
        let text: String
        let x: CGFloat
        let width: CGFloat
    }

    struct Mote {
        let start: CGPoint     // card space, y down; a point on the chip
        let target: CGPoint
        let depart: Double
        let seed: Double
    }

    // Reference card and where the name's line box sits on it.
    static let cardWidth: CGFloat = 320
    static let cardHeight: CGFloat = 320 / (85.6 / 53.98)
    static let inset = CGPoint(x: 22, y: 20)

    static let font = UIFont.systemFont(ofSize: 12, weight: .medium)
    static let kern: CGFloat = 1.6

    /// Seconds the chip warms up before the first grain leaves it.
    static let lead = 0.45
    /// Longest flight of a single grain.
    static let travel = 1.05
    /// The chip, where every grain starts (reference card space).
    static let chip = CGRect(x: cardWidth * 0.80 - 21.5, y: cardHeight * 0.50 - 16.75, width: 43, height: 33.5)

    let name: String
    let font: UIFont
    let kern: CGFloat
    /// Distance from the bottom edge of the card to the bottom of this line of text.
    let bottomInset: CGFloat
    /// How many leading characters are made from powder; the rest are simply printed.
    let animatedCount: Int
    let letters: [Letter]
    let motes: [Mote]
    let width: CGFloat
    let lineHeight: CGFloat
    let stagger: Double
    let total: Double

    /// Top-left of the name's line box on the reference card.
    var origin: CGPoint {
        CGPoint(x: Self.inset.x, y: Self.cardHeight - bottomInset - lineHeight)
    }

    /// The cardholder name, on the bottom line of the card.
    convenience init(name: String, withMotes: Bool) {
        self.init(text: name, font: Self.font, kern: Self.kern, bottomInset: Self.inset.y,
                  stagger: nil, animatedCount: nil, withMotes: withMotes)
    }

    /// The card number, on the line above the name. Its first twelve digits start as dots.
    static func cardNumber(withMotes: Bool) -> NameEngraving {
        NameEngraving(
            text: "9000 2468 1357 0042",
            font: UIFont.monospacedSystemFont(ofSize: 14, weight: .medium),
            kern: 1.2,
            bottomInset: inset.y + ceil(font.lineHeight) + 5,
            stagger: 0.07,
            animatedCount: 14,
            withMotes: withMotes
        )
    }

    /// Layout only, for drawing the number when nothing is animating.
    static let numberLayout = cardNumber(withMotes: false)

    init(text name: String, font: UIFont, kern: CGFloat, bottomInset: CGFloat,
         stagger fixedStagger: Double?, animatedCount limit: Int?, withMotes: Bool) {
        self.name = name
        self.font = font
        self.kern = kern
        self.bottomInset = bottomInset
        let lineHeight = ceil(font.lineHeight)
        self.lineHeight = lineHeight

        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
        ]

        var letters: [Letter] = []
        var lines: [CTLine] = []
        var x: CGFloat = 0
        for character in name {
            let text = String(character)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            letters.append(Letter(text: text, x: x, width: width))
            lines.append(line)
            x += width + kern
        }
        self.letters = letters
        self.width = max(x - kern, 1)

        let count = min(limit ?? letters.count, letters.count)
        self.animatedCount = count
        let stagger = fixedStagger ?? min(0.24, max(0.08, 2.2 / Double(max(count, 1))))
        self.stagger = stagger
        self.total = Self.lead + Double(max(count - 1, 0)) * stagger + Self.travel + 1.0

        self.motes = withMotes
            ? Self.makeMotes(letters: Array(letters.prefix(count)), lines: lines, font: font,
                             boxTop: Self.cardHeight - bottomInset - lineHeight, lineHeight: lineHeight, stagger: stagger)
            : []
    }

    /// When the last grain has left the chip.
    var lastDeparture: Double {
        Self.lead + Double(animatedCount) * stagger
    }

    /// When letter `index` has fully arrived.
    func arrival(of index: Int) -> Double {
        Self.lead + Double(index) * stagger + Self.travel
    }

    /// Ink opacity of letter `index` at `time` seconds into the engraving.
    func opacity(of index: Int, at time: Double) -> Double {
        let a = arrival(of: index)
        let k = min(max((time - (a - 0.25)) / 0.70, 0), 1)
        return k * k * (3 - 2 * k)
    }

    // MARK: Sampling

    /// Render the letters into a small grey bitmap and pick points that fall on ink.
    private static func makeMotes(letters: [Letter], lines: [CTLine], font: UIFont, boxTop: CGFloat,
                                  lineHeight: CGFloat, stagger: Double) -> [Mote] {
        guard let last = letters.last else { return [] }
        let scale: CGFloat = 3
        let pixelWidth = Int(ceil((last.x + last.width + 2) * scale))
        let pixelHeight = Int(ceil(lineHeight * scale))
        guard pixelWidth > 0, pixelHeight > 0,
              let context = CGContext(
                data: nil, width: pixelWidth, height: pixelHeight,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
              )
        else { return [] }

        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.setFillColor(gray: 1, alpha: 1)
        context.scaleBy(x: scale, y: scale)
        // Core Graphics has y up: the baseline sits one descender above the bottom of the box.
        let baseline = -font.descender
        for (letter, line) in zip(letters, lines) {
            context.textPosition = CGPoint(x: letter.x, y: baseline)
            CTLineDraw(line, context)
        }

        guard let data = context.data else { return [] }
        let rowBytes = context.bytesPerRow
        let pixels = data.bindMemory(to: UInt8.self, capacity: rowBytes * pixelHeight)

        var motes: [Mote] = []
        for (index, letter) in letters.enumerated() {
            let from = max(0, Int(floor(letter.x * scale)))
            let to = min(pixelWidth, Int(ceil((letter.x + letter.width) * scale)))
            var ink: [CGPoint] = []
            if from < to {
                for row in 0..<pixelHeight {       // the first row in memory is the top of the image
                    for column in from..<to where pixels[row * rowBytes + column] > 120 {
                        ink.append(CGPoint(x: CGFloat(column) / scale, y: CGFloat(row) / scale))
                    }
                }
            }
            guard !ink.isEmpty else { continue }
            for _ in 0..<min(200, ink.count * 2) {
                let spot = ink[Int.random(in: 0..<ink.count)]
                motes.append(Mote(
                    start: CGPoint(
                        x: chip.midX + CGFloat.random(in: -0.35...0.35) * chip.width,
                        y: chip.midY + CGFloat.random(in: -0.35...0.35) * chip.height
                    ),
                    target: CGPoint(x: inset.x + spot.x, y: boxTop + spot.y),
                    depart: lead + Double(index) * stagger + Double.random(in: 0...(stagger * 1.1)),
                    seed: Double.random(in: 0...1)
                ))
            }
        }
        return motes
    }
}
