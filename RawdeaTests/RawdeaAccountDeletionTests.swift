//
//  RawdeaAccountDeletionTests.swift
//  Rawdea
//
//  Local Supabase only, with `supabase functions serve` running. Each test
//  makes its own accounts and removes whatever the test did not delete.
//
//  Skipped unless the local service role key is passed in, for cleanup:
//  TEST_RUNNER_RAWDEA_LOCAL_SERVICE_KEY=<key> xcodebuild test ...
//

import Supabase
import XCTest
@testable import Rawdea

@MainActor
final class RawdeaAccountDeletionTests: XCTestCase {

    private var userIds: [UUID] = []
    private var supabaseURL: URL!
    private var publishableKey = ""
    private var serviceKey = ""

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

        for id in userIds {
            _ = try await admin("DELETE", "storage/v1/object/avatars", body: [
                "prefixes": ["\(id.uuidString.lowercased())/avatar.jpg"]
            ])
            let status = try await admin("DELETE", "auth/v1/admin/users/\(id)")
            // 404: the test already deleted it.
            XCTAssertTrue([200, 404].contains(status), "Fixture left behind: \(id)")
        }

        userIds = []
    }

    func testDeletionRemovesThePhotoAndTheAccount() async throws {

        let leaving = try await makeClient()
        let staying = try await makeClient()
        let photo = try await uploadPhoto(leaving)
        let other = try await uploadPhoto(staying)

        try await SafetyService(client: leaving).deleteMyAccount()

        let gone = try await publicStatus(photo)
        XCTAssertNotEqual(gone, 200, "The photo file is still served")
        let kept = try await publicStatus(other)
        XCTAssertEqual(kept, 200, "Another account's photo was touched")

        let leavingStatus = try await admin("GET", "auth/v1/admin/users/\(userIds[0])")
        XCTAssertEqual(leavingStatus, 404)
        let stayingStatus = try await admin("GET", "auth/v1/admin/users/\(userIds[1])")
        XCTAssertEqual(stayingStatus, 200)
    }

    func testDeletionWorksWithoutAPhoto() async throws {

        let client = try await makeClient()

        try await SafetyService(client: client).deleteMyAccount()

        let status = try await admin("GET", "auth/v1/admin/users/\(userIds[0])")
        XCTAssertEqual(status, 404)

        // A retry after a lost reply reports success, not a failure.
        try await SafetyService(client: client).deleteMyAccount()
    }

    func testDatabaseRefusesWhileThePhotoExists() async throws {

        let client = try await makeClient()
        let photo = try await uploadPhoto(client)

        do {
            try await client
                .rpc("rawdea_delete_my_account", params: ["p_confirmation": "DELETE"])
                .execute()
            XCTFail("The account was deleted with its photo still stored")
        } catch {
            XCTAssertTrue("\(error)".contains("profile photo"), "\(error)")
        }

        let status = try await publicStatus(photo)
        XCTAssertEqual(status, 200)
    }

    func testFunctionRefusesWithoutConfirmationAndKeepsThePhoto() async throws {

        let client = try await makeClient()
        let photo = try await uploadPhoto(client)

        do {
            try await client.functions.invoke(
                "delete-account",
                options: FunctionInvokeOptions(body: ["confirmation": "delete"])
            )
            XCTFail("Accepted without DELETE")
        } catch FunctionsError.httpError(let code, _) {
            XCTAssertEqual(code, 400)
        }

        let status = try await publicStatus(photo)
        XCTAssertEqual(status, 200)
    }

    func testFunctionRefusesASignedOutCaller() async throws {

        do {
            try await anonymousClient().functions.invoke(
                "delete-account",
                options: FunctionInvokeOptions(body: ["confirmation": "DELETE"])
            )
            XCTFail("Accepted a signed-out caller")
        } catch FunctionsError.httpError(let code, _) {
            XCTAssertEqual(code, 401)
        }
    }

    func testOnlyExactDELETEConfirms() {
        XCTAssertTrue(DeleteAccountView.isConfirmed("DELETE"))
        for text in ["", "delete", "DELETE ", "DELET"] {
            XCTAssertFalse(DeleteAccountView.isConfirmed(text), text)
        }
    }

    // MARK: - Fixtures

    private func anonymousClient() -> SupabaseClient {
        SupabaseClient(
            supabaseURL: supabaseURL,
            supabaseKey: publishableKey,
            options: SupabaseClientOptions(
                auth: .init(storage: RawdeaMemoryAuthStorage())
            )
        )
    }

    private func makeClient() async throws -> SupabaseClient {
        let client = anonymousClient()
        let response = try await client.auth.signUp(
            email: "\(UUID().uuidString.lowercased())@deletion-fixture.invalid",
            password: "Fixture-\(UUID().uuidString)"
        )
        userIds.append(response.user.id)
        return client
    }

    /// Returns the photo's public address.
    private func uploadPhoto(_ client: SupabaseClient) async throws -> URL {
        let id = try await client.auth.session.user.id
        let path = "\(id.uuidString.lowercased())/avatar.jpg"
        let files = client.storage.from("avatars")
        try await files.upload(
            path,
            data: Data([0xFF, 0xD8, 0xFF, 0xD9]),
            options: FileOptions(contentType: "image/jpeg")
        )
        return try files.getPublicURL(path: path)
    }

    private func publicStatus(_ url: URL) async throws -> Int {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (_, response) = try await URLSession.shared.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }

    private func admin(
        _ method: String,
        _ path: String,
        body: [String: [String]]? = nil
    ) async throws -> Int {
        var request = URLRequest(url: supabaseURL.appending(path: path))
        request.httpMethod = method
        request.setValue(serviceKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(serviceKey)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (_, response) = try await URLSession.shared.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }
}
