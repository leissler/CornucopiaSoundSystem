# Smooth-Playbackstyle entfernen — Implementierungsplan

> **Status: umgesetzt am 2026-07-20, alle Phasen.** Kompletter Testlauf grün.
> Nachtrag: Der zunächst in den Chip-Pfad übernommene **Noise Burst** wurde
> noch am selben Tag komplett entfernt (Bench-Urteil: klingt gut, ist aber
> ein trojanisches Pferd — der OCS-Export ließ ihn stumm fallen). OCS-echter
> Ersatz: Noise-Burst-Prelude, erster Schnitt des Hybrid-Instruments
> (`BACKLOG.md`). Bench-Abnahme heute Abend:
> Frame-Sweep-/PWM-Instrumente auf Knackser-Freiheit (Loop-Wrap-Latch),
> Noise-Percussion, und die kritischen Fälle aus `SMOOTH_AB_BENCH.md` auf Chip.

Entscheidung 2026-07-20: Paulinche ist ein OCS-Tracker und bleibt einer. Der
Smooth-Pfad kostet doppelte Implementierungs- und Paritätsfläche für jedes
künftige Feature (Tempo-Sync, Living Filter, Hybrid-Instrument), und der
Zensus (`SMOOTH_AB_BENCH.md`) zeigt: das Produktivmaterial ist bereits
vollständig Chip — Smooth lebt nur noch in Legacy-Fixtures über den
Decode-Fallback.

Die gehörten Chip-Nachteile verteilen sich auf zwei Klassen:
- **Knackser**: größtenteils ein Host-Emulationsfehler (Phase 0, siehe
  unten), kein OCS-Verhalten.
- **Stufen**: authentisches 50-Hz-Tick-Raster; wird musikalisch durch den
  geplanten Tempo-Sync (Beat-Perioden = lange, ganzzahlige Tick-Zyklen)
  entschärft, nicht durch Smooth.

## Phase 0 — Chip-Knackser-Fix: Frame-Swap am Loop-Wrap latchen

**Vor der Migration**, damit Chip beim Umstellen der Legacy-Instrumente
bereits sauber klingt.

Befund: `WavetableSynthRuntime.renderChip` liest pro Sample
`macro.entry(atTick:)` und wechselt den Bank-Frame sofort an der
Tick-Grenze — mitten im Wellenzyklus, an beliebiger Phase. Die echte Paula
latcht den neuen `AUDxLC`-Pointer erst am Loop-Wrap (klickfrei, so auch im
Player-Asm dokumentiert und implementiert). Der Host knackst also an
Stellen, an denen die Hardware still ist; der Kommentar „What macOS plays
here is what Paula plays" ist an dieser Stelle falsch.

Fix: Frame-Index im Render-State halten (`activeChipFrameIndex`) und nur
beim Phasen-Wrap (`phase` springt unter den alten Wert) auf den Frame des
aktuellen Tick-Entries nachziehen. Period/Volume steppen weiterhin sofort
an der Tick-Grenze — das ist authentisch (`AUDxPER`/`AUDxVOL` schreiben
durch).

Betroffen: `WavetableSynthRenderState` (+1 Feld) und dessen Spiegelungen
(`AuditionVoice.wavetableRenderState`/`apply`, Offline-Renderer-State),
`renderChip`/`chipFrameValue`. Abnahme: Realtime/Offline-Identitätstest
bleibt grün; Bench-Hörtest Frame-Sweep/PWM-Instrumente (Knackser weg,
Klang sonst unverändert); OCS-Trace-Fixtures unverändert (der Player war
schon korrekt).

## Phase 1 — Migration auf Chip

- Decode-Fallback in `Instrument.swift` (`?? .smooth`, Zeile ~706) kippt
  auf `.chip`.
- Explizit gespeichertes `.smooth` wird beim Decode einweg auf `.chip`
  normalisiert (Enum-Case bleibt vorerst für die Dekodierbarkeit alter
  Dateien erhalten).
- Kurzer Release-Hinweis/Statuszeile beim ersten Laden eines migrierten
  Songs ist optional — die Bench entscheidet, ob der Klangunterschied
  einen Hinweis rechtfertigt.

## Phase 2 — Smooth-Pfad entfernen

- `WavetableSynthRuntime`: der gesamte Per-Sample-Zweig (analytische
  PWM-Rampe, Per-Sample-LFOs, Smooth-Envelope-Zeitbasis); `renderChip`
  wird der einzige Renderpfad. Noise bleibt — Chip-Noise existiert und
  klingt (siehe Showcase-Percussion), die Smooth-Noise-Sonderrolle
  entfällt.
- `WavetablePlaybackStyle`: Property + UI-Toggle im Synth-Editor +
  Chip-Rasterungs-Warnhinweis entfernen; Encoder auf `playbackStyle`
  entfällt aus dem Encode (Decode toleriert den Key weiterhin).
- `WavetableVoiceEnvelopeProjection`: Chip-Zweig wird der einzige.
- `TargetLab`: `bakeRecommended`-Sonderfall für Smooth und die
  Smooth+Noise-Sonderbehandlung entfallen; Wavetables sind immer
  `quantizedLiveMacro`.
- Hilfe (`HelpContent.swift`): Chip-vs-Smooth-Abschnitt streichen bzw. zu
  einer reinen Chip-Beschreibung umformulieren.

## Phase 3 — Tests und Fixtures

- Chip/Smooth-Paritätstests entfallen; Realtime/Offline-Identität bleibt.
- Legacy-Fixtures (`Testing.paulinche`, `wavetable-synth-demo.paulinche`,
  `FactorialRumors.paulinche`) laufen nach der Migration als Chip; Tests,
  die Smooth-Klang referenzieren, auf Chip-Erwartungen umstellen.
- `SMOOTH_AB_BENCH.md` nach der finalen Bench-Abnahme löschen.

## Reihenfolge & Wechselwirkungen

1. Phase 0 (Knackser-Fix) — unabhängig, sofort hörbarer Gewinn.
2. Bench-Kurzcheck: die kritischen Fälle aus `SMOOTH_AB_BENCH.md` nur noch
   auf Chip gegenhören (v. a. Noise und schnelles Vibrato).
3. Phasen 1-3 als ein Wurf.
4. Danach Tempo-Sync (`BACKLOG.md` → Wavetable-Synthese) — nur noch in
   Chip-Semantik zu bauen, exakt ganzzahlige Tick-Perioden.
