#!/usr/bin/env bash
# Modul 10: Cloud, Container und hybride Firewall-Modelle. Security Groups als nft-Sets (zustandsorientiert, Standard: nur Eingang), Netzwerkrichtlinie nach dem Vorbild von Kubernetes (Pod-Labels), Vergleich NSG/Security Group, Hybridanbindung als Pfadprüfung. Keine Cloud und kein Kubernetes ausgeführt.
. "$(dirname "$0")/../lab.sh"
lab_up; tools
ns_up fwv fwa fwb fwn fwx
# Ein virtuelles Netz (Bridge im Namensraum fwv) mit drei Instanzen web (fwa), app (fwb), db (fwn) und einem Client außerhalb (fwx)
for p in "fwa 10.22.60.11 web" "fwb 10.22.60.12 app" "fwn 10.22.60.13 db" "fwx 10.22.60.99 ext"; do set -- $p; link $1 e0 fwv v_$3; ip -n $1 addr add $2/24 dev e0; done
ip -n fwv link add br0 type bridge; for p in v_web v_app v_db v_ext; do ip -n fwv link set $p master br0; done; ip -n fwv link set br0 up
bgstart fwa web 443 python3 lauscher.py 10.22.60.11 443; bgstart fwb app 8080 python3 lauscher.py 10.22.60.12 8080; bgstart fwn db 5432 python3 lauscher.py 10.22.60.13 5432
bgstart fwa websh 22 python3 lauscher.py 10.22.60.11 22
step "1. Security Group als Regelwerk je Instanz: nur Eingang geregelt, Antworten automatisch erlaubt, alles andere verboten"
cat > sg.py <<'P'
# erzeugt aus einer Beschreibung der Security Groups die nft-Regeln je Instanz (Gruppe als Menge von Adressen)
import sys
gruppen = {'sg-web': ['10.22.60.11'], 'sg-app': ['10.22.60.12'], 'sg-db': ['10.22.60.13'], 'sg-ext': ['10.22.60.99']}
regeln = {  # Zielgruppe: [(Quellgruppe oder CIDR, Protokoll, Port)]
  'sg-web': [('0.0.0.0/0', 'tcp', 443)],
  'sg-app': [('sg-web', 'tcp', 8080)],
  'sg-db':  [('sg-app', 'tcp', 5432)],
}
ziel = sys.argv[1]
print('table inet sg {\n  chain input {\n    type filter hook input priority 0; policy drop;\n    iifname "lo" accept\n    ct state established,related accept')
for quelle, proto, port in regeln.get(ziel, []):
    q = '{ %s }' % ', '.join(gruppen[quelle]) if quelle in gruppen else quelle
    print('    ip saddr %s %s dport %d accept comment "%s-%d"' % (q, proto, port, quelle, port))
print('  }\n}')
P
for p in "fwa sg-web" "fwb sg-app" "fwn sg-db"; do set -- $p; python3 sg.py $2 > $2.nft; ip netns exec $1 nft -f $2.nft; done
run "cat sg-db.nft | sed -n '5,9p'"
echo "Die Regeln stehen am Ziel (je Instanz) und nennen die Quelle als Gruppe. Wer neu in 'sg-app' aufgenommen wird, ist ohne Regeländerung berechtigt. Das ist das Muster von Security Groups; Namen, Standardregeln und Grenzen unterscheiden sich je Anbieter (Fachwissen, nicht gegen eine Plattform geprüft)."
pruefe fwx 10.22.60.11 443 offen "extern -> web 443"
pruefe fwx 10.22.60.11 22 zu "extern -> web 22"
pruefe fwx 10.22.60.13 5432 zu "extern -> db 5432"
pruefe fwa 10.22.60.12 8080 offen "web -> app 8080"
pruefe fwa 10.22.60.13 5432 zu "web -> db 5432"
pruefe fwb 10.22.60.13 5432 offen "app -> db 5432"
pruefe_summe
step "2. Ausgang ist standardmäßig offen: eine übernommene Instanz kann nach außen verbinden"
bgstart fwx lx 9999 python3 lauscher.py 10.22.60.99 9999
pruefe fwn 10.22.60.99 9999 offen "db -> extern 9999 (Ausgang offen)"
pruefe_summe
echo "Security Groups regeln meist nur den Eingang; der Ausgang ist offen, bis man ihn einschränkt (Datenabfluss, Kommandokanal). Ob das bei einem bestimmten Anbieter so ist, ist hier nicht geprüft."
step "3. Ausgang einschränken: die Datenbank darf nur noch Antworten senden"
ip netns exec fwn nft -f - <<'N'
table inet sgout {
  chain output {
    type filter hook output priority 0; policy drop;
    oifname "lo" accept
    ct state established,related accept
  }
}
N
pruefe fwn 10.22.60.99 9999 zu "db -> extern 9999 (Ausgang gesperrt)"
pruefe fwx 10.22.60.13 5432 zu "extern -> db 5432"
pruefe fwb 10.22.60.13 5432 offen "app -> db 5432 (Antworten gehen weiter)"
pruefe_summe
step "4. Netzwerkrichtlinie nach dem Vorbild von Kubernetes: Auswahl der Pods über Labels, nicht über Adressen (Modell)"
python3 - <<'P'
pods = {'web-1': {'app': 'web'}, 'web-2': {'app': 'web'}, 'api-1': {'app': 'api'}, 'db-1': {'app': 'db'}, 'test-1': {'app': 'test'}}
richtlinien = [{'ziel': {'app': 'api'}, 'von': {'app': 'web'}, 'port': 8080}, {'ziel': {'app': 'db'}, 'von': {'app': 'api'}, 'port': 5432}]
def passt(p, sel): return all(pods[p].get(k) == v for k, v in sel.items())
def erlaubt(src, dst, port):
    gesch = [r for r in richtlinien if passt(dst, r['ziel'])]
    if not gesch: return True   # kein Schutz für dieses Ziel: alles erlaubt (Standard ohne Richtlinie)
    return any(passt(src, r['von']) and port == r['port'] for r in gesch)
for s, d, p in [('web-1', 'api-1', 8080), ('web-2', 'api-1', 8080), ('test-1', 'api-1', 8080), ('web-1', 'db-1', 5432), ('api-1', 'db-1', 5432), ('test-1', 'web-1', 22)]:
    print('%-6s -> %-5s %-5d %s' % (s, d, p, 'erlaubt' if erlaubt(s, d, p) else 'verweigert'))
print('Beachte die letzte Zeile: für web-1 gibt es keine Richtlinie, also ist alles erlaubt. In Kubernetes gilt: ohne passende Richtlinie ist ein Pod nicht isoliert; eine Standard-Verweigerung muss ausdrücklich angelegt werden (Fachwissen; hier nur als Modell, kein Kubernetes ausgeführt).')
P
step "5. Azure-Firewall, NSG und AWS Security Group im Vergleich (Übersicht, Fachwissen, nicht geprüft)"
cat <<'T'
Ebene               Beispiel (Azure)             Beispiel (AWS)              Merkmal
Instanz/Subnetz     Network Security Group      Security Group, NACL        Filter nach Adresse/Port, nahe am Ziel
Zentral/Netz        Azure Firewall              Network Firewall            Regeln für viele Netze, Anwendung/FQDN, Protokolle
Anwendung           Web Application Firewall    WAF                         HTTP-Ebene, Muster
Hinweis: Produktnamen, Funktionsumfang und Preise ändern sich; die Tabelle ist Fachwissen und wurde nicht gegen Herstellerseiten geprüft.
T
step "6. Hybridanbindung: die Pfadprüfung zwischen lokalem Netz und virtuellem Netz (Modell mit erfundenen Netzen)"
python3 - <<'P'
import ipaddress as ip
lokal = ip.ip_network('10.22.0.0/16'); cloud = [ip.ip_network('10.22.60.0/24'), ip.ip_network('10.23.0.0/16')]
for c in cloud: print('%-14s %s' % (c, 'ÜBERSCHNEIDET sich mit dem lokalen Netz %s: Routing nicht möglich' % lokal if c.overlaps(lokal) else 'überschneidungsfrei zu %s' % lokal))
print('Vor der Kopplung (VPN oder Standleitung) müssen die Adressräume überschneidungsfrei sein; sonst hilft nur NAT oder Neuplanung. Welche Bandbreiten und Kosten die Anbindung hat, ist anbieterabhängig und hier nicht geprüft.')
P
step "7. Cloud-Fehlersuche: welche Schicht lässt das Paket nicht durch? (Reihenfolge der Prüfung)"
echo "1 Route im virtuellen Netz  2 Filter am Subnetz (NSG/NACL)  3 Filter an der Instanz (Security Group)  4 Host-Firewall in der Instanz  5 Dienst lauscht?"
run "IN fwa ss -ltn | grep -E ':443|:22' | awk '{print \$1, \$4}'"
IN fwa nft delete table inet sg
pruefe fwx 10.22.60.11 443 offen "extern -> web 443 (Instanzfilter entfernt)"
pruefe_summe
echo "Wenn der Dienst lauscht (ss) und der Filter der Instanz stimmt, liegt der Fehler weiter außen (Subnetzfilter, Route). Jede Schicht wird einzeln geprüft, nie alle auf einmal verändert."
