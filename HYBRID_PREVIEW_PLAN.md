# Hybrid Preview Timeline + Noise-Oscillator Removal

> **Status: implemented 2026-07-21** (all parts, incl. the MK2/MASCHINE
> surface: per-page playhead — attack page maps attack-segment progress into
> full-sample x, bank pages show bank progress, single-frame banks hide it).
> Full test suite green. Bench check pending.

Two workstreams. A–C give the hybrid (D-50-alike) wavetable editor a true
"what you hear" timeline and consistent direct manipulation. D removes the
last non-OCS relic (`ChipWaveform.noise`) and replaces it with an OCS-real
scanned-noise-bank technique.

## Current state (verified)

- The editor header (`WavetableInstrumentPreviewView`) renders only
  `WaveformSummary(frames: wavetable.frames)` — the PCM attack is invisible.
- `AuditionVoice.playheadProgress` for wavetables is `phase % 1`
  (`InstrumentAuditionEngine.swift:832`): intra-cycle phase, aliased into
  jitter at 60 fps polling. During the PCM attack `renderBody` isn't invoked,
  `phase` stays 0 → playhead parks at the left edge for the whole attack.
- `WavetableAttackCard` shows a dead waveform: no playhead, no crossfade
  visualization; Start/End/Handoff are blind integer rows although draggable
  region handles (`AuditionableWaveformView.Beacons` + `WaveformBeaconOverlay`)
  already exist and are used by the sample editor.
- `.noise` bakes ONE seeded random cycle repeated over all frames → loops as
  a pitched buzz; the editor even warns about it. It is the last remnant of
  the removed host-only noise path (see 2026-07-20 smooth/noise-burst removal).

## Part A — Segmented playhead telemetry (PaulincheEngine)

New public type in PaulincheEngine:

```swift
public struct AuditionPlayhead: Equatable, Sendable {
    public enum Segment: Sendable { case attack, body }
    public var segment: Segment
    public var progress: Double   // 0…1 within the segment
}
```

Poll result becomes explicit (today: `Double?` with `0` doubling as "pending"):

```swift
public enum AuditionPlayheadPoll { case active(AuditionPlayhead), pending, finished }
// finished == no bound voice (drives onFinish in the driver)
```

Semantics per instrument:
- **Sample**: `.body`, `phase / (frames.count - 1)` — unchanged.
- **Wavetable body**: `.body`, **bank progress**
  `(Double(activeChipFrameIndex ?? 0) + phase) / Double(frameCount)` — maps
  exactly onto the concatenated frame strip, moves at sweep/scan speed
  (human-visible), makes Timbre Sweep / Frame Scan observable. For
  `frameCount == 1` this degrades to `phase` — views hide the body playhead
  in that case (drawing intra-cycle phase at 60 fps is noise).
- **Hybrid attack**: while `elapsedFrames < attackDurationFrames`: `.attack`,
  `elapsed / duration`. During the crossfade the segment stays `.attack`
  (the PCM region is still audible; the handoff shading communicates the blend).

Implementation:
- `WavetableSynthRuntime` gains
  `static func playheadTelemetry(wavetable:midiNote:state:sampleRate:semitoneOffset:) -> AuditionPlayhead`
  reusing the private `attackPlayback(...)` math (single source of truth for
  attack duration/pitch).
- `AuditionVoiceTelemetrySlot` gains `let inAttack = Atomic<Bool>(false)`;
  `publishRenderTelemetry` stores both atomics (tearing between the two is
  one frame of skew — harmless). `setRenderVoice` seeds `inAttack` from
  `wavetable.attack != nil` so the first poll after noteOn is already correct.
- `playheadProgress(forInstrumentID:)` → `playhead(forInstrumentID:) -> AuditionPlayheadPoll`.
- `WaveformPlayheadDriver`: poll closure returns `AuditionPlayheadPoll`;
  `pending` keeps the last published value (no body-0 flash on hybrids),
  `finished` triggers onFinish as today.
- `InstrumentPreviewState`: `playheadProgress: Double?` → `playhead: AuditionPlayhead?`.
  Compat accessor `playheadProgress(for:) -> Double?` returns progress **only
  for `.body`** — all sample consumers (pane rows, mix sheet, sample editor,
  library, MK2 projection at `PaulincheAppModel.swift:8520`) keep working
  unchanged; during a hybrid attack they simply show no playhead on a
  body-only strip, which is correct. New `playhead(for:)` for the new views.

## Part B — Hybrid timeline in the editor header (PaulincheApp)

New file `HybridWaveformTimelineView.swift` (one view per file):

```
[ PCM attack (active region) ░crossfade▓ | frame bank body ]
```

- Two trace canvases side by side (reuse `SampleWaveformView` with
  `cornerRadius: 0`, no own playhead), single clip shape + border around the
  whole element. Boundary line at the junction; crossfade zone drawn as a
  gradient shade over the attack tail (width from `crossfadeCycles` at the
  C-4 preview pitch — same reference `oneShotMaximumElapsedFrames` uses).
- Layout share of the attack segment from its real duration at C-4:
  `share = attackSeconds / (attackSeconds + 0.6)`, clamped to `0.18…0.50`
  (a 30 ms transient must not become an unreadable sliver).
- One `WaveformPlayheadOverlay` across the whole element; x-position maps
  `.attack` progress into the attack segment, `.body` progress into the body
  segment (hidden there when `frameCount == 1`).
- Attack segment shows the **active region only** (`activeFrameRange`); its
  `WaveformSummary` is cached keyed by `(attack.id, startOffsetFrame, endFrame)`
  so playhead ticks never re-reduce the PCM (@State + onChange, same motive as
  the existing `.equatable()` trace canvas).
- `AuditionableWaveformView` gains an optional `waveformContent: (() -> AnyView)?`
  slot; when set it replaces the default `SampleWaveformView` (title row and
  audition buttons unchanged). `WavetableInstrumentPreviewView` passes the
  hybrid timeline when `attack != nil`, otherwise the plain bank strip with
  the new bank playhead.

## Part C — Attack card upgrades (PaulincheApp)

- Waveform gets `WaveformBeaconOverlay` with draggable Start/End handles
  (loop bindings constant-false; overlay already hides loop handles when
  disabled). Numeric rows stay as fine adjust.
- Crossfade zone shading on the region tail (same C-4 math as Part B).
- Attack-segment playhead on the card waveform (progress mapped into the
  full-sample x-axis: `start + progress × activeCount` over `frames.count`);
  hidden once the voice is in the body.

## Part D — Remove `ChipWaveform.noise`, enable scanned-noise banks

**Why removal is right:** the case pretends to be a noise source Paula does
not have; one baked cycle is a pitched buzz, and the editor has to warn about
its own oscillator. The OCS-real equivalent is a bank where **every frame is
a different random cycle** and Frame Scan walks the bank — the effective
period becomes `frameCount × frameSize` samples, stepped on the 50 Hz tick
grid (frames latch at loop wrap, exactly what the macro player exports).

1. **Core**
   - Delete `case noise` from `ChipWaveform`; keep `WavetableFrameShape.noise`
     (per-frame Generate in the custom editor is data, not a relic).
   - Custom `init(from decoder:)` on `ChipWaveform`: raw `"noise"` (or any
     unknown raw) decodes as `.custom`. Old documents keep their stored baked
     frames → they load and sound identical, now as editable custom banks.
   - New `WavetableEditor.noiseBankFrames(frameCount:frameSize:seed:)`:
     per-frame distinct seed (`seed &+ frameIndex`-mixed via `WavetableNoise`),
     DC-removed/normalized through `conditionedGeneratedBank`. Deterministic.
   - Remove `.noise` branches in `generatedSingleFrame` / `dutySweptFrame` /
     `generatedNoiseFrame`.
2. **Presets** (names stay; internals become `.custom` noise bank + Frame Scan;
   verify the scan-LFO depth mapping actually covers frame 0…N−1):
   - `noiseSnare`: 32×128 bank, scan saw 1.5625 Hz depth 31 (one new frame
     per PAL tick, exact 32-tick loop), envelopes unchanged.
   - `closedHat`: 16×64 bank, scan saw 3.125 Hz depth 15.
   - `noiseTick`: 8×64 bank, scan saw 6.25 Hz depth 7.
   - New preset `scannedNoise` ("Scanned Noise", Basics): sustained noise bed,
     32×128 bank, scan saw 1.5625 Hz depth 31, no envelopes.
   - Demo songs (`PercussiveChipDemoSong`, `HybridWavetableDemoSong`,
     `WavetableDemoSong`) consume presets — no structural change.
3. **UI/App**: segmented picker shrinks automatically via `allCases`; delete
   the noise `ocsWarningRow` and `editorTitle` case; drop `.noise` from the
   three randomizer arrays in `PaulincheAppModel` (6273/6738/6753).
4. **Surface** (`ControlSurfacePort`): remove NOISE soft key (index 3 stays
   empty), encoder choice arrays and `waveformTitle` lose `.noise`;
   `waveformLevel` keeps working via `allCases`.
5. **Help** (`HelpContent`): oscillator paragraph and the pitched-buzz bullet
   now describe the scanned-noise-bank technique.
6. **Tests**: update `WavetableEditorTests`, `OfflineRendererTests`,
   `InstrumentAuditionEngineTests`, `ControlSurfaceProjectorTests`; add
   decode-migration test (`"waveform":"noise"` → `.custom`, frames intact) and
   `noiseBankFrames` determinism + frames-are-distinct tests.

## Test & verification plan

- Engine: manual-rendering audition test with a hybrid instrument — telemetry
  reports `.attack` with rising progress during the PCM region, `.body`
  afterwards; pure wavetable reports bank progress (monotone per latched frame).
- Runtime unchanged audibly — existing `WavetableSynthRuntimeTests` stay green.
- App builds; `swift test` for Paulinche (stale-codesign quirk: delete stale
  `.xctest` under `.build/out/Products/Debug` if CodeSign fails).
- Bench check (Mickey): hybrid demo song editor — attack visible in header,
  playhead walks attack → body; noise presets still usable as percussion.

## Order

1. Part A (engine + state + driver) — everything else consumes it.
2. Part B (header timeline).
3. Part C (attack card).
4. Part D (noise removal) — independent, done last so the tree stays green
   per step.
