# Werkzeuge einrichten (Traffic Analysis)

*Erstellt am 18.12.2026. Die Übungen wurden im Cloud-Container ausgeführt (Ubuntu 24.04, tshark 4.2.2, tcpdump 4.99.4, Python 3.13, OpenSSL 3.0.13).*

## Was du brauchst

| Was | Wofür |
|---|---|
| Linux (Ubuntu 24.04 in VM oder WSL) | alle Übungen |
| `tshark` und `capinfos` (Paket `tshark`) | Auswertung von Mitschnitten |
| `tcpdump` | Mitschnitte auf dem Loopback |
| Python 3 | Skripte, `material/pcapgen.py` |
| `openssl`, `curl` | TLS- und HTTP-Beispiele (Module 01, 10) |
| Administratorrechte | Mitschnitte auf der Schnittstelle |
| Wireshark (Oberfläche, optional) | dieselben Mitschnitte grafisch öffnen |

Installation unter Ubuntu: `sudo apt install tshark tcpdump python3 openssl curl`. Bei der Frage, ob Nicht-Administratoren mitschneiden dürfen, ist die Antwort in einer Übungs-VM ohne Belang.

## Einrichten

```bash
git clone <URL-deines-Repositories> ~/netzwerk-und-firewall-uebungen
export KURS=~/netzwerk-und-firewall-uebungen/traffic-analysis
```

Jede Übung kopiert `$KURS/material/pcapgen.py` in ihren Arbeitsordner `~/ta-NN`.

## Regeln

Alle Daten sind erfunden oder stammen vom eigenen Loopback. Mitschnitte nie in fremden Netzen. `curl` wird mit `--noproxy '*'` verwendet, damit ein eingestellter Proxy den Loopback nicht umgeht.

## Aufräumen

Jede Übung löscht ihren Ordner `~/ta-NN` und beendet Hilfsprozesse (Webserver, TLS-Server). `tcpdump` und `tshark` hinterlassen sonst nichts. Das Wireshark-Profil „Fehlersuche“ aus Modul 04 wird entfernt.
