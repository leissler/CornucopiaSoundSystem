# Hippel gaps: legato tie and sample-window banks

**Date:** 2026-11-20
**Status:** Implemented 2026-11-20; see the dated note in `AGENTS.md`.
**Origin:** `Studies/EnchantedLand/README.md`, gaps 1 and 2. That study
transferred Jochen Hippel's *Enchanted Land* into a native song and measured
the transfer against NostalgicPlayer. Two shortcomings had the largest
audible and structural effect, and this plan closes both on the host and on
the OCS player.

## 1. Native legato tie `Lxx`

### Problem

Tracker legato currently means tone portamento (`3xx`/`Gxx`). Portamento
moves the pitch only from tick 1 on. A tie that is meant to land on the
row therefore sounds one tick (20 ms) late; that affects 3 543 notes in
Enchanted Land. Hippel's bit-7 notes, and ties in general, change the pitch
on tick 0 without restarting anything.

### Semantics

- `L` with a note: on tick 0 the voice's note and period become the new
  note. Oscillator phase, sample position, macro position, step sequence,
  envelopes, PCM attack and variance continue. The tone-portamento target is
  set to the same period, so a later `G00`/`300` holds there. The argument is
  reserved (write `00`).
- An instrument on the same row selects the instrument without retriggering,
  as with `3xx`.
- `L` without a note does nothing. `L` on an idle channel does not start a
  voice on the host either, matching the OCS player, which only retargets.
- Row effects reset as for any other effect row (arpeggio, slides and
  vibrato stop, because the effect column now holds `L`).

### Touch points

- `EffectCommand`: `legatoCode = "L"`, `editableCodes`, `legato()`,
  `isLegato`.
- Host: `RealtimeSongRenderer` and `OfflineRenderer` (tie path next to the
  tone-portamento path). `OCSPlaybackReference` follows the same rule.
- OCS exporter: `effectNumber` 19, the row DMA stop mask excludes ties, and
  the 68k `.do_period` gets a tie branch that writes period, output period,
  target period and the 16.16 glide period without restarting DMA or the
  macro.
- Analysers that decide "does this note retrigger?": `SongBankModulation`
  warnings, composition tools (`isTonePortamento` stays separate; ties are
  not glides), the effect explanation in `ControlSurfacePort` and
  `HelpContent`.
- Composition tools: "Convert Selection to Legato" gains a third arrival,
  **Tie** (`L00` on every destination; no glide row needed).

### Tests

- Host: a tie keeps the voice (phase/elapsed frames continue) and the
  rendered pitch changes on tick 0; realtime and offline renderers agree;
  the idle-channel case stays silent.
- OCS reference: the tie row produces the new period on tick 0 and no
  trigger. Exporter: event number 19, no stop-mask bit, the assembly contains
  the tie branch.
- Emulator: `make ocs-parity` on a tie fixture and on the converted
  Enchanted Land.

## 2. Sample-window banks

### Problem

A wavetable bank holds at most 32 copied frames. Hippel's E5/E6 slide moves
a looped window through a sample of any length; Enchanted Land visits up to
154 positions, which the transfer had to thin out by 5x.

### Model

`WavetableInstrument.windowBank: WavetableWindowBank?`

```swift
public struct WavetableWindowBank {
    public static let maxFrameCount = 256
    public var sourceName: String
    public private(set) var source: [Float]   // PCM the windows read
    public var frameOffsets: [Int]            // window start per frame (even)
}
```

- The window length is `frameSize`, the frame count is `frameOffsets.count`
  (up to 256). Offsets may repeat or go backwards: frames follow the time
  order of a scan, not the sample order.
- `frames` stays the materialized bank (concatenated windows). Host
  rendering, analysers, sweeps, frame scan, song bank motion and the editor
  views keep working unchanged.
- Codable: projects store the source and offsets, not the materialized
  frames. Decoding materializes them. Old projects have no window bank and
  decode as before.
- Any edit of `frames`, `frameSize` or `frameCount` detaches the window
  bank (the edited frames win). Frame-count controls are read-only for
  window banks in the editor and on the hardware, so a turn of the encoder
  cannot silently truncate 153 frames to 32.
- `WavetableEditor.windowScan(...)` builds a linear scan (start, stride,
  count) from a sample.
- A command creates a scanned wavetable from the focused sample instrument
  (Instruments context menu and Instrument menu). Its default window is 64
  samples, the stride equals the window, the count is capped at 256, and the
  sweep plays one frame per tick.

### OCS export

The 68k player already plays any bank frame through a byte offset from the
bank base, written per tick from the macro. Only the exporter changes:

- `OCSWavetableExportLayout.frameOffsets` (target bytes, nil = contiguous
  copies) and `frameByteOffset(_:)`.
- `OCSWavetableAdapter` picks *shared windows* when the source span is
  smaller than the copied frames (overlapping windows), else copies. It
  resamples the span for reduced target frame sizes and rounds offsets to
  words.
- The macro tables, song-bank tables, pattern-clock trigger pointers and
  the reference player all use `frameByteOffset`; note-clock triggers stay on
  the bank base, which is how the player tells a pure bank from a hybrid
  prelude. The player reads offsets as
  unsigned words and reserves $ffff, so they must stay at or below $fffe.
- Target Lab reports the exported bank bytes and rejects banks whose
  offsets exceed that range.

### Tests

- Model: codec round trip without materialized frames, materialization,
  detaching, the 256-frame limit, and macro compilation with more than 32
  frames.
- Adapter: shared versus copied choice, offset scaling, and the span limit.
- Exporter and reference: macro offsets follow the window offsets.
- Emulator: `make ocs-parity` on the converted Enchanted Land.

## 3. Enchanted Land study refresh

- Slides become window banks with one frame per visited slide position and
  tick-exact sweeps where the macro allows (one-shot ticks up to 160).
- Bit-7 notes become `L00` ties.
- Re-render, re-measure against NostalgicPlayer, and update the README.

## Validation order

1. Focused `swift test` filters per step (`PaulincheCoreTests`,
   `PaulincheEngineTests`, `OCSTestProjectExporterTests`,
   `OCSPlaybackReferenceTests`, `TargetLabTests`).
2. `make ocs-parity` for the tie fixture and Enchanted Land on FS-UAE
   (Kickstart 1.3).
3. App build, restart, check the effect column, help, the window-bank
   instrument view and the scan command.
4. Full `swift test` once at the end of the session (daily marker).

## Out of scope

Independent pitch/volume lanes, waveform-index steps, fixed-pitch attacks
and per-order transposes (study gaps 3 to 6) remain separate work.
