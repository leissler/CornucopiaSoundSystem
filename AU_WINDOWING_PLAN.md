# AU Windowing — Plugin-UIs in echte Fenster, AU-Wunschgröße respektieren

> **Status: implementiert 2026-07-21, inkl. Nachtrag am selben Tag:**
> Der Plugin-UI/Parameters-Umschalter wurde wieder entfernt (Entscheidung
> Mickey: Plugin-UI wenn vorhanden, sonst Parameterliste — kein Modus), und
> **Hebel 3** ist umgesetzt: Der Wizard-Sheet ist durch das „AU Studio"-
> Fenster ersetzt (`AUStudioView`/`AUStudioModel`, eigenes Window-Scene
> `PaulincheWindowID.auStudio`; Kette links, Render/Review rechts).
> KONTROL-Keybed **und** MASCHINE-Pads spielen das geladene AU polyphon
> (`handleAUStudioControlEvent` interceptet Note-/Pad-Events, solange das
> Fenster offen ist; die zuletzt gespielte Note wird Render-Note); die
> `AudioUnitInstrumentPreviewEngine` ist dafür polyphon geworden.
>
> **Hebel 4 (Chain-Presets) ist ebenfalls geliefert:** `AUChainPreset` +
> `AUChainPresetStore` + `AUChainPresetLoader` in PaulincheEngine (getestet),
> „Chains"-Menü (`AUChainPresetControls`) im Studio und im Bake-Sheet.
>
> Abweichung vom ursprünglichen Plan: auf die
> zusätzliche `frameDidChangeNotification`-Beobachtung (AUv2-Resize-Pfad)
> wurde bewusst verzichtet — SwiftUI constrained die gehostete View ohnehin
> auf die Layout-Größe, sodass der Pfad nur Feedback-Schleifen riskiert
> hätte; AU-initiierte Resizes laufen über `preferredContentSize`-KVO,
> alles andere über den frei resizablen Fensterrahmen. Bench-Check offen.

Setzt Hebel 2 + 1 aus der Backlog-Sektion „AU-Hosting-UX" um. Ziel: kein
Plugin-UI mehr in einem Sheet, kein zerquetschtes Instrument-UI mehr —
jede geöffnete Plugin-Oberfläche lebt in einem eigenen, resizablen Fenster,
dessen Größe vom Plugin kommt. Hebel 3 (AU-Studio-Fenster statt Wizard) und
Hebel 4 (persistente Chains) bleiben bewusst außen vor; die Engines
(`AudioUnitInstrumentPreviewEngine`, `AudioUnitEffectChainPreviewEngine`,
`AudioUnitOfflineRenderer`) werden nicht angefasst.

## Ist (verifiziert)

- `AudioUnitViewControllerHost` (`AudioUnitParameterHostView.swift:63`) ist
  ein nacktes `NSViewControllerRepresentable` — `preferredContentSize` und
  Autolayout-Fitting-Size der AU-View werden ignoriert.
- Story A: Editor-Fenster → Sheet „Apply Effects" → „Edit…"-Sheet
  (520×480) mit dem Plugin-UI. Story B: Assistant-Sheet → Instrument-UI in
  `ScrollView` mit `minHeight: 220`; Effekt-„Edit…" als Sheet auf Sheet.
- `AudioUnitInstance` ist eine Klasse (Referenzidentität), Slots haben
  `AUEffectSlot.id: UUID`. Instanzen sind transient: sie sterben mit dem
  Assistant (`reset`/`teardown`) bzw. dem Bake-Sheet (`onDisappear`).

## Architektur

### Baustein 1: `AUPluginWindowSizing` (pure Funktionen, testbar)

Größenlogik ohne AppKit-Abhängigkeit in eine kleine Enum-Namespace-Funktion
ziehen:

```swift
enum AUPluginWindowSizing {
    static let fallback = CGSize(width: 480, height: 560)   // generic list
    static let minimum = CGSize(width: 320, height: 240)
    /// preferred > fitting > frame > fallback, geklemmt auf min…screen.
    static func initialContentSize(preferred: CGSize, fitting: CGSize,
                                   frame: CGSize, screenVisible: CGSize) -> CGSize
}
```

Damit ist die „AU ohne Wunschgröße"-Kaskade unit-testbar (AUv3 liefern
`preferredContentSize`, AUv2 oft nur eine View mit gesetztem `frame`,
Generic-Fallback hat gar nichts).

### Baustein 2: `AUPluginWindowManager` (@MainActor, AppKit)

Eigenes File `AUPluginWindowManager.swift`. Bewusst **NSWindow statt
`WindowGroup(id:for:)`**: Plugin-Fenster sind an transiente Instanzen
gebunden — Scene-basierte Fenster brächten State-Restoration nach Relaunch
(unerwünscht, Instanz weg), Registry-Indirektion über Codable-Values und
unklare Schließ-Semantik beim Sheet-Teardown. Der Manager macht Lifecycle
deterministisch:

- `open(instance: AudioUnitInstance, title: String)` — existiert schon ein
  Fenster für diese Instanz (`ObjectIdentifier`-Key): `makeKeyAndOrderFront`.
  Sonst: `requestViewController()` awaiten, Fenster bauen
  (`[.titled, .closable, .resizable]`, `isReleasedWhenClosed = false`),
  Content = `NSHostingController(rootView: AudioUnitParameterHostView)` —
  der bestehende Plugin-UI/Parameters-Umschalter bleibt damit erhalten.
  Initiale Content-Größe über `AUPluginWindowSizing`, Position: zentriert
  mit Kaskaden-Offset pro offenem Fenster.
- `close(instance:)`, `closeAll()` — von den Besitzern in deren
  Teardown-Pfaden gerufen.
- `NSWindowDelegate.windowWillClose` räumt den Dict-Eintrag auf, wenn der
  User selbst schließt.
- **AU-initiierte Resizes:** KVO auf `preferredContentSize` des
  AU-ViewControllers (AUv3-Weg) plus `NSView.frameDidChangeNotification`
  auf der AU-View (AUv2-Weg, `postsFrameChangedNotifications = true`).
  Auf Änderung `window.setContentSize` — aber nur, wenn das Fenster nicht
  gerade `inLiveResize` ist (sonst Feedback-Schleife mit User-Drag) und
  sich die Größe wirklich unterscheidet.

Ownership: **je ein Manager pro besitzendem Kontext** (Bake-Sheet und
Assistant-Model halten je eine Instanz), kein Singleton — dann ist
„Sheet zu ⇒ alle zugehörigen Plugin-Fenster zu" ein einziger
`closeAll()`-Aufruf im bestehenden Teardown.

### Baustein 3: Callsites umstellen

1. **`AUEffectChainSlotsView`**: `Edit…` ruft `manager.open(slot.instance,
   title:)` statt `editingSlotID`-Sheet; das `editorSheet` und sein State
   entfallen. `removeSlot` schließt das Fenster des entfernten Slots.
   Der Manager kommt als Parameter vom Besitzer. Der Add-Picker bleibt
   vorerst ein Sheet (eine Ebene, kein Plugin-UI — Hebel-3-Material).
2. **`AUEffectChainView`** (Bake-Sheet): hält `@State manager`;
   `onDisappear` → `closeAll()` zusätzlich zum Engine-Teardown.
3. **`AUInstrumentImportAssistantModel`**: hält einen Manager
   (`@ObservationIgnored`); `reset()`/`teardown()` → `closeAll()`.
   `chooseInstrument` schließt das Fenster der Vorgänger-Instanz.
4. **Assistant Play&Render-Step**: das eingebettete
   `AudioUnitParameterHostView` (ScrollView, `minHeight: 220`) wird durch
   eine kompakte Instrument-Karte ersetzt: Name, Hersteller,
   „Open Plugin UI"-Button → Manager. Patch-Browsing passiert im frei
   resizablen Plugin-Fenster, während das Sheet Note/Hold/Effects/Render
   behält. (Generic-Parameter-Zugriff steckt im Plugin-Fenster über den
   vorhandenen Umschalter.)

### Hebel 2 auch für den Embedded-Fall

`AudioUnitViewControllerHost` bekommt `sizeThatFits` (ProposedViewSize →
AU-Wunschgröße), damit ein künftiger Embedded-Einsatz (Hebel 3) die
richtige Idealgröße meldet; im Fenster-Kontext füllt er schlicht den
Content aus.

## Teardown-Matrix (alle Wege müssen Fenster schließen)

| Auslöser | Pfad |
| --- | --- |
| User schließt Plugin-Fenster | `windowWillClose` → Dict-Cleanup |
| Slot entfernt | `removeSlot` → `close(instance:)` |
| Bake-Sheet zu (Cancel/Bake) | `AUEffectChainView.onDisappear` → `closeAll()` |
| Assistant zu (Cancel/Create) | `assistant.teardown()` → `closeAll()` |
| Assistant `reset()` / neues Instrument | `closeAll()` bzw. `close(alt)` |

## Risiken

- `preferredContentSize`-KVO ist bei manchen AUv2-Wrappern stumm → deshalb
  zweigleisig mit Frame-Notification.
- Resize-Feedback-Schleife (AU reagiert auf User-Resize mit eigenem
  setFrame) → `inLiveResize`-Guard + Gleichheits-Check.
- Sheet blockiert das Elternfenster, Plugin-Fenster bleiben interaktiv —
  gewollt (DAW-Verhalten), aber Fokus/Key-Handling der Preview-Buttons
  bleibt im Sheet; keine Änderung nötig.
- AUv3 out-of-process Views können asynchron erst nach Fenster-Erstellung
  ihre echte Größe melden → genau dafür der Live-Resize-Pfad.

## Tests / Verifikation

- Unit: `AUPluginWindowSizing.initialContentSize` (preferred/fitting/frame/
  fallback-Kaskade, Clamping).
- Bestehende Suite bleibt grün (Engines unberührt).
- Bench (Mickey): Diva/Kontakt-artiges AU im Assistant öffnen — Fenster in
  Plugin-Größe, resizable, gleichzeitig Effekt-Fenster offen; Sheet-Wege
  zählen: nirgends mehr Plugin-UI in Sheet-auf-Sheet.
