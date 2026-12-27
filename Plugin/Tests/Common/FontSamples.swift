import SwiftUI

/// Fonts of an app, and how wide they write "Hamburgefons 123" at 20 points. The common tests check it against Apple's SwiftUI; the app of `Tests/App`, which receives a copy of this file, measures the same ones on Android.
///
/// "Salangane Test" has three files: regular, bold and italic. "Dancing Script", from the example, is a single file whose weight varies from 400 to 700.
@MainActor enum FontSamples {
    static let text = "Hamburgefons 123"
    static let all: [(name: String, font: Font, width: CGFloat, style: (Text) -> Text)] = [
        ("full name", .custom("Salangane Test Regular", fixedSize: 20), 158.7, { $0 }),
        ("PostScript name", .custom("SalanganeTest-Regular", fixedSize: 20), 158.7, { $0 }),
        ("family", .custom("Salangane Test", fixedSize: 20), 158.7, { $0 }),
        ("small letters", .custom("salanganetest-regular", fixedSize: 20), 158.7, { $0 }),
        ("bold by its name", .custom("SalanganeTest-Bold", fixedSize: 20), 167.0, { $0 }),
        ("bold by its full name", .custom("Salangane Test Bold", fixedSize: 20), 167.0, { $0 }),
        ("italic by its name", .custom("SalanganeTest-Italic", fixedSize: 20), 154.7, { $0 }),
        ("bold", .custom("Salangane Test", fixedSize: 20).bold(), 167.0, { $0 }),
        ("italic", .custom("Salangane Test", fixedSize: 20).italic(), 154.7, { $0 }),
        ("light", .custom("Salangane Test", fixedSize: 20).weight(.light), 158.7, { $0 }),
        ("medium", .custom("Salangane Test", fixedSize: 20).weight(.medium), 167.0, { $0 }),
        ("black", .custom("Salangane Test", fixedSize: 20).weight(.black), 167.0, { $0 }),
        ("bold and italic", .custom("Salangane Test", fixedSize: 20).bold().italic(), 167.0, { $0 }),
        ("back to regular", .custom("SalanganeTest-Bold", fixedSize: 20).weight(.regular), 158.7, { $0 }),
        ("italic made bold", .custom("SalanganeTest-Italic", fixedSize: 20).bold(), 154.7, { $0 }),
        ("bold made italic", .custom("SalanganeTest-Bold", fixedSize: 20).italic(), 167.0, { $0 }),
        ("italic and bold", .custom("Salangane Test", fixedSize: 20).italic().bold(), 154.7, { $0 }),
        ("italic and black", .custom("Salangane Test", fixedSize: 20).italic().weight(.black), 167.0, { $0 }),
        ("italic made black", .custom("SalanganeTest-Italic", fixedSize: 20).weight(.black), 167.0, { $0 }),
        ("italic made light", .custom("SalanganeTest-Italic", fixedSize: 20).weight(.light), 154.7, { $0 }),
        ("bold made light", .custom("SalanganeTest-Bold", fixedSize: 20).weight(.light), 158.7, { $0 }),
        ("bold made regular and italic", .custom("SalanganeTest-Bold", fixedSize: 20).weight(.regular).italic(), 154.7, { $0 }),
        ("bold text", .custom("Salangane Test", fixedSize: 20), 167.0, { $0.bold() }),
        ("heavy text", .custom("Salangane Test", fixedSize: 20), 167.0, { $0.fontWeight(.heavy) }),
        ("italic text", .custom("Salangane Test", fixedSize: 20), 154.7, { $0.italic() }),
        ("bold and italic text", .custom("Salangane Test", fixedSize: 20), 154.7, { $0.bold().italic() }),
        ("italic and bold text", .custom("Salangane Test", fixedSize: 20), 167.0, { $0.italic().bold() }),
        ("bold text in the italic font", .custom("SalanganeTest-Italic", fixedSize: 20), 154.7, { $0.bold() }),
        ("heavy text in the italic font", .custom("SalanganeTest-Italic", fixedSize: 20), 167.0, { $0.fontWeight(.heavy) }),
        ("weight bold in the italic font", .custom("SalanganeTest-Italic", fixedSize: 20), 167.0, { $0.fontWeight(.bold) }),
        ("italic text in the bold font", .custom("SalanganeTest-Bold", fixedSize: 20), 167.0, { $0.italic() }),
        ("heavy and italic text", .custom("Salangane Test", fixedSize: 20), 167.0, { $0.fontWeight(.heavy).italic() }),
        ("varying", .custom("Dancing Script", fixedSize: 20), 135.3, { $0 }),
        ("varying, medium", .custom("Dancing Script", fixedSize: 20).weight(.medium), 137.0, { $0 }),
        ("varying, semibold", .custom("Dancing Script", fixedSize: 20).weight(.semibold), 138.7, { $0 }),
        ("varying, bold", .custom("Dancing Script", fixedSize: 20).bold(), 140.7, { $0 }),
        ("varying, black", .custom("Dancing Script", fixedSize: 20).weight(.black), 140.7, { $0 }),
        ("varying, light", .custom("Dancing Script", fixedSize: 20).weight(.light), 135.3, { $0 }),
        ("varying, italic", .custom("Dancing Script", fixedSize: 20).italic(), 135.3, { $0 }),
        ("varying, by the name of its bold", .custom("DancingScript-Bold", fixedSize: 20), 140.7, { $0 }),
    ]
}

/// Texts of several lines, and the place Apple gives them, to the third of a point: their size, then the baselines of the first and last line. Checked and measured like `FontSamples`.
@MainActor enum LineSamples {
    /// `width`: none where it depends on the letters of the device. `space`: what the text receives, or as much as it wants.
    typealias Sample = (name: String, text: Text, space: CGSize?, width: CGFloat?, height: CGFloat, first: CGFloat, last: CGFloat)
    private static func own(_ size: CGFloat) -> Font { .custom("SalanganeTest-Regular", fixedSize: size) }
    private static func phrase(_ font: Font) -> Text { Text(verbatim: "one two three four five six").font(font) }
    private static func two(_ font: Font) -> Text { Text(verbatim: "Ag\nAg").font(font) }
    static let all: [Sample] = [
        ("one line", Text(verbatim: "Ag").font(own(17)), nil, 18, 65 / 3, 50 / 3, 50 / 3),
        ("two lines", two(own(17)), nil, 18, 43, 50 / 3, 115 / 3),
        ("two large lines", two(own(34)), nil, 107 / 3, 257 / 3, 100 / 3, 229 / 3),
        ("a phrase", phrase(own(20)), nil, 215, 76 / 3, 59 / 3, 59 / 3),
        // The space where a line is cut counts, if there is room for it.
        ("a phrase in 130", phrase(own(20)), CGSize(width: 130, height: 300), 361 / 3, 151 / 3, 59 / 3, 45),
        ("a phrase in 120", phrase(own(20)), CGSize(width: 120, height: 300), 120, 151 / 3, 59 / 3, 45),
        ("a phrase in 90", phrase(own(20)), CGSize(width: 90, height: 300), 87, 227 / 3, 59 / 3, 70),
        ("a phrase in 75", phrase(own(20)), CGSize(width: 75, height: 300), 218 / 3, 302 / 3, 59 / 3, 286 / 3),
        ("six lines", Text(verbatim: "H\nH\nH\nH\nH\nH").font(own(13)), nil, 26 / 3, 295 / 3, 38 / 3, 284 / 3),
        ("a space at the end", Text(verbatim: "one two ").font(own(20)), nil, 215 / 3, 76 / 3, 59 / 3, 59 / 3),
        ("an empty line at the end", Text(verbatim: "a\n").font(own(20)), nil, 31 / 3, 151 / 3, 59 / 3, 45),
        ("an empty line inside", Text(verbatim: "a\n\nb").font(own(20)), nil, 34 / 3, 227 / 3, 59 / 3, 70),
        ("nothing", Text(verbatim: "").font(own(20)), nil, 0, 14, 11, 11),
        // As many lines as the height allows.
        ("one line of four", phrase(own(20)), CGSize(width: 75, height: 50), nil, 76 / 3, 59 / 3, 59 / 3),
        ("two lines of four", phrase(own(20)), CGSize(width: 75, height: 50.3), nil, 151 / 3, 59 / 3, 45),
        ("two lines of three", Text(verbatim: "Ag\nAg\nAg").font(.body), CGSize(width: 75, height: 63), nil, 127 / 3, 49 / 3, 115 / 3),
        ("less than a line", phrase(own(20)), CGSize(width: 75, height: 10), nil, 76 / 3, 59 / 3, 59 / 3),
        // The styles have their own distance between two lines, whatever the font of the device.
        ("largeTitle", two(.largeTitle), nil, nil, 245 / 3, 97 / 3, 220 / 3), ("title", two(.title), nil, nil, 203 / 3, 80 / 3, 182 / 3),
        ("title2", two(.title2), nil, nil, 163 / 3, 21, 49), ("title3", two(.title3), nil, nil, 49, 19, 44),
        ("headline", two(.headline), nil, nil, 127 / 3, 49 / 3, 115 / 3), ("body", two(.body), nil, nil, 127 / 3, 49 / 3, 115 / 3),
        ("callout", two(.callout), nil, nil, 121 / 3, 46 / 3, 109 / 3), ("subheadline", two(.subheadline), nil, nil, 38, 43 / 3, 103 / 3),
        ("footnote", two(.footnote), nil, nil, 101 / 3, 37 / 3, 91 / 3), ("caption", two(.caption), nil, nil, 91 / 3, 34 / 3, 82 / 3),
        ("caption2", two(.caption2), nil, nil, 79 / 3, 31 / 3, 70 / 3),
        ("bold body", two(.body.bold()), nil, nil, 127 / 3, 49 / 3, 115 / 3), ("serif title2", two(.system(.title2, design: .serif)), nil, nil, 163 / 3, 21, 49),
        ("a chosen size", two(.system(size: 20)), nil, nil, 48, 19, 43),
        // A line is as high as its largest letters.
        ("two sizes", Text(verbatim: "a").font(.body) + Text(verbatim: "b").font(.title) + Text(verbatim: "\nc").font(.body), nil, nil, 163 / 3, 80 / 3, 151 / 3),
        ("two fonts", Text(verbatim: "a").font(.system(size: 20)) + Text(verbatim: "b").font(own(20)), nil, nil, 76 / 3, 59 / 3, 59 / 3),
    ]
    /// One of them, which says where it is.
    struct Row: View {
        let sample: Sample, found: (_ width: CGFloat, _ height: CGFloat, _ first: CGFloat, _ last: CGFloat) -> Void
        var body: some View {
            HStack(alignment: .top, spacing: 0) {
                Group { if sample.space == nil { sample.text.fixedSize() } else { sample.text } }
                    .alignmentGuide(.top) { d in found(d.width, d.height, d[.firstTextBaseline], d[.lastTextBaseline]); return d[.top] }
            }
            .frame(width: sample.space?.width, height: sample.space?.height, alignment: .top)
        }
    }
}
