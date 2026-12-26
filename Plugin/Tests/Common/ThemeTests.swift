import SwiftUI
import Testing

/// Light and dark: the theme of the device, the one a page asks for, and the colors that follow.
@MainActor @Suite struct ThemeTests {
    /// The last theme each named view was shown with.
    @MainActor final class Seen { var schemes: [String: ColorScheme] = [:] }
    @Observable @MainActor final class Choice { var scheme: ColorScheme?; var other: ColorScheme?; var isShown = true; init(_ scheme: ColorScheme? = nil) { self.scheme = scheme } }
    private struct Reader: View {
        let name: String, seen: Seen
        @Environment(\.colorScheme) private var scheme
        init(_ name: String, _ seen: Seen) { (self.name, self.seen) = (name, seen) }
        var body: some View { Color.red.onChange(of: scheme, initial: true) { seen.schemes[name] = scheme } }
    }

    // MARK: The device

    @Test func followsTheDevice() async {
        let seen = Seen(), stage = Stage { Reader("page", seen) }
        await stage.settle()
        #expect(seen.schemes == ["page": .light])
        stage.setDevice(.dark); await stage.settle()
        #expect(seen.schemes == ["page": .dark])
        stage.setDevice(.light); await stage.settle()
        #expect(seen.schemes == ["page": .light])
    }
    /// A part of the page that has its own theme keeps it.
    @Test func aPartKeepsItsOwn() async {
        let seen = Seen(), stage = Stage { VStack { Reader("page", seen); Reader("part", seen).environment(\.colorScheme, .light) } }
        stage.setDevice(.dark); await stage.settle()
        #expect(seen.schemes == ["page": .dark, "part": .light])
    }

    // MARK: Forced

    private struct Page: View {
        let choice: Choice, seen: Seen
        var body: some View { VStack { Reader("inside", seen).preferredColorScheme(choice.scheme); Reader("beside", seen) } }
    }
    /// It is a wish for the whole window, not only for the view that makes it.
    @Test func theWholePageFollows() async {
        let seen = Seen(), stage = Stage { Page(choice: Choice(.dark), seen: seen) }
        await stage.settle()
        #expect(seen.schemes == ["inside": .dark, "beside": .dark])
        stage.setDevice(.dark); stage.setDevice(.light); await stage.settle()
        #expect(seen.schemes == ["inside": .dark, "beside": .dark])
    }
    @Test func changedThenGivenBackToTheDevice() async {
        let seen = Seen(), choice = Choice(), stage = Stage { Page(choice: choice, seen: seen) }
        await stage.settle()
        #expect(seen.schemes == ["inside": .light, "beside": .light])
        choice.scheme = .dark; await stage.settle()
        #expect(seen.schemes == ["inside": .dark, "beside": .dark])
        choice.scheme = .light; stage.setDevice(.dark); await stage.settle()
        #expect(seen.schemes == ["inside": .light, "beside": .light])
        choice.scheme = nil; await stage.settle()
        #expect(seen.schemes == ["inside": .dark, "beside": .dark])
    }
    private struct Leaving: View {
        let choice: Choice, seen: Seen
        var body: some View { VStack { Reader("page", seen); if choice.isShown { Color.blue.preferredColorScheme(.dark) } } }
    }
    @Test func theViewThatAskedGoesAway() async {
        let seen = Seen(), choice = Choice(), stage = Stage { Leaving(choice: choice, seen: seen) }
        await stage.settle()
        #expect(seen.schemes == ["page": .dark])
        choice.isShown = false; await stage.settle()
        #expect(seen.schemes == ["page": .light])
    }
    private struct Two: View {
        let choice: Choice, seen: Seen
        var body: some View { VStack { Color.red.preferredColorScheme(choice.scheme); Color.blue.preferredColorScheme(choice.other); Reader("page", seen) } }
    }
    @Test func severalWishes() async {
        func scheme(_ first: ColorScheme?, _ second: ColorScheme?) async -> ColorScheme? {
            let seen = Seen(), choice = Choice(first)
            choice.other = second
            await Stage { Two(choice: choice, seen: seen) }.settle()
            return seen.schemes["page"]
        }
        #expect(await scheme(.dark, .light) == .dark)
        #expect(await scheme(.light, .dark) == .light)
        #expect(await scheme(nil, .dark) == .dark)
    }
    @Test func oneInsideAnother() async {
        func scheme(_ inner: ColorScheme?, _ outer: ColorScheme?) async -> ColorScheme? {
            let seen = Seen()
            await Stage { Reader("page", seen).preferredColorScheme(inner).padding().preferredColorScheme(outer) }.settle()
            return seen.schemes["page"]
        }
        #expect(await scheme(.light, .dark) == .dark)
        #expect(await scheme(.dark, .light) == .light)
        // The outermost decides, even to leave the choice to the device.
        #expect(await scheme(.dark, nil) == .light)
    }

    // MARK: Colors

    /// Every system color, as Apple draws it: red, green, blue, from 0 to 255.
    @Test func systemColors() {
        func bytes(_ color: Color, _ scheme: ColorScheme) -> [Int] {
            var env = EnvironmentValues()
            env.colorScheme = scheme
            let c = color.resolve(in: env)
            return [c.red, c.green, c.blue, c.opacity].map { Int(($0 * 255).rounded()) }
        }
        let known: [(String, Color, light: [Int], dark: [Int])] = [
            ("red", .red, [255, 56, 60, 255], [255, 66, 69, 255]),
            ("orange", .orange, [255, 141, 40, 255], [255, 146, 48, 255]),
            ("yellow", .yellow, [255, 204, 0, 255], [255, 214, 0, 255]),
            ("green", .green, [52, 199, 89, 255], [48, 209, 88, 255]),
            ("blue", .blue, [0, 136, 255, 255], [0, 145, 255, 255]),
            ("purple", .purple, [203, 48, 224, 255], [219, 52, 242, 255]),
            ("pink", .pink, [255, 45, 85, 255], [255, 55, 95, 255]),
            ("brown", .brown, [172, 127, 94, 255], [183, 138, 102, 255]),
            ("gray", .gray, [142, 142, 147, 255], [142, 142, 147, 255]),
            ("black", .black, [0, 0, 0, 255], [0, 0, 0, 255]),
            ("white", .white, [255, 255, 255, 255], [255, 255, 255, 255]),
            ("clear", .clear, [0, 0, 0, 0], [0, 0, 0, 0]),
            ("primary", .primary, [0, 0, 0, 255], [255, 255, 255, 255]),
            ("half red", .red.opacity(0.5), [255, 56, 60, 128], [255, 66, 69, 128]),
            ("own", Color(red: 1, green: 0.2, blue: 0), [255, 51, 0, 255], [255, 51, 0, 255]),
        ]
        for (name, color, light, dark) in known {
            #expect(bytes(color, .light) == light, "\(name), light")
            #expect(bytes(color, .dark) == dark, "\(name), dark")
        }
    }
    @Test func secondaryIsPrimaryFaded() {
        func resolved(_ scheme: ColorScheme) -> Color.Resolved { var env = EnvironmentValues(); env.colorScheme = scheme; return Color.secondary.resolve(in: env) }
        #expect(resolved(.light).red < 0.3 && resolved(.dark).red > 0.9 && resolved(.light).opacity < 0.7 && resolved(.dark).opacity < 0.7)
    }
}
