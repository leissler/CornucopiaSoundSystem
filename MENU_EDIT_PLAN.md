# Plan: Konzeptionell scharfe Menü- & Edit-Struktur

Status: **Phase 1 umgesetzt** (Edit-Verben fokus-geroutet für Pattern & Instrumente).
**Phase 2 umgesetzt bis auf Maus-Lasso** — Arranger-Range-Selektion via Shift-Cursor
und Shift-Klick + alle Edit-Verben auf Positions-Ranges. Das Maus-Lasso (Hybrid-Geste)
ist ins [[BACKLOG]] verschoben.

Getroffene Entscheidungen (Phase 2): Lasso↔Reorder = **Hybrid** (Drag auf
unselektiert = Lasso, Drag auf selektiert = Block verschieben); Copy/Paste =
**Referenzen** (Patterns werden wiederverwendet).

## Ziel

Edit-Funktionen (Cut/Copy/Paste/Delete/Duplicate/Select All) sollen einheitlich
auf dem gerade **fokussierten „Objekt"** operieren — konsistent per **Menü *und***
**Shortcut**, überall dort aktiv, wo ein passendes Objekt fokussiert ist. Das
Konzept muss sich perspektivisch auf weitere Bereiche (v. a. Arranger) erweitern
lassen. Die Menüleiste soll verb-/nomen-scharf gegliedert sein statt ad-hoc.

## Ist-Zustand (verdichtet)

- **Ein** monolithischer `.commands`-Block (`PaulincheApp.swift:94-456`), alles hängt
  am geteilten `model`. Keine `FocusedValue`/`focusedSceneValue`-Verkabelung.
- **Standard-Edit-Menü**: nur Undo/Redo ersetzt (`CommandGroup(replacing:.undoRedo)`).
  Cut/Copy/Paste/Delete/Select All sind **AppKit-Defaults** über die Responder-Chain
  → wirken in Textfeldern, **nicht** auf Tracker-Objekte.
- **Tracker-Copy/Paste**: liegen im **„Pattern"-Menü** (`:363-373`) **ohne Shortcut**.
  ⌘C/⌘X/⌘V kommen aus einem globalen `NSEvent`-Monitor
  (`PaulincheAppModel.handleTrackerKeyboardEvent`), gated auf
  `focusedTrackerArea == .pattern`. Eigener In-App-Clipboard
  (`PatternClipboard { .cell | .eventBlock }`), **kein** `NSPasteboard`.
- **Einziges fokus-geroutetes Verb**: `deleteFocusedSelection()`
  (`PaulincheAppModel.swift:1238-1257`) — `switch focusedTrackerArea { … }`. **Das ist
  unsere Blaupause.**
- **Fokusbereiche** (`TrackerFocusArea`): `library`, `pattern`, `arrangement`,
  `instruments`.
- **Objekt-Zustand je Bereich**:
  - pattern: `cursor` (Einzelzelle) ODER `selectedPatternEvents` (rechteckiger,
    zusammenhängender Kanal×Row-Block) ODER `selectedPatternColumn` (Spalte).
  - instruments: `selectedInstrument: Int?`.
  - arrangement: **kein** eigener Order-Selection-Typ — nur `cursor.order`.
  - library: `selectedInstrumentLibraryRootID` / `…EntryID`.
- **Arranger** hat *keine* Order-Zwischenablage (kein copy/cut/paste von Orders);
  nur `appendPattern`, `duplicateCurrentPattern`, `moveOrderUp/Down`,
  `deleteCurrentOrder`, `clearArrangement`.

## Kernkonzept: „Fokussiertes Editier-Objekt" + Verb-Routing

Eine Abstraktion `EditContext` (oder „Editier-Oberfläche") kapselt pro Fokusbereich
sein aktuelles Objekt und seine Fähigkeiten:

```
protocol EditContext {
    var objectNoun: String? { get }        // "Cell", "2 Channels × 3 Rows", "Instrument »Kick«", "Order"
    var canCopy: Bool { get }
    var canPaste: Bool { get }             // hängt vom Clipboard-Inhalt ab
    var canDelete: Bool { get }
    var canDuplicate: Bool { get }
    func copy();  func cut();  func paste();  func delete();  func duplicate()
    func selectAll()                       // optional
}
```

Das Modell hält `currentEditContext` abgeleitet aus `focusedTrackerArea` und routet
**jedes** generische Edit-Verb dorthin — exakt so, wie `deleteFocusedSelection`
heute schon `delete` routet. Kein per-Verb-Sonderpfad mehr.

Umsetzung pragmatisch: **keine** neue `FocusedValue`-Verkabelung (wäre Netto-Neu und
dupliziert das bereits existierende `focusedTrackerArea`-Konzept; SwiftUI-Fokus
erreicht die AppKit-`PatternGridView` ohnehin schlecht). Wir bleiben beim
modell-basierten Fokus und generalisieren `switch focusedTrackerArea`.

## Clipboard-Modell

Aus dem pattern-spezifischen `PatternClipboard` wird eine bereichsübergreifende,
**typisierte** Ablage:

```
enum EditClipboard {
    case patternCell(PatternCell)
    case patternBlock(PatternEventBlock)
    case instruments([Instrument])         // neu
    case orders([OrderEntry])              // neu (Phase 2, Arranger)
}
```

**Paste ist typbewusst**: Jeder `EditContext` deklariert, welche Clipboard-Arten er
annimmt. Instrument-Clipboard + Pattern-Fokus → Paste **deaktiviert** (statt
Fehlverhalten). Cross-Context-Paste nur, wo es sinnvoll ist (später, optional).
(Der bestehende Synth-Programm-Clipboard bleibt vorerst sein eigener Spezialfall.)

## Menü-Neuordnung: Verben ins Edit-Menü, Nomen in Domänen-Menüs

**Leitprinzip:** Universelle Edit-**Verben** leben im **Edit-Menü** (wo macOS-User
sie erwarten, mit ⌘X/⌘C/⌘V/⌘D/Delete, dynamischer Aktivierung). Bereichs-**Nomen**-
Menüs behalten nur ihre *spezifischen* Operationen.

- **Edit** (neu, ersetzt `.pasteboard` + ergänzt Delete): Undo, Redo · Cut, Copy,
  Paste, Delete, Duplicate · Select All. Alle fokus-geroutet, dynamisch aktiviert,
  optional mit Objekt-Suffix im Titel.
- **Pattern**: nur noch grid-spezifisch (Play/Loop Focused Element, Cursor-/Feld-
  Navigation, Feld-Fokus ⌘1–5, Feld ±, Nudge, Transpose, Step-Size). **Cut/Copy/
  Paste Pattern Cell entfallen** (jetzt im Edit-Menü).
- **Arrangement**: Append Pattern, Move Order Up/Down, Clear Arrangement …
  (Order-Copy/Paste/Duplicate/Delete kommen über das Edit-Menü, sobald Phase 2).
- **Instruments**: New Sample/Synth, Import, Slice, Edit Selected … (Duplicate/Delete
  zusätzlich über Edit erreichbar).
- **„Tracker"-Menü** → Vorschlag Umbenennung in **„Transport"** (Play/Pause, Run From
  Start, Stop, Record, Loop). Die zwei Fokus-Navigations-Einträge (Next/Prev Focus
  Area) wandern in ein schlankes **„Navigate"/„View"**-Menü oder bleiben — sekundär.
- **Appearance**, **Target**: unverändert.

## Shortcut-Arbitrierung (die eigentliche Feinheit)

Gewünschtes Endverhalten für ⌘C/⌘X/⌘V/⌘D/Delete:
- **Textfeld first responder** (Dialoge, Suche, Slice-Editor): System-Textedit.
- **pattern/instruments/arrangement fokussiert**: wirkt aufs fokussierte Objekt.
- Im Edit-Menü korrekt aktiviert und **per Klick** bedienbar.

Empfehlung (nativ): Cut/Copy/Paste/Delete/Duplicate/SelectAll als echte Menü-Items
mit `.keyboardShortcut`, die fokus-geroutete `model`-Methoden aufrufen und via
`.disabled(!model.canX)` schalten. Der Textfeld-Konflikt wird **im Verb** aufgelöst:
ist der First Responder ein `NSText*`, leitet die Methode an die Standard-Selektoren
weiter (`NSApp.sendAction(Selector(("copy:")), …)`) statt Tracker-Edit auszuführen.
Der `NSEvent`-Monitor verliert dann seine ⌘C/⌘X/⌘V-Sonderrolle (die Logik der
Textfeld-Erkennung existiert dort schon → wiederverwendbar).

Alternative (kleiner, weniger nativ): Monitor bleibt Shortcut-Quelle, Edit-Menü-Items
werden nur fokus-geroutet + korrekt aktiviert, aber ohne eigene Key-Equivalents.
Nachteil: Edit>Copy zeigt kein ⌘C an → schlechtere Auffindbarkeit.

## Enablement & Labels

- Aktivierung aus dem `currentEditContext` (`canCopy/canPaste/…`).
- Titel-Optionen: schlicht „Copy"/„Cut"/… (nativ) **oder** kontextuell
  „Copy 2 Channels × 3 Rows" / „Copy Instrument »Kick«" / „Copy Order" (à la Xcode/Logic).
  → Entscheidung offen (s. u.).
- „Duplicate" je Bereich definieren: instruments → Instrument duplizieren;
  arrangement → Order/Pattern duplizieren; pattern → (Row duplizieren? oder n. v.).

## Phasen

1. **Fundament + Fix des gemeldeten Bugs**: `EditContext`-Routing einführen; Edit-
   Menü (Cut/Copy/Paste/Delete/Duplicate/Select All) fokus-geroutet verdrahten;
   pattern + instruments vollständig darüber; Shortcut-Arbitrierung; doppelte
   Clipboard-Items aus „Pattern"-Menü entfernen. Danach: Menü-Copy wirkt überall dort,
   wo der Shortcut wirkt — die Uneinheitlichkeit ist weg.
2. **Arranger**: Order-Clipboard (`orders`), Order-Copy/Cut/Paste/Duplicate; in dieselbe
   Abstraktion einklinken. Braucht neue Command-IDs + Order-Selection (mind. `cursor.order`,
   optional Mehrfach-Auswahl).
3. **Optional**: library, Cross-Context-Paste, dynamische Labels, Feinschliff.

## Phase 2 — Arranger: Range-Selektion + Edit-Verben (Detail)

**Ist-Zustand** (aus Analyse): Arranger = `ScrollView → LazyVGrid → OrderGridTile`
(`ContentView.swift:1203-1359`). Selektion ist **ein Skalar** `cursor.order`; keine
Range. Reorder läuft über per-Tile `.onDrag`/`.onDrop` (`paulinche-order-N`) →
`moveOrder`. Shift+Pfeil im Arranger ist heute **No-op**. Edit-Verben behandeln
`.arrangement` als No-op (außer Delete). Pattern-Grid liefert die Vorlage
(`PatternEventSelection` + `extend…`/`updateMouse…` + AppKit-Threshold).

**Selektionsmodell** (spiegelt Pattern): neue 1-D-Auswahl
`OrderRangeSelection { anchorOrder, headOrder }` (halb-offen, `head` exklusiv, `nil`
= leer), plus bestehendes `cursor.order` als aktive Position. Verben wirken auf die
Range, wenn vorhanden, sonst auf die Einzelposition — genau wie Zelle vs.
Step-Block im Pattern.

**Interaktionen:**
- **Shift+←/→**: Range um ±1 erweitern; **Shift+↑/↓**: um ±Spaltenzahl (Grid-Reihe).
  (Modell-Spiegel von `extendPatternEventSelectionByRows`.)
- **Shift-Klick**: Anker→geklickte Position erweitern.
- **Klick**: Einzel-Select (Range leeren).
- **Maus-Lasso**: Drag über Tiles → zusammenhängende Order-Range (Leserichtung).
  → **verschoben ins [[BACKLOG]]** (Hybrid-Geste, ersetzt das per-Tile-System-Drag).

**Edit-Verben (Empfehlung):**
- **Copy** = die selektierten `OrderEntry` (Referenzen auf Patterns, *kein* Deep-Copy).
- **Cut** = Copy + Range löschen.
- **Paste** = Einträge nach der aktuellen Position einfügen (Referenzen → dieselben
  Patterns werden wiederverwendet).
- **Duplicate** = selektierte Positionen (Referenzen) direkt hinter die Range kopieren.
  (Bewusst verschieden von „Duplicate Current Pattern", das Pattern-*Daten* deep-copyt.)
- **Delete** = Range löschen (mind. eine Position bleibt, wie `deleteOrder` erzwingt).
- **Select All** = alle Positionen.

**Neue Core-Commands (undoable, außer Selektion):** `setOrderSelection` /
`clearOrderSelection` (non-undoable), `deleteOrderRange`, `pasteOrders(.orders)`,
`duplicateOrderRange`. Bauen auf `Arranger.insertOrder/deleteOrder`.
`EditClipboard` bekommt `.orders([OrderEntry])`.

**Offener Knackpunkt — Lasso vs. Drag-Reorder** (s. Entscheidungen).

## Offene Entscheidungen (für dich)

1. **Menü-Philosophie**: Verben komplett ins Edit-Menü + Domänen-Menüs verschlanken
   (empfohlen) — oder anders?
2. **Shortcut-Weg**: nativ (Menü besitzt ⌘C, Textfeld-Weiterleitung im Verb, empfohlen)
   vs. Monitor-bleibt-Quelle (kleiner, aber Edit-Menü ohne sichtbare Shortcuts)?
3. **Labels**: statische Verben vs. kontextuelle Suffixe
   („Copy 2 Channels × 3 Rows")?
4. **„Tracker"→„Transport"** umbenennen und Fokus-Navigation auslagern — ja/nein?
5. **„Duplicate"-Semantik** je Bereich — wie oben skizziert ok?
6. **Scope jetzt**: nur Phase 1 umsetzen (Bugfix + Fundament) und Arranger später?
