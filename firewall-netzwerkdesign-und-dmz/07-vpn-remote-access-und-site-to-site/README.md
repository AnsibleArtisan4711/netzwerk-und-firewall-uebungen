# 07 VPN

Übung **07.1** (Priorität 1). Geschätzte Zeit: 9 bis 12 Stunden (Schätzung; Lehrplan: 15 UE zu 45 Minuten = 11,25 Stunden).

> Skripte im Container ausgeführt (Ubuntu 24.04.5); keine Hersteller-Firewall, kein Inline-IPS.

| Datei | Zweck |
|---|---|
| `07.1-vpn-remote-access-und-site-to-site.md` | Die Übung mit Aufgaben, Kontrollfragen und Musterlösung |
| `vpn.sh` | Modul 7: VPN, Remote Access und Site-to-Site. OpenVPN-Server auf der Firewall (Zertifikate aus eigener CA), Remote Access mit Split- und Full-Tunnel, Standortkopplung mit iroute, Filter auf der Tunnelschnittstelle, TOTP als MFA-Modell (RFC-6238-Testwert), IKE-Vorschlagsabgleich als Modell (kein IPsec ausgeführt), Fehlersuche. |
| `beispiele/vpn.ausgabe.txt` | Echte Ausgabe des Laufs von `vpn` |
