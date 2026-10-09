import CoreGraphics
import Foundation

/// One row in the result list.
public struct Item: Identifiable {
    public enum Icon {
        case none
        /// The Finder icon of this file or bundle.
        case file(String)
        /// An SF Symbol name.
        case symbol(String)
        case image(CGImage)
    }

    /// Stable across launches when `remember` is true: usage counts are keyed by it.
    public let id: String
    public var title: String
    public var subtitle: String
    public var icon: Icon
    /// Match quality from the provider; higher is better. Usage adds to it in `Ranker`.
    public var score: Double
    /// Count uses of this item to rank it higher later. Off for anything private or short-lived.
    public var remember: Bool
    /// Runs after the panel has closed, so keyboard focus is back in the app the user came from.
    public var perform: () -> Void
    /// The ⌘S action, for items that can be saved as a file. Also runs after the panel has closed.
    public var save: (() -> Void)?

    public init(id: String, title: String, subtitle: String = "", icon: Icon = .none, score: Double = 0,
                remember: Bool = true, save: (() -> Void)? = nil, perform: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.score = score
        self.remember = remember
        self.save = save
        self.perform = perform
    }
}

/// A source of items. Called on the main thread on every keystroke, so it must answer within a frame.
public protocol Provider: AnyObject {
    func items(for query: String) -> [Item]
}

/// A set of providers searched together, opened by its own hotkey.
public struct Mode {
    public enum Order {
        /// Sort by match score plus usage.
        case ranked
        /// Keep each provider's order (clipboard history stays newest first).
        case asGiven
    }

    public var name: String
    public var placeholder: String
    public var providers: [Provider]
    public var order: Order
    /// Rows shown at most.
    public var limit: Int

    public init(name: String, placeholder: String, providers: [Provider], order: Order = .ranked, limit: Int = 9) {
        self.name = name
        self.placeholder = placeholder
        self.providers = providers
        self.order = order
        self.limit = limit
    }

    public func results(for query: String, ranker: Ranker?) -> [Item] {
        var all = providers.flatMap { $0.items(for: query) }
        if order == .ranked {
            if let ranker { all = all.map { var i = $0; i.score += ranker.boost(i); return i } }
            // Stable: equal scores keep provider order.
            all = all.enumerated().sorted { a, b in
                a.element.score != b.element.score ? a.element.score > b.element.score : a.offset < b.offset
            }.map(\.element)
        }
        return Array(all.prefix(limit))
    }
}
