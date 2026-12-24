import Foundation

/// The app's only network access. Runs only when the user asks for the catalog or a release.
enum FamousMojiClient {
    static func releases() async throws -> [MojiRelease] {
        let request = URLRequest(url: FamousMojiCatalog.url, cachePolicy: .reloadRevalidatingCacheData)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw FamousMojiError.badResponse }
        return try FamousMojiCatalog.parse(String(decoding: data, as: UTF8.self))
    }

    /// Downloads the release cover to a temporary file.
    static func cover(for release: MojiRelease) async throws -> URL {
        guard release.art.scheme == "https" else { throw FamousMojiError.badCover }
        let (data, response) = try await URLSession.shared.data(from: release.art)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.mimeType?.hasPrefix("image/") == true
        else { throw FamousMojiError.badCover }

        let ext = http.mimeType == "image/png" ? "png" : "jpg"
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("famousmoji-\(release.id).\(ext)")
        try data.write(to: file, options: .atomic)
        return file
    }
}
