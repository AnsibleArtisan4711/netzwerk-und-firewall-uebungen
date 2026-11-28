#!/usr/bin/env bash
# Modul 8: Next-Generation Firewall und Security Services. Anwendungserkennung (Suricata erkennt SSH auf Port 80), URL- und DNS-Regeln, Testzeichenfolge als Malware-Ersatz, IDS-Meldungen aus einem Mitschnitt, IPS-Wirkung als Modell (nfqueue fehlt im Kernel), TLS-Inspektion mit eigener CA, User-ID als Modell.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80
cat > httpsrv.py <<'P'
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(s): s.send_response(200); s.end_headers(); s.wfile.write(b'ok\n')
    do_POST = do_GET
    def log_message(*a): pass
HTTPServer(('10.22.2.10', 8081), H).serve_forever()
P
bgstart fwd h8081 8081 python3 httpsrv.py
cat > sshbanner.py <<'P'
import socket
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind(('10.22.2.10', 2222)); s.listen(5)
while True:
    c, a = s.accept(); c.sendall(b'SSH-2.0-OpenSSH_9.6\r\n'); c.recv(100); c.close()
P
bgstart fwd s2222 2222 python3 sshbanner.py
step "1. Verkehr erzeugen und an der Firewall mitschneiden (ein Mitschnitt, mehrere Anwendungen)"
(IN fwf timeout 12 tcpdump -i f_c -w ngfw.pcap -U > /dev/null 2>&1 &); sleep 1
IN fwc curl -s --max-time 3 -H 'Host: shop.example' http://10.22.2.10:8081/ > /dev/null
IN fwc curl -s --max-time 3 -H 'Host: gluecksspiel.example' http://10.22.2.10:8081/ > /dev/null
IN fwc curl -s --max-time 3 -d 'datei=EICAR-STANDARD-ANTIVIRUS-TEST-FILE' http://10.22.2.10:8081/upload > /dev/null
IN fwc curl -s --max-time 3 -A 'sqlmap/1.7' 'http://10.22.2.10:8081/index?id=1%20OR%201=1' > /dev/null
IN fwc python3 -c "
import socket; s=socket.create_connection(('10.22.2.10',2222),2); print('Banner:', s.recv(50).decode().strip()); s.sendall(b'x'); s.close()" > banner.txt
IN fwc python3 -c "
import socket; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.sendto(bytes.fromhex('1a2b01000001000000000000')+b'\x03bad\x07example\x00\x00\x01\x00\x01',('10.22.2.10',53))"
sleep 2
run "tcpdump -nn -r ngfw.pcap 2>/dev/null | wc -l | sed 's/^/Pakete im Mitschnitt: /'"
echo "Der Verkehr geht an einen Webserver (Port 8081), einen Dienst mit SSH-Banner (Port 2222) und einen DNS-Port (53); geprüft wird erst im nächsten Schritt, vom Mitschnitt aus (Modus IDS: beobachten und melden, nicht eingreifen)."
step "2. Anwendungserkennung statt Portnummer: Suricata erkennt das Protokoll am Inhalt"
cat > ngfw.rules <<'R'
alert tcp any any -> any any (msg:"LAB App SSH (auf beliebigem Port)"; app-layer-protocol:ssh; flow:to_client; sid:2000001; rev:1;)
alert http any any -> any any (msg:"LAB URL-Kategorie Gluecksspiel"; http.host; content:"gluecksspiel.example"; sid:2000002; rev:1;)
alert http any any -> any any (msg:"LAB Werkzeug sqlmap"; http.user_agent; content:"sqlmap"; sid:2000003; rev:1;)
alert http any any -> any any (msg:"LAB SQL-Injection-Muster"; http.uri; content:"OR 1=1"; nocase; sid:2000004; rev:1;)
alert tcp any any -> any any (msg:"LAB Testzeichenfolge (Malware-Ersatz)"; content:"EICAR-STANDARD-ANTIVIRUS-TEST-FILE"; sid:2000005; rev:1;)
alert dns any any -> any any (msg:"LAB DNS bad.example"; dns.query; content:"bad.example"; sid:2000006; rev:1;)
R
mkdir -p slog; suricata -r ngfw.pcap -S ngfw.rules -l slog -k none > slog/lauf.txt 2>&1
run "grep -o 'app_proto\":\"[a-z]*\"' slog/eve.json | sort | uniq -c | sed -E 's/^ +//'"
run "grep 'event_type\":\"flow' slog/eve.json | python3 -c \"
import sys, json
for l in sys.stdin:
    e = json.loads(l)
    if e.get('dest_port') in (8081, 2222): print('Zielport %s: erkannt als %s' % (e['dest_port'], e.get('app_proto')))
\" | sort -u"
echo "Der SSH-Dienst hört hier auf Port 2222: eine reine Portregel hielte ihn für unbekannt, die Inhaltserkennung nennt ihn SSH. Das ist der Kern von Application Control: Regeln auf die Anwendung statt auf den Port."
step "3. Meldungen: URL-Kategorie, Werkzeug-Erkennung, Angriffsmuster, Testzeichenfolge, DNS"
run "sed -E 's/^[0-9/:. -]+  //; s/ \\[Classification.*//; s/\\{TCP\\}|\\{UDP\\}//' slog/fast.log | sed -E 's/\\[\\*\\*\\] \\[1:(20000[0-9]+):1\\] /\\1 /; s/ \\[\\*\\*\\]//' | sort -u | cut -c1-110"
echo "Jede Meldung hat eine Signatur-ID (sid), eine Beschreibung und die beteiligten Adressen. Im Modus IDS bleibt der Verkehr unberührt; die Meldung geht ins Protokoll (Modul 11)."
step "4. IPS: dieselben Regeln mit Aktion drop (Modell, nicht ausgeführt: nfqueue fehlt im Kernel des Containers)"
python3 - <<'P'
treffer = [('LAB App SSH', 'alert'), ('LAB URL-Kategorie Gluecksspiel', 'drop'), ('LAB SQL-Injection-Muster', 'drop'), ('LAB Testzeichenfolge', 'drop'), ('LAB DNS bad.example', 'reject')]
print('%-34s %-8s %s' % ('Signatur', 'Aktion', 'Folge für die Verbindung'))
for n, a in treffer:
    print('%-34s %-8s %s' % (n, a, {'alert': 'nur Meldung', 'drop': 'Paket verworfen, Verbindung bricht ab (nur im Inline-Modus)', 'reject': 'Verbindung aktiv abgelehnt'}[a]))
print('Inline (IPS) sitzt das Gerät im Datenweg: Fehlalarme (False Positives) unterbrechen dann echten Verkehr. Deshalb zuerst im Beobachtungsmodus (IDS) einstellen, erst später auf drop stellen.')
P
step "5. Schadsoftware-Schutz: Dateisignatur (Hash) und Inhalt prüfen, Ausnahme für bekannt Gutes"
python3 - <<'P'
import hashlib
bekannt_schlecht = {hashlib.sha256(b'EICAR-STANDARD-ANTIVIRUS-TEST-FILE').hexdigest(): 'Testzeichenfolge'}
dateien = {'bericht.txt': b'Quartalsbericht', 'test.txt': b'EICAR-STANDARD-ANTIVIRUS-TEST-FILE', 'neu.bin': b'\x00\x01\x02 unbekannt'}
for n, d in dateien.items():
    h = hashlib.sha256(d).hexdigest()
    print('%-12s sha256 %s... %s' % (n, h[:12], 'GESPERRT: ' + bekannt_schlecht[h] if h in bekannt_schlecht else 'frei (Hash unbekannt, kein Urteil über Unbekanntes)'))
print('Hash-Listen erkennen nur Bekanntes; Neues braucht Verhaltensprüfung (Sandbox), die hier nicht läuft. Die Zeichenfolge ist die Testzeichenfolge der Antivirus-Branche und kein Schadcode.')
P
step "6. TLS-Inspektion: die Firewall tritt als Mittelsmann auf und braucht dafür eine CA, der der Client vertraut"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key -out ca.crt -subj /CN=Lab-Inspektions-CA -days 30 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout s.key -out s.csr -subj /CN=inspect.lab.example 2>/dev/null
printf 'subjectAltName=DNS:inspect.lab.example\nkeyUsage=digitalSignature\nextendedKeyUsage=serverAuth\n' > s.ext
openssl x509 -req -in s.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out s.crt -days 30 -extfile s.ext 2>/dev/null
(ip netns exec fwd openssl s_server -accept 10.22.2.10:4443 -cert s.crt -key s.key -www > tls.log 2>&1 & echo $! > tls.pid)
for i in $(seq 20); do ip netns exec fwd ss -ltn | grep -q ':4443 ' && break; sleep 0.25; done
run "IN fwc curl -s --max-time 3 --resolve inspect.lab.example:4443:10.22.2.10 https://inspect.lab.example:4443/ 2>&1 | head -1; echo Rückgabewert curl: \${PIPESTATUS[0]}"
run "IN fwc curl -s --max-time 3 --cacert ca.crt --resolve inspect.lab.example:4443:10.22.2.10 https://inspect.lab.example:4443/ -o /dev/null -w 'HTTP %{http_code}, Prüfung des Zertifikats: %{ssl_verify_result}\n'"
echo "Ohne die CA im Zertifikatsspeicher des Clients (Rückgabewert 60) lehnt der Client das Zertifikat ab; mit der CA ist die Kette gültig. Eine Firewall mit TLS-Inspektion verteilt ihre CA deshalb an alle Clients. Nachteile: Datenschutz und Betriebsrecht klären (Mitbestimmung), Banken und Gesundheitsdaten meist ausnehmen, Pinning-Anwendungen brechen."
kill $(cat tls.pid) 2>/dev/null
step "7. User-ID als Modell: Adressen im Protokoll werden Anmeldeereignissen zugeordnet (erfundene Daten)"
python3 - <<'P'
logins = [('08:01', 'anna', '10.22.1.10'), ('08:30', 'ben', '10.22.1.11'), ('13:00', 'cara', '10.22.1.10')]
treffer = [('08:15', '10.22.1.10', 'LAB URL-Kategorie Gluecksspiel'), ('08:40', '10.22.1.11', 'LAB Werkzeug sqlmap'), ('13:05', '10.22.1.10', 'LAB DNS bad.example')]
def wer(zeit, ip):
    kandidat = [u for t, u, a in logins if a == ip and t <= zeit]
    return kandidat[-1] if kandidat else '?'
for z, ip, m in treffer: print('%s %-11s %-6s %s' % (z, ip, wer(z, ip), m))
print('Dieselbe Adresse gehört zu verschiedenen Zeiten verschiedenen Personen (DHCP, geteilte Rechner): eine Zuordnung ohne Zeitbezug wäre falsch. Rechtliche Vorgaben zur Auswertung personenbezogener Protokolle sind zu klären (hier nicht geprüft).')
P
step "8. NGFW-Fehlersuche: Fehlalarm erkennen und Regel anpassen"
run "grep -c 'sqlmap' slog/fast.log | sed 's/^/Treffer der Regel Werkzeug sqlmap: /'"
echo "Frage bei jedem Treffer: Stimmt die Beschreibung (Signatur) zum Verkehr? Ist das Ziel wirklich verwundbar? Gehört die Quelle zu einem erlaubten Test? Falsch ausgelöste Regeln werden mit einer Ausnahme für Quelle und Signatur entschärft (nicht global abgeschaltet) und das dokumentiert."
