import Foundation

public struct NavigationHistory: Equatable, Sendable {
    public private(set) var backStack: [URL] = []
    public private(set) var forwardStack: [URL] = []
    public private(set) var current: URL

    public init(initial: URL) {
        self.current = initial.standardizedFileURL
    }

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }

    public mutating func navigate(to url: URL) {
        let normalized = url.standardizedFileURL
        guard normalized != current else { return }
        backStack.append(current)
        if backStack.count > 100 {
            backStack.removeFirst(backStack.count - 100)
        }
        current = normalized
        forwardStack.removeAll()
    }

    @discardableResult
    public mutating func goBack() -> URL? {
        guard let previous = backStack.popLast() else { return nil }
        forwardStack.append(current)
        current = previous
        return current
    }

    @discardableResult
    public mutating func goForward() -> URL? {
        guard let next = forwardStack.popLast() else { return nil }
        backStack.append(current)
        current = next
        return current
    }
}
