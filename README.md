# 🔥 HeizlastRechner – App + Proxmox VE Installer

**Heizlastberechnung für Bestandsgebäude** nach DIN EN 12831-1 / DIN/TS 12831-1 – als Web-App mit Proxmox VE One-Click-Installer.

Diese Repository enthält:
- **Die App** (React 19 + TypeScript + Vite 8 + three.js) im Root
- **Den Proxmox VE Installer** in `install/`
- **Die systemd-Unit** in `deploy/`

## 🚀 Schnellstart – Proxmox VE (One-Click)

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh)"
```

Das Script:
1. Fragt nach CT-ID, Ressourcen, Storage und Netzwerk
2. Prüft/Lädt ein Debian-12-Template
3. Erstellt einen unprivilegierten LXC-Container
4. Installiert Node.js 22, git, klont dieses Repo, baut die App
5. Richtet einen systemd-Service ein (`vite preview` auf Port 8080)
6. Verifiziert die Installation per HTTP-Check

### Installer-Optionen

```bash
# Interaktiv (Default)
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash

# Non-interaktiv mit CT-ID
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --non-interactive --id 150

# Update bestehende Installation
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --update --id 150
```

| Option | Beschreibung |
|--------|--------------|
| `--id <CTID>` | Konkrete CT-ID |
| `--cores <n>` | vCPUs (Default: 2) |
| `--ram <MB>` | RAM (Default: 2048) |
| `--disk <GB>` | Disk (Default: 8) |
| `--storage <name>` | Storage (Auto: Thin-Pool) |
| `--ip <addr>` | Statische IP |
| `--non-interactive` | Keine Abfragen |
| `--update` | Bestehende Installation aktualisieren |
| `--debug` | bash -x Trace |

## 💻 App lokal entwickeln

```sh
npm install
npm run dev          # http://localhost:5173
npm test             # Vitest
npm run build        # Production Build
```

Ein Projekt direkt öffnen:
```
http://localhost:5173/?datei=<name>.json&schritt=raeume
```

Mögliche Schritte: `projekt`, `klima`, `gebaeude`, `anlage`, `bauteile`, `geschosse`, `raeume`, `heizkoerper`, `verbrauch`, `pruefung`, `ergebnis`, `messung`, `grundriss`, `dreid`.

## 🔥 Was die App kann

- **Rechenkern** (`src/core/`): Transmission inkl. Erdreich (EN ISO 13370), Lüftung mit Infiltration aus n50, Raum- und Gebäudeheizlast, U-Werte (EN ISO 6946)
- **Heizkörper**: EN 442-Kennlinie, nötiger Vorlauf je Raum, Systemvorlauf, Volumenströme, linearisierte Heizkurve
- **Ventile**: Ventilkatalog (Heimeier, Danfoss, Oventrop, …) → Voreinstellstufe
- **Plausibilität**: Verbrauchsabgleich über Gradtagzahlen, Auskühlmessungen
- **Wärmepumpen-Check**: Ziel-Vorlauf → unterversorgte Räume, nötiges Φ_N
- **App** (`src/ui/`): Schritt-für-Schritt-Aufnahme, Prüfseite, Ergebnis mit Druck/PDF und CSV, SVG-Grundriss-Editor, 3D-Ansicht (three.js)
- **CLI** (`scripts/heizlast.ts`): Prüfen, Berechnen, Vorlage erzeugen

> ⚠️ **Privates Werkzeug.** Das Ergebnis ersetzt keine Fachplanung. Für Fördernachweise muss ein Fachbetrieb unterschreiben.

## 🔧 Klimadaten (optional)

Die Norm-Außentemperatur-Tabelle (`src/core/data/normaussentemperatur.json`) ist lizenzrechtlich nicht im Repo. Die App funktioniert ohne sie (Standard: -14°C, Braunschweig).

Einmal herunterladen:

```sh
curl -o src/core/data/normaussentemperatur.json \
  https://raw.githubusercontent.com/mylius/heizlast-web/main/src/data/normaussentemperatur.json
```

## 📁 Projektdateien

Projekt-JSON-Dateien werden im Ordner `projekte/` gespeichert (gitignored für Privatsphäre). Die App stellt sie über `/api/projekte`-Endpoints bereit (GET/Liste, GET/Datei, PUT/Speichern).

## 🎨 UI-Features

- **Responsive Design**: Mobile-first, Touch-optimiert (44px Touch-Ziele)
- **iOS-kompatibel**: 16px Input-Fontsize (kein Auto-Zoom), `overflow-x: clip`
- **Dark Mode**: Automatisch via `prefers-color-scheme`
- **Druck-optimiert**: Sauberer Bericht für PDF-Export
- **Moderne Designs**: Cards, Shadows, sanfte Transitionen

## 🧪 Tests / Verifikation (Installer)

| Test | Ergebnis |
|------|----------|
| Installation (non-interactive) | ✅ CT erstellt, App gebaut |
| HTTP-Check | ✅ 200 |
| Service `heizlastrechner.service` | ✅ active |
| Reboot-Test | ✅ Service active, onboot=1 |
| Update-Test | ✅ git pull + rebuild + restart |
| `bash -n` / `shellcheck` | ✅ OK |

## 🔒 Sicherheit

- Container läuft **unprivilegiert**
- App läuft als **eigener Dienstuser** `heizlast` (nicht root)
- Port 8080 nur im LAN (keine Internet-Freigabe)
- **Backup/Snapshot** vor Änderungen an bestehenden CTs/VMs

## 📚 Repo-Struktur

```
├── install/heizlastrechner.sh    # Proxmox VE Installer
├── deploy/heizlastrechner.service # systemd-Unit
├── src/                           # App Source (React + TS)
├── scripts/                       # CLI-Tools
├── projekte/                      # Projektdateien (gitignored)
├── public/                        # Statische Assets
├── package.json                   # Node Dependencies
├── vite.config.ts                 # Vite Config + /api/projekte
└── README.md                      # Diese Datei
```

## 🔗 Links

- **Original-App**: https://github.com/MerowingerX/HeizlastRechner
- **Klimadaten-Quelle**: https://github.com/mylius/heizlast-web
- **Proxmox VE Doku**: https://pve.proxmox.com/pve-docs/
