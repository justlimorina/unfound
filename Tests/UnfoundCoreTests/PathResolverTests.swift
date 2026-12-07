import Foundation
import Testing
@testable import UnfoundCore

@Suite("PathResolver")
struct PathResolverTests {
    let fakeHome = URL(fileURLWithPath: "/Users/tester")

    @Test("Resolves tilde, quotes, escaped spaces, and relative paths")
    func resolveVariousInputs() {
        let resolver = PathResolver(homeDirectory: fakeHome)
        let current = URL(fileURLWithPath: "/Users/tester/Projects")

        #expect(resolver.resolve("~", relativeTo: current).path == "/Users/tester")
        #expect(resolver.resolve("~/Downloads", relativeTo: current).path == "/Users/tester/Downloads")
        #expect(resolver.resolve("..", relativeTo: current).path == "/Users/tester")
        #expect(resolver.resolve("\"/etc/hosts\"", relativeTo: current).path == "/etc/hosts")
        #expect(resolver.resolve("My\\ Folder/Sub", relativeTo: current).path == "/Users/tester/Projects/My Folder/Sub")
    }

    @Test("Builds Nautilus-style breadcrumbs collapsing home")
    func breadcrumbsCollapseHome() {
        let resolver = PathResolver(homeDirectory: fakeHome)
        let deep = URL(fileURLWithPath: "/Users/tester/Projects/unfound")

        let collapsed = resolver.breadcrumbs(for: deep, collapseHome: true)
        #expect(collapsed.map(\.title) == ["Home", "Projects", "unfound"])
        #expect(collapsed[0].isHome == true)
        #expect(collapsed[0].url.path == "/Users/tester")

        let outside = resolver.breadcrumbs(for: URL(fileURLWithPath: "/usr/local/bin"), collapseHome: true)
        #expect(outside.map(\.title) == ["/", "usr", "local", "bin"])
    }

    @Test("Autocompletes matching subdirectories and computes common prefix")
    func autocompleteSubdirectories() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("unfound-path-test-\(UUID().uuidString)")
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        try fm.createDirectory(at: tempRoot.appendingPathComponent("alpha-one"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempRoot.appendingPathComponent("alpha-two"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempRoot.appendingPathComponent("beta"), withIntermediateDirectories: true)
        fm.createFile(atPath: tempRoot.appendingPathComponent("alpha-file.txt").path, contents: Data())

        let resolver = PathResolver(homeDirectory: tempRoot)
        let matches = resolver.autocompleteDirectories(for: tempRoot.path + "/alp", relativeTo: tempRoot)

        #expect(matches.map(\.lastPathComponent) == ["alpha-one", "alpha-two"])
        let prefix = resolver.commonPrefixPath(for: matches)
        #expect(prefix == tempRoot.path + "/alpha-")
    }
}
