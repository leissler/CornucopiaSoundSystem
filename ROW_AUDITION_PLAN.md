# Row-Audition durch echten Ein-Zeilen-Render

> **Status (2026-08-08): umgesetzt.** Tests:
> `PatternRowPreviewRendererTests` (Arpeggio-Zyklus, Effekt-Ende mit der
> Zeile, kein Folgezeilen-Trigger, Kanal-Solo, Instrument-Memory,
> Tail über das Songende hinaus).

Stand: 2026-08-08. Beschluss: Die Klick-/Row-Audition im Pattern-Grid spielt
nicht länger eine nachgebaute Einzelstimme (Note + Instrument + Volume + nur
`9xx`), sondern einen **echten Render der Zeile** durch den
`RealtimeSongRenderer` — damit klingen *alle* Effekte (Arpeggio, Slides,
Vibrato, Cuts, Retrigger, Delays …) exakt wie beim Playback.

## Architektur

1. **`RealtimeSongRenderer` lernt `rowEventLimit`** (Init-Parameter):
   Nach N getriggerten Zeilen verhalten sich alle weiteren Zeilen wie leere
   Zeilen — keine Timing-Effekte, keine Trigger, kein Flow, und
   `apply(effect: nil)` pro Kanal beendet zeilen-gebundene Effekte
   (Arpeggio/Vibrato laufen nicht in den Ausklang hinein). Die Stimmen
   klingen aus wie bei leeren Folgezeilen. Timing (Groove-Phase!) läuft
   normal weiter.
2. **`PatternRowPreviewRenderer`** (neu, PaulincheEngine, pur + testbar):
   `render(song:order:row:soloChannel:sampleRate:)` baut einen Renderer mit
   `startOrder/startRow` auf dem **echten Song** (Instrument-Memory über
   `initialInstrumentMemory` gratis korrekt, Groove-Phase über den echten
   Zeilenindex) und `rowEventLimit: 1`, rendert Zeile + Tail (~1,2 s),
   blendet die letzten ~150 ms aus und schneidet Endstille ab.
3. **Playback über die bestehende Audition-Engine**: Der Buffer wird als
   temporäres `SampleInstrument` (Root C-4, gleiche Sample-Rate) one-shot
   über `auditionEngine` gespielt — feste `AuditionVoiceID.patternRowPreview`.
   Damit gratis: Master Gain, Oszilloskop, Reset bei Transportstart, und die
   Lautstärke bleibt konsistent zur bisherigen Zellen-Audition.
4. **Mono-Arpeggio-Abgrenzung**: Die Akkorderkennung zählt nur noch echte
   MIDI-Noten (`noteID < 128`) — Audition-/Pad-/Preview-Stimmen bilden keine
   Akkorde mit gehaltenen Tasten.

## Umverdrahtete Pfade

- Zellen-Klick (`auditionPatternCell`) → Ein-Zeilen-Render, solo auf den
  geklickten Kanal.
- Cursor-Kanal-Audition (`auditionFocusedPatternChannel`) → dito.
- Row-Audition (`auditionFocusedPatternRow`) → Ein-Zeilen-Render, alle Kanäle.
- Unverändert: Transpose-Ergebnis-Audition und die selektionsbasierte
  Ziel-Audition (spielen bewusst Einzelnoten), Instrument-/Library-Preview.

## Bewusste Semantik

- Startet die Audition mitten im Song, gelten `song.tempo`/`speed` vom
  Songanfang (bestehende Renderer-Semantik für Mid-Start; Fxx-Historie wird
  nicht rekonstruiert).
- Flow-Effekte der Zeile (Bxx/Dxx) verpuffen — nach der Zeile kommt ohnehin
  nichts mehr.
- Der Tail ist eine hypothetische leere Fortsetzung; loopende Samples werden
  nach Tail-Länge ausgeblendet.
