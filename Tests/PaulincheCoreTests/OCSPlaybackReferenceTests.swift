import Foundation
import Testing
@testable import PaulincheCore

@Suite("OCS playback reference")
struct OCSPlaybackReferenceTests {
    @Test("constant volume keeps logical and chip-visible levels separate")
    func constantVolumeGain() throws {
        let fixture = try #require(OCSPlayerParityFixtures.all().first)
        let trace = OCSPlaybackReferencePlayer.traceOnePass(song: fixture.song)
        let first = try #require(trace.ticks.first)
        let channel = try #require(first.channels.first)

        #expect(channel.baseVolume == 48)
        #expect(channel.instrumentGain == 32)
        #expect(channel.effectiveVolume == 24)
        #expect(channel.triggered)
    }

    @Test("precise glide inherits wavetable tuning")
    func preciseGlideTuning() throws {
        let fixture = try #require(
            OCSPlayerParityFixtures.all().first { $0.id == "parity-02-precise-glide" }
        )
        let trace = OCSPlaybackReferencePlayer.traceOnePass(song: fixture.song)
        let glideStart = try #require(
            trace.ticks.first { $0.localRow == 1 && $0.tick == 0 }
        )
        let channel = try #require(glideStart.channels.first)
        let untunedDestination = Note(.g, octave: 3).amigaPeriod
        let effect = try #require(
            fixture.song.patterns[0].rows[1].cells[0].effect
        )
        let rate = try #require(effect.tonePortamentoRate)
        guard case let .wavetable(wavetable) = fixture.song.instruments[0] else {
            Issue.record("Expected wavetable glide fixture")
            return
        }
        let expectedSpeed = UInt32(
            (rate * pow(2.0, -wavetable.tuningSemitones / 12.0) * 65_536)
                .rounded(.up)
        )

        #expect(channel.preciseGlideTargetPeriod != untunedDestination)
        #expect(channel.preciseGlideSpeed == expectedSpeed)
    }

    @Test("legato tie retargets on tick 0 without a trigger")
    func legatoTie() throws {
        let sample = SampleInstrument(
            name: "Loop",
            metadata: SampleMetadata(frameCount: 64, sampleRate: 16_574, channelCount: 1),
            frames: (0..<64).map { Float(sin(Double($0) / 6.0)) },
            loop: SampleLoop(startFrame: 0, endFrame: 64)
        )
        var song = PaulincheSong(tempo: 125, speed: 4)
        song.instruments = [.sample(sample)]
        song.patterns[0].rows[0].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0, volume: 64)
        song.patterns[0].rows[1].cells[0] = PatternCell(note: Note(.g, octave: 3), effect: .legato())
        let trace = OCSPlaybackReferencePlayer.traceOnePass(song: song)
        let tie = try #require(trace.ticks.first { $0.localRow == 1 && $0.tick == 0 })
        let channel = try #require(tie.channels.first)

        #expect(channel.basePeriod == Note(.g, octave: 3).amigaPeriod)
        #expect(channel.effectivePeriod == Note(.g, octave: 3).amigaPeriod)
        #expect(!channel.triggered)
    }

    @Test("rhythmic gate preserves processed open volume")
    func rhythmicGateOpenVolume() throws {
        let fixture = try #require(
            OCSPlayerParityFixtures.all().first { $0.id == "parity-03-rhythmic-gate" }
        )
        let trace = OCSPlaybackReferencePlayer.traceOnePass(song: fixture.song)
        let closed = try #require(
            trace.ticks.first {
                $0.localRow == 1 && $0.channels[0].gateSubstep == 1
            }
        )
        let reopened = try #require(
            trace.ticks.first {
                $0.localRow == 1
                    && $0.channels[0].gateSubstep == 2
                    && $0.channels[0].gateOpen
            }
        )

        #expect(closed.channels[0].effectiveVolume == 0)
        #expect(reopened.channels[0].effectiveVolume == 20)
    }

    @Test("pattern vibrato composes with wavetable pitch and continues through 400 and 6xy")
    func patternAndWavetableVibrato() throws {
        let fixture = try #require(
            OCSPlayerParityFixtures.all().first {
                $0.id == "parity-11-pattern-wavetable-vibrato"
            }
        )
        let trace = OCSPlaybackReferencePlayer.traceOnePass(song: fixture.song)
        let initial = try #require(trace.ticks.first { $0.localRow == 0 && $0.tick == 0 })
        let active = try #require(trace.ticks.first { $0.localRow == 1 && $0.tick == 2 })
        let combined = trace.ticks.filter { $0.localRow == 4 && $0.tick > 0 }
        let slideStart = try #require(trace.ticks.first { $0.localRow == 4 && $0.tick == 0 })
        let retrigger = try #require(trace.ticks.first { $0.localRow == 6 && $0.tick == 0 })

        #expect(initial.channels[0].effectivePeriod == initial.channels[0].basePeriod)
        #expect(active.channels[0].effectivePeriod != active.channels[0].basePeriod)
        #expect(combined.contains {
            $0.channels[0].effectivePeriod != $0.channels[0].basePeriod
        })
        #expect(combined.last?.channels[0].baseVolume ?? 64 < slideStart.channels[0].baseVolume)
        #expect(retrigger.channels[0].triggered)
        #expect(retrigger.channels[0].effectivePeriod == retrigger.channels[0].basePeriod)
    }

    @Test("hybrid macros wait for the pitched prelude and restart on retrigger", arguments: [32, 64])
    func hybridPreludeTiming(targetFrameSize: Int) throws {
        var patch = WavetableInstrument(name: "Hybrid drum", frameSize: 64)
        patch.synthProgram.amplitudeEnvelope = WavetableAmplitudeEnvelope(
            isEnabled: true, decay: 0.10, sustain: 0)
        patch.synthProgram.pitchEnvelope = WavetablePitchEnvelope(
            isEnabled: true, startSemitones: 12, endSemitones: 0, duration: 0.10)
        patch.attack = WavetableAttack(
            name: "24 ms strike",
            metadata: SampleMetadata(frameCount: 529, sampleRate: 22_050, channelCount: 1),
            frames: Array(repeating: 0.25, count: 529), rootNote: Note(.c, octave: 4))
        var pattern = Pattern(id: 0, name: "Hybrid", rowCount: 4, channelCount: 1)
        pattern.rows[0].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 48)
        pattern.rows[1].cells[0] = PatternCell(note: Note(.c, octave: 3), instrument: 0, volume: 48)
        pattern.rows[3].cells[0] = PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 48)
        let song = PaulincheSong(title: "Hybrid timing", channelCount: 1, speed: 5,
                                 orders: [OrderEntry(patternID: 0)], patterns: [pattern],
                                 instruments: [.wavetable(patch)])
        let trace = OCSPlaybackReferencePlayer.traceOnePass(
            song: song, wavetableLayouts: [0: OCSWavetableExportLayout(
                sourceFrameSize: 64, targetFrameSize: targetFrameSize)])
        // 24 ms needs two PAL ticks. One octave down doubles it to 48 ms,
        // requiring three. Reducing the bank preserves both durations.
        for (row, delay) in [(0, 2), (1, 3), (3, 2)] {
            let ticks = trace.ticks.filter { $0.localRow == row }
            for tick in ticks.prefix(delay) {
                #expect(tick.channels[0].macroPosition == nil)
                #expect(tick.channels[0].frameByteOffset == nil)
                #expect(tick.channels[0].effectivePeriod == tick.channels[0].basePeriod)
                #expect(tick.channels[0].effectiveVolume == 48)
            }
            #expect(ticks[delay].channels[0].macroPosition == 0)
            #expect(ticks[delay].channels[0].frameByteOffset == 0)
            #expect(ticks[delay].channels[0].effectivePeriod < ticks[delay].channels[0].basePeriod)
        }
    }
}
