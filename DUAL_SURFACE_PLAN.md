# Dual-Surface Groundwork: KOMPLETE KONTROL MK2 + MASCHINE MK3 gleichzeitig

**Status: umgesetzt und bench-verifiziert am 2026-08-04.** Schritte A-C sind
geliefert (Fokustests grün, CompleteControl-Suite 396/396, beide Daemons
installiert, vier Displays spiegeln die Paulinche-Szene auf echter Hardware).
Der Abschnitt „Bewusst nicht in diesem Schritt" bleibt der offene Backlog.

Ziel: Die im Backlog ("KOMPLETE KONTROL MK2 + MASCHINE MK3: gleichzeitiger
Doppelbetrieb", Phase 1) und in CompleteControl
`Docs/Maschine-MK3-Simulator-Plan.md` (Phase 5) beschlossene Transport- und
Port-Grundlage umsetzen, so dass Paulinche beide Geräte gleichzeitig als
Spiegelbetrieb (Mirror) bedient. Kein Multi-Device-`ccd`; ein produktgebundener
Daemon je Gerät.

## Ist-Zustand (verifiziert 2026-08-04)

- Beide Geräte sind angeschlossen: S61 MK2 (`0x17cc:0x1620`) und MASCHINE MK3
  (`0x17cc:0x1600`). Ein root-`ccd` läuft auf
  `/var/run/kompletekontrol-libusb.sock` und öffnet wegen der
  Tabellenreihenfolge immer die MK2 (`libusb_open_known_device`,
  `KontrolUSB.c:460-488`).
- `KontrolUSBLibUSBSessionOpenForProduct` existiert (PID-genau, `0` = beliebig),
  hat aber keinen Swift-Aufrufer; `LibUSBDeviceSession.open()`
  (`KontrolDeviceSession.swift:63`) ruft die ungefilterte Variante.
- `ccd` kennt kein `--product`; `runIfRequested`
  (`KompleteKontrol.swift:655-669`) parst nur `--kk-libusb-daemon [socket]`.
- `MK2Surface2.Options` hat keinen Endpunkt; die Socket-Wahl ist implizite
  Auto-Discovery (`daemonSocketPathForNextAttempt`, `MK2Surface2.swift:460`),
  und `defaultDaemonSocketPath` ist ein prozessweites `static let` — zwei
  Surfaces in einem Prozess können heute nicht auf zwei Daemons zeigen.
- Paulinche besitzt genau einen `CompleteControlSurfaceAdapter`
  (`PaulincheApp.swift:698-716`); der Port ist output-only, Input läuft über
  den `EventSink`-Closure ohne Herkunft. `SurfaceID` existiert nirgends.
- Daemon-Lock, Socket-Kanäle (`.events`/`.display`/`.automation`) und die
  komplette Reconnect-Logik sind bereits **per Socket** gescoped — zwei
  produktgebundene Daemon-Prozesse sind strukturell vorbereitet.

## Architektur (unverändert aus den Plandokumenten)

```text
KONTROL S61 MK2 (USB)                MASCHINE MK3 (USB)
        |                                    |
ccd --product kontrol-mk2            ccd --product maschine-mk3
/var/run/kompletekontrol-libusb.sock /var/run/kompletekontrol-maschine.sock
        |                                    |
CompleteControlSurfaceAdapter A      CompleteControlSurfaceAdapter B
   (MK2Surface2, expliziter Socket)     (MK2Surface2, expliziter Socket)
                \                      /
               CompositeControlSurfacePort (SurfaceID-Fan-out/-Fan-in)
                              |
                    Paulinche Command-Layer
```

## Schritte

### A. CompleteControl: produktgebundener `ccd`

1. `KontrolDeviceFamily` bekommt `productIDs: [UInt16]`
   (mk2 → `[0x1610, 0x1620, 0x1630]`, mk3 → `[0x1600]`) und CLI-Alias-Parsing
   (`kontrol-mk2`, `komplete-kontrol-mk2`, `mk2`, `kontrol`; `maschine-mk3`,
   `mk3`, `maschine`).
2. `LibUSBDeviceSession.open(productID:)` auf
   `KontrolUSBLibUSBSessionOpenForProduct` führen; Familienauswahl probiert die
   PIDs der Familie der Reihe nach.
3. `ccd --kk-libusb-daemon <socket> --product <familie>`: Parsing in eine
   testbare Funktion extrahieren; Produkt bis in
   `DaemonHardware.openDeviceSession()` durchreichen (deckt Initial-Open und
   jeden Reconnect über `ensureSession`). `CCD_SIMULATE` bleibt unberührt.
   `daemonCommandSocketPath` überspringt `--`-Tokens bereits.
4. `MK2Surface2.Options.daemonSocketPath: String?` — gesetzt heißt: exakt
   dieser Endpunkt, keine Auto-Discovery, kein Simulator-Fallback, kein
   automatischer launchd-Start eines fremden Labels.
5. Launchd: bestehendes Label `media.vanille.kompletekontrol-libusb` bekommt
   `--product kontrol-mk2`; neues Label
   `media.vanille.kompletekontrol-maschine` auf
   `/var/run/kompletekontrol-maschine.sock` mit `--product maschine-mk3`.
   `install-daemon.sh` installiert beide.
6. Fokustests: CLI-Parsing, Familien-Aliase/PIDs, Options-Endpunkt.

### B. Paulinche: `SurfaceID` + `CompositeControlSurfacePort`

1. `SurfaceID` (PaulincheControl): stabiler String-RawValue, Konstanten
   `.kontrol`, `.maschine`.
2. `CompositeControlSurfacePort` (PaulincheControl, geräteunabhängig):
   - Mitglieder `[(SurfaceID, any PaulincheControlSurfacePort)]`.
   - Fan-out: `render(scene/frame)`, `renderPlaybackMeters`,
     `renderPlaybackLightGuide`, `showAbout`.
   - `presentConfirmation`: an das erste verbundene Mitglied, sonst erstes;
     genau eine Completion.
   - Aggregierter `connectionState` (Priorität: connected > connecting >
     retrying > hardwareOffline > stopped) + aggregierter Stream, der bei
     jeder Mitgliedsänderung feuert (löst app-seitig den Scene-Re-Render aus,
     genau wie heute bei Einzel-Reconnect).
   - `fleetStates`: Stream der per-Surface-Zustände für die UI.
3. Adapter: `CompleteControlSurfaceAdapter(daemonSocketPath:)` reicht den
   Endpunkt in `MK2Surface2.Options`.
4. App-Verdrahtung (`startCompleteControlIfNeeded`):
   - Endpunktauflösung: `KK_DAEMON_SOCKET` gesetzt → Single-Surface wie heute
     (Simulator-/Dev-Flows bleiben identisch). Sonst KONTROL auf dem
     Stock-Socket; MASCHINE-Mitglied nur, wenn
     `/var/run/kompletekontrol-maschine.sock` existiert (Daemon installiert).
     `PAULINCHE_KONTROL_SOCKET`/`PAULINCHE_MASCHINE_SOCKET` als explizite
     Overrides (leer = Surface aus).
   - Zwei Adapter, jeder mit eigenem `EventSink`-Closure, der die `SurfaceID`
     einfängt: `model.handle(event, from: .maschine)`. Kein Umbau des
     `ControlSurfaceEvent`-Enums; die Test-Literale bleiben gültig.
   - Splash auf beiden Adaptern.
5. `PaulincheAppModel.handle(_:from:)` (Default `.kontrol`): Herkunft in
   Trace/MIDI-Aktivität sichtbar machen; Fleet-Zustand
   `controlSurfaceFleet` für das Badge speichern.
6. Status-Badge: zeigt bei >1 Mitglied Fleet-Status („2 online", je Gerät ein
   Punkt/gerätespezifischer Fehler) statt einer einzelnen Gerätezeile.
7. Fokustests: Composite-Fan-out, Aggregatzustand, Confirmation-Routing,
   Fleet-Stream — mit Fake-Ports (neu, trivial dank Default-Implementierungen).

### C. Deployment + Smoke (diese Maschine)

1. `ccd` release bauen, nach `/usr/local/bin/ccd` installieren.
2. Beide LaunchDaemons laden (sudo); verifizieren: jeder Daemon öffnet genau
   sein Gerät (Logs: `device session ready model=…`), Sockets erreichbar.
3. Paulinche bauen und starten; beide Surfaces verbinden sich; kk-screen gegen
   beide Sockets zeigt die Paulinche-Szene auf vier Displays.

## Bewusst nicht in diesem Schritt (Backlog bleibt)

- Note-Ownership-Härtung: Für exakt MK2+MK3 sind die Voice-IDs bereits
  disjunkt (Keybed 0-127, Pads 128-143, Shortcut 144). Der bekannte
  AU-Studio-Pitch-Konflikt (Keybed-C4 vs. chromatisches Pad-C4) besteht schon
  heute und bleibt separater Backlog-Punkt; `SurfaceID` liegt danach als
  Schlüssel bereit.
- `Complementary`-Rollen/Vier-Display-Layout (Phase 2).
- Per-Surface-Modal-Semantik über das Erste-verbundene-Routing hinaus; ABOUT
  bleibt app-global.
- `MK2EncoderDetents.shared` ist prozessweit (Beschleunigungszustand über
  beide Geräte geteilt) — bekannte, kleine Einschränkung.
- Simulator-GUI-Instanzisolierung (CompleteControl Backlog Phase 5 Rest).
