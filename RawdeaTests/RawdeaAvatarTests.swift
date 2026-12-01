//
//  RawdeaAvatarTests.swift
//  Rawdea
//

import Supabase
import UIKit
import XCTest
@testable import Rawdea

@MainActor
final class RawdeaAvatarTests: XCTestCase {

    private let server = URL(string: "http://127.0.0.1:54321")!
    private let userId = UUID(uuidString: "AAAAAAAA-0000-4000-8000-000000000001")!

    func testPathUsesLowercaseId() {
        XCTAssertEqual(
            RawdeaAvatar.path(for: userId),
            "aaaaaaaa-0000-4000-8000-000000000001/avatar.jpg"
        )
    }

    func testVersionChangesTheAddress() {
        let url = server.appending(path: "storage/v1/object/public/avatars/a/avatar.jpg")

        XCTAssertEqual(
            RawdeaAvatar.versioned(url, at: Date(timeIntervalSince1970: 12.5)),
            "\(url.absoluteString)?v=12500"
        )
        XCTAssertNotEqual(
            RawdeaAvatar.versioned(url, at: Date(timeIntervalSince1970: 1)),
            RawdeaAvatar.versioned(url, at: Date(timeIntervalSince1970: 2))
        )
    }

    func testStoredAddressLoadsFromTheConfiguredServer() {
        let path = "/storage/v1/object/public/avatars/a/avatar.jpg?v=1"

        XCTAssertEqual(
            RawdeaAvatar.url(from: "http://192.168.1.5:54321\(path)", server: server)?.absoluteString,
            "http://127.0.0.1:54321\(path)"
        )
        XCTAssertEqual(
            RawdeaAvatar.url(from: "https://elsewhere.example\(path)", server: server)?.host,
            "127.0.0.1"
        )
    }

    func testAnythingElseFallsBackToTheInitial() {
        for stored in [
            nil,
            "",
            "not a url",
            "https://elsewhere.example/tracker.png",
            "http://127.0.0.1:54321/storage/v1/object/public/avatars/../secret"
        ] {
            XCTAssertNil(RawdeaAvatar.url(from: stored, server: server), stored ?? "nil")
        }
    }

    func testProfileDecodesWithAndWithoutPhoto() throws {
        func decode(_ extra: String) throws -> PostAuthor {
            try JSONDecoder().decode(PostAuthor.self, from: Data("""
                {"id":"\(userId)","display_name":"A","username":"a"\(extra)}
                """.utf8))
        }

        XCTAssertNil(try decode("").avatarUrl)
        XCTAssertNil(try decode(",\"avatar_url\":null").avatarUrl)
        XCTAssertEqual(try decode(",\"avatar_url\":\"x\"").avatarUrl, "x")
    }

    func testResizeCropsToACentredSquareOfAtMost512() throws {
        let wide = try resized(width: 1600, height: 900)
        XCTAssertEqual(wide.size, CGSize(width: 512, height: 512))

        let tall = try resized(width: 600, height: 2000)
        XCTAssertEqual(tall.size, CGSize(width: 512, height: 512))
    }

    func testResizeNeverEnlarges() throws {
        XCTAssertEqual(
            try resized(width: 300, height: 200).size,
            CGSize(width: 200, height: 200)
        )
    }

    func testResizeKeepsTheMiddle() throws {
        // Red, green, red in equal thirds: only the green middle stays.
        let source = image(width: 900, height: 300) { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 300))
            UIColor.green.setFill()
            context.fill(CGRect(x: 300, y: 0, width: 300, height: 300))
        }
        let result = try XCTUnwrap(
            RawdeaAvatar.jpegData(from: source).flatMap(UIImage.init(data:))?.cgImage
        )

        var pixel = [UInt8](repeating: 0, count: 4)
        let sample = try XCTUnwrap(result.cropping(to: CGRect(x: 5, y: 150, width: 1, height: 1)))
        let context = try XCTUnwrap(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))

        XCTAssertGreaterThan(pixel[1], 200)
        XCTAssertLessThan(pixel[0], 60)
    }

    private func resized(width: CGFloat, height: CGFloat) throws -> UIImage {
        let source = image(width: width, height: height) { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return try XCTUnwrap(
            RawdeaAvatar.jpegData(from: source).flatMap(UIImage.init(data:))
        )
    }

    private func image(
        width: CGFloat,
        height: CGFloat,
        draw: (UIGraphicsImageRendererContext) -> Void
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(
            size: CGSize(width: width, height: height), format: format
        ).image(actions: draw)
    }
}

/// Runs against local Supabase only, like `RawdeaProjectLabDataTests`.
/// Each test removes its files and accounts.
@MainActor
final class RawdeaAvatarDataTests: XCTestCase {

    @MainActor
    private struct Account {
        let id: UUID
        let client: SupabaseClient
        var profiles: ProfileService { ProfileService(client: client) }
        var files: StorageFileApi { client.storage.from(RawdeaAvatar.bucket) }
    }

    private var accounts: [Account] = []
    private var supabaseURL: URL!
    private var publishableKey = ""
    private var serviceKey = ""

    private let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8))
        .jpegData(withCompressionQuality: 0.8) { $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }

    override func setUpWithError() throws {

        guard let key = ProcessInfo.processInfo
            .environment["RAWDEA_LOCAL_SERVICE_KEY"], !key.isEmpty else {
            throw XCTSkip("Local service role key not provided.")
        }

        let url = try XCTUnwrap(
            (Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String)
                .flatMap(URL.init(string:))
        )

        guard url.host == "127.0.0.1" else {
            throw XCTSkip("These tests only run against local Supabase.")
        }

        serviceKey = key
        supabaseURL = url
        publishableKey = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "SUPABASE_KEY") as? String
        )
    }

    override func tearDown() async throws {

        for account in accounts {
            try? await account.profiles.deleteAvatarFile(userId: account.id)

            var request = URLRequest(
                url: supabaseURL.appending(path: "auth/v1/admin/users/\(account.id)")
            )
            request.httpMethod = "DELETE"
            request.setValue(serviceKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(serviceKey)", forHTTPHeaderField: "Authorization")

            let (_, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode

            // The deletion test removes its own account.
            XCTAssertTrue(
                status == 200 || status == 404,
                "Fixture account was not removed: \(account.id)"
            )
        }

        accounts = []
    }

    func testUploadReplaceAndRemove() async throws {

        let owner = try await makeAccount()

        let first = try await owner.profiles.uploadAvatar(jpeg)
        let firstURL = try XCTUnwrap(
            RawdeaAvatar.url(from: first.avatarUrl, server: supabaseURL)
        )
        let status = try await anonymousStatus(firstURL)
        XCTAssertEqual(status, 200, "Anyone can read a photo by its address")

        let second = try await owner.profiles.uploadAvatar(jpeg)
        XCTAssertNotEqual(second.avatarUrl, first.avatarUrl)

        let removed = try await owner.profiles.removeAvatar()
        XCTAssertNil(removed.avatarUrl)
        let files = try await owner.files.list(path: owner.id.uuidString.lowercased())
        XCTAssertTrue(files.isEmpty)
    }

    func testAnotherAccountCannotTouchThePhoto() async throws {

        let owner = try await makeAccount()
        let other = try await makeAccount()
        let saved = try await owner.profiles.uploadAvatar(jpeg)
        let path = RawdeaAvatar.path(for: owner.id)
        let url = try XCTUnwrap(
            RawdeaAvatar.url(from: saved.avatarUrl, server: supabaseURL)
        )
        let changed = Data(jpeg + [0])

        for upsert in [false, true] {
            await assertThrows("Another account cannot write the file") {
                _ = try await other.files.upload(
                    path, data: changed,
                    options: FileOptions(contentType: "image/jpeg", upsert: upsert)
                )
            }
        }
        await assertThrows("Nor add files to the folder") {
            _ = try await other.files.upload(
                "\(owner.id.uuidString.lowercased())/extra.jpg", data: changed,
                options: FileOptions(contentType: "image/jpeg")
            )
        }

        _ = try? await other.files.remove(paths: [path])
        let (data, _) = try await URLSession.shared.data(
            for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        )
        XCTAssertEqual(data, jpeg, "The file is unchanged and still there")

        let listed = try await other.files.list(path: owner.id.uuidString.lowercased())
        XCTAssertTrue(listed.isEmpty, "Others cannot list the folder")

        try await other.client.from("profiles")
            .update(["avatar_url": AnyJSON.null])
            .eq("id", value: owner.id)
            .execute()
        let unchanged = try await owner.profiles.fetchCurrentProfile()
        XCTAssertEqual(unchanged.avatarUrl, saved.avatarUrl)

        // Signed out.
        let anonymous = makeClient().storage.from(RawdeaAvatar.bucket)
        await assertThrows("Signed-out visitors cannot write") {
            _ = try await anonymous.upload(
                path, data: changed,
                options: FileOptions(contentType: "image/jpeg", upsert: true)
            )
        }
        let status = try await anonymousStatus(url)
        XCTAssertEqual(status, 200)
    }

    func testOnlyTheOwnJpegAndAddressAreAccepted() async throws {

        let owner = try await makeAccount()
        let folder = owner.id.uuidString.lowercased()

        await assertThrows("One file name only") {
            _ = try await owner.files.upload(
                "\(folder)/other.jpg", data: self.jpeg,
                options: FileOptions(contentType: "image/jpeg")
            )
        }
        await assertThrows("JPEG only") {
            _ = try await owner.files.upload(
                RawdeaAvatar.path(for: owner.id), data: Data("<html>".utf8),
                options: FileOptions(contentType: "text/html")
            )
        }
        await assertThrows("2 MB at most") {
            _ = try await owner.files.upload(
                RawdeaAvatar.path(for: owner.id), data: Data(count: 2_097_153),
                options: FileOptions(contentType: "image/jpeg")
            )
        }

        for address in [
            "https://elsewhere.example/tracker.png",
            "http://127.0.0.1:54321/storage/v1/object/public/avatars/\(UUID().uuidString.lowercased())/avatar.jpg"
        ] {
            await assertThrows("Only the account's own file: \(address)") {
                try await owner.client.from("profiles")
                    .update(["avatar_url": address])
                    .eq("id", value: owner.id)
                    .execute()
            }
        }
    }

    func testDeletingTheAccountRemovesThePhoto() async throws {

        let owner = try await makeAccount()
        let saved = try await owner.profiles.uploadAvatar(jpeg)
        let url = try XCTUnwrap(
            RawdeaAvatar.url(from: saved.avatarUrl, server: supabaseURL)
        )

        try await SafetyService(client: owner.client).deleteMyAccount()

        // The version keeps the earlier read out of any cache.
        let status = try await anonymousStatus(url.appending(queryItems: [
            URLQueryItem(name: "after", value: "deletion")
        ]))
        XCTAssertNotEqual(status, 200)
    }

    // MARK: - Helpers

    private func anonymousStatus(_ url: URL) async throws -> Int? {
        let (_, response) = try await URLSession.shared.data(
            for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        )
        return (response as? HTTPURLResponse)?.statusCode
    }

    private func makeAccount() async throws -> Account {
        let client = makeClient()
        let response = try await client.auth.signUp(
            email: "avatar-\(UUID().uuidString.lowercased())@example.test",
            password: UUID().uuidString
        )
        let account = Account(id: response.user.id, client: client)
        accounts.append(account)
        return account
    }

    // In-memory storage leaves the app's own session untouched.
    private func makeClient() -> SupabaseClient {
        SupabaseClient(
            supabaseURL: supabaseURL,
            supabaseKey: publishableKey,
            options: SupabaseClientOptions(
                auth: .init(storage: RawdeaMemoryAuthStorage())
            )
        )
    }

    private func assertThrows(
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ work: () async throws -> Void
    ) async {
        do {
            try await work()
            XCTFail(message, file: file, line: line)
        } catch {}
    }
}
