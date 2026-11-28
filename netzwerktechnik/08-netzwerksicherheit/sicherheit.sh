#!/usr/bin/env bash
# Modul 8: Netzwerksicherheit. Zonenmodell mit nftables (innen, DMZ, außen), automatische Prüfmatrix, Härtungsprüfung offener Ports, WireGuard-Tunnel zwischen zwei Standorten; 802.1X wird als Zustandsmodell in Python gezeigt (kein RADIUS-Server im Container, nicht ausgeführt).
. "$(dirname "$0")/../lab.sh"
lab_up
ns_up ntfw nti ntd nto
link nti i0 ntfw f_in; link ntd d0 ntfw f_dmz; link nto o0 ntfw f_out
ip -n nti addr add 10.23.80.10/24 dev i0; ip -n ntfw addr add 10.23.80.1/24 dev f_in
ip -n ntd addr add 10.23.81.10/24 dev d0; ip -n ntfw addr add 10.23.81.1/24 dev f_dmz
ip -n nto addr add 203.0.113.10/24 dev o0; ip -n ntfw addr add 203.0.113.1/24 dev f_out
ip -n nti route add default via 10.23.80.1; ip -n ntd route add default via 10.23.81.1; ip -n nto route add 10.23.0.0/16 via 203.0.113.1; fwd ntfw
cat > lauscher.py <<'P'
import socket, sys
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[1], int(sys.argv[2]))); s.listen(5)
while True: s.accept()[0].close()
P
cat > tcp.py <<'P'
import socket, sys
try: socket.create_connection((sys.argv[1], int(sys.argv[2])), 1).close(); print('offen')
except OSError: print('zu')
P
bgstart ntd w80 80 python3 lauscher.py 10.23.81.10 80; bgstart ntd w443 443 python3 lauscher.py 10.23.81.10 443; bgstart ntd w22 22 python3 lauscher.py 10.23.81.10 22
bgstart nti i22 22 python3 lauscher.py 10.23.80.10 22; bgstart nti i445 445 python3 lauscher.py 10.23.80.10 445
step "1. Zonenmodell: Standardverbot (policy drop) und nur erlaubte Verbindungen"
IN ntfw nft -f - <<'N'
table inet zonen {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "f_in" oifname "f_dmz" tcp dport { 80, 443, 22 } accept
    iifname "f_in" oifname "f_out" accept
    iifname "f_out" oifname "f_dmz" tcp dport 443 accept
    iifname "f_dmz" oifname "f_in" log prefix "DMZ-nach-innen " counter drop
    counter drop
  }
}
N
run "IN ntfw nft list chain inet zonen weiter | sed -n '/policy/,\$p' | sed -E 's/^\s+//' | head -9"
echo "Regelreihenfolge: spezifische Freigaben zuerst, Standardverbot (policy drop) am Ende; ct state erlaubt nur die Antworten bereits erlaubter Verbindungen."
step "2. Prüfmatrix: erwartet gegen tatsächlich (automatischer Test der Zonentrennung)"
cat > matrix.sh <<'M'
#!/usr/bin/env bash
# Spalten: Quelle, Ziel-IP, Port, erwartet
ok=0; bad=0
while read q ip port erw bez; do
  ist=$(ip netns exec $q python3 tcp.py $ip $port)
  if [ "$ist" = "$erw" ]; then ok=$((ok+1)); st=ok; else bad=$((bad+1)); st=ABWEICHUNG; fi
  printf '%-34s erwartet %-5s ist %-5s %s\n' "$bez" "$erw" "$ist" "$st"
done <<'T'
nti 10.23.81.10 80 offen innen -> DMZ Web
nti 10.23.81.10 22 offen innen -> DMZ SSH
nto 10.23.81.10 443 offen aussen -> DMZ HTTPS
nto 10.23.81.10 80 zu aussen -> DMZ HTTP
nto 10.23.81.10 22 zu aussen -> DMZ SSH
nto 10.23.80.10 445 zu aussen -> innen SMB
ntd 10.23.80.10 445 zu DMZ -> innen SMB
ntd 10.23.80.10 22 zu DMZ -> innen SSH
T
echo "Ergebnis: $ok wie erwartet, $bad Abweichungen"; [ $bad = 0 ]
M
chmod +x matrix.sh; run "./matrix.sh"
run "IN ntfw nft list chain inet zonen weiter | grep -E 'counter packets' | sed -E 's/ bytes [0-9]+//; s/^\s+//'"
echo "Die Zähler zeigen, wie viele Pakete auf die Standard-Sperrregel trafen: so erkennt man blockierte Verbindungen und fehlerhafte Freigaben."
step "3. Fehler im Regelwerk finden: eine zu breite Freigabe schlägt in der Matrix an"
IN ntfw nft insert rule inet zonen weiter iifname f_out oifname f_dmz accept
run "./matrix.sh | grep -E 'ABWEICHUNG|Ergebnis'"
IN ntfw nft -a list chain inet zonen weiter | awk '/iifname "f_out" oifname "f_dmz" accept/{print $NF}' | while read h; do IN ntfw nft delete rule inet zonen weiter handle $h; done
run "./matrix.sh | grep -E 'Ergebnis'"
step "4. Härtung: nur erlaubte Dienste dürfen lauschen (Soll-Ist-Vergleich der offenen Ports)"
cat > ports_pruefen.py <<'P'
#!/usr/bin/env python3
# Vergleicht die lauschenden TCP-Ports (ss) eines Namensraums mit einer Soll-Liste
import subprocess, sys
ns, soll = sys.argv[1], set(int(p) for p in sys.argv[2].split(','))
aus = subprocess.run(['ip', 'netns', 'exec', ns, 'ss', '-tlnH'], capture_output=True, text=True).stdout
ist = set(int(z.split()[3].rsplit(':', 1)[1]) for z in aus.splitlines())
print('Namensraum %s: Soll %s, Ist %s' % (ns, sorted(soll), sorted(ist)))
for p in sorted(ist - soll): print('  UNERWARTET offen: Port %d' % p)
for p in sorted(soll - ist): print('  Dienst fehlt: Port %d' % p)
sys.exit(0 if ist == soll else 1)
P
run "python3 ports_pruefen.py ntd 80,443; echo Rückgabewert \$?"
run "python3 ports_pruefen.py ntd 22,80,443; echo Rückgabewert \$?"
step "5. VPN zwischen zwei Standorten mit OpenVPN (TLS mit eigener Zertifizierungsstelle, Tunnelnetz 10.99.0.0/24)"
ns_up ntsa ntsb; link ntsa wa ntsb wb
ip -n ntsa addr add 198.51.100.1/24 dev wa; ip -n ntsb addr add 198.51.100.2/24 dev wb
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key -out ca.crt -subj /CN=Lab-CA -days 30 2>/dev/null
for n in a b; do
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout $n.key -out $n.csr -subj /CN=standort-$n 2>/dev/null
  printf 'keyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=%s\n' $([ $n = a ] && echo serverAuth || echo clientAuth) > $n.ext
  openssl x509 -req -in $n.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out $n.crt -days 30 -extfile $n.ext 2>/dev/null
done
chmod 600 *.key
ip netns exec ntsa openvpn --cd $W --mode server --server 10.99.0.0 255.255.255.0 --topology subnet --dev tun --proto udp --local 198.51.100.1 --port 1194 --tls-server --dh none --ca ca.crt --cert a.crt --key a.key --remote-cert-tls client --keepalive 2 8 --verb 3 --log ova.log --writepid oa.pid --daemon
for i in $(seq 10); do grep -q 'Initialization Sequence Completed' ova.log && break; sleep 1; done
ip netns exec ntsb openvpn --cd $W --client --dev tun --proto udp --remote 198.51.100.1 1194 --nobind --ca ca.crt --cert b.crt --key b.key --remote-cert-tls server --verb 3 --log ovb.log --writepid ob.pid --daemon
for i in $(seq 20); do grep -q 'Initialization Sequence Completed' ovb.log && break; sleep 1; done
(IN ntsa tcpdump -i wa -nn -c 6 -l > vpn.txt 2>&1 &); sleep 1
run "IN ntsa ping -c2 -W2 10.99.0.2 | grep -E 'transmitted'"
sleep 1
run "grep -oE 'UDP, length [0-9]+' vpn.txt | sort | uniq -c | head -3 | sed -E 's/^ +//'"
run "grep -c ICMP vpn.txt | sed 's/^/ICMP-Pakete im Mitschnitt der Unterlage (Klartext): /'"
run "grep -E 'Peer Connection Initiated|Initialization Sequence Completed|MULTI: Learn' ova.log | sed -E 's/^[0-9-]+ [0-9:]+ //; s/\\[AF_INET\\][0-9.:]+, sid=.*//' "
echo "Im Mitschnitt auf der Unterlage erscheinen nur UDP-Pakete auf Port 1194, kein ICMP: der Inhalt ist verschlüsselt. Die Zertifikate wurden für die Übung erzeugt; private Schlüssel (*.key, Rechte 600) werden nicht ausgegeben."
echo "--- Client mit Zertifikat einer fremden CA: Verbindung wird abgelehnt"
kill $(cat ob.pid) 2>/dev/null; sleep 1
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout x.key -out x.crt -subj /CN=Fremd -days 30 2>/dev/null
ip netns exec ntsb openvpn --cd $W --client --dev tun --proto udp --remote 198.51.100.1 1194 --nobind --ca ca.crt --cert x.crt --key x.key --remote-cert-tls server --verb 3 --log ovx.log --writepid ox.pid --daemon
sleep 8
run "grep -ciE 'Initialization Sequence Completed' ovx.log | sed 's/^/Erfolgreiche Verbindungen mit dem fremden Zertifikat: /'"
run "grep -iE 'certificate|verify' ova.log | grep -iE 'error|fail' | tail -1 | sed -E 's/^[0-9-]+ [0-9:]+ //; s/\\[AF_INET\\][0-9.:]+//' | cut -c1-140"
kill $(cat oa.pid ox.pid) 2>/dev/null
step "6. 802.1X (portbasierte Zugangskontrolle) als Zustandsmodell; ohne RADIUS-Server im Container, nicht ausgeführt"
python3 - <<'P'
# Modell des Ablaufs: Supplicant (Gerät) - Authenticator (Switch/AP) - Authentication Server (RADIUS)
ablauf = [
  ('Supplicant -> Authenticator', 'EAPOL-Start'),
  ('Authenticator -> Supplicant', 'EAP-Request/Identity'),
  ('Supplicant -> Authenticator', 'EAP-Response/Identity (Benutzer oder Gerätename)'),
  ('Authenticator -> Server', 'RADIUS Access-Request (EAP eingepackt)'),
  ('Server <-> Supplicant', 'EAP-Methode (z. B. PEAP, EAP-TLS) über den Authenticator'),
  ('Server -> Authenticator', 'RADIUS Access-Accept (optional VLAN-Zuweisung) oder Access-Reject'),
  ('Authenticator -> Supplicant', 'EAP-Success oder EAP-Failure'),
]
zustand = 'Port gesperrt (nur EAPOL erlaubt)'
for wer, was in ablauf:
    print('%-30s %s' % (wer, was))
    if 'Accept' in was: zustand = 'Port freigegeben im zugewiesenen VLAN'
print('Zustand des Ports am Ende (Erfolgsfall):', zustand)
print('Ohne erfolgreiche Anmeldung bleibt der Port gesperrt; Rückfall-VLANs (Gast, Quarantäne) sind eine Konfigurationsentscheidung.')
P
step "7. Prinzip der geringsten Rechte: Freigabeliste gegen tatsächlichen Verkehr prüfen"
python3 - <<'P'
freigaben = {('innen', 'dmz', 80), ('innen', 'dmz', 443), ('innen', 'dmz', 22), ('aussen', 'dmz', 443), ('aussen', 'dmz', 8080)}
beobachtet = {('innen', 'dmz', 80), ('innen', 'dmz', 443), ('aussen', 'dmz', 443)}
print('Freigaben ohne beobachteten Verkehr (Kandidaten zum Entfernen, vorher mit dem Betreiber klären):')
for f in sorted(freigaben - beobachtet): print('  %s -> %s Port %d' % f)
print('Verkehr ohne Freigabe (Hinweis auf Fehler oder Umgehung):', sorted(beobachtet - freigaben) or 'keiner')
P
echo "Die Daten dieses Beispiels sind erfunden (keine Messung)."
