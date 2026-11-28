# 10 Hochverfügbarkeit

Übung **10.1** (Priorität 1). Geschätzte Zeit: 6 bis 8 Stunden (Schätzung; Lehrplan: 10 UE zu 45 Minuten = 7,5 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk.

| Datei | Zweck |
|---|---|
| `10.1-hochverfuegbarkeit-und-qualitaet.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `verfuegbarkeit.sh` | Modul 10: Hochverfügbarkeit, Redundanz und Qualität. Echt: Spanning Tree auf Linux-Bridges (Dreieck, Wurzelwahl, Umschalten), VRRP mit keepalived (virtuelle Adresse, Ausfall des Master), Bandbreitenbegrenzung mit tc tbf, Verfügbarkeitsrechnung. LACP/Bonding sind im Container nicht verfügbar und werden als Hash-Modell in Python gezeigt (nicht ausgeführt). |
| `beispiele/verfuegbarkeit.ausgabe.txt` | Echte Ausgabe des Laufs von `verfuegbarkeit` |
