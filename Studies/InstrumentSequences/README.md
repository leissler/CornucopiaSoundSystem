# Instrument sequence workshop

Open `Sequence Workshop.paulinche`, then open the first instrument and scroll to
Timbre Modulation > Pitch / Volume Sequence. Four Paula channels demonstrate a
pitch arpeggio, a zero-volume gated bass, a one-shot pitched drum and an echo lead.
No external samples or additional voices. The 19.2-second arrangement repeats its
pattern three times. Vector Flight is unchanged.

## Validation (2026-10-21)

A500 OCS PAL, 512 KB Chip RAM, 68000, Kickstart 1.3, FS-UAE 3.2.35:

| Fixture | Measured ticks | Maximum raster lines | Dropped events |
| --- | ---: | ---: | ---: |
| Sequence Workshop | 960 | 18 | 0 |
| Sequence Stress | 384 | 23 | 0 |
| Sequence Hybrid Stress | 384 | 25 | 0 |
| bo_traps.mod smoke | 360 | 14 | 0 |

The stress case retriggers all four voices simultaneously on every row with
non-unity pitch/volume steps, PWM bank movement, envelopes, tracker arpeggio and
a 2/3/4 groove. The complete workshop trace matches the Swift OCS reference on
all four channels. All 383 reference ticks of the stress arrangement match too;
the capture also includes the first tick after arrangement wrap. The hybrid stress
adds four PCM attacks, beat-synced PWM and delayed notes; its first 383 ticks
also match exactly, including body handoffs. The MOD smoke
matches its 360-tick reference prefix. These are measured fixtures, not a proof
for every possible song; the trace checker retains the absolute 30-line ceiling.

`*.trace` are the raw PCHTRC2 captures; `*-reference.json` contain the Swift
reference. To reproduce, export either project with profile
`a500-ocs-pal-512k`, then run the generated `make trace` with
`TRACE_FRAMES=960` (workshop) or `384` (stress), `TRACE_MAX_RASTER=30`, and a
local `KICKSTART_ROM`. Use the generated parity tool with the matching reference
length (383 for the stress trace's first pass).

Both sequence lanes share a clock. Step pitch adds to the note and existing
pitch envelope; step volume multiplies the existing envelope and tracker volume.
Zero volume keeps the oscillator and sequence running. After a sampled attack,
the sequence starts at the body handoff. Disabling it restores the prior macro.
Long combinations remain exact on the Mac, but OCS export rejects tables above
4096 entries. Matching periods keep memory use small.
