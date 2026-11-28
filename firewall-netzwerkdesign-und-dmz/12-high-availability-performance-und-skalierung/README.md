# 12 HA

Übung **12.1** (Priorität 1). Geschätzte Zeit: 8 bis 10 Stunden (Schätzung; Lehrplan: 13 UE zu 45 Minuten = 9,75 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS.

| Datei | Zweck |
|---|---|
| `12.1-high-availability-performance-und-skalierung.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `ha.sh` | Modul 12: High Availability, Performance und Skalierung. Zwei Firewalls mit VRRP (keepalived, Synchronisationsgruppe), Ausfall im laufenden Betrieb, Verlust des Verbindungszustands, Split Brain, Active/Active mit asymmetrischen Pfaden, Durchsatzmessung, Sitzungsgrenze, Kapazitätsrechnung, Ausfall einer Internetanbindung. conntrackd ist nicht installiert: Zustandsabgleich nicht ausgeführt. |
| `beispiele/ha.ausgabe.txt` | Echte Ausgabe des Laufs von `ha` |
