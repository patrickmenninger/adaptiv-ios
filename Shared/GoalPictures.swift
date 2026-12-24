import ImageIO
import UIKit

/// A goal's picture: the user's own, kept on this phone, or else the one the goal came with. Read by the app
/// and by the widgets.
enum GoalPictures {
    /// Where the user's own pictures are: the App Group, or the app's own folder without one.
    private static let folder: URL = {
        let base = AppGroup.resolve().containerURL ?? URL.applicationSupportDirectory
        return base.appending(path: "GoalPictures", directoryHint: .isDirectory)
    }()

    private static func file(_ goalID: UUID) -> URL {
        folder.appending(path: "\(goalID.uuidString.lowercased()).jpg")
    }

    static func hasOwn(_ goalID: UUID) -> Bool {
        FileManager.default.fileExists(atPath: file(goalID).path)
    }

    /// - Parameters:
    ///   - source: The server's path, such as "/goals/kona-v1.webp". The files are in the app.
    ///   - width: In pixels; the picture is read no larger, which a widget's memory needs.
    static func image(_ goalID: UUID, source: String?, width: CGFloat = 1200) -> UIImage? {
        if let own = read(file(goalID), width: width) { return own }
        guard let name = source?.split(separator: "/").last, name.hasSuffix(".webp"),
            let url = Bundle.main.url(forResource: String(name.dropLast(5)), withExtension: "webp")
        else { return nil }
        return read(url, width: width)
    }

    private static func read(_ url: URL, width: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: width,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

    /// Drawn anew, so that the place and the camera in the photo's data are left out.
    static func save(_ data: Data, for goalID: UUID) throws {
        guard let image = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
        let scale = min(1, 1400 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try jpeg.write(to: file(goalID), options: .atomic)
    }

    static func remove(_ goalID: UUID) throws {
        if hasOwn(goalID) { try FileManager.default.removeItem(at: file(goalID)) }
    }
}
