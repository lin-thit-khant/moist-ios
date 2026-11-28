import XCTest
@testable import Rawdea

final class SafetyInboxViewModelTests: XCTestCase {

    @MainActor
    func testSwitchingStatusWhileLoadingPreservesNewestResults() async {
        let openStarted = expectation(description: "Open requests started loading")
        let openRequest = makeRequest(status: .open)
        let resolvedRequest = makeRequest(status: .resolved)
        var finishOpen: CheckedContinuation<[ModerationSafetyRequest], Never>?
        let viewModel = SafetyInboxViewModel { status in
            if status == .open {
                return await withCheckedContinuation { continuation in
                    finishOpen = continuation
                    openStarted.fulfill()
                }
            }
            return [resolvedRequest]
        }

        let openLoad = Task { await viewModel.load(status: .open) }
        await fulfillment(of: [openStarted], timeout: 2)

        await viewModel.load(status: .resolved)
        XCTAssertFalse(viewModel.isLoading)
        XCTAssertEqual(viewModel.requests.map(\.id), [resolvedRequest.id])

        finishOpen?.resume(returning: [openRequest])
        await openLoad.value
        XCTAssertEqual(viewModel.requests.map(\.id), [resolvedRequest.id])
        XCTAssertNil(viewModel.errorMessage)
    }

    private func makeRequest(status: SafetyInboxStatus) -> ModerationSafetyRequest {
        ModerationSafetyRequest(
            id: UUID(),
            requesterId: UUID(),
            kind: "support",
            message: "A test support request",
            status: status.rawValue,
            response: nil,
            createdAt: Date(),
            respondedAt: nil
        )
    }
}
