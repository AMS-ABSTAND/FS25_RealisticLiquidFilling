# Realistic Liquid Filling — FS25 Mod

## Source-Layout (v1.2)

```
scripts/
├── RealisticLiquidFilling.lua  Core: Namespace, log, Konstanten, Default-Config
├── Config.lua                  modSettings/FS25_RealisticLiquidFilling.xml IO
├── State.lua                   Per-Vehicle State, Ramp-Math, Rule-Lookup, Motor-Check
├── Hud.lua                     renderText-Overlay (Pumprate live)
├── FillUnitHooks.lua           FillUnit.onLoad (Append) + onUpdateTick (manual wrap)
└── LoadTriggerSpy.lua          FillTriggerVehicle.onLoad + LoadTrigger.update Diagnose
```

Lade-Reihenfolge ist in `modDesc.xml` festgelegt — jedes File darf nur Symbole nutzen, die früher geladene Files definiert haben. Neue Features kommen am besten als eigene Datei in `scripts/` und werden im modDesc dazwischen einsortiert.


Macht das Befüllen und Entleeren von **Güllefässern** und **Düngespritzen / Herbizid-Spritzen** realistischer — und das **automatisch in jedem Fahrzeug**, ohne einzelne Mods anpassen zu müssen.

## Was der Mod macht

Beim Laden eines jeden Fahrzeugs prüft der Mod, ob eine seiner FillUnits einen der folgenden FillTypes unterstützt:

- `LIQUIDMANURE` (Gülle)
- `DIGESTATE` (Gärrest)
- `LIQUIDFERTILIZER` (Flüssigdünger)
- `HERBICIDE` (Herbizid)

Wenn ja, werden mehrere Werte überschrieben — **identisch für alle Fahrzeuge**, damit sich Gülle und Co. überall homogen verhalten:

### Raten-Caps

| Stelle im Spiel-Code | Was es steuert | Default (Gülle) |
|---|---|---|
| `Vehicle:getLoadTriggerMaxFillSpeed()` (neu installiert) | Befüllung aus **Güllebecken / Lagune / Loading Station** (LoadTrigger). Cap, das vom LoadTrigger jeden Tick gegen seine eigene Rate gemin't wird. | 100 L/s |
| `spec_fillUnit.fillTrigger.litersPerSecond` | Befüllung an **FillTrigger** (Tanksäulen-Stil — Diesel/Wasser, manchmal Modder-Lagunen) | 100 L/s |
| `spec_fillTriggerVehicle.fillTrigger.fillLitersPerSecond` | Wie schnell **dieses** Fahrzeug **andere** Fahrzeuge befüllt (mobile Tankstelle) | 100 L/s |
| `dischargeNode.emptySpeed` | Tank entleeren über Discharge-Node (z. B. abkippen, einpumpen) | 250 L/s |

Düngespritzen/Herbizid-Spritzen bekommen niedrigere Werte (50 / 150).

### Pump-Physik (v1.1)

| Feature | Was passiert |
|---|---|
| **Anlaufzeit** | Pumprate rampt linear von 0 auf Maximum in `rampUpSeconds` (Default 3 s). Gilt für jeden neuen Befüllvorgang, auch nach kurzem Wegfahren und Wiederkommen. |
| **Motor-Pflicht** | Wenn `requireMotor=true` und der Schlepper-Motor aus ist, fällt die Befüllrate auf 0. Du musst den Schlepper laufen lassen. |
| **PTO-Verbrauch** | Wenn `consumePtoPower=true`, wird das `consumePtoPower`-Flag der FillUnit gesetzt — PTO-Animation läuft, der `getDoConsumePtoPower`-Pfad im Base Game wird aktiv. |
| **PTO-Last** | Bei Geräten mit `PowerConsumer`-Spec (90 % aller Anbau-Güllefässer und Spritzen) wird `getConsumingLoad` um `ptoLoadFactor` (Default 1.0) erhöht — Schlepper-Drehzahl/Geschwindigkeit fällt sichtbar ab. |
| **HUD-Anzeige** | Während aktiver Pumpphase erscheint im Vehicle-InfoBox eine Zeile `Pumprate: 73 / 100 L/s` (ist-/sollwert). |

> ℹ️ Das eigentliche **Ausbringen** auf dem Feld läuft über das Sprayer-System (`sprayType.litersPerSecond`) und wird **nicht** angefasst — das hängt von Arbeitsbreite und Geschwindigkeit ab.

## Installation

1. Den Ordner `FS25_RealisticLiquidFilling` als ZIP packen (Inhalt direkt im Zip-Root, nicht der Ordner selbst).
2. ZIP nach `Documents\My Games\FarmingSimulator2025\mods\` kopieren.
3. Im Spiel aktivieren — fertig.

> Optional: Ein 256×256 `icon.dds` in den Mod-Ordner legen, sonst zeigt das Spiel ein Standard-Icon.

## Konfiguration

Die User-Settings liegen nach FS25-Konvention unter:

```
Documents\My Games\FarmingSimulator2025\modSettings\FS25_RealisticLiquidFilling.xml
```

Beim **ersten Spielstart** wird diese Datei automatisch aus dem Template `config/modConfig.xml` (im Mod-Ordner) angelegt — danach kannst du sie editieren, ohne den Mod neu zu zippen. Inhalt:

```xml
<realisticLiquidFilling>
    <enabled value="true"/>
    <debug value="false"/>

    <pump>
        <rampUpSeconds value="3"/>      <!-- 0 = sofort volle Rate -->
        <requireMotor value="true"/>    <!-- false = pumpt auch bei abgestelltem Schlepper -->
        <consumePtoPower value="true"/> <!-- false = keine PTO-Animation/-Anforderung -->
        <ptoLoadFactor value="1.0"/>    <!-- 0..1, wie stark der Motor belastet wird -->
    </pump>

    <hud>
        <enabled value="true"/>
    </hud>

    <fillTypes>
        <fillType name="LIQUIDMANURE"     fillRate="100" dischargeRate="250"/>
        <fillType name="DIGESTATE"        fillRate="100" dischargeRate="250"/>
        <fillType name="LIQUIDFERTILIZER" fillRate="50"  dischargeRate="150"/>
        <fillType name="HERBICIDE"        fillRate="50"  dischargeRate="150"/>
    </fillTypes>
</realisticLiquidFilling>
```

- Eigene FillTypes (z. B. aus anderen Mods) lassen sich einfach hinzufügen.
- Werte sind in Liter/Sekunde.
- Wenn die User-Datei fehlt und sich auch nicht anlegen lässt, fällt der Mod auf das Template im Mod-Ordner zurück; wenn das auch fehlt, gelten die im Script eingebauten Defaults.

## Multiplayer

Funktioniert. Befüll- und Entladeraten werden serverseitig autoritativ berechnet — Client und Server müssen den Mod beide installiert haben (üblich), die XML-Werte werden auf beiden Seiten beim Laden angewendet.

## Debugging

Setze `<debug value="true"/>`. Im `log.txt` erscheint dann pro Fahrzeug eine Zeile à la:

```
[RealisticLiquidFilling] zunhammerSKE30PUD.xml [LIQUIDMANURE]: dischargeNode.emptySpeed 600.0 -> 250.0 L/s
```

Wenn nichts in der Log steht und der Mod ist aktiv: Das Fahrzeug unterstützt keinen der konfigurierten FillTypes — Regel passt nicht.
