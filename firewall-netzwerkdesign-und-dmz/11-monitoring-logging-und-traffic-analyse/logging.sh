#!/usr/bin/env bash
# Modul 11: Monitoring, Logging und Traffic-Analyse. Verworfene Pakete per nflog protokollieren, Traffic-Log aus conntrack-Ereignissen (mit Zählern), Threat-Log aus Suricata, Sitzungstabelle, Mitschnitt mit Filter, Aufbewahrung rechnen, Korrelationsregel für einen Portscan, Dashboard-Zahlen, Alarmschwelle. NetFlow/IPFIX und ein SIEM laufen nicht (Modell).
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443; bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80
ip netns exec fwf sysctl -qw net.netfilter.nf_conntrack_acct=1
IN fwf nft -f - <<'N'
table inet protokoll {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "f_c" oifname "f_d" tcp dport { 80, 443 } accept
    log group 5 prefix "DENY " counter drop
  }
}
N
step "1. Verworfene Pakete protokollieren (nflog) und zu einer Tabelle auswerten"
(IN fwf timeout 25 tcpdump -nn -tt -l -i nflog:5 > deny.txt 2>/dev/null &)
sleep 1.5
for p in 22 23 3389 445 8080 5900 25 110 143 993 21 80 443; do IN fwc python3 tcp.py 10.22.2.10 $p > /dev/null; done
IN fwc python3 -c "
import socket
s=socket.create_connection(('10.22.2.10',443),2); s.sendall(b'x'*20000); s.close()"
sleep 1
cat > deny_tabelle.py <<'P'
import re, sys, collections
z = []
for l in open('deny.txt'):
    m = re.match(r'([0-9.]+) IP ([0-9.]+)\.(\d+) > ([0-9.]+)\.(\d+): Flags \[(\w+)', l)
    if m: z.append(m.groups())
print('%d verworfene Verbindungsversuche (SYN)' % len(z))
c = collections.Counter(int(x[4]) for x in z)
for port, n in sorted(c.items()): print('Zielport %-5d %d' % (port, n), end='; ' if port != max(c) else '\n')
P
run "python3 deny_tabelle.py"
echo "Jede Zeile des nflog-Mitschnitts ist ein verworfenes Paket mit Zeit, Quelle, Ziel und Port. In einer echten Firewall liefert das Gerät diese Tabelle als Protokoll; hier entsteht sie aus tcpdump auf der nflog-Schnittstelle."
step "2. Traffic-Log aus conntrack: Verbindungen mit Paket- und Bytezählern"
run "IN fwf conntrack -L 2>/dev/null | grep 'dport=443 ' | grep 'bytes=' | sed -E 's/^tcp +[0-9]+ [0-9]+ //; s/ (id|mark|use)=[0-9]+//g; s/sport=[0-9]{5}/sport=N/g' | cut -c1-200 | sort -t= -k8 | tail -1"
echo "Der Eintrag enthält Pakete und Bytes je Richtung (packets=, bytes=); beim Verbindungsende (conntrack -E, Ereignis DESTROY) wird derselbe Satz ausgegeben. Daraus entstehen Volumenstatistiken ohne Inhalt. Die Zähler brauchen net.netfilter.nf_conntrack_acct=1, sonst fehlen sie."
step "3. Threat-Log: Suricata wertet einen Mitschnitt mit Regeln aus und schreibt Ereignisse (JSON)"
(IN fwf timeout 10 tcpdump -i f_c -w thr.pcap -U > /dev/null 2>&1 &); sleep 1
IN fwc curl -s --max-time 2 -A 'sqlmap/1.7' http://10.22.2.10:80/ > /dev/null
IN fwc curl -s --max-time 2 -d 'x=EICAR-STANDARD-ANTIVIRUS-TEST-FILE' http://10.22.2.10:80/ > /dev/null
sleep 1
cat > thr.rules <<'R'
alert http any any -> any any (msg:"LAB Werkzeug sqlmap"; http.user_agent; content:"sqlmap"; sid:3000001; rev:1;)
alert tcp any any -> any any (msg:"LAB Testzeichenfolge"; content:"EICAR-STANDARD-ANTIVIRUS-TEST-FILE"; sid:3000002; rev:1;)
R
mkdir -p slog; suricata -r thr.pcap -S thr.rules -l slog -k none > /dev/null 2>&1
run "grep '\"event_type\":\"alert\"' slog/eve.json | python3 -c \"
import sys, json
for l in sys.stdin:
    e = json.loads(l); print('%s -> %s  sid %s  %s  (Aktion: %s)' % (e['src_ip'], e['dest_ip'], e['alert']['signature_id'], e['alert']['signature'], e['alert']['action']))\" | sort -u"
echo "Das Threat-Log nennt Signatur, Quelle, Ziel und die Aktion (hier allowed: nur beobachtet, nicht blockiert)."
step "4. Sitzungstabelle: Zustände und Verbindungen je Quelle (conntrack -L)"
run "IN fwf conntrack -L 2>/dev/null | awk '{print \$1, \$4}' | sort | uniq -c | sed -E 's/^ +//' | head -5"
run "IN fwf conntrack -C | sed 's/^/Einträge in der Sitzungstabelle: /'"
echo "Die Tabelle zeigt, was die Firewall gerade kennt. Wächst sie dauernd an, fehlt das Verbindungsende (Zeitgrenzen, Angriffe mit halboffenen Verbindungen). Ein voller Zustandsspeicher lässt neue Verbindungen scheitern (Modul 12)."
step "5. Mitschnitt gezielt: Filter beim Aufnehmen halten die Datei klein, Auswertung danach"
(IN fwf timeout 6 tcpdump -nn -i f_d -w cap.pcap 'tcp port 80 or tcp port 443' -U > /dev/null 2>&1 &); sleep 1
IN fwc python3 tcp.py 10.22.2.10 80 > /dev/null; IN fwc python3 tcp.py 10.22.2.10 443 > /dev/null; IN fwc python3 tcp.py 10.22.2.10 22 > /dev/null; sleep 1
run "tcpdump -nn -r cap.pcap 2>/dev/null | grep -oE '> 10.22.2.10\\.[0-9]+' | sort | uniq -c | sed -E 's/^ +//'"
echo "Der Aufnahmefilter (hier Port 80 oder 443) hat Port 22 weggelassen; aufgenommen wird auf der Seite der DMZ. Mitschnitte enthalten Inhalte und Zugangsdaten: Zugriff beschränken, kurz aufbewahren, rechtliche Vorgaben beachten."
step "6. Aufbewahrung rechnen: Ereignisse pro Sekunde, Größe je Ereignis, Tage (Beispielwerte)"
python3 - <<'P'
for name, eps, b, tage in [('Verbindungsprotokoll', 300, 250, 90), ('Bedrohungsprotokoll', 5, 1200, 365), ('Verworfene Pakete', 800, 180, 30)]:
    gb = eps * b * 86400 * tage / 1e9
    print('%-22s %4d Ereignisse/s x %4d Byte x %3d Tage = %7.1f GB (unkomprimiert)' % (name, eps, b, tage, gb))
print('Faustregel: Menge = Ereignisse/s x Größe x Sekunden. Aufbewahrungsfristen ergeben sich aus Recht, Vertrag und Betrieb und sind hier nicht geprüft; Kompression und Verdichtung (Aggregation) senken den Bedarf.')
P
step "7. Korrelation (SIEM-Idee): viele verworfene Ziele einer Quelle in kurzer Zeit sind ein Portscan"
IN fwf conntrack -F > /dev/null 2>&1; : > deny.txt
(IN fwf timeout 6 tcpdump -nn -tt -l -i nflog:5 > deny.txt 2>/dev/null &); sleep 1
IN fwc nmap -sS -n -Pn -T4 -p 1-40 10.22.2.10 > /dev/null 2>&1; sleep 1.5
cat > korrelation.py <<'P'
import re, collections
ev = []
for l in open('deny.txt'):
    m = re.match(r'([0-9.]+) IP ([0-9.]+)\.\d+ > [0-9.]+\.(\d+): Flags \[S\]', l)
    if m: ev.append((float(m.group(1)), m.group(2), int(m.group(3))))
by = collections.defaultdict(set)
for t, s, p in ev: by[s].add(p)
for s, ports in by.items():
    print('Quelle %s: %d verschiedene Zielports abgewiesen -> %s' % (s, len(ports), 'ALARM: mögliche Portsuche (Schwelle 10)' if len(ports) >= 10 else 'unauffällig'))
P
run "python3 korrelation.py"
echo "Eine einzelne verworfene Verbindung ist unauffällig; erst die Menge verschiedener Ziele einer Quelle fällt auf. Das Beispiel ist eine Regel in Python, kein SIEM-Produkt. Schwellen müssen am echten Verkehr eingestellt werden (Fehlalarme bei Überwachungswerkzeugen)."
step "8. NetFlow/IPFIX und Dashboard: Flussdaten als Modell aus conntrack, Top-Talker"
python3 - <<'P'
flows = [('10.22.1.10', '10.22.2.10', 443, 20500), ('10.22.1.10', '10.22.2.10', 80, 600), ('10.22.1.11', '10.22.2.10', 443, 150000), ('10.22.1.12', '203.0.113.10', 443, 5200000)]
tot = sum(f[3] for f in flows)
print('%-12s %-14s %-5s %12s  Anteil' % ('Quelle', 'Ziel', 'Port', 'Bytes'))
for s, d, p, b in sorted(flows, key=lambda f: -f[3]): print('%-12s %-14s %-5d %12d  %5.1f %% %s' % (s, d, p, b, 100 * b / tot, '#' * max(1, round(40 * b / tot))))
print('NetFlow/IPFIX exportieren genau solche Flussdatensätze (Quelle, Ziel, Port, Bytes, Pakete) an einen Sammler. Es wurde kein Export ausgeführt; die Zahlen sind erfunden.')
P
step "9. Alarmregel: Schwelle über ein Zeitfenster, gegen Dauerfeuer entprellt"
python3 - <<'P'
werte = [3, 4, 2, 5, 40, 55, 48, 3, 2, 60, 4, 3]    # verworfene Pakete pro Minute (erfunden)
schwelle, n = 30, 2; alarm = False; offen = 0
for m, w in enumerate(werte, 1):
    offen = offen + 1 if w > schwelle else 0
    if offen >= n and not alarm: alarm = True; print('Minute %2d: Wert %2d -> ALARM (zweimal hintereinander über %d)' % (m, w, schwelle))
    if offen == 0 and alarm: alarm = False; print('Minute %2d: Wert %2d -> Alarm beendet' % (m, w))
print('Zwei Minuten in Folge verhindern Alarme bei einzelnen Spitzen; die Schwelle 30 und das Fenster sind Beispielwerte und gehören aus dem echten Normalverkehr abgeleitet.')
P
step "10. Logging-Fehlersuche: nichts im Protokoll? Prüfreihenfolge"
run "IN fwf nft list chain inet protokoll weiter | grep -E 'log group|counter' | sed -E 's/packets [0-9]+ bytes [0-9]+/packets N bytes N/' | sed -E 's/^\\s+//'"
echo "Wenn Meldungen fehlen: 1) steht die Log-Regel vor einer endgültigen Regel (accept/drop)? 2) zählt der Zähler? 3) lauscht der Empfänger auf der richtigen Gruppe? 4) ist die Uhrzeit synchron (Korrelation!)? 5) ist der Speicherplatz voll? Reihenfolge der Regeln entscheidet, ob eine Log-Regel überhaupt erreicht wird."
