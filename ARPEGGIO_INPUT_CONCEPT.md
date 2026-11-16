# Konzept: Akkord-Eingabe → automatische Arpeggio-Effekte

> **Status (2026-08-08): umgesetzt.** `ChordArpeggio` (Core-Kodierer),
> Chord-Kontext im `PatternRecorder` (retroaktives Nacheditieren, Step- und
> Live-Recording), Mono-Arpeggio in der `InstrumentAuditionEngine`
> (Tick-Perioden-Zyklus, Griffwechsel über liegende Noten bleibt legato —
> die klingende Stimme wird beim Dazu-/Wegnehmen von Akkordtönen nicht
> retriggert, nur die Offsets wechseln im laufenden Zyklus). Zweiklänge
> kodieren als `0x0` (Zyklus Grundton/x/Grundton). Undo-Verschmelzung folgt
> dem bestehenden Recording-Verhalten (direkte State-Mutation, siehe offene
> Punkte). Tests: `ChordArpeggioTests`, `ChordRecordingTests`,
> `MonoArpeggioAuditionTests`.
>
> **Nachtrag (2026-08-09): Live-Recording korrigiert.** Drei Fehler:
> (1) `0xy` gilt nur für **seine** Zeile — ein gehaltener Akkord muss den
> Effekt in jeder Folgezeile wiederholen, sonst arpeggiert er genau eine
> Zeile lang. Das erledigt jetzt `PatternRecorder.continueChordArpeggio`,
> angestoßen aus der Playback-Telemetrie bei jedem Zeilenwechsel; belegte
> Zellen (Note oder fremder Effekt) bleiben unangetastet.
> (2) Ein Akkordwechsel schrieb die *alte* Zeile um. Retroaktives
> Nacheditieren gilt jetzt nur noch, solange der Playhead auf der offenen
> Zeile steht (im Step-Edit immer); danach entsteht ein frisches Ereignis an
> der aktuellen Zeile.
> (3) Im Auditioning retriggerte jeder Akkordwechsel. Die klingende Stimme
> wird jetzt aus dem Grundton des Griffs gestimmt statt aus ihrer eigenen
> Note, sodass Töne hinzunehmen, wegnehmen oder den Grundton verschieben die
> Stimme nur umstimmt. Nur echtes monophones Spiel (nie ein Akkord im Spiel)
> behält die klassische Last-Note-Priority mit Retrigger.

Stand: 2026-08-08, Analyse auf aktuellem `master`.

## Idee

Wer im monophonen Keyboard-Modus einen Akkord greift, meint auf einem
Paula-Tracker fast immer ein Arpeggio. Statt dass die Noten sich gegenseitig
verdrängen (Last-Note-Priority) soll der Griff automatisch als klassischer
`0xy`-Arpeggio-Effekt eingetragen bzw. aufgezeichnet werden — und idealerweise
schon beim Auditioning so klingen.

**Kurzantwort auf „Geht das?": Ja, alle drei Teile.** Die nötige
Infrastruktur existiert bereits zu großen Teilen:

- Die Composition-Tools bilden Akkorde schon heute auf
  `EffectCommand(code: "0", argument:)` ab (`PatternArpeggioChord`,
  z. B. Dur = `0x47`) — die Kodierung ist etabliert.
- `InstrumentAuditionEngine` führt renderseitig bereits eine Liste der
  **gehaltenen Noten** (`heldNoteIDs`); der Mono-Modus ist dort nur
  `suffix(1)`. Akkorderkennung ist also keine neue Buchhaltung, sondern eine
  andere Auswertung vorhandener Daten.
- Tick-Timing (Tempo/Speed → Envelope-Ticks) fließt über die
  BeatSync-Auflösung schon in die Audition-Engine; ein Arpeggio-Zyklus pro
  Tick ist dieselbe Uhr, die der `RealtimeSongRenderer` für Effekte benutzt.

## Akkorderkennung (Eingabeseite)

**Kriterium: gleichzeitig gehalten, kein Zeitfenster.** Eine zweite Note gilt
als Akkordton, wenn die erste beim `noteOn` noch gehalten wird. Das vermeidet
Latenz (kein Sammel-Timeout vor dem Schreiben) und ist robust gegen langsames
Greifen. Schnelle Legato-Läufe sind im Mono-Modus praktisch nie überlappend
gespielt; wo doch, ist die Rücknahme trivial (Undo bzw. Loslassen).

**Normalisierung:** `0xy` kann nur aufwärts. Deshalb: Grundton = tiefste
gehaltene Note, `x` = mittleres Intervall, `y` = oberes Intervall (Halbtöne
über dem Grundton, aufsteigend sortiert). Umkehrungen werden also auf die
Grundstellung normalisiert — das ist die einzige darstellbare Form und
entspricht dem, was man auf dem Amiga hört.

**Grenzen der Kodierung, definiertes Verhalten:**

| Situation | Verhalten |
|---|---|
| 2 Noten | `0x0` mit `x` = Intervall (Paula spielt Grundton/`x`/`x` — authentisch) — alternativ `0xx`; klanglich identisch, `0x0` ist die ProTracker-Konvention für Zweiklänge |
| 3 Noten | `0xy` |
| > 3 Noten | die tiefsten drei zählen, Statuszeile meldet „4th note ignored" |
| Intervall > 15 Halbtöne | nicht kodierbar → kein Arpeggio, Verhalten wie heute (Last-Note), Statusmeldung |

## Die drei Pfade

### 1. Step-Edit (Aufnahme ohne Transport)

Heute schreibt `PatternRecorder.recordNoteOn` pro Note eine Zelle und geht
eine Row weiter — ein Griff erzeugt also Zeilen-Treppen. Neu:

- Die erste Note schreibt wie bisher (Row R, Cursor rückt vor). Der Recorder
  merkt sich **Row R als offenen Akkord-Kontext**, solange die Note gehalten
  ist.
- Jede weitere Note bei gehaltener erster schreibt **keine neue Zeile**,
  sondern editiert Row R nach: Note = tiefster gehaltener Ton,
  Effekt = `0xy` aus den Intervallen. Der Cursor bleibt, wo er ist.
- Der Kontext erlischt, wenn alle Tasten losgelassen werden, der Cursor
  manuell bewegt wird oder ein anderes Edit dazwischenkommt.
- Ein vorhandener Effekt in Row R wird im Replace-Modus überschrieben
  (gleiches Prinzip wie `replaceExistingCells`), sonst bleibt er stehen und
  die Statuszeile meldet den Konflikt.

Retroaktives Nacheditieren statt Sammelfenster heißt: sofortiges akustisches
und visuelles Feedback für die erste Note, null zusätzliche Eingabelatenz.

### 2. Live-Recording (Transport läuft)

Gleiches Prinzip; der Akkord-Kontext hängt an der Row, auf die die erste Note
geschrieben wurde (die ist über `alignRecordingCursorWithPlayback` bekannt).
Nachzügler innerhalb des Griffs editieren diese Row nach, auch wenn das
Playback inzwischen eine Row weiter ist — entscheidend ist die musikalische
Absicht, nicht der Poll-Zeitpunkt. Nach dem Nach-Edit wie gehabt
`playbackEngine.updateSong`.

### 3. Auditioning (das „Toll wäre es")

Machbar, und zwar Paula-authentisch: Im Mono-Modus behält die Render-Seite
statt `heldNoteIDs.suffix(1)` bei Mehrfachhaltung **eine** Stimme auf dem
Grundton und moduliert deren Periode pro Envelope-Tick zyklisch
`0 → x → y → 0 → …` (Halbton-Skalierung wie `arpeggioPeriodScale` im
OCS-Player, Tick-Länge aus aktuellem Tempo/Speed). Kein zweiter Voice-Slot,
kein Retrigger — exakt das Verhalten des `0xy`-Effekts im Song-Renderer.

- Note dazu/weg → Offsets werden im laufenden Zyklus aktualisiert.
- Nur noch eine Note gehalten → nahtlos zurück zu normalem Mono.
- Der Poly-Modus bleibt unangetastet (dort sind echte Akkorde ja gewollt).

Damit hört man beim Greifen sofort genau das, was die Aufnahme in die Zelle
schreibt — Auditioning und Recording bleiben konsistent, weil beide dieselben
Intervalle aus derselben Held-Notes-Menge ableiten.

## UX

- Aktiv **nur** im monophonen Keyboard-Modus; der Modus-Toggle wird damit
  zugleich der Feature-Schalter (kein neues Setting nötig — erst einmal).
  Falls sich das Nacheditieren im Alltag als überraschend erweist, ist ein
  explizites „Chord → Arpeggio"-Toggle in den Recording-Optionen der
  Rückzugsort.
- Statuszeile beim Schreiben: „Recorded arpeggio 047 (C-3 maj)" — inklusive
  erkanntem Akkordtyp, wo er einem `PatternArpeggioChord` entspricht.
- Gilt für alle Notenquellen des `ControlSurfaceEvent`-Pfads gleichermaßen:
  KONTROL-Tastatur, MASCHINE-Pads, externes MIDI.

## Offene Punkte / Risiken

1. **Undo-Granularität:** Das Nacheditieren von Row R soll mit dem
   ursprünglichen Zellen-Schreiben zu einem Undo-Schritt verschmelzen, sonst
   macht Undo nach einem Griff erst den Effekt und dann die Note weg.
   Der Recording-Pfad mutiert den State heute direkt (nicht command-basiert);
   die Verschmelzung muss dort gelöst werden, wo Recording-Edits ins
   Undo-System einhängen.
2. **Count-In:** Während des Count-Ins wird auditioniert, aber nicht
   geschrieben — der Arpeggio-Audition-Teil greift dort automatisch, der
   Recorder-Teil nicht. Kein Sonderfall nötig, aber testen.
3. **Zweiklang-Kodierung** (`0x0` vs. `0xx`): Entscheidung vor Implementierung,
   Vorschlag `0x0` (ProTracker-üblich).
4. **Velocity:** Der Griff hat pro Note eine eigene Velocity; in die Zelle
   geht die der ersten (tiefsten?) Note. Vorschlag: die der zuerst
   gespielten Note, die hat die Volume-Spalte ohnehin schon gesetzt.

## Implementierungsschritte (Grobschnitt)

1. **Core:** Akkord-Kontext im `PatternRecorder` (gehaltene Noten + offene
   Row), Intervall-Normalisierung + `0xy`-Ableitung als testbare pure
   Funktion (Wiederverwendung/Nachbarschaft von `PatternArpeggioChord`).
2. **Engine:** Mono-Arpeggio in `InstrumentAuditionEngine`
   (Tick-Perioden-Zyklus auf der Mono-Stimme bei ≥ 2 gehaltenen Noten).
3. **App:** Statusmeldungen, Undo-Verschmelzung, Held-Notes-Weitergabe aus
   dem `ControlSurfaceEvent`-Pfad.
4. **Tests:** Recorder-Tests (Step, Live, Grenzfälle >3 Noten / >15 Halbtöne,
   Kontext-Invalidierung), Engine-Test für den Tick-Zyklus.
