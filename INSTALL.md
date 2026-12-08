# Installation – Schritt für Schritt / Step by step

🇩🇪 [Deutsch](#-deutsch) · 🇬🇧 [English](#-english)

---

## 🇩🇪 Deutsch

Dauer: ca. 3 Minuten. Du brauchst **kein GitHub-Konto** und **keine Programmierkenntnisse**.

**Voraussetzungen**
- Ein Mac mit **macOS 14 (Sonoma) oder neuer** – egal ob Apple Silicon (M1–M4) oder Intel
- Ein Superun- oder PitPat-Laufband mit Bluetooth (getestet: Superun BA10-B)

### 1. Herunterladen
Lade **[WalkingPad.dmg](https://github.com/el-drifto/superun-walkingpad-mac/releases/latest/download/WalkingPad.dmg)** herunter. Die Datei landet in deinem Ordner *Downloads*.

### 2. In „Programme“ ziehen
1. Doppelklicke auf **WalkingPad.dmg**. Es öffnet sich ein Fenster.
2. Ziehe das **WalkingPad**-Symbol auf den Ordner **Programme** (Applications).
3. Danach das Fenster schließen. Im Finder links in der Seitenleiste neben „WalkingPad“ auf **⏏** (Auswerfen) klicken.

### 3. Das erste Öffnen (wichtig!)
Weil die App kostenlos ist und nicht über den App Store kommt, fragt macOS beim ersten Start einmal nach. Das ist normal.

1. Öffne den Finder → **Programme** und doppelklicke auf **WalkingPad**.
2. Es erscheint eine Meldung wie *„WalkingPad“ wurde nicht geöffnet*. Klicke auf **Fertig** – ⚠️ **nicht** auf „In den Papierkorb legen“.
3. Öffne **Systemeinstellungen** (Apple-Menü  oben links → Systemeinstellungen).
4. Klicke links auf **Datenschutz & Sicherheit** und scrolle rechts ganz nach unten zum Abschnitt **Sicherheit**.
5. Dort steht *„WalkingPad“ wurde blockiert …*. Klicke daneben auf **Dennoch öffnen**.
6. Mit deinem Mac-Passwort oder Touch ID bestätigen und noch einmal **Dennoch öffnen** klicken.

Das musst du nur **ein einziges Mal** machen.

<details>
<summary>Alternative für Fortgeschrittene: per Terminal</summary>

Programm *Terminal* öffnen, folgende Zeile einfügen und Enter drücken:

```bash
xattr -dr com.apple.quarantine /Applications/WalkingPad.app
```

Danach lässt sich die App normal per Doppelklick öffnen.
</details>

### 4. Bluetooth erlauben
macOS fragt: *„WalkingPad“ möchte Bluetooth verwenden.* → Klicke auf **Erlauben**.

> Aus Versehen abgelehnt? Kein Problem: Die App zeigt dann einen Knopf **Bluetooth-Einstellungen öffnen**. Dort WalkingPad einschalten und die App neu starten.

### 5. Laufband verbinden
1. Laufband **einschalten**.
2. Die **PitPat-App am Handy schließen** (oder Bluetooth am Handy kurz ausschalten). Das Laufband erlaubt nur eine Verbindung gleichzeitig.
3. Die App findet das Laufband automatisch. Oben rechts in der Menüleiste erscheint ein **🚶 Symbol** – darauf klicken, fertig!

### 6. Bedienen
| Was | Wie |
|---|---|
| Start / Pause | Knopf **Start** oder **Leertaste** |
| Stopp | Knopf **Stopp** oder Taste **S** |
| Schneller / langsamer | **+ / −**, **Pfeiltasten ↑ ↓**, Schieberegler oder die Schnellwahl-Knöpfe |
| Eigene Geschwindigkeiten | Unter **Meine Geschwindigkeiten**: auf **+ Speichern** klicken, um die aktuelle Zielgeschwindigkeit zu merken (3 Plätze). Danach Klick oder Taste **1 / 2 / 3** = diese Geschwindigkeit. **Rechtsklick** zum Überschreiben oder Löschen |
| Einstellungen | **⚙︎ Zahnrad** unten: Sprache, km/h oder mph, Autostart |

**Tipp:** Im Zahnrad **„Bei Anmeldung starten“** einschalten – dann ist die App nach jedem Mac-Neustart automatisch da.

### Probleme?
- **Ich sehe kein Symbol in der Menüleiste.** Bei MacBooks mit „Notch“ (Kamera-Aussparung) können Symbole dahinter verschwinden, wenn die Menüleiste voll ist. Schließe ein paar andere Menüleisten-Apps oder nutze ein Tool wie *Ice* oder *Bartender*.
- **Das Laufband wird nicht gefunden.** Ist es eingeschaltet? Ist die PitPat-App am Handy wirklich geschlossen? Steht der Mac in der Nähe (unter ca. 5 m)? Dann im Fenster auf **Suchen** klicken.
- **Es verbindet sich mit dem falschen Gerät.** Zahnrad → **Gerät vergessen**, dann aus der Liste das Gerät mit ★ wählen.
- **Etwas anderes?** [Hier ein Problem melden](https://github.com/el-drifto/superun-walkingpad-mac/issues) (kostenloses GitHub-Konto nötig) oder eine E-Mail an [benjamin@szturmaj.de](mailto:benjamin@szturmaj.de). Am besten das Log mitschicken: Zahnrad → **Log anzeigen** → **Kopieren**.

### Deinstallieren
App beenden (Zahnrad-Fenster → **Beenden**) und **WalkingPad** aus *Programme* in den Papierkorb ziehen.

---

## 🇬🇧 English

Takes about 3 minutes. **No GitHub account** and **no technical knowledge** needed.

**Requirements**
- A Mac with **macOS 14 (Sonoma) or later** – Apple Silicon (M1–M4) or Intel
- A Superun or PitPat walking pad with Bluetooth (tested: Superun BA10-B)

### 1. Download
Download **[WalkingPad.dmg](https://github.com/el-drifto/superun-walkingpad-mac/releases/latest/download/WalkingPad.dmg)**. It goes to your *Downloads* folder.

### 2. Drag it to Applications
1. Double-click **WalkingPad.dmg**. A window opens.
2. Drag the **WalkingPad** icon onto the **Applications** folder.
3. Close the window and click **⏏** (eject) next to "WalkingPad" in the Finder sidebar.

### 3. First launch (important!)
Because the app is free and not from the App Store, macOS asks once on first launch. This is normal.

1. Open Finder → **Applications** and double-click **WalkingPad**.
2. You'll see a message like *"WalkingPad" Not Opened*. Click **Done** – ⚠️ **not** "Move to Trash".
3. Open **System Settings** ( Apple menu, top left → System Settings).
4. Click **Privacy & Security** on the left and scroll all the way down to **Security**.
5. You'll see *"WalkingPad" was blocked …*. Click **Open Anyway** next to it.
6. Confirm with your Mac password or Touch ID and click **Open Anyway** again.

You only have to do this **once**.

<details>
<summary>Alternative for advanced users: Terminal</summary>

Open *Terminal*, paste this line and press Enter:

```bash
xattr -dr com.apple.quarantine /Applications/WalkingPad.app
```

After that the app opens normally with a double-click.
</details>

### 4. Allow Bluetooth
macOS asks: *"WalkingPad" would like to use Bluetooth.* → Click **Allow**.

> Clicked "Don't Allow" by accident? No problem: the app then shows an **Open Bluetooth settings** button. Switch WalkingPad on there and restart the app.

### 5. Connect the treadmill
1. **Turn on** the treadmill.
2. **Close the PitPat app on your phone** (or briefly turn off Bluetooth on your phone). The treadmill only accepts one connection at a time.
3. The app finds the treadmill automatically. A **🚶 icon** appears in the menu bar at the top right – click it and you're done!

### 6. Using it
| What | How |
|---|---|
| Start / pause | **Start** button or **Space** |
| Stop | **Stop** button or **S** |
| Faster / slower | **+ / −**, **arrow keys ↑ ↓**, slider or the preset buttons |
| Your own speeds | Under **My speeds**: click **+ Save** to remember the current target speed (3 slots). Then click or press **1 / 2 / 3** to use it. **Right-click** to overwrite or clear |
| Settings | **⚙︎ gear** at the bottom: language, km/h or mph, open at login |

**Tip:** Turn on **"Open at login"** in the gear menu so the app is there after every restart.

### Troubleshooting
- **I don't see the icon in the menu bar.** On MacBooks with a notch, icons can hide behind it when the menu bar is full. Quit a few other menu bar apps or use a tool like *Ice* or *Bartender*.
- **The treadmill isn't found.** Is it turned on? Is the PitPat app on your phone really closed? Is the Mac nearby (within about 5 m / 15 ft)? Then click **Search**.
- **It connects to the wrong device.** Gear → **Forget device**, then pick the device marked with ★.
- **Something else?** [Report a problem](https://github.com/el-drifto/superun-walkingpad-mac/issues) (free GitHub account needed) or email [benjamin@szturmaj.de](mailto:benjamin@szturmaj.de). Please include the log: gear → **Show log** → **Copy**.

### Uninstall
Quit the app (popover → **Quit**) and drag **WalkingPad** from *Applications* to the Trash.
