import Foundation

/// 应用内 SWF 资源库：文件都存在 App 沙盒的 Documents/SWF 下，
/// 这样「文件」App 里也能直接看到（Info.plist 开了 UIFileSharingEnabled）。
final class SwfLibrary: ObservableObject {
    static let shared = SwfLibrary()

    struct Item: Identifiable, Hashable {
        let url: URL
        var id: String { url.lastPathComponent }
        var name: String { url.deletingPathExtension().lastPathComponent }
        var ext: String { url.pathExtension.uppercased() }
        var sizeText: String {
            let b = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .file)
        }
        var modified: Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
    }

    @Published private(set) var items: [Item] = []

    let folder: URL

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = docs.appendingPathComponent("SWF", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()
    }

    func reload() {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let list = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        items = list
            .filter { ["swf", "spl"].contains($0.pathExtension.lowercased()) }
            .map { Item(url: $0) }
            .sorted { $0.modified > $1.modified }
    }

    /// 从「文件」/iCloud/AirDrop 导入，同名自动加序号
    @discardableResult
    func importFile(from src: URL) throws -> Item {
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }

        let base = src.deletingPathExtension().lastPathComponent
        let ext = src.pathExtension.isEmpty ? "swf" : src.pathExtension
        var dst = folder.appendingPathComponent("\(base).\(ext)")
        var i = 2
        while FileManager.default.fileExists(atPath: dst.path) {
            dst = folder.appendingPathComponent("\(base)-\(i).\(ext)")
            i += 1
        }
        try FileManager.default.copyItem(at: src, to: dst)
        reload()
        return Item(url: dst)
    }

    func delete(_ item: Item) {
        try? FileManager.default.removeItem(at: item.url)
        reload()
    }

    func rename(_ item: Item, to newName: String) -> Item? {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let ext = item.url.pathExtension
        let dst = folder.appendingPathComponent("\(trimmed).\(ext)")
        guard dst != item.url else { return item }
        guard !FileManager.default.fileExists(atPath: dst.path) else { return nil }
        try? FileManager.default.moveItem(at: item.url, to: dst)
        reload()
        return Item(url: dst)
    }

    func url(for name: String) -> URL? {
        let f = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: f.path) ? f : nil
    }
}