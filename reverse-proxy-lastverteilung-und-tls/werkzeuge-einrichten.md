# Ausstattung für das Labor Reverse Proxy, Lastverteilung und TLS

*Erstellt am 18.12.2026. Die Skripte wurden im Container mit Netzwerk-Namespaces geprüft, nicht in Hyper-V.*

## Was du brauchst

| Was | Wofür |
|---|---|
| ein Wegwerf-Linux-Rechner (Ubuntu 24.04 im Test), `root` | alle Module (Namespaces, `/etc/hosts`) |
| Pakete `nginx`, `libnginx-mod-stream`, `haproxy`, `curl`, `openssl`, `socat`, `iproute2`, `python3` | Module 1 bis 6 und 8 bis 13 |
| Python 3.12, `certbot`, Pebble (Programm und Quelltext mit `test/`-Ordner) | nur Modul 7 (`PEBBLE_BIN`, `PEBBLE_SRC`, `CERTBOT`) |
| optional: vier Hyper-V-VMs `px01`, `web01`, `web02`, `cl01` | echtes Labor, im Kurs nicht aufgebaut |

## Vorbereiten

1. `sudo apt install nginx libnginx-mod-stream haproxy curl openssl socat iproute2 python3`. Die Dienste der Pakete sollen nicht dauerhaft laufen; die Skripte starten eigene Instanzen unter `/tmp/p11-*` in Namespaces.
2. Alle Skripte nacheinander: `sudo bash run_all.sh` im Kursordner (Modul 7 braucht zusätzlich die drei Umgebungsvariablen). `lab_down` entfernt am Ende die Namespaces und die Zeile `# p11-lab` in `/etc/hosts`.

## Testdaten

Namen (`shop.lab.test`, `api.lab.test`), Adressen (`10.1.x.x`), die Lab-CA und alle Schlüssel sind erfunden und gelten nur im Labor.

## Aufräumen

Prüfe nach den Läufen: `ip netns list` (keine `p11-…`), `grep p11-lab /etc/hosts` (leer), `pgrep -a nginx` und `pgrep -a haproxy` (keine Instanz mit `/tmp/p11-`).
