# AudioUnit Hosting — Implementation Plan

Branch: `wip/au`. Builds on the technical sketch already in `BACKLOG.md` under
"Instrumenteneditor: Resampling & Plugin-Integration" (Stufe 2 + 3) — read that
first, this plan operationalizes it into files, types, and phases.

## Two user stories

**A — Effect chain bake.** From the sample instrument editor, open an AU effect
chain (any number of AU effects, reorderable, each with its own parameter
UI), audition the chain live looping over the current sample, then **bake**:
render offline and replace the instrument's frames with the processed audio.

**B — Instrument-to-sample bake.** Load an AU instrument (music device), play
notes on it live (through its own UI/patch browser), then **render**: play one
note offline, capture the tail, and create a **new** sample instrument from the
result. Multi-sample (multiple key zones) is explicitly out of scope for this
pass — the data model only has one sample per instrument today; multi-sample
is a follow-up once this vertical slice works for a single zone.

Both are **destructive offline operations**, never realtime plugin routing in
the playback path — this matches the tracker model (ProTracker sample-editor
thinking) and leaves `RealtimePlaybackEngine`/OCS export completely untouched.
Confirmed via research: the realtime renderer treats every `SampleInstrument`
uniformly regardless of how `frames` was produced (imported, `SampleMixer`-
mixed, or AU-rendered) — baking into `frames` + correct `metadata.sampleRate`
is sufficient, no engine changes needed.

## Why a separate engine, not the main one

`RealtimePlaybackEngine` is one hand-rolled `AVAudioSourceNode` doing custom
Paula/OCS DSP — there is no AU-hostable graph there and there shouldn't be
(sample-accurate custom mixing). Every existing preview path in the app
already follows the same convention: a **small, separate `AVAudioEngine`**
per use case (`InstrumentAuditionEngine` for the editor's play/loop buttons,
`ModuleSamplePreviewPlayer`'s player→varispeed→mixer graph for the sample
import assistant). AU hosting follows the same pattern: its own small
engine(s), never touching the realtime graph.

There is currently **zero** AU-hosting code anywhere in the repo (confirmed by
a full grep for `AUAudioUnit`/`AudioComponent`/`AVAudioUnitComponentManager`/
etc.) — this is greenfield. `PaulincheEngine` and `PaulincheIO` already link
`AVFoundation`; no new package dependencies needed, everything is `AVFAudio`/
`AudioToolbox` system framework.

## Shared foundation — `PaulincheEngine/AudioUnit/`

New subfolder, home for everything both stories share (per the backlog's own
"gemeinsamer erster Baustein" suggestion), UI-independent and unit-testable
against Apple's built-in AUs (`AUDelay`, `DLSMusicDevice`) so CI needs no
third-party plugins.

- **`AudioUnitDescriptor.swift`** — `Sendable` value wrapping an
  `AVAudioUnitComponent` (name, manufacturer, componentDescription, `isEffect`/
  `isInstrument`). Discovery via `AVAudioUnitComponentManager.shared()
  .components(matching:)`, wildcard-matched on `componentType` (`kAudioUnitType_Effect`,
  `kAudioUnitType_MusicEffect` for Story A; `kAudioUnitType_MusicDevice` for
  Story B), listing all manufacturers/subtypes.
- **`AudioUnitInstance.swift`** — thin async wrapper: `AVAudioUnit.instantiate(with:options:)`,
  exposes `auAudioUnit: AUAudioUnit`, `fullState`/`fullStateForDocument` get/set
  (the mechanism for copying a live-tweaked patch into a fresh offline-render
  instance — see below), and a `requestViewController` passthrough.
- **`AudioUnitPreviewEngine.swift`** — one small `AVAudioEngine` for realtime
  audition, two modes:
  - *Effect chain* (Story A): `AVAudioPlayerNode` (scheduled with `.loops`,
    buffer built once from the target sample's current `frames`) → chain of
    live `AVAudioUnit` effect nodes, dynamically attached/reconnected whenever
    the chain shape changes → `mainMixerNode` → output.
  - *Instrument* (Story B): one `AVAudioUnit` music device → `mainMixerNode` →
    output. Note on/off via `auAudioUnit.scheduleMIDIEventBlock` (works
    uniformly for any instantiated instrument AU, no need for the
    `AVAudioUnitMIDIInstrument` convenience subclass, though `AVAudioUnit
    .instantiate` returns one automatically for `kAudioUnitType_MusicDevice`
    components and its `startNote`/`stopNote` are a fine alternative).
- **`AudioUnitOfflineRenderer.swift`** — the actual "bake". Builds a **fresh**
  `AVAudioEngine` in `.offline` manual rendering mode with **fresh**
  `AVAudioUnit` instance(s) of the same component(s), `fullState`-copied from
  the live preview instance(s) so the baked result matches exactly what was
  auditioned. Two render sources:
  - `.sampleBuffer(frames:sampleRate:)` — schedule once (not looped), render
    until input is exhausted, then keep pulling render blocks while
    RMS-per-chunk stays above a silence floor (tail rendering for
    reverb/delay), capped at a safety maximum.
  - `.midiNote(pitch:velocity:holdSeconds:)` — schedule a note-on at t=0,
    note-off at `holdSeconds`, keep rendering through the release tail with
    the same silence-detection/cap.
  Returns raw `[Float]` + the engine's render sample rate. Runs off-main
  (this is an `async` call).
- **`MonoDownmix.swift`** — stereo→mono averaging helper (Paula is mono; AU
  output may be stereo). Applied right after offline rendering, before
  constructing a `SampleInstrument`.

`SampleMixer.mix(layers:options:)` in `PaulincheCore` is the precedent for
"build a `SampleInstrument` from raw rendered `[Float]` + a sample rate" —
both stories' final step mirrors that construction exactly (mono
`SampleMetadata`, `rootNote`, normalized frames).

## Story A — Effect chain bake

**Entry point.** `SampleInstrumentEditorView`'s Destructive card, beside
"Apply Trim" (same
`.buttonStyle(.bordered)` row) — add "Apply Effects…" there. Opens an
item-driven sheet (`pendingEffectChainBake: EffectChainBakeContext?`, same
`.sheet(item:)` shape as the existing mix popover's `pendingInstrumentMix`),
carrying the target instrument index and a snapshot of its current frames.

**UI — `AUEffectChainView.swift`.**
- Ordered list of effect slots: name/manufacturer, bypass toggle, "Edit…"
  (opens `AudioUnitParameterHostView` — see below — in a popover), remove,
  drag-to-reorder.
- "+ Add Effect" → `AudioUnitPickerView` (grouped-by-manufacturer list from
  `AudioUnitDescriptor` discovery, searchable).
- Preview toggle: loops the sample through the live chain via
  `AudioUnitPreviewEngine`, rebuilding the live graph whenever a slot is
  added/removed/reordered/bypassed.
- "Bake" button: stops preview, runs `AudioUnitOfflineRenderer` with
  `.sampleBuffer` over the full current `frames`, mono-downmixes, commits.

**Commit convention — mirrors `applyInstrumentEditorTrim`/`trimSample` exactly**
(the established "destructive in-place edit" pattern, not the command/undo
path): `captureManualUndoSnapshot()` → `sample.replaceFrames(baked)` (the
*only* supported way to mutate `frames`) → update `sample.metadata` (new
`frameCount`, `sampleRate` if the render rate differs from the source) →
`state.song.instruments[index] = .sample(sample)` → `refreshRealtimeSongIfPlaying()`
→ `refreshProjection()` → `restartInstrumentPreviewIfActive(at:)`.

**Loop/start-offset handling.** A baked chain can change sample length
(reverb/delay tails) and reshuffle transients, so old `loop`/`startOffsetFrame`
indices are no longer meaningful — **reset both to nil/0** on bake and surface
a clear status message ("Baked 2 effects onto Lead — loop and start offset
were reset"). `rootNote`, `fineTuneCents`, `defaultVolume`,
`outputLevel`, `variance` are untouched (not frame-position-dependent).

## Story B — Instrument-to-sample bake

**Entry point.** New Import-menu item "Import AU Instrument…" next to
"Import Samples From Module…" in `ContentView.swift`'s Import `Menu` —
same sheet-bool wiring convention: `model.isShowingAUInstrumentImport` +
`model.showAUInstrumentImport()` + a `.sheet(isPresented:)` declaration
alongside the existing `ModuleSampleImportAssistantView` one.

**UI — `AUInstrumentImportAssistantView.swift`**, mirroring
`ModuleSampleImportAssistantView`'s wizard shape (own `@Observable` assistant
model, step pills, header/content/footer) but with fewer, AU-specific steps:

1. **Choose Instrument** — `AudioUnitPickerView` filtered to
   `kAudioUnitType_MusicDevice`, instantiate live on selection.
2. **Play & Render** — one screen combining:
   - `AudioUnitParameterHostView` for the live instance (custom AU view if
     `requestViewController` returns one, else the generic parameter-tree
     fallback) so the user can browse patches/presets while listening.
   - Note picker (reuse the same `Picker` + `Note(midiNote:)` pattern as the
     sample editor's Tuning Key), velocity slider, hold-duration field.
   - "Preview" — press-and-hold sends note-on at mouse-down / note-off at
     mouse-up through `AudioUnitPreviewEngine`, live.
   - "Render Sample" — runs `AudioUnitOfflineRenderer` with `.midiNote(...)`
     against a **fresh** instance whose `fullState` is copied from the live
     one (so the rendered patch matches what was just heard), mono-downmixes,
     shows the result in a `SampleWaveformView` for review; re-renderable.
3. **Create Instrument** — builds a `SampleInstrument` the same way
   `SampleMixer.mix` does (mono `SampleMetadata`, `rootNote` = the note that
   was rendered, name from the AU + note), then commits via
   `model.commitAUInstrumentRender(_:)`, which is `commitMixedInstrument`
   verbatim: `execute(.importSampleInstruments, payload: .instruments([.sample(rendered)]))`
   — fully undoable through the existing command path, no new command needed.

Loop points are **not** set automatically — the user adjusts the sample
editor's loop controls afterward if the rendered instrument should loop. Keeps
this feature's surface small and leaves the musical decision explicit.

## Shared parameter/view hosting — `AudioUnitParameterHostView.swift`

One component, used by both stories (effect "Edit…" popover, instrument
patch screen):
- On appear, calls `auAudioUnit.requestViewController { viewController in … }`.
- If non-nil: wraps the `NSViewController` via an `NSViewControllerRepresentable`,
  sized from the VC's `preferredContentSize` (falling back to a reasonable
  min/max if zero).
- If nil: SwiftUI-built generic parameter list, walking
  `auAudioUnit.parameterTree?.allParameters` — one row per `AUParameter`
  (name, `min...max` slider, current value), writes go straight to
  `parameter.value`; also registers an `AUParameterObserverToken` via
  `parameterTree.token(byAddingParameterObserver:)` so externally-driven
  changes (the plugin's own internal automation, if any) reflect back.

## Testing

Per the backlog's own suggestion: cover the `PaulincheEngine/AudioUnit` layer
in `PaulincheEngineTests` against Apple's **built-in** AUs so CI needs no
third-party plugin installs —
- `AUDelay` (`kAudioUnitType_Effect`) for the offline effect-render path:
  discovery finds it, offline render of a short buffer produces non-empty,
  non-silent output, tail rendering actually extends past the input length
  and eventually terminates (bounded time), mono downmix halves channel count
  correctly.
- `DLSMusicDevice` (`kAudioUnitType_MusicDevice`) for the offline instrument
  path: discovery finds it, a rendered note produces non-silent audio,
  render terminates within the safety cap.

These validate the riskiest new API surface (manual rendering mode, MIDI
scheduling, tail detection) without any UI, and without needing real speaker
output or a running app.

## Phasing

1. ✅ **Engine foundation** — `AudioUnitDescriptor`, `AudioUnitInstance`,
   `AudioUnitOfflineRenderer`, `MonoDownmix`. Covered by
   `AudioUnitOfflineRendererTests` against `AUDelay`/`DLSMusicDevice` — the
   delay test confirms tail rendering genuinely extends output past the dry
   input length, i.e. manual rendering mode + silence-tail detection work
   end to end on real AUs, not just in theory.
2. ✅ **Live preview engine** — `AudioUnitEffectChainPreviewEngine` +
   `AudioUnitInstrumentPreviewEngine`. Covered by
   `AudioUnitPreviewEngineTests` (start, mid-playback chain rebuild, note
   on/off, teardown) against the same built-in AUs — no crashes. Actually
   *hearing* the result still needs a human at speakers.
3. ✅ **Shared SwiftUI chrome** — `AudioUnitPickerView`,
   `AudioUnitParameterHostView` (custom-view hosting via
   `requestViewController`, generic `parameterTree`-walking fallback).
4. ✅ **Story A** — `AUEffectChainView`, model wiring
   (`PendingEffectChainBake`, `commitEffectChainBake`), "Apply Effects…"
   entry point in the sample editor's Region card.
5. ✅ **Story B** — `AUInstrumentImportAssistant.swift` (model + three-step
   wizard view), model wiring (`commitAUInstrumentRender`,
   `isShowingAUInstrumentImport`), "Import AU Instrument…" entry point in
   the Import menu.

All five phases build cleanly (`swift build`), the full test suite passes
(`swift test`), and the app launches without crashing. **What's *not* yet
verified — needs a human at speakers, on real third-party plugins, not just
Apple's built-ins:**
- Actually hearing correct, glitch-free audio through both preview engines.
- A real custom AU view (`requestViewController`) rendering and resizing
  correctly inside `AudioUnitViewControllerHost` — only the generic
  parameter-list fallback path is exercised by the built-in AUs used in
  tests (`AUDelay`/`DLSMusicDevice` have no custom Cocoa/SwiftUI views).
- Drag-free reordering via the up/down chevrons feels right in practice
  (chosen over `List.onMove` deliberately, see below).
- Bake quality/timing on a real reverb/delay-heavy effect and a real
  synth patch with a long release tail.

## Open questions / deliberate calls

- **Effect slots reorder via up/down buttons, not `List.onMove` drag.**
  macOS `List` drag-to-reorder needs an edit-mode affordance to feel
  reliable and wasn't verifiable without a human clicking around; explicit
  chevrons are unambiguous and match the app's existing explicit-buttons
  idiom elsewhere (groove step ±, order grid). Revisit if drag turns out to
  matter once someone's actually used this.
- **Effect chain state is ephemeral, not persisted in the song file.** Only
  the *baked audio* survives (the whole point — Amiga has no AU host). The
  chain itself (which effects, in what order, what settings) lives only in
  the sheet's `@State` for this session; closing without baking discards it.
  No `AUAudioUnit.fullState` gets written into `SampleInstrument`. Revisit
  only if "reapply last chain" turns out to be a real workflow ask.
- **Stereo AU output is always downmixed to mono** immediately after
  rendering, matching Paula/the rest of the sample pipeline — no stereo
  sample instruments anywhere else in the model either.
- **Multi-sample (Story B) is explicitly deferred.** The data model has one
  sample per instrument; multiple key zones is a follow-up once this single-
  zone slice is proven out.

## Non-goals

- No VST3 hosting (see backlog rationale — AU covers the practical case on
  macOS, VST3 hosting is a C++ SDK integration effort with little payoff
  here).
- No realtime AU routing in the playback/pattern-play path — everything here
  is an offline, one-shot bake.
- No preset persistence/reapply UI in this pass (see above).
