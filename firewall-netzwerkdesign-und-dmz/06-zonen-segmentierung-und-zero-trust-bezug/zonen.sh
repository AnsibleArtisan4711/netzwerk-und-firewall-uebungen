#!/usr/bin/env bash
# Modul 6: Zonen, Segmentierung und Zero-Trust-Bezug. Fünf Zonen mit Flussmatrix, Prüfung der Zonenmatrix gegen die Wirklichkeit, Ost-West-Verkehr innerhalb einer Zone (Mikrosegmentierung per Bridge-Filter), Zero-Trust-Entscheidung als Modell, Segmentierungsfehler.
. "$(dirname "$0")/../lab.sh"
lab_up; tools
ns_up fwr fwu fws fwm fwg
link fwu u0 fwr r_u; link fws s0 fwr r_s; link fwm m0 fwr r_m; link fwg g0 fwr r_g
for p in "fwu 10.22.10 u0 r_u" "fws 10.22.20 s0 r_s" "fwm 10.22.40 m0 r_m" "fwg 10.22.50 g0 r_g"; do set -- $p; ip -n $1 addr add $2.10/24 dev $3; ip -n fwr addr add $2.1/24 dev $4; ip -n $1 route add default via $2.1; done
ip netns exec fwr sysctl -qw net.ipv4.ip_forward=1
for n in "fws 10.22.20.10 443" "fws 10.22.20.10 445" "fwm 10.22.40.10 22" "fwu 10.22.10.10 3389" "fwg 10.22.50.10 80"; do set -- $n; bgstart $1 l$1$3 $3 python3 lauscher.py $2 $3; done
step "1. Zonenmodell als Tabelle: wer darf wohin (die Matrix ist die Vorgabe, nicht die Konfiguration)"
cat > matrix.csv <<'C'
von,nach,dienst,erlaubt
User,Server,tcp/443,ja
User,Server,tcp/445,ja
Management,Server,tcp/443,ja
Management,User,tcp/3389,ja
Gast,Server,tcp/443,nein
Gast,User,tcp/3389,nein
User,Management,tcp/22,nein
Server,Management,tcp/22,nein
Gast,Gast,tcp/80,ja
C
run "column -s, -t matrix.csv"
echo "Jede Zeile ist eine Aussage über Zonen. Alles, was nicht 'ja' ist, bleibt gesperrt (Standardverbot). Die Zonen: User (10.22.10.0/24), Server (.20), Management (.40), Gast (.50)."
step "2. Zonenfirewall aus der Matrix erzeugen (Modell wird Konfiguration) und gegen die Wirklichkeit prüfen"
cat > erzeuge.py <<'P'
import csv, sys
z = {'User': 'u', 'Server': 's', 'Management': 'm', 'Gast': 'g'}
out = ['table inet zonen {', '  chain weiter {', '    type filter hook forward priority 0; policy drop;', '    ct state established,related accept']
for r in csv.DictReader(open('matrix.csv')):
    if r['erlaubt'] != 'ja' or r['von'] == r['nach']: continue
    p, port = r['dienst'].split('/')
    out.append('    iifname "r_%s" oifname "r_%s" %s dport %s accept comment "%s-zu-%s-%s"' % (z[r['von']], z[r['nach']], p, port, r['von'].lower(), r['nach'].lower(), port))
out += ['    counter drop comment "Standardverbot"', '  }', '}']
print('\n'.join(out))
P
python3 erzeuge.py > zonen.nft; IN fwr nft -f zonen.nft
run "grep -c accept zonen.nft | sed 's/^/Freigaben aus der Matrix: /'"
cat > pruefen.sh <<'P'
#!/usr/bin/env bash
# liest matrix.csv und prüft jede Zeile gegen die Wirklichkeit
. "$(dirname "$0")/lab.sh" >/dev/null 2>&1 || true
declare -A NS=([User]=fwu [Server]=fws [Management]=fwm [Gast]=fwg) AD=([User]=10.22.10.10 [Server]=10.22.20.10 [Management]=10.22.40.10 [Gast]=10.22.50.10)
tail -n +2 matrix.csv | while IFS=, read von nach dienst erlaubt; do
  [ "$von" = "$nach" ] && continue
  port=${dienst#tcp/}; soll=zu; [ "$erlaubt" = ja ] && soll=offen
  ist=$(ip netns exec ${NS[$von]} python3 tcp.py ${AD[$nach]} $port | cut -d: -f1 | cut -d' ' -f1); [ "$ist" != offen ] && ist=zu
  [ "$ist" = "$soll" ] && echo "ok   $von -> $nach $dienst soll $soll ist $ist" || echo "ABW  $von -> $nach $dienst soll $soll ist $ist"
done
P
run "bash pruefen.sh"
echo "Die Prüfung liest dieselbe Tabelle wie der Generator: Vorgabe, Konfiguration und Test stammen aus einer Quelle. Zeilen mit Quelle gleich Ziel (Gast zu Gast) betreffen die Zone selbst, nicht die Firewall."
step "3. Ein Fehler: jemand ergänzt eine zu breite Regel 'Gast nach Server alle Dienste'"
IN fwr nft insert rule inet zonen weiter iifname '"r_g"' oifname '"r_s"' accept
run "bash pruefen.sh | grep -E 'ABW|Gast'"
IN fwr nft -a list chain inet zonen weiter | grep -E 'iifname "r_g" oifname "r_s" accept ' | sed -E 's/.*# handle //' | while read h; do IN fwr nft delete rule inet zonen weiter handle $h; done
run "bash pruefen.sh | grep -c ABW | sed 's/^/Abweichungen nach dem Entfernen der Regel: /'"
echo "Regeln, die nicht in der Matrix stehen, sind die typische Ursache für schleichend wachsende Rechte. Der Test findet sie, sobald er regelmäßig läuft (Modul 13)."
step "4. Ost-West innerhalb einer Zone: zwei Clients im selben Netz sehen sich ohne Filter"
ns_up fwu2 fwsu; ip -n fwr link del r_u
link fwu u0 fwsu s_u; link fwu2 u2 fwsu s_u2; link fwr r_u fwsu s_r
ip -n fwsu link add bsu type bridge; for p in s_u s_u2 s_r; do ip -n fwsu link set $p master bsu; done; ip -n fwsu link set bsu up
ip -n fwu addr add 10.22.10.10/24 dev u0; ip -n fwu route add default via 10.22.10.1; ip -n fwr addr add 10.22.10.1/24 dev r_u
ip -n fwu2 addr add 10.22.10.11/24 dev u2; ip -n fwu2 route add default via 10.22.10.1
bgstart fwu2 u2rdp 3389 python3 lauscher.py 10.22.10.11 3389
run "IN fwu python3 tcp.py 10.22.10.11 3389"
echo "Beide Rechner liegen im selben Netz: der Verkehr läuft nur über den Switch (eine Bridge in einem eigenen Namensraum), die Zonenfirewall sieht ihn nie. Ein infizierter Rechner kann alle Nachbarn derselben Zone erreichen."
step "5. Mikrosegmentierung: Filter auf der Bridge verbietet Verkehr zwischen Teilnehmern derselben Zone (Client-Isolation, Filter im Switch)"
IN fwsu nft -f - <<'N'
table bridge iso {
  chain weiter {
    type filter hook forward priority 0; policy accept;
    iifname "s_u" oifname "s_u2" drop comment "u-nach-u2"
    iifname "s_u2" oifname "s_u" drop comment "u2-nach-u"
  }
}
N
run "IN fwu python3 tcp.py 10.22.10.11 3389"
run "IN fwu python3 tcp.py 10.22.20.10 443"
echo "Der Verkehr in die Server-Zone läuft weiter (er verlässt die Zone über die Firewall); der Nachbar in derselben Zone ist gesperrt. In Rechenzentren übernimmt das die virtuelle Switch-Ebene oder die Host-Firewall; die Idee ist dieselbe."
step "6. Zero-Trust-Entscheidung als Modell: nicht die Zone entscheidet, sondern Identität, Gerätezustand und Ziel (erfundene Regeln)"
python3 - <<'P'
anfragen = [
  dict(wer='anna', gerät='verwaltet', patch=True, ziel='erp', mfa=True),
  dict(wer='anna', gerät='verwaltet', patch=True, ziel='erp', mfa=False),
  dict(wer='anna', gerät='privat', patch=True, ziel='erp', mfa=True),
  dict(wer='ben', gerät='verwaltet', patch=False, ziel='wiki', mfa=True),
  dict(wer='ben', gerät='verwaltet', patch=True, ziel='erp', mfa=False),
  dict(wer='ben', gerät='verwaltet', patch=True, ziel='wiki', mfa=False),
]
rechte = {'anna': {'erp', 'wiki'}, 'ben': {'wiki'}}
def entscheide(a):
    if a['ziel'] not in rechte.get(a['wer'], set()): return 'verweigert (kein Recht auf %s)' % a['ziel']
    if a['gerät'] != 'verwaltet': return 'verweigert (Gerät nicht verwaltet)'
    if not a['patch']: return 'verweigert (Gerät nicht aktuell)'
    if a['ziel'] == 'erp' and not a['mfa']: return 'verweigert (MFA fehlt)'
    return 'erlaubt'
for a in anfragen: print('%-5s %-10s patch=%-5s mfa=%-5s -> %-5s : %s' % (a['wer'], a['gerät'], a['patch'], a['mfa'], a['ziel'], entscheide(a)))
print('Zero Trust heißt: jede Anfrage wird einzeln anhand von Identität, Gerät und Ziel entschieden; die Netzlage allein begründet kein Vertrauen. Das Modell zeigt nur die Logik; es läuft kein Zero-Trust-Produkt.')
P
step "7. Segmentierungs-Fehlersuche: welche Zone ist falsch verdrahtet? Adresse gegen Zone vergleichen"
python3 - <<'P'
import ipaddress as ip
soll = {'u0': '10.22.10.0/24', 's0': '10.22.20.0/24', 'm0': '10.22.40.0/24', 'g0': '10.22.50.0/24'}
ist = {'u0': '10.22.10.10', 's0': '10.22.20.10', 'm0': '10.22.50.20', 'g0': '10.22.50.10'}
for k, a in ist.items():
    print('%-3s %-13s %s' % (k, a, 'ok' if ip.ip_address(a) in ip.ip_network(soll[k]) else 'FALSCH: Adresse gehört nicht in %s' % soll[k]))
P
echo "Ein Rechner mit der Adresse einer anderen Zone fällt unter deren Regeln (hier Management-Anschluss mit Gast-Adresse). Bei Segmentierungsfehlern zuerst Anschluss, Adresse und Gateway vergleichen, dann die Regeln."
