import Foundation

/// Finds files in the repo's `Resources` folder.
/// In the built app they live in Contents/Resources; under `swift run` they are read from the repo.
enum ResourceLocator {
    static func url(_ relativePath: String) -> URL? {
        let fm = FileManager.default
        if let inBundle = Bundle.main.resourceURL?.appendingPathComponent(relativePath),
           fm.fileExists(atPath: inBundle.path) {
            return inBundle
        }
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // DeepBreath
            .deletingLastPathComponent()   // Sources
            .deletingLastPathComponent()   // repo root
        let inRepo = repoRoot.appendingPathComponent("Resources").appendingPathComponent(relativePath)
        return fm.fileExists(atPath: inRepo.path) ? inRepo : nil
    }
}
