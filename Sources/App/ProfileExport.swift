import Foundation

extension Profile {
    func writeConfiguration(to url: URL) throws {
        let data = Data(try configuration().utf8)
        // Create the replacement with owner-only permissions before writing any keys.
        let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                 appropriateFor: url, create: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("profile.conf")
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw ProfileError("Could not create a private export file.")
        }
        let handle = try FileHandle(forWritingTo: file)
        try handle.write(contentsOf: data)
        try handle.close()
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: file, options: .usingNewMetadataOnly)
        } else {
            try FileManager.default.moveItem(at: file, to: url)
        }
    }
}
