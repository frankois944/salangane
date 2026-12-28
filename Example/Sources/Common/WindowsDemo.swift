import SwiftUI

/// What opens on top of a page, and what each one gives back when it closes.
struct WindowsDemo: View {
    @State private var showsSheet = false
    @State private var showsCover = false
    @State private var showsPopover = false
    @State private var showsAlert = false
    @State private var answer: LocalizedStringKey = "Nothing yet"

    var body: some View {
        List {
            Section("Open") {
                Button("A sheet") { showsSheet = true }
                Button("A whole screen") { showsCover = true }
                Button("A popover") { showsPopover = true }
                    .bubble(isPresented: $showsPopover) { Text("It points at what opened it").padding() }
                Button("An alert") { showsAlert = true }
            }
            Section("Answer") {
                Text(answer).foregroundStyle(.secondary)
            }
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { showsAlert = true } label: { Image(systemName: "trash") } } }
        .sheet(isPresented: $showsSheet, onDismiss: { answer = "The sheet was closed" }) { Page(title: "A sheet") }
        .cover(isPresented: $showsCover) { Page(title: "A whole screen") }
        .alert("Delete everything?", isPresented: $showsAlert) {
            Button("Delete", role: .destructive) { answer = "Deleted" }
            Button("Cancel", role: .cancel) { answer = "Cancelled" }
        } message: {
            Text("This is only an example: nothing is lost.")
        }
        .pageTitle("Windows")
    }

    private struct Page: View {
        let title: LocalizedStringKey
        @Environment(\.dismiss) private var dismiss
        var body: some View {
            VStack(spacing: 24) {
                Text(title).font(.title.bold())
                Button("Close") { dismiss() }.buttonStyle(.borderedProminent)
            }
            .padding(32)
        }
    }
}
