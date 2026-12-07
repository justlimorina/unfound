import Foundation
import Darwin

/// Watches a single directory for external filesystem mutations (create/delete/rename) with debouncing.
public final class DirectoryWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.unfound.directoryWatcher", qos: .utility)
    private var fileDescriptor: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
    private var debounceWorkItem: DispatchWorkItem?
    private let debounceInterval: TimeInterval
    private let onChange: @Sendable () -> Void

    public init(url: URL, debounceInterval: TimeInterval = 0.12, onChange: @escaping @Sendable () -> Void) {
        self.debounceInterval = debounceInterval
        self.onChange = onChange
        startWatching(url: url)
    }

    deinit {
        stop()
    }

    private func startWatching(url: URL) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        self.fileDescriptor = fd

        let dispatchSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend],
            queue: queue
        )

        dispatchSource.setEventHandler { [weak self] in
            self?.scheduleCallback()
        }

        dispatchSource.setCancelHandler {
            close(fd)
        }

        self.source = dispatchSource
        dispatchSource.resume()
    }

    private func scheduleCallback() {
        debounceWorkItem?.cancel()
        let callback = onChange
        let workItem = DispatchWorkItem {
            callback()
        }
        debounceWorkItem = workItem
        queue.asyncAfter(deadline: .now() + debounceInterval, execute: workItem)
    }

    public func stop() {
        queue.sync {
            debounceWorkItem?.cancel()
            debounceWorkItem = nil
            source?.cancel()
            source = nil
            fileDescriptor = -1
        }
    }
}
