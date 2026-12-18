# Befehle und Aussagen, die nicht bestätigt sind

Prüfliste für den ersten Durchlauf in einer eigenen Umgebung: Befund und Datum eintragen, danach den Hinweis in der Übung entfernen. Legende: **L** = im Labor (Cloud-Container) ausgeführt; **–** = nicht ausgeführt.

| Modul | Befehl oder Aussage | Status | Nächster Schritt |
|---|---|---|---|
| alle | Oberfläche von Wireshark (Menüpfade, Filterleiste, Profile) | – (nach Wissensstand beschrieben) | in der eigenen Wireshark-Version nachvollziehen |
| alle | Ausführung unter Windows (Npcap, `dumpcap`) | – | in einer Linux-Umgebung oder mit Wireshark unter Windows prüfen |
| 01 bis 05 | `tshark`, `tcpdump`, Skripte mit erzeugten Mitschnitten | L | mit eigenen Mitschnitten wiederholen |
| 03 | Mitschnitt über SSH (`ssh host tcpdump -w - | …`) | – | mit zwei Rechnern im Labor prüfen |
| 03 | SPAN-Port und TAP | – | am Switch bzw. mit Hardware prüfen |
| 04 | Wireshark-Profile unter Windows | – | Ordner des Profils prüfen |
| 06 | NetFlow v5 auf dem Loopback | L (Dekodierung mit `tshark`) | Export auf einem Router einrichten und prüfen |
| 06 | IPFIX, NetFlow v9, Gerätekonfiguration | – (beschrieben) | in einem Labor mit Router oder Exporter nachbauen |
| 07 | Eigener Collector | L (vereinfacht) | mit einem Produkt-Collector vergleichen |
| 08 | Wiederholungen und Zero-Window | L (künstlich erzeugte Mitschnitte) | an echtem Verkehr mit Verlust (zum Beispiel `tc netem` im Labor) prüfen |
| 09 | Scan-, Beaconing- und Abflussmuster | L (künstlich) | an Daten aus der eigenen Umgebung prüfen |
| 10 | TLS, HTTP, DNS auf dem Loopback | L | mit Netzverzögerung prüfen |
| 11 | Zeilenformat des Cloud-Flow-Protokolls | – (nach Wissensstand) | mit der Dokumentation des Anbieters vergleichen |
| 12 | Zeitplaner (cron) und Lizenz-/Rechtsfragen | – | vor dem Einsatz mit Datenschutz und Rechtsabteilung klären |
