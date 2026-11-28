#!/usr/bin/env bash
# Modul 4: DMZ-Konzepte und Perimeterdesign. Drei-Schenkel-DMZ mit Prüfmatrix, kompromittierter DMZ-Server, zwei hintereinander geschaltete Firewalls, Reverse Proxy (nginx), Mail-Gateway-Modell, Jump Host, DMZ-Fehlersuche.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443; bgstart fwd w22 22 python3 lauscher.py 10.22.2.10 22
bgstart fwc i22 22 python3 lauscher.py 10.22.1.10 22; bgstart fwc i445 445 python3 lauscher.py 10.22.1.10 445; bgstart fwo o443 443 python3 lauscher.py 203.0.113.10 443
step "1. Single-Firewall-DMZ (drei Schenkel): innen, DMZ, außen an einer Firewall"
IN fwf nft -f - <<'N'
table inet dmz {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "f_o" oifname "f_d" tcp dport 443 accept comment "aussen-zu-dmz-https"
    iifname "f_c" oifname "f_d" tcp dport 443 accept comment "innen-zu-dmz-https"
    iifname "f_c" oifname "f_d" ip saddr 10.22.1.10 tcp dport 22 accept comment "admin-zu-dmz-ssh"
    iifname "f_c" oifname "f_o" tcp dport 443 accept comment "innen-nach-aussen-https"
    iifname "f_d" oifname "f_c" log prefix "DMZ-nach-innen " counter drop
    counter drop
  }
}
N
echo "Prüfmatrix (soll gegen ist):"
pruefe fwo 10.22.2.10 443 offen "aussen -> DMZ https"
pruefe fwo 10.22.2.10 22 zu "aussen -> DMZ ssh"
pruefe fwo 10.22.1.10 445 zu "aussen -> innen smb"
pruefe fwc 10.22.2.10 443 offen "innen -> DMZ https"
pruefe fwc 10.22.2.10 22 offen "admin (innen) -> DMZ ssh"
pruefe fwc 203.0.113.10 443 offen "innen -> aussen https"
pruefe fwd 10.22.1.10 445 zu "DMZ -> innen smb"
pruefe fwd 10.22.1.10 22 zu "DMZ -> innen ssh"
pruefe_summe
step "2. Der DMZ-Server wird übernommen: Angriff nach innen scheitert, der Versuch bleibt im Zähler sichtbar"
run "IN fwf nft list chain inet dmz weiter | grep 'DMZ-nach-innen' | sed -E 's/packets [0-9]+ bytes [0-9]+/packets N bytes N/'"
run "IN fwf nft list chain inet dmz weiter | grep -o 'counter packets [0-9]*' | sed -n '1p' | sed 's/^/Zähler der DMZ-nach-innen-Regel: /'"
echo "Die DMZ ist die Zone, der man am wenigsten vertraut: sie darf nach innen gar nichts initiieren. Treffer in dieser Regel sind ein Alarmsignal (Modul 11)."
step "3. Dual-Firewall-DMZ: zwei Firewalls hintereinander, die DMZ liegt dazwischen"
ns_up fwa fwb fwx fwm fwi fwe
link fwe e0 fwa a_out; link fwa a_dmz fwx x_a; link fwx x_b fwb b_dmz; link fwb b_in fwi i_b; link fwm m0 fwx x_m
ip -n fwx link add br0 type bridge; for p in x_a x_b x_m; do ip -n fwx link set $p master br0; done; ip -n fwx link set br0 up
ip -n fwa addr add 198.51.100.2/24 dev a_out; ip -n fwe addr add 198.51.100.10/24 dev e0
ip -n fwa addr add 10.22.8.1/24 dev a_dmz; ip -n fwb addr add 10.22.8.2/24 dev b_dmz; ip -n fwm addr add 10.22.8.10/24 dev m0
ip -n fwb addr add 10.22.9.1/24 dev b_in; ip -n fwi addr add 10.22.9.10/24 dev i_b
ip -n fwi route add default via 10.22.9.1; ip -n fwm route add default via 10.22.8.1; ip -n fwm route add 10.22.9.0/24 via 10.22.8.2
ip -n fwa route add 10.22.9.0/24 via 10.22.8.2; ip -n fwb route add default via 10.22.8.1; ip -n fwe route add 10.22.0.0/16 via 198.51.100.2
fwd_on; ip netns exec fwa sysctl -qw net.ipv4.ip_forward=1; ip netns exec fwb sysctl -qw net.ipv4.ip_forward=1
bgstart fwm m443 443 python3 lauscher.py 10.22.8.10 443; bgstart fwi i9445 445 python3 lauscher.py 10.22.9.10 445
IN fwa nft -f - <<'N'
table inet aussen {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "a_out" tcp dport 443 ip daddr 10.22.8.10 accept
  }
}
N
IN fwb nft -f - <<'N'
table inet innen {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "b_in" oifname "b_dmz" tcp dport 443 accept
  }
}
N
echo "Außen-Firewall (fwa) erlaubt nur https zum DMZ-Server; innere Firewall (fwb) erlaubt nur innen -> DMZ https:"
pruefe fwe 10.22.8.10 443 offen "aussen -> DMZ https (Dual)"
pruefe fwe 10.22.9.10 445 zu "aussen -> innen smb (Dual)"
pruefe fwi 10.22.8.10 443 offen "innen -> DMZ https (Dual)"
pruefe fwm 10.22.9.10 445 zu "DMZ -> innen smb (Dual)"
pruefe_summe
echo "--- Fehler an der Außen-Firewall: Regel 'accept' für alles. Die innere Firewall hält trotzdem:"
IN fwa nft add rule inet aussen weiter accept
pruefe fwe 10.22.9.10 445 zu "aussen -> innen smb (fwa offen)"
pruefe_summe
echo "Zwei Firewalls mit verschiedener Konfiguration (am besten unterschiedlicher Hersteller oder getrennte Pflege) verhindern, dass ein einzelner Fehler den Schutz aufhebt; sie kosten mehr Betrieb und Geräte."
step "4. Reverse Proxy in der DMZ (nginx): der Client spricht nur mit dem Proxy, das Backend bleibt innen"
mkdir -p rp; cat > rp/proxy.conf <<'N'
worker_processes 1; pid /tmp/fw22/rp/nginx.pid; error_log /tmp/fw22/rp/error.log;
events { worker_connections 64; }
http { access_log /tmp/fw22/rp/access.log; client_body_temp_path /tmp/fw22/rp/b; proxy_temp_path /tmp/fw22/rp/p; fastcgi_temp_path /tmp/fw22/rp/f; uwsgi_temp_path /tmp/fw22/rp/u; scgi_temp_path /tmp/fw22/rp/s;
  server { listen 10.22.2.10:8080; location / { proxy_pass http://10.22.1.10:9000; proxy_set_header X-Forwarded-For $remote_addr; proxy_set_header Host $host; } } }
N
cat > backend.py <<'P'
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(s):
        s.send_response(200); s.end_headers(); s.wfile.write(('Backend sieht Verbindung von %s, X-Forwarded-For=%s\n' % (s.client_address[0], s.headers.get('X-Forwarded-For'))).encode())
    def log_message(*a): pass
HTTPServer(('10.22.1.10', 9000), H).serve_forever()
P
bgstart fwc be 9000 python3 backend.py
bgstart fwd nginx 8080 nginx -c /tmp/fw22/rp/proxy.conf -g 'daemon off;'
IN fwf nft insert rule inet dmz weiter iifname '"f_o"' oifname '"f_d"' tcp dport 8080 accept
IN fwf nft insert rule inet dmz weiter iifname '"f_d"' oifname '"f_c"' ip saddr 10.22.2.10 ip daddr 10.22.1.10 tcp dport 9000 accept
run "IN fwo curl -s --max-time 3 http://10.22.2.10:8080/"
run "IN fwo curl -s --max-time 2 http://10.22.1.10:9000/ ; echo \"Rückgabewert curl: \$? (28 = Zeitüberschreitung)\""
echo "Nur der Proxy (10.22.2.10) darf das Backend auf Port 9000 erreichen; der Client von außen sieht nur den Proxy. Das Backend kennt den echten Client nur über den Header X-Forwarded-For."
step "5. Mail-Gateway: nimmt Post nur für die eigene Domäne an (Modell mit kleinem SMTP-Server in Python, kein echter Mailserver)"
cat > relay.py <<'P'
import socket, sys
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind(('10.22.2.10', 2525)); s.listen(5)
while True:
    c, a = s.accept(); f = c.makefile('rw', newline='\r\n'); f.write('220 gateway.lab.example ESMTP\r\n'); f.flush()
    for l in f:
        u = l.strip().upper()
        if u.startswith('EHLO') or u.startswith('HELO'): f.write('250 gateway.lab.example\r\n')
        elif u.startswith('MAIL'): f.write('250 ok\r\n')
        elif u.startswith('RCPT'): f.write('250 ok\r\n' if u.rstrip('>').endswith('@LAB.EXAMPLE') else '554 5.7.1 Relaying denied\r\n')
        elif u.startswith('QUIT'): f.write('221 bye\r\n'); f.flush(); break
        else: f.write('250 ok\r\n')
        f.flush()
    c.close()
P
bgstart fwd smtp 2525 python3 relay.py
IN fwf nft insert rule inet dmz weiter iifname '"f_o"' oifname '"f_d"' tcp dport 2525 accept
run "IN fwo swaks --server 10.22.2.10:2525 --from a@extern.example --to b@lab.example --quit-after RCPT 2>&1 | grep -A1 -- '-> RCPT' | sed -E 's/^ +//'"
run "IN fwo swaks --server 10.22.2.10:2525 --from a@extern.example --to opfer@fremd.example --quit-after RCPT 2>&1 | grep -A1 -- '-> RCPT' | sed -E 's/^ +//'"
echo "Ein Mail-Gateway in der DMZ nimmt Post für die eigene Domäne an und lehnt fremde Empfänger ab (kein offenes Relay). Spam- und Virenprüfung kämen im echten System dazu; hier nicht ausgeführt."
step "6. Jump Host (Bastion): Verwaltung nur über einen Sprungrechner (vereinfacht: der Jump Host wird an seiner Quelladresse erkannt)"
IN fwf nft insert rule inet dmz weiter iifname '"f_c"' oifname '"f_d"' ip saddr 10.22.1.77 tcp dport 22 accept
ip -n fwc addr add 10.22.1.77/24 dev c0
echo "--- Die Admin-Regel aus Schritt 1 (jeder Nutzer darf SSH) wird entfernt; dann ist der Direktzugriff gesperrt:"
IN fwf nft -a list chain inet dmz weiter | grep 'admin-zu-dmz-ssh' | sed -E 's/.*# handle //' | while read h; do IN fwf nft delete rule inet dmz weiter handle $h; done
pruefe fwc 10.22.2.10 22 zu "Nutzer direkt -> DMZ ssh"
echo "--- Der Jump Host 10.22.1.77 (Quelladresse erzwungen) erreicht den Port:"
run "IN fwc python3 -c \"
import socket
s=socket.socket(); s.bind(('10.22.1.77',0)); s.settimeout(1); s.connect(('10.22.2.10',22)); print('Jump Host 10.22.1.77 -> DMZ ssh: offen')\""
echo "Nur die Quelladresse des Jump Hosts darf auf die Verwaltungsports; Nutzer melden sich zuerst am Jump Host an (Protokollierung, MFA, Sitzungsaufzeichnung dort). In der Übung ersetzt eine Quelladresse den Anmeldevorgang."
step "7. DMZ-Fehlersuche: wo bleibt das Paket? Zähler je Regel an der Firewall"
IN fwo python3 tcp.py 10.22.2.10 3306 > /dev/null
run "IN fwf nft list chain inet dmz weiter | grep -E 'counter packets [1-9]' | sed -E 's/packets [0-9]+ bytes [0-9]+/packets N bytes N/' | sed -E 's/^\s+//'"
echo "Der Verbindungsversuch auf einen nicht freigegebenen Port (3306) endet in der letzten Regel (counter drop). Vorgehen: Quelle und Ziel bestimmen, Route prüfen, Zähler vor und hinter der Firewall vergleichen, Dienst im Ziel prüfen (ss -ltn)."
