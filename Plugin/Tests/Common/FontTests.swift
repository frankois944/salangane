// On Android, texts are measured by Kotlin: the same samples are in the app of `Tests/App`.
#if !os(Android)
import CoreText
import SwiftUI
import Testing

@MainActor @Suite struct FontTests {
    init() {
        // An app names its fonts in its `Info.plist`; a test has none. The simulator can open the files of the Mac.
        let here = URL(filePath: #filePath).deletingLastPathComponent()
        for file in ["Resources/SalanganeTest-Regular.ttf", "Resources/SalanganeTest-Bold.ttf", "Resources/SalanganeTest-Italic.ttf", "../../../Example/Sources/Common/DancingScript.ttf"] {
            CTFontManagerRegisterFontsForURL(here.appending(path: file).standardizedFileURL as CFURL, .process, nil)
        }
    }

    @Test func eachSample() {
        for sample in FontSamples.all {
            let width = Stage { sample.style(Text(verbatim: FontSamples.text)).font(sample.font).fixedSize().named("text") }["text"]?.width ?? 0
            #expect(abs(width - sample.width) < 0.5, "\(sample.name): \(width)")
        }
    }
}
#endif
