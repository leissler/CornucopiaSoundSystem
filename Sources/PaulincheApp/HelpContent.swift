import Foundation

extension HelpArticle {
    static let all: [HelpArticle] = [
        gettingStarted,
        shortcutReference,
        library,
        transport,
        patternEditing,
        keyboardEntry,
        effectReference,
        instrumentEditor,
        wavetableSynthesis,
        undo,
    ]

    private static let gettingStarted = HelpArticle(
        id: "getting-started",
        title: "Getting Started",
        systemImage: "sparkles",
        blocks: [
            .paragraph("\(visibleApplicationShortName) is a tracker-style music app. You arrange short **patterns** into a song, fill those patterns with notes per channel, and play them back with sampled or wavetable **instruments**."),
            .heading("The four focus areas"),
            .paragraph("The main window has four areas that the keyboard can drive. The focused one is framed with an accent ring."),
            .bullets([
                "**Library** — the browser for samples and saved instruments on disk.",
                "**Arrangement** — the sequence of positions that plays your patterns.",
                "**Instruments** — the list of sample and wavetable instruments.",
                "**Pattern** — the grid where you enter notes and values.",
            ]),
            .keys([
                .init(keys: "Option-Tab", description: "Move to the next focus area."),
                .init(keys: "Option-Shift-Tab", description: "Move to the previous focus area."),
                .init(keys: "Click", description: "Click any area to focus it directly."),
            ]),
        ]
    )

    private static let shortcutReference = HelpArticle(
        id: "keyboard-shortcuts",
        title: "Keyboard Shortcuts",
        systemImage: "command",
        blocks: [
            .paragraph("The keyboard shortcut overview is available as a separate window so it can stay beside the tracker while you work."),
            .keys([
                .init(keys: "Cmd-/", description: "Open the grouped shortcut overview."),
                .init(keys: "Cmd-?", description: "Open this help window."),
            ]),
            .paragraph("The overview is grouped by focus area and mirrors the app's command menus. It is intentionally structured so it can later become a shortcut editor."),
        ]
    )

    private static let library = HelpArticle(
        id: "library",
        title: "Library",
        systemImage: "folder.badge.plus",
        blocks: [
            .paragraph("The **Library** area imports and browses instrument material from one or more root folders on disk. Added roots are remembered and rescanned when the app starts."),
            .bullets([
                "Use the folder button to add root directories, or drop a folder directly onto the Library area.",
                "The scanner finds common audio sample formats and saved Cornucopia/Paulinche instrument files.",
                "Drop supported files onto Library to import them as instruments; drop a folder to add it as a library.",
                "Use the Content/Libraries switch to browse importable items or manage added library roots.",
                "Removing a library only removes the root from Paulinche and leaves the files untouched on disk.",
                "Drag a Library row into **Instruments** to create a song instrument from it.",
            ]),
            .keys([
                .init(keys: "↑ ↓ / Page ↑ ↓ / Home / End", description: "Move through library entries."),
                .init(keys: "Return", description: "Preview the selected entry."),
                .init(keys: "Shift-Return", description: "Preview looped when the sample has loop metadata."),
                .init(keys: "Delete", description: "In Libraries view, remove the selected root from the Library."),
                .init(keys: "Piano keys", description: "Play the selected entry chromatically at the current edit octave."),
            ]),
        ]
    )

    private static let transport = HelpArticle(
        id: "transport",
        title: "Transport & Playback",
        systemImage: "play.circle",
        blocks: [
            .paragraph("Playback and recording are controlled from the keyboard or the Tracker menu."),
            .keys([
                .init(keys: "Space", description: "Start the current pattern at row 0, pause, or resume."),
                .init(keys: "Shift-Space", description: "Start at the current cursor or playhead position."),
                .init(keys: ".", description: "Stop."),
                .init(keys: "Cmd-R", description: "Run from the start of the song."),
                .init(keys: "R", description: "Toggle record (edit) mode."),
                .init(keys: "Cmd-click Record / Hardware Shift-Record", description: "Arm recording, play a one-bar count-in, then start realtime playback."),
                .init(keys: "L", description: "Cycle the loop mode: Off → Pattern → Arrangement."),
                .init(keys: "Return", description: "Audition the focused element."),
                .init(keys: "Shift-Return", description: "Audition the focused element, looped."),
            ]),
            .paragraph("On supported CompleteControl hardware, **Play** mirrors Space and **Shift-Play** mirrors Shift-Space."),
            .paragraph("**Loop: Pattern** repeats the arrangement position under the playhead. **Loop: Arrangement** repeats from the position where playback started through the end of the arrangement. Changing the loop mode during playback takes effect at the next pattern boundary without restarting transport. Record arming controls note entry only and never changes the selected loop mode or playback range. With Loop Off, realtime recording follows the arrangement and writes into each position's referenced pattern as playback advances."),
            .paragraph("Play starts a stopped transport at row 0 of the current pattern. While paused without cursor movement, Play resumes the retained voices at their exact sample position. Shift-Play always replaces the transport and starts at the selected cursor or playhead position."),
            .paragraph("The status bar at the bottom shows whether playback is **Playing**, **Paused**, or **Stopped**, and whether you are in **Recording** or **Edit** mode."),
            .heading("Tempo, speed and groove"),
            .paragraph("The song's default **tempo** and **speed** live in **File → Song Settings…** (Cmd-Shift-,). Speed is ticks per row; on the Amiga a row advances every `speed` PAL frames (50 Hz), so whole-frame speed steps are coarse — speed 5/6/7 land near 150/125/107 BPM."),
            .paragraph("A **groove** fills the gaps between those steps without a CIA timer, which a 50 Hz demo player cannot afford. It is a short per-row tick pattern: `[6, 7]` runs alternate rows for 6 and 7 frames, so the average lands between speed 6 and 7, while `[7, 5]` keeps the average of speed 6 but swings long-short. The host and the OCS player step the same pattern per row, so macOS playback matches the Amiga frame for frame. A groove overrides `Fxx` speed changes while active."),
            .sketch("""
            speed 6 (flat):   |■■■■■■|■■■■■■|■■■■■■|   6,6,6  → 125 BPM
            groove [6,7]:     |■■■■■■|■■■■■■■|■■■■■■|  6,7,6  → ~120 BPM (between)
            groove [7,5]:     |■■■■■■■|■■■■■|■■■■■■■|  7,5,7  → 125 BPM, swung
                              row 0   row 1  row 2   each ■ = one 50 Hz frame
            """, caption: "Groove varies the row length in whole frames — intermediate tempo and swing."),
        ]
    )

    private static let patternEditing = HelpArticle(
        id: "pattern-editing",
        title: "Navigating & Selecting Patterns",
        systemImage: "tablecells",
        blocks: [
            .paragraph("Focus the **Pattern** area, then move the cursor through rows, channels and the columns within a channel (note, instrument, volume, effect command, effect argument)."),
            .keys([
                .init(keys: "↑ ↓", description: "Move the cursor up / down by the step size."),
                .init(keys: "← →", description: "Move between channels."),
                .init(keys: "Home / End", description: "Jump to the first / last row."),
                .init(keys: "Page ↑ / ↓", description: "Jump several rows at a time."),
                .init(keys: "Tab / Shift-Tab", description: "Move to the next / previous pattern column with wrap-around."),
                .init(keys: "Return", description: "Audition all notes in the focused row."),
                .init(keys: "Shift-Return", description: "Audition only the focused row's selected channel."),
                .init(keys: "Option-Return", description: "Open the Instrument Editor for the instrument under the focused note."),
                .init(keys: "Double-click", description: "Open the Instrument Editor for the instrument under the clicked note."),
            ]),
            .heading("Rectangular selections"),
            .paragraph("Pattern selections are always one contiguous rectangle of complete cells across rows and channels. Drag in any direction with the mouse, or hold **Shift** while using the cursor keys. Paulinche never creates disjoint or L-shaped selections."),
            .keys([
                .init(keys: "Mouse drag", description: "Draw a rectangular selection across rows and channels."),
                .init(keys: "Shift-click", description: "Extend the existing rectangle to the clicked cell."),
                .init(keys: "Shift-↑ / ↓", description: "Extend or shrink the rectangle by row."),
                .init(keys: "Cmd-Shift-↑ / ↓", description: "Select from the current cell through the first / last pattern row."),
                .init(keys: "Shift-← / →", description: "Extend or shrink the rectangle by channel."),
                .init(keys: "Opt-Shift-↑ / ↓", description: "Extend the row selection across all channels."),
                .init(keys: "Cmd-Opt-A", description: "Select every row in the current pattern channel."),
                .init(keys: "Cmd-A", description: "Select every row and channel in the current pattern."),
                .init(keys: "Cmd-X / C / V", description: "Cut, copy or paste the selected rectangle; without a selection, edit the focused cell."),
                .init(keys: "Delete", description: "Clear the selected rectangle; without a selection, clear the focused cell and advance down."),
                .init(keys: "Shift-Delete", description: "Clear the focused cell and move up."),
                .init(keys: "Opt-Delete", description: "Clear only the focused field and advance down; in the note field, preserve instrument, volume and effect."),
                .init(keys: "Opt-↑ / ↓", description: "Transpose notes in the selected rectangle, or the note under the cursor."),
                .init(keys: "Cmd-Arrow keys", description: "Move the selected rectangle one row or channel; without a selection, move the focused cell."),
                .init(keys: "Cmd-Opt-C", description: "Continue the current channel from the motif and rhythm before the cursor."),
            ]),
            .paragraph("Right-click a channel header for direct commands to select the entire channel or clear all of its cells. Clearing is undoable."),
            .paragraph("Copied rectangles are position-independent. Their channel and row dimensions are preserved, but their original channel numbers are not: after copying channels 3–4, move to channel 1 and paste to place the same material on channels 1–2. Pasting at the right pattern edge clips only the part that no longer fits."),
            .paragraph("Composition tools opened from a note inside a selection use the rectangle's selected row span on the clicked channel when that recipe supports a fixed range. Glide still searches for the next note because its duration is defined by that destination. Start Glide on an empty row to hold the previous note until that row and begin the slide there. Convert Selection to Legato works across every selected channel and connects each consecutive pair of selected notes with a short one-row glide; it can either suppress destination retriggers, glide into normally retriggered notes, or tie the notes with `L00` so each one lands on its row without any glide or retrigger. Crescendo moves the note at the selection end—or the next note when no row range is selected—to the range start, writes volume `00` there, and raises the volume linearly to the note's original level. Rhythmic Gate can likewise start on an empty selection row and gate the note already held in that channel. Its custom editor offers 1× through 4× rates; faster rates use the native, effect-column-exclusive `Hxx` command. Paulinche Note Off writes native `Ixx` at the clicked row or selection end; Decrescendo to Note Off applies the volume ramp and note off independently to every selected channel that has a held note. Glide writes native `Gxx` commands with a precise rate so long, shallow slides use the complete span on both the host and OCS."),
            .paragraph("Continue analyzes the current channel before the cursor and repeats the detected motif through the end of the pattern. A selection beginning at the cursor sets the exact target row span. Continue requires an empty target and skips song-flow, slide and global timing effects."),
            .heading("Cell editing"),
            .keys([
                .init(keys: "Cmd-↑ / ↓", description: "Move the selected rectangle, or the focused cell, up / down a row."),
                .init(keys: "Cmd-← / →", description: "Move the selected rectangle, or the focused cell, to the adjacent channel."),
                .init(keys: "Cmd-mouse drag", description: "Move the clicked cell's content to another row or channel."),
            ]),
            .paragraph("The **step size** is how far the cursor advances after each entry; you can see it in the inspector. A larger step makes it quick to lay down notes on every other row, every fourth row, and so on."),
        ]
    )

    private static let keyboardEntry = HelpArticle(
        id: "keyboard-entry",
        title: "Typing Notes & Values",
        systemImage: "keyboard",
        blocks: [
            .paragraph("You enter notes and values with the computer keyboard while the **Pattern** area is focused."),
            .heading("Edit mode"),
            .paragraph("Note keys only write while **record is armed and playback is stopped** — press **R** to arm record (the status bar shows *Recording*). Outside that, note keys simply **audition** the selected instrument so you can jam without changing the pattern. One-shot sample auditions play to the sample end; looped samples play briefly through their loop and stop when transport starts or stops."),
            .heading("Notes"),
            .paragraph("In the **note** column the keyboard is laid out as two overlapping piano octaves. The keys are mapped by physical position, so the layout is identical on QWERTZ and QWERTY keyboards."),
            .bullets([
                "**Lower manual** (current octave): `Z S X D C V G B H N J M` → C C♯ D D♯ E F F♯ G G♯ A A♯ B.",
                "**Upper manual** (one octave higher): `Q 2 W 3 E R 5 T 6 Y 7 U`.",
                "`[` and `]` lower and raise the edit octave, shown as **Oct N** in the status bar.",
            ]),
            .paragraph("Each note is written with the currently selected instrument and the cursor advances by the step size."),
            .heading("Instrument, volume & effect columns"),
            .paragraph("Move the cursor onto a data column and type its value while playback is stopped. Instrument, volume and effect fields do **not** require record to be armed; every write still goes through undo/redo. The first digit appears immediately, and the row advances once the value is complete."),
            .bullets([
                "**Instrument** and **Volume**: two **decimal** digits (e.g. `0`–`63`, `0`–`64`).",
                "**Effect command**: normally one **hex** digit (`0`–`F`); composition tools can also write a native mnemonic such as `G`.",
                "**Effect argument**: two **hex** digits (`00`–`FF`).",
            ]),
            .paragraph("For what each effect does and whether it survives on the Amiga, see **Effect Reference**."),
        ]
    )

    private static let effectReference = HelpArticle(
        id: "effect-reference",
        title: "Effect Reference",
        systemImage: "slider.horizontal.3",
        blocks: [
            .paragraph("Each pattern cell can carry one effect: a **command** and a two-hex-digit **argument**, often split into two nibbles `x` and `y`. MOD-style commands use one hex digit; Paulinche-native commands use a mnemonic letter. Effects act per channel, per row, mostly across the ticks between rows."),
            .paragraph("Two engines run these: the **macOS host** supports the full set, while the **Amiga OCS player** runs a deliberately small subset that fits the raster budget. Commands that are host-only either do nothing on OCS or need the instrument baked to a sample. The **Target Assistant** (Target menu) is the authoritative check for a given song."),
            .heading("Support at a glance"),
            .sketch("""
            cmd  effect                     host  OCS
            0xy  Arpeggio                     ✓    ✓
            1xx  Pitch slide up               ✓    ✓
            2xx  Pitch slide down             ✓    ✓
            3xx  Tone portamento (legato)     ✓    ✓
            Gxx  Precise glide (native)       ✓    ✓
            L00  Legato tie (native)          ✓    ✓
            Hxy  Fast rhythmic gate (native)  ✓    ✓
            4xy  Vibrato                      ✓    ✓
            5xy  Tone porta + volume slide    ✓    –
            6xy  Vibrato + volume slide       ✓    –
            7xy  Tremolo                      ✓    ✓
            9xx  Sample offset                ✓    –
            Axy  Volume slide                 ✓    ✓
            Bxx  Position jump                ✓    ✓
            Cxx  Set volume                   ✓    ✓
            Dxx  Pattern break                ✓    ✓
            Exy  Extended (see below)        some  –
            Fxx  Set speed (xx<20)            ✓    ✓
            Fxx  Set tempo (xx>=20, BPM)      ✓    –
            """, caption: "✓ = played live, – = host only (bake or avoid for OCS)."),
            .heading("Pitch"),
            .keys([
                .init(keys: "0xy", description: "**Arpeggio** — cycle base, +x, +y semitones across ticks. `0` argument = off. **OCS: yes.**"),
                .init(keys: "1xx", description: "**Slide up** — lower the period by `xx` per tick (pitch rises), open-ended. **OCS: yes.**"),
                .init(keys: "2xx", description: "**Slide down** — raise the period by `xx` per tick (pitch falls). **OCS: yes.**"),
                .init(keys: "3xx", description: "**Tone portamento** — glide the playing note toward the **target note in the same cell** at speed `xx`, then hold. Legato: no retrigger. Ideal for a note that flies in and settles. **OCS: yes.**"),
                .init(keys: "Gxx", description: "**Precise glide** — Paulinche's native tone portamento. The visible argument stores a compact floating-point speed, including rates below one period per tick; `G00` continues the previous rate. Projects additionally retain the exact generated rate, and OCS events carry its 16.16 fixed-point form. Generated by the Glide composition tool. **OCS: yes.**"),
                .init(keys: "L00", description: "**Legato tie** — Paulinche's native tie: the note in the same cell replaces the playing pitch on tick 0 without a retrigger. Oscillator phase, sample position, wavetable macro, step sequence and envelopes simply continue, so tied lines land on the row instead of one tick late as with `3xx`/`Gxx`. On an idle channel the tie does nothing. Generated by Convert Selection to Legato → Tie Notes. **OCS: yes.**"),
                .init(keys: "4xy", description: "**Vibrato** — pitch wobble, speed `x`, depth `y`. `0` in either nibble keeps the previous speed/depth on that channel (classic \"continue\" idiom, e.g. `400`). **OCS: yes** — always plays a sine wave regardless of `E4x`; the OCS player has no waveform-select."),
                .init(keys: "E1x / E2x", description: "**Fine slide** up / down by `x` once this row. Host only."),
                .init(keys: "E3x", description: "**Glissando** — quantise portamento to semitone steps while `x`>0. Host only."),
            ]),
            .heading("Volume"),
            .keys([
                .init(keys: "Axy", description: "**Volume slide** — up by `x`, else down by `y`, per tick. **OCS: yes.**"),
                .init(keys: "Cxx", description: "**Set volume** (`00`–`40`). Equivalent to the volume column, as a MOD-style effect. **OCS: yes.**"),
                .init(keys: "Hxy", description: "**Fast rhythmic gate** — Paulinche-native 2×, 3× or 4× row subdivision. `x` is the rate and the bits in `y` are the open substeps for that row. Generated by the Rhythmic Gate custom editor; as a proof of concept it occupies the effect column and cannot share a row with another effect. **OCS: yes.**"),
                .init(keys: "Ixx", description: "**Paulinche note off** — release the held voice. Wavetable synths follow their amplitude-envelope release; `xx` stores the OCS release length in 50\u{202F}Hz ticks. Samples receive a short de-click release. **OCS: yes.**"),
                .init(keys: "7xy", description: "**Tremolo** — volume wobble, speed `x`, depth `y`. Same `0`-nibble continue idiom as vibrato. **OCS: yes** — always sine, `E7x` is host only."),
                .init(keys: "EAx / EBx", description: "**Fine volume slide** up / down by `x` once this row. Host only."),
            ]),
            .heading("Modulation (host only)"),
            .keys([
                .init(keys: "5xy", description: "**Tone portamento + volume slide** — continues the current glide (no target note needed) and slides volume by `x`/`y`. Host only."),
                .init(keys: "6xy", description: "**Vibrato + volume slide.** Host only."),
                .init(keys: "E4x / E7x", description: "Set the vibrato / tremolo waveform. Host only — the OCS player always uses sine for 4xy/7xy."),
            ]),
            .heading("Note & timing"),
            .keys([
                .init(keys: "E9x", description: "**Retrigger** the note every `x` ticks. Host only."),
                .init(keys: "ECx", description: "**Note cut** — start Paulinche's short de-click fade at tick `x`. This remains separate from the native envelope-aware `Ixx` note off. **OCS: yes.**"),
                .init(keys: "EDx", description: "**Note delay** — start the note `x` ticks into the row. Host only."),
                .init(keys: "Fxx", description: "`xx` below `20` sets **speed** (ticks per row); `20` and up sets **tempo** (BPM). OCS plays the speed form only — tempo needs a CIA timer. A song **groove** overrides `Fxx` speed while active."),
            ]),
            .heading("Song flow"),
            .keys([
                .init(keys: "Bxx", description: "**Position jump** — continue at order position `xx` (raw order index, not decimal-coded), row 0 unless `Dxx` is also on this row. **OCS: yes.**"),
                .init(keys: "Dxx", description: "**Pattern break** — end this row and jump to row `xx` (two BCD digits, e.g. `12` = row 12) of the next position, or of `Bxx`'s target if both appear on the same row. **OCS: yes** — out-of-range targets clamp to the last order/row rather than misbehaving."),
            ]),
            .heading("Sample"),
            .keys([
                .init(keys: "9xx", description: "**Sample offset** — start the sample `xx` × 256 frames in. The Instrument Editor's **Insert Pattern Offset** writes this from the current start marker. Host only on OCS for now."),
            ]),
            .paragraph("For a siren-style note that swoops in and rests on a pitch, use **3xx** (classic glide) or the composition tool's precise **Gxx** glide — or, on a wavetable instrument, the built-in **Pitch Env**, which flies every note in the same way and is chip-safe."),
        ]
    )

    private static let instrumentEditor = HelpArticle(
        id: "instrument-editor",
        title: "Instrument Editor",
        systemImage: "waveform",
        blocks: [
            .paragraph("The **Instrument Editor** is where you shape how an instrument behaves when a pattern cell triggers it. Open it with **Cmd-E**, the Instruments menu, by double-clicking an instrument in the Instruments list, with **Option-Return** on a pattern note, or by double-clicking a pattern note."),
            .paragraph("The editor follows the same split as the rest of Paulinche: the instrument defines the reusable sound, while the pattern grid defines per-note choices such as pitch, volume, and effects. When a value should change for only one note, prefer a pattern effect over duplicating the instrument."),
            .heading("Sample instruments"),
            .paragraph("A sample instrument is built around one audio file or recorded buffer. The large waveform is the working surface; the panels underneath expose the same values as exact numeric controls."),
            .heading("Waveform beacons"),
            .paragraph("A sample's waveform carries coloured beacons you can drag. The colours match the controls below it, so the control panel and waveform stay visually linked:"),
            .bullets([
                "**Orange** — trim start / end. Trim removes material outside the selected region when you apply it.",
                "**Green** — playback start offset. This is the instrument's default start point.",
                "**Blue** — loop start / end. The loop is used for sustained or looped preview and playback.",
                "**Right-click** a beacon to type an exact frame number instead of dragging.",
            ]),
            .heading("Preview"),
            .paragraph("The waveform preview buttons audition the instrument at its tuning key, so you hear the sample at natural pitch. One-shot preview plays from the current start offset; looped preview is available when the sample has a loop region."),
            .heading("Region"),
            .paragraph("The **Region** section edits the structural playback range of a sample instrument."),
            .bullets([
                "**Start** sets the instrument's default playback start in frames. Use it when this instrument should normally skip an attack, silence, or pre-roll.",
                "**Pattern Offset** appears next to Start when the start frame is not zero. It shows the `9xx` effect value that most closely represents this start point in a pattern cell.",
                "**Copy Pattern Offset** copies the visible `9xx` value.",
                "**Insert Pattern Offset** writes a sample-offset effect into the current pattern cell. This stores Paulinche's exact frame value, while the visible `9xx` value remains the compact tracker form.",
                "**Apply Trim** permanently removes material outside the orange trim range and rewrites the sample data.",
                "**Loop** enables or disables the blue loop region. Clear Loop removes the loop without changing the audio.",
            ]),
            .paragraph("The **Destructive** card changes the sample data and remains undoable: **Normalize** scales the whole sample to full peak, **Reverse** reverses the whole sample and mirrors its region markers, **Fade** fades in before Start and out after an explicit End, and **Cross-Fade** either smooths audio on both sides of the loop seam without moving its markers or bakes a reverse loop after the loop end for bidirectional playback. Its popup selects the algorithm and, for Cross-Fade, duration and strength. On the hardware, F5 = Normalize, F6 = Reverse, F7 = Fade, and F8 = Trim."),
            .paragraph("Typed `9xx` sample-offset effects are MOD-style and quantised in 256-frame steps. The Instrument Editor shows the closest `9xx` value and its frame difference. Use **Insert Pattern Offset** when you want the current start marker to become an exact one-note pattern effect."),
            .heading("Tuning"),
            .paragraph("The **Key** is the note where the sample plays at natural pitch. **Auto** analyses the audio and chooses a likely root note. **Fine** shifts pitch in cents for small correction without changing the sample data."),
            .heading("Level"),
            .paragraph("Level controls the instrument's output gain and default tracker volume. Use output level to balance instruments globally; use pattern volume when only one event should be louder or quieter."),
            .heading("Variance"),
            .paragraph("Variance adds controlled per-trigger variation. Pitch variance detunes each trigger within a range, sample Start variance moves playback later by a random number of frames, and Volume variance changes trigger loudness. Wavetables add three independent motion variations: Wave Phase chooses a later sample inside the first cycle, Bank Start shifts the programmed Timbre Sweep start by up to the selected number of frames, and Scan Phase starts the Frame Scan LFO at a different point within the selected part of its cycle. Variance is part of the instrument sound; it is different from a pattern effect because it applies every time that instrument is triggered."),
            .heading("Wavetable instruments"),
            .paragraph("Wavetable instruments use generated or edited table frames instead of sample audio. Their editor shows **Oscillator**, **Table**, **Filter Bank**, **Ring Mod**, **Timbre Sweep**, **PWM**, **Vibrato**, **Pitch Env**, **Frame Scan**, **Tremolo**, **Amp Env**, Level, and Variance sections. The same rule applies: use the instrument editor for reusable sound design, and use pattern data for one-note changes."),
            .paragraph("Sound design with these sections — filter sweeps with resonance, ring modulation, chip-style envelopes, and how it all plays live on the Amiga — has its own article: **Wavetable Synthesis**."),
            .heading("Planned visual docs"),
            .paragraph("This help article is prose-first for now. The intended next step is to add annotated screenshots of the sample waveform beacons, the Region panel, the Pattern Offset hint, and the wavetable modulation panels."),
        ]
    )

    private static let wavetableSynthesis = HelpArticle(
        id: "wavetable-synthesis",
        title: "Wavetable Synthesis",
        systemImage: "waveform.path",
        blocks: [
            .paragraph("A wavetable instrument plays a **bank of short single-cycle waves** (frames) instead of a recorded sample. All movement in the sound — filter sweeps, ring modulation, pulse width, envelopes — comes from stepping through that bank and from small pitch and volume changes over time. This is exactly what the Amiga can do almost for free, which is why these instruments sound alive on real OCS hardware."),
            .heading("How a sound is built"),
            .paragraph("The **Oscillator** either generates the bank (pulse with duty, saw, or triangle) or opens the current bank as **Custom** for direct frame editing. For generated oscillators, the two **timbre generators** bake variation into the bank: every frame is one step of the effect. Everything below the bank only decides *which* frame plays, *at which pitch*, and *how loud* — over time:"),
            .sketch("""
            Base wave (pulse · saw · triangle · custom, duty)
                          │
                    ┌─────▼─────┐
                    │  Ring Mod │  × harmonic, depth
                    └─────┬─────┘                      baked into
                    ┌─────▼─────┐                      the bank
                    │Filter Bank│  cutoff start→end, poles, resonance
                    └─────┬─────┘
                          ▼
            frame bank  [ f0 │ f1 │ f2 │ f3 │ … │ f15 ]
                          ▲
              which frame plays right now?
              Timbre Sweep ── Hold / Ping-Pong / Repeat ride
              Frame Scan ──── periodic Shape wobble on top
              PWM ─────────── scans the duty bank (pulse)

              Vibrato LFO + Pitch Envelope ──▶  pitch
              Amp Envelope × Tremolo LFO ────▶  volume
            """, caption: "Signal flow: generators shape the bank, modulators ride through it."),
            .heading("The frame bank (Table section)"),
            .bullets([
                "**Frames** is the bank size (1–32). More frames = finer sweep steps. 16 is a good default for filter and ring-mod banks.",
                "**Frame Size** is the length of one cycle in samples (16–256). 64 is the chip-classic choice; smaller sizes sound rawer and cost less Chip RAM.",
                "The frame strip below always shows the actual baked bank — what you see there is what plays, on macOS and on the Amiga.",
            ]),
            .heading("Custom frame editor"),
            .paragraph("Choose **Custom** or click **Edit Bank as Custom** to freeze the complete bank exactly as it currently sounds and open the waveform workbench. Custom never starts with silence: every existing frame is retained, and changing the frame count or frame size preserves and resamples the authored cycles independently."),
            .bullets([
                "Select any frame in the timeline, then draw freehand with **Pencil**, replace a range with a straight **Line**, or return samples to zero with **Erase**. The amplitude grid can stay free or snap to musical fractions.",
                "Insert a blank frame, duplicate, delete, move, copy, or paste frames. **Generate** replaces the selection with sine, triangle, saw, square, noise, or silence; **Process** normalizes, removes DC offset, smooths, inverts, or reverses it.",
                "**Morph** inserts 1, 2, 4, or 8 evenly interpolated transition frames between the selection and its next neighbor. This is the fastest way to turn two drawn endpoints into a smooth moving timbre.",
                "Canvas strokes are continuous even when the pointer moves quickly, update an active preview live, and count as one Undo step per drag.",
            ]),
            .paragraph("A Custom bank is the finished source material, so Filter Bank and Ring Mod generation are disabled after the bank is frozen. Timbre Sweep and Frame Scan remain available: they move through the frames you drew without rebuilding them."),
            .heading("Filter Bank — sweeps with resonance"),
            .paragraph("A real-time resonant filter is far too expensive for an OCS tracker routine. The trick: a single-cycle wave is periodic, so filtering it just produces *another* single cycle. The Filter Bank therefore renders the filter **into the frames** — frame 0 uses **Cut Start**, the last frame uses **Cut End**, with everything in between interpolated. **Slope** selects 1–4 poles, corresponding to 6, 12, 18, or 24\u{202F}dB per octave. **Resonance** adds the classic peak at the cutoff; its top 10% enters a controlled self-oscillation region, which adds a strong cutoff harmonic before the bank is normalized."),
            .sketch("""
            frame:      0          5          10         15
            spectrum:   █▇▆▅▄▃▂▁   █▇▆▄▂▁     █▆▄▁       █▁
                        bright ─────────────────────▶ dark
            resonance adds a moving peak ▲ at the cutoff
            """, caption: "A lowpass sweep baked into 16 frames of a saw wave."),
            .paragraph("**LP** (lowpass) is the classic synth sweep, **HP** (highpass) thins the sound out, **BP** (bandpass) makes vowel-like, hollow timbres. Because the bank is baked on the Mac, you can afford any resonance — the Amiga only ever plays finished frames."),
            .heading("Ring Mod — bells and metal"),
            .paragraph("Ring modulation multiplies the base cycle with a sine at an integer **Harmonic** of the note. Integer ratios keep the result a clean single cycle, so this bakes into the bank exactly like the filter. **Depth** blends dry and modulated signal. With **Sweep across bank** enabled, the depth rises from 0 in frame 0 to full in the last frame — riding through the bank then morphs from the plain wave into the metallic version, which is what makes bells and gongs move."),
            .heading("Timbre Sweep — the chip world's filter envelope"),
            .paragraph("The Timbre Sweep rides through the bank from **Start** to **End** (as a percentage of the bank) over **Duration**. **Loop** chooses what follows: **Hold** stays at End, **Ping-Pong** rides back to Start and continues in both directions, and **Repeat** jumps directly back to Start and begins the same ride again. Start at 0 % and end at 100 % over a baked lowpass bank and you get a closing-filter pluck; reverse it for a rising sweep. **Frame Scan** can add an LFO wobble on top of the sweep position, and for pulse waves **PWM** scans the duty bank the same way."),
            .sketch("""
            Hold       Start ─────▶ End ─────────
            Ping-Pong  Start ─────▶ End ─────▶ Start …
            Repeat     Start ─────▶ End │ Start ─────▶ …
            """, caption: "Timbre Sweep loop modes."),
            .paragraph("The Performance Variance card can make repeated triggers enter that motion differently. **Bank Start** shifts the sweep's initial frame around its programmed Start while still converging on the programmed End; without Timbre Sweep it shifts Frame Scan's base frame. **Scan Phase** independently offsets only the Frame Scan LFO. **Wave Phase** is different again: it changes the sample position inside one cycle, not the selected bank frame."),
            .heading("Motion over time"),
            .bullets([
                "**PWM** — periodic movement around the oscillator's base duty across a baked shape bank.",
                "**Vibrato** — pitch LFO in semitones.",
                "**Pitch Env** — a one-way pitch ramp (start → end semitones over a duration); the classic chip kick is +12 st falling to 0.",
                "**Tremolo** — volume LFO.",
                "**Frame Scan** — periodic movement through the frame bank, added on top of Timbre Sweep. Triangle moves linearly out and back (Ping-Pong), Saw ramps and jumps back (Repeat), Sine moves smoothly back and forth, and Square alternates between the two extremes.",
                "**Amp Env** — attack/decay/sustain/release volume shape. Note-off releases from the exact level the voice has reached, including during attack or decay.",
            ]),
            .paragraph("Frame Scan deliberately has no Hold shape: an LFO is periodic. For a one-way movement that stays at its destination, use Timbre Sweep with Hold; Frame Scan can still add movement on top."),
            .paragraph("PWM, Vibrato, Tremolo, and Frame Scan each offer **Delay** and **Fade In**. Delay holds that modulator's depth at zero after every note while its LFO phase keeps running; Fade In then raises the effective depth linearly to the chosen target. Zero for both parameters keeps the immediate response."),
            .paragraph("All four periodic modulators also offer a **Sync** picker next to their Hz rate: a beat value (1/8…16 beats, including dotted and triplet variants) locks one LFO period to the song's beat grid. A beat is rows-per-beat × speed ticks, so synced periods are exact on the tick raster and follow tempo changes automatically. Because the LFO phase keeps running underneath Delay and Fade In, the modulation emerges on that same grid. Synced LFOs also anchor to the pattern grid once the compiled macro reaches its loop, so staccato retriggers ride a running sweep instead of restarting it — the attack and modulation-onset portions always play from their start."),
            .heading("Chip playback"),
            .paragraph("Every wavetable instrument compiles its whole program into a **50 Hz tick macro** — one entry per PAL frame with the frame index, a pitch scale, and a volume scale — and macOS replays exactly that: stepped, 8-bit, nearest-frame. What you hear in the tracker is what Paula plays: frame pointers latch click-free at the loop wrap, period and volume step on tick boundaries."),
            .sketch("""
            tick @ 50 Hz   0 ──────────────────── 24 │ 25 ── loops ──▶
                           ├───── one-shot part ────┤ ├─ loop part ─┤
            frame index    0  1  2  3  …  14  15     │ 15 15 15 …
            pitch scale    +12 st … envelope … 0     │ vibrato cycle
            volume         64 … decay … sustain      │ holds, tremolo
            """, caption: "A compiled tick macro: envelopes and modulation onset live in the one-shot part, LFOs in the loop."),
            .paragraph("The 50 Hz grid affects modulators very unevenly. Vibrato and Tremolo change pitch and volume, and Paula keeps playing at whatever rate/level it was told between ticks — so a stepped pitch or volume LFO still sounds smooth at ordinary rates. PWM instead jumps the frame pointer to a *different waveform* on every tick, which is a timbre change, not a level change — the ear is far more sensitive to that, so PWM sounds gritty much sooner. Keep PWM rate near what the Slow PWM / Square PWM presets use (roughly 0.6–0.8 Hz, an exact divisor of 50 Hz so the loop seam is silent)."),
            .heading("On the Amiga"),
            .paragraph("Per tick and channel the OCS player updates the sample pointer (picked up when the frame loops), period, and volume. Aim below 20 raster lines for the complete PAL player tick. Occasional peaks up to 30 lines are allowed when they preserve musical quality; 30 is the hard ceiling. Verify dense simultaneous attacks with an A500 emulator trace."),
            .sketch("""
            chip RAM   [ f0 ][ f1 ][ f2 ] … [ f15 ]   one bank,
                              ▲                       16 × 64 bytes
            Paula AUDxLC ─────┘
            the player only moves this pointer each tick;
            Paula latches it click-free at the loop wrap
            """, caption: "Why it is cheap: the sweep is a pointer move, not DSP."),
            .bullets([
                "Tracker effects keep working: slides, portamento, and arpeggio move the base pitch, `Cxx`/`Axy` the base volume — the macro scales on top.",
                "For noise-like timbres, use a **scanned noise bank** (e.g. the Scanned Noise or percussion presets): every frame is a different random cycle and Frame Scan walks the bank one frame per tick — OCS-real pseudo-noise instead of a single looped buzz.",
                "Chip RAM cost is simply frames × frame size (a 16 × 64 bank is 1 KB) plus a few hundred bytes of macro data.",
                "Slow PWM macros keep a complete LFO cycle in their loop segment. The factory PWM presets use exact 50 Hz divisors so the loop seam never jumps across the 32-frame bank.",
            ]),
            .heading("Recipes"),
            .bullets([
                "**Acid bass** — saw, Filter Bank LP with high resonance, short Timbre Sweep 0 → 100 %, Amp Env with some sustain. Preset: *Acid Squelch*.",
                "**Sweep pad** — saw, Filter Bank LP, slow Timbre Sweep, gentle vibrato. Preset: *Resonant Sweep*.",
                "**Bell** — triangle, Ring Mod harmonic 5 with bank sweep, Timbre Sweep 100 → 0 %, long Amp Env decay. Preset: *Ring Bell*.",
                "**Evolving drone** — pulse, Filter Bank BP plus Ring Mod, slow Frame Scan instead of a sweep. Preset: *Metal Drone*.",
                "**Chip kick** — triangle, Pitch Env +22 → −6 st over ~0.16 s, Amp Env decay, no bank needed. Preset: *Chip Kick*.",
                "**PWM sweep** — pulse, 32-frame duty bank, slow PWM at a 50 Hz divisor rate for a chip-authentic swirl without stepping. Presets: *Slow PWM*, *Square PWM*.",
                "The ⟳ button on each panel randomizes just that block — good for finding variations of a working sound.",
            ]),
        ]
    )

    private static let undo = HelpArticle(
        id: "undo",
        title: "Undo & Redo",
        systemImage: "arrow.uturn.backward",
        blocks: [
            .paragraph("Edits to patterns and the arrangement can be reversed."),
            .keys([
                .init(keys: "Cmd-Z", description: "Undo the last edit."),
                .init(keys: "Cmd-Shift-Z", description: "Redo."),
            ]),
            .paragraph("Undo covers note and value entry, clearing, pasting, transposing, nudging and arrangement changes."),
        ]
    )
}
