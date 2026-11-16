# Observation-Bridge zur Surface

Ersetzt langfristig die ~69 manuellen `refreshProjection()`-Aufrufe durch
`@Observable`-getriebene Projektion (Design und Garantien: BACKLOG-Eintrag
„Observation-Bridge zur Surface", abgenommen 2026-07-22).

## Garantie-Mechanismen (Kurzfassung der Abnahme)

**a) Keine verpassten Aufrufe.**
- Protokoll: tracked lesen → `onChange` armiert → bei Änderung nur
  schedulen → geplanter Pass liest neu und armiert neu. Auf dem MainActor
  gibt es kein Interleaving mitten im Tracking; Observations `onChange`
  feuert auf **willSet**, deshalb rendert es nie synchron.
- Reads am Tracking vorbei: statisches Audit der Projektion-Zulieferer
  plus **Messfühler-Phase** — Altaufrufe werden zu `noteProjectionChanged()`
  degradiert, das prüft „Bridge hat's gesehen oder Szene ist identisch",
  loggt jede Abweichung als `BRIDGE MISS` (Trace + `logger.error` →
  Ring-Buffer-Autodump + Perf-Counter) und rendert zur Sicherheit selbst.
  Gelöscht wird ein Fühler erst, wenn er über den Bench-Parcours still war.

**b) Latenz erhöht sich nie.**
- Der Hardware-Trichter `handle(_ event:)` und die bewussten Flush-Stellen
  (Preview-Teardown, About) behalten **synchrone** Renders — identische
  Latenz per Konstruktion. Der nachlaufende Bridge-Pass läuft ins
  Scene-Equality-Gate.
- Bridge-Pfad: Leading-Edge am Turn-Ende, danach max. ein Pass pro
  16-ms-Fenster mit Trailing-Edge (Endzustand rendert immer).
- Messstrecke Schedule→Render (`ProjectionBridgeLatency`-Counter) und
  Equality-Skip-/Miss-Counter über die vorhandenen `--perf-*`-Schalter.

## Bausteine

1. **`SurfaceProjectionScheduler`** (PaulincheControl, unit-getestet):
   generischer tracked-Render-Koaleszierer. `start()`, `stop()`,
   `flushNow()` (synchron, für Trichter/Flush-Stellen), atomare
   `hasPendingWork`-Sicht für die Messfühler (das willSet-Fenster zwischen
   `onChange` und dem gehoppten Schedule wird per Atomic überbrückt, sonst
   melden Fühler im selben Turn falsche Misses).
2. **Scene-Equality-Gate** in `performProjectionRefresh`:
   `lastRenderedScene`-Cache, Skip bei Gleichheit; Cache-Invalidierung bei
   Surface-Attach und About-Anzeige (der Screen zeigt dann etwas anderes
   als der Cache glaubt).
3. **Bridge-Integration** im Model: Scheduler rendert
   `performProjectionRefresh()`; Start über den bestehenden
   App-onAppear-Hook (Muster `installInstrumentEditorFocusTrackingIfNeeded`).
4. **Messfühler** `noteProjectionChanged()` + erste Batch-Umstellung
   nachweislich UI-only erreichbarer Sites (Loader, Renames,
   Song-Settings, Bakes). Hardware-erreichbare Sites bleiben vorerst
   synchron — Umstellung batchweise in Folge-Sessions nach Bench-Ruhe.

## Bench-Runde 1 (2026-07-22): Stotter-Befund und Fixes

Mickey meldete Ruckeln. Perf-Log-Befund: 819 `SLOW RefreshProjection`
(35–52 ms). Zwei Ursachen, beide behoben:

1. **Sync-Pfad und Bridge rendern doppelt.** Der Sync-Render lief im
   Mutations-Turn, der Bridge-Hop plante danach trotzdem einen Pass — und
   beim wandernden Playhead sah der Pass bereits die *nächste* Position,
   sodass das Equality-Gate nie griff: bis zu zwei volle DSL-Renders pro
   Frame. Fix: `refreshProjection()` läuft durch `flushNow()` (re-armiert
   das Tracking), und der Hop **konsumiert** die Change-Flag — ein bereits
   sync-gerenderter Change kauft keinen zweiten Pass mehr
   (Regressionstest `testFlushInMutationTurnPreventsTheFollowUpPass`).
2. **Der eigentliche Brandherd war älter als die Bridge:** Der
   Preview-Playhead-Publish (Hybrid-Arbeit vom 2026-07-21) rief pro Tick
   synchron `refreshProjection()` — volle DSL-Render-Strecke mit
   Zweistellig-Millisekunden-Kosten in Display-Rate auf dem MainActor.
   Fix: kein manueller Refresh im Publish-Pfad mehr; die Bridge beobachtet
   den Playhead und drosselt Dauerläufer über ihr Fenster (jetzt 40 ms ≈
   25 Hz Surface-Rate; isolierte Änderungen rendern weiter am Turn-Ende,
   Hardware-Events weiter synchron).

Dazu Messpunkte auf beiden Render-Stufen (`ActiveControlSurfaceScene`,
`ControlSurface.render`, Schwelle 8 ms) für die Aufschlüsselung der
Restkosten — Verdacht: der DSL-Pixel-Render auf dem MainActor; ein
Off-Main-Render wäre ein eigenes Kit2-Thema. Außerdem die Perf-Ausgabe
gehärtet (offener FileHandle, Utility-Queue, Session-Rotation mit
`.previous`) — Reporting darf nie stören, was es misst.

## Phasen

1. Gate + Messstrecke (sofort wirksam, risikofrei). ✓ diese Session
2. Scheduler + Bridge + Fühler-Infrastruktur + erste UI-only-Batch. ✓ diese Session
3. Bench-Beobachtung (Playback + Encoder + Preview-Playhead), Fühler-Log
   auswerten, weitere Batches umstellen.
4. Stille Fühler löschen; dokumentierte Ausnahmen: Trichter-Refresh in
   `handle(_:)`, explizite Flushes, `scheduleDeferredProjectionRefresh`
   (SwiftUI-Commit-Deferral bleibt unverändert).
