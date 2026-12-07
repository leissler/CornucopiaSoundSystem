# OCS/Host Playback Parity

This document records the deterministic playback-parity work completed on
2026-07-24. The immediate reference material was the four-pattern
`Wavetable Synth Demo.paulinche` song.

## Acceptance Contract

Correct chip-visible playback state is the primary acceptance criterion:

- the same row and tick,
- the same trigger decision,
- the same base and effective period,
- the same logical and effective volume,
- the same instrument output gain,
- the same wavetable frame and macro position,
- the same precise glide state,
- and the same rhythmic-gate substep and open/closed state.

State parity and timing are separate checks. As of 2026-10-20 the preferred
player target is below 20 raster lines; occasional excursions are acceptable
for musical quality, with an absolute ceiling of 30. The state comparator
reports timing without judging it. Standard `make parity` and fixture workflows
also invoke the trace checker, which warns above 20 and rejects anything above
30 even with `--ignore-raster`. Old 34-line results below are historical and
would fail today's combined acceptance workflow.

Raster reads now validate VPOSR after the long VPOSR:VHPOSR read. A 68000 uses
two 16-bit bus cycles for a long read; at PAL frame wrap, an unchecked read
could combine V8 from line 311 with the low byte from line 0 and falsely report
268 elapsed lines. The retry also protects the 255-to-256 boundary.

## Simultaneous attacks (2026-10-20)

The 38.4-second `Studies/VectorFlight` score now uses its original simultaneous
chord, bass, lead and drum attacks. On the same restored score, the original
player reached 22 lines; the optimized player reaches 19 across all 1920 ticks,
with 487 triggers, zero dropped events and full four-channel state parity.
Twenty-four ticks reach the maximum. The eleven focused emulator parity
fixtures also pass, including pattern vibrato and native release.

The row path resolves gain only after all events, avoids repeated hardware
period writes, shares the note fast path with tick arpeggio, and expands fixed
four-channel output loops at export. Tracker modulation reset checks are
omitted only when no pattern contains 4xy or 7xy; instrument modulation remains
unchanged. The music and synth patches carry no CPU-driven timing workaround.
These measurements cover this configuration, not arbitrary future songs.

## Hybrid percussion and lead grid (2026-10-20)

The subsequent Vector Flight revision adds original synthesized 24 ms kick and
60 ms snare attacks through the existing hybrid path, with both drums sharing
channel 4 with the hat. Lead accents move from odd sixteenth-note rows to
quarter beats and selected eighth-note offbeats. The current revision reaches
20 lines on three of 1920 ticks, with full four-channel state parity and zero
dropped events; the earlier 19-line result above belongs to the preceding score.

This exercise exposed that `OCSPlaybackReferencePlayer` advanced macros during
the PCM prelude even though the existing 68000 player correctly deferred them.
The reference now derives the prelude wait from the adapted compiled asset's
word length and triggered period, rounded up to PAL ticks. Tests cover
transposition, retrigger and frame-bank reduction. All eleven existing emulator
fixture traces match regenerated references. Runtime player assembly is
unchanged by this revision.

## Hippel/TFMX importer regression check (2026-12-07)

PR #1 (`bcc8c95071caa02f2b161731b428c832fa233885`, plus the import-lifecycle
and render-time validation fixes) was compared with its master base
`df58201daab8a5cebfaf542b3a745e169ccf74c4`. Both CLI builds exported the
same input files with `export-ocs-test --profile a500-ocs-pal-512k`:

- All twelve `OCSPlayerParityFixtures`, generated once with the baseline CLI.
- The three bundled projects: Glass Tide, Tied Lines and Vector Flight.
- All three InstrumentSequences study projects.
- All four VectorFlight validation projects and the current Vector Flight study.

All 449 files across these 23 exports were byte-identical without filtering or
normalization. This includes the generated 68000 assembly, sample assets,
event/package data, memory estimates and host reference traces. The assembled
1920-frame Vector Flight trace executables were also byte-identical. These
existing native projects therefore gain no OCS instructions, data or memory
cost from the importer changes.

Fresh FS-UAE runs used the exported A500/PAL/512K configuration and Kickstart
1.3 rev 34.5. Both master and PR Vector Flight exports passed all 1920 ticks
with full four-channel state parity, 463 triggers, zero dropped events and a
maximum of 21 raster lines. Both emit the same warning above the preferred
20-line target and pass the hard 30-line ceiling. This measurement supersedes
the older score-specific maxima above for the current study file; it does not
show a PR regression. All twelve PR parity fixtures also passed, with maxima
of 10, 9, 12, 15, 18, 10, 10, 12, 11, 16, 12 and 12 lines respectively.

Imported tick tables compile to the existing six-byte wavetable macro entries;
the 68000 player has no new interpreter or per-tick table scan. It reads one
entry per active channel per tick. Table length affects data size (up to 4096
entries plus the eight-byte header), while period/volume scaling and wrap
paths retain their existing content-dependent costs. Newly imported songs
still need their own RAM and raster-budget validation. These checks establish
no regression for the covered native projects, not a budget guarantee for
arbitrary imported material or a fresh real-hardware timing measurement.

## Deterministic Verification Path

`OCSPlaybackReferencePlayer` is a small pure Swift player for the state contract.
It produces one `OCSPlaybackReferenceTick` per PAL VBlank. The exported OCS test
project writes the corresponding post-tick state from the 68k player. A
generated `compare_parity.py` compares every field for every channel and tick.

The emulator trace uses compact 80-byte `PCHTRC2` records. An earlier 128-byte
record exhausted the Kickstart 1.x BSS loader for a complete song pass; the
compact format keeps the full 3264-tick reference in memory.

Top-level workflows:

```bash
# Generate and compare all focused fixtures in one emulator boot.
make ocs-parity-fixtures

# Compare one complete song pass and enforce the hard 30-line ceiling.
make ocs-parity PROJECT=/path/to/song.paulinche

# Generate a host stereo reference through the realtime chip renderer.
.build/debug/paulinche render-project-stereo \
  /path/to/song.paulinche /tmp/host.wav 48000 0.7 1.0

# Generate per-channel host diagnostics.
.build/debug/paulinche render-project-stems \
  /path/to/song.paulinche /tmp/host-stems 48000
```

The optional final two stereo-render arguments are Stereo Separation and
Wavetable Level. Pass the emulator/player settings explicitly for reproducible
audio comparisons.

Every exported OCS test project also contains:

- `reference-trace.json`,
- `tools/check_trace.py`,
- `tools/compare_parity.py`,
- and a generated `make parity` target.

## Display Skins

The exported player has one `Paulinche_Tick` implementation and two
compile-time display skins:

- `make run-debug` builds the original one-bitplane diagnostic display.
- `make run-showcase` builds the three-bitplane Cornucopia showcase.
- `make parity` and `make parity-showcase` compare both skins against the same
  `PCHTRC2` musical-state contract.

The display define changes display setup, screen memory, and post-tick drawing
only. The showcase host-planarizes its static 320x256 artwork during export and
updates only VU, transport, progress, palette, and raster telemetry after
`Paulinche_Tick`. Raster measurements remain informational for parity because
additional bitplane DMA can move the measured maximum without changing player
state.

## Focused Fixtures

`OCSPlayerParityFixtures` supplies eleven small regression songs:

1. constant tracker volume plus instrument output gain,
2. precise `Gxx` glide with inherited wavetable tuning,
3. `Hxx` rhythmic gates on sample and wavetable voices,
4. Timbre Sweep Hold, Ping-Pong, and Repeat modes,
5. all four Frame Scan LFO shapes,
6. combined Timbre Sweep, Frame Scan, and macro volume,
7. tracker arpeggio composed with wavetable macro pitch,
8. native `Ixx` release after gain and macro volume,
9. default-volume wavetable triggering on channel four,
10. four phase-aligned full-scale square waves at unity gain,
11. additive pattern `4xy` plus internal wavetable vibrato, including `400`,
    retrigger phase reset, and `6xy`/`600` volume-slide continuation.

All eleven fixtures match the Swift reference exactly. Their measured maximum
raster values were 10, 10, 13, 17, 20, 11, 11, 13, 12, 17, and 12 lines
respectively; these values are recorded only as diagnostics.

## Bugs Found and Fixed

The parity path exposed several independent problems:

- Trace records were too large for a complete Kickstart 1.x song pass.
- A trace-only wavetable hook clobbered the active channel register.
- Instrument output gain, tracker volume, macro volume, release, and gates were
  not composed in one stable order.
- Wavetable macro pitch overwrote tracker arpeggio and glide output instead of
  scaling it.
- High wavetable notes hit Paula's minimum safe period and therefore played at
  the wrong pitch.
- Wavetable frame sizes other than 64 samples did not compensate oscillator
  period.
- Precise `Gxx` speed did not inherit baked wavetable octave/fine tuning, making
  an instrument tuned down by two octaves glide four times too slowly.
- Several intermediate `AUDxVOL` writes occurred during one VBlank. A gate or
  release that ended at zero could therefore leak a brief earlier base/macro
  level into the audio stream.
- The project-render CLI accepted a sample-rate argument but did not pass it to
  the WAV writer.
- The default Wavetable Level was 0.5, attenuating a pure-wavetable song by
  6.02 dB merely to reserve room for PCM voices that were not present.
- Host crossfeed increased the total mix level by up to 6.02 dB as Stereo
  Separation approached mono instead of preserving the hard-stereo level.

The OCS player now computes every volume stage in state and performs exactly one
regular final `AUDxVOL` write per channel and tick. Pitch effects write a shared
effective-period state, after which the wavetable macro applies its scale.

## Target-Safe Wavetable Banks

`OCSWavetableAdapter` creates a target-only frame-bank layout. It never mutates
the song document.

The document's oscillator-period reference is a 64-sample cycle. If the highest
used note or modulation would exceed the safe Paula sample rate, the exporter
can reduce a bank from 64 to 32 or 16 samples per cycle. The emitted period and
precise-glide speed are compensated so musical pitch and glide duration stay
unchanged. The package manifest records the compiled frame size and period
scale.

For the reference song the target compiler reduces:

- instrument 05 `PWM Square`: 64 -> 32, 50.0 -> 25.0 kHz,
- instrument 07 `Vibrato Lead`: 64 -> 32, 39.9 -> 19.9 kHz,
- instrument 10 `PWM + Vibrato`: 64 -> 32, 33.2 -> 16.6 kHz.

Target Lab reports these as warnings and leaves the original instruments
unchanged.

## Reference-Song Result

The complete reference song passes:

```text
trace ok: frames=3264 row=543 tick=5/6 triggers=320
          dma_enables=238 loop_refreshes=320 max_raster=34
parity ok: ticks=3264 channels=4 max_raster=34 (informational)
```

The emulator and host renders are both 48 kHz, stereo, and 65.28 seconds long.
The formerly incorrect opening glide now agrees within Paula's integer-period
resolution. The final gate/release silence is digital silence in both files.

Audio is close but is not claimed to be sample-identical. Right-channel
pitch/chroma similarity across active sections is 0.976 through 0.993. The
largest remaining measured section difference is order 2 on the left, where
the OCS render is approximately 2.03 dB louder.

## Emulator Audio Capture

FS-UAE 3.2.35 does not accept its old `sound_output = wav` option. A direct
capture is nevertheless possible through the OpenAL Soft wave backend. The
capture used this configuration:

```ini
[general]
drivers = wave
channels = stereo
sample-type = int16
frequency = 48000
stereo-mode = speakers
stereo-encoding = basic
output-limiter = false
dither = false

[wave]
file = /tmp/paulinche-ocs-raw.wav
```

Run the generated emulator launcher with that file selected through
`ALSOFT_CONF`. Generated FS-UAE projects disable all virtual floppy-drive
sounds, because otherwise drive clicks contaminate the waveform. Trim the boot
lead-in to the first song tick and keep exactly one reference-song pass.
Do not hard-code the boot offset: align several later gate/silence boundaries
against the Host render as well as the first onset. The fresh 2026-07-24 capture
used a 6.63575-second offset and retained exactly 65.28 seconds.

This capture is intentionally raw:

- no limiter,
- no dither,
- no post-normalization,
- no virtual-drive sounds,
- and the Amiga's switchable analogue low-pass filter is bypassed by the player
  through CIA-A `/LED`.

## Loudness Interpretation

With Stereo Separation 0.7 and Wavetable Level 1.0, the current fresh comparison
pair measures:

| Raw render | Integrated loudness | Sample peak | True peak | TP headroom |
| --- | ---: | ---: | ---: | ---: |
| Host | -19.5 LUFS | -9.25 dBFS | -8.1 dBTP | 8.1 dB |
| OCS/FS-UAE | -18.8 LUFS | -8.00 dBFS | -8.0 dBTP | 8.0 dB |

There is therefore no evidence of an additional global UAE damping stage: the
OCS file is only 0.7 LU louder than the host reference and their true peaks are
within 0.1 dB. Both raw paths honor tracker volume, per-instrument `outputLevel`,
Wavetable Level, envelopes, macros, releases, and gates.

The Host mixer keeps the Paula scale of `1 / channelCount` per voice. Its
crossfeed is level-preserving: at full separation, each voice contributes 0.25
to one side; at mono, it contributes 0.125 to each side. Wavetable Level now
defaults to unity because PCM balance is irrelevant when no PCM voice is
playing.

The command-line Host render deliberately omits the app's Master Gain, and the
emulator capture is not listening-normalized. For a separate listening-level
comparison, the same factor of 2 (+6.02 dB) was applied to both raw files:

| Listening render | Integrated loudness | Sample peak | True peak | TP headroom |
| --- | ---: | ---: | ---: | ---: |
| Host, Master Gain 2.0 | -13.4 LUFS | -3.23 dBFS | -2.1 dBTP | 2.1 dB |
| OCS/FS-UAE, same post-gain | -12.7 LUFS | -1.98 dBFS | -2.0 dBTP | 2.0 dB |

The OCS row is a comparison post-gain, not a hidden target-player master stage.
Neither file was normalized independently. For this song the Host sample peak
stays below the soft-clip knee, so the app's Master Gain path is identical to
the linear +6.02 dB result. Both listening renders retain approximately 2 dB of
true-peak headroom.

### Full-Scale Four-Square Boundary

Fixture 10 triggers the same 64-sample full-scale square wave on all four
channels, phase-aligned, at tracker volume 64, instrument level 1.0, and
Wavetable Level 1.0:

| Raw render | Sample peak | True peak |
| --- | ---: | ---: |
| Host, hard stereo | -6.02 dBFS | -4.0 dBTP |
| Host, mono | -6.02 dBFS | -4.0 dBTP |
| OCS/FS-UAE | -4.08 dBFS | -3.8 dBTP |

The near-identical true peaks confirm that the remaining raw scale is Paula's
four-channel mix law, not hidden Wavetable or emulator damping. At the app's
+6.02 dB Master Gain, the Host sample peak reaches the final soft clipper near
0 dBFS as intended.

## Remaining Audio Work

- Double- and triple-time gates can sound louder on OCS even though the current
  `H21` windows are 0.2 to 0.5 LU quieter in integrated measurement. Compare
  isolated `H2x`/`H3x` captures, tick-window energy, transition peaks, waveform
  phase at `AUDxVOL` writes, and then real hardware.
- Isolate the approximately +2.03 dB left-channel difference in order 2.
- The final soft clipper bounds sample values but is not an oversampled
  true-peak limiter. The pathological four-square fixture can reconstruct at
  +1.6 dBTP after +6.02 dB Master Gain despite remaining below 0 dBFS at sample
  points. If the output contract must cover inter-sample peaks, add an
  oversampled true-peak limiter rather than restoring blanket Wavetable
  headroom.

## Validation State

The focused Target Lab, package export, OCS test-project export, reference
player, WAV export, and typography tests pass. `git diff --check` passes. The
unfiltered suite has one machine-local fixture failure because these installed
factory samples are absent:

```text
E-Bass Slap C2.wav
Piano 3 C4.wav
Tines-EP 2 C4.wav
Kora C4.wav
MusicBox G4.wav
Kick 909 3.wav
Snare 909 3.wav
ClosedHH 909 2.wav
```


## Pattern-clock timbre motion

`WavetableSynthProgram.timbreClock` defaults to `note`; `pattern` seeds bank
motion with the elapsed pattern ticks at a note trigger. The seed sums groove
row lengths rather than multiplying by nominal speed. Volume and pitch remain
on their per-note clock. The host applies the seed only to bank selection;
the OCS exporter rotates the bank entries into deduplicated per-anchor macro
variants with one tick per entry. Expanding held entries preserves odd anchors.
The event's bank sample pointer starts on the same frame as its macro.

Note-only triggers use event flag bit 5 to override the cached macro and initial
sample pointer without changing instrument or gain memory. A `$fffe` reentry
sentinel identifies a pure Pattern-clock bank start; the player converts it to
unanchored `$ffff` and bypasses hybrid-prelude detection. A frame offset must
not be mistaken for an attack sample. These branches are emitted only when a
Pattern-clock instrument is present; old Note-clock songs keep the same binary.

The clock restarts at each pattern boundary. Target Lab rejects PCM attacks on
Pattern-clock patches, order-dependent inherited instrument selection, changing
Fxx speed without an explicit groove, and uneven grooves whose cycle does not
align with pattern lengths. These restrictions keep shared pattern tables
independent of order context.

Vector Flight's 1920-tick trace passes four-channel parity at a maximum of 20
raster lines. `Studies/VectorFlight/Validation/pattern-timbre-stress.paulinche`
exercises four simultaneous clocks, note-only triggers and `[5, 6]` groove:
352 ticks, full parity, maximum 25. Both use the existing hard ceiling of 30.
See the study README and validation report for exact configuration and hashes.


## Song-wide bank modulation (2026-10-21)

`PaulincheSong.bankModulations` stores instrument-ID keyed bank-position points
in absolute song ticks: linear segments, holds and an optional loop beginning
at `loopStartTick` and ending at the final point. Disabled/absent tracks leave
legacy clocks unchanged. A song plan accounts for expanded order repeats and
global groove phase. Host seek/transport loop, realtime and offline renderers
share that plan; note pitch/volume clocks and Paula cycle latching stay separate.

The OCS exporter emits four bank-offset words per tick and a row-pointer table.
The player selects the row's tick slice before decoding notes, seeds the first
DMA cycle at the current bank frame and overrides the bank word in the existing
macro path. It performs no interpolation or software mixing. A static patch
with a song track receives a running macro. Initial table values also account
for a held instrument crossing the arrangement wrap. Songs without modulation
omit the new runtime branches. Order repeats now expand in the reference and
OCS row stream; trace/showcase local rows wrap within the original pattern.

Export restrictions are explicit Target Lab errors: pure wavetable targets,
linear arrangement, fixed speed/explicit groove, no instrument-only changes or
instrument changes with tone portamento, at most 8192 expanded rows. B/D, E6
and EE flow is not yet supported with song tracks. These restrictions do not
add restrictions to old songs without such tracks.

Vector Flight retains all score cells, bank frames, gain settings and drum/lead
patches. Its first opening lasts 640 PAL ticks (12.8 seconds), crossing two
patterns; the later opening lasts 480 ticks (9.6 seconds). Current full-pass
parity: 1920 ticks, four channels, no drops, maximum 21 raster lines.
The independent four-track stress fixture covers unequal curves, holds,
modulation loops, `[5, 6, 7]` groove, note-only triggers and repeated slots:
1152 reference ticks plus 40 directly checked arrangement-wrap ticks,
maximum 26. Both use PAL A500 OCS, 68000, accuracy 1, 512 KB Chip RAM and debug
display. Actual hardware remains untested. The hard ceiling remains 30.
See `Studies/VectorFlight/README.md` and its current validation report.
