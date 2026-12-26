import SwiftUI
import Testing

/// The images of `Resources/Images.xcassets`: Apple's side reads the catalog itself. The app of `Tests/App` has the same one, turned into Android resources by the real build.
@MainActor @Suite struct ImageTests {
    #if os(Android)
    private static let bundle = AppBundle.main
    /// Without Kotlin: what it finds in the resources of an app.
    private static let sizes: [String: CGSize] = [
        "flag": CGSize(width: 40, height: 20), "mark": CGSize(width: 20, height: 20), "Shapes/dot": CGSize(width: 10, height: 10), "My Big-Photo 2": CGSize(width: 48, height: 32),
    ]
    private static let addImages: Void = {
        // The tests of the engine, in the same process, have theirs.
        let others = Platform.shared.findImage
        Platform.shared.findImage = { name, isDark in sizes[name].map { .init(id: 1, width: $0.width, height: $0.height, isTemplate: name == "mark") } ?? others(name, isDark) }
    }()
    init() { _ = Self.addImages }
    #else
    private static let bundle = Bundle.module
    #endif

    private func image(_ name: String) -> Image { Image(name, bundle: Self.bundle) }
    /// Where an image is, alone in the middle of a page of 300 by 400.
    private func place(_ image: some View) -> CGRect? { Stage { image.named("image") }["image"] }

    @Test(arguments: [("flag", 40, 20), ("mark", 20, 20), ("Shapes/dot", 10, 10), ("My Big-Photo 2", 48, 32), ("nothing", 0, 0), ("dot", 0, 0), ("Flag", 0, 0), ("", 0, 0)])
    func itsOwnSize(_ name: String, _ width: CGFloat, _ height: CGFloat) {
        #expect(place(image(name)) == CGRect(x: 150 - width / 2, y: 200 - height / 2, width: width, height: height))
    }
    #if !os(Android)
    /// Apple turns a photo as its Exif says. Android does not: this is why the build leaves it out, with a warning.
    @Test func turnedPhoto() { #expect(place(image("turned"))?.size == CGSize(width: 20, height: 40)) }
    #endif
    @Test func everyWayToWriteIt() {
        let expected = CGRect(x: 130, y: 190, width: 40, height: 20)
        #expect(place(Image(.flag)) == expected && place(Image(ImageResource(name: "flag", bundle: Self.bundle))) == expected)
        #expect(place(Image(decorative: "flag", bundle: Self.bundle)) == expected)
        #expect(place(Image("flag", bundle: Self.bundle, label: Text(verbatim: "A flag"))) == expected)
        #expect(place(image("flag").renderingMode(.template)) == expected && place(image("flag").renderingMode(.original)) == expected && place(image("flag").renderingMode(nil)) == expected)
        // Without `bundle`, it is looked for in the app: here, only that it is accepted.
        _ = (Image("flag"), Image(decorative: "flag"), Image("flag", label: Text(verbatim: "A flag")))
    }
    @Test func aFrameDoesNotResizeIt() {
        let stage = Stage { image("flag").named("image").frame(width: 10, height: 10).named("frame") }
        expect(stage, "image", 130, 190, 40, 20)
        expect(stage, "frame", 145, 195, 10, 10)
        expect(Stage { image("flag").scaledToFit().named("image") }, "image", 130, 190, 40, 20)
    }
    @Test func resizable() {
        expect(Stage { image("flag").resizable().named("image") }, "image", 0, 0, 300, 400)
        expect(Stage { image("flag").resizable().fixedSize().named("image") }, "image", 130, 190, 40, 20)
        expect(Stage { image("flag").resizable().frame(width: 70, height: 90).named("image") }, "image", 115, 155, 70, 90)
        expect(Stage { image("flag").resizable().scaledToFit().named("image") }, "image", 0, 125, 300, 150)
        expect(Stage { image("flag").resizable().aspectRatio(contentMode: .fit).named("image").frame(width: 100, height: 100) }, "image", 100, 175, 100, 50)
        expect(Stage { image("nothing").resizable().named("image") }, "image", 0, 0, 300, 400)
        expect(Stage { image("nothing").resizable().scaledToFit().named("image") }, "image", 0, 50, 300, 300)
    }
    @Test func filling() {
        let stage = Stage { Color.gray.frame(width: 100, height: 100).overlay { image("flag").resizable().scaledToFill().named("image") }.clipped().named("frame") }
        expect(stage, "image", 50, 150, 200, 100)
        expect(stage, "frame", 100, 150, 100, 100)
    }
    /// It stands on the line of the text next to it.
    @Test func baseline() {
        let stage = Stage { HStack(alignment: .firstTextBaseline, spacing: 0) { image("flag").named("image"); Block("block", 10, 50) } }
        expect(stage, "image", 125, 205, 40, 20)
        expect(stage, "block", 165, 175, 10, 50)
        expect(Stage { HStack(alignment: .lastTextBaseline, spacing: 0) { image("flag").named("image"); Block("block", 10, 50) } }, "image", 125, 205, 40, 20)
        expect(Stage { HStack(spacing: 0) { image("flag").named("image"); Block("block", 10, 50) } }, "image", 125, 190, 40, 20)
    }
    @Test func inALabel() {
        let stage = Stage { Label { Block("title", 10, 10) } icon: { image("flag").named("icon") } }
        #expect(stage["icon"]?.size == CGSize(width: 40, height: 20) && stage["icon"].map { $0.maxX < stage["title"]!.minX } == true)
        // Each type of title, with a name and with a typed one. The images are looked for in the app: only the title has a size here.
        func isShown(_ view: some View) -> Bool { (place(view)?.width ?? 0) > 10 }
        let title = "A title"
        #expect(isShown(Label("A title", image: "flag")) && isShown(Label(title, image: "flag")) && isShown(Label(LocalizedStringResource("A title"), image: "flag")))
        #expect(isShown(Label("A title", image: .flag)) && isShown(Label(title, image: .flag)) && isShown(Label(LocalizedStringResource("A title"), image: .flag)))
        #expect(isShown(Button("A title", image: .flag) {}) && isShown(Button(title, image: .flag) {}) && isShown(Button(LocalizedStringResource("A title"), image: .flag) {}))
        #expect(isShown(Button("A title", image: .flag, role: .destructive) {}) && isShown(Button(title, image: .flag, role: .cancel) {}) && isShown(Button(LocalizedStringResource("A title"), image: .flag, role: .cancel) {}))
    }
    /// Another image takes its place, with its own size.
    @Test func changing() async {
        let choice = ImageChoice(), stage = Stage { ChosenImage(choice: choice, image: image) }
        expect(stage, "image", 130, 190, 40, 20)
        choice.name = "Shapes/dot"
        await stage.settle()
        expect(stage, "image", 145, 195, 10, 10)
    }
    @Test func sameContent() {
        #expect(image("flag") == image("flag") && image("flag") != image("mark") && image("flag") != image("flag").resizable())
        #expect(ImageResource(name: "a", bundle: Self.bundle) == ImageResource(name: "a", bundle: Self.bundle) && ImageResource(name: "a", bundle: Self.bundle) != ImageResource(name: "b", bundle: Self.bundle))
    }
}
@MainActor @Observable private final class ImageChoice { var name = "flag" }
private struct ChosenImage: View { let choice: ImageChoice, image: (String) -> Image; var body: some View { image(choice.name).named("image") } }
#if os(Android)
/// The build of an app writes them, from its catalogs.
extension ImageResource { fileprivate static let flag = ImageResource(name: "flag", bundle: .main) }
#endif
