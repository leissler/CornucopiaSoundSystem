# Pattern Ghost Flags Plan

## Goal

Paulinche should make channel occupancy visible while composing. A note in the
pattern should draw a subtle "ghost flag" behind later rows in the same channel,
showing how long that note is expected to occupy the channel before it naturally
ends, is cut by another note, or continues beyond the local analysis window.

The feature is not just decoration. It answers a tracker-specific composition
question directly in the grid: "Can I safely reuse this channel here, or will I
cut off something that is still playing?"

## Phase 1 Scope

Phase 1 is intentionally pattern-local.

- Analyze only the currently visible/currently edited pattern.
- Draw occupancy spans that start from note events inside that pattern.
- Do not carry active voices in from the previous arrangement position.
- Do not project flags into the next pattern.
- Still represent looped or overlong samples honestly as continuing past the
  pattern boundary.

This keeps the first implementation useful without requiring full song-flow
simulation, previous-pattern state, or arrangement traversal.

## Phase 1 Semantics

Each note event in a channel creates a voice-occupancy span.

- One-shot sample:
  - The flag runs until the calculated sample end.
  - If another note appears first in the same channel, the flag ends at that note
    as a hard cut.
- Looped sample:
  - The flag runs until the next note in the same channel.
  - If there is no later note in the pattern, the flag runs to the pattern end
    and is marked as continuing beyond the pattern.
- One-shot sample longer than the remaining pattern:
  - The flag runs to the pattern end and is marked as continuing beyond the
    pattern.
- Later note in same channel:
  - The previous active flag ends at the later note row with a cut marker.
  - The later note starts its own flag.

The overlay should communicate channel occupancy, not guaranteed audibility.
A sample at volume zero, a very quiet tail, or a loop that is technically still
active are different musical cases, but they all mean the channel is still owned
by that voice until another channel event replaces it.

## Loop And Boundary Treatment

Looped samples are theoretically unbounded. Phase 1 should never pretend that
they naturally end at the pattern boundary.

For a looped sample with no later note in the same pattern:

- draw the flag through the final row;
- use a distinct continuation marker at the bottom edge;
- prefer a dashed or open-ended visual treatment over a normal end cap.

For a one-shot sample whose calculated end lies after the pattern:

- draw the flag through the final row;
- use the same continuation marker, or a related "continues past pattern"
  marker;
- keep this visually distinct from a loop if possible, because a one-shot has a
  real future end while a loop does not.

Phase 2 can add incoming flags from the previous pattern and outgoing flags into
the next pattern. Phase 1 only marks that the local view is incomplete.

## Analysis Model

Add a small analyzer that is independent of the view layer. A possible shape:

```swift
struct PatternGhostFlag {
    var channel: Int
    var startRow: Int
    var endRow: Double
    var sourceRow: Int
    var instrumentID: InstrumentID?
    var endReason: PatternGhostFlagEndReason
}

enum PatternGhostFlagEndReason {
    case naturalEnd
    case cutByNote(row: Int)
    case continuesPastPattern
    case loopContinuesPastPattern
    case unknown
}
```

The analyzer input should be the current pattern, channel count, row count,
song timing, and the instrument/sample data needed to resolve sample length,
loop state, and effective playback rate for the note.

The output is a list of spans. The pattern renderer should only draw those spans;
it should not reimplement playback or duration rules.

## Duration Calculation

For Phase 1, duration should be exact for simple initial note playback:

- resolve the sample or wavetable source used by the note;
- determine whether it is one-shot or looped;
- calculate playback duration from source frame count and note pitch;
- convert seconds into pattern rows using Paulinche's current timing model;
- allow fractional end rows so a sample can visibly end between two rows.

Pitch effects, portamento, arpeggio, tempo changes, and future song-flow effects
can be handled later by a player-semantic simulation. Phase 1 can use the
initial note pitch and mark uncertain cases as approximate or unknown if needed.

## Visual Design

The grid must stay readable. Ghost flags should be quiet background information,
not a second notation system fighting the note text.

Recommended treatment:

- draw inside the channel lane behind note/instrument/effect text;
- use a narrow translucent vertical trail or lane tint;
- natural end: soft cap or small end marker;
- cut by later note: crisp horizontal cut marker at the cutting row;
- loop continues past pattern: dashed trail and open continuation marker;
- one-shot continues past pattern: solid trail with open continuation marker.

The overlay should be toggleable through the command/menu system, but the design
target should be subtle enough that it can be enabled by default later.

## Implemented Phase 1

The first implementation ships the pattern-local version:

- `PatternGhostFlagAnalyzer` lives in `PaulincheCore` and returns render-neutral
  spans for the current pattern.
- Note events use the channel's currently selected instrument, so a note without
  a new instrument column still reflects tracker playback semantics.
- One-shot samples calculate a fractional end row from sample length, start
  offset, note pitch, tuning, tempo, and speed.
- Imported MOD samples with an Amiga period use that period for the local length
  estimate.
- Looped samples and wavetables are treated as continuing voices until a later
  note cuts them or the pattern-local analysis window ends.
- A later note only draws a cut marker if the previous one-shot has not already
  ended naturally.

Current visual treatment:

- The flag lane is a 4 px vertical strip between the note and instrument fields,
  shifted slightly toward the note field so it does not crowd the instrument
  digits.
- Natural one-shot endings use only the rounded flag end; there is no additional
  end line.
- Cut-by-note endings use an orange horizontal marker.
- Continue-past-pattern endings use an open chevron marker.
- Loops that continue past the pattern use the light-blue dashed treatment.
- All other current spans use the turquoise treatment.

## Integration Points

Implementation should keep tracker behavior command-first and avoid embedding
business rules in drawing code.

- Add the analyzer in a model/core layer where it can be unit-tested.
- Feed the analyzer from the current song/pattern/instrument state.
- Recompute when the pattern, instrument sample length, loop settings, tuning,
  tempo, or speed changes.
- Expose the resulting spans to the pattern view model or rendering bridge.
- Draw the overlay in the pattern grid background, below editable cell text and
  selection/cursor affordances.

For Phase 1, recomputing the current pattern on demand should be acceptable.
Caching can come later if large projects make it necessary.

## Tests

Focused tests should cover:

- a short one-shot sample ending inside the pattern;
- a long one-shot sample cut by a later note;
- a long one-shot sample continuing past the pattern end;
- a looped sample cut by a later note;
- a looped sample with no later note marked as continuing past the pattern;
- different note pitches producing different flag lengths;
- fractional end rows.

These tests should validate analyzer output, not rendering pixels.

## Phase 2

Phase 2 extends the analysis window beyond the current pattern.

- Carry active voices from the previous arrangement position into the current
  pattern.
- Mark incoming flags at the top edge of the pattern.
- Project outgoing flags into the next arrangement position.
- Respect arrangement order and future song-flow effects such as pattern break
  and position jump once those semantics exist in Paulinche's playback model.

This phase makes the feature compositionally stronger, but it should not block
the first useful version.

## Phase 3

Phase 3 should use a player-semantic simulation rather than a simple duration
estimate.

- Follow the same event rules as realtime playback and OCS export.
- Account for pitch slide, portamento, arpeggio, speed changes, tempo changes,
  and future song-flow effects.
- Distinguish technical channel occupancy from acoustic audibility when useful.
- Optionally expose inspector details such as "ends at row 23.4" or "cut by row
  18 channel note".

This turns ghost flags from a helpful local overlay into a reliable playback
explanation layer for the tracker.
