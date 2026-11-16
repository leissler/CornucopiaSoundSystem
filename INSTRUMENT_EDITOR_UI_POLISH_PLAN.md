# Instrument Editor UI Polish Plan

Goal: make the instrument editors (sample + wavetable) read like a considered DAW
panel instead of an ad-hoc stack of boxes — more whitespace, clearer grouping,
visible hierarchy, one consistent control vocabulary.

## Current-state audit

Observed in `ContentView.swift` (`InstrumentEditorView`, `WavetableSynthEditorView`,
`SampleInstrumentEditorView`) and `EditorSection.swift`:

1. **Two competing container styles.** `EditorSection` (flat, `secondary.opacity(0.08)`,
   radius 6) vs. `WavetableModulationPanel` (`controlBackgroundColor` 0.65 + stroke
   border, radius 6, checkbox in header). Same screen, two visual languages.
2. **Flat box stack, no second hierarchy level.** The wavetable editor is 10+
   equal-weight boxes in hand-rolled `HStack` rows (3-3-3-1). The lone Noise Burst
   panel sits in a ragged last row next to a `Spacer`. Nothing tells the eye what
   belongs together (timbre vs. LFO vs. envelope).
3. **Section order ignores signal flow.** Oscillator → Table → Variance (a
   *performance* feature) → Filter/RingMod/Sweep → LFOs → Envelopes → Noise → metrics.
   Variance interrupts the sound-design flow.
4. **Three different parameter-row idioms.** `valueSlider` (slider + text field +
   suffix), `IntegerStepperField` (prefix + field + stepper), and ad-hoc rows in
   `InstrumentLevelSection` / Region / Tuning. Label widths hardcoded (54), columns
   don't align across sections.
5. **Uniform spacing kills hierarchy.** Everything is 10–16 pt apart; the gap between
   two unrelated groups equals the gap between a slider and its neighbour. Gestalt
   proximity carries no meaning.
6. **Header is underpowered, footer misplaced.** Title + Close button, then a
   `LabeledContent` name field; copy/paste synth-program icons float in their own
   right-aligned row; static metrics (Type / Samples / Rate / Channels) sit in a
   `Grid` at the very *bottom*.
7. **20 repeated icon buttons.** Every modulation panel carries its own
   init (↺) + randomize (🎲) borderless buttons — visual noise multiplied by 10 panels.
8. **No visual parameter feedback.** Envelopes, LFOs, and the filter are sliders
   only. DAWs communicate these with tiny curves/shape icons; that is the single
   biggest "looks professional" lever.
9. **Silent disabling.** Duty (non-pulse), Frame Scan (frameCount < 2), PWM
   (non-pulse) just grey out with no explanation.
10. **Abbreviation drift.** "Dur" vs "Duration", "Cut Start"/"Cut End", "Amp Env" —
    inconsistent truncation instead of a deliberate label budget.

## Design principles

- **One container vocabulary, two weights.** Group header (naked, uppercase, no box)
  above cards; cards all share one style. Boxes never nest more than one level.
- **Spacing encodes structure.** Between groups `Spacing.xxl` (24), between cards in
  a group `Spacing.md` (12), between rows inside a card `Spacing.sm` (8). Outer
  padding `Spacing.xxl`.
- **Signal-flow order.** Source → Timbre → Modulation → Envelopes → Performance.
- **Columns align.** One parameter-row component, label/value columns aligned per
  card via `Grid`.
- **Show, don't slider.** Small Canvas visualizations where the parameter *is* a
  shape (envelope, LFO, filter).

## Proposals

### P1 — `EditorCard`: unify `EditorSection` + `WavetableModulationPanel`

One card component used by *every* group of controls in both editors:

```
┌─────────────────────────────────────────┐
│ ⏻ FILTER BANK                    ⋯ menu │   header: optional power toggle,
│ ─────────────────────────────────────── │   title, trailing accessory/menu
│ Type      [LP ▾ HP ▾ BP]                │
│ Cutoff    ───────●────────   62 %       │   content rows (ParameterRow)
│ Resonance ────●───────────   35 %       │
└─────────────────────────────────────────┘
```

- Style: `secondary.opacity(0.06)` fill, `Radius.panel` (8), **no stroke border**
  (the fill is enough; borders + fills double the visual weight).
- Header: `Design.Typography.sectionTitle`, tracking +0.5, uppercase, secondary.
  Optional `accent` kept for the beacon-coloured sections (trim/start/loop).
- Modulation cards: power toggle (`power` SFSymbol button style, accent when on)
  replaces the checkbox — DAW convention, reads as "module on/off" not "option".
- Init ↺ / Randomize 🎲 move into a small trailing `Menu` (⋯) per card → removes
  20 always-visible icon buttons; the two actions stay one click away.
- Disabled-off state: header stays full-strength, content at 35 % opacity.
- Context-disabled (e.g. Frame Scan with 1 frame): footnote line in the card,
  e.g. "Needs ≥ 2 frames", instead of silently greyed controls.

### P2 — `ParameterRow`: one row idiom for all scalar parameters

Replaces `valueSlider`, `IntegerStepperField`, and the ad-hoc Level/Tuning rows.

```
Label        ────────●──────────    440.0  Hz
(col 1)      (col 2, flexible)     (col 3) (col 4)
```

- Implemented with `Grid`/`gridColumnAlignment` inside a card so all label and
  value columns align per card.
- Value field: monospaced (`Design.Typography.valueCompact`), right-aligned,
  commits on Enter, clamped (keep existing clamp logic).
- **Double-click on the slider resets to default** — add a `defaultValue:` param.
- Unit always in the trailing suffix column, never in the label.
- Integer parameters use the same row with `step:`-aware formatting (stepper arrows
  optional trailing accessory) so Variance no longer looks like a different app.

### P3 — Wavetable editor: regroup by signal flow, two-level hierarchy

```
[Header band — see P5]
[Waveform display + audition]                        ← hero, full width

SOURCE
  ┌ Oscillator ┐  ┌ Table ┐
  │ Waveform,  │  │ Frames, Frame Size,             │
  │ Interp,    │  │ frame strip (full width)        │
  │ Playback,  │  └─────────────────────────────────┘
  │ Base, Duty │
  └────────────┘

TIMBRE
  [Filter Bank] [Ring Mod] [Timbre Sweep]

MODULATION                                            ← all LFO-shaped panels
  [PWM] [Vibrato] [Tremolo] [Frame Scan]              ← identical row layout:
                                                        Shape / Rate / Depth
ENVELOPES
  [Amplitude] [Pitch] [Noise Burst]

PERFORMANCE
  [Level] [Variance]
```

- Group headers are naked uppercase captions (no box) — the second hierarchy level.
- Cards inside a group flow in a `LazyVGrid(.adaptive(minimum: 240, maximum: 340))`
  instead of hand-rolled 3-per-row `HStack`s → no ragged single-card rows, window
  becomes meaningfully resizable.
- The four LFO cards share one internal layout (Shape / Rate / Depth) so the eye
  learns the pattern once.
- Editor content (below the fixed header band) goes into a `ScrollView`.

### P4 — Sample editor: same vocabulary, calmer weighting

- Order: Waveform (hero) → **Region** (start/end + loop) → **Destructive**
  (normalize/reverse/fade/cross-fade/trim/effect bake) → **Tuning** → **Performance**
  (Level + Variance side by side in the adaptive grid).
- Beacon-coloured labels stay (they are a genuinely good idea — hue links control
  to waveform handle).

### P5 — Header band (both editors), footer removed

```
┌──────────────────────────────────────────────────────────────┐
│ [icon] Name-Field (title2)   WAVETABLE · 32 × 64 · 44.1 kHz  │
│                                    [copy] [paste]    [Close] │
└──────────────────────────────────────────────────────────────┘
```

- Inline-editable name in title typography (no "Name" label row).
- Type + metrics as a secondary-caption line — replaces the bottom metrics `Grid`.
- Copy/paste synth program become header accessories (only for wavetable).

### P6 — Mini-visualizations (the DAW-look lever)

- **Envelope cards:** ~28 pt tall Canvas sketch of the current A(D)SR / start→end
  curve above the sliders, stroke in `Design.Waveform.trace`, updates live.
- **LFO shape picker:** segmented control with SFSymbol-like shape glyphs
  (sine/triangle/saw/square as small `Path` icons) instead of text segments.
- **Filter card:** tiny response sketch (LP/HP/BP curve with cutoff start→end
  gradient region).
- All read-only, cheap Canvas draws; no new interaction surface in this phase.

### P7 — Copy & label pass

- Full words where space allows: "Duration" not "Dur"; "Cutoff Start/End" not
  "Cut Start/End"; card titles Title Case, group headers UPPERCASE.
- Typographic units: "×", "‰"-free percents, "st", "Hz", "s" consistently in the
  suffix column.

## Phasing

1. **Components** — build `EditorCard` + `ParameterRow` (new files, per one-view-per-file
   rule), port `EditorSection` call sites mechanically. No layout changes yet.
2. **Wavetable regroup** — P3 + P5 (header band, group headers, adaptive grid,
   ScrollView, power toggles, ⋯ menu).
3. **Sample editor** — P4 with the same components.
4. **Visualizations** — P6 (envelope, LFO glyphs, filter sketch).
5. **Interaction polish** — double-click-reset, label pass (P7), context-disable
   footnotes.

Each phase builds and is usable on its own; 1–3 are the "professional look" core,
4 is the visible wow, 5 is fit and finish.

## Non-goals (this plan)

- No parameter/model changes, no new synth features.
- No knob controls — sliders are the better fit for trackpad/mouse on macOS and we
  keep the existing text-entry affordance.
- The pattern-side popovers (`MixInstrumentPopover`) are out of scope; they can
  adopt `EditorCard`/`ParameterRow` later.
