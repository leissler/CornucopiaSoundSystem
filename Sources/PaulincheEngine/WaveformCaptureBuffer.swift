import Foundation

/// Lock-guarded stereo ring buffer feeding the oscilloscope. The audio
/// callback takes the lock only with `try()` and skips capture while the UI
/// or a reset owns it, so scope capture can never block realtime audio.
/// Resetting and reading use the same lock because Swift Array storage cannot
/// be accessed concurrently while it is being mutated.
public final class WaveformCaptureBuffer: @unchecked Sendable {
    private let capacity: Int
    private var ringBuffer: [Float]
    private var writeFrame = 0
    private let lock = NSLock()

    public init(capacity: Int = 2048) {
        self.capacity = capacity
        self.ringBuffer = Array(repeating: 0, count: capacity * 2)
    }

    /// Audio-thread entry: true when capture is possible this render cycle.
    /// Balance every successful call with `endCapture()`.
    func beginCapture() -> Bool {
        lock.try()
    }

    func endCapture() {
        lock.unlock()
    }

    /// Audio-thread-only write; the caller must hold the capture lock via a
    /// successful `beginCapture()`.
    func write(left: Float, right: Float) {
        let index = (writeFrame % capacity) * 2
        ringBuffer[index] = left
        ringBuffer[index + 1] = right
        writeFrame += 1
    }

    public func reset() {
        lock.lock()
        for index in ringBuffer.indices {
            ringBuffer[index] = 0
        }
        writeFrame = 0
        lock.unlock()
    }

    /// Returns the most recent `frameCount` stereo frames as interleaved
    /// `[left, right, left, right, ...]`. Safe to call from any thread.
    public func snapshot(frameCount: Int) -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        let availableFrames = min(writeFrame, capacity)
        let actualCount = min(frameCount, availableFrames)
        guard actualCount > 0 else { return [] }
        var result = [Float](repeating: 0, count: actualCount * 2)
        let startFrame = writeFrame - actualCount
        for frame in 0..<actualCount {
            let sourceIndex = ((startFrame + frame) % capacity) * 2
            result[frame * 2] = ringBuffer[sourceIndex]
            result[frame * 2 + 1] = ringBuffer[sourceIndex + 1]
        }
        return result
    }
}
