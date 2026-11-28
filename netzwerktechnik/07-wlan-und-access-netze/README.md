# 07 WLAN

Übung **07.1** (Priorität 1). Geschätzte Zeit: 5 bis 7 Stunden (Schätzung; Lehrplan: 9 UE zu 45 Minuten = 6,75 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk.

| Datei | Zweck |
|---|---|
| `07.1-wlan-und-access-netze.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `wlan.sh` | Modul 7: WLAN-Grundlagen. Im Container gibt es weder WLAN-Hardware noch hostapd; deshalb werden die Rechnungen (Freiraumdämpfung, Kanäle, Link-Budget, Airtime, WPA2-Schlüsselableitung) mit Python ausgeführt und die Client-Isolation (AP-Funktion) mit nftables auf einer Bridge nachgebaut. Funk selbst ist nicht ausgeführt. |
| `beispiele/wlan.ausgabe.txt` | Echte Ausgabe des Laufs von `wlan` |
