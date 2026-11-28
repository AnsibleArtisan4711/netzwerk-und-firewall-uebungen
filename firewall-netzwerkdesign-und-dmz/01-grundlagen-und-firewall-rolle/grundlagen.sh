#!/usr/bin/env bash
# Modul 1: Grundlagen und Firewall-Rolle. Stateless gegen stateful (nmap -sA), Standardverbot, Drop gegen Reject, Defense in Depth mit zweiter Ebene am Host, Verkehrsrichtungen und Risikorechnung (Modell).
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80; bgstart fwd w22 22 python3 lauscher.py 10.22.2.10 22
bgstart fwc c80 80 python3 lauscher.py 10.22.1.10 80
step "1. Ohne Firewall ist alles offen: die Firewall-Maschine leitet nur weiter"
run "IN fwo python3 tcp.py 10.22.2.10 22"
run "IN fwo python3 tcp.py 10.22.1.10 80"
echo "Der Router fwf kennt keine Regeln: jeder erreicht jeden Dienst, auch das interne Netz von außen."
step "2. Zustandslos (stateless): Antworten brauchen eine eigene Regel, die zugleich Fremdes durchlässt"
IN fwf nft -f - <<'N'
table inet sl {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    iifname "f_c" tcp dport 80 accept
    tcp sport 80 accept
  }
}
N
run "IN fwc python3 tcp.py 10.22.2.10 80"
echo "--- ACK-Scan von außen (nmap -sA, Quellport 80) gegen den Client:"
run "IN fwo nmap -sA -g 80 -p 5555 -Pn -n 10.22.1.10 | grep -E '^5555|Host is'"
echo "Zustandslose Regel: Pakete mit Quellport 80 gelten als Antwort, auch wenn sie nie angefragt wurden (Zustand 'unfiltered': die Regel lässt das Paket durch, der Client antwortet mit RST)."
step "3. Zustandsorientiert (stateful): nur Antworten auf erlaubte Verbindungen"
IN fwf nft delete table inet sl
IN fwf nft -f - <<'N'
table inet sf {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept
    ct state invalid drop
    iifname "f_c" tcp dport 80 accept
  }
}
N
run "IN fwc python3 tcp.py 10.22.2.10 80"
run "IN fwo nmap -sA -g 80 -p 5555 -Pn -n 10.22.1.10 | grep -E '^5555|Host is'"
run "IN fwf conntrack -L 2>/dev/null | grep -c 'dport=80 '  | sed 's/^/Einträge in der Zustandstabelle für Port 80: /'"
echo "Jetzt wird derselbe ACK-Scan verworfen (filtered): ein Paket ohne passenden Eintrag in der Zustandstabelle gilt nicht als Antwort."
step "4. Standardverbot sichtbar machen: Zähler der letzten Regel und Drop gegen Reject"
IN fwf nft add rule inet sf weiter counter drop
run "IN fwc python3 tcp.py 10.22.2.10 22"
run "IN fwf nft list chain inet sf weiter | grep -E 'counter packets [1-9]'| sed -E 's/packets [0-9]+ bytes [0-9]+/packets N bytes N/'"
IN fwf nft flush chain inet sf weiter
IN fwf nft add rule inet sf weiter ct state established,related accept
IN fwf nft add rule inet sf weiter iifname "f_c" tcp dport 80 accept
IN fwf nft add rule inet sf weiter tcp dport 22 reject with tcp reset
run "IN fwc python3 tcp.py 10.22.2.10 22"
echo "Drop: keine Antwort, der Client wartet bis zum Timeout (Fehlersuche dauert). Reject: sofortiges RST, die Ablehnung ist sichtbar; nach außen wird meist Drop verwendet, nach innen oft Reject."
step "5. Defense in Depth: zweite Ebene am Server selbst (Host-Firewall), falls die Zonenfirewall zu viel erlaubt"
IN fwf nft flush chain inet sf weiter
IN fwf nft add rule inet sf weiter accept
run "IN fwo python3 tcp.py 10.22.2.10 22"
IN fwd nft -f - <<'N'
table inet host {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iifname "lo" accept
    ip saddr 10.22.1.0/24 tcp dport 22 accept
    tcp dport 80 accept
  }
}
N
run "IN fwo python3 tcp.py 10.22.2.10 22"
run "IN fwc python3 tcp.py 10.22.2.10 22"
run "IN fwo python3 tcp.py 10.22.2.10 80"
echo "Die Zonenfirewall war absichtlich zu offen (accept für alles); die Host-Firewall fängt SSH von außen trotzdem ab. Eine Ebene allein ist ein Einzelfehler-Risiko."
step "6. Nord-Süd und Ost-West: Verkehrsrichtung aus Zonen ableiten (Modell, Zonenzuordnung ist ein Beispiel)"
python3 - <<'P'
zonen = {'10.22.1.': 'innen', '10.22.2.': 'dmz', '203.0.113.': 'aussen'}
def z(a): return next(v for k, v in zonen.items() if a.startswith(k))
flows = [('10.22.1.10', '10.22.2.10'), ('203.0.113.10', '10.22.2.10'), ('10.22.1.10', '203.0.113.10'), ('10.22.2.10', '10.22.2.11')]
for s, d in flows:
    zs, zd = (z(s) if not s.startswith('10.22.2.') else 'dmz'), (z(d) if not d.startswith('10.22.2.') else 'dmz')
    art = 'Ost-West (innerhalb einer Zone oder zwischen internen Zonen)' if zs == zd or {zs, zd} == {'innen', 'dmz'} else 'Nord-Süd (über den Perimeter)'
    print('%-13s -> %-13s %-7s -> %-7s %s' % (s, d, zs, zd, art))
print('Die Zuordnung "innen nach DMZ = Ost-West" ist eine Festlegung dieses Beispiels; in anderen Entwürfen gilt jede Zonengrenze als Perimeter.')
P
step "7. Schutzbedarf und Risiko (Rechenbeispiel mit erfundenen Werten, Skala 1 bis 5)"
python3 - <<'P'
w = [('Webshop (DMZ)', 4, 5), ('Personaldaten (innen)', 5, 2), ('Gäste-WLAN', 2, 4), ('Druckserver', 1, 3)]
print('%-24s %9s %5s %7s' % ('Dienst', 'Schaden', 'Wahrs', 'Risiko'))
for n, s, p in sorted(w, key=lambda x: -x[1] * x[2]): print('%-24s %9d %5d %7d' % (n, s, p, s * p))
print('Risiko = Schadenshöhe x Eintrittswahrscheinlichkeit; die Bewertungen sind frei erfunden und gehören im echten Projekt mit dem Fachbereich abgestimmt.')
P
