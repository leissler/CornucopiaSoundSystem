import Foundation

/// Bakes several sample layers into a single new sample instrument. Each layer is
/// resampled to the output rate, pitch-shifted so it sounds at its chosen render
/// note, gain-scaled, and summed at a per-layer start offset. Used by the
/// drag-one-instrument-onto-another mix workflow.
public enum SampleMixer {
    public struct Layer: Sendable {
        public var sample: SampleInstrument
        /// The note this layer is baked at; `sample.rootNote` renders it at its
        /// recorded pitch (no shift).
        public var renderNote: Note
        /// Linear gain, 0…1.
        public var gain: Double
        /// Start position in output frames.
        public var offsetFrames: Int

        public init(sample: SampleInstrument, renderNote: Note? = nil, gain: Double = 1.0, offsetFrames: Int = 0) {
            self.sample = sample
            self.renderNote = renderNote ?? sample.rootNote
            self.gain = gain
            self.offsetFrames = max(0, offsetFrames)
        }
    }

    public struct Options: Sendable {
        public var name: String
        /// Playback reference of the baked result.
        public var rootNote: Note
        public var sampleRate: Double
        /// Scale the summed peak just under clipping instead of hard-clamping.
        public var normalize: Bool

        public init(name: String, rootNote: Note, sampleRate: Double, normalize: Bool = true) {
            self.name = name
            self.rootNote = rootNote
            self.sampleRate = sampleRate
            self.normalize = normalize
        }
    }

    /// Peak ceiling used when normalizing — a touch below full scale for headroom.
    public static let normalizedPeak: Float = 0.98

    public static func mix(layers: [Layer], options: Options) -> SampleInstrument {
        let outputRate = max(1, options.sampleRate)

        struct Prepared {
            var frames: [Float]
            var step: Double
            var gain: Float
            var offset: Int
            var onePassLength: Int
            var loop: (start: Double, end: Double)?
        }

        let prepared: [Prepared] = layers.compactMap { layer in
            let source = layer.sample
            guard !source.frames.isEmpty else { return nil }
            let sourceRate = source.metadata.sampleRate > 0 ? source.metadata.sampleRate : outputRate
            let pitch = pow(2.0, Double(layer.renderNote.midiNote - source.rootNote.midiNote) / 12.0)
            let step = (sourceRate / outputRate) * pitch
            guard step > 0 else { return nil }
            let onePassLength = Int((Double(source.frames.count) / step).rounded(.up))
            guard onePassLength > 0 else { return nil }
            var loopBounds: (start: Double, end: Double)?
            if let loop = source.loop {
                let start = Double(max(0, min(loop.startFrame, source.frames.count - 1)))
                let end = Double(max(loop.startFrame + 1, min(loop.endFrame, source.frames.count)))
                if end > start { loopBounds = (start, end) }
            }
            return Prepared(
                frames: source.frames,
                step: step,
                gain: Float(max(0, layer.gain)),
                offset: layer.offsetFrames,
                onePassLength: onePassLength,
                loop: loopBounds
            )
        }

        // The mix runs as long as the longest single pass; a shorter looped layer
        // sustains through its loop to fill that length rather than falling silent.
        let totalLength = prepared.map { $0.offset + $0.onePassLength }.max() ?? 0
        guard totalLength > 0 else {
            return SampleInstrument(
                name: options.name,
                metadata: SampleMetadata(frameCount: 0, sampleRate: outputRate, channelCount: 1),
                frames: [],
                rootNote: options.rootNote
            )
        }

        var out = [Float](repeating: 0, count: totalLength)
        for layer in prepared {
            let renderLength = layer.loop == nil ? layer.onePassLength : max(0, totalLength - layer.offset)
            guard renderLength > 0 else { continue }
            layer.frames.withUnsafeBufferPointer { buffer in
                let count = buffer.count
                for i in 0..<renderLength {
                    let outIndex = layer.offset + i
                    guard outIndex >= 0, outIndex < totalLength else { break }
                    var position = Double(i) * layer.step
                    if let loop = layer.loop, position >= loop.end {
                        // Sustain within the loop region once playback passes the loop end.
                        position = loop.start + (position - loop.start).truncatingRemainder(dividingBy: loop.end - loop.start)
                    }
                    let lower = Int(position)
                    guard lower < count else { break }
                    let fraction = Float(position - Double(lower))
                    let low = buffer[lower]
                    let highIndex: Int
                    if let loop = layer.loop, lower == Int(loop.end) - 1 {
                        highIndex = Int(loop.start)
                    } else {
                        highIndex = lower + 1 < count ? lower + 1 : lower
                    }
                    let high = buffer[highIndex]
                    out[outIndex] += (low + (high - low) * fraction) * layer.gain
                }
            }
        }

        if options.normalize {
            var peak: Float = 0
            for value in out {
                let magnitude = abs(value)
                if magnitude > peak { peak = magnitude }
            }
            if peak > normalizedPeak {
                let scale = normalizedPeak / peak
                for index in out.indices { out[index] *= scale }
            }
        } else {
            for index in out.indices { out[index] = min(1, max(-1, out[index])) }
        }

        return SampleInstrument(
            name: options.name,
            metadata: SampleMetadata(frameCount: out.count, sampleRate: outputRate, channelCount: 1),
            frames: out,
            rootNote: options.rootNote
        )
    }
}
