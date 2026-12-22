import Foundation

struct TrashRequest: Identifiable, Sendable {
    let entry: DiskScan.Entry
    let folder: URL
    let stamp: FileStamp
    var id: String { entry.path }

    init?(entry: DiskScan.Entry, folder: URL) {
        let url = entry.url
        let prefix = folder.path == "/" ? "/" : folder.path + "/"
        guard entry.path.hasPrefix(prefix), url.standardizedFileURL.path == entry.path,
              url.lastPathComponent == entry.name, ![".", "..", "/"].contains(entry.name),
              !url.pathComponents.contains(".Trash"), !url.pathComponents.contains(".Trashes"),
              let stamp = FileStamp(url), stamp.directory == entry.isDir,
              entry.isDir || stamp.size == entry.size else { return nil }
        self.entry = entry
        self.folder = folder
        self.stamp = stamp
    }
}

struct LargestFiles: Sendable {
    let files: [DiskScan.Entry]
    let partial: Bool

    // Mole omits large_files for folders with only smaller files. Rank regular
    // files by logical size, keeping memory bounded even for a whole volume.
    static func find(in folder: URL) async throws -> Self {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        var partial = false
        guard let walker = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsPackageDescendants],
            errorHandler: { _, _ in partial = true; return !Task.isCancelled }
        ) else { return Self(files: [], partial: true) }

        var top = [DiskScan.Entry]()
        while let url = walker.nextObject() as? URL {
            try Task.checkCancellation()
            guard let info = try? url.resourceValues(forKeys: keys) else {
                partial = true
                continue
            }
            guard info.isRegularFile == true, info.isSymbolicLink == false, let size = info.fileSize else { continue }
            if top.count == 30, size <= top[29].size { continue }
            let item = DiskScan.Entry(name: url.lastPathComponent, path: url.standardizedFileURL.path,
                                      size: Int64(size),
                                      isDir: false, scanStatus: "complete")
            let index = top.firstIndex { $0.size < item.size } ?? top.endIndex
            top.insert(item, at: index)
            if top.count > 30 { top.removeLast() }
        }
        return Self(files: top, partial: partial)
    }
}
