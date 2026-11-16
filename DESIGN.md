# Paulinche — Design / HIG

Lebendiges Dokument. Die Code-Quelle der Wahrheit ist
`Sources/PaulincheApp/EditorDesign.swift` (`enum Design`). Dieses Dokument erklärt
die Regeln dahinter und hält den Konsolidierungsstand fest. Neue UI greift auf die
Tokens zu, statt Werte inline neu zu erfinden.

Status: peau à peau. Editor-Sektionen sind migriert; der restliche Bestand wird
schrittweise nachgezogen (siehe »Migrationsstand«).

---

## Grundprinzipien

- **Farbe trägt Bedeutung.** Die Editor-Baken und die Bedienelemente, die denselben
  Wert steuern, teilen sich eine Farbe: **grün = Region (Start/End)**, **blau = Loop**,
  **orange = Trim-Aktion** (der destruktive Schnitt auf die Region — nur der Button,
  es gibt keine eigenen Trim-Baken mehr). Eine Bake und ihre Kontrollkarte sind
  farblich gekoppelt.
- **Werte sind monospaced.** Alles Numerische rendert in `design: .monospaced` für
  Spaltenausrichtung. Fließtext bleibt proportional.
- **Eine Karten-Sprache.** Gruppierte Controls leben in `EditorCard` — gleicher
  Titelstil, gleiches Padding, gleicher Radius, optional Power-Toggle + ⋯-Menü für
  Init/Randomize. Mehrere Karten zu einem Signalfluss-Abschnitt (z. B. „Source",
  „Timbre") stehen unter einer nackten `EditorGroup`-Überschrift. Kein Mix aus
  geboxt/ungeboxt mehr, keine zweite Karten-Sprache neben `EditorCard`.
- **Skalen statt Magie.** Spacing, Radius und Typo kommen aus benannten Tokens, nicht
  aus gestreuten Literalen.

---

## Tokens

### Oszilloskop (`Design.Oscilloscope`)

`defaultPersistenceSeconds` setzt die Nachleuchtdauer auf 150 ms. Das kurze
Nachleuchten soll auch dichte Vierkanal-Mischungen lesbar halten. Ein explizit
gespeicherter Wert in den Metering-Einstellungen bleibt erhalten.

### Spacing (`Design.Spacing`) — 4er-Skala

| Token | pt | Verwendung |
|---|---|---|
| `xs` | 4 | enge, verwandte Elemente |
| `sm` | 8 | Standard-Abstand in Gruppen |
| `md` | 12 | Sektions-Padding, Sektionsabstände |
| `lg` | 16 | größere Blöcke |
| `xl` | 20 | Seiten-/Panel-Ränder |
| `xxl` | 24 | Hero/Modal-Ränder |
| `focusInset` | 6 | Abstand Pane-Content ↔ Tastatur-Fokus-Ring |

Ablöse-Ziel: die heutigen `6/10/18/22`-Literale auf die nächste Stufe runden.

Fokus-Panes nutzen den Modifier `focusPaneRing(_:)` (in `FocusedPaneOverlay.swift`):
er rückt den Content um `focusInset` ein und legt den Akzent-Ring darum.

### Radius (`Design.Radius`)

| Token | pt | Verwendung |
|---|---|---|
| `tile` | 4 | kleine Kacheln, Frame-Strip, Sketch-Hintergründe |
| `section` | 6 | Wellenform-Ecken, Inline-Boxen |
| `panel` | 8 | `EditorCard`, größere Panels, Assistenten |
| `sheet` | 14 | Modale/Sheets (About) |

(Der Sonderfall `28` für das App-Icon in About bleibt lokal.)

### Akzente (`Design.Accent`) — semantische Baken

| Token | Farbe | Bedeutung |
|---|---|---|
| `trim` | System-Orange | Trim-Aktion (Apply Trim) |
| `startOffset` | `rgb(0.33, 0.85, 0.42)` | Aktive Region (Start- und End-Bake) |
| `loop` | `rgb(0.18, 0.68, 1.0)` | Loop-Grenzen (= Waveform-Blau) |

### Pattern-Overlays

| Token | Bedeutung |
|---|---|
| `Design.PatternGhostFlag` | Kanalbelegung und Sample-Tails im Pattern; Türkis = endliches Sample, Blau = geloopte/weiterlaufende Stimme, Orange = Cut durch spätere Note |
| `Design.PatternWaveformLane` | Host-seitig berechnete Kanal- und Summen-Lanes; Kanal = Violett, Summe = Grün, Bucket-Alpha steigt mit Amplitude. View > Pattern Overlays schaltet zwischen Energy-Balken und signed Waveform-Min/Max |

Die aktuelle Pattern-Zeile bleibt als Positionsanker sichtbar: im Stillstand
zurückhaltend in der Selektionsfarbe, während der Wiedergabe stärker in Grün.
App und Hardware verwenden damit dieselbe Cursor-/Playhead-Position, ohne einen
gestoppten Transport als laufend darzustellen.

Event-Selektionen sind immer ein zusammenhängendes Rechteck aus vollständigen
Kanalzellen. Mausziehen sowie Shift-Cursortasten verändern dessen Zeilen- und
Kanalgrenzen; versetzte, L-förmige oder spaltenweise Teilselektionen gibt es
bewusst nicht. Kopieren, Ausschneiden, Löschen und Transponieren arbeiten auf
demselben Rechteck. Beim Einfügen bleiben Breite und Höhe erhalten, während die
Quellkanalnummern auf den aktuellen Zielkanal normalisiert werden.

### Transport

`SHIFT+REC` auf CompleteControl ist der Live-Recording-Count-in: Record wird
armiert, anschließend erklingt ein Takt mit vier Viertelschlägen im Songtempo.
Count-in und Song laufen auf derselben Sample-Clock im
`RealtimePlaybackEngine`; der Song beginnt exakt auf dem Sample nach dem letzten
Count-in-Beat, auch innerhalb eines Ausgabepuffers. Während des Count-ins sind
gespielte MIDI-Noten hörbar, werden aber noch nicht ins Pattern geschrieben.
`STOP` bricht den Count-in ab und lässt Record armiert.
Record-Arming verändert weder Loop-Modus noch Playback-Range. Der LOOP-Button
bleibt die einzige Zustandsquelle und schaltet unabhängig durch Off, Pattern und
Arrangement. Ein Wechsel während der Wiedergabe erreicht den Renderer im nächsten
Audio-Block; bereits die folgende Pattern-Grenze verwendet den neuen Modus, ohne
den Transport neu zu starten.

### Typografie (`Design.Typography`)

| Token | Stil | Verwendung |
|---|---|---|
| `sectionTitle` | `caption` / semibold / secondary | Titel jeder `EditorCard` |
| `value` | `body` monospaced | Werte in Formularzeilen |
| `valueCompact` | `caption` monospaced | Werte in dichten Zeilen |

Größere Display-Werte (Position/BPM) bleiben vorerst bei `.system(size: 18,
.monospaced)` — Kandidat für ein späteres `displayValue`-Token.

---

## Komponenten

- **`EditorCard`** — titelige, geboxte Gruppe (Radius `panel`). Optionaler `accent`
  tönt den Titel in der Baken-Farbe der Sektion. Optionaler `isOn`-Binding rendert
  einen Power-Toggle im Header (Modulationsblöcke: „an/aus", nicht „Option"); ein
  optionales ⋯-Menü nimmt `onInitialize`/`onRandomize` auf, statt sie als
  Dauer-Icons zu zeigen. `unavailableReason` zeigt eine Fußnote statt den Inhalt
  stumm auszugrauen (z. B. „Needs at least 2 frames"). Löst das wiederholte
  `VStack + .padding + .background(rounded)`-Muster ab — auch dort, wo früher ein
  zweiter, konkurrierender Karten-Stil stand.
- **`EditorGroup`** — nackte, großgeschriebene Caption-Überschrift ohne Box; die
  zweite Hierarchie-Ebene über mehreren `EditorCard`s eines Signalfluss-Abschnitts
  (z. B. „Source" → „Timbre" → „Modulation" → „Envelopes" → „Performance" im
  Wavetable-Editor).
- **`ParameterRow`** — Label + editierbares Wertfeld über einem Full-Width-Slider;
  Titel ist doppelklickbar und setzt auf `defaultValue` zurück. `ParameterRow.percent`
  für 0…1-Werte, die als 0…100 % editiert werden. `IntegerParameterRow` für reine
  Ganzzahl-Parameter ohne Slider (Stepper statt Schleifregler). `ParameterControlRow`
  für nicht-skalare Inhalte (Picker, Button-Reihen) mit derselben Label-Typografie.
- **`MIDIInputBadge` / `MIDIInputCaptureButton`** — das Tastatur-Badge markiert
  MIDI-Fokus oder einen aktiven Capture. Der Button ist ein Momentary-Control:
  halten startet die exklusive Aufnahme eines oder mehrerer MIDI-Events, Loslassen
  beendet sie. Prompt und Ergebnis werden aus demselben Capture-State als kleines
  App-Overlay und auf den angeschlossenen Hardware-Displays projiziert.
- **Envelope-/Filter-/LFO-Sketches** (`EnvelopeSketchView`, `FilterResponseSketchView`,
  `LFOShapePicker`) — kleine, rein darstellende `Canvas`-Zeichnungen über den
  zugehörigen Reglern; kein eigener Interaktionszustand, nur Ableitung aus den
  aktuellen Parameterwerten.
- **Pattern-Overlays** — `PatternGridMetrics` reserviert vor jeder Note eine
  schmale Waveform-Lane und hinter der Row-Zahl eine Summen-Lane. Die aktuelle
  Row-Markierung rahmt nur die Row-Zahl, damit die Summen-Lane als kontinuierliche
  Analysefläche lesbar bleibt.

Geplant (Phasen 1–3):
- **`InstrumentWaveformView`** — eine Wellenform-Komponente für Sample *und*
  Wavetable; optionaler Playhead, optionale Edit-Baken. Ersetzt die heutige Dopplung
  aus read-only-Vorschau + separater editierbarer Wellenform.
- **`BeaconValuePopover`** — präzise Frame-Eingabe per Doppelklick auf eine Bake.

---

## Bekannte Inkonsistenzen (Konsolidierungs-Backlog)

Aus dem App-weiten Audit; wird peau à peau abgebaut.

1. **Waveform-Blau doppelt definiert** — `SampleWaveformView` (statisch) und inline in
   `WaveformHandleKind`. → auf `Design.Accent.loop` / ein `Design.Waveform`-Token
   zusammenführen.
2. **Orange-Familie fragmentiert** — fünf Orange-Töne im Slice-Editor ohne Hierarchie.
   → 3 Rollen-Tokens (primary/darker/light) definieren.
3. **Opacity-Werte gestreut** — ~30 Einzelwerte ohne Semantik. → Opacity-Skala
   (subtle/secondary/disabled/hover/active/strong) einführen.
4. **Sektionstitel dreifach** — `.headline` / `.title2` / `.system(size: 22)` für
   ähnliche Kontexte. → klare Rollen, `Design.Typography` nutzen.
5. **Radius gemischt** — 4/5/6/8/14/28. → auf `Design.Radius`-Skala bringen.
6. **Dark-Mode-Opacity-Mathe inline** — `colorScheme == .dark ? a : b` an mehreren
   Stellen. → Helfer zentralisieren.

Erledigt: **Karten-Hintergründe uneinheitlich** — `controlBackgroundColor.opacity(0.65)`
(`WavetableModulationPanel`) vs. `secondary.opacity(0.08)` (`EditorSection`) sind mit
`EditorCard` (`secondary.opacity(0.06)`, Radius `panel`) auf eine Regel zusammengeführt;
`EditorSection` ist entfernt. `textBackgroundColor` bleibt bewusst getrennt — das ist die
Canvas-Fläche von Pattern-Grid und Wellenformen, keine Karten-Box.

---

## Migrationsstand

| Bereich | Stand |
|---|---|
| `EditorCard`/`EditorGroup`-Container (löst `EditorSection` ab) | ✅ angelegt |
| Instrument Editor (Sample + Wavetable) auf `EditorCard`/`ParameterRow` | ✅ migriert |
| Wavetable-Editor nach Signalfluss gruppiert (Source/Timbre/Modulation/Envelopes/Performance) | ✅ |
| Envelope-/Filter-/LFO-Sketches (`EnvelopeSketchView`, `FilterResponseSketchView`, `LFOShapePicker`) | ✅ |
| Mix-Popover (`MixInstrumentPopover`) auf `EditorCard`/`ParameterRow` | ✅ migriert |
| Song Settings auf `EditorCard`/`ParameterControlRow` | ✅ migriert |
| Sample-Import-Assistent: Radii/Spacing tokenisiert | ✅ |
| Inspector entdupliziert (Row/Channel/Field/Tempo/Speed lebten schon in der Transport-Bar) | ✅ |
| Tokens (`Design.*`) | ✅ Spacing/Radius/Accent/Typography |
| Waveform-Unifikation (`InstrumentWaveformView`) | ✅ Phase 1 |
| Rechtsklick-Werteingabe + Metrik-Kürzung | ✅ Phase 2 |
| Region/Tuning-Karten + Farbkopplung (Sample) | ✅ Phase 3 |
| Wavetable: Oscillator/Table-Karten + Metrik-Kürzung | ✅ Phase 4 |
| Waveform-Blau zentralisiert (`Design.Waveform`) | ✅ Phase 4 |
| Slice-Editor: Radii tokenisiert | ✅ |
| Slice-Editor: Scheme-aware Canvas-Palette als eigene Tokens | ✅ |
| Restl. Backlog (Orange-Familie, Opacity-Skala, Sektionstitel, Radius-Reste, Dark-Mode-Opacity) | ⏳ offen |

### Slice-Editor — Sonderfall Canvas-Palette

`WaveformSliceEditorView` zeichnet mit einer eigenen `Design.SliceCanvas`-Palette.
Light Mode behält den hellen Analyse-Canvas mit dunkler Tinte; Dark Mode nutzt
einen dunklen Canvas mit aufgehellten Waveform-, Transienten-, Handle- und
Playhead-Tönen. Die Palette bleibt bewusst getrennt von `Design.Accent` und
`Design.Waveform`, weil der Slice-Editor andere Kontrastrollen hat als die
Instrument-Waveform-Beacons.

Die zentralisierten Rollen sind: Waveform selektiert/stumm, Transienten,
Zero-Crossings, Playhead, Overview-Fenster, Selektionsband und Slice-Handles.
Mechanische Tokens (Corner-Radii) sind bereits angeglichen; Spacing-Feinschliff
(Off-Scale 14/10/9/6/5) optional und niedrigpriorisiert.

Vorhören spielt am Tuning-Key (natürliche Tonhöhe). Präzise Frame-Eingabe per
**Rechtsklick** auf eine Bake (`RightClickCatcher` + `BeaconValuePopover`).
