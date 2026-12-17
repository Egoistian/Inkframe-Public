import AppKit
import Darwin
import Foundation

/// A running window accepts drafts without launching another app. Each session has
/// a new private folder. A lock distinguishes a live receiver from a crashed one.
@MainActor final class DraftReceiver {
    private struct Endpoint: Codable {
        let session: UUID
        let device: UInt64
        let inode: UInt64
    }

    private let marker: URL
    private let descriptor: Data
    let folder: URL
    private var source: DispatchSourceFileSystemObject?
    private var seen = Set<URL>()
    private let receive: (URL, URL) async -> Void

    init(disk: ProjectStore, bundle: URL = Bundle.main.bundleURL,
         receive: @escaping (URL, URL) async -> Void) throws {
        self.receive = receive
        let fm = FileManager.default
        let attrs = try fm.attributesOfItem(atPath: bundle.path)
        guard let device = attrs[.systemNumber] as? NSNumber, let inode = attrs[.systemFileNumber] as? NSNumber
        else { throw Problem("앱 설치 위치를 확인하세요.") }
        let id = UUID()
        descriptor = try JSONEncoder().encode(
            Endpoint(session: id, device: device.uint64Value, inode: inode.uint64Value))
        marker = disk.file.deletingLastPathComponent().appendingPathComponent("draft-receiver.json")
        folder = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent(PublicWorkspace.id + "." + id.uuidString, isDirectory: true)
        guard mkdir(folder.path, 0o700) == 0 else { throw Problem("임시 수신 폴더를 만들 수 없습니다.") }
        let fd = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            if fd >= 0 { close(fd) }
            rmdir(folder.path)
            throw Problem("임시 수신 폴더를 열 수 없습니다.")
        }
        let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        watcher.setEventHandler { [weak self] in self?.scan() }
        watcher.setCancelHandler { close(fd) }
        source = watcher
        watcher.resume()
        do {
            try descriptor.write(to: marker, options: .atomic)
        } catch {
            stop()
            throw error
        }
    }

    private func scan() {
        guard source != nil,
            let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return }
        seen.formIntersection(files)
        for url in files where url.pathExtension == PublicWorkspace.draftExtension
            && UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil {
            guard seen.insert(url).inserted else { continue }
            Task { [weak self] in
                guard let self, source != nil else { return }
                await receive(url, folder)
            }
        }
    }

    func stop() {
        guard let source else { return }
        self.source = nil
        source.cancel()
        // Never remove another window's endpoint or process abandoned drafts on restart.
        if (try? Data(contentsOf: marker)) == descriptor {
            try? FileManager.default.removeItem(at: marker)
        }
        try? FileManager.default.removeItem(at: folder)
    }
}
