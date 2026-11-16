import XCTest
@testable import PaulincheCore

final class SongModelTests: XCTestCase {
    func testDefaultSongHasFourChannelPattern() {
        let song = PaulincheSong()

        XCTAssertEqual(song.orders.count, 1)
        XCTAssertEqual(song.patterns.count, 1)
        XCTAssertEqual(song.patterns[0].rows.count, PaulincheConstants.defaultPatternRows)
        XCTAssertEqual(song.patterns[0].rows[0].cells.count, PaulincheConstants.channelCount)
    }

    func testOrderEntryRepeatCountRoundTripsAndClamps() throws {
        let entry = OrderEntry(patternID: 3, repeatCount: 4)
        let decoded = try JSONDecoder().decode(OrderEntry.self, from: JSONEncoder().encode(entry))
        XCTAssertEqual(decoded.repeatCount, 4)
        XCTAssertEqual(decoded.patternID, 3)
        // Never below one.
        XCTAssertEqual(OrderEntry(patternID: 0, repeatCount: 0).repeatCount, 1)
    }

    func testOrderEntryDecodesLegacyJSONWithoutRepeatCountAsOne() throws {
        let legacy = Data(#"{"patternID":2}"#.utf8)
        let decoded = try JSONDecoder().decode(OrderEntry.self, from: legacy)
        XCTAssertEqual(decoded.patternID, 2)
        XCTAssertEqual(decoded.repeatCount, 1)
    }

    func testNoteRoundTripFromMIDI() throws {
        let note = try XCTUnwrap(Note(midiNote: 60))

        XCTAssertEqual(note.pitchClass, .c)
        XCTAssertEqual(note.octave, 4)
        XCTAssertEqual(note.midiNote, 60)
        XCTAssertEqual(note.trackerName, "C-4")
    }

    func testPatternCellResolvesTrackerVolumeUsingPlaybackPrecedence() {
        XCTAssertEqual(PatternCell(volume: 0).explicitTrackerVolume, 0)
        XCTAssertEqual(
            PatternCell(effect: EffectCommand(code: "C", argument: 0x20)).explicitTrackerVolume,
            32
        )
        XCTAssertEqual(
            PatternCell(volume: 12, effect: EffectCommand(code: "C", argument: 0x20)).explicitTrackerVolume,
            12
        )
        XCTAssertNil(PatternCell().explicitTrackerVolume)
        XCTAssertEqual(PatternCell().resolvedTrackerVolume(defaultVolume: 48), 48)
    }

    func testProjectCodecRoundTripsSong() throws {
        var song = PaulincheSong(title: "Codec Test")
        song.instruments.append(.wavetable(WavetableInstrument(name: "Pulse Lead")))
        song.patterns[0].rows[4].cells[0].effect = .preciseTonePortamento(rate: 0.26)

        let data = try PaulincheProjectCodec.encode(song)
        let decoded = try PaulincheProjectCodec.decode(data)

        XCTAssertEqual(decoded, song)
        XCTAssertEqual(
            decoded.patterns[0].rows[4].cells[0].effect?.exactTonePortamentoRate ?? 0,
            0.26,
            accuracy: 0.000_001
        )
        XCTAssertEqual(decoded.patterns[0].rows[4].cells[0].effect?.argument, 0x61)
    }

    func testPreciseGlideVisibleArgumentRecoversRateWithoutMetadata() {
        let generated = EffectCommand.preciseTonePortamento(rate: 0.325)
        let metadataFree = EffectCommand(code: generated.code, argument: generated.argument)

        XCTAssertEqual(generated.argument, 0x65)
        XCTAssertEqual(metadataFree.tonePortamentoRate ?? 0, 0.328_125, accuracy: 0.000_001)
        XCTAssertLessThan(abs((metadataFree.tonePortamentoRate ?? 0) - 0.325), 0.004)
    }

    func testNativeRhythmicGateMapsSubstepsOntoTrackerTicks() {
        let effect = EffectCommand.rhythmicGate(multiplier: 4, mask: 0b1010)

        XCTAssertEqual(effect.code, EffectCommand.rhythmicGateCode)
        XCTAssertEqual(effect.argument, 0x4A)
        XCTAssertEqual(effect.rhythmicGateMultiplier, 4)
        XCTAssertEqual(effect.rhythmicGateMask, 0b1010)
        XCTAssertEqual(
            (0..<6).map { effect.rhythmicGateIsOpen(tick: $0, rowTickCount: 6) },
            [false, false, true, false, false, true]
        )
    }

    func testNativeNoteOffStoresOCSReleaseTicks() {
        let effect = EffectCommand.nativeNoteOff(releaseSeconds: 0.2)

        XCTAssertEqual(effect.code, EffectCommand.nativeNoteOffCode)
        XCTAssertEqual(effect.argument, 10)
        XCTAssertTrue(effect.isNativeNoteOff)
    }

    func testEditableEffectCodesIncludeNativeMnemonics() {
        XCTAssertEqual(EffectCommand.editableCodes.prefix(16), Array("0123456789ABCDEF").map(String.init)[...])
        XCTAssertEqual(EffectCommand.editableCodeIndex(for: "g"), 16)
        XCTAssertEqual(EffectCommand.editableCodeIndex(for: "H"), 17)
        XCTAssertEqual(EffectCommand.editableCodeIndex(for: "i"), 18)
        XCTAssertNil(EffectCommand.editableCodeIndex(for: "J"))
    }

    func testProjectCodecRestoresEarlyMetadataFreeGeneratedGlide() throws {
        var song = PaulincheSong(speed: 6)
        let source = Note(.c, octave: 5)
        let destination = Note(.aSharp, octave: 4)
        song.patterns[0].rows[31].cells[2] = PatternCell(note: source, instrument: 5)
        song.patterns[0].rows[55].cells[2] = PatternCell(
            note: destination,
            effect: EffectCommand(code: EffectCommand.preciseTonePortamentoCode, argument: 1),
            amigaPeriod: destination.amigaPeriod
        )
        for row in 56..<63 {
            song.patterns[0].rows[row].cells[2].effect = EffectCommand(
                code: EffectCommand.preciseTonePortamentoCode,
                argument: 0
            )
        }
        song.patterns[0].rows[63].cells[2] = PatternCell(
            note: destination,
            instrument: 5,
            effect: EffectCommand(code: "3", argument: 0)
        )

        let decoded = try PaulincheProjectCodec.decode(PaulincheProjectCodec.encode(song))
        let expectedRate = 0.325

        XCTAssertEqual(decoded.patterns[0].rows[55].cells[2].effect?.argument, 0x65)
        XCTAssertEqual(
            decoded.patterns[0].rows[55].cells[2].effect?.exactTonePortamentoRate ?? 0,
            expectedRate,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            decoded.patterns[0].rows[62].cells[2].effect?.exactTonePortamentoRate ?? 0,
            expectedRate,
            accuracy: 0.000_001
        )
        XCTAssertNil(decoded.patterns[0].rows[63].cells[2].effect?.exactTonePortamentoRate)
    }

    func testProjectCodecRoundTripsGroove() throws {
        let song = PaulincheSong(title: "Groove Test", groove: [7, 5])

        let data = try PaulincheProjectCodec.encode(song)
        let decoded = try PaulincheProjectCodec.decode(data)

        XCTAssertEqual(decoded.groove, [7, 5])
        XCTAssertEqual(decoded, song)
    }

    func testProjectCodecRoundTripsPlaybackMode() throws {
        let song = PaulincheSong(title: "MOD Fixture", playbackMode: .modCompatible)

        let data = try PaulincheProjectCodec.encode(song)
        let decoded = try PaulincheProjectCodec.decode(data)

        XCTAssertEqual(decoded.playbackMode, .modCompatible)
        XCTAssertEqual(decoded, song)
    }

    func testSongWithoutGrooveKeyDecodesAsEmpty() throws {
        // Projects written before groove existed must still load.
        let json = Data("""
        {
          "title": "Old Song",
          "channelCount": 4,
          "tempo": 125,
          "speed": 6,
          "orders": [{ "patternID": 0 }],
          "patterns": [],
          "instruments": []
        }
        """.utf8)

        let song = try JSONDecoder().decode(PaulincheSong.self, from: json)

        XCTAssertTrue(song.groove.isEmpty)
    }

    func testSongWithoutPlaybackModeKeyDecodesAsNative() throws {
        let json = Data("""
        {
          "title": "Old Song",
          "channelCount": 4,
          "tempo": 125,
          "speed": 6,
          "orders": [{ "patternID": 0 }],
          "patterns": [],
          "instruments": []
        }
        """.utf8)

        let song = try JSONDecoder().decode(PaulincheSong.self, from: json)

        XCTAssertEqual(song.playbackMode, .paulincheNative)
    }

    func testPlaybackStateDecodesOlderPayloadWithoutMetronomeFlag() throws {
        let data = Data("""
        {
          "isPlaying": false,
          "isRecording": true,
          "isLooping": true,
          "mutedChannels": [1],
          "soloedChannels": []
        }
        """.utf8)

        let playback = try JSONDecoder().decode(PlaybackState.self, from: data)

        XCTAssertTrue(playback.isRecording)
        XCTAssertFalse(playback.isPaused)
        XCTAssertEqual(playback.loopMode, .arrangement)
        XCTAssertFalse(playback.isMetronomeEnabled)
        XCTAssertEqual(playback.mutedChannels, [1])
    }
}
