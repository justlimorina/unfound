import AppKit
import Combine
import Foundation

public enum ClipboardOperation: Equatable, Sendable {
    case none
    case copy
    case cut
}

@MainActor
public final class ClipboardStore: ObservableObject {
    public static let shared = ClipboardStore()

    @Published public private(set) var operation: ClipboardOperation = .none
    @Published public private(set) var cutURLs: Set<URL> = []

    private var trackedChangeCount: Int = -1
    private var trackedURLs: [URL] = []

    private init() {}

    public func copy(urls: [URL]) {
        guard !urls.isEmpty else { return }
        writeToPasteboard(urls: urls)
        operation = .copy
        cutURLs = []
        trackedURLs = urls.map(\.standardizedFileURL)
    }

    public func cut(urls: [URL]) {
        guard !urls.isEmpty else { return }
        writeToPasteboard(urls: urls)
        operation = .cut
        let normalized = urls.map(\.standardizedFileURL)
        cutURLs = Set(normalized)
        trackedURLs = normalized
    }

    public func clearCutState() {
        if operation == .cut {
            operation = .none
            cutURLs = []
            trackedURLs = []
        }
    }

    /// Reads file URLs to paste, seamlessly supporting files copied from Finder or other macOS apps.
    public func currentPastePayload() -> (urls: [URL], isCut: Bool) {
        let pb = NSPasteboard.general
        if pb.changeCount == trackedChangeCount && !trackedURLs.isEmpty {
            return (trackedURLs, operation == .cut)
        }

        // Pasteboard changed externally -> clear our cut state and read external file URLs
        if operation == .cut {
            clearCutState()
        }

        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true
        ]
        let externalURLs = (pb.readObjects(forClasses: [NSURL.self], options: options) as? [URL]) ?? []
        return (externalURLs.map(\.standardizedFileURL), false)
    }

    public func hasPasteableFiles() -> Bool {
        !currentPastePayload().urls.isEmpty
    }

    public func isCut(_ url: URL) -> Bool {
        if NSPasteboard.general.changeCount != trackedChangeCount {
            return false
        }
        return operation == .cut && cutURLs.contains(url.standardizedFileURL)
    }

    private func writeToPasteboard(urls: [URL]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let nsURLs = urls.map { $0.standardizedFileURL as NSURL }
        pb.writeObjects(nsURLs)
        trackedChangeCount = pb.changeCount
    }
}
