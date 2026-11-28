#!/usr/bin/env bash
# Modul 3: Regelwerke, Policies und Rule Design. Regeln mit Objektgruppen (nft-Sets), Reihenfolge und verdeckte Regeln, Prüfung eines Regelwerks als YAML (Namen, Any, Verdeckung), Least Privilege per Zähler, Fehlersuche mit nft trace.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80; bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443; bgstart fwd w22 22 python3 lauscher.py 10.22.2.10 22
treffer() { IN fwf nft -j list chain inet regelwerk weiter | python3 -c "
import json,sys
for r in json.load(sys.stdin)['nftables']:
    r = r.get('rule')
    if not r: continue
    c = [x['counter']['packets'] for x in r['expr'] if 'counter' in x]
    if c: print('%-24s Treffer: %s' % (r.get('comment','?'), c[0]))"; }
step "1. Regelwerk mit Objektgruppen: Quelle, Ziel und Dienst als benannte Mengen, Standardverbot am Ende"
IN fwf nft -f - <<'N'
table inet regelwerk {
  set net_user  { type ipv4_addr; flags interval; elements = { 10.22.1.0/24 } }
  set srv_dmz   { type ipv4_addr; elements = { 10.22.2.10 } }
  set svc_web   { type inet_service; elements = { 80, 443 } }
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept comment "R000 Antworten"
    ct state invalid drop comment "R001 ungueltig"
    ip saddr @net_user ip daddr @srv_dmz tcp dport @svc_web accept comment "R010 user-zu-dmz-web"
    ip saddr 10.22.1.99 ip daddr @srv_dmz tcp dport 22 accept comment "R020 admin-zu-dmz-ssh"
    counter drop comment "R999 Standardverbot"
  }
}
N
run "IN fwf nft list chain inet regelwerk weiter | sed -E 's/^\s+//' | grep comment | sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/'"
run "IN fwc python3 tcp.py 10.22.2.10 443"
run "IN fwc python3 tcp.py 10.22.2.10 22"
echo "Eine Regel besteht aus Quelle, Ziel, Dienst und Aktion. Mengen ersetzen lange Einzelregeln: wird ein zweiter Webserver eingetragen, ändert sich nur das Set. Der Name (R010 user-zu-dmz-web) sagt, wer was darf."
step "2. Reihenfolge: eine zu breite Regel oberhalb verdeckt (shadowed) die spezifische Regel darunter"
IN fwf nft flush chain inet regelwerk weiter
IN fwf nft -f - <<'N'
add rule inet regelwerk weiter ct state established,related accept
add rule inet regelwerk weiter ip saddr 10.22.1.0/24 ip daddr 10.22.2.10 tcp dport 22 counter drop comment "R030 alle-user-kein-ssh"
add rule inet regelwerk weiter ip saddr 10.22.1.99 ip daddr 10.22.2.10 tcp dport 22 counter accept comment "R020 admin-ssh"
N
run "IN fwc python3 tcp.py 10.22.2.10 22"
echo "$ treffer   (Zähler je Regel)"; treffer
echo "Die Regel R020 hat 0 Treffer: der Admin 10.22.1.99 liegt auch in 10.22.1.0/24 und wird schon von R030 verworfen. Die engere Regel muss oberhalb der breiteren stehen."
step "3. Regelwerk als Datei prüfen: Namen, Any-Regeln, Verdeckung, Reihenfolge (regeln_pruefen.py)"
cat > regeln.yml <<'Y'
- {id: R010, name: user-zu-dmz-web, quelle: 10.22.1.0/24, ziel: 10.22.2.10/32, dienst: tcp/443, aktion: accept}
- {id: R020, name: admin-zu-dmz-ssh, quelle: 10.22.1.99/32, ziel: 10.22.2.10/32, dienst: tcp/22, aktion: accept}
- {id: R030, name: gast-nach-aussen, quelle: 10.22.50.0/24, ziel: any, dienst: tcp/443, aktion: accept}
- {id: R040, name: '', quelle: any, ziel: 10.22.2.10/32, dienst: any, aktion: accept}
- {id: R050, name: user-zu-dmz-web-2, quelle: 10.22.1.50/32, ziel: 10.22.2.10/32, dienst: tcp/443, aktion: accept}
Y
cat > regeln_pruefen.py <<'P'
import sys, yaml, ipaddress as ip
def net(x): return ip.ip_network('0.0.0.0/0' if x == 'any' else x)
def teil(a, b): return a.subnet_of(b)          # a liegt in b
def dienst_in(a, b): return b == 'any' or a == b
regeln = yaml.safe_load(open(sys.argv[1])); befund = 0
for i, r in enumerate(regeln):
    if not r['name']: print('%s: kein Name (Regelname Pflicht)' % r['id']); befund += 1
    if r['quelle'] == 'any' and r['ziel'] == 'any': print('%s: Quelle und Ziel any' % r['id']); befund += 1
    elif r['dienst'] == 'any' and r['aktion'] == 'accept': print('%s: erlaubt alle Dienste (any) von %s nach %s' % (r['id'], r['quelle'], r['ziel'])); befund += 1
    for v in regeln[:i]:
        if v['aktion'] == r['aktion'] and teil(net(r['quelle']), net(v['quelle'])) and teil(net(r['ziel']), net(v['ziel'])) and dienst_in(r['dienst'], v['dienst']):
            print('%s: verdeckt durch %s (gleiche Aktion, Regel ist überflüssig)' % (r['id'], v['id'])); befund += 1
print('Befunde:', befund); sys.exit(1 if befund else 0)
P
run "python3 regeln_pruefen.py regeln.yml; echo Rückgabewert \$?"
echo "Die Prüfung findet die unbenannte Regel R040 (Any-Quelle, alle Dienste) und die überflüssige Regel R050 (R010 deckt sie schon ab). Sie ersetzt keine Prüfung durch Menschen, weil sie nur Adressen, Dienste und Reihenfolge kennt, nicht den Geschäftszweck."
step "4. Least Privilege und Regelbereinigung: Zähler zeigen, welche Regeln nie treffen"
IN fwf nft flush chain inet regelwerk weiter
IN fwf nft -f - <<'N'
add rule inet regelwerk weiter ct state established,related accept
add rule inet regelwerk weiter ip saddr 10.22.1.0/24 ip daddr 10.22.2.10 tcp dport { 80, 443 } counter accept comment "R010 user-web"
add rule inet regelwerk weiter ip saddr 10.22.1.99 ip daddr 10.22.2.10 tcp dport 22 counter accept comment "R020 admin-ssh"
add rule inet regelwerk weiter ip saddr 10.22.1.0/24 ip daddr 10.22.2.10 tcp dport 8080 counter accept comment "R025 alter-test-port"
add rule inet regelwerk weiter counter drop comment "R999 Standardverbot"
N
IN fwc python3 tcp.py 10.22.2.10 443 >/dev/null; IN fwc python3 tcp.py 10.22.2.10 80 >/dev/null; IN fwc python3 tcp.py 10.22.2.10 22 > /dev/null
echo "$ treffer   (Zähler je Regel)"; treffer
echo "R020 hat keine Treffer (der Test kam von 10.22.1.10, nicht von .99, und landete im Standardverbot R999), R025 ebenfalls: Kandidaten für die Rezertifizierung. Vor dem Löschen immer den Fachbereich fragen; ein Zähler über einen langen Zeitraum zeigt, ob die Regel überhaupt gebraucht wird."
step "5. Fehlersuche: nft trace zeigt, welche Regel ein Paket trifft"
IN fwf nft -f - <<'N'
table inet tr {
  chain vor {
    type filter hook forward priority -1; policy accept;
    ip daddr 10.22.2.10 tcp dport 22 meta nftrace set 1
  }
}
N
(IN fwf timeout 4 nft monitor trace > trace.txt 2>&1 &); sleep 1
IN fwc python3 tcp.py 10.22.2.10 22 > /dev/null; sleep 1
run "grep 'inet regelwerk weiter rule' trace.txt | sed -E 's/trace id [0-9a-f]+ //; s/.*(rule .*)/\1/' | head -4"
echo "Die Spur zeigt die Regel, die gegriffen hat, samt Urteil (hier der Standard-Drop R999, weil Port 22 nur für den Admin freigegeben ist). So findet man die Regel, die ein Paket versehentlich verwirft oder durchlässt."
step "6. Paketfilter, zustandsorientiert und NGFW im Vergleich (Übersicht, Fachwissen)"
cat <<'T'
Paketfilter          prüft jedes Paket einzeln nach Adresse, Port, Protokoll; kein Gedächtnis (Modul 1, Schritt 2)
Zustandsorientiert   merkt sich Verbindungen (conntrack), lässt nur Antworten zu (Modul 1, Schritt 3)
NGFW                 erkennt zusätzlich Anwendungen, Benutzer, Inhalte; siehe Modul 8
Hinweis: Funktionsumfang und Namen unterscheiden sich je Hersteller; die Tabelle ist Fachwissen, nicht gegen eine Herstellerdokumentation geprüft.
T
