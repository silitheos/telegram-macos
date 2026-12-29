import EntertainmentUI
import Foundation
import LoomRenderer
import PlatformServices

final class EngineFrames: LoomFrameSource, FrameSourceSink {
    private let source: FrameSourceProviding
    private let lock = NSLock()
    private var opens: [String: @Sendable (LoomFrameInfo?) -> Void] = [:]
    private var requests: [UInt64: (key: String, reply: @Sendable (LoomFrameBytes?) -> Void)] = [:]
    private var last: UInt64 = 0

    private init(_ source: FrameSourceProviding) { self.source = source }

    static func install() {
        guard ProcessInfo.processInfo.environment["TG_PANEL_FRAMES"] != nil, let source = FrameSource.shared else { return }
        let frames = EngineFrames(source)
        source.attach(frames)
        LoomFrames.source = frames
        PickerFrames.install(source)
    }

    func open(_ key: String, reply: @escaping @Sendable (LoomFrameInfo?) -> Void) {
        lock.withLock { opens[key] = reply }
        source.open(key)
    }

    func frames(_ key: String, first: Int, count: Int, step: Int, width: Int, height: Int, reply: @escaping @Sendable (LoomFrameBytes?) -> Void) {
        let request = lock.withLock {
            last += 1
            requests[last] = (key, reply)
            return last
        }
        source.frames(request, key: key, first: first, count: count, step: step, width: Int32(width), height: Int32(height))
    }

    func close(_ key: String) {
        lock.withLock {
            opens[key] = nil
            requests = requests.filter { $0.value.key != key }
        }
        source.close(key)
    }

    func opened(_ key: String, info: FrameSourceInfo) {
        let shown = info.frames.map { LoomFrameInfo(width: Int(info.width), height: Int(info.height), frames: $0, rate: Int(info.rate), tintable: info.tintable) }
        lock.withLock { opens.removeValue(forKey: key) }?(shown)
    }

    func openFailed(_ key: String, reason: FrameSourceFailure) { lock.withLock { opens.removeValue(forKey: key) }?(nil) }

    func frames(_ request: UInt64, pixels: FrameSourcePixels) {
        lock.withLock { requests.removeValue(forKey: request) }?.reply(LoomFrameBytes(rowBytes: pixels.rowBytes, data: Array(pixels.bytes)))
    }

    func framesFailed(_ request: UInt64, reason: FrameSourceFailure) { lock.withLock { requests.removeValue(forKey: request) }?.reply(nil) }
}
