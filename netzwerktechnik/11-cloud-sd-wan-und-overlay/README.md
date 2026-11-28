# 11 Cloud und Overlay

Übung **11.1** (Priorität 2, Vertiefung, kann bei Zeitmangel entfallen). Geschätzte Zeit: 6 bis 8 Stunden (Schätzung; Lehrplan: 10 UE zu 45 Minuten = 7,5 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk.

| Datei | Zweck |
|---|---|
| `11.1-cloud-sd-wan-und-overlay.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `cloud.sh` | Modul 11: Cloud, SD-WAN und Overlay-Netze. Echt: VXLAN-Overlay über ein geroutetes Underlay (Kapselung im Mitschnitt, MTU), NAT-Gateway und Portfreigabe (nftables) wie bei einem virtuellen Netz mit privatem Subnetz. Modelle in Python mit erfundenen Daten: Routentabelle und Sicherheitsgruppen eines virtuellen Netzes, SD-WAN-Pfadwahl, Kosten. Kein Cloud-Konto, keine echte Cloud-Plattform: nicht ausgeführt. |
| `beispiele/cloud.ausgabe.txt` | Echte Ausgabe des Laufs von `cloud` |
