import Translation

final class TranslationService {
    static let shared = TranslationService(); private init() {}
    func translate(chunks: [String], source: String, target: String) async throws -> [String] {
        // TODO: استضافة TranslationSession عبر SwiftUI .translationTask كما هو موضح في ARCHITECTURE.md.
        throw NSError(domain: "ODT", code: 1, userInfo: [NSLocalizedDescriptionKey: "TranslationSession host not wired yet"])
    }
}
