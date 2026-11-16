import Dispatch
import Synchronization
import XCTest
@testable import PaulincheEngine

final class RealtimeCommandQueueTests: XCTestCase {
    func testConcurrentProducersAndConsumerPreserveEveryCommandInProducerOrder() {
        let producerCount = 4
        let commandsPerProducer = 1_000
        let expectedCount = producerCount * commandsPerProducer
        let queue = RealtimeCommandQueue<Int>(capacity: 8_192)
        let failedPushes = Atomic<Int>(0)
        let producers = DispatchGroup()

        for producer in 0..<producerCount {
            producers.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                for sequence in 0..<commandsPerProducer {
                    if !queue.push(producer * commandsPerProducer + sequence) {
                        failedPushes.add(1, ordering: .relaxed)
                    }
                }
                producers.leave()
            }
        }

        var received: [Int] = []
        received.reserveCapacity(expectedCount)
        while received.count < expectedCount {
            if let command = queue.pop() {
                received.append(command)
            }
        }
        producers.wait()

        XCTAssertEqual(failedPushes.load(ordering: .relaxed), 0)
        XCTAssertEqual(Set(received).count, expectedCount)
        var lastSequence = [Int](repeating: -1, count: producerCount)
        for command in received {
            let producer = command / commandsPerProducer
            let sequence = command % commandsPerProducer
            XCTAssertGreaterThan(sequence, lastSequence[producer])
            lastSequence[producer] = sequence
        }
    }
}
