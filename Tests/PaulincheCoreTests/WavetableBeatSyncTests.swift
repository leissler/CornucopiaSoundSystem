import XCTest
@testable import PaulincheCore

final class WavetableBeatSyncTests: XCTestCase {
    func testBeatPeriodResolvesToExactTickRate() {
        var instrument = WavetableInstrument(name: "Sync", waveform: .pulse, frameCount: 8)
        instrument.synthProgram.pwm.isEnabled = true
        instrument.synthProgram.pwm.beatSyncPeriod = 2

        // Speed 6, 4 rows per beat: one beat is 24 ticks, two beats are 48 —
        // independent of the BPM tempo.
        let ticksPerBeat = PlaybackTiming.ticksPerBeat(baseSpeed: 6, groove: [])
        XCTAssertEqual(ticksPerBeat, 24)

        let resolved = instrument.resolvingBeatSyncedRates(ticksPerBeat: ticksPerBeat)
        XCTAssertEqual(resolved.synthProgram.pwm.rate, 50.0 / 48.0, accuracy: 1e-12)
        XCTAssertNil(resolved.synthProgram.pwm.beatSyncPeriod)
        XCTAssertEqual(resolved.id, instrument.id)
    }

    func testFreeRatesPassThroughUnchanged() {
        var instrument = WavetableInstrument(name: "Free", waveform: .pulse)
        instrument.synthProgram.vibrato.rate = 5.4
        XCTAssertFalse(instrument.hasBeatSyncedRates)

        let resolved = instrument.resolvingBeatSyncedRates(ticksPerBeat: 24)
        XCTAssertEqual(resolved, instrument)
    }

    func testGrooveUsesAverageRowLength() {
        // [6,7] averages 6.5 ticks per row -> 26 ticks per beat.
        XCTAssertEqual(PlaybackTiming.ticksPerBeat(baseSpeed: 6, groove: [6, 7]), 26)
    }

    func testAllFourModulatorsResolve() {
        var instrument = WavetableInstrument(name: "All", waveform: .pulse, frameCount: 8)
        instrument.synthProgram.pwm.beatSyncPeriod = 1
        instrument.synthProgram.vibrato.beatSyncPeriod = 0.25
        instrument.synthProgram.tremolo.beatSyncPeriod = 0.5
        instrument.synthProgram.frameScan.beatSyncPeriod = 4
        instrument.synthProgram.pwm.delayDuration = 0.1
        instrument.synthProgram.pwm.fadeInDuration = 0.2
        instrument.synthProgram.vibrato.delayDuration = 0.15
        instrument.synthProgram.vibrato.fadeInDuration = 0.25
        instrument.synthProgram.tremolo.delayDuration = 0.2
        instrument.synthProgram.tremolo.fadeInDuration = 0.3
        instrument.synthProgram.frameScan.delayDuration = 0.25
        instrument.synthProgram.frameScan.fadeInDuration = 0.35

        let resolved = instrument.resolvingBeatSyncedRates(ticksPerBeat: 24)
        XCTAssertEqual(resolved.synthProgram.pwm.rate, 50.0 / 24.0, accuracy: 1e-12)
        XCTAssertEqual(resolved.synthProgram.vibrato.rate, 50.0 / 6.0, accuracy: 1e-12)
        XCTAssertEqual(resolved.synthProgram.tremolo.rate, 50.0 / 12.0, accuracy: 1e-12)
        XCTAssertEqual(resolved.synthProgram.frameScan.rate, 50.0 / 96.0, accuracy: 1e-12)
        XCTAssertEqual(resolved.synthProgram.pwm.delayDuration, 0.1)
        XCTAssertEqual(resolved.synthProgram.pwm.fadeInDuration, 0.2)
        XCTAssertEqual(resolved.synthProgram.vibrato.delayDuration, 0.15)
        XCTAssertEqual(resolved.synthProgram.vibrato.fadeInDuration, 0.25)
        XCTAssertEqual(resolved.synthProgram.tremolo.delayDuration, 0.2)
        XCTAssertEqual(resolved.synthProgram.tremolo.fadeInDuration, 0.3)
        XCTAssertEqual(resolved.synthProgram.frameScan.delayDuration, 0.25)
        XCTAssertEqual(resolved.synthProgram.frameScan.fadeInDuration, 0.35)
        XCTAssertFalse(resolved.hasBeatSyncedRates)
    }

    func testTimbreSweepBeatDurationResolvesToSeconds() {
        var instrument = WavetableInstrument(name: "Sweep", waveform: .pulse, frameCount: 8)
        instrument.synthProgram.timbreSweep.isEnabled = true
        instrument.synthProgram.timbreSweep.beatSyncDuration = 2
        XCTAssertTrue(instrument.hasBeatSyncedRates, "the sweep alone must trigger resolution")

        // Speed 6, 4 rows per beat: one beat is 24 ticks, so a two-beat ride
        // is 48 ticks — 0.96 s on the 50 Hz grid.
        let ticksPerBeat = PlaybackTiming.ticksPerBeat(baseSpeed: 6, groove: [])
        let resolved = instrument.resolvingBeatSyncedRates(ticksPerBeat: ticksPerBeat)
        XCTAssertEqual(resolved.synthProgram.timbreSweep.duration, 0.96, accuracy: 1e-12)
        XCTAssertNil(resolved.synthProgram.timbreSweep.beatSyncDuration)
        XCTAssertFalse(resolved.hasBeatSyncedRates)
    }

    func testTimbreSweepBeatDurationFollowsSpeedNotTempo() {
        var sweep = WavetableTimbreSweep(isEnabled: true, beatSyncDuration: 1)
        // Halving the speed halves the tick count of a beat, so the same
        // musical length becomes half the seconds.
        let fast = sweep.effectiveDuration(ticksPerBeat: PlaybackTiming.ticksPerBeat(baseSpeed: 3, groove: []))
        let slow = sweep.effectiveDuration(ticksPerBeat: PlaybackTiming.ticksPerBeat(baseSpeed: 6, groove: []))
        XCTAssertEqual(slow, fast * 2, accuracy: 1e-12)

        // A long ride may exceed the editor's free-duration slider range.
        sweep.beatSyncDuration = 16
        let long = sweep.effectiveDuration(ticksPerBeat: PlaybackTiming.ticksPerBeat(baseSpeed: 6, groove: []))
        XCTAssertGreaterThan(long, WavetableTimbreSweep.maximumFreeDuration)
        sweep.resolveBeatSync(ticksPerBeat: PlaybackTiming.ticksPerBeat(baseSpeed: 6, groove: []))
        XCTAssertEqual(sweep.duration, long, accuracy: 1e-12, "resolution must not clip a long musical ride")
    }

    func testFreeTimbreSweepDurationPassesThroughUntouched() {
        var instrument = WavetableInstrument(name: "Free Sweep", waveform: .pulse, frameCount: 8)
        instrument.synthProgram.timbreSweep.isEnabled = true
        instrument.synthProgram.timbreSweep.duration = 0.4
        XCTAssertFalse(instrument.hasBeatSyncedRates)
        XCTAssertEqual(instrument.resolvingBeatSyncedRates(ticksPerBeat: 24), instrument)
    }

    func testTimbreSweepBeatDurationRoundtripsAndOldPayloadsDecodeFree() throws {
        var sweep = WavetableTimbreSweep(isEnabled: true, duration: 0.75)
        sweep.beatSyncDuration = 1.5
        let decoded = try JSONDecoder().decode(
            WavetableTimbreSweep.self,
            from: JSONEncoder().encode(sweep)
        )
        XCTAssertEqual(decoded, sweep)

        let legacy = Data("""
        {"isEnabled": true, "startPosition": 1.0, "endPosition": 0.0, "duration": 0.5, "loopMode": "holdEnd"}
        """.utf8)
        let old = try JSONDecoder().decode(WavetableTimbreSweep.self, from: legacy)
        XCTAssertNil(old.beatSyncDuration)
        XCTAssertEqual(old.duration, 0.5)
    }

    func testBeatSyncPeriodRoundtripsAndOldPayloadsDecodeFree() throws {
        var instrument = WavetableInstrument(name: "Persist", waveform: .pulse)
        instrument.synthProgram.pwm.beatSyncPeriod = 2
        instrument.synthProgram.tremolo.beatSyncPeriod = 0.5

        let decoded = try JSONDecoder().decode(
            WavetableInstrument.self,
            from: JSONEncoder().encode(instrument)
        )
        XCTAssertEqual(decoded, instrument)

        let legacy = Data("""
        {"isEnabled": true, "shape": "sine", "rate": 2.0, "depth": 0.2}
        """.utf8)
        let pwm = try JSONDecoder().decode(WavetablePWMModulation.self, from: legacy)
        XCTAssertNil(pwm.beatSyncPeriod)
    }

    func testLoopAnchorLocksWrappedLookupsToTheGrid() {
        // 4 one-shot entries + a 6-entry loop with distinct frame indices.
        let entries = (0..<10).map {
            WavetableTickMacro.Entry(frameIndex: $0, periodScale: 256, volumeScale: 64)
        }
        let macro = WavetableTickMacro(entries: entries, loopStart: 4)

        // One-shot part and pre-wrap ticks are anchor-independent.
        for tick in 0..<10 {
            XCTAssertEqual(macro.entry(atTick: tick, anchorTick: 17).frameIndex, tick)
        }

        // Unanchored wrap: classic per-voice cycle.
        XCTAssertEqual(macro.entry(atTick: 10, anchorTick: nil).frameIndex, 4)

        // Anchored wrap: the loop entry depends only on grid time
        // (anchor + tick), so voices triggered at different grid ticks read
        // the same entry at the same musical moment.
        for tick in 10..<40 {
            let anchorA = 12
            let anchorB = 30  // differs by 18 = 3 loop lengths
            XCTAssertEqual(
                macro.entry(atTick: tick, anchorTick: anchorA).frameIndex,
                macro.entry(atTick: tick, anchorTick: anchorB).frameIndex
            )
            let gridPhase = ((anchorA + tick - 4) % 6 + 6) % 6
            XCTAssertEqual(macro.entry(atTick: tick, anchorTick: anchorA).frameIndex, 4 + gridPhase)
        }

        // An anchor that is a loop-length multiple matches the classic cycle.
        for tick in 10..<30 {
            XCTAssertEqual(
                macro.entry(atTick: tick, anchorTick: 6).frameIndex,
                macro.entry(atTick: tick, anchorTick: nil).frameIndex
            )
        }
    }

    func testSampleInstrumentsPassResolutionUntouched() {
        let sample = Instrument.sample(SampleInstrument(
            name: "Drum",
            metadata: SampleMetadata(frameCount: 2, sampleRate: 8_000, channelCount: 1),
            frames: [0, 0.5]
        ))
        XCTAssertEqual(sample.resolvingBeatSyncedRates(ticksPerBeat: 24), sample)
    }
}
