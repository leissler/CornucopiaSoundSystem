# Pattern-Manager: Arrangement-Pane umschaltbar auf Patterns

> **Status (2026-08-08): umgesetzt** inkl. Keyboard-Navigation im
> Patterns-Modus (Pfeile/PageUp/Down/Home/End bewegen die Selektion,
> Return öffnet im Tracker und auditioniert referenzierte Patterns,
> Delete löscht mit Bestätigung, ⌘D dupliziert) **und Range-Selektion**:
> Shift+Pfeile/Shift+Klick spannen eine Anker/Kopf-Range über das
> ID-sortierte Grid, ⌘A selektiert alle; Delete und Duplicate wirken
> auf die ganze Range als je ein Undo-Schritt (`deletePatternsByIDs`,
> `duplicatePatternsByIDs`), das Kontextmenü zeigt „Delete/Duplicate
> N Patterns" innerhalb der Range. Drag & Drop Pattern → Position
> bleibt offen („Nicht in v1" unten gilt insoweit weiter).

Ziel: Das Arrangement-Panel bekommt eine Segmented Control
`Positions | Patterns`. Der Patterns-Modus zeigt **alle** Patterns des Songs
(auch unreferenzierte) und macht sie direkt verwaltbar: umbenennen,
duplizieren, transponieren, leeren, löschen, in die Arrangement einsetzen.

## Ist-Zustand (verifiziert 2026-08-05)

- `Pattern` ist `Identifiable` mit `id`, `name` („Pattern N" Default), `rows`.
- Es existiert **keine** Pattern-Ebene: kein `deletePattern`, kein
  `renamePattern`, keine Liste; sämtliche Kommandos adressieren das
  „current pattern" über die Cursor-Order (`clearCurrentPattern`,
  `transposeCurrentPattern`, `duplicateCurrentPattern`, `setPatternLength`).
- Unreferenzierte Patterns entstehen regulär (Delete-über-alles legt frische
  an; Clear Arrangement ohne Checkbox ebenso) und sind aktuell unsichtbar.
- Pane-Aufbau: `SidebarSectionHeader("Arrangement")` + `LazyVGrid` aus
  `OrderGridTile`s mit Kontextmenü, Drag & Drop, Lasso, Fokus-Ring
  (`focusedTrackerArea == .arrangement`).

## UI-Entwurf

**Header:** Segmented Control (`Positions` | `Patterns`) im Panel-Header;
Auswahl persistiert als View-State (`@AppStorage`), Fokus-Area bleibt
`.arrangement` für beide Modi (Tab-Zyklus unverändert).

**Patterns-Grid:** gleiche `LazyVGrid`-Geometrie, ein Tile pro Pattern
(sortiert nach ID):
- Kopfzeile: `P<id>` + Name (editierbar via Rename).
- Meta-Zeile: Rowcount, Nutzungszähler (`3×` = drei Positionen), bei 0
  ein „unused"-Badge in `secondary`/Orange — das macht Orphans erstmals
  sichtbar.
- Selektion single (v1); Range-Selektion später bei Bedarf.

**Interaktionen (v1):**
- Klick: selektieren.
- Doppelklick: „im Tracker öffnen" — Cursor auf die erste Position mit
  diesem Pattern; bei unreferenzierten Patterns wird eine Position ans
  Ende angehängt (Command, undoable) und dorthin gesprungen.
- Kontextmenü: `Rename…`, `Duplicate`, `Duplicate with Transposition…`
  (bestehendes Sheet, per Pattern-ID), `Clear`, `Insert Position After
  Current`, `Delete`.
- Drag eines Pattern-Tiles auf den Positions-Modus/Grid: später (v2).

**Delete-Semantik:** Referenzierte Patterns löschen entfernt auch ihre
Positionen — der Bestätigungsdialog nennt beides („Delete pattern 3
'Bassline' and its 2 arrangement positions?"). Ein Löschen, das die letzte
Position beträfe, greift auf die Delete-über-alles-Regel zurück (eine
frische leere Position bleibt). Unreferenzierte löschen ist nur ein
Array-Remove mit einfacher Bestätigung.

## Command-Ebene (command-first, alle undoable)

Neu in `PaulincheCommandID` (Payload jeweils `.integer(patternID)` bzw.
kombiniert):
- `renamePattern` (`.patternRename(id, name)`) — Name setzen.
- `duplicatePatternByID` — Kopie mit `nextAvailablePatternID`, ohne Position.
- `clearPatternByID` — Events leeren, Länge/Positionen unverändert
  (Wiederverwendung der `clearCurrentPattern`-Logik, ID-adressiert).
- `deletePatternByID` — Pattern + alle referenzierenden Positionen entfernen;
  Rückgriff auf die Frische-Position-Regel, wenn keine Position übrig bliebe.
- `appendOrderForPattern` — Position mit Pattern-ID ans Ende (für Doppelklick
  auf Orphans und „Insert Position After Current").
Transposition: bestehende Transpose-Maschinerie um eine ID-adressierte
Variante ergänzen (das Sheet arbeitet heute order-basiert).

Model-Schicht: `patternUsageCount(id)`, `firstOrder(withPattern id)`,
`confirmAndDeletePattern(id)` als Lösch-Trichter analog
`confirmAndDeleteSelectedOrders`.

## Nicht in v1

- Range-Selektion und Mehrfach-Operationen im Patterns-Grid.
- Drag & Drop Pattern → Position.
- Mini-Preview (Event-Dichte/Waveform-Lane im Tile) — hübsch, aber
  `PatternWaveformLaneCache` ist pro Pattern×Kanal und braucht ein eigenes
  Downscale-Format; separat bewerten.
- Hardware-Spiegelung (SCENE-View auf KONTROL/MASCHINE zeigt weiterhin
  Positionen); ein Patterns-Modus auf der Hardware ist ein eigener Punkt.

## Tests

- Command-Tests: rename/duplicate/clear/delete-by-ID inkl.
  Referenz-Entfernung, Letzte-Position-Regel, Undo-Roundtrip.
- Usage-Count/First-Order-Helper.
- UI per `make run`-Abnahme (Kontextmenü, Doppelklick, unused-Badge).
