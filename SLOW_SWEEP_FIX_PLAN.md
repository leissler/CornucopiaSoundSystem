# Langsame Modulationen: Tick-Dezimierung im Wavetable-Makro

> **Status (2026-08-09): umgesetzt und im Emulator vermessen.**
> Nachher-Messung (16-Frame-Bank): Ping-Pong 3 s und 8 s sowie Repeat 4 s
> laufen ihren vollen Zyklus mit maximal einem Frame Schritt pro Tick;
> Hold 6 s erreicht End statt bei Frame 8/15 einzufrieren. Rasterbudget
> (FS-UAE, `check_trace.py --max-raster 20`): alle Smoke-Fixtures exakt wie
> vorher (dense-four 17, macro-quartet 20, native-note-off 20) — die
> compile-time-Gate-Entscheidung kostet Songs ohne langsame Modulation
> **null** Zyklen. Worst Case mit Dezimierung (vier Kanäle, alle dezimiert,
> 240 Trigger) landet bei 20 und damit gerade noch im Budget.

Stand: 2026-08-09. Behebt den diagnostizierten Bug „langsame Timbre Sweeps
springen bzw. frieren ein" (Messwerte siehe BACKLOG.md).

## Problem

Das Tick-Makro hat feste 50-Hz-Auflösung und harte Obergrenzen
(`maxOneShotTicks = 160` → 3,2 s, `maxLoopTicks = 128` → 2,56 s). Längere
Modulationen werden **abgeschnitten**: Ping-Pong springt ab 1,28 s, Repeat ab
2,56 s, Hold friert ab 3,2 s ein.

## Lösung

Ein Eintrag je `ticksPerEntry` Ticks statt je Tick. Bei langsamen Modulationen
ist die 50-Hz-Auflösung ohnehin verschenkt: Ein 4-s-Ping-Pong (8 s Zyklus,
400 Ticks) passt bei N = 4 in 128 Einträge und bleibt mit 12,5 Hz feiner als
die Frame-Schritte der Bank.

Der Compiler wählt das **kleinste** N, mit dem One-Shot-Spanne und
Loop-Zyklus in die bestehenden Grenzen passen. N = 1 bleibt der Normalfall,
alle vorhandenen Instrumente sind bit-identisch.

## Betroffene Ebenen

1. **`WavetableTickMacro`**: neues Feld `ticksPerEntry` (Default 1).
   `entryIndex(atTick:anchorTick:)` rechnet den Wall-Clock-Tick vor jeder
   Index-Arithmetik auf den Makro-Schritt herunter. Der Beat-Anker muss
   ebenfalls im Makro-Schritt zählen, sonst driftet die Loop-Phase.
2. **`WavetableMacroCompiler`**: N bestimmen, Einträge im N-Tick-Raster
   sampeln (`seconds = entryIndex * N / tickRate`), `loopStart` im
   Eintragsraster.
3. **Host-Runtime** (`WavetableSynthRuntime`): der Sekundenwert für die
   Frame-Varianz muss aus dem *Wall-Clock*-Tick kommen, nicht aus dem
   Eintragsindex.
4. **`OCSPlaybackReference`**: spiegelt den Player, zählt Ticks weiter und
   nutzt `entryIndex` — bekommt die Dezimierung geschenkt, sobald `entryIndex`
   sie kennt.
5. **Exporter**: `ticksPerEntry` als viertes Header-Wort; die
   Loop-Reentry-Berechnung (Stufe-2-Beat-Anker) rechnet im Eintragsraster.
6. **OCS-Player (Assembler)**: ein Countdown je Kanal. Vor dem Inkrement
   herunterzählen, bei 0 nachladen und weiterschalten; die Anwendung des
   Eintrags läuft **jeden** Tick weiter (Periode/Volumen werden von
   RestoreBaseOutputs und den Tracker-Effekten jeden Tick zurückgesetzt, ein
   Auslassen würde die Skalierung verlieren).

## Rasterbudget

Kosten: rund drei Instruktionen je Kanal und Tick. Budget ist 20 Zeilen, zuletzt
gemessen 17 — die Messung (`Paulinche_MaxRasterLines`) muss den Wert nach dem
Umbau bestätigen, sonst ist der Fix nicht tragbar.

## Bewusst nicht

Die Obergrenzen weiter anheben: kostet Amiga-RAM linear und verschiebt die
Wand nur, wie schon beim Sprung von 64 auf 128 Loop-Ticks.
