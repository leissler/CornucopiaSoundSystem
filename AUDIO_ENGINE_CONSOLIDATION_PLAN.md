# Audio-Engine-Konsolidierung — Implementierungsplan

> **Status: umgesetzt am 2026-07-20** (Variante A, eine Engine).
> Build und kompletter Testlauf grün; Hör-Abnahme siehe „Risiken & Abnahme".

Umsetzung des größten offenen Punkts aus `AUDIO_ENGINE_BACKLOG.md`:
die fünf dauerhaft laufenden `AVAudioEngine`-Instanzen werden auf eine
gemeinsame Host-Engine zusammengeführt.

## Ist-Stand

| Engine | Format | Lifecycle |
| --- | --- | --- |
| `RealtimePlaybackEngine` | Stereo 44,1 kHz | dauerhaft heiß, Config-Change-Observer |
| `auditionEngine` (`InstrumentAuditionEngine`) | Stereo (Mono aufgefächert) | dauerhaft heiß, kein Observer |
| `instrumentPreviewEngine` (dito) | dito | dito |
| `instrumentLibraryPreviewEngine` (dito) | dito | dito |
| `MetronomeClickEngine` | Stereo (Mono aufgefächert) | `engine.start()`/`stop()` pro Transport |

Alle fünf verbinden genau eine `AVAudioSourceNode` mit ihrem
`mainMixerNode`. Die Render-Callbacks sind bereits RT-sauber
(lock-frei bzw. try-lock, keine Allokationen).

**Nicht im Scope:** Die ephemeren Player-Graphen
(`AudioUnitInstrumentPreviewEngine`, `AudioUnitEffectChainPreviewEngine`,
`ModuleSampleImportAssistant`, `WaveformSliceEditorView`,
`AudioUnitOfflineRenderer`). Sie sind bewusst disposable, leben nur
solange ein Editor-Sheet offen ist und hosten teils Third-Party-AUs —
fremder AU-Code gehört nicht in die always-hot Haupt-Engine, wo ein
Absturz oder Overrun das Song-Playback mitreißen würde.

## Diskussion: eine AVAudioEngine oder zwei?

**Variante A — eine Engine:** Alle fünf SourceNodes hängen an einer
gemeinsamen `AVAudioEngine`; deren `mainMixerNode` summiert.

**Variante B — zwei Engines:** `RealtimePlaybackEngine` behält ihre
eigene Engine; Audition, beide Previews und Metronom teilen sich eine
zweite.

Das scheinbar stärkste Argument für B ist Isolation: ein Preview-Callback,
der sein Budget reißt, soll das Song-Playback nicht glitchen. Dieses
Argument trägt bei genauem Hinsehen nicht. Alle Engines hängen am selben
HAL-Device und damit am selben IO-Zyklus: sämtliche IOProcs müssen
innerhalb desselben Zyklus fertig werden. Ein Callback, der heute sein
Budget sprengt oder hängt, stört das Device — und damit das Playback —
bereits jetzt, über fünf Engines hinweg. Getrennte `AVAudioEngine`s sind
keine Fehlerdomänen-Grenze, sie fühlen sich nur so an. Ein Node, der sein
Deadline-Budget nicht hält, ist ein Bug, den wir fixen — kein Fall für
Quarantäne.

Was B real bietet: einen kleineren Diff (die battle-tested Playback-Engine
bleibt unangetastet) und damit weniger Regressionsrisiko bei der
Migration. Was B real kostet: dauerhaft zwei Lifecycle-Pfade, zwei
Config-Change-Observer, zwei Prewarm-Stellen, zwei Device-Clocks, zwei
IOProcs mit je eigenen Idle-Wakeups. B nimmt vielleicht 70 % des Gewinns
mit, behält aber 100 % der Doppelpflege — für immer.

Das Migrationsrisiko-Argument entschärft die Zielarchitektur unten
weitgehend: die Engine-Klassen behalten Namen, API, Render-Callbacks,
Command-Queues und ihren gesamten Voice-State. Nur die Ownership der
`AVAudioEngine` wandert in einen gemeinsamen Host. Der Diff in
`RealtimePlaybackEngine` beschränkt sich auf `ensureEngineRunning()` und
den (entfallenden) Observer.

**Empfehlung: Variante A.** Ein IOProc, eine Clock, ein
Config-Change-Pfad, ein Prewarm — und die Host-Abstraktion macht B
trivial nachrüstbar, falls sich wider Erwarten ein Isolationsbedarf
zeigt (es wäre eine zweite Host-Instanz und eine geänderte
Injection-Zeile im Model).

## Zielarchitektur

### Neu: `AudioEngineHost` (PaulincheEngine, eigene Datei)

```swift
public final class AudioEngineHost: @unchecked Sendable {
    public init()
    public var isRunning: Bool
    public func prewarm()
    public func ensureRunning() throws
    public func attach(_ node: AVAudioSourceNode, format: AVAudioFormat)
    public func detach(_ node: AVAudioSourceNode)
    public func stopForTeardown()   // nur Tests/deinit
}
```

- Besitzt die einzige `AVAudioEngine`; `attach` verbindet SourceNodes mit
  dem `mainMixerNode` (der Mixer übernimmt Samplerate-Konvertierung zum
  Device-Format, wie heute pro Engine).
- Übernimmt den `AVAudioEngineConfigurationChange`-Observer aus
  `RealtimePlaybackEngine` (Restart async auf Main wegen des bekannten
  CoreAudio-Lock-Deadlocks). Damit bekommen alle Klienten die
  Config-Change-Parität geschenkt, die bisher nur Playback hatte.
- Interner `NSLock` serialisiert attach/start; SourceNodes werden nach
  dem Setup nie wieder detacht (Hot-Vertrag), außer bei echtem Teardown.

### Engine-Klassen werden Host-Klienten

Alle drei Klassen bekommen `init(..., host: AudioEngineHost)`; die
bisherigen Convenience-Inits ohne Host erzeugen einen privaten Host —
damit bleiben alle bestehenden Tests und die Zwei-Engine-Option ohne
Codeänderung möglich.

1. **`RealtimePlaybackEngine`**: `private let engine = AVAudioEngine()`
   entfällt; `ensureEngineRunning()` attacht seine Node über den Host und
   ruft `host.ensureRunning()`. Eigener Observer entfällt (macht der
   Host). `isPlaying` etc. lesen `host.isRunning`. Render-Callback,
   Snapshot-/Waveform-Pfade: unverändert.
2. **`InstrumentAuditionEngine`**: `prepareIfNeededLocked()` attacht über
   den Host; `manualRenderingForTesting` berührt den Host weiterhin gar
   nicht. `stop()` (nur Tests/deinit) detacht die eigene Node über den
   Host statt die geteilte Engine anzuhalten; die vorhandene
   `acceptsRenderCallbacks`/Spin-Wait-Quiescence bleibt und greift, weil
   die Node nach `detach` keine Callbacks mehr bekommt.
3. **`MetronomeClickEngine`** wird auf den Hot-Vertrag umgestellt (löst
   den Backlog-Punkt „Metronom dauerhaft heiß" gleich mit):
   - Node wird einmalig bei `prewarm()` attacht und bleibt es.
   - `start(tempo:phaseSeconds:)` tauscht nur noch den Renderer und setzt
     ein Aktiv-Flag; kein `engine.start()` mehr auf dem Transport-Pfad.
   - `stop()` löscht Flag + Renderer; Node rendert Stille.
   - Der bestehende blockierende Lock im Callback bleibt (Contention nur
     bei Start/Stop, kurz und selten — nicht schlechter als heute).

### Gain-Staging: bei der Konsolidierung bewusst unverändert

Master-Gain und `trackerMatchedOutputGain` bleiben pro Node im jeweiligen
Render-Callback (Playback: `activeMasterGain` + SoftClip; Audition:
`MasterGainRamp`). Die Summierung im geteilten Mixer blieb bei dieser Arbeit
additiv wie bisher die Summierung im Device; die damalige Balance wurde nicht
angefasst. Eine spätere Zentralisierung des Gain-Stagings bleibt ein eigener,
bench-pflichtiger Schritt.

**Nachtrag 2026-07-24:** Eine separate Host/OCS-Abnahme hat die Defaults auf
Master 2.0 / Wavetable 1.0 geändert. Vier phasengleiche voll ausgesteuerte
Rechteck-Wavetables und der komplette Referenzsong bestätigen denselben
Rohpegel auf Host und FS-UAE. Nach dem identischen +6,02-dB-Gain bleiben im
Referenzsong 2,1 dBTP Host- beziehungsweise 2,0 dBTP FS-UAE-Headroom; Details
stehen in
`Docs/ocs-host-playback-parity.md`.

### Verdrahtung in `PaulincheAppModel`

```swift
private let audioHost = AudioEngineHost()
private lazy var playbackEngine = RealtimePlaybackEngine(host: audioHost)
// … dito für die drei InstrumentAuditionEngines und das Metronom
```

Der bestehende Prewarm-Block ruft zusätzlich `audioHost.prewarm()` und
`metronomeEngine.prewarm()`.

## Schritte

1. `AudioEngineHost.swift` anlegen (inkl. Observer-Umzug).
2. `RealtimePlaybackEngine` auf Host umstellen; Observer entfernen.
3. `InstrumentAuditionEngine` auf Host umstellen (`prepareIfNeededLocked`,
   `stop()`, `prewarm`).
4. `MetronomeClickEngine` auf Hot-Vertrag + Host umstellen.
5. `PaulincheAppModel` verdrahten (ein Host, fünf Klienten, Prewarm).
6. Build + kompletter Testlauf.
7. `AUDIO_ENGINE_BACKLOG.md` aktualisieren (Konsolidierung, Metronom und
   Config-Change-Parität nach „KÜRZLICH ERLEDIGT"; Ist-Stand-Tabelle).

## Risiken & Abnahme

- **Regressionsrisiko Playback:** minimal gehalten — Render-Callback und
  Transport-Logik unverändert, nur Engine-Ownership wandert.
  Abnahme: Song abspielen, pausieren, resumen, Loop, Count-in.
- **Audition parallel zu Playback** (Keybed während Song läuft): war
  schon immer gleichzeitig hörbar (Device mischte die Engines), jetzt
  mischt der Mixer — Lautstärkeverhältnis identisch, kurz gegenhören.
- **Gerätewechsel** (Kopfhörer ein/aus) während Playback und während
  Preview: Host-Observer muss alle Pfade wiederbeleben.
- **Metronom-Timing:** Count-in startet jetzt ohne Engine-Cold-Start —
  erster Click darf nicht mehr verschluckt werden (das war der Sinn).
