# CornucopiaSoundSystem

CornucopiaSoundSystem is a native macOS tracker, instrument editor and realtime
playback engine in the spirit of the Amiga. It is built around a fast tracker
workflow — dense pattern editing, immediate keyboard control, realtime
recording, sample and wavetable instruments — and treats Native Instruments
Komplete Kontrol MK2 and MASCHINE MK3 controllers as first-class surfaces via
[CompleteControl](https://github.com/mickeyl/CompleteControl). Songs can be
exported to a real 68000 player and verified on an emulated Amiga 500.

The app presents itself as *Cornucopia Sound System II*; inside the code base
it still goes by its working title, Paulinche.

![Splash artwork](Sources/PaulincheApp/Resources/splash-app.png)

## Why

Trackers shaped how a whole generation made music: four Paula channels, a
handful of 8-bit samples and a hex grid were enough for songs that people still
remember. Modern DAWs are far more powerful, yet they have lost much of that
directness — the immediacy of typing notes into a pattern while it plays.

CornucopiaSoundSystem is our attempt to bring that workflow to a current Mac
without pretending the last thirty years did not happen:

- a tracker that feels like a tracker, but with undo, realtime recording,
  per-instrument previews and a proper macOS user interface;
- wavetable instruments whose filter sweeps, ring modulation and envelopes are
  baked into frames, so they sound **identical** on macOS and on a real OCS
  Amiga — verified tick by tick against an exported 68000 player;
- hardware you can play: the displays, encoders, pads and key lights of a
  Komplete Kontrol or MASCHINE controller become a tracker front panel.

It started as a personal project to revisit our own Amiga modules from the late
eighties and grew into a complete instrument. We are publishing it in the hope
that it is useful — or at least fun — for others who miss the sound and the
workflow of that era.

## Screenshots

![Main window with the bundled Vector Flight demo](Docs/images/main-window.jpg)

*The main window with the bundled* Vector Flight *demo: library, arrangement
and instruments on the left, the pattern editor in the centre.*

![Komplete Kontrol S61 MK2 showing the pattern editor](Docs/images/komplete-kontrol-mk2.jpg)

*The pattern editor on a Komplete Kontrol S61 MK2.*

![OCS showcase player running in FS-UAE](Design/OCSShowcase/fs-uae-showcase-full.png)

*An exported song running on an emulated PAL Amiga 500.*

## Requirements

- macOS 26 or newer and Swift 6.2 or newer;
- Homebrew `libxmp`, `freetype` and `harfbuzz`
  (`brew install libxmp freetype harfbuzz`);
- optional: a Komplete Kontrol S-Series MK2 or MASCHINE MK3 together with the
  CompleteControl daemon, or CompleteControl's hardware simulator;
- optional, for the Amiga export: `make ocs-tools-install` and a legally owned
  Kickstart ROM.

[CornucopiaCore](https://github.com/Cornucopia-Swift/CornucopiaCore) and
CompleteControl are resolved from GitHub. Sibling checkouts next to this
repository take precedence, which is convenient when working on them in
parallel.

## Example Modules

`Examples/Modules` contains a few original ProTracker modules from the late
eighties (*b.o.traps*, *beyond heaven*, *christina*, *elecdance* and
*techno-club*) to try the importer and the OCS export with. Open them via
**File > Open…** or inspect them on the command line:

```bash
swift run paulinche inspect-mod Examples/Modules/bo_traps.mod
```

## Build And Run

```bash
make
make test
make run
```

`make run` builds and refreshes `.build/Paulinche.app`, signs the local development bundle, sets tracing used by the hardware diagnostics, and opens the app. TRACE logging runs as a flight recorder: entries stay in a RAM ring buffer (no log I/O during operation, so timing-sensitive behavior stays undisturbed) and only reach `/tmp/paulinche.log` when flushed — via `kill -USR1 $(pgrep -x Paulinche)` (last 30 s, original timestamps) or automatically when an `.error`/`.fault` entry is logged. `PAULINCHE_RING_KEEP` overrides the window in seconds; `PAULINCHE_RING_KEEP=0 make run` restores direct (live) file logging. `/tmp/paulinche-middleware.log` receives CompleteControl client output as before. Override the paths with `PAULINCHE_LOG` and `PAULINCHE_MIDDLEWARE_LOG`. The target delegates to `Scripts/run-paulinche-app.sh`; use the Makefile as the public command surface.

## Bundled Demo Projects

**File > Open Demo Project** opens one of three editable, four-channel OCS songs.
Opening one checks for unsaved changes and creates an independent project.

- **Glass Tide** (38.4 seconds) plays every voice from sample-window banks:
  scans of up to 150 windows through computed PCM, one window per tick, plus an
  arpeggio whose overlapping windows ship as one shared span on OCS.
- **Tied Lines** (35.8 seconds) plays a rolling line first retriggered, then
  tied with the native `L00` legato tie. A lead mixes ties and glides, and an
  arpeggio ties across chord changes.

Both pass a complete tick-exact OCS parity run on a PAL A500 emulator, with at
most 19 raster lines. Their generator lives in `Studies/FactoryDemos`.

**Vector Flight** is the four-channel OCS study (38.4 seconds). Its arpeggio now runs a resonant filter/ring-modulation
sweep across note attacks, with matched bank levels and a further nominal 7 dB
gain lift. It sustains until the chord changes; the punchier drums and
beat-anchored lead are included.
All nine synth instruments and their generated attacks are embedded. No sample library
or download is required. Opening it checks for unsaved changes and creates an
independent project; Save asks for a destination so the bundled original stays intact.
The score, generator and OCS validation evidence live in `Studies/VectorFlight`.
In the synth editor, **Modulation > Song Bank Motion** edits a song-wide bank
position timeline with linear ramps, holds and an optional loop. Its first
12.8-second opening in Vector Flight crosses two patterns; chord changes leave
the ride running. Pitch and volume envelopes retain their own note clocks.
The prior **Timbre Sweep > Bank Clock > Pattern** mode remains available.
The current demo measures at most 21 raster lines on a PAL A500 OCS emulator
with 512 KB Chip RAM; a four-channel song-modulation stress fixture measures
26, below the hard ceiling of 30. Actual hardware remains untested.

## Audio Output

**Target > Audio** chooses the device Cornucopia plays through: the system default
(which follows macOS) or any connected output device. The list updates as devices
come and go. A chosen device that is unplugged falls back to the system default
and is used again when it returns; the choice persists across launches.

## Workflow Model

- The command layer is the source of truth for tracker actions. Keyboard shortcuts, menu items, mouse gestures, and CompleteControl events should route through shared commands or narrow app-model workflow methods.
- Keyboard focus cycles through library, arrangement, instruments, and pattern. Cursor, page, home/end, return, shift-return, and backspace/delete are interpreted relative to the focused area.
- Pattern backspace/delete clears the selected rectangle, or clears the current cell and advances by the current step size when no rectangle is active. Arrangement and instrument deletion require confirmation. Library entries stay on disk.
- Arranger range actions follow macOS context semantics: right-clicking inside the active selection targets the whole range ("Delete/Duplicate N Positions"), outside it just that tile. Range duplication copies positions (same patterns); the single-tile Duplicate copies the pattern. Deleting a range that covers every position replaces the arrangement with one fresh empty position under a **new** pattern id — existing pattern data is never silently emptied; destroying data is exclusively Clear Arrangement's opt-in checkbox.
- Record arms input only. It never changes the loop mode or playback range. Step-record writes MIDI notes when playback is stopped; realtime record happens while playback is running.
- Loop cycles independently through Off, Pattern, and Arrangement. Pattern repeats the current arrangement position; Arrangement repeats from the playback start through the end of the arrangement. A mode change during playback governs the next pattern boundary without restarting transport.
- With Loop Off, realtime recording follows the arrangement across positions and writes into the pattern referenced by each position. Repeated references still edit the same shared pattern by design.
- Command-clicking Record in the app or pressing Shift-Record on CompleteControl hardware arms recording, plays a one-bar count-in, then starts realtime playback on the exact next audio sample.
- Live edits should remain audible. Pattern edits, arrangement edits, and instrument parameter changes must refresh the realtime playback engine while playback is active.

## Reference Video

Open **View → Reference Video…** (Option-Command-V), choose an intro video,
then use the normal tracker transport or hardware PLAY/STOP controls. The
separate, resizable window follows audio-rendered time, including tempo changes,
MOD flow effects, and transport loops. Selecting a row while stopped previews
its corresponding video position; Play from Cursor starts both there.

Video audio is muted. The offset is measured in seconds: positive values skip
video lead-in, negative values hold the first picture until the video starts.
Compressed video runs continuously at normal speed between audio-clock updates.
Playback is anchored to the host clock after seeks; delayed UI updates do not
trigger seeks or speed changes. Transport jumps and substantial drift use
tolerant seeks, and stopped cursor changes coalesce into one precise decode
request at a time. AVPlayer retains its automatic system decoder selection.

Use **Choose Start…** in the video window (or **View → Choose Video Start…**,
Option-Command-0) to skip an emulator boot sequence without re-encoding. Browse
with the slider, preview the video by itself, or enter a precise source position
in seconds; then choose **Set Zero** or start the song to apply and save it.
**Cancel** keeps the previous start. The selected source picture becomes song
time zero. The project offset is applied relative to this start; a negative
offset holds the chosen intro picture rather than showing the boot sequence.

The start is saved automatically to `<video filename>.paulinche-video.json`
beside the movie. Copy or rename both files together to preserve it. The sidecar
contains the source duration and size so replacing the video does not silently
reuse an incompatible start. Write errors stay visible and leave the selection
open for retry. **Reset Start** saves a start of zero without deleting the movie
or sidecar. No video bytes or resource forks are changed.

The video stays external. Its file bookmark and offset are remembered locally
for saved `.paulinche` projects, outside the portable song data. After importing
a MOD, save a native project to retain the association. Use **Choose Video…** to
relink a missing or moved file. Repeated rows use their first occurrence when
positioning from the editor; playback follows every repeat continuously.

## Pattern Selection And Clipboard

Pattern selections are contiguous rectangles of complete cells across rows and channels.

- Drag across the grid in any direction to draw a rectangle. Shift-click extends the existing rectangle to another cell.
- Command-drag moves one complete cell to another row or channel; Command-arrow keys move the selected rectangle, or the focused cell when there is no selection, one step in any direction.
- Shift-Up/Down changes the selected row span; Shift-Left/Right changes its channel span. Command-Shift-Up/Down selects the current channel from the focused row through the first/last pattern row. Option-Shift-Up/Down extends the selected rows across every channel.
- Cut, Copy, Delete, transpose, and other range-aware edits operate only on cells inside the rectangle. Select All covers every row and channel in the current pattern.
- Copied blocks retain their width and height, not their original channel numbers. A block copied from channels 3–4 can therefore be pasted at channel 1 to fill channels 1–2 at the new row position. Paste clips cleanly at the pattern's right or bottom edge.
- Range-aware composition tools use the rectangle's row span on the clicked channel. Recipes defined by a destination note, such as Glide to Next Note, continue to derive their range from that note.
- Convert Selection to Legato connects consecutive selected notes independently in every selected channel with a short one-row glide. It can either suppress each destination retrigger or glide into the destination and preserve its retrigger.

## Pattern Overlays

The pattern grid includes host-side visual analysis overlays that make channel state readable without changing target playback.

- Ghost flags show when a triggered note keeps occupying a channel, where another note cuts it, and when a loop or long sample continues beyond the visible pattern.
- Per-channel waveform lanes sit before the note column and can be switched in View > Pattern Overlays between Energy and Waveform. Energy shows estimated sample impact; Waveform shows signed min/max amplitude around the lane center. Louder buckets draw more intensely in both modes.
- The sum lane next to the row numbers combines all channel lanes, giving a compact view of the audible pattern shape across the whole mix.
- These overlays are editor-only aids. OCS/target export still uses its performance-oriented player data, not the UI analysis.

## Library

The Library sidebar pane is a focused browser for instrument material.

- Import a library root directory from the folder button or by dropping a folder onto the Library pane. The selected root is persisted in user defaults and rescanned when the app starts.
- The scanner walks the root directory for common audio sample formats (`wav`, `aif`, `aiff`, `aifc`, `caf`, `flac`, `mp3`, `m4a`, `aac`, `au`, `snd`, `wave`) and Cornucopia/Paulinche instrument JSON files.
- Use search, arrow/page/home/end navigation, Return to preview the selected entry, and Shift-Return for looped preview when the selected sample has loop metadata. Note keys audition the selected library entry chromatically at the current edit octave.
- Drag a library entry, or any supported sample file, into Instruments to create an instrument in the current song. Dropping supported files directly on the Library pane imports them as instruments; dropping a folder sets it as the library root.

## Instruments

CornucopiaSoundSystem supports sample-based and wavetable-based instruments.

- Sample instruments support loaded audio, start offsets, loop points, default/root tuning, output level, and pitch/start/volume variance.
- Wavetable instruments support frame data, generated chip waveforms, PWM, vibrato, frame scan, tremolo, envelopes, noise burst, output level, and pitch/start/volume variance.
- Instrument editor changes update audition playback immediately and update active realtime voices by instrument identity.
- **Timbre Modulation > Pitch / Volume Sequence** gives each synth instrument up to 32 editable steps: pitch offsets from -24 to +24 semitones and volume scales from 0 to 64. Both lanes share a 1-16 PAL-tick step clock. Play an introduction once, loop from any step, or hold the final step. Notes restart the sequence; hybrid patches start it at the wavetable body. Existing envelopes still apply. Beat-synced LFO rates remain synchronized in duration, with note-relative phase while a sequence is enabled. Changes support undo, live playback, keyboard entry, and the hardware PITCH / VOLUME page.
- Sequences compile into the existing four-channel OCS tick tables. Target Lab checks their Chip RAM use and the 4096-entry table limit; the OCS player exporter rejects larger combinations. Use matching sequence/LFO periods to keep tables compact. [Sequence Workshop](Studies/InstrumentSequences/Sequence%20Workshop.paulinche) is a small independent example.

### Attack clicks on fast retriggers

A new note hard-cuts whatever the channel voice was still playing — exactly
like Paula on the Amiga. The audible "click" at a note start is the amplitude
step between the old voice's momentary value and the new waveform's first
sample. From silence that step is constant, so slow lines click identically
every time; on fast retriggers (16ths into a still-decaying tail) the step
depends on where the previous tail happens to be at the cut and varies
between double the silent click and exactly zero. This is authentic OCS
behavior, deliberately not smoothed by the engine. If an instrument needs an
*identical* transient on every hit, design it in: start the waveform cycle at
a zero crossing (removes the step entirely), give the instrument a PCM attack
segment (phase-independent, identical every trigger), or make the pitch
envelope chirp strong enough to dominate the variable step.

## Module Support

Module import uses libxmp where available and maps supported tracker data into the native project model. CornucopiaSoundSystem imports tracker modules but does not export ProTracker MOD; native `.paulinche` projects may represent more than classic MOD files can.

Useful smoke checks:

```bash
swift run paulinche inspect-mod Examples/Modules/bo_traps.mod
swift test
```

Keep `bo_traps.mod` in the smoke set because it exercises unsigned 15-sample MOD import, high periods, and sample loops.

## OCS PAL Playback And Budget

The exported OCS player and the macOS Chip playback path share PAL timing. A song groove is counted in 50 Hz VBlank ticks on both sides and intentionally ignores the host tempo value while active. Generated FS-UAE configurations explicitly select PAL (`ntsc_mode = 0`).

At startup the player bypasses the Amiga's switchable analogue low-pass filter through CIA-A `/LED`, so the rendered highs are not hidden by the machine filter. Note retriggers stop and restart Paula DMA inside the same player tick with the required raster transitions; they no longer leave a complete PAL frame of silence between attacks.

The player targets **less than 20 raster lines**, with **30 lines as an absolute ceiling**. Musical quality takes priority over occasional excursions above the target. Target profiles, generated trace checkers and the top-level Makefile enforce the 30-line ceiling; even `--ignore-raster` cannot bypass it. Lower budgets can be requested for focused tuning.

Row events resolve instrument gain once after decoding the row. Simultaneous note/arpeggio attacks use a specialized fast path, and fixed four-channel output loops are expanded during export. DMA stops remain batched at row start, so event processing pays into Paula's settle window. Raster reads validate both halves across the PAL frame wrap, including on the 68000's 16-bit bus.

```bash
make ocs-smoke-trace
make ocs-project-trace PROJECT=/path/to/song.paulinche
make ocs-parity-fixtures
make ocs-parity PROJECT=/path/to/song.paulinche
```

State parity compares the complete post-tick period, volume, gate, glide, and
wavetable state. The standard parity workflow additionally checks the hard
30-line ceiling and reports excursions above the 20-line target as warnings.
The architecture, audio-capture method, resolved bugs, and current remaining
differences are documented in
[`Docs/ocs-host-playback-parity.md`](Docs/ocs-host-playback-parity.md).

## CompleteControl Integration

CompleteControl hardware support is treated as a first-class workflow surface, not a bolt-on controller. The app projects tracker state to the available displays, lamps, meters, and key lights, and receives semantic button, encoder, strip, key, and pad events. KOMPLETE KONTROL MK2 and MASCHINE MK3 share the same command and scene adapter; device-specific output is selected from the connected controller's capabilities.

Holding an already active PATTERN button opens the contextual pattern command
bar: duplicate, resize by 16 rows, clear with confirmation, rotate, and
transpose the whole pattern by octaves. Holding an already active SCENE button
in the arranger opens new, duplicate, linked reuse, clear with confirmation,
move, and delete-position commands. A press that first switches into PATTERN or
SCENE does not open the command bar; release and press again. Both layers keep
the current screens visible at half brightness beneath the 90-pixel F1-F8 bar.

The A-H group buttons select instruments 1-8 and immediately audition the
selected instrument at its root note; SHIFT+A-H provides the same feedback for
instruments 9-16. Selection previews use a dedicated monophonic voice, stop the
previous preview when browsing quickly, and never enter the recording path.

On MASCHINE MK3, PAD MODE switches between monophonic chromatic input and a
16-slot Drum Kit whose pads trigger instruments 1-16 at their root notes.
SHIFT+PAD MODE selects the less common polyphonic chromatic layout. Drum-Kit
pads idle in their instrument colors; hits brighten with strike velocity. In
chromatic layouts pads stay dark until they flash in the current instrument's
color. Recording writes the resolved note and instrument together.

For hardware-free surface testing, CompleteControl's single `KontrolSimulator`
executable can present either an S61 MK2 or MASCHINE MK3 through the normal
daemon protocol, so CornucopiaSoundSystem needs no simulator-specific client path:

```bash
cd ../CompleteControl
make run-simulator       # KONTROL S61 MK2
make run-mk3-simulator   # MASCHINE MK3
# Start the user-level daemon from the simulator's Daemon menu.

cd ../CornucopiaSoundSystem
KK_DAEMON_SOCKET=/tmp/kontrol-simulator-daemon.sock make run
```

Run one simulator profile at a time. Simultaneous KONTROL+MASCHINE endpoints
and the four-display composite workspace remain planned follow-up work.

The inspector shows separate Surface and MIDI activity rows. Event text stays readable and timestamps are right-aligned at the far right.

## License

CornucopiaSoundSystem is released under the [MIT License](LICENSE).

- The modules in `Examples/Modules` are compositions by the author. They may be
  redistributed unmodified for testing and demonstrating this project. Their
  samples come from the public Amiga sample disks of the time and remain the
  property of their respective creators.
- libxmp, FreeType and HarfBuzz are linked from the system installation and are
  not part of this repository.
- Amiga is a trademark of its respective owner. Komplete Kontrol, MASCHINE and
  Native Instruments are trademarks of Native Instruments GmbH. They are used
  here only to describe compatibility. This project is not affiliated with or
  endorsed by either.
