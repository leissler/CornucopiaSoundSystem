import Foundation

public extension WavetableEditor {
    static let sampleScanWindowLength = 64

    /// A Hippel-style sample slide: a looped window steps through the
    /// sample's active region, one window further on every PAL tick, then
    /// holds the last window.
    static func sampleScanInstrument(
        from sample: SampleInstrument,
        windowLength: Int = sampleScanWindowLength
    ) -> WavetableInstrument? {
        let bank = WavetableWindowBank.linearScan(
            sourceName: sample.name,
            source: Array(sample.frames[sample.activeFrameRange]),
            windowLength: windowLength,
            stride: windowLength
        )
        guard !bank.isEmpty else { return nil }
        let count = bank.frameOffsets.count
        var program = WavetableSynthProgram()
        if count > 1 {
            program.timbreSweep = WavetableTimbreSweep(
                isEnabled: true,
                startPosition: 0,
                endPosition: 1,
                duration: Double(count - 1) / WavetableMacroCompiler.tickRate,
                loopMode: .holdEnd
            )
        }
        return WavetableInstrument(
            name: "\(sample.name) Scan",
            color: sample.color,
            waveform: .custom,
            frameCount: count,
            frameSize: windowLength,
            synthProgram: program,
            windowBank: bank
        )
    }
}
