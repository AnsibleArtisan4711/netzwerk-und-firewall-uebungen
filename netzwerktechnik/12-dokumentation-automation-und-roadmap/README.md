# 12 Dokumentation

Übung **12.1** (Priorität 2, Vertiefung, kann bei Zeitmangel entfallen). Geschätzte Zeit: 5 bis 7 Stunden (Schätzung; Lehrplan: 9 UE zu 45 Minuten = 6,75 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Netzwerkhardware, kein Funk.

| Datei | Zweck |
|---|---|
| `12.1-dokumentation-automation-und-roadmap.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `dokumentation.sh` | Modul 12: Dokumentation, Automatisierung und Betrieb. Echt: Netzinventar als YAML mit Konsistenzprüfung, Konfigurationserzeugung aus dem Inventar (Jinja2), Ansible-Playbook gegen localhost (Idempotenz, Abweichungserkennung mit --check --diff), Änderung mit Sicherung, Prüfung und Rückfall. Rechenmodelle mit erfundenen Zahlen: Priorisierung und Migrationskosten. |
| `beispiele/dokumentation.ausgabe.txt` | Echte Ausgabe des Laufs von `dokumentation` |
