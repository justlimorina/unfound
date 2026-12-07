import Foundation
import Testing
@testable import UnfoundCore

@Suite("FileSystemService")
struct FileSystemServiceTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("unfound-fs-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Lists directory with folders first, natural sort, and hidden toggle")
    func listAndSort() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let fm = FileManager.default
        try fm.createDirectory(at: dir.appendingPathComponent("z-folder"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dir.appendingPathComponent("a-folder"), withIntermediateDirectories: true)
        fm.createFile(atPath: dir.appendingPathComponent("file10.txt").path, contents: Data("10".utf8))
        fm.createFile(atPath: dir.appendingPathComponent("file2.txt").path, contents: Data("2".utf8))
        fm.createFile(atPath: dir.appendingPathComponent(".env").path, contents: Data("SECRET=1".utf8))

        let service = FileSystemService()
        let visible = try service.listDirectory(dir, showHidden: false, sort: SortOption(field: .name, ascending: true, foldersFirst: true))
        #expect(visible.map(\.name) == ["a-folder", "z-folder", "file2.txt", "file10.txt"])

        let withHidden = try service.listDirectory(dir, showHidden: true, sort: SortOption(field: .name, ascending: true, foldersFirst: true))
        #expect(withHidden.contains(where: { $0.name == ".env" && $0.isHidden }))
    }

    @Test("Creates uniquely named folders and files, renames safely")
    func createAndRename() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let service = FileSystemService()
        let f1 = try service.createFolder(named: "Untitled Folder", in: dir)
        let f2 = try service.createFolder(named: "Untitled Folder", in: dir)
        #expect(f1.lastPathComponent == "Untitled Folder")
        #expect(f2.lastPathComponent == "Untitled Folder 2")

        let file1 = try service.createEmptyFile(named: "note.txt", in: dir)
        let file2 = try service.createEmptyFile(named: "note.txt", in: dir)
        #expect(file1.lastPathComponent == "note.txt")
        #expect(file2.lastPathComponent == "note 2.txt")

        let renamed = try service.rename(itemAt: file1, to: "renamed.md")
        #expect(renamed.lastPathComponent == "renamed.md")
        #expect(FileManager.default.fileExists(atPath: renamed.path))

        #expect(throws: FileSystemError.invalidName("bad/name")) {
            try service.rename(itemAt: renamed, to: "bad/name")
        }
    }

    @Test("Copies and moves items with keepBoth conflict handling")
    func copyAndMove() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let service = FileSystemService()
        let src = try service.createEmptyFile(named: "hello.txt", in: dir)
        try "world".write(to: src, atomically: true, encoding: .utf8)

        let dest = try service.createFolder(named: "Target", in: dir)
        let copied1 = try service.copyItems([src], to: dest, conflictPolicy: .keepBoth)
        let copied2 = try service.copyItems([src], to: dest, conflictPolicy: .keepBoth)
        #expect(copied1.first?.lastPathComponent == "hello.txt")
        #expect(copied2.first?.lastPathComponent == "hello 2.txt")

        let moved = try service.moveItems([src], to: dest, conflictPolicy: .keepBoth)
        #expect(moved.first?.lastPathComponent == "hello 3.txt")
        #expect(!FileManager.default.fileExists(atPath: src.path))
    }

    @Test("Computes smart F2 editable filename stem length")
    func editableStem() {
        let normal = FileItem(url: URL(fileURLWithPath: "/tmp/report.pdf"), name: "report.pdf", isDirectory: false)
        let dotfile = FileItem(url: URL(fileURLWithPath: "/tmp/.gitignore"), name: ".gitignore", isDirectory: false, isHidden: true)
        let folder = FileItem(url: URL(fileURLWithPath: "/tmp/v1.2.3"), name: "v1.2.3", isDirectory: true)

        #expect(normal.editableStemLength == 6)
        #expect(dotfile.editableStemLength == 10)
        #expect(folder.editableStemLength == 6)
    }
}
