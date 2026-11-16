# Vector Flight

An original Hybris-inspired four-voice study using Paulinche's existing synth
and hybrid-instrument facilities. No melody or audio was copied from Hybris.
The kick and snare contain short, deterministically synthesized PCM attacks;
there are no imported drum samples, extra mixed voices, reverb or delay.

The song has 384 rows at five PAL ticks per row: 1920 ticks / 38.4 seconds.
Tempo 125 keeps the host tick at 20 ms; speed 5 gives a musical tempo of 150
quarter notes per minute. Explicit `[5, 5]` groove fixes the PAL grid.
All six order entries play once.

| Channel | Role | Existing synthesis |
| --- | --- | --- |
| 1 | Syncopated bass | Narrow pulse; resonant filter-bank bass in the contrast |
| 2 | Beat-anchored lead and response | Filtered pulse, delayed vibrato, ADSR; ring-bank response |
| 3 | Chords on the beat | Continuous filter/ring bank and tick arpeggios; static pulse in the contrast |
| 4 | Shared drums | Hybrid punch kick and crack snare; scanned-noise hat |

Nine wavetable instruments share these four Paula channels. Every drum replaces
the previous drum on channel 4, including its tail. Tonal and noise components
are baked into one attack or bank; the Amiga performs no software mixing.

## Song-wide arpeggio timbre

Instrument 02 combines a resonant two-pole low-pass bank (cutoff 4-90%,
resonance 74%) with third-harmonic ring modulation at 75% depth. The
**Modulation > Song Bank Motion** timeline selects the bank frame by absolute
song tick. It overrides the patch's bank clock while leaving note envelopes,
tracker arpeggios and oscillator phase independent.

| Song tick | Time | Bank position | Transition to next point |
| --- | --- | --- | --- |
| 0 | 0.0 s | 0% | Open over three bars |
| 240 | 4.8 s | 100% | Hold |
| 280 | 5.6 s | 100% | Close across the pattern boundary |
| 440 | 8.8 s | 4% | Open across the next pattern boundary |
| 680 | 13.6 s | 100% | Hold |
| 720 | 14.4 s | 100% | Close gradually |
| 920 | 18.4 s | 0% | Hold through the static-chord contrast |
| 1280 | 25.6 s | 0% | Open over three bars |
| 1520 | 30.4 s | 100% | Hold |
| 1560 | 31.2 s | 100% | Close across the pattern boundary |
| 1720 | 34.4 s | 4% | Open towards the cadence |
| 1840 | 36.8 s | 85% | Hold to the end |

The principal openings last three bars (4.8 seconds), down from 12.8 seconds
in the preceding version. Both closing and opening segments cross pattern
boundaries without restarting; chord attacks also leave the timeline running.
The wider bank starts almost sinusoidal, then exposes stronger moving resonant
harmonics and ring sidebands. Each stored cycle is still peak balanced to keep
the closed end audible without clipping or extra Amiga processing.
The arpeggio still has **23 chord attacks**;
there are no half-bar restarts or intermediate volume dips. All pattern cells,
the nominal +7 dB gain adjustment and the other three channels are unchanged
from the approved sustain/gain revision. Only instrument 02's bank and its
song timeline changed in this revision. The static
chord patch in the contrast intentionally has no bank modulation.

Song Bank Motion is stored in the song, keyed by instrument ID. The editor
supports point time/position, hold, enable and loop start, through an undoable
command with live playback refresh. The loop ends at the final point; without
a loop the final value holds. Repeated arrangement slots occupy distinct song
times. Seeking and transport loops return to their arrangement position.
Standalone instrument audition uses the patch's ordinary note/pattern clock.

On export, the timeline becomes four 16-bit frame offsets per PAL tick plus
one pointer per expanded arrangement row. Runtime interpolation is unnecessary.
New notes start on the current frame from their first DMA cycle. Held voices
also receive the correct frame when the song wraps before their next note.
This demo adds a 16,900-byte timeline; removing its old Pattern-clock variants
recovers some of that space.

This first export version supports pure wavetable targets, fixed speed or an
explicit groove, and linear arrangements including repeated slots. Target Lab
rejects internal B/D jumps, E6 loops, EE pattern delays, instrument-only changes,
instrument changes combined with tone portamento, duplicate active targets,
and more than 8192 expanded rows. PCM attacks can coexist on other instruments
(the demo drums), but cannot be modulation targets. Filter and ring settings
remain baked into each bank; this is not arbitrary live DSP or independent
cutoff/ring-depth automation. Old projects without a song track keep their
existing Note/Pattern clocks and encoded project format.

Historical bank balancing and +7 dB measurements remain in
`Validation/arp-level-balance.json`, `Validation/ocs-level-measurement.json` and
`Validation/sustain-gain-measurement.json`. The prior song, generator, listening
file and report are preserved in `Previous/`.

## Drum and rhythm revision

The kick replaces the old stepped, high-pitched triangle attack with a 24 ms
synthesized beater and continuous pitch drop (about 286 to 67 Hz), followed by
a sine-rich 128-sample body with a second harmonic, a gentler downward pitch
envelope and a 180 ms decay. Its attack is normalized to roughly 8.3 kHz on
OCS. The existing hybrid handoff blends one body cycle into the attack tail.

The snare combines a 60 ms synthesized strike (185/330 Hz membrane components
and filtered wire noise) with a scanned noise bank containing a tonal body and
baked saturation. The body decays over 130 ms. Main hits use full tracker volume;
fill hits retain their dynamics. Maximum effective playback rate is 29.54 kHz,
below the profile's 31.389 kHz ceiling. The hat patch is unchanged.

The former melody was deliberately syncopated: most phrases began one row,
or 100 ms, after the beat, and many accents used odd sixteenth-note rows.
The revision preserves its pitch sequence and 87 note triggers, but places
75 attacks on quarter-note beats and 12 on eighth-note offbeats. Main-theme
rows are now `0, 4, 8, 10, 12` within a bar; the ring response uses `0, 4, 8`.
The bass/chord score and drum trigger positions are unchanged. Articulation is
adjusted around the new lead positions. No onset is moved to avoid CPU load.

| Time | Bars | Section | Listening focus |
| --- | --- | --- | --- |
| 0.0-6.4 s | 1-4 | Launch | Kick/snare character, continuous filter/ring motion, first lead answer |
| 6.4-12.8 s | 5-8 | Vector A | Beat-anchored lead motif |
| 12.8-19.2 s | 9-12 | Vector B | Longer notes, vibrato, dominant turnaround |
| 19.2-25.6 s | 13-16 | Ion field | Filter-bank bass and ring response |
| 25.6-32.0 s | 17-20 | Return | Main motif with stronger lead articulation |
| 32.0-38.4 s | 21-24 | Home vector | Cadence, simultaneous final hit, silent ending |

## Deliverables

The audio renders listed below (`.wav`/`.mp3`) are not part of the public
repository; regenerate them with the export and capture workflow described in
`Docs/ocs-host-playback-parity.md`.

- `Vector Flight.paulinche`: current editable native song.
- `Compose.swift`: deterministic composition, waveform and attack generator.
- `VectorFlight`: current standalone Amiga Hunk executable for a 68000.
- `Vector Flight - OCS PAL.wav`: actual emulator audio, boot lead-in removed.
- `Vector Flight - Listen.mp3`: the same performance with a constant +6 dB gain.
- `Vector Flight - Resonanzfahrt v7.mp3`: identical current listening file
  under a fresh name for the embedded audio player.
- `Vector Flight - Arpeggio Solo v7.mp3`: current OCS capture of channel 3
  alone, with the other three channels empty and a constant +12 dB listening
  gain, showing the faster resonant bank motion.
- `Vector Flight - Songweite Fahrt v5.mp3`: historical slower listening version.
- `Vector Flight - Arpeggio Solo v6.mp3`: historical OCS capture of channel 3
  alone, with the other three channels empty and a constant +12 dB listening
  gain, before the faster resonant bank revision.
- `Vector Flight - Arpeggio A-B v6.mp3`: the same E-minor arpeggio at
  0.3-1.5 seconds, then 13.1-14.3 seconds, separated by 0.4 seconds of silence.
  Both excerpts use the same +12 dB gain and 5 ms edge fades. This contrasts
  the early bank position with the open end of the long ramp.
- `Validation/arpeggio-solo-v6.json`: audio measurements and solo trace summary.
  The fourth harmonic rises by 17.22 dB relative to the fundamental between
  ticks 20 and 680 on the same root note. The timbre change reaches the actual
  audio output; the complete solo capture passes all 1920 reference ticks,
  with no dropped events and a maximum of 11 raster lines.
- `Validation/faster-timbre-solo-audio.json`: current solo audio measurements.
  Within the first sustained E-minor chord, harmonics 4-12 grow from 0.005%
  to 39.3% of the measured harmonic energy between 0.2 and 2.4 seconds.
  All 32 bank frames occur in the first opening. The solo's full 1920 ticks
  match the reference with 23 chord attacks, no dropped events and a maximum
  of 11 raster lines. This is a separate solo measurement; the complete mix
  remains at 21 raster lines.
- `Vector Flight - Drums A-B.wav`: 3.2 seconds of the previous drums, a 0.4-second
  pause, then the same two launch bars with the revised drums. The lead is
  silent here; accompaniment and +6 dB playback gain are identical. Both
  excerpt endings have a 5 ms fade to avoid an edit click.
- `Validation/song-modulation-stress.paulinche`: four independent song tracks,
  holds/loops, repeated slots, uneven groove and explicit/note-only triggers.
- `Validation/arp-level-balance.json`: waveform and rendered-stem level comparison.
- `Validation/result.json`: current source hashes, full-pass state comparison,
  raster distribution, audio and composition checks.
- `Previous/`: preceding song, generator, listening version and its validation
  report, preserved for comparison.
- `Vector Flight - Study.zip`: current song, generator, listening files, Amiga
  player, generated OCS project and validation evidence.

`OCS/` is generated and ignored by Git. It contains assembly, waveform data,
trace tools, Swift reference state and a bootable DH0 directory. The standalone
player contains all its data and needs no external sample files. No Kickstart
ROM is distributed. `Stems/` and the host reference WAV are local analysis aids
and are excluded from the bundle.

## Validation

The complete score passes all **1920 ticks** against the Swift reference on
four channels, with 463 triggers, no dropped events and a measured maximum of
**21 raster lines**. The preferred target remains below 20; the hard ceiling
is **30**. `faster-timbre-21-lines.trace` is the current full study;
`song-modulation-21-lines.trace` retains the preceding slower revision.

The four-channel stress fixture has four independently shaped timelines,
linear ramps, holds, two different loop starts, note-only triggers, repeated
slots and globally indexed `[5, 6, 7]` groove. Its full pass has 1152 ticks;
a further 40 ticks check the arrangement wrap while a voice sustains before
its next note. Maximum is **26 raster lines**. The full pass matches the
reference; the extra wrap window checks all four bank positions directly.
`song-modulation-stress-26-lines.trace` contains the complete 1192-tick capture.

Both were measured on FS-UAE: PAL A500, 68000, OCS, accuracy 1, 512 KB Chip RAM,
no expansion RAM, debug display, Kickstart 1.3. Actual hardware remains untested.
A passing trace certifies these fixtures and configuration, not arbitrary future
scores. The Target Lab CPU estimate is not budget certification.

Focused validation covers model/codec compatibility, point interpolation and
loops, repeated orders and groove, seek, clearing a live override, arrangement
wrap, realtime/offline sample identity, command mutation, exporter tables and
first-cycle frame seeding, the bundled demo and typography. The app was rebuilt
and restarted; its bundled demo, curve/hold/loop controls and Undo were checked.
The full suite had already run earlier on 2026-10-21; its sole failure was the
existing factory-library integration test with eight missing external samples.
It was not repeated for this change. The demo is self-contained.
The faster timbre revision changes only the demo bank, timeline and artifacts;
its two bundled-demo tests pass, and both full mix and solo were captured and
checked afresh against the OCS reference. The app was rebuilt, restarted and
the bundled demo opened; the new timeline points were verified in the editor.

`bo_traps.mod` inspection, export, 68000 assembly and a 360-tick smoke pass
succeed (14 raster lines, no drops). Its previously documented one-unit
period-slide discrepancy remains outside this modulation change.

Target Lab estimates **59,310 bytes**. Interactive Hunk sections total
**81,490 bytes**: code 4,756, screen 10,240, data 66,494, excluding loader and OS
overhead. The trace build additionally allocates its trace buffer and boots
within the same 512 KB configuration.

Audio is captured directly to WAV through OpenAL Soft's wave backend. BlackHole
and system audio routing were not changed. Only boot lead-in is removed; the
listening MP3 applies constant +6 dB gain, without EQ, limiting, compression or
timing edits. Its decoded peak remains below full scale. Exact levels, hashes,
raster distributions and configuration are recorded in `Validation/result.json`
and `Validation/faster-timbre-audio.json`. The preceding revision is retained
in `Previous/Before Faster Timbre.*` with its generator and validation report.

All older traces and listening revisions are retained as historical evidence.
