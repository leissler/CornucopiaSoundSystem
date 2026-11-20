import Foundation

/// What one Hippel program does on each 50 Hz tick after a fresh trigger,
/// independent of the note: Paula's sample pointer, the sequence transpose,
/// the volume and the vibrato offset.
struct HippelVoiceTrace {
    enum Source: Equatable {
        case silent
        /// A sample started from `start`; it plays once unless it loops.
        case pcm(sample: Int, start: Int, length: Int)
        /// A looped window into a sample, moved by the E5/E6 slide.
        case window(sample: Int, start: Int, length: Int)
    }

    struct Tick: Equatable {
        var source: Source
        /// Bit 7 set: an absolute note instead of a transpose.
        var transpose: UInt8
        var volume: Int
    }

    var ticks: [Tick]
    var vibratoSpeed: Int
    var vibratoDepth: Int
    var vibratoDelay: Int
}

/// Port of the default COSO player's ParseEffects/RunEffects for a single
/// voice, following retroplayer's NostalgicPlayer-parity bridge.
enum HippelVoiceSimulator {
    enum SimulationError: Error, CustomStringConvertible {
        case unsupportedCommand(program: HippelProgramKey, command: UInt8)
        case vibratoChange(program: HippelProgramKey)

        var description: String {
            switch self {
                case let .unsupportedCommand(program, command): String(format: "%@ uses frequency command %02X", program.description, command)
                case let .vibratoChange(program): "\(program) changes vibrato mid-note (E3)"
            }
        }
    }

    private struct Channel {
        var source: HippelVoiceTrace.Source = .silent
        var pending: HippelVoiceTrace.Source?
        var active = false
        var muted = false
        var wasMuted = false

        mutating func play(_ source: HippelVoiceTrace.Source) {
            self.source = source
            pending = nil
            active = true
            muted = false
        }

        mutating func mute() {
            active = false
            muted = true
        }

        // An active channel switches at its next loop end, a few hundred
        // samples later at most; the trace resolves that within the tick.
        mutating func set(_ source: HippelVoiceTrace.Source) {
            if muted {
                pending = source
            } else if !active {
                play(source)
            } else {
                self.source = source
            }
        }

        var audible: HippelVoiceTrace.Source { active && !muted ? source : .silent }
    }

    private static let defaultTable: [UInt8] = [0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xe1]

    static func trace(_ module: HippelCOSOModule, program: HippelProgramKey, tickCount: Int) throws -> HippelVoiceTrace {
        func frequencyTable(_ number: Int) -> [UInt8] {
            guard module.frequencies.indices.contains(number), !module.frequencies[number].isEmpty else { return defaultTable }
            return module.frequencies[number]
        }
        func byte(_ table: [UInt8], _ index: Int) -> UInt8 { table.indices.contains(index) ? table[index] : 0 }
        func word(_ table: [UInt8], _ index: Int) -> Int { Int(byte(table, index)) << 8 | Int(byte(table, index + 1)) }

        let envelope = module.envelopes[program.envelope]
        var channel = Channel()
        var frequencyTableBytes = frequencyTable(program.frequency)
        var currentFrequency = program.frequency
        var frequencyPosition = 0
        var wait = 0
        var transpose: UInt8 = 0
        let envelopeTable = envelope.table.isEmpty ? defaultTable : envelope.table
        var envelopePosition = 0
        var envelopeCounter = envelope.speed
        var envelopeSustain = 0
        var volume = 0
        var slide = false
        var slideSample = 0
        var slideEnd = 0
        var slidePosition = 0
        var slideLength = 0
        var slideDelta = 0
        var slideCounter = 0
        var slideSpeed = 0
        var slideActive = false
        var slideDone = false
        var ticks: [HippelVoiceTrace.Tick] = []

        for _ in 0..<tickCount {
            channel.wasMuted = channel.muted
            channel.muted = false

            var anotherWait: Bool
            repeat {
                anotherWait = false
                guard wait == 0 else {
                    wait -= 1
                    break
                }
                var oneMore: Bool
                repeat {
                    oneMore = false
                    if frequencyPosition >= frequencyTableBytes.count {
                        currentFrequency += 1
                        frequencyTableBytes = frequencyTable(currentFrequency)
                        frequencyPosition = 0
                    }
                    var value = byte(frequencyTableBytes, frequencyPosition)
                    if value == 0xe1 { break }
                    if value == 0xe0 {
                        frequencyPosition = Int(byte(frequencyTableBytes, frequencyPosition + 1) & 0x3f)
                        frequencyTableBytes = frequencyTable(program.frequency)
                        currentFrequency = program.frequency
                        value = byte(frequencyTableBytes, frequencyPosition)
                    }
                    switch value {
                        case 0xe2:
                            let number = Int(byte(frequencyTableBytes, frequencyPosition + 1))
                            if module.samples.indices.contains(number) {
                                channel.play(.pcm(sample: number, start: 0, length: module.samples[number].data.count))
                            }
                            envelopePosition = 0
                            envelopeCounter = 1
                            slide = false
                            frequencyPosition += 2
                            oneMore = true
                        case 0xe3:
                            throw SimulationError.vibratoChange(program: program)
                        case 0xe5:
                            let number = Int(byte(frequencyTableBytes, frequencyPosition + 1))
                            guard module.samples.indices.contains(number) else {
                                frequencyPosition += 3
                                break
                            }
                            let length = module.samples[number].data.count
                            channel.mute()
                            slideSample = number
                            slideEnd = length
                            let loopPosition = word(frequencyTableBytes, frequencyPosition + 2)
                            slidePosition = loopPosition == 0xffff ? length / 2 : loopPosition
                            slideLength = word(frequencyTableBytes, frequencyPosition + 4)
                            slideDelta = Int(Int16(truncatingIfNeeded: word(frequencyTableBytes, frequencyPosition + 6)))
                            slideSpeed = Int(byte(frequencyTableBytes, frequencyPosition + 8))
                            slideCounter = 0
                            slideActive = false
                            slideDone = false
                            slide = true
                            frequencyPosition += 9
                            oneMore = true
                            envelopePosition = 0
                            envelopeCounter = 1
                        case 0xe6:
                            slideLength = word(frequencyTableBytes, frequencyPosition + 1)
                            slideDelta = Int(Int16(truncatingIfNeeded: word(frequencyTableBytes, frequencyPosition + 3)))
                            slideSpeed = Int(byte(frequencyTableBytes, frequencyPosition + 5))
                            slideCounter = 0
                            slideActive = false
                            slideDone = false
                            frequencyPosition += 6
                            oneMore = true
                        case 0xe8:
                            wait = Int(byte(frequencyTableBytes, frequencyPosition + 1))
                            frequencyPosition += 2
                            anotherWait = true
                        case 0xe4, 0xe7, 0xe9:
                            throw SimulationError.unsupportedCommand(program: program, command: value)
                        default:
                            break
                    }
                    if !oneMore, !anotherWait {
                        transpose = byte(frequencyTableBytes, frequencyPosition)
                        frequencyPosition += 1
                    }
                } while oneMore
            } while anotherWait

            if slide, !slideDone {
                slideCounter = Int(Int8(truncatingIfNeeded: slideCounter - 1))
                if slideCounter < 0 {
                    slideCounter = Int(Int8(truncatingIfNeeded: slideSpeed))
                    if slideActive {
                        var next = slidePosition + slideDelta
                        if next < 0 || next * 2 + slideLength * 2 > slideEnd {
                            slideDone = true
                            next = slidePosition
                        }
                        slidePosition = next
                    } else {
                        slideActive = true
                    }
                    let start = slidePosition * 2
                    var length = slideEnd > start ? min(slideLength * 2, slideEnd - start) : 0
                    if length == 0, slideEnd > start { length = slideEnd - start }
                    channel.set(.window(sample: slideSample, start: start, length: length))
                }
            }

            var anotherSustain: Bool
            repeat {
                anotherSustain = false
                guard envelopeSustain == 0 else {
                    envelopeSustain -= 1
                    break
                }
                envelopeCounter = (envelopeCounter - 1) & 0xff
                guard envelopeCounter == 0 else { break }
                envelopeCounter = envelope.speed
                var loop: Bool
                repeat {
                    loop = false
                    // Running past the table end would fall through into
                    // the next sequence; every Enchanted Land table ends in
                    // E0 or E1 first, so the study holds instead.
                    guard envelopePosition < envelopeTable.count else { break }
                    let value = envelopeTable[envelopePosition]
                    switch value {
                        case 0xe0:
                            let target = Int(byte(envelopeTable, envelopePosition + 1) & 0x3f)
                            envelopePosition = max(0, target - 5)
                            loop = true
                        case 0xe1:
                            break
                        case 0xe8:
                            envelopeSustain = Int(byte(envelopeTable, envelopePosition + 1))
                            envelopePosition += 2
                            anotherSustain = true
                        default:
                            volume = Int(value)
                            envelopePosition += 1
                    }
                } while loop
            } while anotherSustain

            if channel.wasMuted, !channel.muted, let pending = channel.pending, !channel.active {
                channel.play(pending)
            }
            ticks.append(.init(source: channel.audible, transpose: transpose, volume: volume))
        }
        return HippelVoiceTrace(ticks: ticks, vibratoSpeed: envelope.vibratoSpeed,
                                vibratoDepth: envelope.vibratoDepth, vibratoDelay: envelope.vibratoDelay)
    }
}
