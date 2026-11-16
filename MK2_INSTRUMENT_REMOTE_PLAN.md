# KONTROL/MASCHINE Instrument Remote

## Architecture

Paulinche owns the semantic instrument scene, page state, commands, undo, and
sound mutations. `PaulincheCompleteControlAdapter` translates that scene into
the product-specific `PaulincheSurfaceKit` renderer. KONTROL and MASCHINE use
the same scene and normal device profile, so no sound-design behavior is hidden
in hardware callbacks.

The sample editor keeps its waveform/region workflow. The wavetable editor is a
separate nine-page surface optimized for sound creation. Custom frame drawing
stays on the Mac; an existing custom bank can still be played and scanned.

## Global operation

- PAGE LEFT/RIGHT moves through the nine wavetable pages. Boundary lamps turn
  off when no further page exists.
- E1-E8 always edit the value directly above the physical encoder.
- Encoder turns use the app-side velocity-aware scaler for continuous values.
  Discrete values move predictably through their ordered choices.
- Encoder touch focuses the value cell. Double-touch restores that parameter's
  musical default.
- One stream of encoder reports is one undo step. Touch release or a short idle
  timeout closes the gesture.
- PRESET UP/DOWN changes instruments. The keybed/pads audition the current
  sound through the regular instrument-preview path.
- The 4-D encoder is deliberately unassigned on wavetable pages.

## Pages and encoder assignments

| Page | E1 | E2 | E3 | E4 | E5 | E6 | E7 | E8 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Source | Wave | Base | Duty | Frames | Frame Size | Octave | Fine | - |
| Performance | Pitch | Volume | Wave Phase | Bank Start | Scan Phase | - | - | - |
| Filter Bank | Type | Slope | Cutoff Start | Cutoff End | Resonance | - | - | - |
| Ring + Sweep | Harmonic | Depth | Across Bank | - | Start | End | Time | Mode |
| PWM | Shape | Rate | Sync | Depth | Delay | Fade | - | - |
| Vibrato | Shape | Rate | Sync | Depth | Delay | Fade | - | - |
| Frame Scan | Shape | Rate | Sync | Depth | Delay | Fade | - | - |
| Tremolo | Shape | Rate | Sync | Depth | Delay | Fade | - | - |
| Envelopes | Amp Attack | Amp Decay | Amp Sustain | Amp Release | Pitch Start | Pitch End | Pitch Time | - |

When beat sync is selected, the free-rate encoder is visibly disabled. Filter
and Ring generation are disabled for custom banks. Frame Scan and Sweep require
at least two frames. Disabled cells are dim and do not bind their encoder.

## F1-F8 workflow

- Source: F1 Pulse, F2 Saw, F3 Triangle, F4 Noise, F7 Init, F8 Random.
- Performance: F1 Zero, F2 Subtle, F3 Wide, F4 Random.
- Filter Bank: F1 Power, F2 Init, F3 Random.
- Ring + Sweep: F1/F2/F3 control Ring Power/Init/Random; F5/F6/F7 do the
  same for Sweep.
- PWM, Vibrato, Frame Scan, Tremolo: F1 Power, F2 Init, F3 Random.
- Envelopes: F1/F2/F3 control Amplitude Power/Init/Random; F5/F6/F7 do the
  same for Pitch.

Power keys use the selected treatment, so enabled blocks remain readable at a
glance. Empty or unavailable keys stay dark and cannot fall through to a global
binding.

## Display system

Both 480x272 displays share one dense visual grammar:

- top-flush F-key bars aligned with the physical buttons;
- page title, instrument name, and a stable `PAGE n/9` indicator;
- a page-specific center visualization (wave bank, variance distribution,
  filter responses, Ring waveform, sweep, LFO, onset, scan range, or envelope);
- bottom-flush encoder cells aligned with E1-E8;
- selected, disabled, and touched states from existing Kit2 primitives.

This is implemented in the Paulinche product renderer, not as a new generic
Kit2 widget API. Snapshot tests render every page and verify distinct left and
right frames, F-key bindings, and disabled encoder behavior.
