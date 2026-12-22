# 🔥 HeizlastRechner - Proxmox VE Installer

One-Click-Installer für die **HeizlastRechner** Web-App (Heizlastberechnung nach DIN EN 12831-1) als unprivilegierter LXC-Container auf Proxmox VE.

App-Repo: https://github.com/MerowingerX/HeizlastRechner

## Quick Start

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh)"
```

Das Script:
1. Fragt nach CT-ID, Ressourcen, Storage und Netzwerk
2. Lädt ein Debian-12-Template herunter
3. Erstellt einen unprivilegierten LXC-Container
4. Installiert Node.js 22, klont das App-Repo, baut die App
5. Richtet einen systemd-Service ein (`vite preview` auf Port 8080)
6. Verifiziert die Installation per HTTP-Check

## Ressourcen

| Parameter | Default | Beschreibung |
|-----------|---------|--------------|
| vCPUs | 2 | CPU-Kerne im CT |
| RAM | 2048 MB | Arbeitsspeicher |
| Disk | 8 GB | Virtual Disk |
| Storage | Auto (Thin-Pool) | Ziel-Storage |
| Netzwerk | DHCP | oder statische IP |
| Port | 8080 | Web-UI |

## Optionen

```bash
# Interaktiv (Default)
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash

# Non-interaktiv mit Env-Vars
CT_ID=109 CT_CORES=2 CT_RAM=2048 CT_DISK=8 \
  curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --non-interactive

# Update bestehende Installation
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --update

# Mit Debug-Trace
curl -fsSL https://raw.githubusercontent.com/HatchetMan111/HeizlastRechnerServer/main/install/heizlastrechner.sh | bash -s -- --debug
```

## Umgebungsvariablen

| Variable | Beschreibung |
|----------|--------------|
| `CT_ID` | CT-ID (default: nächste freie) |
| `CT_CORES` | Anzahl vCPUs |
| `CT_RAM` | RAM in MB |
| `CT_DISK` | Disk in GB |
| `CT_STORAGE` | Storage-Name |
| `CT_IP` | Statische IP (z.B. `10.0.0.50/24`) |
| `CT_GW` | Gateway |
| `CT_PASSWORD` | Root-Passwort |

## Nach der Installation

- **URL**: `http://<CT-IP>:8080`
- **Service**: `heizlastrechner.service` (aktiv, enabled)
- **Logs**: `pct exec <CTID> -- journalctl -u heizlastrechner -f`
- **Update**: `curl -fsSL <url> | bash -s -- --update`
- **Stop**: `pct stop <CTID>`
- **Start**: `pct start <CTID>`
- **Destroy**: `pct destroy <CTID> --purge`

## Klimadaten (optional)

Die Norm-Außentemperatur-Tabelle (`normaussentemperatur.json`) ist lizenzrechtlich nicht im App-Repo. Die App funktioniert ohne sie (Standard: -14°C, Braunschweig).

Optional herunterladen im CT:

```bash
pct exec <CTID> -- bash -c "
  curl -o /opt/heizlastrechner/src/core/data/normaussentemperatur.json \
    https://raw.githubusercontent.com/mylius/heizlast-web/main/src/data/normaussentemperatur.json
"
```

Danach Service neu starten:

```bash
pct exec <CTID> -- systemctl restart heizlastrechner
```

## Projektdateien

Projekt-JSON-Dateien werden im CT unter `/opt/heizlastrechner/projekte/` gespeichert. Die App stellt sie über die `/api/projekte`-Endpoints bereit (GET/Liste, GET/Datei, PUT/Speichern).

## Sicherheit

- Container läuft **unprivilegiert**
- App läuft als **eigener Dienstuser** `heizlast` (nicht root)
- Port 8080 ist nur im LAN erreichbar (keine Internet-Freigabe)
- Vor Änderungen an bestehenden CTs/VMs: **Backup/Snapshot** erstellen

## Stolpersteine

| Thema | Hinweis |
|-------|---------|
| Fehlende Klimadaten | App nutzt Default -14°C; optional selbst herunterladen (siehe oben) |
| `vite preview` | Nicht für Produktiv-Clusters gedacht, für Private Homelab ausreichend |
| Mobile UI | React-App sollte responsive sein; bei iOS-Zoom-Problemen: Input-Fontsize ≥ 16px |

## Tests / Verifikation

- ✅ `bash -n` Syntax-Check
- ✅ `shellcheck -S warning` – keine Warnungen
- ⏳ Live-Test auf ProxSmartHome (10.120.1.11) – ausstehend

## Repo

- Installer: https://github.com/HatchetMan111/HeizlastRechnerServer
- App: https://github.com/MerowingerX/HeizlastRechner
