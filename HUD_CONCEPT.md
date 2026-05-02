# HUD-Konzept — Realistic Liquid Filling

## Ziel

In einem Blick beim Befüllen / Entleeren erkennen:
- **Was** läuft (Mode + FillType)
- **Wie schnell** (Ist-Rate vs. Soll-Rate, Ramp-Status)
- **Wie weit** (Tank-Füllstand)
- **Wie lange noch** (ETA)

Ohne den restlichen HUD zu stören und ohne Zusatz-Info wenn nichts passiert.

---

## Layout-Mockup (Steady-State Befüllung)

```
                          (oben rechts, neben Tachoseite)
                          ┌───────────────────────────────┐
                          │ ⬇ BEFÜLLEN  ·  GÜLLE          │ ← Header (FillType-farbig)
                          ├───────────────────────────────┤
                          │      100 L/s   ┄ Soll 100     │ ← große Ist-Rate, kleine Soll
                          │ ▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰          │ ← Ramp-Progress 100 %
                          │                               │
                          │ Tank   12.480 / 30.000 L      │
                          │ ▰▰▰▰▰▰▰▰▰▱▱▱▱▱▱▱▱▱▱▱   42 %   │ ← Füllstand-Bar
                          │                               │
                          │ ETA    2:55                   │
                          └───────────────────────────────┘
```

## Layout-Mockup (während Ramp-Up)

```
                          ┌───────────────────────────────┐
                          │ ⬇ BEFÜLLEN  ·  GÜLLE          │
                          ├───────────────────────────────┤
                          │       45 L/s   ┄ Soll 100     │
                          │ ▰▰▰▰▰▰▰▰▱▱▱▱▱▱▱▱▱▱▱▱   45 %   │ ← Ramp-Progress
                          │                               │
                          │ Tank      830 / 30.000 L      │
                          │ ▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱    3 %   │
                          │                               │
                          │ ETA    7:20                   │
                          └───────────────────────────────┘
```

## Layout-Mockup (Motor aus → Cap=0)

```
                          ┌───────────────────────────────┐
                          │ ⚠ MOTOR AUS  ·  GÜLLE         │ ← Warn-Header rot
                          ├───────────────────────────────┤
                          │        0 L/s   ┄ Soll 100     │
                          │ ▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱▱           │
                          └───────────────────────────────┘
```

## Layout-Mockup (Entleeren)

```
                          ┌───────────────────────────────┐
                          │ ⬆ ENTLEEREN  ·  GÜLLE         │
                          ├───────────────────────────────┤
                          │      230 L/s   ┄ Soll 250     │
                          │ ▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▱▱   92 %   │
                          │                               │
                          │ Tank   28.300 / 30.000 L      │
                          │ ▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▰▱   94 %   │
                          │                               │
                          │ ETA    2:03                   │
                          └───────────────────────────────┘
```

---

## Positionierung

**Empfohlen:** rechts oben, unter dem Standard-Vehicle-HUD-Bereich. Anker bei `(0.985, 0.95)` im Screenspace, Box wächst nach unten/links. Begründung:

- Linker HUD-Streifen (Speedometer, Fill-Levels) bleibt frei
- Rechts oben ist in FS25 traditionell PrecisionFarming/Mods-Bereich
- Im Mehrspieler-HUD oder Cinematic-Mode automatisch ausgeblendet

**Alternativen:** mittig oben (zu prominent), unter dem Standard-Tank-Fillbar (zu wenig Platz), Ein-/Ausklappbar via Hotkey (zu viel UX für die Datenmenge).

---

## Datenfelder

| Feld | Quelle | Format |
|---|---|---|
| Mode-Icon | `state.isFtPumping` / `state.isLtPumping` / Discharge | ⬇ / ⬆ / ⚠ |
| Mode-Label | dito | "BEFÜLLEN" / "ENTLEEREN" / "MOTOR AUS" |
| FillType-Label | `state.fillTypeName`  → i18n | "GÜLLE" / "GÄRREST" / "FLÜSSIGDÜNGER" / "HERBIZID" |
| FillType-Farbe | static map FillType → Hex | Gülle `#7a5230`, Gärrest `#5b6a3a`, Dünger `#3a6aa5`, Herbizid `#a58a3a` |
| Ist-Rate | `state.{lt,ft}CurrentRateLs` | "%d L/s" |
| Soll-Rate | `state.rule.fillRate` | "Soll %d" (klein/dimmt) |
| Ramp-Progress-Bar | `currentRate / fillRate` | 0..1, segmentiert (20 Segmente) |
| Tank-Füllstand absolut | `vehicle:getFillUnitFillLevel(idx)` + `getFillUnitCapacity(idx)` | "%d / %d L" |
| Tank-Füllstand-Bar | dito | 0..1 |
| Tank-Prozent | dito | "%d %%" |
| ETA | `(capacity - level) / currentRate` (bzw. `level / currentRate` beim Discharge) | "M:SS" |

ETA-Edge-Cases: bei `currentRate = 0` "—:—" anzeigen, ab > 60 Min "60+" zeigen.

---

## Visuelle Sprache

- **Hintergrund:** halbtransparent `rgba(0,0,0,0.78)`, Eckenradius 4 px
- **Akzent-Linie** unter Header in FillType-Farbe (1 px, volle Breite)
- **Schriften:**
  - Header: 0.014 size, bold, weiß
  - Ist-Rate: 0.020 size, bold, weiß
  - Soll-Rate: 0.011 size, regular, grau (60 %)
  - Labels: 0.010 size, grau
  - Werte (Tank/ETA): 0.012 size, weiß
- **Bars:**
  - Hintergrund: `rgba(255,255,255,0.15)`
  - Füllung: weiß bei Ramp/ETA, FillType-Farbe bei Tank-Bar
  - Höhe 4 px, 20 Segmente (FS-typisch)
- **Größe:** ca. 280 × 140 px bei 1080p (skaliert mit GUI-Scale)

Konsistent mit InfoDisplayBox-Stil aus dem Base-Game.

---

## State-Maschine

```
              ┌────────┐  pump start (any) ┌──────────┐
              │  IDLE  │ ─────────────────►│ FADE-IN  │ (200 ms alpha 0→1)
              │ hidden │                   └────┬─────┘
              └────▲───┘                        │
                   │                            ▼
        500 ms     │                       ┌──────────┐
        nach stop  │                       │  ACTIVE  │ live updates
                   │                       └────┬─────┘
              ┌────┴─────┐    pump stop        │
              │ FADE-OUT │◄────────────────────┘
              │ (500 ms) │
              └──────────┘
```

- **FADE-IN** vermeidet "Pop-In" beim ersten Tick.
- **FADE-OUT** zeigt 0.5 s lang das Endresultat (z. B. "30.000 L erreicht") bevor's verschwindet.
- Bei **Pause < 1 s** (Trigger-Hänger): direkt von ACTIVE bleiben — kein Flicker.
- Bei **Restart innerhalb 500 ms** im FADE-OUT: zurück zu ACTIVE ohne weiteres Fade.

---

## Modi-Toggle (optional)

Drei Dichten via Setting `<hud><density value="…"/></hud>`:

| Modus | Inhalt | Use-Case |
|---|---|---|
| `compact` | Header + große Ist-Rate + ETA | Standard, wenig Platz |
| `full` | Wie Mockup oben (alles) | Player will Detail |
| `minimal` | Nur eine Zeile: "GÜLLE 100 L/s · 2:55" | Streamer / weniger HUD-Spam |

`density="compact"` als Default.

---

## Implementierungs-Varianten

### A) Pure `renderText` + `renderRect` (heutiger Ansatz erweitert)

- **Aufwand:** ~150 Zeilen Lua, kein neuer Asset
- **API:** `renderText`, `renderRect` (für Bars und Hintergrund), `setTextColor`
- **Vorteil:** Bleibt im update-tick, kein GUI-Framework-Aufwand, läuft sofort
- **Nachteil:** Kein anti-aliased Rounding der Ecken; nur rechteckige Hintergründe; Layout muss von Hand berechnet werden
- **Verdict:** **Empfehlung** für v1.3 — gutes Aufwand/Ergebnis-Verhältnis

### B) FS25 HUDElement-Subclass

- **Aufwand:** ~400 Zeilen Lua + XML-Layout-File
- **API:** `HUDElement`, `HUDDisplay`, `Overlay`, eigene `addBoxBg(...)`
- **Vorteil:** Sauber integriert, vom Spiel automatisch positioniert/skaliert/versteckt
- **Nachteil:** Steile Lernkurve; Layout-XML muss zur GUI-Profile passen; debuggen schmerzhaft
- **Verdict:** Erst für v2.0, wenn der Mod mehr GUI-Bedarf hat

### C) Eigenes InfoDisplayBox-Element

- **Aufwand:** ~250 Zeilen, nutzt vorhandene InfoDisplayBox-Klasse
- **Beispiel:** `internalMods/FS25_precisionFarming/InfoDisplayBoxPrecisionFarming.lua`
- **Vorteil:** Erscheint im Standard-Vehicle-Info-Panel (oben links), Position vom Spiel verwaltet
- **Nachteil:** Position fix, kein eigener Bar/Progress; weniger sichtbar während Fahrt
- **Verdict:** Wenn der HUD nur die paar Liter zeigen soll, OK — für unser Konzept zu beschränkt

---

## Roadmap-Vorschlag

| Version | Inhalt |
|---|---|
| **v1.2** (heute) | renderText, eine Zeile, gelb |
| **v1.3** | Variante A komplett umsetzen: Box, Header, Ramp-Bar, Tank-Bar, ETA, Fade-In/Out |
| **v1.4** | Density-Toggle (`compact`/`full`/`minimal`) im modConfig |
| **v1.5** | i18n (DE/EN), FillType-Farben aus FS25 FillType-Definition statt Hardcode |
| **v2.0+** | ggf. auf Variante B umstellen wenn Mod weitere HUD-Features braucht |

---

## Offene Fragen

1. **Multi-Implement-Anzeige:** Wenn mehrere angekoppelte Implements gleichzeitig pumpen (z. B. zwei Düngertanks an einer Spritze) — Box-Stack untereinander oder eine kombinierte Box?
2. **Discharge-Anzeige:** Heute bezieht sich der HUD nur aufs Befüllen. Beim Entleeren soll dieselbe Box laufen — wir haben aber keinen `state.isDischarging` State; den müssten wir aus `Dischargeable.spec.currentDischargeState` ableiten.
3. **MP-Sync:** State ist auf jedem Client lokal aus `getLoadTriggerMaxFillSpeed`-Aufrufen. Auf Clients (nicht Server) wird der Getter evtl. nicht aufgerufen → HUD bleibt leer für Mitspieler. Test nötig.
4. **Sound:** Ramp-Up auch auf Pumpensound mappen (Pitch oder Loop-Lautstärke)? Eher Scope für eigenen Mod.
