# 14 Praxislabs

Übung **14.1** (Priorität 1). Geschätzte Zeit: 5 bis 6 Stunden (Schätzung; Lehrplan: 8 UE zu 45 Minuten = 6 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS.

| Datei | Zweck |
|---|---|
| `14.1-praxislabs-und-typische-fehlerbilder.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `praxislabs.sh` | Modul 14: Praxislabs und typische Fehlerbilder. Sieben eingebaute Fehler an der Firewall (Regelreihenfolge, DNAT ohne Filterregel, Dienst falsch gebunden, fehlende Rückroute, Log-Regel zu spät, Zertifikat einer fremden CA, falsche VRRP-Kennung) mit Symptom, Diagnose und Behebung, dazu ein Diagnose-Skript als Runbook. |
| `beispiele/praxislabs.ausgabe.txt` | Echte Ausgabe des Laufs von `praxislabs` |
