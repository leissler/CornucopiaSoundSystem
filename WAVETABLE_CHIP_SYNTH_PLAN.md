# Wavetable Chip Synth Plan — lebendige, modulierte Klänge auf OCS

## Ziel

Wavetable-Instrumente sollen auf dem Amiga (OCS, PAL, 4 Kanäle) lebendig moduliert
klingen — inklusive Klängen, die nach Resonanzfilter und Ringmodulation klingen —
bei einer harten Obergrenze von 20 Rasterzeilen für den gesamten Player-Tick. macOS spielt exakt dasselbe
(bit- und tick-genau quantisiert), damit das Komponieren im Tracker verlässlich ist.

## Kernidee: Timbre-Bank + 50-Hz-Makro

Einzelzyklus-Wellenformen sind periodisch. Jeder LTI-Filter (auch mit Resonanz)
und jede Ringmodulation mit ganzzahligem Frequenzverhältnis, angewandt auf einen
Zyklus, ergibt wieder einen gültigen Einzelzyklus. Deshalb:

1. **Host-Bake**: Aus der Basis-Wellenform wird eine Bank aus N Frames erzeugt
   (Filter-Sweep-Stufen, Ringmod-Tiefenstufen, Duty-Stufen). DFT-basiert, exakt.
2. **Makro-Compiler**: Das parametrische Synth-Programm (LFOs, Envelopes, Sweeps)
   wird zu einem 50-Hz-Tick-Makro kompiliert: pro Tick `(frameIndex,
   periodScale 8.8, volumeScale 0..64)`, mit Loop-Punkt.
3. **Amiga-Runtime**: Pro Tick und Kanal nur: Makro-Eintrag lesen, `AUDxLC`
   (Frame-Pointer, wird von Paula beim Loop-Wrap klickfrei übernommen),
   `AUDxPER = kanalPeriode * periodScale >> 8`, `AUDxVOL = kanalVol * volScale >> 6`.
   ≈ 35 Instruktionen/Kanal inkl. 2× `mulu` ≈ 0.7 Rasterzeilen; 4 Kanäle ≈ 3 Zeilen.

Slides/Portamento/Arpeggio (ChannelPeriod) und Cxx/Axy (ChannelVolume) bleiben
funktional: das Makro skaliert die von den Effekten gepflegten Basiswerte.

## Modell (PaulincheCore/Instrument.swift)

- `WavetableTimbre` (neu, am Instrument): Frame-Bank-Generatoren
  - `filter`: isEnabled, type (lowpass/bandpass/highpass), cutoffStart/End (0..1,
    exponentiell auf Harmonische gemappt), resonance (0..1 → Q 0.5..10)
  - `ringMod`: isEnabled, harmonic (2..12), depth (0..1), sweepsAcrossBank
    (Tiefe steigt über die Bank 0→depth)
- `WavetableSynthProgram.timbreSweep` (neu): Envelope-Fahrt durch die Bank —
  startPosition/endPosition (0..1), duration (s), hält am Ende. Der bestehende
  Frame-Scan-LFO addiert obendrauf (Wobble).
- `WavetablePlaybackStyle` (neu am Instrument): `.chip` (50-Hz-quantisiert,
  OCS-identisch; Default für neue Instrumente) / `.smooth` (bisheriger Pfad;
  Decoding-Fallback für alte Projekte).
- `frameCount`-Limit 16 → 32 (Filterbank-Auflösung), `frameSize` bleibt 16..256,
  gerade Werte (Paula zählt Words).

## Frame-Generierung (WavetableEditor)

- Neue zentrale Pipeline `regeneratedFrames(for:)`: Basis-Frames (waveform/duty;
  bei `.custom` Frame 0 der bestehenden Daten als Basis) → RingMod → Filter.
- Filter additiv über naive DFT (N ≤ 256, K ≤ 32 — trivial schnell): Harmonische
  mit 2-Pol-Resonanz-Magnitude gewichten, IDFT, Bank global normalisieren
  (relative Lautstärke des Sweeps bleibt erhalten).
- Ringmod: `out = (1-d)·base + d·(base · sin(2π·h·phase))`, d ggf. über Bank.

## Makro-Compiler (PaulincheCore/WavetableMacroCompiler.swift)

- `WavetableTickMacro { entries: [(frameIndex, periodScale, volumeScale)], loopStart }`
- Quellen: timbreSweep + frameScan-LFO (+ PWM-LFO auf Duty-Bank bei Pulse) →
  frameIndex; Vibrato-LFO + Pitch-Env → periodScale = 2^(−st/12) als 8.8;
  Amp-Env × Tremolo → volumeScale 0..64.
- Länge: One-Shot-Teil = max(Env-Zeiten, Sweep-Dauer) in Ticks; Loop-Teil = eine
  Periode des langsamsten LFO (≤ 64 Ticks); gesamt ≤ 192 Einträge (6 B/Eintrag
  auf dem Amiga → ≤ ~1.2 KB/Instrument).
- Kleiner prozessweiter Cache (Instrument-Vergleich via Equatable), damit der
  Realtime-Renderer nicht pro Sample kompiliert.

## Amiga-Player (OCSTestProjectExporter)

- Song-Daten: pro Wavetable-Instrument `Paulinche_WaveMacro_<i>`:
  `dc.w count, loopStart, frameLenWords` + Einträge `dc.w frameByteOffset,
  periodScale, volumeScale`.
- Row-Event-Payload wächst 24 → 28 Bytes: `dc.l macroPtr` (0 = Sample-Instrument).
  Skip-Offsets im Player entsprechend (23→27, 16→20).
- Wavetable-Trigger-Payload zeigt auf Frame 0 mit `len = loop = frameLenWords`
  (die Bank ist inhärent loopend); der bestehende Trigger-/RefreshLoops-Pfad
  bleibt unverändert gültig.
- Neuer Kanal-State: `MacroCache/MacroPtr/MacroBase` (je 4 Longs), `MacroPos`
  (4 Words). Instrument-Spalte setzt Cache; Note-Trigger aktiviert
  (`Ptr = Cache, Base = SampleStart, Pos = -1`).
- Neue Routine `Paulinche_ApplyWaveMacros`, am Ende jedes Ticks (nach Row bzw.
  Tick-Effekten): pro Kanal mit Makro Pos advancen (Wrap auf loopStart), Eintrag
  anwenden. Läuft auch auf dem Trigger-Tick (Eintrag 0 → Pitch-Env-Start sitzt
  sofort). Kein DMA-Stop nötig — Pointer-Swap beim Wrap ist der Witz der Technik.
- Trace/Verifikation: Wavetable-Fixture-Song, `make trace` mit der festen
  Obergrenze `TRACE_MAX_RASTER=20`. Werte über 20 werden abgewiesen; die dichte
  Vierkanal-Retrigger-Fixture liegt aktuell bei 15 Rasterzeilen.

## macOS-Parität (WavetableSynthRuntime)

- `.chip`: Makro-Pfad — Tick = floor(t·50), Frame nearest ohne Interpolation,
  Werte auf 8 Bit quantisiert (round(v·127)/127), stufige Period/Volume-Wechsel.
  Noise-Waveform und Noise-Burst bleiben live (TargetLab meldet sie weiter als
  bake-pflichtig für OCS).
- `.smooth`: unverändert der bisherige kontinuierliche Pfad.

## TargetLab

- `.chip`-Instrumente: Modulation → `quantizedLiveMacro`, statisch → `liveMacro`;
  `hostBakedOnly`/`bakeRecommended` für Pitch-Env & FrameScan+linear entfallen.
- `.smooth`-Instrumente mit Modulation → `bakeRecommended` („auf Chip-Style
  umschalten für OCS").
- Noise/Noise-Burst → weiterhin `bakeRecommended`.

## UI (ContentView + PaulincheAppModel)

- Neue `WavetableModulationPanel`s: „Filter Bank" (Typ, Cutoff Start/End,
  Resonanz), „Ring Mod" (Harmonic, Depth, Sweep), „Timbre Sweep" (Start, Ende,
  Dauer) — mit Init/Randomize wie die bestehenden Blöcke.
- Playback-Style-Picker („Chip (OCS)" / „Smooth") bei den Basis-Controls.
- `WavetableModulationBlock` + Model-Update-Methoden erweitern; Regeneration
  läuft über die neue Pipeline (behebt nebenbei: Custom-Waveform wurde bisher
  bei Frame-Regeneration genullt).
- Neue Presets: Resonant Sweep, Acid Squelch, Ring Bell, Metal Drone.
- HelpContent-Abschnitt zu Chip-Synthese.

## Tests

- WavetableEditorTests: Generator-Pipeline (Filterbank senkt Energie monoton bei
  Sweep-down, Resonanzüberhöhung, Ringmod-Periodizität, Custom-Basis erhalten).
- Neu WavetableMacroCompilerTests: deterministische Einträge, Loop-Punkte,
  Clamps, statischer Fall = 1 Eintrag.
- OCSTestProjectExporterTests: Makro-Emission, 28-Byte-Payload, Frame-0-Loop.
- RealtimeSongRendererTests/OfflineRendererTests: Chip-Pfad quantisiert.
- End-to-end: `swift test`, Fixture-Export, `make trace` (Rasterbudget messen),
  MOD-Batch-Import-Regression unberührt (Sample-Pfad unverändert bis auf
  Payload-Größe).
