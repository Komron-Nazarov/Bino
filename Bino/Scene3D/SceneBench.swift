#if DEBUG
import Foundation

// -bench 60 turns the house or walks through the flat for a minute and writes a line every ten seconds.
@MainActor
final class SceneBench {
    private let duration: Double
    private var frames: [Double] = [], work: [Double] = [], lines = ["second\tfps\tworst 1% fps\tlongest ms\tscene ms\tscene max\tgpu ms\tgpu 99%\tscale\theat\tMB"]
    private var total = 0.0

    init?() {
        duration = UserDefaults.standard.double(forKey: "bench")
        if duration == 0 { return nil }
    }

    func count(_ seconds: Double, work time: Double, _ scene: SceneController) {
        guard scene.isShown, total < duration else { return }
        frames.append(seconds)
        work.append(time)
        guard frames.reduce(0, +) >= 10 else { return }
        let all = frames.reduce(0, +), slow = frames.sorted(by: >).prefix(max(1, frames.count / 100)), gpu = scene.effects.takeDrawing().sorted()
        total += all
        let numbers = [
            Double(frames.count) / all, Double(slow.count) / slow.reduce(0, +), slow[0] * 1_000, work.reduce(0, +) / Double(work.count), work.max() ?? 0,
            gpu.isEmpty ? 0 : gpu.reduce(0, +) / Double(gpu.count) * 1_000, gpu.isEmpty ? 0 : gpu[gpu.count * 99 / 100] * 1_000, scene.renderScale
        ].map { String(format: "%.2f", $0) }
        lines.append(([String(Int(total))] + numbers + [String(ProcessInfo.processInfo.thermalState.rawValue), String(SceneLoad.memory)]).joined(separator: "\t"))
        (frames, work) = ([], [])
        try? lines.joined(separator: "\n").write(to: .documentsDirectory.appending(path: "bench.tsv"), atomically: true, encoding: .utf8)
    }
}
#endif
