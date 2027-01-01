import Foundation

// Long work on the main thread in short pieces: between them the scene and the fingers get their turn.
@MainActor
final class Pace {
    private static let slice = Duration.milliseconds(7)
    private var start = ContinuousClock.now

    func rest() async throws {
        guard ContinuousClock.now - start > Self.slice else { return }
        try await Task.sleep(for: .milliseconds(1))
        start = .now
    }
}
