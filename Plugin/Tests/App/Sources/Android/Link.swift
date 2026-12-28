import KotlinImporter
import SalanganeKotlin
import SwiftUI

func report(_ text: String) { Reports().add(text) }

/// The tests give their orders to a Kotlin lambda, which is this Swift function.
@MainActor func listen(_ run: @escaping @MainActor (String) -> Void) {
    Reports().listen(callback { values in
        guard let order = values.first??.toString() else { return }
        nonisolated(unsafe) let run = run
        MainActor.assumeIsolated { run(order) }
    })
}

@MainActor func perform(_ order: String, _ value: String) {
    switch order {
    case "awake": UIApplication.shared.isIdleTimerDisabled = value == "on"
    case "share":
        let files = value.split(separator: " ").map { FileManager.default.temporaryDirectory.appending(path: String($0)) }
        for file in files { try? "content".write(to: file, atomically: true, encoding: .utf8) }
        Anchor.view?.window?.rootViewController?.present(UIActivityViewController(activityItems: files, applicationActivities: nil), animated: true)
    case "fetch": Task { report("fetched \(await Overridden.fetch(value))") }
    case "stone": checkViews()
    case "rows": Changing.shared.rows = value
    case "other": Changing.shared.isOther = value == "on"
    case "print": print("printed by Swift")
    case "checks": Task { await Checks.run(); report("checked") }
    case "coverage": writeCoverage(value)
    default: report("unknown order \(order)")
    }
}

#if SALANGANE_COVERAGE
@_silgen_name("__llvm_profile_set_filename") private func setProfile(_ path: UnsafePointer<CChar>)
@_silgen_name("__llvm_profile_write_file") private func writeProfile() -> Int32
private func writeCoverage(_ path: String) { setProfile(strdup(path)); _ = writeProfile() }
#else
private func writeCoverage(_ path: String) {}
#endif
