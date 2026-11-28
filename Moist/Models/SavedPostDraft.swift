import CryptoKit
import Foundation

struct SavedPostDraft: Codable, Equatable {
    let content: String
    let projectId: UUID?
    let kind: PostKind
    /// Stays with the draft, so sending it again is recognised.
    var nonce: UUID? = nil

    /// The id a send uses: the same for the same draft, new once it changes.
    static func submissionId(
        nonce: UUID,
        content: String,
        projectId: UUID?,
        kind: PostKind
    ) -> UUID {
        let source = [
            nonce.uuidString,
            projectId?.uuidString ?? "",
            kind.rawValue,
            content
        ].joined(separator: "\n")
        var b = Array(SHA256.hash(data: Data(source.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x80  // UUID version 8
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
            b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]
        ))
    }

    static func load(for userId: UUID, defaults: UserDefaults = .standard) -> Self? {
        guard let data = defaults.data(forKey: key(for: userId)) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func save(_ draft: Self?, for userId: UUID, defaults: UserDefaults = .standard) {
        let key = key(for: userId)
        if let draft, let data = try? JSONEncoder().encode(draft) {
            defaults.set(data, forKey: key)
        } else if draft == nil {
            defaults.removeObject(forKey: key)
        }
    }

    private static func key(for userId: UUID) -> String {
        "rawdea.compose.draft.\(userId.uuidString)"
    }
}
