# 15 Automation

Übung **15.1** (Priorität 2, Vertiefung, kann bei Zeitmangel entfallen). Geschätzte Zeit: 8 bis 11 Stunden (Schätzung; Lehrplan: 14 UE zu 45 Minuten = 10,5 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS.

| Datei | Zweck |
|---|---|
| `15.1-automation-migration-kosten-und-roadmap.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `automation.sh` | Modul 15: Automation, Migration, Kosten und Roadmap. Firewall as Code (YAML -> nft, Syntaxprüfung, Tests), JSON-Schnittstelle von nftables, Ansible (lokal, idempotent), Migration einer alten Regelliste, Kostenrechnung, Sichern und Wiederherstellen, Wiederanlauf-Prüfung, 30-60-90-Plan, Dokumentation aus der Quelle (Regelmatrix, Servicematrix, Datenflussdiagramm), Betriebsstandards als Prüfung. Terraform ist nicht installiert (nicht ausgeführt). |
| `beispiele/automation.ausgabe.txt` | Echte Ausgabe des Laufs von `automation` |
