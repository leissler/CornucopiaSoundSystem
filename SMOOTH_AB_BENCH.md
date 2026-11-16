# Smooth→Chip A/B-Bench-Liste (2026-07-20)

Vorbereitung zur Entscheidung „Smooth-Playbackstyle streichen" (siehe
Diskussion und `BACKLOG.md` → Wavetable-Synthese). Zensus über alle
auffindbaren `.paulinche`-Songs: welche Wavetable-Instrumente laufen effektiv
im Smooth-Pfad (explizit oder über den Legacy-Decode-Fallback, der bei
fehlendem `playbackStyle`-Key `.smooth` einsetzt).

## Befund: die Blast-Radius ist minimal

| Song | Wavetables | davon smooth |
| --- | --- | --- |
| Synth Engine Showcase (iCloud, dein Produktivsong) | 10 | **0** |
| testing-sample-importer (Tests/Data) | 1 | 0 |
| synth-showcase (Tests/Data) | 6 | 0 |
| FactorialRumors (Tests/Data) | 1 | **1** (Legacy) |
| Testing (Tests/Data) | 15 | **15** (Legacy) |
| wavetable-synth-demo (Tests/Data) | 15 | **15** (Legacy) |

**Dein echtes Material ist bereits vollständig Chip.** Alle 31
Smooth-Instrumente sind Legacy-Fixtures ohne gespeicherten
`playbackStyle`-Key (altes Format) plus ein vergessener „New Synth" in
FactorialRumors. Die Factory-Presets erzeugen ohnehin Chip (Init-Default).

## A/B-Shortlist für die Bench

Pro Modulator-Klasse der jeweils schnellste (= härteste) Fall — die 50-Hz-
Tick-Rasterung ist umso hörbarer, je schneller die Modulation. Ticks/Zyklus
in Klammern; unter ~10 wird es kritisch. Song: `Tests/Data/Testing.paulinche`
bzw. `wavetable-synth-demo.paulinche`, im Instrument-Editor jeweils den
Playbackstyle auf Chip stellen und vergleichen.

1. **`01 Pulse Basic` — Vibrato @ 20 Hz** (2,5 Ticks/Zyklus!) — der
   Extremfall; wird im Chip-Raster sicher anders klingen (Alias/Warble statt
   Vibrato). Frage an der Bench: klingt das *falsch* oder authentisch-rauh?
2. **`07 Wide Vibrato` — Vibrato @ 6,8 Hz** (7,4 Ticks/Zyklus) und
   **`06 Vibrato Lead` @ 5,4 Hz** (9,3) — der musikalisch relevante
   Vibrato-Bereich.
3. **`06 Tremolo Pulse` (demo-Song) — Tremolo @ 6 Hz** (8,3 Ticks/Zyklus).
4. **`05 PWM Square` — PWM @ 4 Hz** (12,5 Ticks/Zyklus) — die bekannte
   PWM-Stufigkeit; zugleich Gegenprobe zum Smooth-Pfad-Fix vom 14.07.
   (der ohnehin noch auf seinen Gerätetest wartet — hier miterledigen).
5. **`09 Fast Frame Scan` — Scan @ 5,2 Hz** (9,6 Ticks/Zyklus) — Frame-Scan
   springt ohnehin diskret zwischen Frames; erwartbar unkritisch.
6. **`14 Noise Tick` / `14 Closed Hat` / `13 Noise Snare`** — die
   Noise-Waveform hat im Smooth-Pfad eine Sonderrolle (TargetLab: nur
   bakebar). Prüfen, ob Chip-Noise perkussiv gleichwertig klingt.
7. **`15 Scan PWM Stack` — PWM 3,2 + Vib 5,8 + Scan 0,9 Hz** — der
   Stapel-Fall: kombinierte Modulatoren auf dem Tick-Raster.

Langsame Fälle (PWM 0,8 Hz = 62 Ticks/Zyklus, Scan 0,65 Hz) sind unkritisch
und brauchen kein A/B.

## Entscheidungshilfe

- Fällt nur **Fall 1 (20 Hz)** durch: kein Grund, Smooth zu behalten — 20 Hz
  Vibrato ist jenseits dessen, was Paula je konnte; eher die UI-Obergrenze
  der Vibrato-Rate im Zuge des Tempo-Sync auf einen Paula-realistischen
  Bereich ziehen.
- Fällt **Noise** durch: vor der Streichung einen Chip-tauglichen
  Noise-Ersatz klären (z. B. vorgebackte Noise-Frames).
- Besteht alles: Smooth streichen (Migration `.smooth` → `.chip` einweg,
  Legacy-Decode-Fallback kippen, Per-Sample-Pfad + TargetLab-Sonderfälle +
  Editor-Toggle entfernen) — Plan folgt nach dem Urteil.
