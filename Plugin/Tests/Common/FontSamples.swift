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
