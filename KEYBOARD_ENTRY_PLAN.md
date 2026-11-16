# Computer-Keyboard Pattern Entry

Status: Entwurf · Vorgehen: peau à peau, jede Phase baut grün.

## Entscheidungen (vom Nutzer bestätigt)

- **Edit-Gating = Step-Record-Zustand.** Tippen schreibt nur, wenn
  `state.playback.isRecording && !state.playback.isPlaying` — exakt dieselbe
  Bedingung wie der MIDI-Step-Record. Die Record-Arm-Taste *ist* der Edit-Modus.
  Außerhalb dieses Zustands jammt eine Note-Taste nur (Audition), kein Schreiben.
- **Zahlenbasis:** Instrument/Volume dezimal (passt zu 0–63 / 0–64), Effekt
  Command/Argument hex.
- **Undo zuerst** als Fundament, damit Tastatur-Edits von Anfang an reversibel sind.

## Bestand (Ist)

- Tastatur global: `NSEvent.addLocalMonitorForEvents(.keyDown)` →
  `handleTrackerKeyboardEvent` (PaulincheAppModel). Das Pattern-Grid besitzt
  zusätzlich Maus- und Shift-Cursor-Gesten für rechteckige Mehrkanal-Selektionen.
- Dispatch über `execute(command, payload)`; Payload kennt `.note`, `.integer`.
- Cursor `TrackerCursor{order,row,channel,field}`, `field` adressiert die Spalte.
- Zelle `PatternCell{note:Note?, instrument:Int?, volume:UInt8?, effect:EffectCommand?}`.
- `insertNote(.note)` schreibt Note + erhält Inst/Vol/FX + `cursorDown`.
- `changeCell*` nehmen nur Deltas → für Tasten-Eingabe braucht es Absolut-Setter.
- Registry trägt `isUndoable` (insertNote/clearCell/changeCell*/… = true), aber es
  gibt **keinen** Undo-Stack.
- KeyCodes physisch (`x=7,c=8,v=9`) → Piano-Map über KeyCodes ist QWERTZ-fest.

## Phase A — Undo/Redo

- Snapshot-Struct `{ song: Song, cursor: TrackerCursor }`; zwei Stacks im Model,
  Cap ~128.
- In `execute`: ist `command` undoable (Set aus `defaultDescriptors`), vorher
  Snapshot pushen, Redo-Stack leeren.
- `undo()`/`redo()` tauschen Snapshots, stellen `song`+`cursor` wieder her, danach
  derselbe Refresh wie `execute` (channelMix, realtime-song-if-playing, projection).
- Menü: `CommandGroup(replacing: .undoRedo)` → Cmd+Z / Cmd+Shift+Z, disabled-Logik
  über `canUndo`/`canRedo`.
- Scope: nur command-basierte Mutationen. Instrument-Editor-Edits (direkte
  `updateSample*`-Methoden) sind noch nicht undoable → separates Thema, dokumentiert.

## Phase B — Note-Spalte (Piano-Keys)

- `PatternKeyMap` (rein, testbar): KeyCode → relativer Halbton + Manual-Offset.
  Standard-FT2-Layout, **physische KeyCodes**:
  - Unteres Manual (Oktave O): Z C# … via `Z S X D C V G B H N J M`
  - Oberes Manual (O+1): `Q 2 W 3 E R 5 T 6 Y 7 U`
- `editOctave` (Model, default 4); `[` / `]` ändern sie; Anzeige in der Statuszeile.
- Hook in `handleTrackerKeyboardEvent` (modifierfrei, `focusedTrackerArea==.pattern`,
  `cursor.field==.note`): Taste → Note(editOctave).
  - Edit-Gate aktiv → `execute(.insertNote, .note(note))` + Audition.
  - sonst → nur Audition (Jam).
- Konflikt Ziffern als Sharps vs. Daten-Eingabe entfällt: gilt nur in der Note-Spalte.

## Phase C — Daten-Spalten

- Transienter Ziffern-Akkumulator im Model (KeyCode/Char → Ziffer; Reset bei
  Cursor-/Feldwechsel oder Timeout).
- Neues Command `setFocusedFieldValue(.integer absolut)` setzt je nach `cursor.field`:
  - `instrument`: dezimal, zwei Tasten (0–63), erste schreibt sofort, zweite advanced.
  - `volume`: dezimal, zwei Tasten (0–64).
  - `effectCommand`: 1 Hex-Ziffer (0–F).
  - `effectArgument`: 2 Hex-Ziffern (00–FF).
- Live-Teilschreibung (High-Nibble/erste Ziffer sofort sichtbar), Row-Advance nach
  Komplettierung; Edit-Gate wie Phase B.

## Phase D (optional/Folge)

- **Note-Off/Cut:** Modell hat keine Repräsentation (`note: Note?`). Sauber wäre
  eine kleine Erweiterung (z. B. `PatternCell.noteAction`/Key-Off). Erst nach Klärung.
- Status/HUD: Edit-Oktave + Record/Edit-Indikator sichtbar machen.

## Risiken

- `execute` ist heißer Pfad — Undo-Snapshot muss billig sein. `Song` ist COW;
  Pattern-Edits kopieren nur das Patterns-Array, Sample-Frames bleiben geteilt → ok.
- Tasten dürfen nur im Pattern-Fokus geschluckt werden, sonst blockieren wir andere
  Eingaben; sauberes `return false` außerhalb.
