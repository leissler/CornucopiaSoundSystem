# Instrument Editor — Professionalisierung

Status: Entwurf · Vorgehen: peau à peau (kleine, abgeschlossene Schritte)

## Ziele

1. **Eine generische Waveform-Komponente** für Sample *und* Wavetable — keine zwei
   übereinandergestapelten Wellenform-Views mehr.
2. **Direkte Werteingabe an den Baken** per Doppelklick (Trim, Start-Offset, Loop),
   statt redundanter, nur-lesender Metrik-Zeilen.
3. **Logische, konsistente Gruppierung** der Bedienelemente in Karten mit
   Farbkopplung zwischen Bake und zugehörigem Control.
4. **HIG-Grundgerüst** (`DESIGN.md` + Design-Token-Datei), das wir während des
   Refactorings füllen.

---

## Ausgangslage (Ist-Zustand)

Alles in `Sources/PaulincheApp/ContentView.swift` (~2740 Zeilen) plus
`SampleWaveformView.swift`.

- `InstrumentEditorView` (1203) — Rahmen: Name, Kind-Label, Play/Loop-Buttons,
  **read-only `SampleWaveformView` (76 pt, mit Playhead)**, dann Sub-Editor.
- `SampleInstrumentEditorView` (1980) — enthält **`EditableSampleWaveformView`
  (118 pt)**, die intern `SampleWaveformView` einbettet und Drag-Handles auflegt.
- `WavetableSynthEditorView` (1314) — nutzt `WavetableFrameStripView` (96 pt);
  die obere Vorschau zeigt zusätzlich `wavetable.frames` als eine Wellenform.
- `InstrumentEditorMetric` (2382) — read-only Grid; im Sample-Fall:
  Type / Frames / Sample Rate / Base / Start / Loop.
- `WaveformHandleKind` (2330) — kapselt heute schon Farbe/Breite/Icon der Baken:
  Trim = orange, Start-Offset = grün, Loop = blau.

### Zwei belegte Dopplungen

**A — Doppelte Wellenform.** `EditableSampleWaveformView` baut bereits auf
`SampleWaveformView` auf; die obere Vorschau steuert nur den Playhead bei.

**B — Metrik-Grid wiederholt editierbare Werte.** 4 von 6 Zeilen sind redundant:

| Metrik unten | bereits editierbar als |
|---|---|
| `Base 100%` | Level-Slider |
| `Start 0` | Start-Stepper / grüne Bake |
| `Loop Off` | Loop-Toggle / blaue Baken |
| `Frames 33199` | „33199 frames"-Label |
| `Sample Rate 44100 Hz` | — (echt) |
| `Type Sample` | — (trivial) |

---

## Zielarchitektur

### 1. Generische `InstrumentWaveformView`

Neue Datei `Sources/PaulincheApp/InstrumentWaveformView.swift`. Ersetzt die heutige
`EditableSampleWaveformView` und die separate obere Vorschau.

```
InstrumentWaveformView(
    frames: [Float],
    playheadProgress: Double?,        // nil = kein Playhead
    beacons: BeaconConfig?            // nil = reine Vorschau (Wavetable)
)
```

- `beacons == nil` → reine Vorschau (Wavetable-Editor; nur Rendering + Playhead).
- `beacons != nil` → Sample-Editor: Trim-Shade, Drag-Handles, Doppelklick-Eingabe.
- `SampleWaveformView` (das Canvas-Rendering) bleibt als interner Renderer erhalten
  und wird von `InstrumentWaveformView` umschlossen — kein Rendering-Code dupliziert.

`BeaconConfig` bündelt die heute einzeln durchgereichten Bindings:

```
struct BeaconConfig {
    @Binding trimStartFrame / trimEndFrame
    @Binding startOffsetFrame
    @Binding loopStartFrame / loopEndFrame / loopEnabled
    let frameCount: Int
    let snapLoopDragToZeroCrossings: Bool
    let changedStartOffset: () -> Void
    let changedLoop: () -> Void
    let changedTrim: () -> Void          // neu, für Doppelklick-Trim-Eingabe
}
```

### 2. Geteiltes Baken-Modell

`WaveformHandleKind` (Farbe/Icon/Breite) wandert aus `ContentView.swift` in die neue
Datei und wird zum **einzigen** semantischen Farbursprung. Sowohl die Wellenform-Baken
als auch die Kontrollkarten (Schritt »Gruppierung«) beziehen ihre Akzentfarbe daraus:

- `.trim` → orange · `.startOffset` → grün · `.loop` → blau

### 3. Doppelklick-auf-Bake → präzise Werteingabe

Interaktion: Doppelklick auf eine Bake öffnet einen kleinen **Popover** mit einem
fokussierten, monospaced `TextField` (+ Stepper) für den exakten Frame-Wert. Enter/Tab
commitet über denselben `changed*`-Callback wie das Draggen.

- Trim-Start/-Ende → Frame-Index
- Start-Offset → Frame-Index
- Loop-Start/-Ende → Frame-Index

Damit ist die präzise Eingabe **am Objekt** möglich — und die nur-lesenden
Metrik-Zeilen (Start, Loop, Frames) werden überflüssig. Umsetzung als
`BeaconValuePopover` (eigene kleine View), getriggert über
`.onTapGesture(count: 2)` auf dem jeweiligen Handle, Position via `@State`-Anchor.

### 4. Metrik-Grid auf echte Fakten kürzen

`InstrumentEditorMetric` bleibt, aber das Grid zeigt nur noch nicht anderweitig
editierbare Fakten:

- Sample: **Type**, **Sample Rate**, **Channels** (aus `metadata.channelCount`).
- Wavetable: **Type**, **Frame Size** (Frames/Base sind editierbar → raus).

---

## Gruppierung & Typografie (Sample-Editor)

Heutige Reihenfolge mischt geboxte (Level, Variance) und ungeboxte
(Tuning/Start/Fine in einer HStack) Gruppen. Ziel: einheitliche Karten via neuer
`EditorSection`-Komponente (faktorisiert das wiederholte
`.padding(10).background(rounded 6)`).

Neue Anordnung:

1. **Waveform** (unifiziert, mit Baken + Playhead) + Transport (Play/Loop) darüber.
2. **Trim & Loop** — `EditorSection`, orange/blau akzentuiert (Apply Trim, Loop-Toggle,
   Clear Loop). Direkt unter der Wellenform, da auf die Baken wirkend.
3. **Tuning** — `EditorSection`, grün akzentuiert (Tuning Key, Auto, Fine, Start-Offset).
4. **Level** — bestehende Box, auf `EditorSection` umgestellt.
5. **Variance** — bestehende Box, auf `EditorSection` umgestellt.
6. **Info** — gekürztes Metrik-Grid (Type, Sample Rate, Channels).

Typografie-Regeln (→ DESIGN.md):

- Werte: `.system(.body/.caption, design: .monospaced)`.
- Sektionstitel: `.caption.weight(.semibold).foregroundStyle(.secondary)`.
- Akzentstreifen/Label pro Karte in der Baken-Farbe der Sektion.

---

## HIG-Grundgerüst

Zwei Artefakte, peau à peau gefüllt:

- **`DESIGN.md`** — Spacing-Skala, Sektion/Karten-Pattern, Farbtokens
  (trim/startOffset/loop + Bedeutung), Typografie, Control-Sizing, Akzent-Regeln.
- **`Sources/PaulincheApp/EditorDesign.swift`** — Code-Tokens:
  `EditorSection` (Container-View), `EditorMetric`, Spacing-Konstanten,
  Re-Export der Baken-Farben. Single source of truth für die Werte in DESIGN.md.

---

## Phasen (jede Phase baut & läuft eigenständig)

**Phase 0 — Gerüst.** `EditorDesign.swift` (EditorSection, Tokens) + `DESIGN.md`
anlegen. Level- und Variance-Box auf `EditorSection` umstellen (rein optisch
neutral). Build grün.

**Phase 1 — Waveform-Unifikation.** `InstrumentWaveformView.swift` mit `BeaconConfig`
und geteiltem `WaveformHandleKind`. Sample-Editor nutzt sie mit Baken **und**
Playhead; obere `SampleWaveformView` aus `InstrumentEditorView` entfernen.
Wavetable-Editor: obere Vorschau durch `InstrumentWaveformView(beacons: nil)`
ersetzen (Frame-Strip bleibt vorerst). Verhalten sonst identisch.

**Phase 2 — Doppelklick-Eingabe.** `BeaconValuePopover` + Doppelklick auf alle Baken.
Danach Metrik-Grid auf echte Fakten kürzen (Start/Loop/Frames raus).

**Phase 3 — Gruppierung.** Tuning/Start/Fine in `EditorSection` „Tuning"
zusammenfassen; Trim/Loop-Zeile in `EditorSection` „Trim & Loop". Farbkopplung
Bake↔Karte. Reihenfolge wie oben.

**Phase 4 — Feinschliff & Wavetable-Konsistenz.** Wavetable-Editor optisch an die
Karten-Sprache angleichen; DESIGN.md final durchziehen.

---

## Betroffene Dateien

- **neu** `Sources/PaulincheApp/InstrumentWaveformView.swift`
- **neu** `Sources/PaulincheApp/EditorDesign.swift`
- **neu** `DESIGN.md`
- `Sources/PaulincheApp/ContentView.swift` — `InstrumentEditorView`,
  `SampleInstrumentEditorView`, `WavetableSynthEditorView`, `InstrumentEditorMetric`,
  `InstrumentLevelSection`, `InstrumentVarianceSection`; `EditableSampleWaveformView`
  und `WaveformHandleKind` ziehen in neue Dateien um.
- `Sources/PaulincheApp/SampleWaveformView.swift` — bleibt interner Renderer.

## Offene Punkte / Risiken

- **Doppelklick vs. Drag-Gesture-Konflikt:** `count: 2`-Tap muss sauber neben der
  `DragGesture(minimumDistance: 0)` koexistieren (ggf. `simultaneousGesture` /
  Mindest-Drag-Distanz für Handles anheben).
- **Popover-Positionierung** bei sehr schmalen Baken am Rand der Wellenform.
- **Wavetable-Frame-Strip:** bleibt vorerst zusätzlich bestehen; klären, ob er später
  in `InstrumentWaveformView` als Multi-Frame-Modus aufgeht (out of scope Phase 1–3).
- Keine Hardcoded-Strings: neue UI-Texte über das bestehende Lokalisierungs-Muster
  (prüfen, ob das Projekt Shark/`R.L` nutzt — aktuell stehen Strings inline im
  Editor; Stil der Umgebung übernehmen).
