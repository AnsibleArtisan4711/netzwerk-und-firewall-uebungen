# 05 VLANs

Übung **05.1** (Priorität 1). Geschätzte Zeit: 6 bis 8 Stunden (Schätzung; Lehrplan: 10 UE zu 45 Minuten = 7,5 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk.

| Datei | Zweck |
|---|---|
| `05.1-vlans-und-segmentierung.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `vlan.sh` | Modul 5: Segmentierung mit VLANs. Der Container kennt kein 802.1Q-Gerät und kein VLAN-Filtering der Bridge; deshalb: ein Switch mit je einer Bridge pro VLAN (Access-Ports), 802.1Q-Rahmen von Hand erzeugt und mit tcpdump gelesen, Inter-VLAN-Routing über einen Router mit je einer Schnittstelle pro VLAN, Prüfskript für den VLAN-Plan. |
| `beispiele/vlan.ausgabe.txt` | Echte Ausgabe des Laufs von `vlan` |
