#!/usr/bin/env bash
# Modul 9: Services in der DMZ und Publishing-Patterns. Web-Publishing mit nginx (TLS am Proxy), API mit Ratenbegrenzung und Token, Split-DNS mit dnsmasq, Musterfilter (WAF-Idee) in nginx, Lastverteiler haproxy mit Gesundheitsprüfung, Zugriffspfade Proxy - App - Datenbank, Fehlersuche bei 502 und 504.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
mkdir -p ng
cat > backend.py <<'P'
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
n = sys.argv[1]
class H(BaseHTTPRequestHandler):
    def do_GET(s): s.send_response(200); s.end_headers(); s.wfile.write(('Backend %s\n' % n).encode())
    do_POST = do_GET
    def log_message(*a): pass
HTTPServer(('10.22.1.10', int(sys.argv[2])), H).serve_forever()
P
bgstart fwc b1 9001 python3 backend.py 1 9001; bgstart fwc b2 9002 python3 backend.py 2 9002; bgstart fwc db 5432 python3 lauscher.py 10.22.1.10 5432
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key -out ca.crt -subj /CN=Lab-CA -days 30 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout s.key -out s.csr -subj /CN=shop.lab.example 2>/dev/null
printf 'subjectAltName=DNS:shop.lab.example\nkeyUsage=digitalSignature\nextendedKeyUsage=serverAuth\n' > s.ext
openssl x509 -req -in s.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out s.crt -days 30 -extfile s.ext 2>/dev/null
IN fwf nft -f - <<'N'
table inet pub {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "f_o" oifname "f_d" tcp dport { 443, 8000 } accept comment "aussen-zu-dmz-web"
    iifname "f_o" oifname "f_d" udp dport 5353 accept comment "aussen-zu-dmz-dns"
    iifname "f_d" oifname "f_c" ip saddr 10.22.2.10 ip daddr 10.22.1.10 tcp dport { 9001, 9002 } counter accept comment "proxy-zu-app"
    counter drop
  }
}
N
step "1. Web-Publishing: nginx in der DMZ beendet TLS und reicht Anfragen an das Backend innen weiter"
cat > ng/web.conf <<'N'
worker_processes 1; pid /tmp/fw22/ng/web.pid; error_log /tmp/fw22/ng/error.log;
events { worker_connections 64; }
http {
  access_log /tmp/fw22/ng/access.log; server_tokens off;
  client_body_temp_path /tmp/fw22/ng/b; proxy_temp_path /tmp/fw22/ng/p; fastcgi_temp_path /tmp/fw22/ng/f; uwsgi_temp_path /tmp/fw22/ng/u; scgi_temp_path /tmp/fw22/ng/s;
  limit_req_zone $binary_remote_addr zone=api:1m rate=2r/s;
  map "$request_uri$http_user_agent" $gesperrt { default 0; "~*(union.+select|\.\./|sqlmap)" 1; }
  server {
    listen 10.22.2.10:443 ssl; server_name shop.lab.example; ssl_certificate /tmp/fw22/s.crt; ssl_certificate_key /tmp/fw22/s.key;
    proxy_connect_timeout 2s; proxy_read_timeout 3s;
    if ($gesperrt) { return 403; }
    location / { proxy_pass http://10.22.1.10:9001; proxy_set_header X-Forwarded-For $remote_addr; }
    location /api/ {
      if ($http_authorization != "Bearer lab-token") { return 401; }
      limit_req zone=api burst=2 nodelay; limit_req_status 429;
      proxy_pass http://10.22.1.10:9002;
    }
  }
}
N
bgstart fwd nginx 443 nginx -c /tmp/fw22/ng/web.conf -g 'daemon off;'
run "IN fwo curl -s --max-time 3 --cacert ca.crt --resolve shop.lab.example:443:10.22.2.10 https://shop.lab.example/"
run "IN fwo curl -s -D - -o /dev/null --max-time 3 --cacert ca.crt --resolve shop.lab.example:443:10.22.2.10 https://shop.lab.example/ | grep -iE '^(HTTP|server)'"
echo "Der Client verbindet sich nur mit dem Proxy; das Zertifikat liegt in der DMZ, das Backend spricht intern unverschlüsselt (in der Praxis auch dort TLS erwägen). server_tokens off versteckt die Version im Kopf 'Server'."
step "2. API-Publishing: Token prüfen und Rate begrenzen (2 Anfragen pro Sekunde, Burst 2)"
c() { IN fwo curl -s --max-time 4 -o /dev/null -w '%{http_code}\n' --cacert ca.crt --resolve shop.lab.example:443:10.22.2.10 "$@"; }
export -f c
run "c https://shop.lab.example/api/x"
run "c -H 'Authorization: Bearer lab-token' https://shop.lab.example/api/x"
echo "--- 8 schnelle Anfragen mit Token:"
for i in 1 2 3 4 5 6 7 8; do c -H 'Authorization: Bearer lab-token' https://shop.lab.example/api/x; done | sort | uniq -c | sed -E 's/^ +//'
echo "Ohne Token: 401. Mit Token die ersten Anfragen 200, danach 429 (zu viele Anfragen). Das schützt das Backend vor Überlast und Durchprobieren; die Grenzwerte sind Beispielwerte. Das Token ist ein Laborwert."
step "3. DNS in der DMZ: zwei Sichten (Split DNS), außen die öffentliche, innen die interne Adresse"
printf 'listen-address=10.22.2.10\nbind-interfaces\nport=5353\nno-resolv\nno-hosts\naddress=/shop.lab.example/203.0.113.1\npid-file=/tmp/fw22/dns-aussen.pid\n' > dns-aussen.conf
printf 'listen-address=10.22.1.10\nbind-interfaces\nport=5353\nno-resolv\nno-hosts\naddress=/shop.lab.example/10.22.2.10\naddress=/intern.lab.example/10.22.1.10\npid-file=/tmp/fw22/dns-innen.pid\n' > dns-innen.conf
bgstart fwd dnsa 5353 dnsmasq -k -C /tmp/fw22/dns-aussen.conf; bgstart fwc dnsi 5353 dnsmasq -k -C /tmp/fw22/dns-innen.conf
IN fwf nft insert rule inet pub weiter iifname '"f_c"' oifname '"f_d"' accept
run "IN fwo dig +short +time=2 +tries=1 @10.22.2.10 -p 5353 shop.lab.example"
run "IN fwc dig +short +time=2 +tries=1 @10.22.1.10 -p 5353 shop.lab.example"
run "IN fwo dig +short +time=2 +tries=1 @10.22.2.10 -p 5353 intern.lab.example; echo \"(leer: der externe Server kennt den internen Namen nicht)\""
echo "Derselbe Name liefert außen die öffentliche Adresse und innen die interne (das vermeidet auch das Hairpin-Problem aus Modul 5). Der externe DNS-Server in der DMZ enthält nur, was öffentlich sein darf."
step "4. Musterfilter (WAF-Idee): einfache Regeln in nginx weisen offensichtliche Angriffsmuster ab"
run "c 'https://shop.lab.example/'"
run "c 'https://shop.lab.example/a?id=1%20union%20select%20passwort'"
run "c --path-as-is 'https://shop.lab.example/../../etc/passwd'"
run "c -A 'sqlmap/1.7' https://shop.lab.example/"
echo "Normale Anfrage 200, Muster mit union select, Verzeichniswechsel und Werkzeug-Kennung 403. Das sind drei einfache Muster, keine Web Application Firewall: ModSecurity oder ein Herstellerprodukt wurden nicht eingesetzt. Reine Musterlisten werden umgangen und erzeugen Fehlalarme; sie ergänzen, ersetzen aber keine sichere Anwendung."
step "5. Lastverteilung mit haproxy: zwei Backends, Gesundheitsprüfung nimmt ein ausgefallenes aus der Verteilung"
cat > haproxy.cfg <<'H'
global
  maxconn 100
defaults
  mode http
  timeout connect 2s
  timeout client 5s
  timeout server 5s
frontend fe
  bind 10.22.2.10:8000
  default_backend app
backend app
  balance roundrobin
  server b1 10.22.1.10:9001 check inter 500ms fall 2 rise 2
  server b2 10.22.1.10:9002 check inter 500ms fall 2 rise 2
H
bgstart fwd hap 8000 haproxy -f /tmp/fw22/haproxy.cfg -db
verteil() { for i in 1 2 3 4 5 6; do IN fwo curl -s --max-time 3 http://10.22.2.10:8000/; done | sort | uniq -c | sed -E 's/^ +//'; }
echo "--- 6 Anfragen, beide Backends gesund:"; verteil
kill $(cat b2.pid) 2>/dev/null; sleep 2.5
echo "--- Backend 2 ist ausgefallen; nach der Gesundheitsprüfung (alle 0,5 s, 2 Fehler):"; verteil
echo "Die Gesundheitsprüfung (check) erkennt den Ausfall und schickt keine Anfragen mehr dorthin; Nutzer merken höchstens einzelne fehlgeschlagene Anfragen in den ersten Sekunden. Sitzungsbindung, Zustandsprüfung auf Anwendungsebene und Hochverfügbarkeit des Lastverteilers selbst (Modul 12) sind hier nicht gezeigt."
bgstart fwc b2 9002 python3 backend.py 2 9002
step "6. Zugriffspfade Proxy - App - Datenbank: nur die vorgesehenen Wege sind offen"
pruefe fwd 10.22.1.10 9001 offen "Proxy -> App 9001"
pruefe fwd 10.22.1.10 5432 zu "Proxy -> Datenbank 5432"
pruefe fwo 10.22.1.10 9001 zu "aussen -> App direkt"
pruefe fwo 10.22.2.10 443 offen "aussen -> Proxy 443"
pruefe fwd 203.0.113.10 443 zu "DMZ -> aussen (Server initiiert)"
pruefe_summe
echo "Die Datenbank ist nur aus der App-Schicht erreichbar, nie aus der DMZ: jede Stufe spricht nur mit der nächsten. In diesem Labor liegen App und Datenbank aus Platzgründen auf demselben Namensraum, die Regeln zwischen ihnen wurden nicht gezeigt."
step "7. Fehlersuche: 502 (Backend nicht erreichbar) gegen 504 (Backend antwortet nicht)"
kill $(cat b1.pid) 2>/dev/null; sleep 1
run "c https://shop.lab.example/"
run "grep -c 'Connection refused' ng/error.log | sed 's/^/Fehlermeldungen Connection refused im Fehlerprotokoll: /'"
bgstart fwc b1 9001 python3 backend.py 1 9001
IN fwf nft insert rule inet pub weiter ip daddr 10.22.1.10 tcp dport 9001 drop
run "c https://shop.lab.example/"
run "grep -c 'timed out' ng/error.log | sed 's/^/Fehlermeldungen timed out im Fehlerprotokoll: /'"
echo "502: Der Proxy erreicht das Backend, bekommt aber sofort eine Ablehnung (Dienst steht, Port zu). 504: Es gibt gar keine Antwort (Drop durch eine Firewall, Route fehlt, Dienst hängt). Im ersten Fall den Dienst prüfen, im zweiten die Firewall-Zähler."
echo "Mail-Relay in der DMZ: siehe Modul 4, Schritt 5 (Modell eines Gateways, das nur die eigene Domäne annimmt)."
