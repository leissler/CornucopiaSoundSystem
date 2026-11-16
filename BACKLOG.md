# Backlog

Offene Ideen/Entscheidungen, die noch reifen müssen. Kein fester Zeitplan.

Umgesetzte Pläne (`*_PLAN.md`), auf die hier verwiesen wird, liegen nur noch
im archivierten Paulinche-Repo.

Audio-Engine-Architektur, -Lifecycle und -Realtime-Qualität haben ein eigenes
Backlog: `AUDIO_ENGINE_BACKLOG.md`. Dort ist auch eine konsolidierte Übersicht
aller audio-relevanten Einträge dieser Datei verlinkt.

## KÜRZLICH ERLEDIGT

### Implementiert: Gemeinsame Instrumentfarben in App und Hardware (2026-07-18)

Instrumente besitzen jetzt optional eine persistente, undo-fähig editierbare
Farbe aus den 16 hardwaregetreuen Farbtönen. Alte Songs und importierte
Instrumente verwenden weiterhin den stabilen, indexbasierten Fallback. Die
Instrumentenliste zeigt einen vertikalen Farbstreifen; der Editor ein größeres,
anklickbares Farbfeld samt Auswahl und Rückkehr zu „Automatic“. App, MK2 Light
Guide, MK3 A–H-Shortcuts und Play-Feedback lesen dieselbe semantische Farbe;
Helligkeit bleibt reiner Auswahl-/Aktivitätszustand.

### Implementiert: MUTE/SOLO im Arranger-Hardwaremodus deaktiviert (2026-07-18)

SCENE/Arranger konsumiert MUTE- und SOLO-Eingaben jetzt ohne unsichtbare
Channel-Änderung. In der Pattern-Szene funktionieren dieselben Hardwaretasten
weiterhin unverändert; ein Regressionstest deckt den Szenenwechsel ab.

### Implementiert: Master Gain steuert alle App-Audition- und Preview-Pfade (2026-07-15)

Master Gain ist in der macOS-App jetzt die letzte gemeinsame Lautstärkeinstanz
vor dem Audio-Ausgang. Er wirkt unmittelbar und mit kurzer Rampe auf
Song-Playback, Tracker-/MIDI-Audition, Instrument-Editor-Preview,
Instrument-Library-Preview, Sample-Import-Preview und Audio-Unit-Preview.
Das relative Headroom- und Instrument-Leveling der einzelnen Engines bleibt
unverändert; der Master-Faktor wird danach genau einmal angewendet. Engine- und
Preview-Tests sichern Weitergabe, Begrenzung und Umrechnung ab.

Der Audio Slice Editor ist bewusst ausgenommen: Er beurteilt bereits
gemastertes Quellmaterial und spielt es deshalb unverändert mit Unity Gain ab.

### Implementiert: Zahl und Einheit in der App immer untrennbar setzen (2026-07-15)

In der macOS-App steht zwischen Kardinalzahl und zugehöriger Einheit jetzt
zentral formatiert ein schmales geschütztes Leerzeichen `U+202F`, also
beispielsweise `+17 dB`, `120 BPM`, `80 %`, `24 V` oder `3,5 mm`. Der App-UI-
Audit umfasst dynamische Labels, Accessibility-Texte, Menüs, Dialoge und
user-facing Dokumentation; ein Quelltexttest verhindert neue umbrechbare
Zahl-Einheit-Paare.

**Scope:** Die MK2-/Hardware-Projektion ist bewusst ausgenommen und bekommt
einen separaten Pass. Dort brauchen die Monospace-Atlas-Fonts und festen
Pixel-Layouts eine eigene Regel; ein schmales geschütztes Leerzeichen ist nicht
automatisch die richtige Darstellung.

## SOFORT (nächster Remote-Control-Schritt)

### Tonart-/Skalenmetadaten für Pattern-Edit und MK2 Light Guide

Der neue Row-Inspector auf dem rechten Edit-OLED erklärt die tatsächlich
gesetzten Instrument-, Lautstärke- und Effektwerte. Als nächster musikalischer
Kontext soll er zusätzlich die zur Songtonart beziehungsweise aktiven Skala
passenden Noten zeigen; dieselbe Information soll den MK2 Light Guide speisen.

**Vorbedingung:** Paulinche braucht dafür zuerst explizite, persistente
Songmetadaten für Grundton und Skala sowie eine klare Semantik für
Tonartwechsel innerhalb eines Songs. Bis dahin wird keine Skala aus den
vorhandenen Noten geraten: Eine scheinbar intelligente, aber falsche
Light-Guide-Belegung wäre beim Einspielen überraschender als gar keine.

**Spätere gemeinsame Nutzung:** Pattern-Edit-Inspector, `SCALE EDIT`,
Noteneingabe/Einrastung und Light Guide müssen dieselbe zentrale
Skalenprojektion verwenden. Die aktuelle Note bleibt als eigener Akzent
sichtbar; Skalentöne bilden den Hintergrund und Grundton/Akkordtöne brauchen
eine klar unterscheidbare Farbhierarchie.

### Mode Cycle + Mode HUD für Mehrzustands-Modustasten

**Begriff (Entscheidung 2026-07-19):** Nicht `Multi-Toggle` als Produkt- oder
API-Begriff verwenden. Ein Toggle ist üblicherweise binär; „multi“ könnte
außerdem mehrere gleichzeitig aktive Optionen bedeuten. Der präzisere
Arbeitsbegriff ist `Mode Cycle`, auf Deutsch „Mehrzustands-Modustaste“ oder in
der sichtbaren UI einfach „Modustaste“. Die temporäre Hardwareanzeige heißt
`Mode HUD` beziehungsweise „Modus-Overlay“ statt Popover, weil sie auf dem OLED
keinen Anker oder Pfeil besitzt.

**Problem:** Eine Button-LED kann `off`, `dim`, `on` oder `blink` darstellen,
aber bei drei oder mehr semantischen Modi nicht eindeutig vermitteln, welcher
Zustand gewählt ist. `LOOP` ist der erste sichtbare Fall; weitere Pad-,
Audition-, Scale-, Meter- oder Browser-Modi werden dasselbe Problem bekommen.
Die LED bleibt ein schneller Hinweis auf Verfügbarkeit beziehungsweise
Aktivität, das Mode HUD ist die autoritative Rückmeldung zur konkreten Wahl.

**A - Mode-Cycle-Aktion:** Die Command-/Surface-Schicht soll eine geordnete,
endliche Menge diskreter Modi als eine gemeinsame Aktion modellieren. Ein
Button Down schaltet genau einmal auf den nächsten Zustand und läuft am Ende
zyklisch zum ersten zurück; Halten erzeugt ohne ausdrücklich konfigurierte
Repeat-Semantik keine weiteren Wechsel. Modus-ID, Reihenfolge, aktueller Wert,
kurzer Anzeigename und optional Farbe/Icon stammen aus derselben semantischen
Projektion. Hardwarecallback, LED-Projektion, App-Menü und sichtbare App-UI
dürfen keinen eigenen Modusindex führen. Binäre Toggles können das HUD
optional ebenfalls verwenden, bleiben im Datenmodell aber echte Toggles.

**B - Mode HUD:** Nach erfolgreichem Button Down wird der nun aktive Modus als
temporäre Ebene über dem Content-Bereich genau eines Displays gerendert.
Header/Footer und dauerhafte Szene bleiben darunter erhalten; das Overlay
kann den Content mit einem Scrim abdunkeln, muss aber nach dem Ausblenden den
aktuellen, inzwischen eventuell weitergelaufenen Content zeigen und darf
keinen alten Frame zurückkopieren.

- Ziel ist konfigurierbar; Default ist das linke Display der auslösenden
  Surface. Rechts oder später ein konkretes Display einer Vier-Display-
  Konfiguration muss ohne neue Sonder-API wählbar sein. Fehlt das gewünschte
  Display, fällt die Projektion auf das erste verfügbare zurück.
- Das HUD zeigt mindestens Funktionsname, gewählten Modus und Position in der
  Menge (`2/3`). Bei drei oder wenigen kurzen Optionen ist eine kompakte Liste
  aller Zustände mit klar markierter Auswahl vorzuziehen; bei vielen Modi
  reichen aktueller Wert plus `n/m`.
- Zwei Lebensdauer-Policies sind first-class und pro Binding wählbar:
  `whilePressed` bleibt exakt von Button Down bis zum korrespondierenden
  Button Up sichtbar; `timed(1.0 s)` bleibt eine Sekunde ab Button Down stehen,
  auch wenn vorher losgelassen wird. Empfohlener Cycle-Default ist
  `timed(1.0 s)`, weil ein kurzer Tap sonst nur ein kaum sichtbares Aufblitzen
  erzeugt.
- Weitere Down-Ereignisse derselben Modustaste aktualisieren das bestehende HUD
  sofort und starten dessen Ein-Sekunden-Frist neu. Ein anderes Mode HUD
  ersetzt das alte, statt Overlays oder Timer zu stapeln. Eine Generation-
  beziehungsweise Token-Semantik verhindert, dass ein abgelaufener älterer
  Timer eine neuere Anzeige ausblendet.
- `whilePressed` braucht echte, quellenbezogene Press-/Release-Paare. Release
  von Surface B darf ein auf Surface A geöffnetes HUD nicht schließen. Bei
  gleichzeitigem KONTROL-/MASCHINE-Betrieb erscheint das transiente HUD
  standardmäßig nur auf der auslösenden Surface; der gewählte semantische
  Modus und seine Lampen werden dagegen auf allen Surfaces aktualisiert.
- Nur das betroffene Display darf durch das HUD dirty werden. Timer und
  Darstellung laufen außerhalb von Audio- und MIDI-Hotpaths; bestehendes
  Display-Diffing und Latest-wins-Koaleszierung bleiben wirksam.

**Architekturgrenze:** Paulinche besitzt Modus, Command und Produkttexte. Der
hardwareunabhängige Control-Surface-Port transportiert eine semantische
Mode-Cycle-/HUD-Beschreibung. CompleteControl/Kit2 besitzt die generische
Overlay-Darstellung, Displayauswahl sowie press-, release- und zeitgebundene
Lebensdauer, aber keine Paulinche-Moduslogik. Für `whilePressed` muss der
Adapter neben dem heute meist verwendeten Press auch den passenden Release
bis zum Overlay-Controller führen.

**Erste Anwendung:** `LOOP` auf Off/Pattern/Song umstellen und damit sowohl
Cycle als auch HUD end-to-end beweisen. Danach den dreistufigen KONTROL
`KEY MODE` (Polyphonic/Monophonic/Arpeggio) und den MASCHINE-Pad-Modus auf
dieselbe Anzeige heben. So entsteht eine konsistente Hardware-Rückmeldung,
statt pro Taste eigene Statusmeldungen zu bauen.

**Abnahmekriterien:**

- Drei aufeinanderfolgende LOOP-Presses wählen deterministisch alle drei Modi
  und kehren zum Ausgangszustand zurück; Command, Menü, App und beide
  Hardwarefamilien zeigen denselben Wert.
- `whilePressed` endet ausschließlich mit dem zur Quelle gehörenden Release;
  `timed(1.0 s)` bleibt bei kurzem Tap sichtbar und verschwindet nach einer
  Sekunde. Wiederholtes Cycling hinterlässt keine verfrühten Timer.
- Linkes Display ist der Default, ein Binding kann rechts wählen, und eine
  Surface mit fehlendem Zielbildschirm fällt definiert zurück.
- Nach dem Ausblenden erscheint die zwischenzeitlich aktualisierte Szene ohne
  Full-Screen-Flackern oder veralteten Frame. Das andere Display bleibt
  byte-identisch.
- Unit-/Snapshot-Tests decken Cycle-Reihenfolge, beide Lifetime-Policies,
  Timer-Generationen, Display-Fallback und Surface-Ownership ab; Widget Lab
  demonstriert mindestens je ein drei- und vierstufiges Mode Cycle vor dem
  Hardware-Smoke auf KONTROL und MASCHINE.

### Kurze transiente Statusmeldungen als gemeinsames App-/Hardware-Toast

**Problem:** Kurze Bestätigungen wie Moduswechsel, Kopieren, Einfügen oder
temporäre Warnungen landen heute entweder nur in der App-Statuszeile oder in
featureeigenen Announcement-States mit eigenen Tasks. Auf der Hardware fehlen
sie dadurch, konkurrierende Meldungen löschen sich zufällig, und jede neue
Funktion erfindet Timing und Darstellung erneut.

**Zielbild:** Paulinche bekommt einen zentralen, nicht interaktiven
`Transient Status`-Kanal. In der App erscheint er als kurzer überlappender
Toast; auf KONTROL und MASCHINE als elegante, deutlich weniger prominente
Overlay-Variante des interaktiven Popup/Popover. Der aktuelle Screen bleibt
erkennbar, alle Eingaben bleiben aktiv und nach Ablauf wird stets die aktuelle
Szene sichtbar — kein zwischengespeicherter alter Frame.

**Semantik und Architektur:**

- Eine Meldung trägt semantische ID, kurzen Titel/Text, Priorität, optionale
  Quell-Surface und eine zentrale Lebensdauer. Wiederholungen werden
  koalesziert; Aktualisieren verlängert die Frist per Generation/Token, sodass
  alte Timer keine neuere Meldung ausblenden.
- Gleichzeitig eintreffende Meldungen werden nicht blind überschrieben: kurze
  Bestätigungen dürfen in einer kleinen begrenzten Queue warten, gleiche
  Meldungen verschmelzen, und Warnungen können Routinebestätigungen ersetzen.
  Es gibt weder eine unbeschränkte Schlange noch gestapelte Bildschirmkarten.
- AppModel/Command-Schicht erzeugt den Inhalt. Der hardwareunabhängige
  Surface-Port projiziert genau dieselbe aktive Meldung; CompleteControl/Kit2
  besitzt nur Layout, Scrim, Display-Fallback und Rendering für beide
  Hardwarefamilien. Audio- und MIDI-Hotpaths bleiben frei von Timern und UI.
- Das bestehende `Mode HUD` ist eine reichhaltigere Spezialisierung desselben
  Overlay-Controllers. `performancePadModeAnnouncement` und künftige
  Einzellösungen werden nach dem End-to-end-Proof darauf migriert.

**Abnahme:** Deterministische Tests decken Priorität, Queue-Grenze,
Koaleszierung, Timer-Generationen und Surface-Ownership ab. App, KONTROL und
MASCHINE zeigen dieselbe Testsequenz ohne Eingabeblockade, Display-Flackern
oder Verlust zwischenzeitlicher Szenenupdates.

### Implementiert: MASCHINE MK3 Drum-Kit-Pad-Modus (2026-07-19)

**Status:** Die erste Stufe ist umgesetzt. `PAD MODE` schaltet zwischen
`Mono Chromatic` und `Drum Kit`; `SHIFT` + `PAD MODE` erreicht den seltenen
`Poly Chromatic`-Modus. Slots 1-16 sind fest den Pads 1-16 zugeordnet.
Sample-Instrumente spielen ihre Root Note, Wavetables den zentralen C-4-
Fallback. Der Modus wird als Workflow-Präferenz gespeichert und eine
einsekündige Hardware-Statusmeldung bestätigt jeden Wechsel.

CompleteControl liefert physische Pad-Identität und kalibrierte Strike
Velocity typisiert bis Paulinche. Step- und Realtime-Record schreiben Note und
expliziten Instrument-Slot gemeinsam; getrennte Voice-IDs verhindern
Kollisionen bei identischen Root Notes. Im Drum Kit tragen belegte Idle-Pads
ihre Instrumentfarbe und werden beim Hit velocity-abhängig heller. In beiden
chromatischen Modi sind die Pads im Idle dunkel und blitzen beim Anschlag in
der Farbe des aktuellen Einspiel-Instruments auf. Poly Pressure bleibt wie im
allgemeinen MK3-Backlog separat ausstehend; die echte Hardware-Abnahme für
Feel, Druck und Farben ist ebenfalls noch offen.

**Ziel:** Die 16 Pads sollen neben dem bestehenden chromatischen Modus einen
zweiten Modus bekommen, in dem jedes Pad ein anderes Paulinche-Instrument auf
seiner natürlichen Abspielnote auslöst. Damit wird die MASCHINE MK3 zu einem
direkten Drum-/One-Shot-Rack: Pad 1 spielt Instrument-Slot 1, Pad 2 Slot 2 und
so weiter bis Pad 16/Slot 16, ohne vor jedem Schlag das ausgewählte
Instrument wechseln zu müssen.

**Modi:**

- `Mono Chromatic`: Standard. Alle Pads spielen verschiedene Noten des aktuell
  ausgewählten Instruments mit monophoner Last-Note-Priorität.
- `Drum Kit`: Jedes Pad spielt genau ein Instrument. Bei
  Sample-Instrumenten ist die Note `SampleInstrument.rootNote`; Wavetables
  verwenden dieselbe zentrale natürliche Audition-Note wie die App (aktuell
  C-4). Diese Auflösung darf nicht separat im Hardwareadapter nachgebaut
  werden.
- `Poly Chromatic`: seltene chromatische Mehrstimmigkeit, erreichbar über
  `SHIFT` + `PAD MODE`.

Der Modus ist eine Controller-/Workflow-Präferenz, keine Eigenschaft des
Songs. Die physische Belegung ist `PAD MODE` für den normalen Wechsel und
`SHIFT` + `PAD MODE` für Polyphonic. KONTROL `KEY MODE` schaltet unabhängig
zwischen Polyphonic, Monophonic und Arpeggio; CompleteControl modelliert beide
Tasten deshalb getrennt.
Ein Moduswechsel sendet für alle noch gehaltenen Pads zuerst saubere Note
Offs oder wird bis zu deren Release aufgeschoben - niemals Stimmen hängen
lassen oder ein Release unter der neuen Belegung auflösen.

**Zuständigkeit und Ereignismodell:** CompleteControl bleibt songunabhängig.
Kit2 liefert Pad-Index, Phase, Strike Velocity, Druck und Timestamp; erst die
Paulinche-Eingabeschicht löst den Index gegen den aktuellen Instrument-Slot und die
natürliche Note auf. Der heutige frühe Weg über statische MIDI-Noten
`36...51` reicht für diesen Modus nicht, weil dabei die Instrumentidentität
verloren geht.

Ein Pad-Down erfasst `InstrumentID`, Slot, Note und Voice-/Pad-Quelle für die
gesamte Haltedauer. Pad-Up und polyphoner Druck müssen genau diese Stimme
adressieren, auch wenn währenddessen Instrumentauswahl, Slot-Reihenfolge,
Pad-Modus oder aktive Szene wechseln. Das Spielen eines Pads wählt das
Instrument im Editor nicht automatisch aus; sonst würden Drum-Fills den
sichtbaren Fokus bei jedem Schlag umschalten. Ein kurzer Hardware-Overlay mit
Slot, Name und Note ist dagegen sinnvoll.

**Aufnahmeverhalten:**

- Ohne Record wird das Zielinstrument nur auditioniert.
- Bei Step Record schreibt ein Pad-Hit Note und Instrument-Slot gemeinsam in
  die aktuelle Pattern-Zelle und rückt mit der normalen Step-Size weiter.
- Bei Realtime Record schreibt jeder Pad-Hit das zugehörige Instrument und
  seine natürliche Note an die laufende Position. Das global ausgewählte
  Instrument darf diese explizite Pad-Zuordnung nicht überschreiben.
- Fixed Velocity, Strike Velocity, polyphoner Druck, Count-in und die
  bestehenden Record-Gates gelten in beiden Pad-Modi unverändert.

**Hardwareprojektion:** Die 4x4-Pad-Matrix folgt exakt der physischen
MASCHINE-Anordnung. Belegte Pads tragen die zentrale Farbe ihres Instruments,
leuchten beim Anschlag heller und können Druck über Intensität darstellen;
leere Slots bleiben dunkel und sind stille No-ops. Display und Statuszeile
zeigen Modus, Slots 1-16, gekürzte Instrumentnamen und die jeweilige
Trigger-Note. Pad-Farbe, Displaylabel und tatsächliches Binding müssen aus
derselben Projektion stammen.

**Scope für die erste Stufe:** Feste Slots 1-16, keine Pad-Banken und kein
frei programmierbares Mapping. Banking für Songs mit mehr Instrumenten kann
später über eine explizite 16er-Bank folgen, sobald der feste Modus sich am
echten Drum-Workflow bewährt hat.

**Abnahmekriterien:**

- Pads 1 und 16 treffen in physischer Panel-Reihenfolge sicher die Slots 1
  und 16; leere oder nicht vorhandene Slots bleiben still.
- Samples spielen auf ihrer gespeicherten Root Note ohne Pitch-Shift;
  Wavetables nutzen den zentralen C-4-Fallback.
- Gleichzeitige Pads können verschiedene Instrumente mit eigener Velocity
  und eigenem polyphonen Druck halten und unabhängig loslassen.
- Modus-, Szenen-, Auswahl- und Instrumentlistenwechsel während gehaltener
  Pads erzeugen weder falsche Note Offs noch hängende Stimmen.
- Step- und Realtime-Record schreiben die korrekte Kombination aus Note und
  Instrument; der Chromatic-Modus bleibt als Regression unverändert.
- Focused Tests decken Pad-Reihenfolge, Root-Note-Auflösung, leere Slots,
  Held-Pad-Capture, Moduswechsel und beide Aufnahmewege ab; ein echter MK3-
  Smoke prüft Velocity, Druck, Farben, Displayzuordnung und Release-Verhalten.

### MASCHINE MK3: aufgedruckte SHIFT-Pad-Aktionen nutzen

**Grundsatzentscheidung:** Die auf den MK3-Pads aufgedruckte SHIFT-Ebene ist
ein Hardwarevertrag und soll in Paulinche respektiert werden. Sie wird weder
ignoriert noch mit fachfremden Funktionen überschrieben. Aktiviert werden
aber nur Aktionen, für die Paulinche eine semantisch ehrliche, zentral
geroutete Command-Bedeutung besitzt; noch nicht unterstützte Aktionen bleiben
unbelegt und werden auf der Hardware als nicht verfügbar gezeigt.

Die physische 4x4-Anordnung bleibt maßgeblich:

| Pads | Aufdruck | Paulinche-Semantik |
| --- | --- | --- |
| 13-16 | Semitone -, Semitone +, Octave -, Octave + | Ausgewählte Noten beziehungsweise die fokussierte Note transponieren; eine Audition-Basisnote nur ändern, wenn der aktuelle Fokus dies eindeutig vorgibt. |
| 9-12 | Clear, Clear Auto, Copy, Paste | Auswahl oder fokussierte Zelle löschen; Automation nur bei vorhandenem Automationsmodell löschen; Copy/Paste über die zentrale, kontextsensitive Zwischenablage. |
| 5-8 | Quantize, Quantize 50%, Nudge left, Nudge right | Erst mit echter unquantisierter Aufnahme, Quantisierungsstärke und Event-/Microtiming-Verschiebung aktivieren; Nudge ist kein Ersatz für Cursorbewegung. |
| 1-4 | Undo, Redo, Step Undo, Step Redo | Globales Undo/Redo sofort nutzen; Step Undo/Redo erst mit einer klar abgegrenzten Step-Historie aktivieren und nicht bloß globales Undo duplizieren. |

**Gesten- und Voice-Ownership:** SHIFT muss bereits gehalten sein, bevor ein
Pad-Down als Shortcut interpretiert wird. Wird SHIFT erst nach einem bereits
spielenden Pad gedrückt, bleibt dieses Pad bis zu seinem Release eine Note.
Die Geste darf nicht rückwirkend umgedeutet werden. Ein als SHIFT-Aktion
erfasstes Pad unterdrückt für diese Haltedauer Note-On, Note-Off, Audition und
polyphonen Druck; Press und Release bleiben an dieselbe Surface-Quelle und
dieselbe aufgelöste Aktion gebunden.

**Feedback:** Solange SHIFT gehalten wird, leuchten verfügbare Aktionen
gedimmt, nicht verfügbare bleiben dunkel und die gedrückte Aktion leuchtet
hell. Das rechte MK3-Display zeigt temporär eine 4x4-Aktionsübersicht in
derselben Orientierung wie die Pads, einschließlich Verfügbarkeit und
gegebenenfalls Kontextziel. Dafür die gemeinsame Mode-/HUD-Overlay-
Infrastruktur verwenden; das rechte Display ist hier bewusst sinnvoller als
deren linker Default, weil es direkt über der Pad-Matrix liegt. Pad-Licht,
Displaytext, Verfügbarkeit und tatsächliches Command-Binding müssen aus
derselben Projektion stammen.

**Architekturgrenze:** Alle Aktionen sind normale Paulinche-Commands und
laufen durch Command Registry, Focus Routing, Undo und Menüvalidierung. Der
MASCHINE-Adapter liefert nur die aufgedruckte physische Geste und den
Surface-Kontext; CompleteControl, USB-Reportdecoder und statische
Gerätemappings bleiben produkt- und songunabhängig. KONTROL darf dieselben
Commands über eigene, passende Bedienelemente anbieten, ohne die physische
SHIFT-Pad-Geste künstlich nachzubauen.

**Einführungsreihenfolge:** Zuerst Undo, Redo, Copy, Paste, Clear sowie
Semitone-/Octave-Transposition anschließen. Clear Auto, Quantize,
Quantize 50%, Nudge und Step Undo/Redo folgen jeweils erst zusammen mit dem
zugrunde liegenden Produktmodell. Eine fehlende Funktion ist ein sichtbarer,
stiller No-op und kein Alias auf eine nur ähnlich klingende Aktion.

**Abnahmekriterien:**

- SHIFT vor Pad-Down löst genau einen validierten Command und keine Note aus;
  Pad vor SHIFT behält dagegen seine ursprüngliche Stimme bis zum korrekten
  Release.
- Nicht verfügbare Aktionen senden keinen Command, bleiben dunkel und werden
  im Display als deaktiviert projiziert.
- Mapping, Pad-Farben und 4x4-Overlay stammen aus einer gemeinsamen
  Command-Projektion und folgen Focus-, Selection- und Undo-Semantik.
- Focused Tests decken Gestenreihenfolge, Held-Pad-Capture, fehlende Commands,
  Undo/Redo, Copy/Paste, Clear und Transposition ab; Snapshot- und echter
  MK3-Smoke prüfen Pad-Reihenfolge, Lampen und Display-Overlay.
- KONTROL und MASCHINE erreichen für gemeinsam unterstützte Aktionen dieselben
  Command-IDs, behalten aber ihre jeweils hardwaregerechten Bindings.

### Pattern-Lanes müssen die Wavetable-Hüllkurve und natürliche Notendauer auswerten

**Verifiziert am laufenden Showcase (2026-07-17):** In Pattern 0 beginnt auf
CH4 bei Row `00` die Wavetable-Kick aus Slot `07`. Ihre Amp Envelope ist
`Attack 0`, `Decay 0,22 s`, `Sustain 0`; sie sollte bei Tempo 125 und Speed
6–7 nur ungefähr zwei Rows ausschlagen. In der App laufen jedoch sowohl die
violette vertikale Waveform-Lane als auch die blau gestrichelte
Note-Duration-Lane weit über Row `1B` hinaus nahezu unverändert weiter.

**Bestätigte Ursache:**

- `PatternWaveformLaneAnalyzer` rendert jedes Wavetable-Instrument als
  konstantes Dauersignal mit einem pauschalen Level von `0.42 × Row-Volume`
  bis zur nächsten Note oder bis Pattern-Ende. Amp Envelope, Instrument-Level
  und der tatsächliche Lautstärkeverlauf gehen nicht ein.
- `PatternGhostFlagAnalyzer` setzt für jedes Wavetable `naturalEndRow = nil`
  und behandelt es unabhängig von der Hüllkurve als
  `loopContinuesPastPattern`.
- Beide Analyzer rechnen momentan mit einer einzigen Row-Dauer aus Tempo und
  Speed. Ein aktives Groove-Muster mit wechselnden Ticks pro Row wird bei der
  Abbildung von Sekunden auf Rows nicht berücksichtigt.

**Handlungsanweisung:** Einen gemeinsamen, Core-seitigen
Wavetable-Voice-Lifetime-/Envelope-Projektor bauen und von beiden Analyzern
verwenden; keine zweite, leicht abweichende ADSR-Heuristik pro Lane.

- Bei aktivierter Amp Envelope und `Sustain == 0` endet die sichtbare Note
  natürlich nach Attack + Decay. Die Waveform-Lane sampelt
  `heldLevel(at:)` pro Bucket und lässt die Energie sichtbar abfallen.
- Bei `Sustain > 0` oder deaktivierter Envelope bleibt die Note bis zum
  nächsten Retrigger/Cut beziehungsweise Pattern-Ende aktiv. Release darf
  erst ab einem tatsächlich modellierten Gate-Off beginnen.
- Für die visuelle Amplitude außerdem Row-Volume, Wavetable-Output-Level und
  das gemeinsame Wavetable-Headroom berücksichtigen; optionale Tremolo-
  Modulation kann danach denselben Projektor erweitern.
- Sekunden müssen entlang des realen Row-Streams über
  `PlaybackTiming.effectiveTicksPerRow` inklusive Groove auf Rows/Buckets
  abgebildet werden.
- Regressionstests mindestens für Kick (`Sustain 0`), kurze Hat, gehaltenen
  Bass (`Sustain > 0`), deaktivierte Envelope, späteren Retrigger und Groove
  6–7 ergänzen. Waveform- und Duration-Lane müssen dabei denselben Endpunkt
  ausweisen.

### Observation-Bridge zur Surface

Der Kit2-DSL-Review (`CompleteControl/Docs/DSL-Standardization-Review.md`)
ist abgearbeitet — Encoder-Touch-Highlight als DSL-Default, Value-Cell-Icons,
`MK2Tag`/`MK2SelectionColumn`/`MK2StatusLineElement`/`MK2SeparatorElement`,
die Renderer auf den Standardformen und das `ControlLampName`-Enum sind
geliefert; offen bleiben nur das Tracker-Grid-/Minimap-Widget (C1) und
Kit-interne Helfer-Konsolidierung (D1).

**Phasen 1+2 implementiert (2026-07-22, siehe `OBSERVATION_BRIDGE_PLAN.md`):**
`SurfaceProjectionScheduler` (PaulincheControl, 7 Unit-Tests: Burst-
Koaleszierung ohne willSet-Falle, Trailing-Edge, Untracked-Isolation,
`flushNow`, atomare Pending-Sicht) treibt `performProjectionRefresh` als
tracked Render; Scene-Equality-Gate mit Cache-Invalidierung bei
Attach/About; Messstrecken `ProjectionBridgeLatency`/`ProjectionBridgePass`/
`ProjectionEqualitySkip`/`ProjectionBridgeMiss` über die `--perf-*`-Schalter.
Zehn nachweislich UI-only erreichbare Sites sind auf den Messfühler
`noteProjectionChanged()` umgestellt (loggt `BRIDGE MISS` laut und rendert
zur Sicherheit selbst); alle Hardware-erreichbaren Sites bleiben synchron —
das ist die Latenzgarantie. Wichtig gewordene Detailfalle, im Code
dokumentiert: Der Pass darf `surfaceFrame` nur schreiben, nie zurücklesen
(sonst Echo-Pass nach jedem Render). **Offen: Phase 3 (Bench-Beobachtung
der Fühler über den Parcours Playback+Encoder+Playhead, dann weitere
Batches) und Phase 4 (stille Fühler löschen).**

Ursprüngliche Entscheidung (2026-07-21): machen — als
Korrektheits-Refactoring, nicht als Performance-Feature.** Die Surface-Projektion läuft nur über manuelle
`refreshProjection()`-Aufrufe (inzwischen **69** Stück in `PaulincheAppModel`),
von denen erfahrungsgemäß welche fehlen — jüngstes Beispiel 2026-07-21: der
Preview-Playhead brauchte wieder einen manuellen Aufruf samt Kommentar „the
control surface has no observation bridge" (`startInstrumentPreviewPlayhead`).
Die Bug-Klasse wächst mit jedem Feature. Ziel: `@Observable`-State treibt die
Projektion wie eine SwiftUI-View — ein `withObservationTracking`-Bridge-Loop
statt 69 Erinnerungspflichten.

**Nicht verhandelbare Bausteine:**
1. **Leading-Edge-Throttle, nicht trailing:** sofort rendern, wenn kein
   Render aussteht; Folgeänderungen ins 16-ms-Fenster koaleszieren. Ein
   naiver Trailing-Koaleszierer addiert bis zu 16 ms Encoder→Display-Latenz
   — spürbar am Knopf. (`scheduleDeferredProjectionRefresh()` ist der
   punktuelle Vorläufer dieses Musters.)
2. **Scene-Equality-Gate vor dem DSL-Render:** Der Projektionskontext liest
   den `state`-Facade-Getter und beobachtet damit *alles* (inkl. Cursor) —
   die Bridge feuert also auch bei surface-irrelevanten Änderungen und würde
   ohne Gate *öfter* rendern als heute. `SurfaceScene` ist `Equatable`;
   letzte gerenderte Szene cachen, bei Gleichheit den ~7-ms-DSL-Render
   überspringen (Muster: `menuProjection`-Snapshot).

**Bekannte Fallen:**
- `withObservationTracking` ist one-shot: Re-Arm-Reihenfolge strikt „erst
  neu lesen, dann neu registrieren", sonst gehen Änderungen im Fenster
  zwischen Feuern und Re-Arm verloren.
- Nicht-observable Eingänge auditieren: alles, was
  `controlSurfaceProjectionContext()` zuliefert (`wavetableHardwarePage`,
  Verbindungszustand, `InstrumentPreviewState`, …), muss durch Observation
  sichtbar sein — was daran vorbei gelesen wird, aktualisiert nie.
- Ordnungs-Semantik: Teardown-Pfade rufen heute *synchron* an präzisen
  Stellen auf (z. B. `resetInstrumentPreviewUIState` garantiert den letzten
  Frame ohne Playhead; About-Guard in `performProjectionRefresh`). Diese
  Stellen brauchen bei asynchroner Bridge Sonderbehandlung oder einen
  synchronen Flush.

**Migration:** Bridge einführen, `refreshProjection()` als einzige Senke
behalten, manuelle Aufrufe batchweise löschen und per
`ControlSurfaceTrace`-Log auf verschluckte Updates prüfen. Keine lange
Koexistenz beider Mechanismen (Doppel-Render).

**Erwartung ehrlich benannt:** Latenz neutral (nur mit Leading-Edge),
Performance neutral bis leicht besser (Dedupe bei Bursts); der Gewinn ist
die Abschaffung der „vergessener Aufruf"-Bugklasse. **Abnahme-Benchmark:**
laufendes Playback + Encoder-Drehen + Preview-Playhead gleichzeitig —
flüssig, und im Trace fehlt kein Frame.

### Kit2: Compositing-Renderer mit fixen Hintergrundbildern

Idee: über beide OLEDs fixe Hintergrundbilder legen, alle Widgets darüber
zeichnen. **Performanz-Einschätzung (2026-07-11): für statische
Hintergründe nahezu gratis.**

- **CPU:** Jeder DSL-Build rendert den Frame ohnehin from scratch und
  beschreibt mit dem Start-Fill bereits alle 480×272 Pixel (~255 KB pro
  Screen). Ein Hintergrundbild macht daraus ein `memcpy` aus einem
  vorgehaltenen `MK2PixelImage`-Buffer — zweistellige Mikrosekunden,
  unsichtbar gegen die ~7 ms eines Voll-Renders. Der Splash macht das
  mit dem Panorama-Artwork über `MK2ImageElement` praktisch heute schon.
- **USB:** `PixelDisplayReconciler2` diffed zeilenweise und sendet nur
  das Dirty-Row-Band. Ein statischer Hintergrund geht genau einmal über
  USB (~255 KB/Screen ≈ 7–8 ms beim Szenenwechsel); danach fallen die
  unveränderten Bild-Pixel im Diff heraus — Widget-Änderungen erzeugen
  exakt dieselben Dirty-Bands wie heute. Null laufende Mehrkosten.
- **Echte Kosten (Korrektheit/Design, nicht Rechenzeit):**
  1. *Fake-Transparenz:* Rounded-Corner-Widgets (ValueCell,
     WaveformDisplay-Panel, GradientTileCache-Kacheln) zeichnen Eckpixel
     mit der angenommenen Chrome-Hintergrundfarbe statt echtem Alpha —
     über einem Bild gäbe das Eck-Artefakte. Fix: Ecken aus dem
     Ziel-Frame lesen; performanzneutral, aber Fleißarbeit über die
     Widget-Familie (gut kombinierbar mit der Kit-Hygiene D1 aus
     `CompleteControl/Docs/DSL-Standardization-Review.md`).
  2. *Textlesbarkeit:* FreeType-AA blendet korrekt gegen den Frame,
     aber Body-Text über strukturiertem Bild braucht praktisch einen
     Scrim/Abdunkelungsbereich — Design-, kein Rechenaufwand.
- **Empfohlene Form:** `background: MK2PixelImage`-Parameter an den
  DSL-Wurzeln (Full/Regular/DoubleScreen) statt eigenem Element — dann
  ist der memcpy-Startpunkt strukturell garantiert und die
  Reconciler-Semantik bleibt unberührt.
- **Festgelegt: KEINE animierten Hintergründe. Nie.** (Entscheidung
  2026-07-11.) Ein bewegter Hintergrund macht jeden Tick zum
  Full-Screen-Band (~255 KB/Screen/Tick, bei 60 Hz ≈ 30 MB/s für beide
  Screens — an der praktischen USB-2.0-Grenze) und kollabiert den
  Diff-Vorteil. Die Option ist bewusst ausgeschlossen, nicht vertagt.

## KOMPLETE KONTROL MK2 + MASCHINE MK3: gleichzeitiger Doppelbetrieb

**Zielbild:** Paulinche soll eine angeschlossene KOMPLETE KONTROL S-Series MK2
und eine MASCHINE MK3 gleichzeitig als einen zusammenhängenden Arbeitsplatz
nutzen. Beide Geräte bleiben eigenständige Control Surfaces mit eigener
Verbindung, Geräteeigenschaft, Eingabequelle und Ausgabe-Pipeline; Song,
Transport, Commands und Undo bleiben gemeinsam. Der Doppelbetrieb ist damit
kein Sonderpfad in SwiftUI und kein direktes USB-Wissen in Paulinche, sondern
eine Erweiterung der vorhandenen Port-/Adaptergrenze.

**Ist-Zustand (aktualisiert 2026-08-04): Transport- und Port-Grundlage
geliefert, Spiegelbetrieb läuft.** Zwei produktgebundene Daemons (`ccd
--product kontrol-mk2|maschine-mk3`, Sockets
`/var/run/kompletekontrol-libusb.sock` und
`/var/run/kompletekontrol-maschine.sock`, beide von CompleteControls
`install-daemon.sh` installiert) besitzen je genau ihr Gerät — auch über jeden
Reconnect. `MK2Surface2.Options.daemonSocketPath` pinnt jeden Adapter auf
seinen Endpunkt (keine Auto-Discovery). Paulinche verbindet beide über den
neuen `CompositeControlSurfacePort` (PaulincheControl): Projektionen, Meter,
Light Guide und ABOUT fan-outen an beide Adapter, Confirmations gehen an das
erste verbundene Mitglied, jede Eingabe trägt ihre `SurfaceID`
(`model.handle(event, from:)`), und das Status-Badge zeigt Fleet-Status. Mit
gesetztem `KK_DAEMON_SOCKET` (Simulator-Flows) bleibt alles Single-Surface;
`PAULINCHE_KONTROL_SOCKET`/`PAULINCHE_MASCHINE_SOCKET` überschreiben Endpunkte
explizit. Bench-verifiziert: vier Displays spiegeln die Paulinche-Szene auf
echter S61 MK2 + MASCHINE MK3. Details in `DUAL_SURFACE_PLAN.md`. Offen aus
Phase 1: Note-Ownership-Härtung pro Surface (AU-Studio-Pitch-Kollision),
Sleep-Wake-/Stress-Abnahme, Dual-Surface-Simulator-Harness. Erste
Ausfall-Evidenz (Bench 2026-08-04): `make daemon-restart DEVICE=maschine` bei
laufender App — die MASCHINE re-registriert und repliziert die Szene nach
ca. 10 s selbst, KONTROL läuft dabei ununterbrochen weiter; im
Reconnect-Fenster zeigt der Daemon seine Idle-Fläche mit registriertem
Client. Achtung bei Doppelstarts: zwei gleichzeitig laufende
Paulinche-Instanzen evicten sich wechselseitig auf beiden Daemons, bis die
alte Instanz beendet ist. Vier-OLED-Stresslauf (Bench 2026-08-04, 15 min
Loop-Playback + ~3500 synthetische MK2-Events über den Automation-Socket):
~13,8 min fehlerfrei — 0 `input delayed`-Diagnosen (>100 ms), beide Daemons
~2 % CPU, App-RSS konstant 264 MB; USB-Gleichzeitigkeit ist damit kein
Engpass. Der erste Lauf fand einen echten Client-Bug: Ein
KONTROL-`display blit timed out` kippte den Client in eine nicht
konvergierende Reconnect-Schleife mit unbegrenztem App-Speicherwachstum
(264 MB → >1,4 GB) — Daemons blieben gesund. Am selben Tag in
CompleteControl behoben (`MK2DisplayBlitWriter`: Blit-Acks auf eigener
Queue statt auf dem Input-Actor, größenskaliertes Ack-Budget,
Retry-Cooldown, Reconnect-Backoff) und mit identischem 15-min-Lauf
verifiziert: 0 Diagnosen, 0 Timeouts, App-RSS konstant 263-266 MB.
MK3-Pad-Input bleibt mangels nativer Gesten-Injektion auf echter Hardware
ein Hands-on-Punkt.

**Simulator-Voraussetzung erfüllt (2026-07-19):** CompleteControl besitzt jetzt
einen gemeinsamen, profilgesteuerten `KontrolSimulator` für KONTROL S61 MK2 und
MASCHINE MK3. Der MK3-Modus umfasst den versionierten Device-Handshake, native
Input-Reports, beide Displays, sämtliche unterstützten Bedienelemente, Lamps,
Touch Strip und Pads; beliebige unveränderte Clients können über den normalen
Simulator-Daemon damit arbeiten. Noch nicht erfüllt ist genau die für den
Doppelbetrieb benötigte Folgephase: Geräte-/Daemon-Sockets, Logs, Defaults und
Prozessbesitz sind weiterhin global. Phase 1 beginnt daher nicht mehr mit dem
Zeichnen eines MK3-Simulators, sondern mit instanzisolierten Endpunkten und dem
Dual-Surface-Harness.

### Phase 1 - semantischer Spiegelbetrieb

Beide Geräte zeigen dieselbe aktive Paulinche-Szene und führen dieselben
Commands aus. "Gleich" bedeutet dieselbe semantische Projektion, nicht
identische USB-Reports oder künstlich identische Hardware:

- Pattern, Instrument, Arranger, About, Status, Encoderwerte, Lamps und
  Transport werden an beide Adapter verteilt.
- Die bereits vorhandenen Geräteunterschiede bleiben beabsichtigt sichtbar:
  Die MK2 besitzt Keybed und Light Guide, die MASCHINE MK3 besitzt Pads und
  keinen Light Guide. Nicht unterstützte Ausgaben werden über Capabilities
  ausgelassen, nicht als Verbindungsfehler behandelt.
- Beide OLED-Paare rendern und diffen unabhängig. Ein langsamer oder neu
  verbindender Controller darf Eingabe und Ausgabe des anderen nicht
  blockieren.
- Buttons, Encoder, 4-D-Encoder, Touch Strip, Keybed und Pads münden weiterhin
  in dieselbe Command-/Input-Routing-Schicht. Keine Aktion darf nur im
  Callback eines bestimmten Geräts leben.
- Der sichtbare Verbindungsstatus wird zu einer Geräteliste beziehungsweise
  einem Fleet-Status (`2 verbunden`, `1 verbunden`, gerätespezifischer Fehler)
  statt einer irreführenden Capability-Vereinigung. `hasLightGuide + hasPads`
  beschreibt kein reales Einzelgerät.

**Empfohlene erste Transportarchitektur:** Zwei produktgebundene
`ccd`-Instanzen mit stabilen, getrennten Sockets betreiben - eine für die MK2,
eine für die MASCHINE MK3. Dazu `LibUSBDeviceSession.open(productID:)` auf die
vorhandene C-API führen und `MK2Surface2.Options` um einen expliziten
Daemon-Endpunkt ergänzen. Der bereits pro Socket geltende Daemon-Lock, das
existierende Wire-Protokoll und die komplette Reconnect-Logik können so pro
Gerät weiterverwendet werden. Diese Prozessisolation ist für exakt eine MK2
plus eine MK3 ein brauchbares Produktdesign, nicht nur ein Wegwerf-Prototyp.

Paulinche bekommt darüber einen `CompositeControlSurfacePort` beziehungsweise
einen kleinen Surface-Koordinator. Er besitzt zwei normale
`CompleteControlSurfaceAdapter`, verteilt jede Projektion und jedes
Playback-Overlay an beide und führt die Connection Streams zusammen. Direkte
CompleteControl-API-Verwendung bleibt auf diesen Adapterbereich begrenzt.

Jedes Eingabeereignis braucht spätestens hier eine stabile `SurfaceID` als
Herkunft. Das ist nicht nur Diagnosekomfort:

- Werden derselbe MIDI-Ton auf dem MK2-Keybed und einem MK3-Pad gehalten, darf
  das Note Off der einen Surface die andere Quelle nicht abschalten. Aktive
  Noten brauchen Ownership beziehungsweise Referenzzählung pro Surface und
  Note.
- Press/Release, Encoder-Touch, Hold und SHIFT-Zustand bleiben pro physischem
  Gerät gepaart. Ein Release auf Gerät B darf keinen Press auf Gerät A
  abschließen.
- Für konkurrierende Navigation und Parameterfokussierung gilt zunächst
  deterministisch "letzte bewusste Eingabe gewinnt". Die Quelle wird in der
  Diagnose sichtbar, damit überraschende Fokuswechsel nachvollziehbar sind.

Ein einzelner Multi-Device-`ccd` bleibt eine spätere Option, falls beliebig
viele Geräte oder mehrere Geräte derselben Familie unterstützt werden sollen.
Dann braucht das Wire-Protokoll eine `SurfaceID` in Device Info, Events,
Reports und Display Blits; auch Display Shadow, Output Queues, Reconnect und
Idle Surface werden pro Gerät. Für die erste MK2+MK3-Stufe würde dieser Umbau
unnötig viel gleichzeitig verändern. PID-Selektion reicht bei genau einem
Gerät je Familie; für mehrere gleichartige Geräte braucht es später eine
stabile Identität aus USB-Port-Pfad und, soweit verfügbar, Seriennummer.

**Phase-1-Abnahmekriterien:**

- Beide Geräte verbinden sich bei gemeinsamem App-Start automatisch und
  zeigen dieselbe Szene mit ihren nativen Capability-Unterschieden.
- Transport, Navigation, Editing, Encoder und Note-Eingabe funktionieren von
  beiden Geräten über dieselben Commands.
- Abziehen, Reconnect, Sleep/Wake oder Ausfall eines Geräts lässt das andere
  ohne Neuinitialisierung weiterarbeiten.
- Gleichzeitiges Halten derselben Note auf Keybed und Pad hat korrekte,
  quellenbezogene Note-On-/Note-Off-Semantik.
- Beim Stoppen stellt jede MK2 ihren Standalone-Zustand wieder her; jede MK3
  löscht nur ihre host-eigenen Lamps, Pads und Displays. Die MK3-Audio-, MIDI-
  und DFU-Interfaces bleiben unangetastet.
- Ein Hardware-Stresslauf mit vier OLEDs, beiden Input-Streams, Lamps, Light
  Guide und Pads zeigt keine wachsende Eingabelatenz. Displayarbeit bleibt pro
  Gerät hinter separaten State-/Display-Queues und ihren Reconciler-Caches.
- Ein Dual-Surface-Harness (zwei Simulator-/Fake-Daemon-Endpunkte) deckt
  Verbindung, Fan-out, Ereignisquelle und Ein-Gerät-Ausfall ohne reale
  Hardware ab; der abschließende Smoke läuft zusätzlich mit echter MK2+MK3.

### Phase 2 - komplementärer Vier-Display-Arbeitsplatz

Nach dem stabilen Spiegelbetrieb bekommen die Geräte unterschiedliche Rollen.
Die gemeinsame App-Szene bleibt die Quelle der Wahrheit, wird aber anhand von
`SurfaceRole`, Geräte-Capabilities und einer gerätelokalen Präsentationsseite
in zwei Display-Paare projiziert. Die MK2 ist standardmäßig das primäre
Tracker-/Keybed-Instrument, die MASCHINE MK3 die ergänzende Performance-,
Browser- und Detailoberfläche.

Erster konkreter Layoutvorschlag:

| Szene | KOMPLETE links | KOMPLETE rechts | MASCHINE links | MASCHINE rechts |
| --- | --- | --- | --- | --- |
| Pattern | Vollformatiges Tracker-Grid mit Playhead und Minimap | Aktuelle Row, Feldfokus und E5-E8-Werte | Vierkanal-Übersicht mit Aktivität, Metern, Mute/Solo und hörbaren Tails | Fokussiertes Instrument mit Waveform/Wavetable, Performance-Makros und Pad-Belegung |
| Instrument | Waveform-/Wavetable-Detail mit Region, Loop und Playhead | Primäre Parameterseite für die MK2-Encoder | Instrument-Slots, Browser-Kontext und 4x4-Pad-Matrix | Ergänzende Modulation-/Envelope-Seite für die MK3-Encoder |
| Arranger | Order-Tabelle und exakte Positionsnavigation | Aktuelle Position, Pattern-Details und Edit-Aktionen | Song-Übersicht mit Struktur-Minimap, Auswahl, Loop- und Record-Bereich | Vierkanal-Mixer, Meter, Transport- und Aufnahmestatus |
| Browser | Library-Liste und Auswahl | Preview-Waveform, Metadaten und Ladeziel | Instrument-/Sample-Favoriten auf den Pads | Filter, Tags, Audition und Import-/Replace-Aktionen |

Die Tabelle ist ein Ausgangspunkt, keine starre Pixel-Spezifikation. Für jede
Szene gelten jedoch folgende Produktregeln:

- Jeder Encoder zeigt auf dem Display seines eigenen Geräts unmittelbar, was
  er verändert. Keine Wertzelle darf optisch zu den Encodern der anderen
  Hardware gehören.
- Song, Transport, Pattern-Cursor, Instrumentauswahl und Undo sind global.
  Reine Darstellungsseite, Encoder-Touch und optional angeheftete Surface-Rolle
  dürfen lokal bleiben. Ein lokaler Page-Wechsel wird trotzdem als
  Surface-Command modelliert und nicht im USB-Callback versteckt.
- Phase 2 darf zwei verschiedene Parametergruppen gleichzeitig anbieten. Die
  Bindings adressieren deshalb semantische Parameter-IDs direkt und verlassen
  sich nicht implizit auf einen einzigen globalen Encoderfokus.
- Häufige Transportaktionen bleiben auf beiden Geräten. Spezialisierung darf
  keine grundlegende Bedienung entfernen, wenn nur eines der Geräte gerade
  erreichbar ist; jede Surface fällt allein auf eine vollständige
  Einzelgeräteprojektion zurück.
- MK3-Pads wechseln szenenabhängig zwischen Note-/Performance-Eingabe,
  Instrument-Slots, Pattern-/Order-Aktionen oder Channel-Funktionen. Display,
  Pad-Farbe und Command-Binding müssen immer aus derselben zentralen
  Projektion stammen.
- MK2-Light-Guide und MK3-Pad-Farben teilen Instrument-, Skalen- und
  Aktivitätssemantik, werden aber gerätenativ projiziert. Es gibt keine zweite
  Palette nur für den Doppelbetrieb.
- Meterballistik wird einmal in Paulinche berechnet und auf beide Geräte
  verteilt; kein Adapter bekommt eine eigene Attack-/Fall-Zeit.

**Bedienmodi:** Phase 1 liefert nur `Mirror`. Phase 2 ergänzt
`Complementary` als automatischen Standard, sobald beide Gerätetypen vorhanden
sind. Eine spätere manuelle Rollenwahl (`Tracker`, `Instrument`, `Mixer`,
`Browser`, `Performance`) ist sinnvoll, aber erst nach Bewährung der
automatischen Aufteilung; keine frei konfigurierbare Matrix vor dem ersten
echten Hardware-Workflow.

**Bewusst nicht Teil der ersten Umsetzung:** Umbenennung aller historisch
`MK2` genannten Kit2-Typen. `MK2Surface2` ist bereits der gemeinsame
Kompatibilitätsruntime. Eine neutrale öffentliche Fassade kann später ergänzt
werden, aber ein breiter Rename darf den Doppelbetrieb nicht blockieren oder
mit dessen funktionalen Änderungen vermischt werden.

## MK2-Funktionsbereichstaster: Zukunftsbelegung (erste Überlegung)

Stand 2026-07-10 belegt: Transport (PLAY/STOP/REC/LOOP/METRO), M/S,
PRESET ^/v (Instrument wählen), PAGE </> (Pattern duplizieren/anhängen),
CLEAR (Zelle löschen), **PATTERN → Tracker**, **PLUGIN → Instrument-Editor**
(View-Selektoren mit Radio-Lampen). Leitidee für den Rest: Die
View-Selektor-Familie folgt der nativen KK-Semantik; jede neue Szene
bekommt ihren Taster, Radio-Lampen zeigen die aktive Ansicht.

**View-Selektoren (Szenen):**
- **SCENE → Song/Arranger-Ansicht.** Order-Liste auf dem linken Display,
  Positions-Navigation und -Edit über Encoder; die naheliegendste dritte
  Szene. Der frühere MK2PaulincheSongRenderer wurde 2026-07-11 komplett
  entfernt (nicht standardkonform, u. a. Function-Bar unten) — die Szene
  startet frisch und DSL-first. **Vorbedingung erfüllt (2026-07-12):** die
  SelectionList-Spalten (`MK2SelectionColumn`, B3) sind geliefert; die
  Order-Tabelle kann direkt darauf aufsetzen (Muster im Widget-Lab-Demo
  „Selection & Browser" → Order-Table-Modus).
- **MIXER → Mixer-Szene.** Kanal-Level/Meter (Meter-Widget existiert in
  Kit2), M/S pro Kanal auf Softkeys, Instrument-Output-Level auf Encodern.
- **BROWSER → Sample-/Instrument-Library-Browser.** Die App-seitige
  Library in eine Selektions-Szene projizieren (SelectionView-Widgets
  existieren), Audition über Keybed, Laden in den nächsten freien Slot.
  Komplettiert die native Dreiteilung Browse/Edit/Mix.

**Funktions-Taster (kein Szenenwechsel):**
- **UNDO (+SHIFT=Redo) → globales Undo/Redo.** Im Instrument-Editor schon
  verdrahtet, im Tracker noch nicht — kleiner, lohnender Lückenschluss.
- **QUANTIZE → Aufnahme-Quantisierung.** Live-Recording auf Rows/Step
  quantisieren; passt 1:1 zum Aufdruck.
- **TEMPO → Tempo/Speed-Seite** auf den Encodern (BPM, Speed), ggf.
  Tap-Tempo per Mehrfachdruck.
- **ARP EDIT → Arpeggio-Helfer.** 0xy-Effekt-Generator aus gehaltenem
  Akkord — sehr tracker-affin, Aufdruck passt wörtlich.
- **SCALE EDIT → Scale-/Note-Entry-Hilfe** (Keybed-Einrastung auf Skala,
  Light-Guide zeigt Skala; Light-Guide-API existiert).
- **KEY MODE ist belegt:** Der Taster schaltet zyklisch zwischen Polyphonic,
  Monophonic (harter Retrigger) und Arpeggio. Ein späterer expliziter Wechsel
  zwischen Audition, Record und Step-Entry braucht deshalb einen anderen
  Taster oder eine eigene, klar sichtbare Eingabekontext-Semantik.
- **AUTO, INSTANCE, MIDI, SETUP:** vorerst frei lassen. Kandidaten:
  SETUP → Settings-Szene (Step-Size, Snap, Recording-Optionen),
  MIDI → MIDI-Monitor/Routing, INSTANCE → Song-Settings-Fenster.
  Nicht auf Vorrat belegen — erst wenn der Bereich existiert.

Reihenfolge-Vorschlag: UNDO im Tracker (sofort) → SCENE/Arranger →
MIXER → BROWSER; Funktions-Taster opportunistisch, wenn die jeweilige
Funktion app-seitig gebaut wird. Vorher den DSL-Review (siehe oben) —
jede dieser Belegungen braucht Binding + Lampe + Szene, genau die
Dreifach-Verdrahtung, die der Review vereinfachen soll.

## MK2 Wavetable-Editor (Instrument-Editor Phase 2)

**Erledigt am 2026-07-21.** Die folgende frühe Acht-Seiten-Skizze bleibt als
Entscheidungshistorie erhalten, ist aber technisch und inhaltlich überholt.
Umgesetzt sind neun Seiten, Encoder-Double-Touch-Defaults, F1-F8 als
Power/Init/Random- und Schnellwahl-Ebene, eigene Visualisierungen sowie
KONTROL-/MASCHINE-gemeinsame Semantik. Der aktuelle Vertrag steht in
`MK2_INSTRUMENT_REMOTE_PLAN.md`.

**Historische Priorität: mittel-hoch.**

**Ist-Zustand:** Der App-seitige Wavetable-Editor
(`WavetableSynthEditorView.swift`, 13 Cards in 5 Gruppen — Source, Timbre,
Modulation, Envelopes, Performance, ~40 Parameter) ist ausgereift. Auf der
Hardware ist er das nicht: `MK2PaulincheInstrumentRenderer`
(CompleteControl) nutzt zwar dasselbe Gerüst wie der Sample-Editor, aber
`wavetableInstrumentEditorScene` in `ControlSurfacePort.swift:813` ist ein
bewusster Stub — nur **LEVEL auf E5** ist editierbar, der Rest steht als
Text in den Info-Zeilen. Das ist explizit vermerkt, auch in
`MK2_INSTRUMENT_REMOTE_PLAN.md:64-65`: „Wavetable-Kind nutzt dasselbe
Gerüst mit eigenen Slots, **Phase 2 folgt**." Dieser Eintrag ist diese
Phase 2.

**Kernentscheidung: Paging.** 8 Encoder-Slots reichen nicht für ~40
Parameter plus ~10 Enable-Schalter. Lösung: 8 Seiten à 8 Slots, entlang
derselben Signalfluss-Gruppierung wie die App-Cards, kleine Cards zu
Paaren kombiniert:

1. **Source** — Waveform, Interpolation, Playback (Chip/Smooth), Duty · Level, Frames, Frame Size
2. **Filter Bank** — On/Off, Type, Cutoff Start/End, Resonance
3. **Ring Mod + Sweep** — On/Off, Harmonic, Depth, Sweep-across-Bank · On/Off, Start, End, Duration
4. **PWM + Vibrato** — On/Off, Shape, Rate, Depth (je Block)
5. **Tremolo + Frame Scan** — On/Off, Shape, Rate, Depth (je Block)
6. **Amplitude Envelope** — On/Off, Attack, Decay, Sustain, Release
7. **Pitch Envelope + Noise Burst** — On/Off, Start, End, Duration · On/Off, Level, Duration, Decay
8. **Performance** — Pitch Var, Start Var, Volume Var

Navigation über die physischen **PAGE ◀/▶**-Tasten, im Instrument-Editor
scene-owned umgewidmet (aktuell nur im Pattern-Editor an
Duplizieren/Anhängen gebunden — frei umbelegbar). Der Page-Dot-Indikator
existiert in `MK2ParameterPageElement` bereits (`pageIndex`/`pageCount`),
ist nur nie verdrahtet worden. F5–F8 pro Seite: **Init/Randomize** je
Block, exakt wie im App-Editor (`onInitialize`/`onRandomize` existieren
bereits pro Card). OCS-Inkompatibilität (Noise-Waveform, Smooth-Playback,
Noise Burst) als Warn-Tag auf der jeweiligen Seite, spiegelt die orangen
Warnzeilen der App (`ocsWarningRow`/`EditorCard.ocsIncompatibilityReason`).

**Entschieden (2026-07-15):**
- Keine Phosphor-Icons auf den Wertzellen in v1 — nur Labels. Icons können
  später ergänzt werden, sobald die Parameter-Icon-Semantik
  (`SurfaceParameterIcon`) für Filter/Envelope/LFO-Parameter feststeht.
- Der 4D-Encoder blättert **nicht** mit — anders als im Sample-Editor (dort
  verschiebt er das Loop-Fenster) bleibt er im Wavetable-Editor für Phase 2
  unbelegt. Nur PAGE ◀/▶ wechselt die Seite.
- F1–F4 (links, aktuell komplett unbelegt) bleiben offen — noch keine
  Entscheidung, ob/wofür sie belegt werden.

**Offen: Warnfarbe im HIG formalisieren.** `MK2HIG` kennt bisher keine
Warn-Semantik jenseits der `IconGlyph.warning`-Glyphe — nur
`Meter.warning`/`Meter.danger` (Pegel-Ballistik, gelb/rot) und
`Chrome.shiftAccent` (SHIFT-Layer, amber `0xfc00` / `#ff8200`), beide mit
eigener, nicht übertragbarer Bedeutung. Vorschlag: neuer
`MK2HIG.Semantic`-Namespace mit `warning`, RGB565-quantisiert aus Apples
`systemOrange` (App-seitige OCS-Warnfarbe in `ocsWarningRow`/
`EditorCard.ocsIncompatibilityReason`), das landet bei ungefähr `0xF940`
(`#ff9600`) — konsistent mit der bestehenden Kopplungsregel zwischen
`Design.Waveform`/`Design.Accent` und `MK2HIG.Waveform`
(CompleteControl/CLAUDE.md: „change both sides together"). **Risiko:**
`#ff9600` liegt farblich sehr nah an `shiftAccent` `#ff8200` — auf einem
kleinen OLED auf Anhieb schwer unterscheidbar. Muss am Gerät geprüft
werden; ggf. Hue bewusst wegdrehen (wärmer Richtung Rot statt Richtung
Gelb), damit ein Warn-Tag nie mit einem SHIFT-Hinweis verwechselt werden
kann. Nicht ohne Bench-Check festlegen — passt zum sonstigen Muster hier
(Farbentscheidungen werden am realen Gerät abgenommen, nicht nur am Mock).

**Wiederverwendet vs. neu (Kit2) — kein neues Widget nötig:**
- `MK2WaveformDisplay` zeigt statt Sample+Loop den **live aktuellen
  Frame** (reagiert auf Filter-/Ring-Mod-Änderungen sofort).
- `MK2ParameterPageElement` liefert Grid + Page-Dots, nur `pageIndex`/
  `pageCount` müssen befüllt werden.
- Enable-Schalter je Block auf E1 als `MK2EncoderDiscreteValue`
  (2-Zustand, non-wrapping — bestehende Konvention).

**Bewusst app-only, nicht auf die Hardware:**
`FilterResponseSketchView`/`EnvelopeSketchView` (Kurvenvorschau),
`WavetableFrameStripView` (alle Frames als Thumbnail-Reihe),
Preset-Browser, Freitext-Umbenennen — Feinarbeit fürs Auge am Schreibtisch,
keine Live-Bedienung von der Bank aus. Die Hardware bleibt schnell und
taktil: Zahlen plus eine reagierende Live-Waveform.

**App-seitige Ergänzung (klein, optional):** Ein dezenter Badge auf jeder
Wavetable-Editor-Card, der zeigt, auf welcher der 8 Hardware-Seiten sie
liegt — reine Orientierungshilfe, kein Umbau.

**Machbarkeit/Aufwand: günstig.** Alle `updateSynth*`-Methoden inkl.
Init/Randomize existieren bereits in `PaulincheAppModel` (von der App-UI
aufgerufen). Phase 2 braucht nur: einen `wavetableEncoderSlots(page:)`-
Builder analog `sampleEncoderSlots`, einen Page-Index-State, PAGE-Button-
Rebinding im Adapter, und einen Wavetable-Zweig in
`handleInstrumentEditorEncoder` (der heute nur Sample-Parameter kennt,
siehe `PaulincheAppModel.swift:~4790`). Kein neues Datenmodell.

## UX / Labeling

### Segmented Controls: Icons bei schmaler Spalte + konsistente Kopfzeilen (2026-08-08)

Die Segmented Controls in der Library (Content/Libraries) und im Arrangement
(Positions/Patterns) sollen auf Icon-Beschriftung umschalten, sobald die
Spaltenbreite ein Minimum unterschreitet — Text-Labels werden dort abgeschnitten
oder drücken den Header auseinander. Außerdem soll „Content/Libraries" in die
obere Zeile neben den „Library"-Titel wandern, so wie „Positions/Patterns"
bereits neben „Arrangement" sitzt; das macht beide Panes konsistent.

### Erledigt: Wavetable-Editor, PCM-Attack-Pane als Drop-Target (2026-08-09)

Das PCM-Attack-Pane nimmt Samples jetzt per Drag & Drop an — aus der
Instrumentenliste (per Instrument-ID direkt aus dem Song kopiert, ohne
WAV-Umweg), aus der Library und vom Finder (beide als Datei-URL durch den
bestehenden Audio-Importer). Ein Akzentrahmen zeigt das Ziel an.

### Erledigt: Pattern-lokales Kompositionstool „Insert Delay" (2026-08-09)

Das Composition Tool schreibt Echo-Wiederholungen einer Note oder aller Noten
in der selektierten Rechteckfläche ins aktuelle Pattern. Rhythmus (1/16 bis
1/4, punktiert und triolisch), Anzahl und Feedback sind im Editor wählbar;
triolische Abstände werden ohne kumulative Rundungsdrift auf das Row-Raster
projiziert. Jede Wiederholung übernimmt Note und effektives Instrument, erhält
eine explizit abfallende Lautstärke und bleibt im Quellkanal. Belegte Zellen
und Kollisionen mehrerer Echos werden deterministisch übersprungen, Ziele
hinter dem Pattern abgeschnitten. Der komplette Plan ist ein atomarer,
undo-fähiger Command.

**Bewusste spätere Erweiterung:** Pattern-übergreifende Echos bleiben offen.
Ein in mehreren Arranger-Positionen wiederverwendetes Pattern darf nicht
versehentlich an allen Vorkommen verändert werden. Dafür braucht Paulinche
zuerst einen expliziten Song-Scope samt Clone-on-write-/Occurrence-Semantik;
erst dann ist das Schreiben in Folgepositionen eindeutig.

### Pattern-Kontextmenüs und „Spaltenaktionen" konzeptionell neu ordnen

**Status: Analyse-/Entscheidungsaufgabe.** Die aktuellen Rechtsklick-Menüs sind
schrittweise entstanden und vermischen Zielauswahl, Bulk-Edit und musikalische
Komposition. Vor weiteren Aktionen soll daraus ein bewusstes Interaktionsmodell
werden.

#### Ist-Zustand

Es gibt derzeit drei verschiedene Kontextflächen:

1. **Kanal-Header (`CHx`)**: „Select Entire Channel" und „Clear Channel
   Contents". Das sind echte Kanalaktionen über alle Rows und alle Zellfelder.
2. **Feld-Header innerhalb eines Kanals**: Ein Klick toggelt eine separate
   `PatternColumnSelection`. Rechtsklick wählt diese Spalte implizit und bietet:
   - Note: „Nudge -/+".
   - Instrument: „Replace Column with Selected Instrument".
   - Volume/Effekt: nur einen deaktivierten Platzhalter.
3. **Notenfeld im Pattern-Body**: Rechtsklick öffnet „Composition Tools". Liegt
   die geklickte Note innerhalb der bestehenden Rechteckselektion, bleibt diese
   erhalten; sonst wird die geklickte Zelle fokussiert. Je nach Tool ist der
   Scope danach die angeklickte Note, der Row-Bereich der Selektion im
   angeklickten Kanal oder — bei „Convert Selection to Legato" — die gesamte
   mehrkanalige Selektion.

Der Name „Nudge Note Column" beschreibt die tatsächliche Mutation nicht:
Rotiert werden Note, exakte Amiga-Periode, Instrument und Volume gemeinsam über
das ganze Pattern; Effekte bleiben an ihren Rows stehen. Das ist eine
musikalische Event-/Phrasenrotation mit Wrap-around, keine reine
Notenspaltenaktion. „Replace Instrument Column" mutiert dagegen tatsächlich nur
vorhandene Instrumentwerte. Die beiden Befehle teilen lediglich den
Einstiegspunkt, nicht ihre Semantik.

#### Vorläufige Antwort auf die Produktfragen

**a) Haben Spaltenaktionen außer „Select Column" Sinn?**

Nicht als gemeinsame Produktkategorie. Einzelne Funktionen sind nützlich, aber
gehören in unterschiedliche Familien:

- Instrumentreferenzen über einen Scope ersetzen ist ein Bulk-Refactoring.
- Notenereignisse gegen feststehende Effekte zu rotieren ist eine musikalische
  Transformation und muss genau benennen, welche Zellbestandteile mitwandern.
- Kanalinhalt löschen bleibt eine Kanalaktion.

Neue Befehle sollten daher nicht allein deshalb „Column Action" heißen, weil
sie über einen Feld-Header erreichbar sind. Die deaktivierten Volume-/Effekt-
Platzhalter sollten verschwinden; ein Kontextmenü ohne echte Aktion soll nicht
so tun, als gäbe es bereits ein erweiterbares Spaltenaktionssystem.

**b) Wie sollte die Abgrenzung aussehen?**

Empfohlene vier Ebenen:

1. **Ziel/Scope wählen** — Zelle, zusammenhängende Rechteckselektion,
   vollständiger Kanal oder bewusst gewählte Feldspalte. Das ist Zustand, noch
   keine Mutation.
2. **Edit Selection** — generische Operationen auf vollständigen Zellen:
   Cut/Copy/Paste/Delete, räumliches Nudge, Transpose.
3. **Transform Music** — notenbezogene Generatoren und Transformationen:
   Continue, Legato, Glide, Arpeggio, Vibrato, Tremolo, Gate sowie eine explizit
   benannte Event-Rotation. Der Scope muss im Menü erkennbar sein und für alle
   Tools nach denselben Regeln aufgelöst werden.
4. **Transform Values / Channel** — feldspezifische Bulk-Änderungen wie
   „Instrument References ersetzen" beziehungsweise echte Kanalbefehle wie
   Mute, Solo, Select und Clear.

#### Offene Designentscheidung: Was bedeutet „Select Column"?

Die primäre Pattern-Selektion ist absichtlich ein Rechteck aus **vollständigen
Zellen**. `PatternColumnSelection` ist heute ein zweiter, davon unabhängiger
Selektionsmodus, der weder Clipboard noch Delete noch die meisten
Kompositionstools steuert. Das erzeugt zwei gleichzeitig sichtbare Antworten
auf „Was ist ausgewählt?".

Vor einer Überarbeitung entscheiden:

- **Behalten als echten Feld-Scope:** Dann in UI und Modell nicht mehr
  „Selection", sondern etwa „Field Column Scope" nennen. Nur klar
  feldspezifische Befehle dürfen ihn konsumieren; Rechteckselektion und
  Feld-Scope müssen visuell unterscheidbar sein.
- **Entfernen als persistenten Modus:** Feld-Header setzt nur
  Kanal/Feld-Fokus. Ein Rechtsklick trägt seinen Ziel-Scope direkt im
  `PatternActionContext`, ohne vorher unsichtbar oder dauerhaft eine zweite
  Auswahl umzuschalten. Bulk-Befehle fragen ihren Scope explizit ab.

**Arbeitshypothese:** Den persistenten Spaltenmodus nur behalten, wenn sich
mehrere regelmäßig benötigte, echte Feldwert-Operationen ergeben.
Andernfalls ist Fokus plus expliziter Aktions-Scope einfacher und konsistenter
mit dem bestehenden Rechteckmodell.

#### Vorgeschlagene technische Richtung

Einen gemeinsamen, nicht mutierenden `PatternActionContext` aufbauen, der
mindestens Klickort, Feld, aktive Rechteckselektion, Kanal und daraus
abgeleiteten Scope enthält. Ein zentraler Resolver entscheidet anschließend,
welche Aktionen verfügbar sind und worauf sie wirken. Pattern-Context-Menu,
Hauptmenü, Shortcuts und spätere Hardware-Projektion sollen dieselben
Action-Deskriptoren und Scope-Regeln verwenden; das bloße Öffnen eines Menüs
soll insbesondere nicht nur zur technischen Zielübergabe eine persistente
Spaltenselektion umschalten. Für einen Rechtsklick im Body ist separat und
einheitlich festzulegen, ob ein Ziel außerhalb der Auswahl die Auswahl ersetzt
oder nur als temporäres Kontextziel gilt.

#### Abnahme der späteren Überarbeitung

- Jede Aktion lässt vor Ausführung erkennen, ob sie Zelle, Selektion, Feldspalte
  oder ganzen Kanal betrifft.
- Derselbe Befehl hat über Rechtsklick, Hauptmenü und Shortcut denselben Scope.
- Es gibt keine deaktivierten Platzhalter-Untermenüs.
- Event-Rotation benennt Wrap-around und die mitbewegten Felder; Effekte bleiben
  nur dann stehen, wenn dies die ausdrücklich gewählte Variante ist.
- Composition Tools verwenden einen gemeinsamen Scope-Resolver; Ausnahmen wie
  mehrkanaliges Legato sind explizite, testbare Fähigkeiten statt lokaler
  Menülogik.
- Ein Feld-Header-Rechtsklick erzeugt nicht bloß zur Zielübergabe eine
  persistente Spaltenselektion; die Body-Rechtsklick-Regel ist explizit und
  getestet.

### Inaktive MUTE-/SOLO-Lampen auf dem MK2

**Beobachtung:** MUTE und SOLO leuchten im inaktiven `.dim`-Zustand auf der
echten Hardware noch auffällig hell. Das Widget Lab bestätigt, dass Intensität
`0x01` bereits die niedrigste nicht ausgeschaltete MK2-Stufe ist. Dunklere
RGB-Werte lösen das Problem nicht verlässlich, weil der Controller sie auf eine
feste Palette plus 2-Bit-Intensität quantisiert; insbesondere bei MUTE bleibt
das Ergebnis praktisch dasselbe Rot.

**Offene Produktentscheidung:** Sollen MUTE und SOLO aus der allgemeinen Regel
„verfügbare Aktion = `.dim`“ ausgenommen werden? Kandidat ist: inaktiv komplett
aus, aktiv weiterhin deutlich rot beziehungsweise blau. Das entspräche der
üblichen Mixer-Semantik „unbeleuchtet = nicht aktiv“, obwohl die Aktionen
jederzeit verfügbar bleiben. Abzuwägen ist der lokale Bedeutungswechsel
gegenüber den übrigen Hardwaretasten, bei denen `.off` derzeit „nicht
verfügbar“ und `.dim` „verfügbar, aber nicht aktiv“ bedeutet.

**Alternativen:**

1. Bestehende Semantik beibehalten und die relativ hellen `.dim`-Lampen
   akzeptieren.
2. Nur MUTE/SOLO inaktiv ausschalten, aktiv aber farbig anzeigen.
3. Alle zustandsbehafteten Toggle-Tasten nach derselben Mixer-Regel behandeln;
   das wäre eine breitere Lampen-Semantikänderung und nicht Teil eines kleinen
   MUTE-/SOLO-Fixes.

### Pattern-Beat-Zeilen zwischen App und Hardware angleichen

**Beobachtung:** Das MK2-Pattern-Grid markiert jede musikalische Beat-Zeile
mit einem dezenten, zeilenbreiten Streifen (`beatInterval`, derzeit typischerweise
alle vier Rows). Das Pattern-Grid der macOS-App zeigt diese rhythmische Gliederung
nicht. Damit vermittelt dieselbe Pattern-Struktur auf Hardware und App
unterschiedlich viel Orientierung.

**Offene Umsetzung:** Die App soll dieselbe songpositionsbasierte Beat-Phase und
dasselbe Beat-Intervall wie die Hardware verwenden. Zu entscheiden ist nur die
visuelle Gewichtung in Light und Dark Mode; Cursor-/Playhead-, Event- und
Feldselektion müssen gegenüber dem Beat-Streifen eindeutig dominant bleiben.
Keine separat konfigurierbare App-Regel einführen — beide Oberflächen sollen aus
derselben musikalischen Beat-Semantik gespeist werden.

### „Edit"-Modus-Label ist irreführend

**Beobachtung:** Rechts unten (`ContentView.swift:3846`) und im Inspector,
Transport-Sektion (`ContentView.swift:3125`) steht permanent **„Edit"**, solange
Record nicht scharf ist (`isRecording ? "Recording" : "Edit"`).

**Problem:** Der als „Edit" beschriftete Zustand kann gerade *nicht* editieren.
Notentasten auditionieren dort nur; in Zellen geschrieben wird ausschließlich bei
scharfem Record (`insertPatternNote` → `guard state.playback.isRecording`,
`PaulincheAppModel.swift:2963`; `isStepEditActive = isRecording && !isPlaying`,
`:1738`). Der Hilfetext bestätigt das (`HelpContent.swift:123`: „Editing only writes
to cells while record is armed."). Die Beschriftung steht damit auf dem Kopf.

**Optionen:**
- Nicht-Record-Zustand umbenennen in **„Jam"** (Favorit) oder **„Audition"**;
  Record bleibt „Recording". Statuszeile liest sich dann ehrlich: *Jam ↔ Recording*.
- Tracker-übliche Lesart: *scharfen* Zustand „Edit" nennen (ProTracker/Renoise:
  Edit mode = Noteneingabe), Ruhezustand „Idle"/„Play". Dreht aber die gefühlte
  Semantik der `R`-Taste um.

**Aufwand:** reines Umbenennen, ~2 Zeilen (+ Hilfetext-Abgleich in `HelpContent.swift`).
Betroffen: `ContentView.swift:3125`, `ContentView.swift:3846`.

## Tracker / Synth Engine

### Behoben: Keybed-Audition im Instrument-Editor riss die Preview-Engine ab (2026-07-14)

Am Gerät gemeldet: bei schnellem Notenspiel im Instrument-Editor (v.a. Wavetable)
funktionierte gelegentlich das Scroll-Rad nicht mehr, der Playhead blieb stehen,
und einzelne Noten klangen gar nicht — "als würde sie nicht starten". Mit
gezieltem, zeitgestempeltem Debug-Log bestätigt: `auditionInstrumentEditorNoteOn`
löste bei jedem Note-Release über `startInstrumentPreviewPlayhead(...,
stopStateWhenFinished: true)` ein volles `stopInstrumentPreview()` aus, sobald der
Playhead-Tracker "fertig" meldete. `playheadProgress` wird aber pro *Instrument*
geführt, nicht pro *Stimme* — bench-bestätigtes Beispiel: eine C-5 wurde
erfolgreich als neue Stimme angelegt (`noteOn note=72`, kein Fehler), 4ms später
riss der `onFinish`-Handler der *vorherigen* Note trotzdem die komplette
`AVAudioEngine` ab (`stop()` — Node detach/reattach), weil sein Fertig-Check
veraltet war. Kein geworfener Fehler, keine sichtbare Exception — die Engine
wurde schlicht unter einer bereits aktiv klingenden neuen Note zerlegt.

Fix: `stopInstrumentPreview()` in `PaulincheAppModel.swift` in zwei Teile
getrennt — `resetInstrumentPreviewUIState()` (Playhead/UI zurücksetzen, Engine
bleibt warm) und die volle Variante (zusätzlich `instrumentPreviewEngine.stop()`,
weiterhin für echte Kontext-Wechsel: Editor schließen, Instrument wechseln,
Transport stoppen). Der Keybed-Note-`onFinish`-Pfad nutzt jetzt nur noch den
UI-Reset. Am Gerät nach dem Fix mit demselben Muster (schnelle Läufe, gehaltene
Akkorde) nicht mehr reproduzierbar; Log zeigt 92 Note-Events ohne einen einzigen
`stop()`-Aufruf während der Session. Bewusst nicht angefasst: die On-Screen-
Playhead-Anzeige folgt bei polyphon gehaltenen Noten weiterhin einer beliebigen
der gleichzeitig klingenden Stimmen (kosmetisch, kein Audio-Bug) — dieselbe
Instrument- statt Stimmen-Granularität, die den ursprünglichen Bug verursacht
hat, aber jetzt harmlos.

### Eigenes Gate-Off fuer die Synth-Envelope

**Umgesetzt (2026-07-20):** Der native Effekt `Ixx` startet im Host bei
Wavetable-Synths die samplegenaue ADSR-Release vom aktuell erreichten Pegel;
Samples erhalten einen kurzen De-Click-Release. `xx` speichert die fuer OCS auf
50 Hz quantisierte Release-Dauer. Der OCS-Player fuehrt dafuer eine persistente
8.8-Release-Skala pro Kanal und wendet sie nach den Wavetable-Makros an. Ein
frischer Note-Trigger setzt die Release sauber zurueck. Der gemeinsame Lauf
aller 15 OCS-Smoke-Fixtures bleibt unter dem harten Rasterlimit; das neue
Note-Off-/Retrigger-Fixture erreicht maximal 17 von 20 Rasterzeilen.

Im Pattern-Context-Menu setzt **Paulinche Note Off** den Effekt an die geklickte
Row oder ans Ende der aktiven Row-Selection. Bei einer mehrzeiligen Selection
kann davor optional ein lineares Decrescendo in die Volume-Spalte geschrieben
werden. Beides laeuft ueber den Composition-Command und ist gemeinsam undoable.

Bewusst unveraendert: Aufgezeichnetes MIDI-Loslassen bleibt vorerst `EC0`, bis
die Aufnahmeoption explizit zwischen klassischem Note Cut und nativer
Envelope-Release unterscheiden kann.

**Beobachtung:** Ein Live-/MIDI-`noteOff` startet bei der Instrument-Audition die
Release-Phase der Synth-ADSR. Im Pattern gibt es dagegen kein Note-off-Event.
Aufgezeichnetes Loslassen wird derzeit als ProTracker-`EC0` (Note Cut) abgelegt;
der Song-Renderer und der OCS-Player blenden dabei zur Klickvermeidung ueber vier
Ticks auf null. Die am Instrument eingestellte Release-Zeit wird dabei nicht
verwendet.

**Ziel:** Einen eigenen, command-first erreichbaren Gate-Off-/Release-Befehl fuer
native `.paulinche`-Songs einfuehren. Bei Wavetable-Synths startet er die
ADSR-Release vom aktuell erreichten Envelope-Level. `ECx` bleibt davon getrennt
und behaelt seine klassische Note-Cut-Semantik.

**OCS-Abbildung:** Beim Target-Export den Gate-Off deterministisch in
tickquantisierte `AUDxVOL`-Schritte entsprechend der Release-Zeit uebersetzen.
Damit bleibt der Befehl auf echter OCS-Hardware spielbar, auch wenn die Host-
Audition die feinere samplegenaue Envelope verwendet.

**Betroffen:** Pattern-Notation und Effekt-Registry, MIDI-/Live-Aufnahme,
Realtime- und Offline-Renderer, OCS-Exporter/Player, Hilfe sowie Paritaets- und
Smoke-Tests.

### Rhythmic Gate mit Tick-Unterteilungen

**Prioritaet: mittel.** Das Composition Tool `Rhythmic Gate` soll optional
schneller als das Row-Raster arbeiten koennen. Neben dem heutigen 1x-Modus sind
mindestens 2x und 3x vorgesehen; der Custom-Rhythmus bleibt derselbe, seine Steps
werden dann auf metrische Unterteilungen statt ausschliesslich auf Row-Anfaenge
abgebildet.

**Proof of Concept umgesetzt (2026-07-20):** Der Custom-Editor bietet 1x, 2x,
3x und 4x. Die schnellen Varianten kompilieren jeden Row-Abschnitt als nativen
`Hxy`-Effekt: `x` ist die Unterteilung, die Bits in `y` sind die offenen Steps
dieser Row. Realtime-, Offline- und OCS-Player verwenden dieselbe rationale
Zuordnung `floor(tick * x / rowTicks)`. Ein OCS-Trace mit vier bereits gehaltenen
Stimmen (2x/3x/4x, inklusive Live-Wavetable-Macro) bleibt bei 18/20 Rasterzeilen.

Der PoC belegt bewusst die Effektspalte und ist daher nicht mit Arpeggio,
Vibrato, Tremolo oder Glide kombinierbar. Vier gleichzeitige Retrigger plus vier
`Hxx`-Gates erreichen im aktuellen Player 25/20 Rasterzeilen; der vorgesehene
Held-Note-Workflow ist innerhalb des Budgets. Fuer die produktive kombinierbare
Fassung bleibt die unten beschriebene parallele Gate-Lane offen.

Bei ProTracker-Speed 6 ist die Zuordnung eindeutig und phasenstabil:

- 1x: Tick 0 jeder Row.
- 2x: Ticks 0 und 3 jeder Row.
- 3x: Ticks 0, 2 und 4 jeder Row.

Andere Speeds, Speed-Aenderungen und Pattern-/Arrangement-Grenzen duerfen die
musikalische Phase nicht schleichend verschieben. Die Unterteilung muss an Rows
und Beats verankert bleiben; fuer nicht glatt teilbare Speeds braucht es eine
deterministische rationale Tick-Verteilung statt eines pro Row neu gerundeten
Intervalls. Selection-Anfang und -Ende begrenzen weiterhin den Wirkungsbereich,
am Ende wird der vorherige beziehungsweise offene Pegel genau einmal
wiederhergestellt.

Die produktive schnellere Variante benoetigt eine native Tick-seitige Volume-Modulation,
weil normale Volume-Zellen nur auf Tick 0 wirken. Sie soll die Effektspalte nicht
pauschal belegen, damit Gate weiterhin mit Arpeggio, Vibrato oder Portamento
kombinierbar bleibt. Realtime- und Offline-Renderer sowie der OCS-Exporter muessen
dieselbe Tickfolge liefern; bei einem nicht verlustfrei exportierbaren Ziel soll
der Export eine klare Diagnose ausgeben statt das Timing unbemerkt zu veraendern.

**UI:** Im Preset-/Custom-Gate-Editor eine kompakte Rate-Wahl `1x / 2x / 3x`
ergaenzen. Die visuelle Step-Vorschau soll die resultierenden Unterteilungen im
aktuellen Metrum zeigen, nicht lediglich die gespeicherten Bool-Steps.

**Abnahme:** Paritaetstests fuer Speed 6, mindestens einen nicht durch 2 oder 3
teilbaren Speed, Speed-Wechsel, Pattern-Grenzen, Pattern-Loops und begrenzte
Selections; zusaetzlich ein Audio-Test, der 1x/2x/3x als metrisch korrekte
Open/Closed-Folge nachweist.

### OCS-vs-Host: schnelle Gates klingen auf OCS lauter

**Offen nach Probehören am 2026-07-24.** Double- und Triple-Time-Gates wirken im
OCS-Rendering subjektiv lauter als im Host-Rendering, obwohl der neue
Tick-State-Vergleich für `Hxx` exakt ist. Die aktuelle Referenzdatei enthält
`H21`-Fenster; deren integrierter OCS-Pegel liegt in drei gemessenen Abschnitten
sogar 0,2 bis 0,5 LU unter dem Host. Im lautesten Abschnitt liegt der OCS-True-
Peak dagegen etwa 0,2 dB höher. Der Höreindruck ist damit weder als bloßer
logischer Volume-Fehler erklärt noch widerlegt.

Beim nächsten Durchgang kleine Audio-Fixtures für `H2x` und `H3x` erzeugen und
Host/FS-UAE samplegenau ausrichten. Pro Open-Fenster sind RMS/Energie, True Peak,
DC-Anteil, die erste Flanke und die Wellenphasenposition beim finalen
`AUDxVOL`-Write zu vergleichen. Sample- und Wavetable-Stimmen getrennt testen,
danach dieselben Fixtures auf echter Hardware hören. Die Architektur mit genau
einem finalen Volume-Write pro Kanal/Tick bleibt bis zu diesem Nachweis
unangetastet.

### Roh-Paritätsrender versus hörfreundlicher Exportpegel

**Analysiert und korrigiert 2026-07-24:** Es gibt kein zusätzliches globales
UAE-Damping. Der frühere Vergleich von −24,2 LUFS / −13,5 dBTP für Host und
−24,7 LUFS / −14,3 dBTP für OCS war bereits nahezu gleich; beide Pfade verloren
aber pauschal 6,02 dB durch das bisherige Wavetable-Level 0,5. Diese Absenkung
war bei einem Song ohne einzige PCM-Stimme unbegründet. Wavetable Level ist
deshalb jetzt standardmäßig 1,0. Die FS-UAE-Konfiguration setzt weiterhin
keinen Lautstärke-Abschlag, der Player umgeht den schaltbaren analogen
Amiga-Tiefpass, und der OpenAL-Wave-Capture läuft ohne Limiter, Dither oder
Normalisierung.

Der frisch gerenderte Referenzsong misst bei Stereo Separation 0,7 und
Wavetable Level 1,0 nun:

| Render | Integrated Loudness | Sample Peak | True Peak | TP-Headroom |
| --- | ---: | ---: | ---: | ---: |
| Host roh | −19,5 LUFS | −9,25 dBFS | −8,1 dBTP | 8,1 dB |
| OCS/FS-UAE roh | −18,8 LUFS | −8,00 dBFS | −8,0 dBTP | 8,0 dB |
| Host mit App-Master 2,0 | −13,4 LUFS | −3,23 dBFS | −2,1 dBTP | 2,1 dB |
| OCS/FS-UAE mit demselben +6,02-dB-Post-Gain | −12,7 LUFS | −1,98 dBFS | −2,0 dBTP | 2,0 dB |

Der verbleibende Rohpegel ist die Paula-Summierung mit `1 / channelCount` pro
Stimme, keine zusätzliche Wavetable-Reserve. Auch die Host-Stereo-Separation ist
jetzt pegelkonstant: hartes Stereo und Mono haben bei gleicher Stimme denselben
Gesamtpegel. Der App-Master steht standardmäßig bei 2,0 (+6,02 dB) und bleibt
bewusst außerhalb des Rohvergleichs. Die UAE-Hörfassung ist ausschließlich der
identische gemeinsame Post-Gain für den Vergleich, keine versteckte
Player-Stufe; keine der beiden Dateien wurde individuell normalisiert. Im
realen Referenzsong bleiben damit auf beiden Seiten rund 2 dB True-Peak-
Headroom, und der Host erreicht die Softclip-Knie noch nicht.

Als Grenztest spielt Fixture 10 vier phasengleiche, voll ausgesteuerte
64-Sample-Rechteck-Wavetables bei Tracker-Volume 64, Instrument-Level 1,0 und
Wavetable Level 1,0. Host misst sowohl hart-stereo als auch mono exakt
−6,02 dBFS Sample Peak / etwa −4,0 dBTP; FS-UAE misst etwa −3,8 dBTP. Damit
liegen beide Rohpfade praktisch gleich. Mit dem +6,02-dB-App-Master erreicht der
Host den finalen Softclip-Bereich knapp unter 0 dBFS.

Der Render-Workflow trennt weiterhin zwei explizite Produkte:

- **Raw parity:** unverändert und unnormalisiert, damit relative Pegelfehler
  messbar bleiben.
- **Listening pair:** derselbe gemeinsame +6,02-dB-Masterpfad für Host und OCS.
  Niemals beide Dateien einzeln normalisieren; das würde genau die gesuchten
  Lautstärkeunterschiede verdecken.

Der finale Softclip begrenzt Samplewerte, aber nicht garantiert rekonstruierte
Inter-Sample-Peaks. Das pathologische Vier-Rechteck-Signal misst hinter dem
+6,02-dB-Master trotz Samplewerten unter 0 dBFS etwa +1,6 dBTP. Eine echte
True-Peak-Garantie braucht später einen oversampelnden Limiter; dafür darf nicht
wieder pauschal allen Wavetables Headroom entzogen werden. Der offene linke
Abschnitt in Order 2 und die True-Peak-Garantie bleiben separat zu untersuchen.

### Alternative OCS/FS-UAE-Showcase-Fixture mit Hero-Grafik und lesbarem HUD

**Gewünschte parallele Variante, ausdrücklich kein Ersatz der heutigen
Debug-Fixture (notiert 2026-07-24).** Die aktuelle OCS-Ansicht ist absichtlich
ein sehr billiges 1-Bit-Diagnosebild: vier rohe Kanalbalken, Rasterwerte und
binäre Telemetrie. Sie ist für Parität, Timing und Fehleranalyse wertvoll, wirkt
aber nicht wie eine präsentierbare Cornucopia-Demo. Deshalb zwei klar benannte
Ausgaben anbieten:

- **Debug:** die bestehende Ansicht unverändert als Standard für Smoke-, Trace-
  und Paritätsläufe.
- **Showcase:** derselbe Song, dieselben exportierten Daten und exakt derselbe
  Audio-/Playerpfad, aber eine separat wählbare visuelle Präsentation. Kein
  zweiter Musikplayer und keine abweichende Effektlogik.

Die Showcase-Ansicht soll eine eigene Pixel-Art-Komposition für Amiga-Lowres
erhalten, die das Splash-Motiv lose aufgreift: Cornucopia-Horn, Boing-Ball,
blaue Wellenform und warmes Gold/Orange auf dunklem Grund. Nicht das
1672x941-Splash stumpf herunterskalieren; die Grafik für 320x256 mit großen,
lesbaren Silhouetten neu komponieren. Als erster Zielpunkt reichen drei
Bitplanes beziehungsweise acht bewusst gesetzte Farben. Vier Bitplanes erst
verwenden, wenn Chip-RAM- und DMA-Budget auf dem A500-OCS-512K-Profil
nachweislich unkritisch bleiben.

Das persistente HUD soll mindestens enthalten:

- vier eindeutig mit CH1 bis CH4 beschriftete, segmentierte VU-Meter aus den
  finalen `Paulinche_ChannelVU`-Werten, mit eigener rein visueller Fallzeit und
  kurzem Peak Hold;
- Songtitel sowie Order/Pattern/Row/Tick in tabellarischen, nicht springenden
  Ziffern;
- einen klaren Song-Fortschrittsbalken;
- optional eine kleine CPU-/Rasteranzeige als sekundäre Diagnose, nicht als
  dominantes Gestaltungselement;
- einen dezenten Paulinche/Cornucopia-Schriftzug, der bei PAL-Crop und
  Composite-Weichzeichnung noch lesbar bleibt.

Architektonisch nur den Display-Skin umschalten, zum Beispiel über generiertes
`PAULINCHE_DISPLAY_MODE_DEBUG` beziehungsweise
`PAULINCHE_DISPLAY_MODE_SHOWCASE`. Statische Hero-Daten hostseitig in planare
Bitplanes konvertieren und einmalig aufbauen; pro Frame nur kleine dynamische
HUD-Bereiche aktualisieren. Alle Displayarbeit bleibt wie heute außerhalb von
`Paulinche_Tick`. Der Audio-Tick hat harte Priorität und darf genau die
Rasterzeit, Chip-Bus-Bandbreite und DMA-Fenster belegen, die er für korrekte
Wiedergabe benötigt; der Showcase darf anschließend das gesamte verbleibende
Frame-Budget nutzen.

Der Showcase ist trotzdem ein echter PAL-50-Hz-Modus: In jedem Frame muss ein
gültiger neuer HUD-/Animationszustand bereitstehen, Frame-Skipping oder ein
25-Hz-Fallback sind nicht zulässig. Wenn das Budget nicht reicht, zuerst
Dirty-Region-Updates, vorberechnete Zustände und sinnvoll geplante
Copper-/Blitter-Arbeit einsetzen und nötigenfalls die visuelle Komplexität
reduzieren — niemals Audioarbeit verdrängen oder die Bildrate halbieren.

**Abnahme:**

- Debug bleibt Pixel und Verhalten nach Möglichkeit unverändert und weiterhin
  die Default-Ausgabe automatisierter Fixtures.
- Debug und Showcase liefern für denselben Song identische Tick-State-Traces
  und Audio-Captures; nur das Bild unterscheidet sich.
- Chip-RAM, Bitplane-DMA und HUD-Rasterzeit werden separat ausgewiesen und
  passen ins A500-OCS-PAL-512K-Profil.
- Der gemessene Worst Case aus Audio-Tick und Showcase-Aufbau passt bei
  aktivierten drei Bitplanes in jedes PAL-Frame: keine verpassten Audio-Ticks
  und keine übersprungenen 50-Hz-Display-Updates.
- Screenshot-Abnahme in FS-UAE bei echter 1x-Lowres-Darstellung, zusätzlich
  Prüfung mit PAL-Crop und weichgezeichnetem/Composite-artigem Bild; später ein
  Lauf auf echter Hardware.
- Export/UI benennt die Wahl klar als **Debug Display** versus **Showcase
  Display**, statt die bestehende Fixture stillschweigend umzudeuten.

## Pattern Intelligence / Modern Tracker Overlays

Host-seitige Analysefeatures, die musikalische Wahrheit direkt im Pattern sichtbar
machen, ohne die Ziel-Playroutine zu belasten. Diese Features dürfen auf dem Mac
vorausberechnen, cachen und rendern; OCS-/Target-Export bleibt auf Performance und
deterministische Player-Semantik optimiert.

### Kompositions-Tool „Optimize": Kanal-Umverteilung gegen abgeschnittene Tails

**Priorität: mittel-hoch — die Zielmetrik existiert bereits im Code (notiert
2026-07-20).** Der klassische 4-Kanal-Schmerz: Eine Note wird abgeschnitten,
weil die nächste Note desselben Kanals triggert, während sie noch klingt —
Channel-Juggling von Hand. „Optimize" analysiert die Playing-Lanes und
verteilt Noten horizontal um (nur Kanalwechsel, nie Zeit/Tonhöhe), sodass
möglichst viele Tails natürlich ausklingen.

**Fundament liegt bereit:** `PatternGhostFlagAnalyzer` liefert heute schon
`.cutByNote`-Flags samt `naturalEndRow` aus den Envelope-/Sample-
Projektionen — „Optimize" ist im Kern „minimiere die Anzahl der
cutByNote-Flags". Das Scheduling ist ein Interval-Assignment (Noten =
Intervalle Start→natürliches Ende, 4 Kanäle): theoretisch NP-hart, bei
≤ 64×4 Events praktisch mit Greedy + Stabilitäts-Ziel (minimale Zahl an
Verschiebungen, Original-Layout bevorzugt) vollständig lösbar. Unendliche
Klänge (Sample-Loops, Sustain-Envelopes, `naturalEndRow == nil`) sind
prinzipbedingt nicht optimierbar und bleiben unangetastet.

**Harte Korrektheitsregeln (Komposition darf sich nicht ändern):**

- **Ganze Zellen wandern:** Note, Instrument, Volume und Effekt ziehen
  gemeinsam um.
- **Kanal-gebundener Effekt-State pinnt:** 3xx glidet von der Vorgängernote
  *desselben Kanals*; `300`/`A00`/`400`/`700` sind Kanal-Gedächtnis-
  Continuations; 9xx hat Offset-Memory. Konservative Regel: Zellen-Ketten,
  die über solche Effekte zusammenhängen, sind unverschiebbar (oder wandern
  nur als komplette Kette auf einen Kanal). Lieber weniger optimieren als
  falsch — die Effekt-Registry braucht dafür eine „kanal-stateful"-
  Klassifikation pro Effekt.
- **Amiga-Panning ist Teil des Klangs:** Paula pannt LRRL fest, ein
  Kanalwechsel verschiebt die Stereo-Position. Option im Tool:
  „Seite erhalten" (Tausch nur L↔L/R↔R, halber Spielraum) vs. „frei"
  (maximale Entlastung, Pan-Hops akzeptiert). Mute/Solo-Belegungen der
  Kanäle dabei sichtbar machen.

**Bewusst v1-lokal:** Tails über Pattern-Grenzen hängen von der
Arrangement-Position ab (ein Pattern kann mehrfach vorkommen) — v1
optimiert pattern-lokal (bzw. innerhalb der Selection wie alle
Kompositions-Tools) und ignoriert einlaufende Tails; das Arrangement-
Reach-Through der Ghost Flags (eigener Eintrag unten) wäre die spätere
Ausbaustufe.

**UI/Ablauf:** normales Kompositions-Tool über `PatternCompositionTools`
(Plan → Preview → Apply, undo-fähig, Selection-begrenzt). Der Plan-Report
beziffert das Ergebnis ehrlich: „N Abschneidungen vermieden, M Zellen
verschoben, K Ketten gepinnt (Effekt-State)". Abnahme: Offline-Render vor/
nach muss für alle *nicht* verschobenen Kanäle identisch bleiben; für
verschobene Noten identisch bis auf Pan-Position; Ghost-Flag-Zählung
nachher ≤ vorher.

### Effekt-Kurven im Pattern

Pitch slides, tone portamento, volume slides und Arpeggios als kleine Kurven oder
Spuren ueber mehrere Rows darstellen. Ziel: Man sieht im Raster, wohin eine Note
gleitet oder wie ein Volume-Verlauf abfaellt, statt nur `1xx`, `2xx`, `3xx`, `Axy`
oder `0xy` lesen zu muessen.

### Audible Tail Overlay

Zusaetzlich zur technischen Kanalbelegung der Ghost Flags optional die geschaetzte
Hoerbarkeit anzeigen: Sample-Energie, Envelope und Volume ueber Zeit. Damit bleibt
sichtbar, ob ein Kanal technisch noch belegt ist, ob der Klang aber musikalisch
schon praktisch verschwunden ist.

### Cut Preview beim Editieren

Beim Cursor/Hover oder vor dem Eintragen einer Note anzeigen, welche laufende Note
dadurch abgeschnitten wuerde. Das sollte als temporaerer Cut-Marker funktionieren:
Composer-Assistenz, keine Autokorrektur.

### Harmonie- und Intervall-Linse

Pro Row, Beat oder Auswahl analysieren, welche Tonhoehen gleichzeitig klingen.
Moegliche Darstellung: kleine Akkord-/Intervall-Hinweise am Rand, z. B. Oktave,
Quinte, Tritonus, Cluster, `sus`, Dur/Moll-Heuristik. Wichtig ist Zurueckhaltung:
Die Linse soll Orientierung geben, nicht Tracker-Notation ersetzen.

### Timing- und Beat-Topografie

Echte Beat-Positionen, Tick-Grenzen, Tempo-/Speed-Aenderungen und Phrasen im Pattern
sichtbar machen. Das hilft besonders, wenn ProTracker-Speed, Tempoeffekte oder
spaetere Songflow-Effekte die Row-Geometrie musikalisch weniger offensichtlich
machen.

### Pattern-Motiv-Erkennung

Wiederholte oder transponierte Figuren erkennen: 4-Row-Licks, Drum-Grooves,
Basslinien, fast gleiche Varianten. Darstellung z. B. als dezente Motiv-ID oder
Verknuepfungslinie, damit Copy/Variation-Struktur sichtbar wird.

### Continue Phase 2: ganze Patterns

Das Composition Tool `Continue` in einer zweiten Stufe von der heutigen
kanalbezogenen Fortsetzung auf ganze Pattern beziehungsweise rechteckige
Mehrkanal-Selektionen erweitern. Die Analyse soll einen gemeinsamen Phrasentakt
fuer alle beteiligten Kanaele finden, kanalweise Motive und Instrumentwechsel
erhalten und ihre Einsaetze gegeneinander phasenstabil fortsetzen.

Beim Schreiben in eine neue Arrangement-Position muss die Phase-2-Variante eine
unabhaengige Pattern-Instanz anlegen koennen. Wiederverwendete Pattern-IDs duerfen
nicht unbemerkt alle frueheren Vorkommen veraendern. Vor einer patternweiten
Anwendung soll die rechte Hardware-Anzeige den erkannten Umfang, die Strategie
und Konflikte zusammenfassen; die eigentliche Mutation bleibt ein atomarer,
undo-faehiger Command.

### Continue Variations: motivisches Auffuellen

Die vorhandene Motiv-, Rhythmus- und Periodenanalyse als Grundlage fuer ein
Composition Tool `Continue with Variations` verwenden. Statt den erkannten
Zyklus nur identisch oder gleichmaessig transponiert zu wiederholen, soll das
Tool kontrollierte Varianten erzeugen: `A A A'`, Call-and-Response, Fill am
Phrasenende oder eine schrittweise Verdichtung und Ausduennung.

Die Variation braucht bewusst musikalische Leitplanken statt Zufallsnoten:

- Rhythmische Einsaetze wahlweise festhalten oder mit einstellbarer Staerke
  variieren; Downbeats und charakteristische Motivanker bevorzugt bewahren.
- Tonhoehen aus dem erkannten Intervallvorrat ableiten, Tonumfang begrenzen und
  optional eine spaetere Harmonie-/Skalenanalyse beruecksichtigen.
- Instrument-, Volume- und sichere Effektwechsel als Teil des Motivs verstehen;
  kanalgebundenen Effekt-State und Songflow-/Timing-Effekte konservativ behandeln.
- Ein deterministischer Seed muss jede Variante reproduzierbar, testbar und per
  Undo als einen atomaren Command behandelbar machen.

UI-Idee: Variationstyp (`subtle`, `fill`, `response`, `evolve`), Staerke und Seed
im rechten Edit-Surface anzeigen; `Regenerate` erzeugt eine neue Preview, erst
`Apply` schreibt. Ohne Auswahl reicht das Ziel bis zum Pattern-Ende, mit Auswahl
bleibt die Variante exakt auf deren Row-Spanne begrenzt. Phase 1 bleibt
kanalbezogen, die patternweite Variante baut spaeter auf `Continue Phase 2` auf.

### Pattern-Region-Manipulationen systematisch vervollstaendigen

Pattern-Manipulationen nicht mehr einzeln nur fuer den zuerst benoetigten Scope
entwickeln, sondern jede Operation gegen dieselbe Scope- und Semantik-Matrix
pruefen. Der konkrete Anlass war, dass Command-Pfeiltasten zunaechst nur eine
Zelle verschoben: Seit 2026-07-22 funktioniert Move atomar auch fuer rechteckige,
mehrkanalige Selektionen. Dieselbe Luecke existiert bei weiteren naheliegenden
Editor-Operationen noch.

| Operation | Zelle | Rechteck | Mehrere Kanaele | Stand / Luecke |
| --- | --- | --- | --- | --- |
| Clear | ja | ja | ja | vorhanden |
| Cut / Copy / Paste | ja | ja | ja | vorhanden; Paste nur als Replace |
| Move | ja | ja | ja | vorhanden; Grenze reject, Ziel overwrite |
| Transpose | ja | ja | ja | vorhanden |
| Duplicate | nein | nein | nein | auffaellige Basisluecke |
| Instrument setzen / ersetzen | ja / Spalte | nein | nein | Rechteck-Scope fehlt |
| Einzelne Felder loeschen | ja | nein | nein | Field-Mask fuer Rechtecke fehlt |
| Rows einfuegen / loeschen | nein | nein | nein | Ripple-Semantik fehlt |
| Inhalt rotieren | Spalte / Pattern | nein | nein | Rechteck mit Wrap fehlt |
| Zeitlich umkehren | nein | nein | nein | fehlt |
| Repeat / Fill | nein | nein | nein | Motiv oder Clipboard kacheln fehlt |
| Werte interpolieren / skalieren | Spezialfaelle | nein | nein | allgemeine Operation fehlt |
| Double-Time / Half-Time | nein | nein | nein | Zeitraster-Transformation fehlt |
| Paste Mix / Insert | nein | nein | nein | transparente und Ripple-Modi fehlen |

Prioritaet 1, erwartbare Grundoperationen:

1. **Duplicate Rectangle:** Standard-`Cmd-D` auch im Pattern aktivieren, Quelle
   erhalten, Kopie direkt unter die Auswahl schreiben und anschliessend die Kopie
   selektieren. Ohne Platz die ganze Operation ablehnen, nicht abschneiden.
2. **Insert / Delete Rows mit Ripple:** innerhalb der ausgewaehlten Kanaele um
   die Selektionshoehe verschieben und den frei werdenden Bereich leeren. Ohne
   Selektion auf eine Row im aktuellen Kanal anwenden.
3. **Field Operations:** Note, Instrument, Volume oder FX innerhalb eines
   Rechtecks gezielt loeschen; ausgewaehltes Instrument auf alle passenden
   Zellen einer Region setzen oder vorhandene Instrumentnummern remappen.

Prioritaet 2, deterministische musikalische Transformationen:

1. **Rotate Rectangle:** Inhalt innerhalb der Region horizontal oder vertikal
   mit Wrap rotieren; klar von Move ohne Wrap unterscheiden.
2. **Reverse Time:** Row-Reihenfolge der Region umkehren; optional spaeter
   Channel-Reihenfolge spiegeln.
3. **Repeat / Fill Selection:** Quellmotiv oder Clipboard so oft wiederholen,
   bis die Zielregion exakt gefuellt ist.
4. **Paste Modes:** `Replace`, `Mix` (leere Quellzellen transparent) und `Insert`
   mit Ripple als explizite, nicht implizit wechselnde Modi.
5. **Interpolate / Scale:** Volume und Effektargumente pro Kanal zwischen
   Endpunkten interpolieren beziehungsweise relativ skalieren. Noteninterpolation
   erst mit klarer Skalen- und Rundungssemantik ergaenzen.
6. **Double-Time / Half-Time:** ganze Zellen samt Instrument, Volume und Effekt
   zeitlich strecken oder komprimieren; Kollisionen und ausgeduennte Rows muessen
   vorab als feste Policy definiert sein.

Gemeinsame Core-Basis statt neuer Sonderpfade: Ein `PatternRegionEditor` soll
eine normalisierte Row-/Channel-Region plus `PatternFieldMask` erhalten. Jede
Transformation deklariert explizit:

- Grenzverhalten: `reject`, `clip` oder `wrap`.
- Kollisionsverhalten: `overwrite`, `mix` oder `swap`.
- Betroffene Felder: komplette Zelle oder Note / Instrument / Volume / FX.
- Ergebnisfokus: Selektion erhalten, mitbewegen oder auf die Ausgabe setzen.
- Verhalten bei wiederverwendeten Pattern-IDs; keine stillschweigende Kopie,
  ausser der konkrete Command verspricht eine unabhaengige Pattern-Instanz.

Alle Mutationen bleiben deterministisch, atomar undo-faehig und laufen ueber die
Command-Schicht. Menue, Tastatur und Hardware duerfen keine eigene Mutation
implementieren.

Verbindliche Testmatrix fuer jede regionale Operation:

- `1x1`, `Nx1`, `1xN` und `NxN` inklusive All-Channel-Selektion.
- Leere Zellen innerhalb der Region und komplett leere Regionen.
- Ueberlappende Quelle und Ziel sowie bereits belegte Zielzellen.
- Obere, untere, linke und rechte Grenze.
- Vorwaerts und rueckwaerts aufgezogene Selektion.
- Cursor- und Selektionsposition nach Apply sowie Undo / Redo.
- Korrekte Invalidierung importierter Perioden bei Tonhoehen-Aenderungen.
- Realtime-Song-Refresh und identisches Ergebnis fuer Tastatur, Menue und
  Hardware-Command.

Die generative Ebene (`Continue Variations`, Humanize, probabilistische Fills)
baut spaeter auf dieser deterministischen Region-Basis auf und bleibt als eigene
Werkzeugklasse von geometrischen beziehungsweise wertbasierten Transforms
getrennt.

### Mix- und Headroom-Heatmap

Host-seitig grob berechnen, wo viele laute Transienten gleichzeitig starten, wo
Clipping/Masking wahrscheinlich ist oder wo ein Kanal im Mix untergeht. Als
dezente Row-/Beat-Heatmap statt als Mixing-Automatik.

### Frequency-Clash Overlay

Sample-Spektren grob voranalysieren und im Pattern markieren, wenn aktive Stimmen
im selben Frequenzbereich konkurrieren, z. B. Kick/Bass oder Noise-Snare/Hi-Hat.
Nur als optionale Diagnose, nicht als permanenter Normalmodus.

### Arrangement-Reach-Through fuer Ghost Flags

Ghost Flags pattern-uebergreifend erweitern: aktive Stimmen vom vorherigen
Arrangement-Pattern oben ins aktuelle Pattern hineintragen und ausgehende Tails
unten in die naechste Position zeigen. Wichtig: Das ist Phase 2/3 der Analyse und
braucht saubere Songflow-Semantik.

### Per-Channel Waveform-Lanes und Summenanzeige

Eine Pseudospalte im Pattern zeigt pro Kanal die vom Host vorausgerenderte
Waveform/Energie vertikal entlang der Rows. Direkt hinter der Row-Spalte zeigt
eine Summenanzeige den Mix aller Kanaele. Das koennte die resultierende Musik
sichtbar machen, statt nur Pattern-Events zu zeigen.

Stand Phase 1:
- Implementiert als editor-only Approximation in `PatternWaveformLaneAnalyzer`.
  Sample-Frames, Tonhoehe, Volume, Start-Offset und Sample-Loops fliessen ein;
  geloopte Stimmen laufen bis zur naechsten Note oder bis zum Pattern-Ende.
- Das Pattern-Grid zeigt pro Kanal eine violette Lane vor der Note und eine
  gruene Summen-Lane direkt hinter den Row-Nummern.
- View > Pattern Overlays schaltet die Lanes zwischen Energy und Waveform:
  Energy zeichnet Peak-/Impact-Balken, Waveform zeichnet signed Min/Max-Amplitude
  um die Spurmitte. Laute Buckets zeichnen in beiden Modi farbintensiver.
- Die Ziel-Playroutine und der OCS-Export bleiben unberuehrt.

Offene Fragen:
- Wird sie aus einem schnellen Offline-Preview pro sichtbarem Pattern gerendert
  oder aus analytischen Voice-Spans approximiert?
- Zeigt die Summenanzeige Peak, RMS, Headroom oder eine Mini-Waveform?
- Wie werden Mute/Solo, Pattern-Loop, Tempo/Speed und Live-Instrument-Edits
  invalidiert und gecacht?
- Soll Phase 2 pattern-uebergreifende Tails und Songflow-Effekte in diese Lanes
  einbeziehen?

## Arranger

### Maus-Lasso für Positions-Range-Selektion

**Stand:** Die Positions-Range-Selektion im Arranger ist über **Shift-Cursor** und
**Shift-Klick** umgesetzt, ebenso alle Edit-Verben auf Ranges (s. `MENU_EDIT_PLAN.md`,
Phase 2). Es fehlt nur noch die **Maus-Lasso**-Geste.

**Was zu tun ist:** Eine Hybrid-Drag-Geste über dem Arranger-Grid
(`SidebarOrdersSection`, `ContentView.swift`):
- Drag auf einer **nicht** selektierten Position → Marquee-Select (Anker = Press-Tile,
  Kopf = Tile unter dem Zeiger) via `model.updateMouseOrderSelection(anchor:current:)`
  (existiert bereits).
- Drag auf einer **selektierten** Position → den Block verschieben (Reorder). Für
  Einzelposition reicht `moveOrder`; für eine Mehrfach-Range braucht es einen neuen
  Core-Command (z. B. `moveSelectedOrders(to:)`).

**Knackpunkt:** Ersetzt das jetzige per-Tile-System-`.onDrag`/`.onDrop` (sonst
Gesten-Konflikt) und braucht Frame-Hit-Testing der Tiles (PreferenceKey +
`coordinateSpace`). Auf macOS scrollt der `ScrollView` per Wheel/Trackpad, nicht per
Drag → kein Scroll-Konflikt. Sollte am laufenden Fenster iteriert, nicht „blind"
gebaut werden.

## Performance (Playback-Smoothness, Stand Juli 2026)

Die großen Fanout-Probleme sind behoben (heiße Audio-Engine, Lane-Cache,
granulare `@Observable`-Beobachtung, Menü-Projektion — Regeln dazu in
`AGENTS.md`, Abschnitt „Observation granularity rules"). Verbliebene, kleinere
Hebel, falls Playback-Rendering nochmal auffällt:

### Pattern-Grid-Draw pro Row (~3 ms)

`PatternGridDocumentView.draw` kostet pro Playhead-Row ~3 ms, dominiert von
Textzeichnen (`drawText`/`textRect`). Nächste Hebel: engere Dirty-Rects (nur
alte + neue Playhead-Row invalidieren), Row-Layer-Caching, oder
NSAttributedString-Layout-Cache pro Zellinhalt. Der allererste Volldraw nach
App-Start kostet einmalig ~25-50 ms (kalte CoreText-Glyph-Caches).

### Ghost-Flags analysieren pro Body-Eval

`PatternGhostFlagAnalyzer.analyze` läuft bei jeder `PatternGridView.body`-
Auswertung (~0,2-0,4 ms). Könnte wie die Waveform-Lanes über einen
Equality-Key-Cache laufen (`PatternWaveformLaneCache` als Vorlage).

### Launch-Automation mountet kein Fenster

`--open/--play/--auto-nav` beim App-Start verhindern aktuell, dass das
Hauptfenster erscheint (auf unverändertem HEAD reproduziert, Ursache unklar —
macOS-26-Verhalten?). Die reinen Perf-Argumente (`--perf-stderr`,
`--perf-view-counters`, `--perf-file`) sind nicht betroffen. Bis zur Klärung
für Messläufe: App ohne Automation starten und Playback per Space-Keystroke
(System Events) treiben; Counter-Summary kommt beim App-Quit.

## Instrumenteneditor: Resampling & Plugin-Integration

Drei Ausbaustufen, aufsteigend nach Aufwand. Gemeinsame Basis: Alle drei sind
**destruktive Offline-Operationen** auf `SampleInstrument.frames: [Float]` —
kein Realtime-Plugin-Routing im Playback-Pfad. Das passt zum Tracker-Modell
(ProTracker-Sample-Editor-Denke) und lässt Playback-Engine und OCS-Export
unberührt.

### Stufe 1: Resampling im Instrumenteneditor

**Implementiert (2026-07-21):** `SampleResampler` (PaulincheEngine,
`AVAudioConverter` mit Mastering-SRC, linearer Fallback, unit-getestet)
plus `SampleInstrument.applyResampledFrames` (skaliert Region-, Loop- und
Varianz-Marker mit, Core-getestet). UI: „Resample"-Menü in der
Destructive-Card des Sample-Editors mit Paula-sinnvollen Zielraten
(28 604 „Paula max", 22 050, 16 574 „Paula C-4", 11 025, 8 363 „MOD C-3"),
undoable über den Snapshot-Pfad. Bewusst offen: Pitch-Bake/„tune to root
note" als eigener Schritt.

Ursprüngliche Notiz: Sample auf eine Ziel-Samplerate (oder direkt auf
eine Paula-Period-Rate) umrechnen, wahlweise mit Pitch-Bake. Nutzen:
Speicher sparen für den OCS-Export, Aliasing-Kontrolle, „tune to root
note".

**Machbarkeit: trivial bis moderat.** Die Interpolations-Grundlage existiert
schon zweimal im Projekt: `resampleLinear` im TargetLab und der
Mix/Resample-Pfad aus `MIX_INSTRUMENT_PLAN.md`. Für bessere Qualität als
linear: `AVAudioConverter` (Apple-SRC, mehrere Qualitätsstufen) oder
vDSP-basiertes Polyphase-Filtering — beides ohne neue Dependencies. UI:
ein `EditorSection`-Block mit Zielrate/Zielnote + Vorher/Nachher-Audition
über die bestehende Preview-Engine. Undo über den bestehenden
Command-/Snapshot-Pfad.

### Stufe 2: FX-Plugins aufs Sample anwenden (destruktiv)

Ein Effekt-Plugin (EQ, Kompressor, Reverb, …) offline über das Sample rendern
und das Ergebnis als neue Frames übernehmen.

**Machbarkeit: gut — aber als Audio Units, nicht VST.** Technische Realität
auf macOS:
- **AU (AUv2/AUv3) ist der native Weg.** `AVAudioUnitComponentManager` listet
  installierte Effekte, `AVAudioEngine` im
  `manualRenderingMode(.offline)` rendert Buffer → Effekt → Buffer ohne
  Echtzeit-Zwang. Alles Apple-Framework, keine Dependency, aus Swift direkt
  nutzbar. Plugin-UIs: AUv3 liefern `requestViewController` (out-of-process,
  crash-sicher), AUv2 brauchen ein gehostetes Cocoa-View/`AUGenericView` in
  einem eigenen Fenster.
- **VST3-Hosting wäre ein C++-Brocken** (Steinberg-SDK, GPLv3 oder
  proprietäre Lizenz, eigener Hosting-Layer, in SwiftPM via C++-Interop
  mühsam) — und praktisch überflüssig: so gut wie jedes macOS-Musik-Plugin
  liegt auch als AU vor. Empfehlung: Feature „Plugin FX" nennen und AU
  hosten; VST3 nur erwägen, falls konkrete AU-lose Plugins auftauchen.

Handwerkliche Details, die den Aufwand bestimmen: Tail-Rendering (Reverb/Delay
über das Sample-Ende hinaus rendern, bis Stille erkannt ist), Stereo→Mono-
Reduktion (Paula ist mono), Preset-Persistenz (`AUAudioUnit.fullState` im
Instrument ablegen, damit „reapply" möglich ist), Offline-Render off-main.
Sandbox ist kein Thema (Dev-App unsandboxed; AUv3 laufen ohnehin
out-of-process).

### Stufe 3: Samples aus Instrument-Plugins generieren

Ein Software-Instrument (AU Music Device) hosten, Note(n) via MIDI anschlagen,
offline rendern, Ergebnis als `SampleInstrument` importieren — „Synth →
Sample" als erstklassiger Weg, Amiga-taugliches Material zu erzeugen.

**Machbarkeit: gut, gleiche Infrastruktur wie Stufe 2.** `kAudioUnitType_MusicDevice`
instanziieren, im Offline-Modus `scheduleMIDIEventBlock` (Note-on → Haltezeit →
Note-off → Tail) und Buffer einsammeln. Danach durch die Stufe-1-Pipeline:
Mono-Reduktion, Normalisierung, optional Resampling auf Zielrate und
Loop-Punkt-Suche (Zero-Crossing-Snap existiert schon für die Loop-Beacons).
UI-Fragen: Notenwahl/Velocity/Haltedauer, Render-Länge, und ob mehrere
Keyzonen gesampelt werden sollen (Multisampling wäre Phase 2 — das
Datenmodell kennt bisher ein Sample pro Instrument).

**Empfohlene Reihenfolge:** 1 → 3 → 2. Resampling ist fast geschenkt und
sofort nützlich für den OCS-Export. Sample-Generierung (3) hat den größten
kreativen Hebel und braucht kein Plugin-UI-Hosting im ersten Wurf (Generic
View reicht zum Preset-Wählen). Destruktive FX (2) sind dieselbe Technik plus
Tail-/Preset-Handling. Gemeinsamer erster Baustein für 2+3: ein kleiner
`AudioUnitOfflineHost` in `PaulincheEngine` (Discovery, Instanziierung,
Offline-Render, Preset-State) — separat testbar mit Apples eingebauten AUs
(`AUDelay`, `DLSMusicDevice`), damit CI keine Third-Party-Plugins braucht.

### AU-Hosting-UX: Bestandsaufnahme und Hebel (2026-07-21)

**Stand:** Stufe 2 und 3 sind funktional geliefert (Effect-Chain-Bake im
Sample-Editor via `AUEffectChainView`; AU-Instrument-Import inkl.
nachgeschalteter Effektkette via `AUInstrumentImportAssistant`; Live-Preview
und Offline-Bake mit `fullState`-Kopie auf frische Instanzen). Die **UX ist
der Engpass**, nicht die Engine:

- **Sheet-Verschachtelung bis Ebene 3.** Story A: Editor-Fenster → Sheet
  „Apply Effects" → Sheet Picker *oder* Sheet „Edit…". Story B:
  Hauptfenster → Assistant-Sheet (drei Wizard-Steps, ideal 700×640) →
  Picker-/Edit-Sheets obendrauf. Plugin-Arbeit in Modal-auf-Modal.
- **Plugin-UIs sind zerquetscht und nicht resizable.**
  `AudioUnitViewControllerHost` (in `AudioUnitParameterHostView.swift`)
  ignoriert `preferredContentSize`/Autolayout der AU-View komplett; im
  Assistant steckt die Instrument-UI in einem `ScrollView` mit
  `minHeight: 220`, Effekt-UIs in einem 520×480-Sheet. Ein Diva/Kontakt-UI
  (1000×700+) ist damit unbenutzbar.
- **Ketten sind transient.** `effectSlots` leben nur solange der
  Assistant/das Bake-Sheet offen ist; nichts ist benennbar, speicherbar
  oder wiederverwendbar. Ein zweiter Bake derselben Kette = alles neu
  zusammenklicken.

**Hebel 1+2+3 sind implementiert (2026-07-21, siehe
`AU_WINDOWING_PLAN.md`):** Hebel 3 als „AU Studio"-Fenster statt
Wizard-Sheet (Kette links, Render/Review rechts, Picker als einziges
verbliebenes Sheet) inklusive des MIDI-Bonus: KONTROL-Keybed und
MASCHINE-Pads spielen das geladene AU polyphon, die zuletzt gespielte Note
wird Render-Note. **Hebel 4 ebenfalls implementiert:** `AUChainPreset`
(Component-Identität + `fullState`-Blob je Slot) mit User-Bibliothek
`AUChainPresetStore` (ein Binär-Plist pro Preset unter Application Support,
Same-Name-Save ersetzt), `AUChainPresetLoader` mit sauberem
Missing-Plugin-Zustand (fehlende Komponenten werden übersprungen und
namentlich gemeldet); das „Chains"-Menü sitzt im AU Studio (Instrument +
Effekte) und im Bake-Sheet (nur Effekte). Damit ist die
AU-Hosting-UX-Sektion abgearbeitet.

**Ursprünglicher Stand Hebel 1+2:** `AUPluginWindowManager` öffnet je Plugin-UI ein
eigenes resizables NSWindow in AU-Wunschgröße (Kaskade
preferred/fitting/frame in `AUPluginWindowSizing`, PaulincheEngine,
unit-getestet) und folgt AUv3-`preferredContentSize`-Änderungen; „Edit…"
im Chain-View und die Instrument-UI des Assistants (jetzt kompakte Karte
mit „Open Plugin UI") nutzen ihn; Teardown über die bestehenden
Lifecycle-Pfade. Offen bleiben Hebel 3+4:

**Hebel, nach Wirkung sortiert:**

1. **Plugin-UIs in echte, resizable Fenster** statt Sheets — ein Fenster
   pro offener Plugin-UI (macOS-13-`WindowGroup(id:for:)` mit Slot-Referenz
   als Value, oder `NSPanel`-Controller für mehrere gleichzeitig). Löst
   Verschachtelung *und* Sichtbarkeit in einem Schnitt; Instrument-UI und
   Effekt-UI können nebeneinander offen sein, während die Preview läuft.
   Das ist das etablierte DAW-Paradigma (floating plugin windows).
2. **AU-Wunschgröße respektieren.** Host-View muss die initiale Größe aus
   `preferredContentSize`/`view.fittingSize` übernehmen und Live-Resizes
   der AU verfolgen (KVO auf `view.frame` bzw.
   `preferredContentSizeDidChange`), Fenster mit
   `windowResizability(.contentSize)` bzw. Min/Max ans Plugin koppeln.
   Ohne (2) zeigt auch ein eigenes Fenster nur beschnittene UIs — (2) ist
   Voraussetzung dafür, dass (1) trägt.
3. **Wizard → ein „AU Studio"-Fenster.** Statt drei Steps im Sheet: links
   die Kette (Instrument-Slot + Effekt-Slots, Reorder/Bypass), zentral die
   Plugin-UI der Auswahl, unten Note/Velocity/Hold + Render, Review-Waveform
   inline. Die bestehenden Engines (`AudioUnitInstrumentPreviewEngine`,
   `AudioUnitEffectChainPreviewEngine`, `AudioUnitOfflineRenderer`) bleiben
   unverändert — es ist reine Präsentations-Umschichtung. Bonus in gleicher
   Baustelle: MIDI-Keybed in die AU-Preview routen (heute nur ein
   „Hold to Preview"-Button; die App hat MIDI-In längst).
4. **Kette als persistentes Modell.** `AUChainPreset` = pro Slot
   (Component-Identität + `fullState`-Blob, Property-List-serialisierbar)
   plus Name — als Projekt-Anhang und/oder User-Bibliothek. Assistant und
   Bake-Sheet konsumieren dasselbe Modell; „Re-Bake mit anderer Note/Länge"
   und späteres Multisampling (mehrere Keyzonen) fallen daraus ab.
   Vorsicht: Component kann deinstalliert sein → sauberer
   Missing-Plugin-Zustand.

Kleinere Griffe im Vorbeigehen: `AudioUnitDiscovery.instruments()` wird im
Choose-Step pro Body-Eval neu gescannt (cachen); Picker als Popover statt
Sheet; Note-Picker (0–127-Menü) durch MIDI-Learn/Keybed ersetzen.

**Empfohlene Reihenfolge: 2 → 1 → 3 → 4.** (2) ist klein und macht (1)
erst wirksam; (1)+(2) beseitigen den akuten Schmerz; (3) räumt den Flow
auf; (4) ist der strategische Ausbau Richtung wiederverwendbarer
Sound-Design-Pipelines.

## Erledigt: Langsame Timbre Sweeps sprangen bzw. froren ein (behoben 2026-08-09)

Gelöst per Tick-Dezimierung wie unten vorgeschlagen; Details und Messwerte in
`SLOW_SWEEP_FIX_PLAN.md`. Die Diagnose bleibt hier stehen, weil die Grenzen
des Tick-Makros auch für künftige Modulationen gelten.

### Ursprüngliche Diagnose

**Symptom:** Ein langsamer Timbre Sweep läuft kurz sauber und fängt dann an zu
springen; bei Hold bleibt er stattdessen stehen, bevor er End erreicht.

**Ursache:** `WavetableMacroCompiler` legt eine Tick-Tabelle mit fester
50-Hz-Auflösung und harten Obergrenzen an: `maxOneShotTicks = 160` (3,2 s) und
`maxLoopTicks = 128` (2,56 s). Alles, was länger dauert, wird abgeschnitten —
nicht gestreckt. Messwerte (16-Frame-Bank, Frame-Index pro Tick):

| Loop-Modus | Grenze | Verhalten darüber |
|---|---|---|
| Ping-Pong | 1,28 s | Sprung um 13 Frames bei 2,56 s, dann Neustart |
| Repeat | 2,56 s | Sprung um 10 Frames bei 2,56 s |
| Hold | 3,2 s | friert bei Frame 8/15 ein, erreicht End nie |

Ping-Pong ist am frühesten betroffen, weil sein voller Zyklus die doppelte
Dauer ist. Ein Kommentar an `maxLoopTicks` dokumentiert bereits denselben
Fehler in seiner früheren Ausprägung (64-Tick-Cap schnitt langsames PWM an) —
die Grenze wurde damals nur angehoben, nicht beseitigt.

**Vorschlag (Tick-Dezimierung):** Statt die Tabelle weiter zu vergrößern (kostet
Amiga-RAM linear) bekommt das Makro einen Teiler `ticksPerEntry`: ein Eintrag
je N Ticks, den der Player N Ticks lang hält. Genau bei langsamen Modulationen
ist die 50-Hz-Auflösung ohnehin verschenkt — ein 4-s-Ping-Pong (8 s Zyklus,
400 Ticks) passt bei N = 4 in 128 Einträge und bleibt mit 12,5 Hz immer noch
feiner als die Frame-Schritte. Betroffen: `WavetableTickMacro.entryIndex`
(Division), der Compiler (kleinstes passendes N wählen), der OCS-Player (ein
Zähler pro Tick — Rasterbudget beachten). Der Host-Runtime-Pfad läuft über
`entryIndex` und bekommt es geschenkt.

**Dringlichkeit steigt mit dem Beat-Sync:** Beat-synchrone Sweeps machen lange
Dauern erst bequem erreichbar (4 Beats bei Speed 6 sind schon 1,92 s, also
über der Ping-Pong-Grenze).

## Wavetable-Synthese: On-the-fly-Waveform-Modifikation

Ergänzung (nicht Ersatz) zu den statischen, host-vorgebackenen Timbre-Bänken
(`WavetableEditor.timbreBank` + `WavetableMacroCompiler`). Idee aus der
Original-Cornucopia-Playroutine: die Waveform-Bytes zur Laufzeit im Puffer
modifizieren, statt nur den `AUDxLC`-Pointer auf einen vorgebackenen Frame zu
setzen.

**Der entscheidende Unterschied ist Gedächtnis.** Die statische Bank ist
*gedächtnislos*: Frame N hängt nur von den Parametern ab. Damit ist jeder
LTI-Effekt (Filter inkl. Resonanz) und jede Ringmodulation ein Snapshot und
lässt sich vorbacken — genau das machen wir jetzt, zu Nullkosten (Pointer-Swap,
Paula latcht klickfrei beim Loop-Wrap). On-the-fly kann dagegen
*statusbehaftet* sein: Frame N hängt vom *modifizierten* Ergebnis von Frame N−1
ab (Rückkopplung, sich über die Haltezeit entwickelnder Klang, IIR mit echtem
Zustand). Merksatz: **Alles Gedächtnislose kann man backen; nur Statusbehaftung
(und Speicher) rechtfertigt on-the-fly.** Das „auf N Frames gequantelt"-Argument
gegen die Bank ist schwach — bei 16–32 Frames hört man die Stufen nicht, und
sonst erhöht man einfach `frameCount`.

**Rechenzeit (PAL-68000 ≈ 7,09 MHz, Rasterzeile ≈ 450 Zyklen ≈ 40–55 mittlere
Instruktionen; Tick-Budget ~10–20 Zeilen, aktuell 14 bei vier Makro-Kanälen):**
- Nur vorgerechnete Bytes in den Puffer kopieren: billig (ein paar hundert Zyklen).
- Pro-Sample-DSP (echter 1-Pol-Filter `y += (x−y)>>k`): ~8–9 Rasterzeilen **pro
  Stimme**. **Eine** Stimme passt bequem; **vier** Stimmen (~34 Zeilen) sprengen
  das Budget. → Realistisch nur 1–2 Stimmen oder sehr billige Per-Sample-Ops
  (XOR/Maske/Decimate ~15 Zyklen/Sample).

**Zwei echte Kosten:**
1. *Paula-Rewrite-Hazard* (nie den gerade gelesenen Puffer beschreiben) — bei uns
   bereits gelöst: wir swappen schon `AUDxLC` pro Tick fürs Frame-Scanning, Paula
   latcht klickfrei beim Wrap. On-the-fly nutzt dieselbe Disziplin: in einen
   (Ping-Pong-)Scratch-Puffer rechnen, Pointer swappen. Zusatz: 1–2 kleine Puffer
   pro Stimme (64–256 B). Infrastruktur steht.
2. *Host-Parität* — der teuerste Punkt: `WavetableSynthRuntime.renderChip` spielt
   heute trivial das Makro nach; on-the-fly zwingt den Mac, dieselbe Integer-DSP
   frame-genau mitzurechnen, sonst bricht WYSIWYG. Das verdoppelt Implementierungs-
   und Testfläche **pro Operator** → Operator-Menge klein und exakt-integer halten.

**Speicher:** on-the-fly braucht 1–2 Puffer/Stimme (~128–512 B) statt der
Bank (bis ~2 KB/Instrument, von TargetLab als `chipRAMBytes` gezählt). Echter
Vorteil auf 512K-OCS.

**CPU-Strategie — Amortisierung über die Ticks:** Der Player läuft als 50-Hz-Demo
einmal pro Frame; die Zeit *zwischen* den Frames gehört der Demo, nicht uns. Der
nutzbare Slack ist der Kopfraum *innerhalb* des Per-Frame-Rasterbudgets, und der
ist ungleich verteilt: der Row-Tick (Tick 0) ist die Spitze (~14 Zeilen: Event-
Decode + bis zu 4 Paula-Retriggers), die Effekt-Ticks liegen bei ~9–10. Ein
Pro-Sample-DSP auf alle vier Frames zu legen sprengt das Budget; ihn auf einen
Frame zu legen spikt. Die Lösung: die Wave-Neuberechnung **über die `speed` Ticks
einer Row amortisieren** — z. B. einen 256-Byte-Puffer über 6 Ticks à ~43 Byte/
Tick rechnen, sodass die neue Welle rechtzeitig zur nächsten Row fertig ist und
kein einzelner Frame spikt (insbesondere nicht der ohnehin volle Row-Tick).
Vorbild ist der schon existierende Mechanismus: `ChannelDMADelay`/
`ChannelLoopDelay` verteilen DMA-Restart und Loop-Register-Rewrite bereits über
Frames. Ping-Pong-Puffer + Pointer-Swap am Loop-Wrap (steht schon) macht die
amortisierte Berechnung tearing-frei; Live-Ops bevorzugt auf die Effekt-Ticks
legen, den Row-Tick-Peak meiden.

**Empfehlung — Hybrid, bewusst asymmetrisch:** Bänke bleiben Default und tragen
die Hauptlast (alle vier Kanäle, Filter-Sweeps, Ringmod — gratis, sicher,
gebaut). On-the-fly als opt-in, budgetierter Zusatz genau für die Klasse, die
Bänke nicht können. Minimaler erster Wurf:
- **Ein statusbehafteter „Living Filter"**: rekursiver 1-Pol-Tiefpass, pro Frame
  auf den Puffer angewandt, Zustand über die Haltezeit getragen (Klang wird umso
  runder/dunkler, je länger die Note steht; mit Feedback ein anschwellendes
  Pfeifen). Das ist der Cornucopia-Trick und die eine Sache, die eine Bank
  prinzipiell nicht abbilden kann.
- **Harte Budgetgrenze** (z. B. max. 2 Live-Op-Stimmen), von TargetLab erzwungen
  und gewarnt.
- **Bitcrush/Decimate weglassen** — gedächtnislos und damit bakebar, lohnt die
  doppelte Parität nicht.

**Umfang:** überschaubar (Modell-Feld + ein Player-Operator + Host-Zwilling +
TargetLab-Budget + Fixture/Trace), deutlich kleiner als die Chip-Synthese, weil
die Swap-Infrastruktur schon steht.

**Trigger/Reihenfolge:** erst die aktuelle statische Synthese anhören. Fehlt
konkret die „lebendige, atmende" Bewegung, die nur Statusbehaftung liefert, dann
gezielt den Living-Filter bauen. Klingen die gebackenen Sweeps schon lebendig
genug, spart man sich die doppelte Host-Parität.

**Update 2026-07-09:** Die hier genannten Budgetzahlen sind frisch bestätigt,
aber der Kopfraum ist seitdem kleiner geworden — der EC0-Note-Cut-Fade
(`Paulinche_ApplyTickEffects`, selbes Datum) hat bereits ein paar Zyklen vom
„~9-10 Zeilen"-Effekt-Tick-Spielraum verbraucht (brauchte ein `d6`-Gate, um
`06-dense-four-trigger` nicht über sein Budget zu schieben). Vor dem Bau des
Living-Filters neu vermessen, nicht diese Zahlen fortschreiben. Dafür jetzt
deutlich schneller: `make ocs-smoke-trace` bootet alle 11 Smoke-Fixtures in
einem FS-UAE-Lauf statt elf einzelnen (siehe Makefile) — der naheliegende Weg,
um jede Änderung an `Paulinche_ApplyTickEffects` sofort gegenzuprüfen.

**Beschlossener Plan (2026-08-04): Amortisierung zuerst, Optimier-Lauf als
Gate.** Der Dense-Four-Trigger-Sentinel misst inzwischen 15 von harten 20
Zeilen — ein naiver Per-Sample-1-Pol (~8-9 Zeilen/Stimme) passt damit nicht
einmal einstimmig in den Peak-Tick. Der Weg zum Living-Filter führt deshalb
zwingend über die im CPU-Strategie-Absatz beschriebene Amortisierung: die
Filter-Anwendung auf die Effekt-Ticks einer Row verteilen (Row-Tick-Peak
komplett meiden; frameSize 64 bei Speed 6 ≈ 13 Bytes ≈ 1-2 Zeilen pro
Effekt-Tick), Ergebnis via bestehendem Ping-Pong/Pointer-Swap am Loop-Wrap
klickfrei aktivieren. Klanglicher Trade-off, bewusst akzeptiert: der Filter
schreitet effektiv einmal pro Row voran (bei Speed 6/125 ≈ 8 Schritte/s) —
„atmet" hörbar und bleibt in der 50-Hz-Ästhetik. Reihenfolge:
1. Der ohnehin fällige Player-Optimier-Lauf plus Neuvermessung — **erledigt
   2026-08-04**: Der Lauf fand den Sentinel bei 26 Zeilen (Regression durch
   die Post-Juli-Features) und drückte ihn auf 17; Effekt-Ticks idlen bei
   6-7 (vorher 9-12), die härtesten Fixtures (Makro-Quartett, Native
   Note-Off) liegen exakt bei 20. Wichtigste Maßnahmen: Inlining der
   unbedingten Per-Tick-Subroutinen (Restore/Volumes/Stats/Event-Loop),
   Settle-Fenster-Verrechnung statt Frisch-Busy-Wait (VPOSR-Snapshot am
   Stop), Unity-Shortcuts für Gain- und Makro-Scales, Trace-Bookkeeping
   aus dem Messfenster in den Serializer verlagert, und als Durchbruch die
   **compile-time Row-Stop-Maske** im bislang ungenutzten Alignment-Byte
   des Row-Streams: ein DMACON-Write stoppt alle sicher retriggernden
   Kanäle am Row-Anfang, das gesamte Event-Processing zahlt ins
   Paula-Settle-Fenster ein. Parity: 10/10 Fixtures bit-genau. Für den
   amortisierten Living-Filter (~1-2 Zeilen pro Effekt-Tick, eine Stimme)
   ist damit realer Kopfraum vorhanden; der Vier-Trigger-Row-Tick bleibt
   mit 17-20 die Grenze, die das Living-Filter-Messfixture (Punkt 2)
   gezielt prüfen muss.
2. Ein neues Worst-Case-Messfixture „dense-four-trigger + eine amortisierte
   Live-Op-Stimme", damit die Living-Filter-Entscheidung auf gemessenen
   Zahlen steht.
3. **Host-seitiges A/B-Experiment als Gate (beschlossen 2026-08-04):**
   Bevor irgendein Player-Operator entsteht, den Carry-over-Filter als klar
   markiertes, nicht exportierbares Audition-Experiment in
   `WavetableSynthRuntime` stecken und auf der Bench gegen eine gebackene
   Konvergenz-Bank A/B hören — mit echtem Groove, nicht mit gehaltenen
   Einzelnoten. Nur wenn die Performance-Abhängigkeit hörbar trägt, wird
   die doppelte Parität bezahlt.
4. Erst danach der minimale Living-Filter — **umdefiniert auf die
   unbakebare Klasse** (Analyse 2026-08-04): Der ursprüngliche Wurf
   (1-Pol, Zustand nur über die Haltezeit, Reset am Trigger) erweitert die
   Synthese nicht — ein iterierter 1-Pol konvergiert asymptotisch und ist
   als 32-stufige Konvergenz-Bank mit `holdEnd` audibel identisch bakebar;
   dasselbe gilt für konvergierendes Feedback (Bahn deterministisch pro
   Tick → Host simuliert und backt Keyframes). Genuin neu und deshalb der
   eigentliche Umfang: (a) **Zustandserhalt über Trigger hinweg** (per
   Instrument reset/carry — dieselbe Zeile klingt je nach Vorgeschichte
   anders, ein Sound „ermüdet" im Groove), (b) **begrenztes
   Über-Unity-Feedback / nichtlineare Byte-Ops** (nicht-konvergierende,
   nie wiederholende Bahnen, die keine endliche Bank darstellen kann).
   Ausbaustufe zwei: Laufzeit-Kopplung (Cutoff folgt der aktuellen
   Periode nach Glide/Vibrato). Weiterhin: genau ein Operator, maximal
   1 Live-Op-Stimme, TargetLab-erzwungen; Host-Zwilling in
   `WavetableSynthRuntime` — die Parity-Traces vergleichen den
   Post-Tick-Wavetable-State bereits, das Testgerüst existiert.
Der reine „runder je länger die Note steht"-Use-Case wird unabhängig davon
zu Null Rasterzeilen bedient: als Editor-Baustein „Filter-Decay in Bank
backen" (Konvergenz-Bank generieren statt live filtern).

Auch als Kontext, warum „einfach live nachbauen, was der Host beim Filter
macht" nicht in Frage kommt: der Host-Filter (`WavetableEditor.filteredCycle`)
ist eine echte DFT — Analyse- und Resynthese-Summe über alle Harmonischen,
grob `2 × frameSize × (frameSize/2)` Trig-Auswertungen pro Frame, mal bis zu
32 Frames pro Bank. Selbst der hier vorgeschlagene 1-Pol-Living-Filter ist
davon weit entfernt (O(frameSize) statt O(frameSize²)) — er approximiert den
Host-Filter grob, reproduziert ihn nicht.

### PWM+Sinus klingt stufenartig — Ursache gefunden (2026-07-14)

Am Gerät gemeldet: PWM mit Sinus-LFO klingt stufig statt weich. Zwei
unabhängige, konkrete Ursachen gefunden — keine davon ist die oben behandelte
Frame-Bank-Größe (die bleibt bei 16–32 unhörbar, das ist nicht das Problem
hier):

**1. Zeitliche statt räumliche Quantelung (`.chip`-Playbackstyle, Default seit
`Instrument.swift:573`).** `WavetableMacroCompiler.compile` rechnet den
PWM-LFO nur einmal pro 50-Hz-Tick aus (`tickRate = 50.0`,
`WavetableMacroCompiler.swift:56`), nicht pro Sample. Die UI erlaubt PWM-Rate
0…20 Hz mit Default 2.0 Hz (`WavetableSynthEditorView.swift:392,395`). Bei
2 Hz Default ergibt das nur `50/2 = 25` Ticks pro LFO-Zyklus
(`WavetableMacroCompiler.swift:86`), bei 20 Hz nur noch 3 Ticks — für eine
Sinusform (nichtlineare Ableitung, schnellste Änderung am Nulldurchgang,
Verweildauer an den Extrema) ist das deutlich zu grob für einen glatten
Eindruck, besonders im mittleren/oberen Rate-Bereich. Der Smooth-Playbackstyle
ist davon nicht betroffen — dort läuft der PWM-LFO pro Sample
(`WavetableSynthRuntime.swift:67-78`, kein Tick-Raster). Sprich: „nicht in
jedem Raster" (Nutzer-Vermutung) trifft es genau — die Rasterung existiert nur
im Chip-Pfad, ist aber deutlich zu grob für die per UI erlaubten PWM-Raten.
Der 50-Hz-Tick selbst ist historisch korrekt (Paula-VBlank) und soll bleiben;
mögliche Fixes eher UI-seitig (PWM-Rate-Obergrenze im Chip-Modus realistisch
begrenzen, z. B. auf ~3–5 Hz) oder durch Interpolation zwischen den beiden
Ticks umgebenden Frames statt Nearest-Neighbour-Rundung
(`WavetableMacroCompiler.swift:135`, `Int(framePosition.rounded())`).

**2. Echter Bug — PWM und Frame-Scan schließen sich im Smooth-Pfad gegenseitig
aus.** `WavetableSynthRuntime.sampleValue` (`WavetableSynthRuntime.swift:131-154`)
wählt die Wellenform-Erzeugung über `if wavetable.waveform == .noise { … }
else if pwmCapable && pwm.isEnabled { rampValue(...) } else {
sampledFrameValue(...) }` — ein `if/else if`. Ist PWM aktiv, läuft
`sampledFrameValue`/`activeFramePosition` (der Frame-Scan-Pfad) nie, Frame-Scan
wird also stillschweigend komplett abgeschaltet, sobald PWM zusätzlich aktiv
ist. Der Chip-Pfad (`WavetableMacroCompiler.entry`,
`WavetableMacroCompiler.swift:113-134`) macht es richtig: PWM/Timbre-Sweep
setzt die Basis-Frameposition, Frame-Scan wird danach mit `+=` addiv
draufgerechnet. Das beantwortet die zweite Frage direkt — mindestens diese
eine Effektkombination ist im Smooth-Modus nicht additiv, obwohl sie es im
Chip-Modus ist. Andere Kombinationen geprüft und für korrekt befunden:
Vibrato + Pitch-Envelope summieren sich richtig im Halbton-Raum vor der
gemeinsamen `midiFrequency`-Umrechnung (`WavetableSynthRuntime.swift:73-77`);
Tremolo ist eine unabhängige multiplikative Stufe auf die Amplitude, nicht auf
die Wellenform (`amplitudeMultiplier`, `WavetableSynthRuntime.swift:256-260`);
Noise-Burst addiert sich korrekt auf das Ergebnis jeder Wellenform-Verzweigung
(`WavetableSynthRuntime.swift:151-153`).

**Umgesetzt (2026-07-14, noch nicht am Gerät gehört — nächster Test steht aus):**
- Punkt 2 gefixt: `sampleValue` treibt PWM jetzt (bei mehr als einem Frame und
  ohne aktive Timbre-Generatoren) dieselbe `framePosition`-Achse wie der
  Chip-Pfad, Frame-Scan addiert seinen Versatz `+=` obendrauf, aufgelöst über
  die schon vorhandene `sampledFrameValue`-Interpolation. Der Ein-Frame-Fall
  (keine Bank vorhanden) bleibt bei der alten analytischen `rampValue`-Formel.
  Alle 77 `PaulincheEngineTests` inkl. Realtime/Offline-Identitätstest grün.
- Punkt 1 (zeitliche Rasterung) bleibt bestehen — das ist die authentische
  Paula-Grenze und soll es bleiben —, aber die **Defaults** wurden an die
  bereits vorhandene, offenbar von Hand austarierte Weisheit der Presets
  angeglichen: PWM-„Initialize"-Rate 2,0 Hz → 0,625 Hz (25 → 80 Ticks/Zyklus,
  exakter 50-Hz-Teiler wie bei `slowPWM`), Frame-Count-Minimum 8 → 32
  (`WavetablePWMModulation`-Struct-Default und `initializeSynthModulation` in
  `PaulincheAppModel.swift`). Neuer UI-Warnhinweis im PWM-Card: Chip-Modus +
  Rate > 1,5 Hz zeigt "Above ~1.5 Hz the 50 Hz chip tick grid audibly steps —
  use Smooth for a continuous sweep at this rate." Bereits gespeicherte
  Instrumente behalten ihre alte Rate/Frame-Count (Persistenz) — nur frisch
  initialisierte oder neu decodierte PWM-Blöcke profitieren automatisch.
- Warum Vibrato/Tremolo bei identischem 50-Hz-Raster smooth bleiben, PWM aber
  nicht: Tonhöhe/Lautstärke sind zwischen zwei Ticks weiterhin hörbar
  kontinuierlich (Paula spielt mit konstanter Rate/Pegel bis zum nächsten
  Tick), PWM springt dagegen pro Tick auf eine andere Wellenform/Obertonstruktur
  — das Ohr ist für Klangfarben-Sprünge deutlich empfindlicher als für
  Tonhöhen-/Lautstärke-Stufen derselben Rate. Kein Implementierungsfehler,
  Wahrnehmungsphysik.
- In-App-Hilfe (`HelpContent.swift`) bei der Gelegenheit geprüft und
  nachgezogen: Sektionsliste im Instrument-Editor-Artikel nannte nur 9 von 12
  Cards (Amp Env, Pitch Env, Noise Burst fehlten), der Chip-vs-Smooth-Abschnitt
  erklärte nicht, warum PWM empfindlicher ist als Vibrecho/Tremolo, und die
  Recipes-Liste hatte für jede andere Technik ein Preset-Beispiel außer PWM
  trotz eigenem Lob der Slow-PWM/Square-PWM-Presets an anderer Stelle. Alle drei
  ergänzt. Nebenbefund: die Doku beschrieb PWM+Frame-Scan schon immer als
  additiv kombinierend (Zeile 321) — das war also die ganze Zeit der Anspruch,
  nur der Smooth-Pfad hat ihn bis eben nicht erfüllt.

### Sanftes Einschwingen periodischer Modulatoren

**Vollständig implementiert 2026-07-21 (Fade In + Delay).**

PWM, Vibrato, Tremolo und Frame Scan können pro Note zunächst ihre Tiefe bei 0
halten (`Delay`) und sie anschließend weich auf den Zielwert anheben (`Fade
In`). Der LFO läuft darunter phasenrichtig weiter, sodass sein späteres
Einsetzen auch bei Tempo-Sync auf dem Beat-Raster bleibt. 0 für beide Parameter
behält das bisherige sofortige Verhalten.

Die Rampe gehört in die gemeinsame Wavetable-Makro-Kompilierung, damit Host,
Offline-Render und OCS dieselben 50-Hz-Schritte spielen und der Amiga-Player
keine zusätzliche Laufzeitlogik bezahlen muss. Alle vier Modulations-Cards
verwenden dieselbe kompakte Delay-/Fade-In-Komponente. Die Makro-Gesamtgrenze
deckt jetzt die vollständige One-Shot- plus Loop-Strecke ab, damit lange Onsets
keine langsame LFO-Periode am Loop abschneiden.

### Tempo-Sync für periodische Modulatoren (Rate als Beat-Vielfache)

**Stufe 1 (Rate-Sync) implementiert 2026-07-20, Bench-Abnahme steht aus.**
Alle vier Modulatoren (PWM, Vibrato, Tremolo, Frame Scan) tragen ein
optionales `beatSyncPeriod` (1/8 … 8 Beats pro Periode, Sync-Picker im
jeweiligen Card, Hz-Row wird währenddessen gedimmt). Kernvereinfachung
gegenüber dem ursprünglichen Entwurf unten: das Macro ist tick-indiziert
und ein Beat ist `rowsPerBeat × speed` Ticks — **BPM-unabhängig**, Tempo-
wechsel stimmen automatisch, nur Speed und Taktart gehen in die
Umrechnung ein (`PlaybackTiming.ticksPerBeat`, Groove über die mittlere
Row-Länge). Auflösung einmalig an den Grenzen mit Song-Kontext
(`resolvingBeatSyncedRates`): beide Song-Renderer beim Note-Trigger (mit
der dann aktuellen Speed — Fxx-Wechsel greifen ab dem nächsten Trigger),
alle Audition-/Preview-Pfade im Model (Dokument-Grid), Lane-/Ghost-
Analyzer, OCS-Exporter (Basis-Speed des Songs — ein Macro pro Instrument,
mitten im Song wechselnde Speeds ändern die exportierte Periode nicht).
Render-Pfad und Macro-Cache sehen nur aufgelöste Hz — Beat-Sync kostet
auf dem Render-Weg nichts. Die PWM-Rasterungs-Warnung rechnet jetzt aus
der effektiven Tick-Periode. Persistenz abwärtskompatibel (fehlender Key
= Free/Hz).

**Stufe 2 (Phasen-Anker) host-seitig implementiert 2026-07-20.**
Anker-Semantik: deterministischer Grid-Seed `patternRow × Basis-Speed`
(Groove/Fxx gehen bewusst nicht in den Seed ein — nominales Raster,
damit der Wert compile-zeit-konstant pro Pattern-Event ist). Der Anker
wirkt **ab dem ersten Loop-Wrap** des Macros: One-Shot-Teil (Envelope!)
und der erste lineare Loop-Durchlauf spielen wie kompiliert, danach
rastet der Loop-Zyklus auf das Grid — Sechzehntel-Stakkato über einer
2-Beat-PWM lässt die PWM durchlaufen statt pro Note neu zu starten.
Implementierung: `WavetableTickMacro.entry(atTick:anchorTick:)`,
Anker-Feld im Render-State + Voice-Spiegel beider Renderer (Seed am
Trigger, identische Logik, Parity-Test mit Off-Grid-Note). Audition
bleibt unverankert (Phase 0, wie spezifiziert).

**Stufe 2 im OCS-Player implementiert (2026-07-21), Trace-verifiziert.**
Umsetzung wie entworfen: Jedes Row-Event trägt ein vorberechnetes
Loop-Wiedereintritts-Wort (`$ffff` = unverankert), der Note-Trigger armiert
es per Kanal (`Paulinche_ChannelMacroLoopReentry`), und der **erste**
Macro-Wrap nach dem Trigger springt dorthin; jeder spätere Wrap auf den
normalen `loopStart` (jeder volle Durchlauf ist exakt eine Loop-Länge —
identisch zur Host-Semantik `entryIndex(atTick:anchorTick:)`, kein divu
zur Laufzeit). Note-only-Zellen lösen ihr Instrument über die
Kanal-Erinnerung **innerhalb des Patterns** auf; Pattern-Einstiegsnoten
ohne bekannte Instrumentenherkunft bleiben unverankert (Order-abhängige
Vorgänger, Pattern wird nur einmal emittiert) — dokumentierter Rest,
identisch zum Vor-Anker-Verhalten. Die TargetLab-Warnung ist entfernt.

Dabei nötig geworden und miterledigt: Der Player war seit den
Hybrid-Erweiterungen über dem Raster-Budget (Fixture 10 maß 21/20 auf
allen Trigger-Rows, unbemerkt — der Trace-Lauf war nicht wiederholt
worden). Drei Maßnahmen bringen alle 15 Fixtures wieder unter das harte
Limit, Fixture 10 exakt auf 20: (1) Lea-Kaskaden auf die kontiguierlichen
Kanal-Arrays gefaltet (eine Basis + Displacements, Trigger-Pfade und
`ApplyWaveMacros`); (2) Event-Anker-Wort läuft in a4 statt über
Scratch-Memory; (3) der DMA-Restart ist in Begin/Finish gesplittet:
DMACON-On sofort, Paulas Pointer-Latch-Fenster vergeht während
`ApplyWaveMacros` echte Arbeit tut, `Finish` wartet nur den Rest nach
(Zeitstempel statt zweitem Busy-Wait) und `RefreshLoops` überspringt
AUDxLC für Kanäle, deren lebendes Macro den Pointer im selben Tick
selbst setzt. Musikzähler aller Fixtures unverändert.

Ursprüngliche Notiz (2026-07-20):

Alle periodischen Effekte der Wavetable-Synthese — PWM, Vibrato, Tremolo,
Frame-Scan, künftige LFOs — geben ihre Rate heute ausschließlich in Hz an.
Musikalisch will man die Periode oft ans Tempo koppeln: eine PWM-Periode über
2 Beats, Vibrato in Achteln, ein Frame-Scan, der genau einen Takt durchläuft.

**Modell:** pro Modulator ein Rate-Modus `Hz` | `Beats` mit musikalischen
Werten (z. B. 1/8, 1/4, 1/2, 1, 2, 4, 8 Beats pro Periode). Persistenz
erweitert die bestehenden Modulation-Structs abwärtskompatibel; gespeicherte
Instrumente laden unverändert als Hz.

**Umrechnung:** `tickHz = BPM × 0,4` (125 BPM → 50 Hz); ein Beat ist
`rowsPerBeat × speed` Ticks (Speed 6, 4 Rows/Beat → 24 Ticks; `rowsPerBeat`
aus der Taktart ableiten, vgl. `beatInterval` beim Beat-Stripe). Damit sind
Beat-Raten im Chip-Modus **exakte ganzzahlige Tick-Perioden** — phasenstabiler
und authentischer als jede Hz-Angabe, und die PWM-Stufigkeit entschärft sich
musikalisch von selbst (2 Beats = 48 Ticks/Zyklus, weit über dem
25-Tick-Minimum des alten 2-Hz-Defaults).

**Zwei Sync-Tiefen, getrennt entscheidbar:**

1. **Rate-Sync (Minimum):** Die Frequenz folgt dem Songtempo, auch bei
   Fxx-Tempo-/Speed-Wechseln mitten im Song; die Phase startet wie heute pro
   Note (inkl. der bestehenden Startphasen-Varianz).
2. **Phasen-Anker (Ausbaustufe):** Die LFO-Phase hängt an der
   songpositionsbasierten Beat-Phase, sodass jede Row dieselbe Phase trifft —
   deterministisch für Offline-Render und Export. Braucht eine Semantik für
   Audition ohne laufenden Transport (Fallback: Phase 0 beim noteOn) und
   verwandtschaftlich dieselbe Beat-Phasen-Quelle wie der Eintrag
   „Pattern-Beat-Zeilen zwischen App und Hardware angleichen".

**Host-Parität:** `WavetableMacroCompiler`, Realtime-/Offline-Renderer und
OCS-Export müssen dieselbe Periode aus (BPM, Speed, Taktart) ableiten und
Tempowechsel an derselben Songposition nachvollziehen. Audition ohne
Transport nutzt das Tempo des Dokuments. Seit der Entscheidung, den
Smooth-Playbackstyle zu entfernen (siehe unten), ist das nur noch in
Chip-Semantik zu bauen — exakt ganzzahlige Tick-Perioden, keine doppelte
Zeitbasis.

**UI:** im jeweiligen Modulations-Card ein Einheiten-Toggle Hz ↔ Beats;
Beat-Werte als diskrete Liste statt Freitext. Der bestehende
Chip-Rasterungs-Warnhinweis (PWM > 1,5 Hz) entfällt im Beat-Modus, wenn die
resultierende Tick-Periode lang genug ist — die Warnbedingung dann aus der
Periode statt aus der Hz-Zahl ableiten.

**Abnahme:** Realtime/Offline-Paritätstest für beide Rate-Modi, Test mit
Tempo- und Speed-Wechsel mitten in der Periode, Chip-Fixture mit exakter
Tick-Periode, Bench-Hörtest (PWM in Beats gegen die alte Hz-Stufigkeit).

### Implementiert: Noise Burst entfernt (2026-07-20)

Der Noise-Burst-Block war ein trojanisches Pferd: Nach dem Smooth-Removal
wurde er erstmals im Chip-Preview hörbar (und klang gut) — aber er ist
Per-Sample-Rauschen *gleichzeitig* zur periodischen Welle, was ein
Paula-Kanal live nicht kann, und der OCS-Export verschiffte nur einen
`bakedPlaceholder` (nackte Frames, kein gebackener Burst): Auf echter
Hardware spielte so ein Instrument kommentarlos ohne Burst. Entfernt aus
Modell (Decode toleriert den alten `noiseBurst`-Key), Runtime, Editor-Card,
TargetLab (Wavetables sind jetzt immer macro-expressierbar, kein
`bakeRecommended`-Grund mehr) und Hilfe. Der Klang kommt OCS-echt wieder:
siehe „Hybrid-Instrument" → Noise-Burst-Prelude als erster Schnitt.

### Implementiert: Smooth-Playbackstyle entfernt (2026-07-20)

Umsetzung am selben Tag, alle Phasen aus `SMOOTH_REMOVAL_PLAN.md`:
Loop-Wrap-Latch im Chip-Renderer (siehe nächster Eintrag, erledigt),
`playbackStyle` komplett aus Modell/UI/TargetLab/Hilfe entfernt (Decode
toleriert den alten Key), Per-Sample-Pfad gelöscht, Tests auf
Chip-Semantik umgestellt (inkl. neuem Latch-Regressionstest). Bewusste
Abweichung: der Noise Burst wird jetzt additiv im Chip-Pfad gerendert —
vorher war er Smooth-only und im Chip-Preview stumm; er bleibt die eine
dokumentierte Host-only-Ausnahme (TargetLab: `bakeRecommended`).
**Bench-Abnahme steht aus.** Ursprüngliche Entscheidungsnotiz:

Paulinche ist ein OCS-Tracker; der Smooth-Pfad kostet für jedes künftige
Synthese-Feature doppelte Implementierungs- und Paritätsfläche (der
PWM+Frame-Scan-Bug vom 14.07. existierte nur dort). Der Zensus
(`SMOOTH_AB_BENCH.md`) zeigt: das Produktivmaterial ist bereits vollständig
Chip, Smooth lebt nur noch in Legacy-Fixtures über den Decode-Fallback
(`Instrument.swift`, fehlender `playbackStyle`-Key → `.smooth`).
Bench-Urteil: die 50-Hz-Stufen stören weniger als die Knackser — und die
Knackser sind größtenteils ein Host-Emulationsfehler (siehe nächster
Eintrag), kein OCS-Verhalten. Umsetzung: `SMOOTH_REMOVAL_PLAN.md`
(Knackser-Fix zuerst, dann Einweg-Migration `.smooth` → `.chip`,
Per-Sample-Pfad, TargetLab-Sonderfälle, Editor-Toggle und Hilfe-Copy
entfernen).

### Implementiert: Chip-Preview latcht Frame-Swaps am Loop-Wrap (2026-07-20)

**Erledigt als Phase 0 des Smooth-Removals** — `activeChipFrameIndex` im
Render-State, gespiegelt in `RealtimeChannelVoice`/`OfflineRenderer`-Voice/
`AuditionVoice`, Frame-Wechsel wird nur noch am Phasen-Wrap übernommen;
Regressionstest `testTickBoundaryFrameChangeLatchesAtLoopWrap`.
Ursprünglicher Befund: `WavetableSynthRuntime.renderChip` wechselte den Bank-Frame
mitten im Wellenzyklus, sobald die Tick-Grenze fällt (`entry(atTick:)` pro
Sample, sofortiger `chipFrameValue`-Zugriff an der aktuellen Phase). Die
echte Paula latcht `AUDxLC` erst am Loop-Wrap — klickfrei, im Player-Asm
so dokumentiert und implementiert (`Paulinche_ApplyWaveMacros`). Der Host
knackst also an Stellen, an denen die Hardware still ist; der Kommentar
„What macOS plays here is what Paula plays" stimmt hier nicht.
Period-/Volume-Stufen an der Tick-Grenze bleiben — die schreiben auch auf
OCS sofort durch. Fix und betroffene State-Spiegelungen: siehe
`SMOOTH_REMOVAL_PLAN.md` Phase 0. Nebenbefund derselben Analyse: die
OCS-Playroutine moduliert bereits in jedem Tick (Macro-Advance am Ende von
`Paulinche_Tick`, auf Row- wie Effekt-Tick-Pfad) — dort ist nichts
nachzurüsten.

## Hybrid-Instrument (D-50-LA: Sample-Attack → modulierter Wavetable-Body)

**Status: kanonische Wavetable-Erweiterung implementiert (2026-07-21).**
`WavetableInstrument.attack` bettet optional einen eigenständigen PCM-Transienten
ein; reine Wavetables bleiben ohne Migrationsfeld unverändert. Der Mac-Editor
kann ein vorhandenes Sample-Instrument kopieren oder Audio direkt importieren
und bietet Level, Root Note, Fine Tune, Start, Ende und einen in Body-Zyklen
definierten Handoff-Crossfade. Body-Hüllkurven und -Modulation starten erst am
Handoff; Note-off während des Attacks lässt den Body nicht nachträglich
anspringen. Echtzeit, Offline-Render und Audition verwenden denselben Runtime-
Pfad.

KONTROL und MASCHINE haben direkt hinter SOURCE eine gemeinsame PCM-ATTACK-
Seite: E1 wählt die Sample-Quelle, E2-E7 editieren alle klangrelevanten
Parameter, F1/F2 blättern durch Sample-Instrumente und F3 entfernt den Attack.
Der OCS-Exporter normalisiert den Attack auf die Body-Abspielrate und schreibt
einen einzigen Paula-Puffer aus PCM-Prelude, gebackenem Crossfade und
Wavetable-Bank. Der Player benutzt Frame 0 als Repeat-/Makro-Basis und verzögert
das Makro anhand von Sample-Länge und Periode bis zum quantisierten Handoff;
kein zweiter Kanal und kein Laufzeit-Mixer sind nötig.

**Erster kleiner Schnitt: Noise-Burst-Prelude (notiert 2026-07-20, an der
Bench als klanglich „spitze" befunden).** Der frühere Noise-Burst-Block
(Rausch-Transient additiv über dem Body, entfernt am selben Tag — siehe
„Wavetable-Synthese") lässt sich OCS-echt als Minimal-Hybrid
wiederbeleben: Burst + Welle **summiert** in einen kurzen Attack-Prelude-
Puffer backen (One-Shot-Teil), danach Handoff auf die sauberen
Wavetable-Loop-Frames — ein Kanal, kein Laufzeit-Mischen, exakt die unten
beschriebene Mechanik, aber ohne Sample-Import und ohne Attack-Editor: der
Prelude wird aus dem vorhandenen Instrument generiert. Die bekannte
Komplikation gilt auch hier: die Prelude-Länge in Samples hängt von der
gespielten Periode ab. Als Einstieg in den Hybrid deutlich kleiner als das
volle D-50-Programm.

Roland-D-50-Trick (Linear Arithmetic): das Ohr erkennt ein Instrument fast nur am
**Attack-Transienten**. Ein echtes/gesampeltes Attack auf einen billigen,
geloopten Body gespleißt klingt „teuer" — behebt genau die klassische
Chiptune-Schwäche (Synth-Sounds ohne überzeugenden Anschlag).

**Warum es technisch gut passt.** Auf Paula ist die Grundmechanik schon da: ein
Kanal spielt eine One-Shot-Region und loopt danach eine zweite — exakt der
Sample-mit-Loop-Mechanismus (`RefreshLoops`). Der Hybrid verallgemeinert das:
1. Note-Trigger spielt das **Attack-Sample** (One-Shot, DMA — billigster Zustand).
2. Nach der bekannten Attack-Länge (Frames = Länge/Rate) **swappt der Player den
   `AUDxLC`-Pointer auf die Wavetable-Bank** und armiert das bestehende Tick-Makro.
3. Ab da scannt/moduliert das Makro den Body wie bei jedem Wavetable-Instrument.

Fast alles existiert bereits: der klickfreie **Pointer-Swap am Loop-Wrap**
(Frame-Scanning), der **Per-Channel-Makro-State** (`MacroCache/Ptr/Base/Pos`) und
die **Delay-Zähler** (`ChannelDMADelay/LoopDelay`) — „Attack-Countdown → Body
armieren" ist dasselbe Muster wie der gestaffelte DMA-Restart. CPU gratis (Attack
= Plain-Sample, Body = billige Makro-Register-Writes). Chip-RAM wie ein normales
gelooptes Sample (kurzes Attack ~0,1–0,5 KB + Body-Bank 1–2 KB). Host-Parität
überschaubar: Per-Voice-Phase „Attack (Sample-Pfad) → Body (Chip-Pfad)"; beide
Pfade existieren, Makro-Zeitursprung beim Handoff nullen.

**Der eine wirklich neue Teil:** der Handoff ist **frame-quantisiert** (±1 Frame
≈ 20 ms). Meist unhörbar (Transient klingt aus), aber ein harter Sync kann
klicken. Lösung: Handoff am nächsten Loop-Wrap, kurzer in den Body-Erstframe
gebackener Crossfade, oder Attack-Ende/Body-Start auf Pegel/Zero-Crossing matchen.
Das ist die eine Stelle, die man hören muss — der Rest ist Rekombination.

**Scoping:** Die **statische** Variante (Attack + fest geloopter Synth-Body) geht
heute schon von Hand (Sample-Instrument, Loop-Region = synthetischer Einzelzyklus)
— bringt aber keinen lebendigen Body. Der Wert ist der **modulierte** Body
(Attack-Sample → Wavetable-Body, der übers Makro sweept). Modell: **`Wavetable`
`Instrument` um ein optionales Attack-Sample erweitern** (statt drittem Typ — Body
ist ohnehin eine Wavetable, TargetLab/Exporter behandeln Wavetables schon):
Attack-Slot + Attack-Länge/Trim im Editor, im Player Countdown-und-Armieren, im
Host die Phasenumschaltung, plus Fixture/Trace für den Handoff. Später optional
Attack-Multisampling (starke Transposition verfärbt das Attack — Standard-
Sample-Kaveat).

**Priorität:** **über** der On-the-fly-Modifikation. Höherer musikalischer Hebel
(behebt die meistbemerkte Schwäche — den Anschlag), geringeres Risiko (kein
Per-Sample-DSP, sondern Wiederverwendung), spielt auf vorhandene Mechanismen ein.
Einziger neuer Baustein: der saubere Handoff. Insgesamt wahrscheinlich das beste
Preis-Leistungs-Verhältnis auf der Ideenliste.

**Trigger:** beim Hören der WT-Synthese bewusst auf den *Anschlag* der Pads/Leads
achten. Fehlt der überzeugende Attack, ist das das direkte Signal, diesen Hybrid
anzugehen.

## Multi-Window-Dokumente und Instrument-Drag zwischen Songs

**Priorität: ganz hinten; kein aktueller Umsetzungstermin.** Paulinche soll
langfristig mehrere Songs gleichzeitig in eigenen Dokumentfenstern öffnen
können. Der unmittelbare musikalische Gewinn wäre, Instrumente direkt zwischen
zwei sichtbaren Songs zu ziehen; Copy/Paste, getrennte Undo-Historien und
songbezogene Zusatzfenster sollen derselben Dokumentgrenze folgen.

Die vorhandene `PaulincheProjectDocument`- und `FileDocument`-Basis ist ein guter
Startpunkt, der Umbau geht aber deutlich über `Window` → `DocumentGroup` hinaus:

- Pro Dokument braucht es eine eigene Session mit Song, Cursor/Selektion, Undo,
  Save-State, Editorzuständen und Vorschauen. Recent Files, Einstellungen,
  Instrumentbibliothek und CompleteControl-Verbindung bleiben app-global.
- Menübefehle, Tastatur, Zusatzfenster und die Hardware-Projektion müssen immer
  auf die fokussierte Dokument-Session geroutet werden. Die physische Surface
  bleibt exklusiv beim aktiven Song.
- Audio braucht eine explizite Ownership-Regel. Empfohlener erster Schritt:
  Startet Song B, stoppt laufender Transport in Song A; keine gleichzeitige
  Wiedergabe mehrerer Dokumente im ersten Ausbau.
- Native `.paulinche`-Dateien öffnen jeweils ein Dokumentfenster. MOD/XM/S3M-
  Import erzeugt ein neues, ungespeichertes Paulinche-Dokument und darf nie in
  das Quellformat zurückspeichern.
- Der heutige Instrument-Drag transportiert nur eine quellmodell-interne UUID.
  Für Cross-Song-Drag muss er stattdessen einen vollständigen, versionierten
  `Instrument`-Payload unter einer eigenen UTType liefern. Das Ziel vergibt eine
  frische UUID und importiert über den vorhandenen undo-fähigen Command. Damit
  werden Sample- und Wavetable-Instrumente übertragbar; Drop auf freie Fläche
  kopiert, Drop auf ein Sample kann den bestehenden Mix-Dialog öffnen.

**Größenordnung:** etwa 3–4 Wochen für eine robuste Umsetzung einschließlich
Dokument-Lifecycle, Fokus-/Hardware-Routing, Audio-Arbitration, Instrument-Drag
und Regressionstests. Ein reines Multi-Window-MVP wäre schneller, soll aber
nicht vorgezogen werden, solange Save-, Audio- und Hardware-Semantik noch nicht
vollständig geklärt sind.

## MK2-Oszilloskop: Vollbild-Player-Modus auf beiden OLEDs

**Priorität: niedrig; kein aktueller Umsetzungstermin.** Ein dedizierter
Player-Modus, der beide 480×272-OLEDs als Vollbild-Oszilloskop nutzt —
sichtbar, sobald man nicht mehr editiert, sondern nur noch zuhört. Kein
Overlay, sondern ein Modus-Wechsel per Hardware-Taste oder Menü, damit die
Diffing-Optimierung des Pattern-Grids im Normalbetrieb unangetastet bleibt.

### Motivation

Das App-Oszilloskop (Metal, Phosphor-Persistenz, Bloom) ist ein
Transport-Bar-Element. Auf der Hardware gibt es keinen vergleichbaren
Live-Audio-Einblick — die OLEDs zeigen Pattern-Grid und Edit-Surface, die
VU-Meter laufen über F1–F4-LEDs oder die Aurora-Touch-Strip. Ein
Vollbild-Oszi wäre das visuelle Gegenstück zum „nur zuhören"-Zustand und
nutzt die beiden Displays als eine 960×272-Leinwand.

### Bandbreiten-Analyse

| Szenario | Bytes | Transferzeit | Fit |
|----------|-------|-------------|-----|
| Vollframe roh (960×272 RGB565) | 522.240 | ~33,5 ms | 30 Hz knapp über Budget |
| Mit adaptiver Encoding (Trace+Decay) | ~60–120 KB | ~4–8 ms | 30 Hz mit Headroom |
| XY/Lissajous-Modus (kompakte Kurven) | ~20–40 KB | ~2–3 ms | 30 Hz problemlos |

Der Schlüssel ist das adaptive Encoding (`MK2DisplayPacketCodec`): Der
Phosphor-Decay stabilisiert große Bereiche auf nahe 0, die zu Skip-Tokens
werden. Nur die aktive Trace-Linie und das noch nicht abgeklungene
Nachleuchten erzeugen Literale. Bei 30 Hz (Display-Tick-Default) reicht
die Bandbreite.

### Architektur

- **CPU-Rendering, nicht Metal.** Die OLEDs werden über USB mit RGB565-
  Bitmaps versorgt; ein GPU→CPU-Readback würde einen Sync-Stall verursachen.
  Stattdessen zeichnet ein CPU-Renderer direkt in `MK2PixelFrame`.
- **Neue `SurfaceSceneID`: `.oscilloscopePlayer`** — ein eigener
  Surface-Modus, umschaltbar per Hardware-Taste (z. B. SHIFT+SCENE) oder
  Menü. Beim Wechsel wird ein Vollframe gesendet (einmalig ~33 ms), danach
  laufen die inkrementellen Updates.
- **Datenquelle:** `consumeWaveformSnapshot(frameCount:)` durch den
  CompleteControl-Adapter, analog zu `ControlSurfaceMeterFrame`. Der
  Ring-Buffer im `RealtimePlaybackEngine` existiert bereits.
- **30 Hz** — das Display-Tick-Default reicht für eine Phosphor-Anzeige
  und halbiert die Bandbreite gegenüber 60 Hz.

### Rendering-Details

1. **Phosphor-Decay:** Pro Frame wird jeder Pixel der Region mit
   `decayFactor` multipliziert (RGB565 → Float → Multiply → RGB565).
   960×272 = 261.120 Pixel-Multiplikationen, < 2 ms auf CPU. Der
   `phosphorPersistenceSeconds`-Setting steuert den Decay-Faktor
   (`0.01^(1 / (seconds * 30))` bei 30 Hz).
2. **Trace-Linie:** 960 Samples (oder 480 pro Display) als grüne Linie
   (P31-RGB565) mit Bresenham zwischen benachbarten Punkten, additiv
   über den Decay gezeichnet. Adaptive Gain-Normalisierung wie im
   App-Oszi (Limiter-Style Attack/Release).
3. **Kein Bloom:** RGB565 kann kein HDR-Akkumulation. Die OLED-Version
   zeigt eine grüne Linie mit Nachleuchten auf schwarzem Grund — ehrlicher
   als das App-Oszi mit Bloom, aber genau das, was ein echtes analoges
   Oszi auch zeigt.
4. **Optional XY/Lissajous-Modus:** Linker Kanal auf X, rechter auf Y
   erzeugt geschlossene Kurven (wie im Oscillofun-Song). Besonders
   effektiv auf OLEDs, weil die Kurven kompakt sind und große schwarze
   Bereiche bleiben → Skip-Tokens → minimale Bandbreite.

### Platzierung im Kit2-DSL

Ein neues `MK2WaveformElement` (oder `MK2OscilloscopeElement`) im
KontrolSurfaceKit2-DSL, das eine Region des `MK2PixelFrame` mit
Phosphor-Decay und Trace-Linie füllt. Der Adapter baut die Szene auf,
wenn `.oscilloscopePlayer` aktiv ist, und der Surface-Tick treibt den
Render- und Diff-Zyklus.

### Modus-Wechsel

- **Einschalten:** Hardware-Taste (SHIFT+SCENE oder eine der freien
  Function-Tasten) oder Menüeintrag. Der aktuelle Surface-Modus wird
  gespeichert; beide Displays wechseln auf das Oszi-Vollbild.
- **Ausschalten:** Dieselbe Taste oder beliebige Navigationstaste, die
  den Pattern-Grid oder das Edit-Surface anfordert. Die Displays kehren
  zum vorherigen Modus zurück (Vollframe, einmalig ~33 ms).
- **Transport bleibt aktiv:** Play/Stop/Record funktionieren während des
  Oszi-Modus unverändert; nur die Display-Projektion ändert sich.

### Größenordnung

Etwa 1–2 Wochen für eine robuste Umsetzung: CPU-Renderer, Kit2-Element,
Surface-Scene-Mapper-Pfad, Modus-Wechsel-Logik, adaptiver Gain,
Phosphor-Decay, XY-Modus optional, Regressionstests für
Display-Diffing-Bandbreite und Modus-Wechsel-Stabilität.
