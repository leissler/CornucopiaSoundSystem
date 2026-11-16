# Sample Region Plan — START/END as the one playback-and-trim region

> **Status: implemented** (July 2026), including the MK2 END cell on E4 and
> TRIM on F8 via the Kit2 function-key bar. Exporters still ship full sample
> data — the active-region-for-target-lab question from below remains open.

## Motivation

The sample editor currently juggles three marker concepts: a non-destructive
playback start (`startOffsetFrame`), a destructive trim range (editor-only
`instrumentEditorTrimStartFrame`/`EndFrame`), and the loop pair. The trim range
is invisible to playback, so you cannot audition what a trim will produce
before committing. Collapsing trim into a live START/END region fixes that
structurally: the region you hear is always the region a trim would keep
(audition = result), one beacon pair disappears from the waveform editor, and
the fourth (currently empty) encoder cell on the MK2 instrument page gets
meaningful work.

## Current state (file/line references)

- `SampleInstrument.startOffsetFrame` — persisted, non-destructive playback
  start; no end counterpart. Playback runs to `frames.count`
  (`Sources/PaulincheCore/Instrument.swift:63`,
  `Sources/PaulincheEngine/RealtimeSongRenderer.swift:881`).
- Trim is app-model editor state, not part of the instrument:
  `instrumentEditorTrimStartFrame/EndFrame` + sync/set/apply methods
  (`Sources/PaulincheApp/PaulincheAppModel.swift:255-257,2930-2990`), applied
  destructively by `trimSample(at:startFrame:endFrame:)`
  (`PaulincheAppModel.swift:3733`).
- Waveform editor draws five handles — trimStart, trimEnd (orange, with
  trim shade), startOffset (green), loopStart/loopEnd (blue)
  (`Sources/PaulincheApp/WaveformBeaconOverlay.swift:29-35`), fed by
  `SampleInstrumentEditorView` bindings (`SampleInstrumentEditorView.swift:44-45`).
- MK2 instrument page binds LOOP ST / LOOP END / START to E5–E7 and leaves the
  fourth slot empty; the scene already carries (unused-for-playback)
  `trimStartFrame`/`trimEndFrame` fields
  (`Sources/PaulincheControl/ControlSurfacePort.swift:101-102,511-523`).

## Target model

`SampleInstrument` gains `endFrame: Int?`:

- `nil` means "natural end" and is the default; UI shows `--` / "not set".
- The **active region** is `[startOffsetFrame, endFrame ?? frames.count)`.
- END is *live*: one-shot playback stops at the region end. A set END is never
  a passive pending-trim value — this is the invariant that makes the design
  honest. START keeps its existing live semantics.
- Trim becomes "crop to the active region": destructive cut to
  `[startOffsetFrame, effectiveEndFrame)`, then normalize
  `startOffsetFrame = 0`, `endFrame = nil`, shift loop points by the cut
  offset (reuse the existing `trimSample` bookkeeping).
- Trim is enabled exactly when the region excludes something:
  `startOffsetFrame > 0 || endFrame != nil`.

### Invariants and clamping

- `0 ≤ startOffsetFrame < effectiveEndFrame ≤ frames.count`; a set `endFrame`
  is at least `startOffsetFrame + 1`.
- Loop points clamp into the active region when END moves below them (clamp
  and show, never reject — encoder workflows must stay modeless). Decode-time
  sanitizing in `Instrument.swift` extends to `endFrame` the same way
  `startOffsetFrame` is clamped today (`Instrument.swift:103,177`).
- Variance start-offset randomization stays within the active region
  (`Sources/PaulincheEngine/InstrumentVarianceRandomizer.swift:53`).

## Implementation steps

1. **Model + codec** (`PaulincheCore/Instrument.swift`): add optional
   `endFrame`, decode via `decodeIfPresent` (old projects → `nil`, no
   migration), encode only when set, clamp in init and in the frames setter.
   Add `effectiveEndFrame`/`activeFrameRange` accessors beside
   `clampedStartOffsetFrame` (`Instrument.swift:168`).
2. **Engine** — honor the region end everywhere playback or analysis assumes
   buffer end: the one-shot phase guard (`RealtimeSongRenderer.swift:881`),
   loop clamps (`:992`), `InstrumentAuditionEngine`, `OfflineRenderer`, and
   `PatternWaveformLaneAnalyzer` (lanes must reflect what actually sounds).
   Audit for other `frames.count` assumptions while in there.
3. **Trim rewiring** (`PaulincheAppModel.swift`): delete the
   `instrumentEditorTrim*` trio and their sync/set methods; `canTrim` and
   `applyInstrumentEditorTrim` read the instrument's region;
   post-trim normalization as above. Undo must restore
   `startOffsetFrame`/`endFrame` alongside the frames (the router-executed
   edit capture from `Wire hardware undo/redo…` should cover this — verify).
4. **App editor UI** (`SampleInstrumentEditorView`, `WaveformBeaconOverlay`,
   `AuditionableWaveformView.Beacons`): drop the trimStart/trimEnd handles and
   bindings; add the END handle (green pair with START); replace the orange
   trim shade with dimming of everything *outside* the active region; add an
   END `ParameterRow` (value shows "not set" when nil, right-click precise
   entry sets/clears). "Apply Trim" button stays, keeps `Design.Accent.trim`
   orange as the destructive-action accent.
5. **Control surface** (`ControlSurfacePort.swift`, PaulincheSurfaceKit
   renderer): fourth slot becomes END on E8 — `--` when unset; first left-turn
   from unset anchors at the natural end and decrements from there; turning
   past the natural end clears back to unset. Waveform markers show both
   region edges; drop the scene's dead `trimStartFrame`/`trimEndFrame` fields.
6. **Docs**: update the beacon-colour coupling line in `AGENTS.md` (orange =
   trim *action* only; green = region start/end; blue = loop) and the matching
   `DESIGN.md` section, in the same change.

## Open questions (decide before or during step 1)

- **Exporters** (`WAVExporter`, `OCSPackageExporter`): export the full sample
  data or only the active region? Leaning full-data for the project-level WAV
  export (non-destructive means the data is still yours) and active-region for
  target-lab/player exports (what you hear is what ships to the Amiga) — but
  this deserves a deliberate call.
- **Loop outside the region**: clamp-on-END-move is decided; but should a loop
  be allowed to *start* before START (pre-roll loop)? Current code permits it;
  proposal: keep permitting, only END clamps loop end.
- **Wavetable instruments**: unaffected (their trim lives in
  `WavetableEditor.trimFrames`); confirm nothing on the MK2 wavetable page
  implies an END cell.

## Tests

- Model: clamp invariants, codec round-trip with and without `endFrame`,
  legacy-project decode (missing key → nil).
- Engine: one-shot voice stops at END; loop clamped by END renders correctly;
  audition honors the region.
- Trim: crop + normalization (start→0, end→nil, loop shift), `canTrim` truth
  table, undo restores region fields.
- Surface: projection shows `--`/values for END, encoder set/clear behavior,
  Kit2 two-screen snapshot smoke stays green.

## Validation

`swift test` in both packages, `swift run paulinche inspect-mod` smoke, batch
import over the legacy MOD corpus (regions must decode as unset), then a
hardware pass: audition with END set (hear the truncation), trim from the MK2
page, `/kk-screen` to verify the END cell and waveform markers.
