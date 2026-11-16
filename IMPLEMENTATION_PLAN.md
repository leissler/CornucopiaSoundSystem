# Paulinche Implementation Plan

Paulinche is a native macOS Amiga-style four-channel tracker and play routine.
The core format is MOD-like, but instruments can be either classic samples or
compact wavetable/chip instruments, so chip-sound music does not require long
rendered samples.

A central product goal is importing old four-channel `.mod` files, then
enhancing and remixing them with Paulinche's hybrid sample + wavetable engine.
MOD export is explicitly not a goal: Paulinche can represent more than MOD can,
so imported modules are treated as source material for native `.paulinche`
projects.

The main product constraint is remote-control-first operation: every important
tracker function must be addressable through the Komplete Kontrol S25 surface.
`CompleteControl` is still evolving, so Paulinche should depend on it through a
small adapter boundary rather than importing specific middleware concepts
throughout the app. The stable assumption is the hardware shape: 9 segmented
LCDs, 8 touch encoders, transport/navigation buttons, main encoder, pitch/mod
touch strips, 25-key RGB light guide, and MIDI key input.

## Architecture

### Module Layout

- `PaulincheCore`
  - Song model, pattern data, instruments, effect commands, format codec.
  - No UI, no AudioUnit, deterministic and test-heavy.
- `PaulincheEngine`
  - Real-time four-channel playback, mixer, resampler, wavetable synth voices,
    Paula-style period/volume behavior, render-to-buffer API.
- `PaulincheDocument`
  - macOS document integration, undo model, import/export, autosave.
- `PaulincheApp`
  - SwiftUI app shell, AppKit bridges where SwiftUI is weak for tracker editing.
- `PaulincheControl`
  - Integration boundary for the S25 hardware via `CompleteControl`.
  - Owns Paulinche's logical control-surface model, command bindings, focus
    routing, display pages, encoder pages, transport buttons, and light guide
    feedback.
  - Keeps app code independent of concrete `CompleteControl` APIs while that
    package is still under development.

### Core Principle

The UI must not own behavior. Every action goes through a command layer:

```text
S25 surface input
Keyboard shortcuts
Mouse / trackpad UI
Menu commands
Automation / tests
        |
        v
PaulincheCommand -> AppState / Engine / Document
        |
        v
UI projection + S25 projection
```

This keeps "remote control first" enforceable: if a feature has no command, it
is not considered implemented.

### Control Surface Adapter Boundary

Paulinche should define its own small protocol for controller hardware and let
the S25 implementation adapt whatever `CompleteControl` exposes at that time:

```text
CompleteControl evolving API
        |
        v
S25HardwareAdapter
        |
        v
PaulincheControlSurfacePort
        |
        v
PaulincheCommand routing + state projection
```

The port should be phrased in product terms, not driver terms:

- render display cells: status, labels, values, meters, page indicators
- set button lamp states: off, dim, on, blink
- set key colors for notes and channel activity
- receive semantic control events: encoder turn/touch, button down/up, strip
  value, key note on/off
- expose capability flags so the app can run without hardware or with a future
  S49/S61-style variant.

This lets the tracker design move forward now while `CompleteControl` continues
to change internally.

### System Graph

```mermaid
flowchart TB
    subgraph Inputs
        S25[Komplete Kontrol S25]
        MIDI[CoreMIDI input]
        Keys[Mac keyboard]
        Mouse[Mouse / trackpad]
        Menu[Menus / shortcuts]
    end

    subgraph Control
        Adapter[S25 hardware adapter]
        Port[PaulincheControlSurfacePort]
        Commands[PaulincheCommand registry]
        Router[Focus and command router]
    end

    subgraph State
        AppState[App state]
        Song[Song document]
        Undo[Undo stack]
        Snapshot[Playback snapshot]
    end

    subgraph Output
        UI[SwiftUI / AppKit UI]
        Surface[S25 displays / LEDs / light guide]
        Engine[Audio engine]
        File[Native file / MOD import]
    end

    S25 --> Adapter --> Port --> Router
    MIDI --> Router
    Keys --> Commands
    Mouse --> Commands
    Menu --> Commands
    Router --> Commands
    Commands --> AppState
    Commands --> Undo
    AppState --> Song
    Song --> Snapshot --> Engine
    AppState --> UI
    AppState --> Surface
    Song --> File
```

### Editing Data Flow

```mermaid
sequenceDiagram
    participant User
    participant Input as Input source
    participant Router as Command router
    participant State as App state
    participant Doc as Song document
    participant Audio as Playback engine
    participant UI as UI + S25 projection

    User->>Input: note, button, encoder, key, or menu action
    Input->>Router: semantic event
    Router->>State: execute PaulincheCommand
    State->>Doc: mutate song / cursor / selection
    State->>Audio: publish new playback snapshot
    State->>UI: publish state projection
    UI-->>User: redraw tracker and update S25 feedback
```

## S25 Control Model

The S25 should feel like a compact tracker control surface, not a generic MIDI
keyboard bolted onto the app. The mapping below is the product target; the
implementation can adapt as the hardware library matures.

### Display Layout

The nine LCDs are treated as one status display plus eight working displays:

- LCD 0: global context
  - row/order position, tempo/speed, edit/play/record state, current surface page
- LCDs 1-4: the four Amiga channels
  - channel name/color, current note/instrument/effect, level meter or volume
- LCDs 5-8: focused edit controls
  - selected instrument parameters, effect argument fields, browser entries, or
    wavetable controls depending on page

This preserves the natural 8-encoder layout while keeping the tracker-specific
four-channel identity visible at all times.

### Surface Pages

- `Pattern`: navigate rows/orders, select channel, edit note/instrument/effect.
- `Instrument`: browse instruments, audition, adjust sample or chip parameters.
- `Wavetable`: waveform, duty, table frame, envelope/macro, vibrato, detune.
- `Mixer`: four channel volumes/pans plus master and mute/solo.
- `Transport`: tempo, speed, loop region, follow mode, render/export shortcuts.
- `Browser`: sample library banks, imported MOD samples, chip presets, recent
  instruments.

Page left/right switches pages. Holding shift while paging switches banks within
the current page, for example chip oscillator bank vs envelope bank.

### Encoders

The eight touch encoders should always edit visible values:

- Pattern page:
  - 1: row step
  - 2: order/pattern
  - 3: channel
  - 4: note or octave
  - 5: instrument
  - 6: volume column
  - 7: effect command
  - 8: effect argument
- Instrument page:
  - sample instruments: volume, finetune, loop start, loop end, transpose,
    playback mode, trim start, trim end
  - chip instruments: waveform, duty, octave, detune, attack, decay/sustain,
    release, output level
- Wavetable page:
  - frame, frame scan, interpolation, phase reset, pulse width, vibrato rate,
    vibrato depth, table modulation amount
- Mixer page:
  - channels 1-4 volume on encoders 1-4
  - channels 1-4 pan or stereo placement on encoders 5-8

Encoder touch should temporarily expand the touched parameter on LCD 0, showing
the full name, precise value, and target channel/instrument.

### Buttons

- Play: start playback from current position.
- Stop: stop; second press returns to song start or current edit anchor.
- Record: toggles input-arm only. It never starts playback by itself.
- Loop: cycles independently through Off, Pattern, and Arrangement. Pattern
  repeats the current arrangement position; Arrangement repeats the active
  playback span. Record toggles input-arm only and never overrides either mode.
- Rewind/Fast-forward: previous/next row block; with shift, previous/next order.
- Page left/right: surface page navigation.
- Browse/Preset up/down: instrument and preset navigation.
- Back: leave modal browser/detail page.
- Directional navigation: cursor movement in pattern/order/instrument lists.
- Main encoder: coarse navigation; row movement in pattern, list movement in
  browser, order movement when order list is focused.

The LEDs must mirror tracker state: play lit during playback, record lit in edit
entry mode, loop lit when looped, page buttons dim/lit based on available pages,
and channel-related buttons blink only for transient feedback.

### Keybed And Light Guide

The keybed is both musical input and visual feedback:

- white/black keys enter notes for the selected instrument in edit mode.
- light guide shows current edit octave and scale hints.
- playback activity colors notes by channel:
  - channel 1: red
  - channel 2: amber
  - channel 3: green
  - channel 4: blue
- selected instrument preview uses a distinct highlight.
- invalid/out-of-range notes are dimmed rather than hidden.

For chip instruments, the keybed should make transposition and octave mistakes
obvious: root note and current octave get stable markers.

### Touch Strips

- Pitch strip:
  - live pitch bend while auditioning
  - fine value scrub when editing an effect argument
  - optional period slide preview for chip instruments
- Mod strip:
  - modulation preview for wavetable/chip parameters
  - quick volume or filter-like macro if the selected instrument defines one

The strips should not be required for essential editing because they are less
precise than encoders. They are performance and preview controls.

### S25 Page Graph

```mermaid
stateDiagram-v2
    [*] --> Pattern
    Pattern --> Instrument: Page Right
    Instrument --> Wavetable: Page Right
    Wavetable --> Mixer: Page Right
    Mixer --> Transport: Page Right
    Transport --> Browser: Page Right
    Browser --> Pattern: Page Right

    Pattern --> Browser: Browse
    Instrument --> Browser: Browse
    Browser --> Instrument: Back / Select

    Pattern --> Transport: Shift + Transport
    Transport --> Pattern: Back

    Pattern --> PatternBank: Shift + Page
    Instrument --> InstrumentBank: Shift + Page
    Wavetable --> WavetableBank: Shift + Page
```

### S25 Display Ownership

```mermaid
flowchart LR
    L0[LCD 0<br/>global status]
    L1[LCD 1<br/>channel 1]
    L2[LCD 2<br/>channel 2]
    L3[LCD 3<br/>channel 3]
    L4[LCD 4<br/>channel 4]
    L5[LCD 5<br/>focus param 1]
    L6[LCD 6<br/>focus param 2]
    L7[LCD 7<br/>focus param 3]
    L8[LCD 8<br/>focus param 4]

    E1[Encoder 1] --> L1
    E2[Encoder 2] --> L2
    E3[Encoder 3] --> L3
    E4[Encoder 4] --> L4
    E5[Encoder 5] --> L5
    E6[Encoder 6] --> L6
    E7[Encoder 7] --> L7
    E8[Encoder 8] --> L8
```

## Version 0.1 Scope

Version 0.1 should be the first musically useful build. It does not need final
ProTracker-perfect playback, but it must support the complete loop of importing
old `.mod` files, loading new sounds, recording notes, arranging patterns, and
saving a native remix project.

### Required User Stories

- Load a mono or stereo sample file, convert it into a tracker sample
  instrument, tune it, set volume, and set a simple loop.
- Import a classic four-channel `.mod` and preserve its orders, patterns,
  sample instruments, tempo/speed, finetune, loop points, and common effects
  well enough to start remixing.
- Extract imported MOD samples into the project instrument list and make them
  available in a dedicated "Imported" sample bank.
- Browse a built-in sample library with several thematic banks, then load a
  selected sample as an instrument.
- Create or select a chip/wavetable instrument and edit at least the basic sound
  shape: waveform, duty/table frame, envelope, vibrato, level.
- Real-time record notes from CoreMIDI or the S25 keybed into a four-channel
  pattern while playback is running.
- Step-record notes from the S25 keybed or Mac keyboard while record is armed
  and playback is stopped.
- Edit tracker cells manually: note, instrument, volume, effect command,
  effect argument.
- Arrange patterns in an order list and play the full arrangement.
- Save and reopen the native project with samples and wavetable instruments.
- Control transport, pattern navigation, recording, instrument selection, and
  core sound parameters from the S25.

### Version 0.1 Feature Boundary

Included:

- Native `.paulinche` project files.
- MOD import as a first-class workflow.
- WAV/AIFF sample import through AVFoundation.
- Sample library browser with themed banks.
- Four-channel tracker playback with sample and chip instruments.
- MIDI input recording with quantization to tracker rows.
- Pattern editor, order/arranger list, instrument list, compact inspector.
- Basic wavetable/chip editor.
- S25 status and editing pages.
- Offline render to WAV if engine architecture makes it cheap.

Deferred:

- Full ProTracker effect accuracy beyond the common remix-critical subset.
- Advanced sample slicing, destructive waveform editing, and time stretching.
- Plugin hosting.
- Arbitrary track counts.
- MOD export.
- Complex modulation matrix.

Not planned:

- Exporting edited projects back to `.mod`. Imported MODs become native
  Paulinche projects because wavetable instruments, richer metadata, library
  references, and future hybrid effects cannot be represented safely in MOD.

### Version 0.1 Roadmap

```mermaid
gantt
    title Paulinche Version 0.1 Roadmap
    dateFormat  YYYY-MM-DD
    axisFormat  %m/%d

    section Foundation
    Project skeleton and command registry      :m0, 2026-06-25, 5d
    Song model and native V0 format            :m1, after m0, 7d
    Core Audio playback skeleton               :m2, after m1, 7d

    section Sound Sources
    MOD import MVP                             :m3, after m2, 7d
    WAV/AIFF sample import                     :m4, after m2, 5d
    Sample library banks and browser model     :m5, after m4, 6d
    Sample instrument playback and looping     :m6, after m3, 5d
    Chip/wavetable oscillator MVP              :m7, after m6, 7d

    section Editing
    Pattern grid MVP                           :m8, after m2, 8d
    MIDI live recording into patterns          :m9, after m8, 7d
    Step recording and manual cell editing     :m10, after m8, 6d
    Order list / arranger MVP                  :m11, after m9, 5d

    section Control Surface
    S25 adapter boundary                       :m12, after m0, 5d
    S25 transport and status page              :m13, after m12, 4d
    S25 pattern and instrument pages           :m14, after m13, 7d

    section Version 0.1
    Save/reopen full project                   :m15, after m11, 5d
    End-to-end MOD remix smoke test            :m16, after m15, 3d
```

The dates are planning anchors, not commitments. The dependency order matters
more than the calendar.

### MIDI Recording Flow

```mermaid
flowchart TB
    MIDIIn[CoreMIDI note input] --> Monitor[Input monitor]
    S25Keys[S25 keybed] --> Monitor
    Monitor --> Audition[Audition selected instrument]
    Monitor --> RecCheck{Record enabled?}
    RecCheck -- no --> Light[Update light guide only]
    RecCheck -- yes --> PlayCheck{Playback running?}
    PlayCheck -- yes --> Realtime[Real-time record at playback row]
    PlayCheck -- no --> Step[Step-record at edit cursor]
    Realtime --> Quantize[Quantize to current row grid]
    Step --> Quantize
    Quantize --> VoicePick[Choose target channel]
    VoicePick --> Cell[Write note + instrument cell]
    Cell --> Advance[Advance cursor by step size when step-recording]
    Cell --> Snapshot[Publish playback snapshot]
    Snapshot --> Engine[Audio engine]
    Advance --> UI[Pattern UI and S25 update]
```

Recording policy for V0.1:

- Record is input-arm, not a transport command. Pressing Record never starts
  playback; Play, Space, and Run From Start remain separate transport actions.
- With record armed and playback running, incoming CoreMIDI or S25 keybed notes
  are real-time-recorded into the pattern at the current playback row. A
  metronome/click can be added as an optional playback aid, independent from
  the record-arm state.
- With record armed and playback stopped, incoming notes are step-recorded at
  the edit cursor and advance by the configured step size.
- With record disarmed, incoming notes audition the selected instrument and
  update input feedback only. They must not write pattern cells.
- One selected target channel for predictable tracker behavior.
- Optional auto-channel mode can pick the first free channel later.
- Quantization is row-based, not PPQ-based.
- Note-off records either a note cut command or nothing, depending on selected
  recording mode.
- Overdub is explicit; recording over existing cells should require replace mode
  or a clear visual warning.

### Arranger Flow

```mermaid
flowchart LR
    PatternPool[Pattern pool] --> OrderList[Order list]
    OrderList --> SongTimeline[Song playback timeline]
    OrderList --> Commands[Insert / duplicate / move / delete]
    Commands --> OrderList
    PatternEditor[Pattern editor] --> PatternPool
    S25[S25 main encoder + buttons] --> Commands
    UI[Arranger UI] --> Commands
```

Arranger MVP:

- order list references pattern IDs, not copied pattern data.
- commands: insert pattern, duplicate current pattern, clone reference, move up,
  move down, delete order entry.
- playback follows order list and exposes current order + row to UI and S25.
- Arrangement looping is the primary transport loop concept: the user can mark
  a small range of related order entries and refine them in a loop.
- Pattern loop and block loop remain separate explicit edit/preview states.
- Record arming is independent of transport looping. Composers explicitly select
  Pattern or Arrangement on the three-state Loop control when they want a live
  recording pass to repeat.

### MOD Import Flow

```mermaid
flowchart TB
    ModFile[Classic .mod file] --> Parser[MOD parser]
    Parser --> Header[Title / order table / song length]
    Parser --> Samples[31 sample descriptors]
    Parser --> Patterns[Pattern data]
    Parser --> Effects[Effect commands]

    Samples --> Instruments[Sample instruments]
    Patterns --> NativePatterns[Native patterns]
    Effects --> EffectMap[Common effect mapping]
    Header --> NativeSong[Native song]
    Instruments --> ImportedBank[Imported sample bank]
    NativePatterns --> NativeSong
    EffectMap --> NativeSong
    NativeSong --> Project[.paulinche remix project]
```

MOD import MVP:

- Support common ProTracker signatures: `M.K.`, `M!K!`, `4CHN`, `FLT4`.
- Read title, order table, pattern count, 31 sample headers, sample data, loops,
  finetune, volume, tempo/speed effects, and four-channel pattern cells.
- Preserve unsupported effects as explicit native effect placeholders so the
  user can see and replace them instead of silently losing information.
- Store imported sample names and source indices, and expose them as an
  "Imported from MOD" bank in the sample browser.
- Keep the original imported data read-only enough to allow later reimport or
  comparison, but edits happen in the native song model.

### Sample Library Flow

```mermaid
flowchart LR
    LibraryRoot[Sample library root] --> Banks[Thematic banks]
    Banks --> Bank[Bank manifest]
    Bank --> Samples[Sample files]
    Bank --> Tags[Tags / type / pitch / license]
    Samples --> Preview[Audition preview]
    Preview --> Instrument[Create sample instrument]
    Instrument --> Song[Project instrument list]
    Imported[Imported MOD samples] --> Banks
    UserFolders[User sample folders] --> Banks
```

Sample library MVP:

- Library is organized by banks, not one flat folder.
- Each bank has a manifest with display name, category, tags, optional root
  pitch, loop hints, author/license notes, and relative file paths.
- Initial thematic banks should be small but useful, for example:
  - `Amiga Drums`
  - `Chip Percussion`
  - `Bass Hits`
  - `Stabs And Chords`
  - `Noise And FX`
  - `Imported From MOD`
- Browser supports bank, tag, text search, preview, and "load as instrument".
- S25 browser page should show bank names on the displays first, then samples
  within a selected bank.

### Wavetable Editing Flow

```mermaid
flowchart TB
    Preset[Chip preset or blank instrument] --> Frames[Wavetable frames]
    Frames --> Editor[Wavetable editor]
    Editor --> Params[Oscillator parameters]
    Params --> Preview[Live preview voice]
    Preview --> Snapshot[Playback snapshot]
    Snapshot --> Engine[Hybrid engine]
    Editor --> File[Save in native project]

    S25Encoders[S25 encoders] --> Params
    ModStrip[Mod strip] --> Preview
    UIWave[Waveform UI] --> Editor
```

Wavetable MVP:

- Enough editing to make chip sounds, not a full wavetable workstation.
- Start with generated frames: pulse, saw, triangle, noise, and simple drawn
  frame.
- Support frame count, frame size, loop mode, interpolation, duty/pulse width,
  envelope, vibrato, and output level.
- The "cutting" workflow should mean trimming/selecting/looping wavetable frames
  and shaping a single-cycle frame. Destructive sample-style slicing can wait.

## Milestones

### M0 - Project Skeleton And Contracts

Goal: create the project shape and lock down the fundamental interfaces before
UI work begins.

Deliverables:

- Swift package and macOS app project under `Paulinche`.
- Local package dependency on `../CompleteControl`.
- Initial modules: `PaulincheCore`, `PaulincheEngine`, `PaulincheControl`,
  `PaulincheApp`.
- `PaulincheCommand` registry with IDs, labels, categories, availability,
  undo metadata, and optional parameter payloads.
- Minimal app state model: song, cursor, selection, playback state, focus area.
- Test target for core model and command routing.

Exit criteria:

- App launches as a blank tracker shell.
- Command registry can execute at least transport and cursor commands.
- S25 adapter can connect through the current `CompleteControl` API and show an
  app status page through Paulinche's own control-surface port.

### M1 - Song Model And File Format V0

Goal: define the internal data model and a versioned MOD-like container.

Deliverables:

- Four-channel song model:
  - orders / sequence table
  - patterns with rows and four tracks
  - note, instrument, volume, effect command, effect argument
  - tempo, speed, title, metadata
- Instrument model:
  - `sample` instrument with loop points, finetune, default volume
  - `wavetable` instrument with frames, interpolation mode, loop mode
  - common envelope / macro placeholders, even if minimal initially
- Binary file format `paulinche` V0:
  - magic, version, endian marker
  - chunk table
  - song chunk, pattern chunk, instrument chunks, sample data chunks
  - forward-compatible unknown chunk skipping
- JSON debug dump for tests and diffing.
- Import subset for classic four-channel MOD as an early core feature: notes,
  sample headers/data, pattern/order data, loops, finetune, tempo/speed, and
  common effects.
- Sample library model:
  - bank manifest
  - tags and categories
  - imported MOD sample bank
  - user library root placeholders

Exit criteria:

- Round-trip tests for empty song, sample song, wavetable song.
- Imported MOD data maps into the internal model without playback yet.
- Sample library manifests can be loaded and queried by bank/tag.

### M2 - Playback Engine Prototype

Goal: produce correct-enough Amiga-style audio from the model.

Deliverables:

- Pull-based render API suitable for Core Audio:
  - no allocations in the real-time render path
  - immutable playback snapshot handed to audio thread
  - lock-free or double-buffered state updates from editor thread
- Four Paula-style channels:
  - period to frequency conversion
  - sample start/loop playback
  - volume
  - basic panning layout
- Initial tracker timing:
  - speed/tick handling
  - BPM tempo
  - pattern row advancement
- Basic effects:
  - arpeggio
  - pitch slide up/down
  - volume slide
  - set volume
  - pattern break / position jump
  - set speed/BPM
- Offline render test harness.

Exit criteria:

- App can play an imported or generated four-channel sample song.
- Offline render hashes are stable for fixture songs.
- Audio callback passes an allocation audit.

### M3 - Wavetable / Chip Instrument Engine

Goal: make compact chip instruments first-class, not sample export hacks.

Deliverables:

- Wavetable oscillator per tracker channel:
  - single-cycle frames
  - nearest / linear interpolation modes
  - phase reset options
  - optional frame scan position
- Built-in wave sources:
  - pulse with duty
  - saw
  - triangle
  - noise / LFSR-style noise
  - user wavetable frames
- Chip parameter set:
  - waveform
  - duty
  - detune
  - vibrato depth/rate
  - simple ADSR or tracker-friendly volume macro
  - table position / scan rate
- Effect command extension for wavetable parameters.
- Tiny instrument editor model independent of UI.

Exit criteria:

- A song can mix sample instruments and wavetable instruments across the same
  four channels.
- Chip instrument state is saved in the native file format.
- Offline fixtures cover wavetable playback and parameter changes.

### M4 - Native Tracker Editor MVP

Goal: a usable macOS tracker with precise keyboard and command behavior.

Deliverables:

- SwiftUI app shell:
  - document window
  - transport/status bar
  - pattern editor
  - order list
  - instrument list
  - inspector
- AppKit-backed pattern grid if needed:
  - stable monospace layout
  - row cursor
  - channel columns
  - note entry
  - instrument/effect entry
  - selection and edit modes
  - high-performance scrolling
- Undo/redo for all edit commands.
- Playback cursor follows the engine.
- Minimal sample import.

Exit criteria:

- User can create a song, enter notes/effects, add instruments, play, stop,
  save, reopen.
- Every edit path uses `PaulincheCommand`.

### M5 - Remote-Control-First Surface Integration

Goal: the S25 controls the tracker without being an afterthought.

Deliverables:

- `PaulincheControl` command binding layer:
  - maps controller events to `PaulincheCommand`
  - supports focus modes: pattern, instrument, transport, mixer, browser
  - exposes the same commands to keyboard/menu UI
- S25 display pages:
  - status page: song, position, tempo, speed
  - pattern page: current row/channel/note/effect
  - instrument page: selected instrument and key parameters
  - mixer page: four channel volumes/pans plus master
  - wavetable page: oscillator/duty/envelope/table controls
- Encoder pages:
  - tempo/speed
  - channel volumes
  - selected instrument parameters
  - selected effect argument editing
- Button mappings:
  - play, stop, record/edit mode, loop
  - page left/right for surface pages
  - browse/preset for instrument navigation
  - main encoder for row/order navigation
- Light guide:
  - note preview for selected instrument
  - scale/key hints
  - active playback notes per channel color
  - edit octave / transpose feedback
- LED feedback:
  - play/stop/record state
  - loop/edit/follow mode
  - page availability

Exit criteria:

- A defined "no mouse" smoke test is passable:
  - create/open song
  - choose instrument
  - navigate pattern
  - enter/edit notes
  - adjust chip parameters
  - play/stop/loop
  - save
- Missing S25 bindings are reported by an automated command coverage test.

### M6 - MOD Import And Remix Workflow

Goal: make Paulinche useful with existing Amiga material while preserving native
hybrid features. The workflow is import `.mod`, enhance it, then save as a
native `.paulinche` project.

Deliverables:

- More complete MOD import:
  - ProTracker-compatible sample metadata
  - sample data extraction into instruments
  - imported sample bank population
  - common effects
  - finetune behavior
  - loop behavior
- Remix preservation:
  - keep original MOD title and source metadata
  - mark imported instruments/patterns
  - preserve unsupported effects as visible placeholders
  - allow replacing imported samples with library samples or chip instruments
- Native format V1 freeze:
  - compatibility tests
  - migration hook from V0
  - fuzz tests for malformed files

Exit criteria:

- Known MOD fixtures import and play recognizably enough for remix work.
- Imported samples appear in the `Imported From MOD` sample bank.
- Native files are stable enough for real project work.

### M7 - Editing Depth And Workflow

Goal: make composing fast rather than merely possible.

Deliverables:

- Pattern operations:
  - transpose
  - interpolate values
  - expand/shrink
  - copy/paste tracks and blocks
  - quantized note entry
  - step size controls
- Instrument workflows:
  - duplicate, rename, reorder
  - wavetable drawing/import
  - sample trim/loop editor
  - audition mode
- Browser:
  - recent instruments
  - chip presets
  - sample library banks
  - imported MOD sample bank
  - user sample folders
  - tags and search
- Surface workflows:
  - browse instruments on S25 displays
  - encoder-touch detail views
  - hold/tap gestures in PaulincheControl, or delegated to `CompleteControl` if
    that layer stabilizes first.

Exit criteria:

- The tracker is comfortable for building a complete short module using only
  keyboard plus S25 for most parameter work.

### M8 - Polish, Performance, And Packaging

Goal: ship a reliable macOS app.

Deliverables:

- Audio performance profiling:
  - underrun logging
  - render path allocation checks
  - stress tests at low buffer sizes
- UI performance profiling:
  - large songs
  - fast pattern scrolling
  - surface update throttling
- App packaging:
  - signed app
  - sandbox decision
  - onboarding for CompleteControl daemon installation
  - clear hardware connection diagnostics
- Crash recovery and autosave.
- User documentation:
  - file format notes
  - S25 control map
  - tracker effect reference

Exit criteria:

- A test build can be distributed to another macOS machine and use the S25 with
  documented setup steps.

## Remote-Control Coverage Rules

Every feature must satisfy these rules before it is considered done:

- It has a `PaulincheCommand` ID.
- It can be invoked from at least one non-pointer path.
- If it changes state, it publishes enough state for both SwiftUI and S25 display
  rendering.
- If it is modal or focus-sensitive, the active mode is visible on the S25.
- If it edits a numeric value, it has an encoder binding or a deliberate reason
  why it does not.
- Tests can list commands without S25 bindings.

## Suggested First Sprint

1. Create Swift package/app skeleton.
2. Add a narrow S25 adapter target that can depend on the local
   `CompleteControl` package without leaking its concrete API into the app.
3. Implement `PaulincheCommand`, app state, and command coverage tests.
4. Implement song model plus native V0 codec.
5. Build a tiny Core Audio render loop with generated test song playback.
6. Show first S25 status page through the adapter: app name, song title, play
   state, row position.

The first sprint should avoid detailed UI design. The key risk is the contract
between model, engine, command layer, and remote surface; once that is stable,
the tracker UI can grow without duplicating behavior.
