#!/usr/bin/env bash
# Modul 7: VPN, Remote Access und Site-to-Site. OpenVPN-Server auf der Firewall (Zertifikate aus eigener CA), Remote Access mit Split- und Full-Tunnel, Standortkopplung mit iroute, Filter auf der Tunnelschnittstelle, TOTP als MFA-Modell (RFC-6238-Testwert), IKE-Vorschlagsabgleich als Modell (kein IPsec ausgeführt), Fehlersuche.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443; bgstart fwd w22 22 python3 lauscher.py 10.22.2.10 22; bgstart fwc c22 22 python3 lauscher.py 10.22.1.10 22
# Standort B: Gateway fwb mit LAN-Rechner fwl, erreicht die Firewall über das Netz 198.51.100.0/24
ns_up fwb fwl; link fwb b0 fwf f_b; link fwl l0 fwb b_l
ip -n fwf addr add 198.51.100.1/24 dev f_b; ip -n fwb addr add 198.51.100.2/24 dev b0; ip -n fwb addr add 10.22.7.1/24 dev b_l; ip -n fwl addr add 10.22.7.10/24 dev l0
ip -n fwl route add default via 10.22.7.1; ip netns exec fwb sysctl -qw net.ipv4.ip_forward=1; ip -n fwc route add 10.22.7.0/24 via 10.22.1.1; ip -n fwd route add 10.99.0.0/24 via 10.22.2.1
ip -n fwc route add 10.99.0.0/24 via 10.22.1.1
step "1. Eigene Zertifizierungsstelle und Zertifikate für Server, Nutzer anna und Standort B (EC P-256, Laufzeit 30 Tage)"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key -out ca.crt -subj /CN=Lab-CA -days 30 2>/dev/null
for n in server anna standort-b; do
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout $n.key -out $n.csr -subj /CN=$n 2>/dev/null
  printf 'keyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=%s\n' $([ $n = server ] && echo serverAuth || echo clientAuth) > $n.ext
  openssl x509 -req -in $n.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out $n.crt -days 30 -extfile $n.ext 2>/dev/null
done; chmod 600 *.key
run "for n in server anna standort-b; do openssl x509 -in \$n.crt -noout -subject -ext extendedKeyUsage | tr '\n' ' ' | sed -E 's/X509v3 Extended Key Usage: *//'; echo; done"
echo "Server- und Clientzertifikate haben getrennte Verwendungszwecke (serverAuth, clientAuth): ein Nutzerzertifikat kann sich nicht als Server ausgeben (--remote-cert-tls prüft das). Private Schlüssel (*.key) werden nicht ausgegeben."
step "2. Remote-Access-VPN mit Split Tunnel: nur das DMZ-Netz läuft durch den Tunnel"
mkdir -p ccd
printf 'ifconfig-push 10.99.0.10 255.255.255.0\npush "route 10.22.2.0 255.255.255.0"\n' > ccd/anna
printf 'ifconfig-push 10.99.0.20 255.255.255.0\niroute 10.22.7.0 255.255.255.0\npush "route 10.22.1.0 255.255.255.0"\n' > ccd/standort-b
IN fwf nft -f - <<'N'
table inet vpnfilter {
  chain input { type filter hook input priority 0; policy accept; }
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    iifname "tun0" ip saddr 10.99.0.10 oifname "f_d" tcp dport 443 accept comment "anna-zu-dmz-https"
    iifname "tun0" ip saddr 10.22.7.0/24 oifname "f_c" accept comment "standort-b-zu-lan-a"
    iifname "f_c" oifname "tun0" ip daddr 10.22.7.0/24 accept comment "lan-a-zu-standort-b"
    iifname "f_c" oifname "f_o" accept
  }
}
N
ip netns exec fwf openvpn --cd $W --mode server --server 10.99.0.0 255.255.255.0 --topology subnet --dev tun0 --proto udp --port 1194 --tls-server --dh none --ca ca.crt --cert server.crt --key server.key --remote-cert-tls client --client-config-dir ccd --route 10.22.7.0 255.255.255.0 --keepalive 2 8 --verb 3 --log ovs.log --writepid os.pid --daemon
for i in $(seq 10); do grep -q 'Initialization Sequence Completed' ovs.log && break; sleep 1; done
cat > ovclient.sh <<'P'
#!/usr/bin/env bash
# ovclient.sh NAMENSRAUM NAME SERVERADRESSE [weitere Optionen]
ns=$1; n=$2; srv=$3; shift 3
ip netns exec $ns openvpn --cd $W --client --dev tun1 --proto udp --remote $srv 1194 --nobind --ca ca.crt --cert $n.crt --key $n.key --remote-cert-tls server --verb 3 --log ov-$n.log --writepid ov-$n.pid --daemon "$@"
for i in $(seq 20); do grep -q 'Initialization Sequence Completed' ov-$n.log && exit 0; sleep 1; done; echo "Verbindung von $n kam nicht zustande"; exit 1
P
export W; bash ovclient.sh fwo anna 203.0.113.1
run "IN fwo ping -c1 -W2 10.99.0.1 | grep transmitted"
run "IN fwo ip route | grep -E 'tun1' | sed -E 's/ proto kernel scope link//; s/ src [0-9.]+//' | sort"
run "IN fwo python3 tcp.py 10.22.2.10 443"
run "IN fwo python3 tcp.py 10.22.2.10 22"
run "IN fwo ip route get 8.8.8.8 | head -1 | cut -c1-70"
echo "Der Client bekommt aus der Tunnelzuteilung 10.99.0.10 und nur die Route in das DMZ-Netz (Split Tunnel). Web-Zugriff erlaubt, SSH nicht (Filterregel auf der Tunnelschnittstelle). Für 8.8.8.8 gibt es keine Route (in diesem Labor ist die Außenwelt nur ein Netz); in einem echten Netz nähme dieser Verkehr den normalen Weg am Tunnel vorbei."
step "3. Full Tunnel: der Server schiebt die Standardroute in den Tunnel, aller Verkehr läuft über die Firewall"
kill $(cat ov-anna.pid) 2>/dev/null; sleep 1
printf 'ifconfig-push 10.99.0.10 255.255.255.0\npush "redirect-gateway def1"\n' > ccd/anna
bash ovclient.sh fwo anna 203.0.113.1
run "IN fwo ip route | grep -E '^(0.0.0.0/1|128.0.0.0/1|default)' | sed -E 's/ proto kernel scope link//; s/ src [0-9.]+//' | sort"
run "IN fwo ip route get 8.8.8.8 | head -1 | cut -c1-70"
echo "Full Tunnel: die Hälften 0.0.0.0/1 und 128.0.0.0/1 sind spezifischer als die alte Default Route und schicken alles in den Tunnel; die Route zum VPN-Server selbst bleibt am Tunnel vorbei. Vorteil: zentrale Kontrolle und Protokollierung; Nachteil: Last und Bandbreite an der Firewall."
kill $(cat ov-anna.pid) 2>/dev/null; sleep 1
step "4. Site-to-Site: Standort B und LAN A sehen sich über den Tunnel (Server: iroute für das Netz hinter B)"
bash ovclient.sh fwb standort-b 198.51.100.1
run "IN fwl ping -c2 -W2 10.22.1.10 | grep transmitted"
run "IN fwc ping -c1 -W2 10.22.7.10 | grep transmitted"
run "IN fwl python3 tcp.py 10.22.1.10 22"
run "IN fwl python3 tcp.py 10.22.2.10 22"
echo "Das LAN von Standort B (10.22.7.0/24) erreicht das LAN A (10.22.1.0/24) in beide Richtungen; die DMZ ist für Standort B nicht freigegeben. Der Tunnel ersetzt keine Filterregeln: jede Richtung ist eine eigene Regel (Vorlagen 'standort-b-zu-lan-a', 'lan-a-zu-standort-b')."
step "5. Der Mitschnitt auf der Unterlage zeigt nur verschlüsselten UDP-Verkehr"
(IN fwf tcpdump -i f_b -nn -c 8 -l > vpn.txt 2>&1 &); sleep 1
IN fwl ping -c3 -W2 10.22.1.10 >/dev/null; sleep 1
run "grep -c 'ICMP' vpn.txt | sed 's/^/ICMP-Pakete im Mitschnitt: /'"
run "grep -oE '198.51.100.[12]\.[0-9]+ > 198.51.100.[12]\.[0-9]+: UDP' vpn.txt | sed -E 's/\.[0-9]{5} /.N /' | sort | uniq -c | sed -E 's/^ +//' | head -2"
echo "Auf der Strecke zwischen den Standorten ist nur UDP (Port 1194) zu sehen; Adressen und Inhalte der Pakete im Tunnel sind verschlüsselt. Ein Mitschnitt ist deshalb nur an den Tunnelenden (tun-Schnittstellen) aussagekräftig."
step "6. MFA als Modell: einmaliges Passwort nach RFC 6238 (TOTP), geprüft mit dem Testwert der Norm"
python3 - <<'P'
import hmac, hashlib, struct, time
def totp(key, t, stellen=6, schritt=30, algo=hashlib.sha1):
    c = struct.pack('>Q', int(t // schritt)); h = hmac.new(key, c, algo).digest(); o = h[-1] & 15
    return str((struct.unpack('>I', h[o:o+4])[0] & 0x7fffffff) % 10 ** stellen).zfill(stellen)
k = b'12345678901234567890'
print('Testwert RFC 6238 (Zeit 59, 8 Stellen, SHA-1): %s (erwartet 94287082)' % totp(k, 59, 8))
geheimnis = b'lab-geheimnis-anna'; t = 1700000000
code = totp(geheimnis, t)
print('Code für Zeitpunkt T:        ', code)
print('Prüfung im selben Fenster:   ', 'ok' if totp(geheimnis, t + 5) == code else 'abgelehnt')
print('Prüfung 60 s später:         ', 'ok' if totp(geheimnis, t + 60) == code else 'abgelehnt (Code abgelaufen)')
print('MFA ergänzt das Zertifikat um einen zweiten Faktor; in der Praxis prüft ein RADIUS-/IdP-Dienst den Code. Hier läuft nur die Rechnung, kein Server.')
P
step "7. IPsec/IKE als Modell (strongSwan ist nicht installiert, nichts ausgeführt): Vorschlagsabgleich der beiden Seiten"
python3 - <<'P'
def verhandle(a, b):
    for phase in ('ike', 'esp'):
        gem = [p for p in a[phase] if p in b[phase]]
        if not gem: return 'Phase %s: kein gemeinsamer Vorschlag (NO_PROPOSAL_CHOSEN) -> Tunnel kommt nicht zustande' % ('1 (IKE)' if phase == 'ike' else '2 (ESP)')
    return 'Phase 1: %s; Phase 2: %s -> Tunnel steht' % (gem_ike, gem_esp)
A = {'ike': ['aes256-sha256-modp2048', 'aes128-sha1-modp1024'], 'esp': ['aes256-sha256']}
B1 = {'ike': ['aes256-sha256-modp2048'], 'esp': ['aes256-sha256']}
B2 = {'ike': ['aes256-sha256-modp2048'], 'esp': ['aes128-sha1']}
for n, B in (('B1 (passt)', B1), ('B2 (ESP weicht ab)', B2)):
    gem_ike = [p for p in A['ike'] if p in B['ike']]; gem_esp = [p for p in A['esp'] if p in B['esp']]
    print('Gegenstelle %-20s %s' % (n, verhandle(A, B)))
print('Die Bezeichnungen der Algorithmen sind Beispiele; Phase 1 baut den geschützten Kanal (IKE SA) auf, Phase 2 die Datentunnel (Child SA/ESP). Welche Verfahren aktuell empfohlen sind, ist nicht geprüft.')
P
step "8. VPN-Fehlersuche: UDP-Port 1194 wird gesperrt, der Client meldet den Fehler im Protokoll"
IN fwf nft add rule inet vpnfilter input udp dport 1194 drop
kill $(cat ov-standort-b.pid) 2>/dev/null; sleep 2
echo '$ bash ovclient.sh fwb standort-b 198.51.100.1 --tls-timeout 2 --connect-retry-max 1 --connect-timeout 2'
bash ovclient.sh fwb standort-b 198.51.100.1 --tls-timeout 2 --connect-retry-max 1 --connect-timeout 2 2>&1 | head -1
run "grep -E 'TLS Error|timed out|unsuccessful' ov-standort-b.log | sed -E 's/^[0-9-]+ [0-9:]+ //; s/\\[AF_INET\\][0-9.:]+//' | sort -u | head -3 | cut -c1-110"
echo "Typische Reihenfolge der Fehlersuche: Ist der Port erreichbar (Firewall, NAT)? Passt die Uhrzeit (Zertifikate sind zeitlich gültig)? Vertrauen beide Seiten derselben CA? Passen Verwendungszweck und Namen? Das Protokoll (--verb 3) nennt meist den Grund."
