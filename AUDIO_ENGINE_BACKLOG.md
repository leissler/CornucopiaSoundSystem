# Audio Engine Backlog

Dedizierter Sammelpunkt für Architektur, Lifecycle und Realtime-Qualität der
Audio-Engines. Song-/Synthese-Features, die primär Musiksemantik sind (Gate-Off,
Rhythmic Gate, Wavetable-Synthese), bleiben in `BACKLOG.md` — sie sind unten
unter „Audio-relevante Einträge in anderen Backlogs" konsolidiert verlinkt.

## Architektur-Ist-Stand (2026-07-20)

Alle persistenten Audio-Klienten teilen sich **eine** `AVAudioEngine`,
die der `AudioEngineHost` (PaulincheEngine) besitzt. Jeder Klient hängt
als eigene `AVAudioSourceNode` am `mainMixerNode` des Hosts und rendert
Stille, wenn er nichts zu tun hat:

| Klient | Zweck | Lifecycle |
| --- | --- | --- |
| `RealtimePlaybackEngine` | Song-/Pattern-Playback | Prewarm beim Launch, dauerhaft heiß; `stop()` verwirft nur den Renderer |
| `auditionEngine` (`InstrumentAuditionEngine`) | Pattern-/Keybed-/Pad-Audition | Prewarm beim Launch, `reset()` an Audition-Grenzen |
| `instrumentPreviewEngine` (dito) | Instrument-Editor-Preview | dito |
| `instrumentLibraryPreviewEngine` (dito) | Library-Preview | dito |
| `MetronomeClickEngine` | Count-in/Click | Prewarm beim Launch; `start()`/`stop()` tauschen nur den Click-Renderer |

Der Host trägt den einzigen `AVAudioEngineConfigurationChange`-Observer
(Restart async auf Main wegen des CoreAudio-Lock-Deadlocks) — damit haben
alle Klienten Config-Change-Recovery. Ohne explizit übergebenen Host
erzeugen die Engine-Klassen einen privaten (Standalone-Verhalten für
Tests; zugleich der triviale Weg zurück zu getrennten Engines, falls je
nötig).

Gemeinsamer Lifecycle-Vertrag: **Engines fahren nie pro Aktion
hoch/runter. Einmal prewarmen, danach immer Stille rendern.** Harte
Teardowns (Node-Detach + Spin-Wait) sind nur für echten Teardown
(Tests, deinit) zulässig.

Die ephemeren Player-Graphen (`AudioUnitInstrumentPreviewEngine`,
`AudioUnitEffectChainPreviewEngine`, `ModuleSampleImportAssistant`,
`WaveformSliceEditorView`, `AudioUnitOfflineRenderer`) bleiben bewusst
eigene Wegwerf-Engines: sie leben nur solange ein Editor-Sheet offen ist
und hosten teils Third-Party-AUs, deren Fehlverhalten nicht in der
always-hot Haupt-Engine landen soll.

## KÜRZLICH ERLEDIGT

### Implementiert: Pattern- und Wavetable-Vibrato auf OCS kombiniert (2026-08-09)

Der OCS-Player führt den transienten `4xy`-Periodenwert nun über
`Paulinche_ChannelOutputPeriod` in das Wavetable-Makro; das Makro skaliert
damit den bereits modulierten Wert, ohne `Paulinche_ChannelPeriod` als
Basispitch zu verändern. `400` setzt Speed/Depth fort, ein echter
Noten-Retrigger startet die Phase neu, und `6xy` kombiniert Vibrato mit einer
persistenten Volume-Slide-Memory (`600`/`A00`).

Die neue Paritäts-Fixture
`parity-11-pattern-wavetable-vibrato` prüft diese Kombination tickgenau gegen
den echten 68k-Player. Host-Realtime/Offline-Parität, OCS-Parität und der
komplette Smoke-Lauf sind grün; die Fixture bleibt mit `max_raster=12` deutlich
unter dem harten 20-Zeilen-Limit.

### Implementiert: Oszilloskop zeigt Live-Spiel und Previews (2026-07-20)

Das Scope hing bisher allein am Waveform-Ringbuffer der
`RealtimePlaybackEngine` — Keybed, Pads und Previews liefen daran vorbei.
Ein Tap auf dem Host-Mixer wäre die naheliegende Lösung gewesen, scheidet
aber aus: `installTap` garantiert nur Puffergrößen im Bereich 100–400 ms,
das Scope hinge sichtbar hinter dem Live-Spiel her (heute: ~ein
Render-Quantum).

Stattdessen wurde die bewährte Capture-Mechanik (Ringbuffer hinter
try-lock, Capture wird bei Contention übersprungen) in einen eigenen Typ
`WaveformCaptureBuffer` extrahiert; jede `InstrumentAuditionEngine`
schreibt ihr Signal nun genauso mit wie Playback (pro Frame ein
unkontendierter try-lock plus zwei Float-Stores — identischer Aufwand wie
im Playback-Callback, nicht-blockierend). Der Scope-Provider im Model
summiert die jüngsten Fenster aller Quellen; da alle SourceNodes seit der
Konsolidierung im selben IOProc laufen, sind die Fenster auf ±1 Quantum
aligned. Das Metronom bleibt bewusst draußen (Count-in-Click würde die
Trace nur stören).

### Implementiert: Engine-Konsolidierung auf einen AudioEngineHost (2026-07-20)

Umsetzung des vormals größten offenen Punkts (Details und
Architektur-Diskussion: `AUDIO_ENGINE_CONSOLIDATION_PLAN.md`, archiviert). Aus fünf
dauerhaft laufenden `AVAudioEngine`-Instanzen wurde eine: neuer
`AudioEngineHost` besitzt Engine, Mixer-Anbindung und den
Config-Change-Observer; die Engine-Klassen behielten API, Render-Callbacks,
Command-Queues und Voice-State — nur die Engine-Ownership wanderte.

Entscheidung **eine** Engine statt zwei (Realtime separat): getrennte
`AVAudioEngine`s sind keine Fehlerdomänen-Grenze — alle IOProcs hängen am
selben HAL-Device und teilen denselben IO-Zyklus; ein Budget-Überzieher
störte das Playback auch vorher schon. Die Zwei-Engine-Variante hätte nur
dauerhaft doppelten Lifecycle-/Observer-Code behalten. Gain-Staging blieb
bewusst pro Node unverändert (bench-abgenommene Balance nicht angefasst).

Damit miterledigt:

- **Config-Change-Parität**: der Host-Observer gilt jetzt für alle Pfade,
  nicht mehr nur für Playback.
- **Metronom dauerhaft heiß**: `MetronomeClickEngine.start()/stop()`
  tauschen nur noch den Click-Renderer; kein `engine.start()` mehr auf dem
  Transport-Pfad — der erste Count-in-Click zahlt keinen Cold-Start mehr.

### Implementiert: Audition-/Preview-Engines bleiben dauerhaft heiß (2026-07-19)

**Befund:** Die Preview-Pfade waren nicht deckungsgleich mit der Play-Engine.
`RealtimePlaybackEngine.stop()` ist ein Soft-Stop (Renderer weg, Engine läuft,
Stille). `InstrumentAuditionEngine.stop()` ist dagegen ein harter Teardown —
und wurde bei **jedem** Preview-Ende gerufen (`stopInstrumentLibraryPreview`,
`stopInstrumentPreview`, `stopPatternAudition`). Beim Durchsteppen der Library
mit Preview wurde die Audio-Hardware pro Eintrag komplett runter- und wieder
hochgefahren; das `engine.start()` lief dabei synchron im `noteOn` auf dem
Main-Thread. Folge: hörbare Startlatenz pro Preview plus Main-Thread-Stalls
(Spin-Wait auf quiescente Render-Callbacks).

**Fix:** Neues `InstrumentAuditionEngine.reset()` — ein `.resetAll`-Command
über die bestehende lock-freie Command-Queue räumt auf dem Audio-Thread alle
Voices und Held-Notes; Engine und SourceNode bleiben heiß und rendern Stille.
Bei Queue-Überlauf greift der vorhandene Panik-Reset-Pfad (semantisch
identisch). Alle drei Stop-Pfade im Model nutzen jetzt `reset()`.

**Nebenbefund behoben:** `renderActiveNoteIDs`/`renderFinishedNoteIDs`/
`AuditionVoiceAllocation.heldNoteIDs` reservierten 128 Elemente bei 256
Voice-Kapazität — ein `append` jenseits der Reserve hätte auf dem Audio-Thread
realloziert. Jetzt volle Kapazität reserviert.

**Vorgeschichte:** Der Keybed-Audition-Bug vom 2026-07-14 (Preview-Engine
wurde unter aktiv klingender Note abgerissen, siehe `BACKLOG.md` → „Tracker /
Synth Engine") war dasselbe Grundproblem in seiner ersten Ausprägung; damals
wurde nur der `onFinish`-Pfad entschärft, jetzt ist der Vertrag generell.

### Entschieden: Kein C++-Rewrite der Audio-Engine (2026-07-19)

Der Render-Pfad erfüllt die Realtime-Regeln bereits in Swift: lock-freie
SPSC-Command-Queue, Atomics, vorallozierte Voice-Arrays, keine Locks im
Render-Callback. Die DSP-Last (lineare Interpolation, Wavetable-Synth, eine
Handvoll Voices plus vier Tracker-Kanäle) ist für moderne CPUs trivial — es
gibt kein Performance-Problem, das die Sprache löst. Ein Rewrite kostet real
(FFI-Grenze, Spiegelung des `Instrument`-Modells, Build-Komplexität, Verlust
der Manual-Rendering-Tests) und gewinnt hörbar nichts. Falls je ein harter
RT-Nachweis nötig wird: punktuell einzelne Renderfunktionen in C ziehen,
nicht die Engine als Ganzes. Die relevanten Verbesserungen liegen in der
Architektur (Konsolidierung, Lifecycle), nicht in der Sprache.

## OFFEN

### Gain-Staging zentralisieren

**Priorität: niedrig — nur mit Bench-Abnahme.**

Master Gain und `trackerMatchedOutputGain` leben weiterhin pro SourceNode
im jeweiligen Render-Callback (Playback: `activeMasterGain` + SoftClip;
Audition: `MasterGainRamp`). Seit der Konsolidierung könnte eine
gemeinsame Gain-Stufe am Host-Mixer das vereinheitlichen. Bewusst
zurückgestellt: jede Änderung hier verschiebt die bench-abgenommene
Balance (seit 2026-07-24: Master 2.0 / Wavetable 1.0) und braucht eine neue
Hör-Abnahme.

Die neue Balance ist durch einen Vier-Rechteck-Grenztest abgesichert: vier
phasengleiche voll ausgesteuerte Wavetables liegen im rohen Host-Mix bei
−6,02 dBFS / etwa −4,0 dBTP und in FS-UAE bei etwa −3,8 dBTP. Der
+6,02-dB-Master bringt den Host-Sample-Peak wie beabsichtigt in den finalen
Softclip-Bereich. Der Softclip garantiert jedoch nur Samplewerte unter 0 dBFS,
keine rekonstruierten True Peaks: das pathologische Rechtecksignal misst
dahinter etwa +1,6 dBTP. Der reale Referenzsong behält dagegen nach demselben
+6,02-dB-Gain sichere 2,1 dBTP Headroom auf dem Host und 2,0 dBTP im
FS-UAE-Capture.

Falls „nie übersteuern“ ausdrücklich auch Inter-Sample-Peaks am Wandler meint,
einen oversampelnden True-Peak-Detektor/-Limiter als gemeinsame letzte
Ausgangsstufe evaluieren. Nicht durch erneuten pauschalen Wavetable-Headroom
kompensieren; der würde auch reine Wavetable-Songs unnötig leise machen.

### ARC-Deallokation auf dem Render-Thread vermeiden

**Priorität: niedrig — theoretischer Realtime-Makel, praktisch bisher
unauffällig.**

Beim Verwerfen von Voices und beim Konsumieren von Commands released der
Render-Thread `Instrument`-Payloads (Sample-Frame-Arrays, Strings). Fällt
dabei die letzte Referenz, läuft `free()` im Render-Callback — mit
Malloc-Lock-Risiko. Sauberer Fix: Deferred-Release-Queue, die verworfene
Payloads zurück an einen Control-Thread reicht und dort fallen lässt.
Vorher messen (Instruments, „Audio Thread Allocation"-Signpost), ob es je
real auffällt; nicht auf Vorrat bauen.

## Audio-relevante Einträge in anderen Backlogs (konsolidierte Übersicht)

In `BACKLOG.md` (Paulinche), Autoritative Fassung jeweils dort:

- **Gate-Off für die Synth-Envelope** („Tracker / Synth Engine"): eigener
  Release-Befehl für native Songs; betrifft Realtime- und Offline-Renderer,
  OCS-Exporter und Aufnahmepfad.
- **Rhythmic Gate mit Tick-Unterteilungen** („Tracker / Synth Engine"):
  1x/2x/3x/4x-PoC mit exklusivem nativem `Hxy`-Effekt ist umgesetzt; Host und
  OCS liefern dieselbe rationale Tickfolge. Offen bleibt die produktive
  kombinierbare Gate-Lane ohne Belegung der normalen Effektspalte.
- **Wavetable on-the-fly / „Living Filter"** (eigene Sektion): statusbehaftete
  Waveform-Modifikation; teuerster Punkt ist die Host-Parität in
  `WavetableSynthRuntime` (Realtime + Offline müssen den Player exakt
  spiegeln).
- **Tempo-Sync für periodische Modulatoren**: Stufe 1 und Stufe 2 sind
  **komplett** — seit 2026-07-21 ankert auch der OCS-Player (per-Event-
  Loop-Wiedereintritts-Wort, Trace-verifiziert; TargetLab-Warnung
  entfernt). Nebengewinn derselben Session: Player-Raster-Optimierung,
  alle 15 Smoke-Fixtures wieder unter dem harten 20-Zeilen-Limit.
- **PWM+Sinus stufig** (Unterabschnitt dort): Teil 2 (Smooth-Pfad-Bug) ist
  mit der Smooth-Entfernung (2026-07-20) gegenstandslos. Teil 1 (50-Hz-Tick-
  Raster zu grob für schnelle PWM-Raten) bleibt bewusst authentisch; der
  Editor warnt seither ab ~1,5 Hz. Optionaler Rest: Frame-Interpolation
  zwischen Tick-Nachbarn statt Nearest-Neighbour.
- **Hybrid-Instrument (D-50 LA)**: engine-seitig **geliefert** (2026-07-21,
  inkl. segmentierter Playhead-Telemetrie `AuditionPlayhead` und
  Hybrid-Preview; siehe `HYBRID_PREVIEW_PLAN.md`).
- **Resampling & AU-Plugin-Integration**: vollständig geliefert — AU-Seite
  (Discovery/Instance/OfflineRenderer, polyphone Preview-Engines, AU
  Studio, Chain-Presets; siehe `AU_WINDOWING_PLAN.md`) und Stufe-1-
  Resampling (`SampleResampler`, Marker-Skalierung, Editor-Menü;
  2026-07-21).
- **Multi-Window-Dokumente** (eigene Sektion): braucht explizite
  Audio-Ownership-Regel (erster Ausbau: nur ein Dokument spielt; Start in
  Song B stoppt Transport in Song A).
- **MK2-Oszilloskop-Player-Modus** (eigene Sektion): Display-Feature, aber
  die Engine ist Datenlieferant — seit 2026-07-20 liefert jeder Klient
  einen eigenen `WaveformCaptureBuffer` (`consumeWaveformSnapshot`), das
  Model summiert für das Scope über alle Quellen.
- **Performance-Sektion**: „heiße Audio-Engine" ist dort als erledigt
  vermerkt; die verbliebenen Punkte (Pattern-Grid-Draw, Ghost-Flags) sind
  UI-, nicht Audio-Themen.
- **Erledigt 2026-07-15 — Master Gain über alle Audition-/Preview-Pfade**
  („KÜRZLICH ERLEDIGT"): letzte gemeinsame Lautstärkeinstanz vor dem Output;
  Slice-Editor bewusst Unity Gain. Bench-Defaults siehe Memory
  („Paulinche audio balance tunables": Master 2.0, Wavetable Level 1.0,
  VU-Meter sind pre-master).

In `CompleteControl/Docs/Backlog.md`:

- **Widget-Lab-Startlatenz (~10 s)**: Hauptverdächtiger ist
  `DemoMetronome.init()`, das synchron eine `AVAudioEngine` startet, bevor
  Surface/REPL stehen — dieselbe Cold-Start-Klasse wie hier; empfohlener Fix
  dort: lazy machen oder off-path prewarmen, wie Paulinche es tut.
