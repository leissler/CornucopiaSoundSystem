import Foundation
import PaulincheEngine

/// One slot in an AU effect chain — shared between the effect-chain bake
/// sheet (story A) and the post-instrument chain in the AU instrument import
/// assistant (story B).
struct AUEffectSlot: Identifiable {
    let id = UUID()
    var descriptor: AudioUnitDescriptor
    var instance: AudioUnitInstance
    var isBypassed = false
}

extension [AUEffectSlot] {
    var activeInstances: [AudioUnitInstance] {
        filter { !$0.isBypassed }.map(\.instance)
    }
}
