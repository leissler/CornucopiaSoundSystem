import Foundation
import Synchronization

/// A bounded multi-producer, single-consumer ring buffer for realtime control
/// messages. Producers are serialized by a lock, but the audio-thread consumer
/// never locks, allocates, or waits.
///
/// Safety invariant: a slot is written only after the consumer has published
/// its read index, and is read only after the producer has release-published
/// its write index. There must be exactly one consumer.
final class RealtimeCommandQueue<Element>: @unchecked Sendable {
    private let capacity: Int
    private let mask: Int
    private let storage: UnsafeMutablePointer<Element?>
    private let readIndex = Atomic<Int>(0)
    private let writeIndex = Atomic<Int>(0)
    private let producerLock = NSLock()

    init(capacity: Int) {
        precondition(capacity > 0 && capacity.isPowerOfTwo)
        self.capacity = capacity
        mask = capacity - 1
        storage = .allocate(capacity: capacity)
        storage.initialize(repeating: nil, count: capacity)
    }

    deinit {
        storage.deinitialize(count: capacity)
        storage.deallocate()
    }

    /// Producer-side operation. Returns false rather than growing the queue.
    func push(_ element: consuming Element) -> Bool {
        producerLock.lock()
        defer { producerLock.unlock() }

        let write = writeIndex.load(ordering: .relaxed)
        let read = readIndex.load(ordering: .acquiring)
        guard write - read < capacity else { return false }

        storage.advanced(by: write & mask).pointee = consume element
        writeIndex.store(write + 1, ordering: .releasing)
        return true
    }

    /// Consumer-side operation. This is the only queue method permitted on the
    /// realtime thread.
    func pop() -> Element? {
        let read = readIndex.load(ordering: .relaxed)
        let write = writeIndex.load(ordering: .acquiring)
        guard read != write else { return nil }

        let slot = storage.advanced(by: read & mask)
        let element = slot.move()
        slot.initialize(to: nil)
        readIndex.store(read + 1, ordering: .releasing)
        return element
    }

    /// Setup/teardown-side reset. The consumer must already be stopped.
    func reset() {
        producerLock.lock()
        defer { producerLock.unlock() }

        var read = readIndex.load(ordering: .relaxed)
        let write = writeIndex.load(ordering: .relaxed)
        while read != write {
            let slot = storage.advanced(by: read & mask)
            slot.pointee = nil
            read += 1
        }
        readIndex.store(0, ordering: .relaxed)
        writeIndex.store(0, ordering: .relaxed)
    }
}

private extension Int {
    var isPowerOfTwo: Bool {
        self > 0 && (self & (self - 1)) == 0
    }
}
