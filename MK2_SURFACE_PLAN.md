# MK2-Surface-UI-Konzept

Status: Entwurf · P0 begonnen (`SurfaceScene` + MK1-Down-Projection) · Vorgehen:
peau à peau, jede Phase baut grün.

Dediziertes UI-Konzept für die zwei grafikfähigen 480×272-Farbschirme der Komplete
Kontrol **MK2**. Ziel ist nicht der 1:1-Port der Segment-Anzeigen, sondern die
Surface so zu erweitern, dass **noch weniger Operationen den Computer erzwingen**.
Lies dies zusammen mit `KEYBOARD_ENTRY_PLAN.md`, `DESIGN.md` und
`../docs/MK2-Porting-Plan.md` (Pixel-Render-Substrat).

## Entscheidungen (vom Nutzer bestätigt)

- **Unabhängige Surface-Modi.** Die Surface hat eigene Mode-Buttons
  (PATTERN/SONG/INSTRUMENT/SCOPE), unabhängig vom Computer-Fokusbereich. *Präzisierung:*
  Unabhängig ist der **Modus + die Scroll-/Ansichtsposition**, nicht ein zweiter
  Edit-Cursor — der Pattern-Cursor im `Song` bleibt **einer**, geteilt mit dem
  Computer. Das liefert die gewünschte Computer-Unabhängigkeit ohne Cursor-Desync.
- **PATTERN-Layout = Grid + Edit/Kontext.** Linker Schirm = Pattern-Grid mit Verlauf,
  rechter Schirm = große Edit-Felder, Instrument, VU.
- **Instrument-Tiefe = Wählen + Vorhören + Basis-Trim** (Level/Tuning/Loop/Start-Offset
  per Knob mit Wellenform-Feedback). Tiefes Sample-/Wavetable-Editing bleibt am Computer.

## Architektur — die Naht

Heute projiziert Paulinche den Zustand geräteunabhängig auf `ControlSurfaceFrame`
(Status + 8 Zellen + Lamps + Key-Colors); der CompleteControl-Adapter übersetzt das
ins 16-Segment-`Screen`-DSL. Dieses Modell ist segmentförmig und für Pixel zu arm.

Neu:

1. **`SurfaceScene`** (in `PaulincheControl`) — ein **semantisches** View-Modell,
   geräteunabhängig: `mode` (pattern/song/instrument/scope) + modus-spezifische
   Nutzdaten + geteilte „Chrome" (Transport-Lamps, **Soft-Key-Labels**,
   Light-Guide-Modell). *Semantisch*, nicht pixelförmig — Paulinche bleibt pixel-agnostisch.
2. **MK1 lebt weiter** über eine **Down-Projection** `SurfaceScene → ControlSurfaceFrame`
   (der heutige Projector wird ein Spezialfall). Kein zweiter, divergierender Projector.
3. **MK2-Adapter** rendert `SurfaceScene` zu Pixeln über das neue CompleteControl-Pixel-DSL
   (`Canvas`/`BitmapLabel`/`Meter` aus dem MK2-Porting-Plan) — Dirty-Rect-Diff je Pane.
4. **`SurfaceUIState`** (Surface-lokal): aktueller Modus, Scroll-/Ansichtsoffset,
   transienter Touch-Fokus. Getrennt vom `Song` und vom Computer-Fokus.

Alles bleibt **command-first**: Knob/Button/Soft-Key → `PaulincheCommandID` bzw. eine
schmale Workflow-Methode, exakt wie heute (`ControlInputRouter`).

## Durchgehende Idee: Soft-Keys

Die 8 Tasten über den Displays werden **kontextabhängige Soft-Keys**: ihre Funktion
steht **auf dem Schirm direkt daneben** und wechselt pro Modus. Das vervielfacht die
erreichbaren Operationen, ohne dass man Tastenbelegungen auswendig lernt — und ist
genau, wofür NI diese Tastenreihe auf der MK2 vorsieht.

## Modi

### PATTERN (Default) — das Kernstück

```
LINKS 480x272 — Pattern-Grid              RECHTS 480x272 — Edit + Kontext
┌ PAT 03            ROW 20 ┐               ┌ EDIT  CH4                ┐
│    CH1   CH2   CH3   CH4 │               │ NOTE INST VOL  FX        │
│1E  --- · --- · --- · G-4 │               │ ┌───┐┌──┐┌──┐┌───┐       │
│1F  D#4 1 C-2 5 --- · --- │               │ │A-3││03││40││A09│       │
│20▶ E-4 1 --- · A-3 3 ·A09│ ← Cursor      │ └───┘└──┘└──┘└───┘       │
│21  --- · --- · --- · --- │               │ #03 "strings2"  ▂▃▅▇▅▃   │
│22  --12  --- · --- · C-5 │               │ ────────────────────────│
│··· (Playback-Zeile farbig markiert)      │ VU 1▇ 2▃ 3▅ 4▇           │
└──────────────────────────┘               └──────────────────────────┘
```

- **Links:** ~13 Zeilen, Cursor zentriert & hervorgehoben, Hex-Zeilennummern, vier
  Kanalspalten (Note/Inst/Vol/FX kompakt). Playback-Zeile in eigener Farbe; aktueller
  Kanal getönt; gemutete Kanäle gedimmt. >4 Kanäle (XM/S3M): horizontales Paging.
- **Rechts:** große Edit-Felder (fokussiertes Feld umrandet) · Instrument-#/Name +
  Wellenform-Thumbnail · 4-Kanal-VU mit Peak-Hold.
- **Effekt-Referenz (neuer Win):** Touch auf den FX-Knob → rechts erscheint transient
  die MOD-Effektliste 0–F mit Namen, aktueller Code markiert. Schließt die Audit-Lücke
  „keine Effekt-Referenz auf der Surface".
- **8 Knobs** (unverändert zur heutigen `ControlInputRouter`-Semantik, jetzt mit
  Sicht): 1 Row · 2 Order · 3 Channel · 4 Note · 5 Inst · 6 Vol · 7 FX-Cmd · 8 FX-Arg.
- **4-D-Wheel:** ↑↓ Zeile, ←→ Kanal, Druck = Step-/Record-Gate.
- **Soft-Keys:** Clear-Cell · Interpolate · Insert/Delete-Row · Transpose-Okt ·
  Mute/Solo-Kanal · Step-Size. (Mute/Solo + Step-Size waren bisher computer-only.)
- **Transport-Buttons:** wie heute. **Light-Guide:** Skala/Akkord-Tönung +
  Cursor-Note + live gespielte Noten.

### SONG / ARRANGE

```
LINKS — Order-Liste                        RECHTS — Song-Parameter
┌ SONG  POS 03/12 ┐                        ┌ ARRANGE                  ┐
│03▶ PAT 03  "vers"│                        │ LEN 12   TEMPO 125  SPD 6│
│04  PAT 07        │                        │ LOOP 02..09              │
│05  PAT 07        │                        │ Patterns: 00..0A (11)    │
│··· │ Song-Map ▏▎▍▌█▌▍▎  ◀loop▶            │ Pat 03: 64 rows          │
└──────────────────┘                        └──────────────────────────┘
```

- **Knobs:** 1 Order-Pos · 2 Pattern-an-Pos · 3 Song-Länge · 4 Tempo · 5 Speed ·
  6 Loop-Start · 7 Loop-Ende · 8 Step-Size.
- **Soft-Keys:** Insert-Order · Delete-Order · Duplicate · Move-↑/↓ · Clear-Arr (Confirm).
- **Win:** Song bauen/loopen/umsortieren + Tempo/Speed live — bisher Maus/Sidebar.

### INSTRUMENT (Wählen + Vorhören + Basis-Trim)

```
LINKS — Instrument-Browser                 RECHTS — Wellenform + Basis-Params
┌ INSTRUMENTS  03/14 ┐                      ┌ #03 "strings2"  (sample)  ┐
│01  bass1     [smp] │                      │ ▁▂▃▅▇█▇▅▃▂▁  ~~~~~~~~~~~   │
│02  kick      [smp] │                      │  │grün=start  │blau=loop  │
│03▶ strings2  [smp] │                      │ LVL 50  ROOT C-3  FT +04  │
│04  lead      [wav] │                      │ LOOP on  02f00..05a80     │
└────────────────────┘                      └──────────────────────────┘
```

- **Knobs (Sample):** 1 Scroll/Select · 2 Audition-Pitch · 3 Output-Level · 4 Root ·
  5 Finetune · 6 Loop-Start · 7 Loop-Ende · 8 Start-Offset. **Wavetable:** Teilmenge
  (Select/Level/Root + Preview), kein tiefes Synth-Editing.
- **Beacon-Farben** wie `DESIGN.md`: orange=Trim, grün=Start-Offset, blau=Loop.
- **Soft-Keys:** Audition (Play/Loop) · „als Cursor-Instrument setzen" · Loop on/off ·
  Prev/Next · „im Computer-Editor öffnen" (Hinweis).
- **Win:** picken, hören, grob trimmen ohne Maus. **Bleibt am Computer:** Slice-Editor,
  Wavetable-Synthese, Hüllkurven, Import/Benennen.

### PERFORM (optional, P4)

- Großes Transport-Readout (Position/Tempo/State) + Pattern-Fortschritt; rechts **Pegel-Meter**
  je Kanal + Master.
- **Keine Oszilloskope:** ein echtes Live-Scope ist der ungünstigste Fall für den USB-Push
  (breitflächiger Dauer-Repaint + Latenz) → gestrichen bzw. nur bench-abhängig. Pegel-Meter
  ändern dagegen nur die Balkenlänge → winziges Rect pro Frame, unkritisch.
- **Soft-Keys:** Mute/Solo je Kanal (Audit-Lücke), Master-Level.
- Reine Performance-/Feedback-Ansicht fürs Spielen.

## Mockups & visuelle Konventionen

Reproduzierbar gerendert via `../tools/docs/surface-mocks/render_mocks.py` (pure Python,
vendored Tamzen-BDFs) → `../tools/docs/surface-mocks/`. Bilder sind 2× (echte Panelgröße ×2).
Die Konzeptmockups liegen bewusst im Tools-Repo, damit WidgetLab-Planung und Beispiel-Renders
an einem Ort bleiben.

**PATTERN** — Grid (links) + Edit/VU (rechts):

![PATTERN](../tools/docs/surface-mocks/view-pattern.png)

**INSTRUMENT** — Browser (links) + Waveform-Editor mit Trim/Start/Loop-Baken + Playhead (rechts):

![INSTRUMENT](../tools/docs/surface-mocks/view-instrument.png)

**SONG / ARRANGE** — Order-Liste + Song-Map (links) + Arrange-Parameter (rechts):

![SONG](../tools/docs/surface-mocks/view-song.png)

**PERFORM** — großes Transport-Readout + Pattern-Fortschritt (links) + Pegel-Meter & Master
(rechts). *Keine Oszilloskope* — die sind der teuerste Bewegtfall und werden gestrichen (s. Latenz):

![PERFORM](../tools/docs/surface-mocks/view-perform.png)

**FX-Referenz** — Touch auf den FX-Knob blendet die Effektliste 0–F über das (gedimmte) Grid:

![FX](../tools/docs/surface-mocks/view-fx-reference.png)

### Visuelle Konventionen (verbindlich)

- **Fonts:** Tamzen, Grid 8×16 · Labels 6×12 · Readouts 10×20 (+Bold), wie in der Font-Notiz.
- **Channel-Ruler:** vertikal **gepunktet** (1px an/1px aus), Farbe `(92,98,112)`; der **linke
  Ruler +7px** vom Row-Index abgesetzt. Ruler laufen durch Zeilen-Highlights hindurch.
- **Farbrollen** im Grid: Note hell `(214,220,232)` · Instrument grünlich `(150,190,150)` ·
  Effekt orange `(236,150,64)` · leer/inaktiv gedimmt `(70,76,90)` · Header/Akzent blau `(120,180,235)`.
- **Cursor** (Edit-Position) = blaue Zeilen-Hinterlegung `(28,52,86)` + heller Text, **kein
  `>`-Präfix**.
- **Playhead** (Playback) = grüner vertikaler Ruler links `(70,200,120)` + dunkelgrüne
  Hinterlegung `(20,40,28)`.
- **Kollisionsregel Cursor==Playhead:** der grüne Playhead-Ruler liegt **obenauf**, die
  Hinterlegung zeigt den Cursor (blau) → beides bleibt gleichzeitig erkennbar.
- **Waveform-Baken** (DESIGN.md): orange=Trim, grün=Start-Offset, blau=Loop; **Playhead in der
  Waveform = blassgelb** `(240,228,120)` (eigene Farbe, kollidiert nicht mit grün=Start).
- **Inverse/Highlight = Rendering** (fg/bg tauschen), z. B. fokussiertes Edit-Feld — keine
  Font-Variante.

### Weitere Sichten

**MIXER** — vier Kanalzüge (Pan/Fader/VU/dB/Mute+Solo, links) + Master L/R (rechts):

![MIXER](../tools/docs/surface-mocks/view-mixer.png)

**BROWSER** — Filter-Chips + Ergebnisliste (links) + Preview/Metadaten (rechts); echter
Datei-Import bleibt am Computer, hier Projekt-Samples/Recent/Tags:

![BROWSER](../tools/docs/surface-mocks/view-browser.png)

**SETTINGS-QUICK** — 8 knob-belegte Werte (Tempo/Speed/Step/Octave/Quant/Metro/PatLen/Swing,
links) + Toggles (rechts):

![SETTINGS](../tools/docs/surface-mocks/view-settings.png)

**CHANNEL-ZOOM** — ein Kanal groß mit eigener Volume-Spalte (links) + Cell-Detail mit
ausgeschriebenem Effekt (rechts); für dichte Effektarbeit an einer Spur:

![CHANNEL-ZOOM](../tools/docs/surface-mocks/view-channel-zoom.png)

Damit sind neun Sichten gemockt (PATTERN, INSTRUMENT, SONG, PERFORM, FX-Referenz, MIXER,
BROWSER, SETTINGS-QUICK, CHANNEL-ZOOM). Verbleibender Kandidat, noch nicht gemockt:

- **Scale/Chord-Perform** — Light-Guide-Begleiter: aktuelle Skala/Akkord, gespielte Noten,
  großes Tonart-Readout; rein fürs Spielen ohne Computerblick.

## Computer-vs-Surface nach dem Konzept

**Neu auf der Surface (Wins):** Pattern-Kontext beim Editieren · Effekt-Referenz ·
Instrument wählen/vorhören/grob-trimmen · Song bauen/loopen/umsortieren · Tempo/Speed/
Step-Size · Mute/Solo · Pegel-Meter — alles ohne Maus.

**Bleibt bewusst am Computer:** tiefes Sample-/Wavetable-Editing (Slice-Editor,
Hüllkurven, Synth-Programme) · Datei-/Modul-Import · **Text-Eingabe** (Benennen) ·
OCS-Export · App-Einstellungen/Hilfe. (Text-Eingabe per Surface ist ein eigenes,
späteres Thema — bewusst zurückgestellt.)

## Rendering / Performance (an `../docs/MK2-Porting-Plan.md` gekoppelt)

- **Dirty-Rect je Pane** über den 60-Hz-`SurfaceClock`; Pattern-Scroll blittet nur das
  geänderte Zeilenband, VU/Scope eigene kleine Rechtecke. Voll-Repaint nur bei Modewechsel.
- **Fonts: freie Wahl** (Host komponiert → am Ende nur Pixel im RGB565-Puffer). Die
  entscheidende Achse ist *nicht* CPU (auf dem Mac Studio egal), sondern **Lesbarkeit bei
  kleiner Größe auf Low-DPI-Panel + RGB565-Banding**. Empfehlung **Hybrid** hinter einer
  `SurfaceFont`-Rolle (`.grid`/`.readout`/`.label`): **Pixel-Font** für den dichten Grid +
  kleine Zellen (scharf, Tracker-Look), **Core Text/Vektor** für große Readouts, Titel und
  **Namen mit Umlauten** (Unicode). Beides rendert in denselben Background-Puffer (Core Text
  → `CGBitmapContext`, Pixel-Font → Glyph-Blit). Falls doch überall Vektor: **pixel-snappen,
  kein Subpixel-AA** (externes Panel ≠ Mac-Display-Streifengeometrie), max. Graustufen-AA,
  1× gerendert. **Endgültige Wahl empirisch am Gerät** (Lesbarkeit bei echter Panelgröße).
- **Bitmap-Font: Entscheidung — Tamzen** (frei lizenziert, Fork von Tamsyn; *nicht* die
  klobigen Original-Tracker-Fonts Topaz/ProTracker 8×8). Begründung: schlank/lesbar ohne AA
  und die **reichste Größenleiter** (5×9 … 10×20, jede Regular + Bold) — passt zum
  mehrstufigen UI ohne Skalieren. **Drei-Stufen-Default** (alle echte Schnitte):
  - **Grid (Basis): 8×16** — Sweet Spot aus Lesbarkeit (Armlänge) und ~14 Zeilen Kontext;
    4 Kanäle mit Rand auf 480px.
  - **Labels / dichte Sekundärzeilen: 6×12** — kompakt; auch der Fallback für >4 Kanäle
    (XM/S3M) statt horizontalem Paging (horizontal ist bei 8×16 noch Luft).
  - **Readout-Werte (groß): 10×20**, Bold für Akzente.
  - **Bold** = echte Schnitte (kein Faux-Bold); **invers/Highlight = Rendering** (fg/bg pro
    Zelle tauschen), keine Font-Variante. Kein Italic (hat Tamzen nicht; brauchen wir nicht).
  - Zeichenvorrat Tamzen = 189 (ASCII + Latin-1 inkl. Umlauten) — deckt Notennamen/Hex/dt.
    Instrumentnamen ab; UI-Formen (Rahmen, VU-Balken) zeichnen wir selbst.
  - Integration: **BDF → Build-Schritt → Glyph-Atlas → Blit** (volle Pixelkontrolle, kein
    OS-Textstack). Quelle: github.com/sunaku/tamzen-font (BDFs via Tecate/bitmap-fonts).
  - Verglichene Alternativen (verworfen): Spleen (BSD, große Schnitte, aber neutraler),
    GohuFont (1597 Glyphen inkl. Box-Drawing/Pfeile, aber nur 11/14), Scientifica/Curie,
    Cozette. Final-Check der Lesbarkeit am echten Panel bleibt.
- Große Blits gechunkt, damit Display-Traffic den MIDI-/Surface-Input nicht jittert.
- **Bench-Voraussetzung:** §6.1 des MK2-Porting-Plans (echte Framebuffer-Ingest-Rate)
  vor dem Pattern-Scroll-Tuning messen.

## Latenz-Budget & die Lehre aus NIs MK2→MK3-Wechsel

Arbeitstheorie (Nutzer): NI ist mit dem Host-pusht-Pixel-Konzept selbst an die Grenze
gestoßen und hat die MK3 deshalb auf **Geräte-Intelligenz** (On-Device-QML aus einem
semantischen Modell) umgestellt. Das stimmt größtenteils — mit zwei Präzisierungen:

- **Latenz/Bandbreite skalieren nicht.** MK2 ≈ 0,26 MP (2×480×272), MK3 ≈ 1,2 MP
  (1280×480). Ein MK3-Vollbild (RGB565 ≈ 1,23 MB) braucht bei ~30–40 MB/s ~30 ms; NIs
  reiche, **dauerbewegte** MK3-UI (Browser-Scroll, Animationen) wäre als Host-Blit
  unbezahlbar, jede Knob-Reaktion liefe über den Host-Roundtrip.
- **Aber nicht nur Latenz:** Der zweite Treiber ist **Standalone-Betrieb** (MK3 browst/
  spielt ohne Computer) — das erzwingt Geräte-Intelligenz unabhängig von Latenz. Und
  Pixel-Push *funktioniert* für NIs MK2-Software; es *skalierte* nur nicht aufs große
  Panel. Lehre also präzise: „skaliert nicht auf großes Panel + dauerbewegte UI", nicht
  „zu langsam".

**Warum das für uns Rückenwind ist:** Ein Tracker ist fast der beste Fall für Pixel-Push.
Der Schirm ist zwischen zwei Tastendrücken überwiegend statisch; eine Knob-Reaktion ändert
eine Zelle → winziges Dirty-Rect (~1 ms), kein Vollbild. Die latenzkritischen Interaktionen
sind die billigsten. Panels klein, Stack in eigener Hand.

**Wo Latenz dennoch beißt (die Challenge) → Designprinzip:**

- **Oszilloskope gestrichen** (Entscheidung): ein Live-Scope ist breitflächiger Dauer-Repaint
  + Latenz → ungünstigster Fall; die frühere SCOPE-Sicht ist zu **PERFORM** geworden.
  **VU-/Pegel-Meter bleiben** — sie ändern nur die Balkenlänge → winziges Rect pro Frame,
  unkritisch (ggf. Update-Rate auf 20–30 Hz deckeln).
- **Smooth-Scroll** bei schnellem Playback → zeilenweises Stepping statt Pixel-Scroll,
  bzw. nur das neu sichtbare Zeilenband blitten.
- **Wellenform-Thumbs** → cachen, nur bei Instrumentwechsel neu zeichnen.
- **Playhead im Waveform-Editor (INSTRUMENT) ist *billig*** — und ein lehrreicher
  Gegenfall: die Wellenform ist statisch (gecacht), der Playhead ist ein **Sprite über
  statischem Hintergrund** — *Software-Compositing auf dem Host, keine Hardware-Sprites*.
  Das MK2-Display ist ein dummer Framebuffer (Protokoll kennt nur `0x84` = Rechteck-Blit;
  kein HW-Cursor/Layer/Blending). Der Reconciler hält je Schirm einen **Clean-Background-
  Puffer** (Wellenform+Beacons+Chrome, ~510 KB für beide Schirme); pro Frame wird das
  Dirty-Band (alte…neue Playhead-Spalte) aus dem Background komponiert und als **ein**
  `0x84`-Blit gesendet — das „Zurückblitten" des Hintergrunds ist darin implizit, kein
  separater Erase-Pass. Pro Frame nur ein schmales Band: ~0,3–2 % des Budgets, vs ~50 %
  für einen Voll-Repaint der Wellenform.
  **Regel: Wellenform fix, Playhead wandert — niemals die Wellenform unter festem Kopf
  scrollen.** Position je 60-Hz-Tick aus dem Engine-Playback-Cursor interpolieren
  (konstanter ms-Versatz unkritisch, nur Jitter vermeiden). Loop-/Trim-Beacons verschieben
  = ebenfalls nur Streifen → Loop hören *während* des Schiebens passt locker ins Budget.
- Leitsatz: **Dirty-Rect-Disziplin; dauerbewegte Elemente als budget-sensible Ausnahmen;
  graceful degradation.** Das, was zählt (Zellen, Werte, Light-Guide), ist billig; Eye-Candy
  wird gegen die Decke gehandelt. Zuerst messen (§6.1 MK2-Porting-Plan).

*Notiz:* Der hochsemantische Tracker-Zustand (Zellen/Noten/Effekte) würde auf das
MK3-ODR-Modell hervorragend mappen — falls wir je auf MK3 gingen, wäre ein Tracker ein
Idealkandidat für den semantischen Pfad.

## Phasen (peau à peau)

- **P0 — `SurfaceScene` + MK1-Down-Projection.** Reiner Refactor, kein Verhaltenswechsel;
  MK1 bleibt grün. Fundament für alles Weitere. Begonnen: `PaulincheControl`
  erzeugt eine semantische `SurfaceScene` für Pattern/Instrument und projiziert
  daraus den bestehenden `ControlSurfaceFrame`.
- **P1 — MK2-Pixel-Adapter + PATTERN-Modus** (Headline) inkl. Soft-Key-Infrastruktur und
  Effekt-Referenz-Overlay.
- **P2 — SONG-Modus.**
- **P3 — INSTRUMENT-Modus** (Browser + Wellenform + Basis-Trim).
- **P4 — PERFORM + Politur** (Pegel-Meter, Light-Guide Skala/Akkord, Touch-to-reveal).

## Offene Punkte (vor/while P1 klären)

- Exakte Soft-Key-Belegung je Modus — am Gerät feinjustieren.
- Mode-Buttons: welche physischen MK2-Tasten (Browser/Plugin/Mixer/Scene/Pattern …)
  welchen Modus schalten — am Gerät festlegen.
- Optionaler Sync: soll ein Computer-Aktion (z. B. Instrument-Editor öffnen) den
  Surface-Modus mitziehen? (Komfort vs. strikte Unabhängigkeit.)
- Channel-Paging-UX bei >4 Kanälen im PATTERN-Grid.
- Text-Eingabe auf der Surface (Benennen) — separates späteres Konzept.
