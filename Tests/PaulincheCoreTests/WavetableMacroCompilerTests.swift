import XCTest
@testable import PaulincheCore

final class WavetableMacroCompilerTests: XCTestCase {
    func testStaticInstrumentCompilesToStaticMacro() {
        let instrument = WavetableInstrument(name: "Static Pulse")

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertTrue(macro.isStatic)
        XCTAssertEqual(macro.entries.count, 1)
        XCTAssertEqual(macro.entries[0].periodScale, WavetableTickMacro.Entry.unityPeriodScale)
        XCTAssertEqual(macro.entries[0].volumeScale, WavetableTickMacro.Entry.unityVolumeScale)
    }

    func testTimbreSweepWalksTheBankOneWay() {
        let instrument = WavetableInstrument(
            name: "Sweep",
            frameCount: 16,
            timbre: WavetableTimbre(
                filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 1, cutoffEnd: 0.08, resonance: 0.5)
            ),
            synthProgram: WavetableSynthProgram(
                timbreSweep: WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 0.5)
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertFalse(macro.isStatic)
        XCTAssertEqual(macro.entries.first?.frameIndex, 0)
        // 0.5 s sweep = 25 ticks; the loop segment holds the end position.
        XCTAssertEqual(macro.loopStart, 25)
        XCTAssertEqual(macro.entries.last?.frameIndex, 15)
        let indices = macro.entries.map(\.frameIndex)
        XCTAssertEqual(indices, indices.sorted(), "one-way sweep must be monotonic")
    }

    func testBankStartVarianceMovesSweepStartButStillConvergesOnEnd() {
        let instrument = WavetableInstrument(
            name: "Varied Sweep",
            frameCount: 16,
            synthProgram: WavetableSynthProgram(
                timbreSweep: WavetableTimbreSweep(
                    isEnabled: true,
                    startPosition: 0.25,
                    endPosition: 0.75,
                    duration: 1
                )
            )
        )

        let nominalStart = WavetableMacroCompiler.frameIndex(for: instrument, seconds: 0)
        let variedStart = WavetableMacroCompiler.frameIndex(
            for: instrument,
            seconds: 0,
            bankStartOffsetFrames: 3
        )
        let nominalEnd = WavetableMacroCompiler.frameIndex(for: instrument, seconds: 1)
        let variedEnd = WavetableMacroCompiler.frameIndex(
            for: instrument,
            seconds: 1,
            bankStartOffsetFrames: 3
        )

        XCTAssertEqual(nominalStart, 4)
        XCTAssertEqual(variedStart, 7)
        XCTAssertEqual(variedEnd, nominalEnd)
    }

    func testFrameScanPhaseVarianceAndBankStartAreIndependent() {
        let instrument = WavetableInstrument(
            name: "Varied Scan",
            waveform: .custom,
            frameCount: 16,
            frameSize: 16,
            frames: Array(repeating: 0, count: 16 * 16),
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(
                    isEnabled: true,
                    shape: .triangle,
                    rate: 1,
                    depthFrames: 12
                )
            )
        )

        XCTAssertEqual(WavetableMacroCompiler.frameIndex(for: instrument, seconds: 0), 0)
        XCTAssertEqual(
            WavetableMacroCompiler.frameIndex(for: instrument, seconds: 0, bankStartOffsetFrames: 3),
            3
        )
        XCTAssertEqual(
            WavetableMacroCompiler.frameIndex(for: instrument, seconds: 0, frameScanPhaseOffsetCycles: 0.5),
            12
        )
        XCTAssertEqual(
            WavetableMacroCompiler.frameIndex(
                for: instrument,
                seconds: 0,
                bankStartOffsetFrames: 3,
                frameScanPhaseOffsetCycles: 0.5
            ),
            15
        )
    }

    /// The regression this decimation exists for: a slow ride used to be cut
    /// at the table limit and jumped at the seam. Now the entries are held
    /// several ticks so the whole cycle fits and the frame index steps.
    func testSlowSweepRidesItsWholeCycleWithoutASeamJump() {
        var instrument = WavetableInstrument(name: "Slow", waveform: .pulse, frameCount: 16)
        instrument.synthProgram.timbreSweep = WavetableTimbreSweep(
            isEnabled: true,
            startPosition: 0,
            endPosition: 1,
            duration: 3,
            loopMode: .pingPong
        )
        let macro = WavetableMacroCompiler.compile(instrument)
        XCTAssertGreaterThan(macro.ticksPerEntry, 1)

        let cycleTicks = Int(2 * 3 * WavetableMacroCompiler.tickRate)
        let spannedTicks = macro.entries.count * macro.ticksPerEntry
        XCTAssertGreaterThanOrEqual(spannedTicks, cycleTicks, "the loop must carry a whole there-and-back ride")

        let frames = (0..<(cycleTicks * 2)).map { tick in
            macro.entries[macro.entryIndex(atTick: tick, anchorTick: nil)].frameIndex
        }
        let worstStep = zip(frames, frames.dropFirst()).map { abs($1 - $0) }.max() ?? 0
        XCTAssertLessThanOrEqual(worstStep, 1, "a ping-pong ride never jumps, not even at the wrap")
        XCTAssertEqual(frames.max(), instrument.frameCount - 1, "the ride still reaches the end position")
    }

    func testSlowHoldSweepStillReachesItsEndPosition() {
        var instrument = WavetableInstrument(name: "Slow Hold", waveform: .pulse, frameCount: 16)
        instrument.synthProgram.timbreSweep = WavetableTimbreSweep(
            isEnabled: true,
            startPosition: 0,
            endPosition: 1,
            duration: 6,
            loopMode: .holdEnd
        )
        let macro = WavetableMacroCompiler.compile(instrument)
        let atEnd = macro.entries[macro.entryIndex(atTick: Int(6 * WavetableMacroCompiler.tickRate), anchorTick: nil)]
        XCTAssertEqual(atEnd.frameIndex, instrument.frameCount - 1, "the ride used to freeze before reaching End")
    }

    func testOrdinaryModulationKeepsFullTickResolution() {
        var instrument = WavetableInstrument(name: "Fast", waveform: .pulse, frameCount: 16)
        instrument.synthProgram.timbreSweep = WavetableTimbreSweep(
            isEnabled: true,
            startPosition: 0,
            endPosition: 1,
            duration: 0.5,
            loopMode: .pingPong
        )
        XCTAssertEqual(WavetableMacroCompiler.compile(instrument).ticksPerEntry, 1)
    }

    func testTimbreSweepPingPongRidesBackAndForthForever() {
        let instrument = WavetableInstrument(
            name: "PingPongSweep",
            frameCount: 16,
            timbre: WavetableTimbre(
                filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 1, cutoffEnd: 0.08, resonance: 0.5)
            ),
            synthProgram: WavetableSynthProgram(
                timbreSweep: WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 0.5, loopMode: .pingPong)
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertFalse(macro.isStatic)
        // No held one-shot phase — the ride is periodic from tick 0, one full
        // there-and-back cycle (2 * 0.5 s) sized into the loop segment.
        XCTAssertEqual(macro.loopStart, 0)
        XCTAssertEqual(macro.entries.count, 50)
        XCTAssertEqual(macro.entries[0].frameIndex, 0)
        XCTAssertEqual(macro.entries[25].frameIndex, 15, "halfway through the cycle the ride peaks at End")
        XCTAssertLessThan(macro.entries[49].frameIndex, 15, "the ride is already heading back toward Start")
        // Wrapping past the compiled entries must land back at the start of
        // the cycle, not jump — this is what distinguishes ping-pong from a hard restart.
        XCTAssertEqual(macro.entry(atTick: 50).frameIndex, macro.entries[0].frameIndex)
    }

    func testTimbreSweepRepeatingJumpsBackToStartForever() {
        let instrument = WavetableInstrument(
            name: "RepeatingSweep",
            frameCount: 16,
            timbre: WavetableTimbre(
                filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 1, cutoffEnd: 0.08, resonance: 0.5)
            ),
            synthProgram: WavetableSynthProgram(
                timbreSweep: WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 0.5, loopMode: .repeating)
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertFalse(macro.isStatic)
        XCTAssertEqual(macro.loopStart, 0)
        XCTAssertEqual(macro.entries.count, 25, "0.5 s ride = 25 ticks; the loop segment is one full ride, not a there-and-back")
        XCTAssertEqual(macro.entries[0].frameIndex, 0)
        let lastFrame = macro.entries.last?.frameIndex ?? 0
        XCTAssertGreaterThan(lastFrame, 0, "the ride should have almost reached End before wrapping")
        // Unlike ping-pong, the loop seam is a hard cut back to Start.
        XCTAssertEqual(macro.entry(atTick: 25).frameIndex, 0)
        XCTAssertLessThan(macro.entry(atTick: 25).frameIndex, lastFrame)
    }

    func testPWMDrivesBankForSawNotJustPulse() {
        var instrument = WavetableInstrument(
            name: "SawPWM",
            waveform: .saw,
            frameCount: 8,
            synthProgram: WavetableSynthProgram(
                pwm: WavetablePWMModulation(isEnabled: true, shape: .triangle, rate: 2, depth: 0.3)
            )
        )
        instrument.frames = WavetableEditor.regeneratedFrames(for: instrument)

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertFalse(macro.isStatic)
        let indices = Set(macro.entries.map(\.frameIndex))
        XCTAssertGreaterThan(indices.count, 1, "PWM on a saw should scan more than one bank frame")
    }

    func testAmplitudeEnvelopeReachesSustainInLoopSegment() {
        let instrument = WavetableInstrument(
            name: "Perc",
            synthProgram: WavetableSynthProgram(
                amplitudeEnvelope: WavetableAmplitudeEnvelope(isEnabled: true, attack: 0, decay: 0.2, sustain: 0.25)
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertEqual(macro.entries.first?.volumeScale, 64)
        XCTAssertEqual(macro.entries.last?.volumeScale, 16)
        XCTAssertEqual(macro.entry(atTick: 500).volumeScale, 16, "loop must hold sustain")
    }

    func testPitchEnvelopeStartsOnEntryZero() {
        let instrument = WavetableInstrument(
            name: "Kick",
            synthProgram: WavetableSynthProgram(
                pitchEnvelope: WavetablePitchEnvelope(isEnabled: true, startSemitones: 12, endSemitones: 0, duration: 0.12)
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        // +12 st halves the period: scale 128 in 8.8 fixed point.
        XCTAssertEqual(macro.entries[0].periodScale, 128)
        XCTAssertEqual(macro.entries.last?.periodScale, WavetableTickMacro.Entry.unityPeriodScale)
    }

    func testVibratoLoopsOverOneLFOPeriod() {
        let instrument = WavetableInstrument(
            name: "Lead",
            synthProgram: WavetableSynthProgram(
                vibrato: WavetablePitchModulation(isEnabled: true, shape: .sine, rate: 5, depthSemitones: 0.5)
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertEqual(macro.loopStart, 0)
        XCTAssertEqual(macro.entries.count, 10, "5 Hz LFO = 10 ticks at 50 Hz")
        XCTAssertTrue(macro.entries.contains { $0.periodScale < 256 })
        XCTAssertTrue(macro.entries.contains { $0.periodScale > 256 })
    }

    func testVibratoDelayHoldsThenFadeInRampsDepthBeforeTheLoop() {
        let instrument = WavetableInstrument(
            name: "Blooming Vibrato",
            synthProgram: WavetableSynthProgram(
                vibrato: WavetablePitchModulation(
                    isEnabled: true,
                    shape: .square,
                    rate: 1,
                    depthSemitones: 12,
                    delayDuration: 0.1,
                    fadeInDuration: 0.2
                )
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertEqual(macro.loopStart, 15)
        XCTAssertEqual(macro.entries[0].periodScale, 256)
        XCTAssertEqual(macro.entries[5].periodScale, 256)
        XCTAssertEqual(macro.entries[10].periodScale, 181)
        XCTAssertEqual(macro.entries[15].periodScale, 128)
    }

    func testTremoloDelayHoldsThenFadeInRampsDepthBeforeTheLoop() {
        let instrument = WavetableInstrument(
            name: "Blooming Tremolo",
            synthProgram: WavetableSynthProgram(
                tremolo: WavetableTremoloModulation(
                    isEnabled: true,
                    shape: .square,
                    rate: 1,
                    depth: 1,
                    delayDuration: 0.1,
                    fadeInDuration: 0.2
                )
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertEqual(macro.loopStart, 15)
        XCTAssertEqual(macro.entries[0].volumeScale, 64)
        XCTAssertEqual(macro.entries[5].volumeScale, 64)
        XCTAssertEqual(macro.entries[10].volumeScale, 32)
        XCTAssertEqual(macro.entries[15].volumeScale, 0)
    }

    func testPWMDelayAndFadeInRampAroundTheBaseDuty() {
        var instrument = WavetableInstrument(
            name: "Blooming PWM",
            waveform: .pulse,
            frameCount: 9,
            duty: 0.5,
            synthProgram: WavetableSynthProgram(
                pwm: WavetablePWMModulation(
                    isEnabled: true,
                    shape: .square,
                    rate: 1,
                    depth: 0.4,
                    delayDuration: 0.1,
                    fadeInDuration: 0.1
                )
            )
        )
        instrument.frames = WavetableEditor.regeneratedFrames(for: instrument)

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertEqual(macro.loopStart, 10)
        XCTAssertEqual(macro.entries[0].frameIndex, 4)
        XCTAssertEqual(macro.entries[5].frameIndex, 4)
        XCTAssertEqual(macro.entries[7].frameIndex, 6)
        XCTAssertEqual(macro.entries[10].frameIndex, 8)
    }

    func testFrameScanDelayAndFadeInRampFromTheBaseFrame() {
        let instrument = WavetableInstrument(
            name: "Blooming Frame Scan",
            waveform: .custom,
            frameCount: 9,
            frameSize: 16,
            frames: Array(repeating: 0, count: 9 * 16),
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(
                    isEnabled: true,
                    shape: .square,
                    rate: 1,
                    depthFrames: 8,
                    delayDuration: 0.1,
                    fadeInDuration: 0.1
                )
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertEqual(macro.loopStart, 10)
        XCTAssertEqual(macro.entries[0].frameIndex, 0)
        XCTAssertEqual(macro.entries[5].frameIndex, 0)
        XCTAssertEqual(macro.entries[7].frameIndex, 3)
        XCTAssertEqual(macro.entries[10].frameIndex, 8)
    }

    func testLFOPhaseKeepsRunningUnderDelay() {
        let delayed = WavetableInstrument(
            name: "Delayed Phase",
            synthProgram: WavetableSynthProgram(
                vibrato: WavetablePitchModulation(
                    isEnabled: true,
                    shape: .saw,
                    rate: 2,
                    depthSemitones: 12,
                    delayDuration: 0.1
                )
            )
        )
        var immediate = delayed
        immediate.synthProgram.vibrato.delayDuration = 0

        let delayedMacro = WavetableMacroCompiler.compile(delayed)
        let immediateMacro = WavetableMacroCompiler.compile(immediate)

        XCTAssertEqual(delayedMacro.loopStart, 5)
        XCTAssertEqual(delayedMacro.entries[4].periodScale, 256)
        XCTAssertEqual(delayedMacro.entries[5].periodScale, immediateMacro.entries[5].periodScale)
        XCTAssertNotEqual(delayedMacro.entries[5].periodScale, immediateMacro.entries[0].periodScale)
    }

    func testMaximumOnsetKeepsACompleteSlowLFOLoopSegment() {
        let instrument = WavetableInstrument(
            name: "Long Onset",
            synthProgram: WavetableSynthProgram(
                vibrato: WavetablePitchModulation(
                    isEnabled: true,
                    shape: .sine,
                    rate: WavetableMacroCompiler.tickRate / 128,
                    depthSemitones: 0.5,
                    delayDuration: WavetableModulationOnset.maximumDelayDuration,
                    fadeInDuration: WavetableModulationOnset.maximumFadeInDuration
                )
            )
        )

        let macro = WavetableMacroCompiler.compile(instrument)

        XCTAssertEqual(macro.loopStart, 150)
        XCTAssertEqual(macro.entries.count - macro.loopStart, 128)
        XCTAssertLessThanOrEqual(macro.entries.count, WavetableMacroCompiler.maxEntries)
    }

    func testEntryLookupWrapsIntoLoopSegment() {
        let macro = WavetableTickMacro(
            entries: [
                WavetableTickMacro.Entry(frameIndex: 0, periodScale: 256, volumeScale: 64),
                WavetableTickMacro.Entry(frameIndex: 1, periodScale: 256, volumeScale: 64),
                WavetableTickMacro.Entry(frameIndex: 2, periodScale: 256, volumeScale: 64),
            ],
            loopStart: 1
        )

        XCTAssertEqual(macro.entry(atTick: 0).frameIndex, 0)
        XCTAssertEqual(macro.entry(atTick: 2).frameIndex, 2)
        XCTAssertEqual(macro.entry(atTick: 3).frameIndex, 1)
        XCTAssertEqual(macro.entry(atTick: 4).frameIndex, 2)
        XCTAssertEqual(macro.entry(atTick: 5).frameIndex, 1)
    }

    func testMacroCacheReturnsRecompiledMacroAfterEdit() {
        var instrument = WavetableInstrument(
            name: "Edited",
            synthProgram: WavetableSynthProgram(
                tremolo: WavetableTremoloModulation(isEnabled: true, rate: 4, depth: 0.5)
            )
        )
        let first = WavetableMacroCache.shared.macro(for: instrument)

        instrument.synthProgram.tremolo.isEnabled = false
        let second = WavetableMacroCache.shared.macro(for: instrument)

        XCTAssertFalse(first.isStatic)
        XCTAssertTrue(second.isStatic)
    }
}
