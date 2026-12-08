import Foundation
import Testing
@testable import UnfoundCore

@Suite("CloudDriveService")
struct CloudDriveTests {
    @Test("Parses macOS CloudStorage folder names into clean provider & account labels")
    func parseProviderFolders() {
        let gdrive = CloudDriveService.parseCloudStorageFolder(
            name: "GoogleDrive-user@gmail.com",
            url: URL(fileURLWithPath: "/Users/tester/Library/CloudStorage/GoogleDrive-user@gmail.com")
        )
        #expect(gdrive.provider == .googleDrive)
        #expect(gdrive.name == "Google Drive")
        #expect(gdrive.accountLabel == "user@gmail.com")

        let onedrive = CloudDriveService.parseCloudStorageFolder(
            name: "OneDrive-Personal",
            url: URL(fileURLWithPath: "/Users/tester/Library/CloudStorage/OneDrive-Personal")
        )
        #expect(onedrive.provider == .oneDrive)
        #expect(onedrive.name == "OneDrive")
        #expect(onedrive.accountLabel == "Personal")

        let dropbox = CloudDriveService.parseCloudStorageFolder(
            name: "Dropbox",
            url: URL(fileURLWithPath: "/Users/tester/Library/CloudStorage/Dropbox")
        )
        #expect(dropbox.provider == .dropbox)
        #expect(dropbox.name == "Dropbox")
        #expect(dropbox.accountLabel == nil)

        let proton = CloudDriveService.parseCloudStorageFolder(
            name: "ProtonDrive-work@proton.me",
            url: URL(fileURLWithPath: "/Users/tester/Library/CloudStorage/ProtonDrive-work@proton.me")
        )
        #expect(proton.provider == .protonDrive)
        #expect(proton.name == "Proton Drive")
        #expect(proton.accountLabel == "work@proton.me")
    }

    @Test("Discovers CloudStorage mounts, iCloud Drive, and custom drives while respecting hidden paths")
    func discoverMockCloudDrives() throws {
        let fm = FileManager.default
        let fakeHome = fm.temporaryDirectory.appendingPathComponent("unfound-cloud-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: fakeHome) }

        let cloudRoot = fakeHome.appendingPathComponent("Library/CloudStorage")
        let gdriveURL = cloudRoot.appendingPathComponent("GoogleDrive-dev@example.com")
        let oneDriveURL = cloudRoot.appendingPathComponent("OneDrive-Personal")
        let iCloudURL = fakeHome.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        let rcloneURL = fakeHome.appendingPathComponent("Mounts/RcloneGDrive")

        for dir in [gdriveURL, oneDriveURL, iCloudURL, rcloneURL] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let custom = CloudDrive(name: "Rclone Drive", accountLabel: "rclone", provider: .custom, url: rcloneURL, isCustom: true)
        let service = CloudDriveService(homeDirectory: fakeHome)

        let discovered = service.discoverCloudDrives(customDrives: [custom])
        #expect(discovered.map(\.provider) == [.googleDrive, .oneDrive, .iCloudDrive, .custom])

        let filtered = service.discoverCloudDrives(customDrives: [custom], hiddenPaths: [oneDriveURL.standardizedFileURL.path])
        #expect(!filtered.contains(where: { $0.provider == .oneDrive }))
        #expect(filtered.count == 3)
    }

    @Test("Displays clean Cloud Drive root in breadcrumbs instead of ~/Library/CloudStorage")
    func cloudBreadcrumbs() {
        let fakeHome = URL(fileURLWithPath: "/Users/tester")
        let gdriveRoot = URL(fileURLWithPath: "/Users/tester/Library/CloudStorage/GoogleDrive-dev@gmail.com")
        let target = gdriveRoot.appendingPathComponent("My Drive/Projects")
        let drive = CloudDrive(name: "Google Drive", accountLabel: "dev@gmail.com", provider: .googleDrive, url: gdriveRoot)

        let resolver = PathResolver(homeDirectory: fakeHome)
        let crumbs = resolver.breadcrumbs(for: target, collapseHome: true, cloudDrives: [drive])

        #expect(crumbs.map(\.title) == ["Google Drive (dev@gmail.com)", "My Drive", "Projects"])
        #expect(crumbs[0].cloudProvider == .googleDrive)
        #expect(crumbs[0].url == gdriveRoot)
    }
}
