import XCTest
@testable import PaulincheCore

final class TargetLabTests: XCTestCase {
    func testOCSChannelLimitBlocksCompilationWithoutChangingTheSong() {
        for channels in [1, 4, 5, 7, 30] {
            let song = PaulincheSong(channelCount: channels, patterns: [Pattern(id: 0, channelCount: channels)])
            for profile in TargetProfile.standardProfiles {
                let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: profile)
                XCTAssertEqual(result.preparedSong, song)
                if channels > 4 {
                    XCTAssertNil(result.package)
                    XCTAssertEqual(result.report.status, .fail)
                    XCTAssertTrue(result.report.findings.contains {
                        $0.severity == .error && $0.subject == "OCS channel limit"
                    })
                } else {
                    XCTAssertNotNil(result.package)
                    XCTAssertFalse(result.report.findings.contains { $0.subject == "OCS channel limit" })
                }
            }
        }
    }

    func testSequenceLoopsUseResolvedBeatPeriodsAndCountMacroRAM() {
        var wave = WavetableInstrument(name: "Long loop", frameCount: 8, frameSize: 32)
        wave.synthProgram.pwm = .init(isEnabled: true, rate: 50, depth: 0.2, beatSyncPeriod: 16)
        wave.synthProgram.stepSequence = .init(isEnabled: true, ticksPerStep: 7,
            steps: (0..<31).map { .init(id: $0, pitch: $0 % 12, volume: 48) })
        var song = makeSong(instrument: .wavetable(wave), note: Note(.c, octave: 2))
        let resolved = wave.resolvingBeatSyncedRates(ticksPerBeat: PlaybackTiming.ticksPerBeat(baseSpeed: song.speed, groove: song.groove))
        let count = WavetableMacroCompiler.sequenceEntryCount(for: resolved)
        XCTAssertGreaterThan(count, WavetableMacroCompiler.maxOCSSequenceEntries)
        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)
        XCTAssertTrue(report.findings.contains { $0.severity == .error && $0.message.contains("entries; OCS") })
        wave.synthProgram.stepSequence.isEnabled = false
        song.instruments[0] = .wavetable(wave)
        let without = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)
        XCTAssertEqual(report.memory.songDataBytes - without.memory.songDataBytes, 8 + count * 6)
    }

    func testRasterBudgetKeepsTwentyLineTargetAndThirtyLineCeiling() throws {
        XCTAssertEqual(TargetProfile.amiga500OCSPAL512K.playerRasterLineBudget, 20)

        var profile = TargetProfile(
            id: "oversized",
            title: "Oversized",
            videoStandard: .pal,
            chipRAMBytes: 512 * 1_024,
            playerRasterLineBudget: 99,
            safeMaxSampleRate: 31_389,
            warningSampleRate: 22_000
        )
        XCTAssertEqual(profile.playerRasterLineBudget, 30)

        profile.playerRasterLineBudget = 21
        XCTAssertEqual(profile.playerRasterLineBudget, 21)

        let encoded = try JSONEncoder().encode(profile)
        let json = try XCTUnwrap(String(data: encoded, encoding: .utf8))
            .replacingOccurrences(of: "\"playerRasterLineBudget\":21", with: "\"playerRasterLineBudget\":200")
        let decoded = try JSONDecoder().decode(TargetProfile.self, from: XCTUnwrap(json.data(using: .utf8)))
        XCTAssertEqual(decoded.playerRasterLineBudget, 30)
    }

    func testExceedingPreferredBudgetIsAWarningBelowHardCeiling() throws {
        let sample = makeSample(sampleRate: 11_025, rootNote: Note(.c, octave: 4))
        let song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 4))
        var profile = TargetProfile.amiga500OCSPAL512K
        profile.playerRasterLineBudget = 3

        let report = TargetLabAnalyzer.analyze(song: song, profile: profile)

        XCTAssertGreaterThan(report.cpu.worstRasterLines, profile.playerRasterLineBudget)
        XCTAssertLessThan(report.cpu.worstRasterLines, TargetProfile.hardMaximumPlayerRasterLines)
        XCTAssertEqual(report.findings.first { $0.subject == "CPU" }?.severity, .warning)
        XCTAssertEqual(report.status, .warning)
    }

    func testRootNoteSampleUnderWarningLimitPasses() throws {
        let sample = makeSample(sampleRate: 18_000, rootNote: Note(.c, octave: 4))
        let song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 4))

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .ok)
        XCTAssertEqual(report.instruments[0].mode, .liveSample)
        XCTAssertEqual(try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate), 18_000, accuracy: 1)
        XCTAssertTrue(report.findings.isEmpty)
    }

    func testHighPlayedNoteFailsSampleRateLimit() throws {
        let sample = makeSample(sampleRate: 22_050, rootNote: Note(.c, octave: 4))
        let song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 5))

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .fail)
        XCTAssertEqual(try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate), 44_100, accuracy: 1)
        let finding = try XCTUnwrap(report.findings.first)
        XCTAssertEqual(finding.severity, .error)
        XCTAssertTrue(finding.message.contains("OCS PAL safe limit"))
    }

    func testWarningRangeIsReportedBeforeHardLimit() throws {
        let sample = makeSample(sampleRate: 24_000, rootNote: Note(.c, octave: 4))
        let song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 4))

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .warning)
        XCTAssertEqual(try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate), 24_000, accuracy: 1)
        let finding = try XCTUnwrap(report.findings.first)
        XCTAssertEqual(finding.severity, .warning)
    }

    func testArpeggioPeakContributesToEffectiveSampleRate() throws {
        let sample = makeSample(sampleRate: 18_000, rootNote: Note(.c, octave: 4))
        var song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 4))
        song.patterns[0].rows[0].cells[0].effect = EffectCommand(code: "0", argument: 0x0c)

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .fail)
        XCTAssertEqual(try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate), 36_000, accuracy: 1)
    }

    func testImportedMODPeriodUsesPaulaRate() throws {
        let sample = makeSample(
            sampleRate: 44_100,
            rootNote: Note(.c, octave: 4),
            source: SampleSource(kind: .importedMOD)
        )
        var song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 4))
        song.patterns[0].rows[0].cells[0].amigaPeriod = 428

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .ok)
        XCTAssertEqual(try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate), 8_287, accuracy: 1)
    }

    func testImportedMODMinimumProTrackerPeriodDoesNotWarn() throws {
        let sample = makeSample(
            sampleRate: 44_100,
            rootNote: Note(.c, octave: 4),
            source: SampleSource(kind: .importedMOD)
        )
        var song = makeSong(instrument: .sample(sample), note: Note(.b, octave: 3))
        song.patterns[0].rows[0].cells[0].amigaPeriod = 113

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .ok)
        XCTAssertEqual(try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate), 31_388, accuracy: 1)
        XCTAssertTrue(report.findings.isEmpty)
    }

    func testImportedMODArpeggioDoesNotCreateSyntheticResampleFailure() throws {
        let sample = makeSample(
            sampleRate: 44_100,
            rootNote: Note(.c, octave: 4),
            source: SampleSource(kind: .importedMOD)
        )
        var song = makeSong(instrument: .sample(sample), note: Note(.b, octave: 3))
        song.patterns[0].rows[0].cells[0].amigaPeriod = 113
        song.patterns[0].rows[0].cells[0].effect = EffectCommand(code: "0", argument: 0x0c)

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .ok)
        XCTAssertEqual(try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate), 31_388, accuracy: 1)
        XCTAssertTrue(report.findings.isEmpty)
    }

    func testChipStyleFrameScanPlaysAsQuantizedLiveMacro() {
        let wavetable = WavetableInstrument(
            name: "Chip Scan",
            frameCount: 8,
            synthProgram: WavetableSynthProgram(
                frameScan: WavetableFrameScanModulation(isEnabled: true)
            )
        )
        let song = makeSong(instrument: .wavetable(wavetable), note: Note(.c, octave: 4))

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .ok)
        XCTAssertEqual(report.instruments[0].mode, .quantizedLiveMacro)
    }

    func testStaticPulseIsLiveMacroCandidate() {
        let wavetable = WavetableInstrument(name: "Pulse")
        let song = makeSong(instrument: .wavetable(wavetable), note: Note(.c, octave: 4))

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .ok)
        XCTAssertEqual(report.instruments[0].mode, .liveMacro)
    }

    func testHighWavetableNoteGetsTargetFrameReductionWithoutMutatingSong() throws {
        let wavetable = WavetableInstrument(
            name: "High Pulse",
            waveform: .pulse,
            frameSize: 64
        )
        let song = makeSong(
            instrument: .wavetable(wavetable),
            note: Note(.c, octave: 5)
        )

        let preflight = TargetLabAnalyzer.analyze(
            song: song,
            profile: .amiga500OCSPAL512K
        )
        let result = TargetLabCompiler.compileWithAutoFixes(
            song: song,
            profile: .amiga500OCSPAL512K
        )

        XCTAssertEqual(preflight.status, .warning)
        XCTAssertGreaterThan(
            try XCTUnwrap(preflight.instruments[0].maxEffectiveSampleRate),
            TargetProfile.amiga500OCSPAL512K.safeMaxSampleRate
        )
        let fix = try XCTUnwrap(result.autoFixes.first)
        XCTAssertEqual(fix.kind, .reducedWavetableFrameSize)
        XCTAssertEqual(fix.sourceFrameCount, 64)
        XCTAssertEqual(fix.targetFrameCount, 32)
        XCTAssertLessThanOrEqual(
            fix.targetSampleRate,
            TargetProfile.amiga500OCSPAL512K.safeMaxSampleRate
        )
        let asset = try XCTUnwrap(result.package?.sampleAssets.first)
        XCTAssertEqual(asset.wavetableLayout?.sourceFrameSize, 64)
        XCTAssertEqual(asset.wavetableLayout?.targetFrameSize, 32)
        XCTAssertEqual(asset.wavetableLayout?.periodScale, 2)

        guard case let .wavetable(prepared) = result.preparedSong.instruments[0],
              case let .wavetable(original) = song.instruments[0]
        else {
            return XCTFail("Expected wavetable instruments")
        }
        XCTAssertEqual(prepared.frameSize, 64)
        XCTAssertEqual(prepared.frames, original.frames)
    }

    func testWavetableRateUsesActualFrameSize() throws {
        let wavetable = WavetableInstrument(
            name: "Compact Pulse",
            waveform: .pulse,
            frameSize: 16
        )
        let song = makeSong(
            instrument: .wavetable(wavetable),
            note: Note(.c, octave: 4)
        )

        let report = TargetLabAnalyzer.analyze(
            song: song,
            profile: .amiga500OCSPAL512K
        )

        XCTAssertEqual(report.status, .ok)
        XCTAssertEqual(
            try XCTUnwrap(report.instruments[0].maxEffectiveSampleRate),
            TargetProfile.amiga500OCSPAL512K.videoStandard.paulaClock
                / Double(Note(.c, octave: 4).amigaPeriod)
                / 4,
            accuracy: 1
        )
    }

    func testChipRAMLimitFailsSmallProfile() {
        let sample = makeSample(
            sampleRate: 11_025,
            rootNote: Note(.c, octave: 4),
            frameCount: 520_000
        )
        let song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 4))

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.status, .fail)
        XCTAssertTrue(report.findings.contains { $0.subject == "Chip RAM" && $0.severity == .error })
    }

    func testCompilerMapsSampleInstrumentToSampleAsset() {
        let sample = makeSample(sampleRate: 11_025, rootNote: Note(.c, octave: 4), frameCount: 512)
        let song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 4))

        let package = TargetLabCompiler.compile(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(package.instruments.count, 1)
        XCTAssertEqual(package.sampleAssets.count, 1)
        XCTAssertEqual(package.instruments[0].sampleAssetID, sample.id)
        XCTAssertEqual(package.sampleAssets[0].role, .liveSample)
        XCTAssertEqual(package.sampleAssets[0].byteCount, 512)
    }

    func testCompilerAutoFixResamplesPackageCopyWithoutMutatingOriginal() throws {
        let sample = makeSample(sampleRate: 22_050, rootNote: Note(.c, octave: 4), frameCount: 1_000)
        let song = makeSong(instrument: .sample(sample), note: Note(.c, octave: 5))

        let preflight = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)
        let result = TargetLabCompiler.compileWithAutoFixes(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(preflight.status, .fail)
        XCTAssertNotEqual(result.report.status, .fail)
        let fix = try XCTUnwrap(result.autoFixes.first)
        XCTAssertEqual(fix.kind, .resampledSample)
        XCTAssertEqual(fix.sourceSampleRate, 22_050, accuracy: 1)
        XCTAssertEqual(fix.targetSampleRate, 15_694, accuracy: 1)
        XCTAssertEqual(fix.sourceFrameCount, 1_000)
        XCTAssertEqual(fix.targetFrameCount, 712)
        let package = try XCTUnwrap(result.package)
        XCTAssertEqual(package.autoFixes, result.autoFixes)
        XCTAssertEqual(package.sampleAssets[0].byteCount, 712)
        XCTAssertEqual(try XCTUnwrap(package.sampleAssets[0].sourceSampleRate), 15_694, accuracy: 1)

        guard case let .sample(originalSample) = song.instruments[0] else {
            return XCTFail("Expected sample instrument")
        }
        XCTAssertEqual(originalSample.metadata.sampleRate, 22_050, accuracy: 1)
        XCTAssertEqual(originalSample.frames.count, 1_000)
    }

    func testCompilerDoesNotShipUnusedInstrumentAssets() {
        let used = makeSample(sampleRate: 11_025, rootNote: Note(.c, octave: 4), frameCount: 512)
        let unused = makeSample(sampleRate: 11_025, rootNote: Note(.c, octave: 4), frameCount: 8_192)
        var song = makeSong(instrument: .sample(used), note: Note(.c, octave: 4))
        song.instruments.append(.sample(unused))

        let report = TargetLabAnalyzer.analyze(song: song, profile: .amiga500OCSPAL512K)
        let package = TargetLabCompiler.compile(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(report.instruments[1].mode, .unused)
        XCTAssertEqual(report.instruments[1].chipRAMBytes, 0)
        XCTAssertEqual(package.sampleAssets.count, 1)
        XCTAssertEqual(package.sampleAssets[0].id, used.id)
        XCTAssertNil(package.instruments[1].sampleAssetID)
    }

    func testCompilerMapsChipModulatedWavetableToWavetableFrames() {
        let wavetable = WavetableInstrument(
            name: "Chip Sweep",
            frameCount: 16,
            timbre: WavetableTimbre(
                filter: WavetableFilterBank(isEnabled: true, type: .lowpass, cutoffStart: 1, cutoffEnd: 0.08, resonance: 0.6)
            ),
            synthProgram: WavetableSynthProgram(
                timbreSweep: WavetableTimbreSweep(isEnabled: true, startPosition: 0, endPosition: 1, duration: 0.5)
            )
        )
        let song = makeSong(instrument: .wavetable(wavetable), note: Note(.c, octave: 4))

        let package = TargetLabCompiler.compile(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(package.instruments[0].mode, .quantizedLiveMacro)
        XCTAssertEqual(package.sampleAssets[0].role, .wavetableFrames)
    }

    func testCompilerCollectsEventStats() {
        let sample = makeSample(sampleRate: 11_025, rootNote: Note(.c, octave: 4))
        var pattern = Pattern(id: Pattern.defaultID, rowCount: 2)
        pattern.rows[0] = PatternRow(cells: [
            PatternCell(note: Note(.c, octave: 4), instrument: 0, volume: 32, effect: EffectCommand(code: "0", argument: 0x37)),
            PatternCell(effect: EffectCommand(code: "A", argument: 0x01)),
            PatternCell(),
            PatternCell(),
        ])
        pattern.rows[1] = PatternRow(cells: [
            PatternCell(),
            PatternCell(note: Note(.d, octave: 4), instrument: 0),
            PatternCell(),
            PatternCell(),
        ])
        let song = PaulincheSong(
            orders: [OrderEntry(patternID: pattern.id)],
            patterns: [pattern],
            instruments: [.sample(sample)]
        )

        let package = TargetLabCompiler.compile(song: song, profile: .amiga500OCSPAL512K)

        XCTAssertEqual(package.eventStats.rowCount, 2)
        XCTAssertEqual(package.eventStats.noteTriggerCount, 2)
        XCTAssertEqual(package.eventStats.effectCommandCount, 2)
        XCTAssertEqual(package.eventStats.maxEventsInRow, 4)
    }

    private func makeSong(instrument: Instrument, note: Note) -> PaulincheSong {
        var pattern = Pattern(id: Pattern.defaultID, rowCount: 1)
        pattern.rows[0] = PatternRow(cells: [
            PatternCell(note: note, instrument: 0),
            PatternCell(),
            PatternCell(),
            PatternCell(),
        ])
        return PaulincheSong(
            orders: [OrderEntry(patternID: pattern.id)],
            patterns: [pattern],
            instruments: [instrument]
        )
    }

    private func makeSample(
        sampleRate: Double,
        rootNote: Note,
        source: SampleSource? = nil,
        frameCount: Int = 256
    ) -> SampleInstrument {
        SampleInstrument(
            name: "Sample",
            metadata: SampleMetadata(frameCount: frameCount, sampleRate: sampleRate, channelCount: 1),
            frames: Array(repeating: 0.5, count: frameCount),
            source: source,
            rootNote: rootNote
        )
    }
}
