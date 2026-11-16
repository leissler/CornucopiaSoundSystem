# Mix / Resample Instruments — Implementation Plan

Drag one instrument onto another in the Instruments pane to bake both samples
into a single new premixed sample instrument (e.g. snare-on-kick layering).

## Interaction model

- **Drop instrument A onto instrument row B** → open the **Mix popup** (A + B).
  Dropping A onto itself, or onto empty pane area, is a no-op.
- **Drop an external audio file / library file** onto the pane → import as today.
- The implicit "drag anywhere in the pane duplicates" behavior is **removed** — the
  pane-level `.onDrop` now ignores our own `instrument-ref` drags and only handles
  external files.

**Duplicate** is no longer a drag gesture. It moves to:
- a **right-click context menu** on an instrument row ("Duplicate"), and
- **Edit → Duplicate** (enabled when an instrument is selected/focused).

Only sample instruments can be mixed. A drop onto a wavetable row (or a wavetable
dragged as the source) is ignored.

## Drag payload

Today the row drag only registers an exported WAV file, so the drop cannot tell
*which* instrument was dragged. Add a lightweight custom type alongside the WAV:

- New `UTType` `media.vanille.paulinche.instrument-ref`, payload = the source
  instrument's `UUID` string.
- The row/slot `.onDrop` reads the ref, resolves the source `SampleInstrument`
  from `state.song.instruments`, and (for a row) the target from the row index.
- Keep the WAV representation so dragging to Finder / other apps still works.

## Mix DSP core (pure, testable — PaulincheCore or PaulincheEngine)

`SampleMixer.mix(sources:[MixSource], output:MixOutputOptions) -> SampleInstrument`

```
struct MixSource {         // per layer
    var sample: SampleInstrument
    var renderNote: Note   // pitch to bake this layer at (default = sample.rootNote → natural)
    var gain: Double       // 0…1 linear (default 1.0)
    var offsetFrames: Int  // start offset in OUTPUT frames (default 0)
}
struct MixOutputOptions {
    var name: String
    var rootNote: Note     // playback reference of the result (default = target's root)
    var sampleRate: Double // default = max(source rates)
    var normalize: Bool    // scale peak to ~0.98 to avoid clipping (default true)
}
```

Rendering, per output frame `i`, per source `s`:
- resample+pitch step = `(s.sample.metadata.sampleRate / output.sampleRate) * 2^((renderNote - s.sample.rootNote)/12)`
- source position = `(i - s.offsetFrames) * step`; read interpolated frame, `* s.gain`.
- output length = `max_s(offsetFrames + ceil(sourceFrames / step))`.
- sum layers; if `normalize`, scale so peak ≤ 0.98, else clamp to [-1, 1].

Reuse `resampleLinear`-style interpolation already in `TargetLab`. Result goes
through `SampleInstrument.init` / `replaceFrames` so `WaveformSummary` is built.
Result `loop = nil`, `defaultVolume = 64`, `outputLevel = 1`.

## Mix popup UI (`MixInstrumentPopover`, sheet from the pane)

- Two layer rows (target first, dragged second — reorderable is nice-to-have):
  - name, `SampleWaveformView` preview, root-key/note picker (`renderNote`),
    volume slider (`gain`), offset stepper (ms).
- Output section: name field, result root-key picker, **Normalize** toggle,
  (optional) output sample-rate picker.
- Combined result `SampleWaveformView` preview (re-rendered on change).
- **Prelisten** button → render current mix, play via `instrumentPreviewEngine`
  (works now that audition is fixed). Stop on close.
- **Create** → insert the new instrument into the song; **Cancel** → discard.

## "Any more?" — proposed extra parameters

Beyond the three requested (prelisten, per-sample root key, per-sample volume):

1. **Time offset / alignment per layer** — essential for drum layering (kick body
   under a snare crack; nudge transients into phase). Default 0.
2. **Output normalization** — summing two full-scale samples clips; auto-scale peak
   to ~0.98 (toggle, default on). Alternative: a master output gain.
3. **Output name** — editable, default e.g. "Kick+Snare".
4. **Output sample rate** — default the higher of the two (preserve quality); lower
   to shrink size / hit an Amiga-friendly rate.
5. (Deferred) per-layer reverse, per-layer fade in/out, >2 layers, keep-loop.

## Files

- `Sources/PaulincheCore/SampleMixer.swift` — DSP core (+ tests).
- `Sources/PaulincheApp/MixInstrumentPopover.swift` — one view file.
- `PaulincheAppModel` — `beginInstrumentMix(source:onto:)`, `createMixedInstrument(...)`,
  `duplicateInstrument(at:)`, prelisten wiring; a `pendingInstrumentMix` state to
  drive the sheet.
- `ContentView` instruments pane — per-row `.onDrop` (instrument-ref) → mix; per-row
  `.contextMenu` with Duplicate; make the pane `.onDrop` ignore internal refs.
- Edit menu — add a Duplicate command (`.duplicateInstrument`) alongside the existing
  command surface; keep it command-first per AGENTS.md.
- Register the `instrument-ref` UTType (Info.plist via run script + `UTType` decl).
- `Tests/PaulincheCoreTests/SampleMixerTests.swift`.

## Decisions (locked)

1. **Root-key model** — per-sample root key = the note each layer is baked at
   (default = its natural root); the result has its own editable root key,
   defaulting to the drop target's.
2. **Extras (all in for v1)** — per-layer time offset, auto-normalize output,
   output name field, output sample-rate picker.
