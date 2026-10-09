import AppKit
import LauncherCore

final class LauncherModel: ObservableObject {
    @Published private(set) var mode: Mode?
    @Published private(set) var items: [Item] = []
    @Published var selected = 0
    /// The committed text; it does not change while an input method is composing (注音 before the
    /// candidate is chosen), so results do not jump around mid-word.
    private(set) var query = ""
    var ranker: Ranker?
    var onActivate: (Item) -> Void = { _ in }
    var onSave: (Item) -> Void = { _ in }
    var onCancel: () -> Void = {}
    weak var field: NSTextField?

    func start(_ mode: Mode) {
        self.mode = mode
        field?.stringValue = ""
        field?.placeholderString = mode.placeholder
        setQuery("")
    }

    func setQuery(_ q: String) {
        query = q
        guard let mode else { return }
        items = mode.results(for: q, ranker: mode.order == .ranked ? ranker : nil)
        selected = 0
    }

    func move(_ delta: Int) {
        guard !items.isEmpty else { return }
        selected = (selected + delta + items.count) % items.count
    }

    func activate(_ index: Int? = nil) {
        let i = index ?? selected
        guard items.indices.contains(i) else { return }
        onActivate(items[i])
    }

    /// ⌘S: saves the selected item if it can be saved. Returns whether it could.
    func save() -> Bool {
        guard items.indices.contains(selected), items[selected].save != nil else { return false }
        onSave(items[selected])
        return true
    }

    func focus() {
        guard let field else { return }
        field.window?.makeFirstResponder(field)
    }
}
