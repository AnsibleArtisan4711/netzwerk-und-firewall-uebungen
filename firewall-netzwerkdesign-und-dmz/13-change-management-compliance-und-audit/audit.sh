#!/usr/bin/env bash
# Modul 13: Change Management, Compliance und Audit. Änderungsantrag prüfen (Vier-Augen-Prinzip, Ablaufdatum), Regel-Review am echten nft-Regelwerk (ohne Beschreibung, ohne Treffer, abgelaufen, verdeckt), Bereinigung mit Gegenprobe, Nachweispaket mit Prüfsummen, Härtungsprüfung gegen eine Baseline, Änderungsvergleich.
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443; bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80; bgstart fwd w22 22 python3 lauscher.py 10.22.2.10 22; bgstart fwd w8080 8080 python3 lauscher.py 10.22.2.10 8080
step "1. Änderungsantrag als Datei: Pflichtfelder, Vier-Augen-Prinzip und Ablaufdatum werden maschinell geprüft"
cat > antrag-ok.yml <<'Y'
id: CHG-0042
antragsteller: anna
genehmiger: ben
begruendung: Neuer Webshop braucht https aus dem Benutzernetz
regel: "10.22.1.0/24 -> 10.22.2.10 tcp/443 accept"
risiko: niedrig
befristet_bis: 2027-03-31
test: Pruefmatrix Zeile 3 und 4
rueckfall: Regel R120 entfernen
Y
sed -e 's/^genehmiger: ben/genehmiger: anna/' -e '/^befristet_bis/d' -e '/^rueckfall/d' antrag-ok.yml > antrag-fehler.yml
cat > antrag_pruefen.py <<'P'
import sys, yaml, datetime
pflicht = ['id', 'antragsteller', 'genehmiger', 'begruendung', 'regel', 'risiko', 'befristet_bis', 'test', 'rueckfall']
a = yaml.safe_load(open(sys.argv[1])); fehler = []
for f in pflicht:
    if f not in a or not str(a[f]).strip(): fehler.append('Pflichtfeld fehlt: ' + f)
if a.get('antragsteller') == a.get('genehmiger'): fehler.append('Vier-Augen-Prinzip verletzt: Antragsteller und Genehmiger sind dieselbe Person')
if 'befristet_bis' in a and a['befristet_bis'] < datetime.date(2026, 1, 1): fehler.append('Befristung liegt in der Vergangenheit')
print(a.get('id'), 'ABGELEHNT' if fehler else 'formal in Ordnung')
for f in fehler: print('  -', f)
sys.exit(1 if fehler else 0)
P
run "python3 antrag_pruefen.py antrag-ok.yml; echo Rückgabewert \$?"
run "python3 antrag_pruefen.py antrag-fehler.yml; echo Rückgabewert \$?"
echo "Die Prüfung ist rein formal (Pflichtfelder, zwei Personen). Ob die Regel fachlich nötig und vertretbar ist, entscheiden Menschen. Befristete Freigaben (befristet_bis) machen die spätere Rezertifizierung einfacher."
step "2. Regelwerk mit Beschreibung, Zähler und Ablaufdatum aufbauen und prüfen (Review)"
IN fwf nft -f - <<'N'
table inet prod {
  chain weiter {
    type filter hook forward priority 0; policy drop;
    ct state established,related accept comment "R000 antworten"
    iifname "f_c" oifname "f_d" tcp dport 443 counter accept comment "R010 user-web bis=2027-12-31"
    iifname "f_c" oifname "f_d" tcp dport 80 counter accept comment "R020 user-http bis=2026-03-31"
    iifname "f_c" oifname "f_d" tcp dport 22 ip saddr 10.22.1.99 counter accept comment "R030 admin-ssh bis=2027-06-30"
    iifname "f_c" oifname "f_d" counter accept comment "R040 test-alles bis=2025-12-31"
    iifname "f_c" oifname "f_d" tcp dport 8080 counter accept
    iifname "f_o" oifname "f_d" tcp dport 443 counter accept comment "R060 aussen-web bis=2027-12-31"
    counter drop comment "R999 standardverbot"
  }
}
N
for p in 443 443 80 22 8080; do IN fwc python3 tcp.py 10.22.2.10 $p > /dev/null; done; IN fwo python3 tcp.py 10.22.2.10 443 > /dev/null
cat > review.py <<'P'
import json, sys, re, subprocess, datetime
heute = datetime.date(2026, 11, 28)
j = json.loads(subprocess.run(['ip', 'netns', 'exec', 'fwf', 'nft', '-j', 'list', 'chain', 'inet', 'prod', 'weiter'], capture_output=True, text=True).stdout)
n = 0
for r in (x['rule'] for x in j['nftables'] if 'rule' in x):
    c = next((e['counter']['packets'] for e in r['expr'] if 'counter' in e), None); k = r.get('comment', '')
    f = []
    if not k: f.append('keine Beschreibung')
    m = re.search(r'bis=(\d{4}-\d\d-\d\d)', k)
    if m and datetime.date.fromisoformat(m.group(1)) < heute: f.append('Befristung abgelaufen (%s)' % m.group(1))
    if c == 0: f.append('nie getroffen')
    acc = [e for e in r['expr'] if 'accept' in e]
    ports = any('match' in e and e['match']['left'].get('payload', {}).get('field') == 'dport' for e in r['expr'])
    if acc and not ports and 'ct' not in k and 'antworten' not in k: f.append('erlaubt alle Dienste (kein Port angegeben)')
    if f: n += 1; print('%-34s %s' % (k or '(ohne Beschreibung)', '; '.join(f)))
print('Regeln mit Befund: %d' % n)
P
run "python3 review.py"
echo "Das Review nutzt den Zählerstand und die Beschreibung: R020 ist abgelaufen, R040 abgelaufen und viel zu breit, R030 nie getroffen (Admin kam von einer anderen Adresse), die Regel für Port 8080 hat keine Beschreibung. Das Datum der Prüfung ist im Skript fest (28.11.2026), damit das Ergebnis reproduzierbar bleibt."
step "3. Rezertifizierung: die Fachverantwortlichen bestätigen oder streichen jede Regel (Bericht als Tabelle)"
python3 review.py | grep -v 'Regeln mit Befund' | python3 -c "
import sys
print('Regel;Befund;Entscheidung (Fachbereich);Datum;Unterschrift')
for l in sys.stdin:
    n, b = l[:34].strip(), l[34:].strip(); print('%s;%s;;;' % (n, b))" > rezert.csv
run "column -s';' -t rezert.csv | cut -c1-150"
echo "Die Spalten Entscheidung, Datum und Unterschrift füllen die Verantwortlichen. Ohne Rückmeldung gilt eine Regel nach Frist als zu streichen (Vorgabe im Prozess festlegen)."
step "4. Bereinigung mit Gegenprobe: abgelaufene und unbegründete Regeln entfernen, die Prüfmatrix bleibt grün"
IN fwf nft -a list chain inet prod weiter > vorher.txt
for k in R020 R040; do IN fwf nft -a list chain inet prod weiter | grep "$k" | sed -E 's/.*# handle //' | while read h; do IN fwf nft delete rule inet prod weiter handle $h; done; done
IN fwf nft -a list chain inet prod weiter | grep -E 'dport 8080' | sed -E 's/.*# handle //' | while read h; do IN fwf nft delete rule inet prod weiter handle $h; done
IN fwf nft -a list chain inet prod weiter > nachher.txt
run "diff <(sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/; s/# handle [0-9]+//' vorher.txt) <(sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/; s/# handle [0-9]+//' nachher.txt) | grep '^[<>]' | sed -E 's/^([<>]) +/\\1 /'"
pruefe fwc 10.22.2.10 443 offen "user -> web 443"
pruefe fwc 10.22.2.10 80 zu "user -> http 80 (R020 gestrichen)"
pruefe fwc 10.22.2.10 8080 zu "user -> 8080 (gestrichen)"
pruefe fwo 10.22.2.10 443 offen "aussen -> web 443"
pruefe_summe
echo "Vor und nach der Änderung wird derselbe Test gefahren. Hier sind die Abweichungen erwartet nur dort, wo bewusst gesperrt wurde. In der Praxis zuerst die Regel auf 'zählen und protokollieren' stellen, beobachten, dann löschen."
step "5. Compliance: Anforderungen ihren Nachweisen zuordnen und die Lücken sichtbar machen (Beispielkatalog, keine echte Norm)"
mkdir -p nachweis; echo "Regelwerk Stand $(date +%Y-%m-%d)" > nachweis/regelwerk.txt; echo "Rezertifizierung Q4" > nachweis/rezertifizierung.csv
cat > anforderungen.csv <<'C'
id;anforderung;nachweis
ANF-01;Standardverbot am Perimeter;nachweis/regelwerk.txt
ANF-02;Regeln mit Verantwortlichem und Beschreibung;nachweis/rezertifizierung.csv
ANF-03;Protokolle werden 90 Tage aufbewahrt;nachweis/aufbewahrung.txt
ANF-04;Administrativer Zugriff nur über Jump Host;nachweis/jump.txt
C
python3 - <<'P'
import csv, os
for r in csv.DictReader(open('anforderungen.csv'), delimiter=';'):
    print('%-7s %-48s %s' % (r['id'], r['anforderung'], 'Nachweis liegt vor' if os.path.exists(r['nachweis']) else 'LÜCKE: %s fehlt' % r['nachweis']))
P
echo "Der Katalog ist erfunden (keine ISO-27001-, BSI- oder PCI-Zuordnung geprüft). Er zeigt das Vorgehen: Jede Anforderung hat einen auffindbaren Nachweis, Lücken sind sichtbar, bevor ein Prüfer sie findet."
step "6. Nachweispaket mit Prüfsummen: Manipulation fällt auf"
IN fwf nft list ruleset > nachweis/ruleset.nft
{ echo "Datum: 2026-11-28"; nft --version; } > nachweis/werkzeuge.txt
( cd nachweis && sha256sum regelwerk.txt rezertifizierung.csv ruleset.nft werkzeuge.txt > SHA256SUMS )
run "cd nachweis && sha256sum -c SHA256SUMS | sed -E 's/^/  /'"
sed -i 's/accept/ACCEPT/' nachweis/ruleset.nft
run "cd nachweis && sha256sum -c SHA256SUMS 2>&1 | grep -E 'FAILED|WARNING' | sed -E 's/^/  /'"
echo "Die Prüfsummenliste belegt, dass die Nachweise seit dem Sammeln nicht verändert wurden. Eine Prüfsumme schützt nur, wenn die Liste selbst getrennt aufbewahrt oder signiert wird."
step "7. Härtung: die Firewall gegen eine Baseline prüfen (Beispiel-Baseline, keine Herstellervorgabe)"
cat > baseline.csv <<'C'
schluessel;soll
net.ipv4.conf.all.accept_redirects;0
net.ipv4.conf.all.send_redirects;0
net.ipv4.conf.all.accept_source_route;0
net.ipv4.conf.all.rp_filter;1
net.ipv4.ip_forward;1
net.ipv4.tcp_syncookies;1
C
IN fwf sysctl -qw net.ipv4.conf.all.send_redirects=1 net.ipv4.conf.all.rp_filter=0
python3 - <<'P'
import csv, subprocess
ab = 0
for r in csv.DictReader(open('baseline.csv'), delimiter=';'):
    ist = subprocess.run(['ip', 'netns', 'exec', 'fwf', 'sysctl', '-n', r['schluessel']], capture_output=True, text=True).stdout.strip()
    ok = ist == r['soll']; ab += not ok
    print('%-4s %-40s soll %s ist %s' % ('ok' if ok else 'ABW', r['schluessel'], r['soll'], ist))
print('Abweichungen:', ab)
P
echo "Die Baseline ist ein Beispiel; die Weiterleitung (ip_forward = 1) ist hier gewollt, weil das Gerät routet. Die zwei Abweichungen wurden für die Übung eingestellt (send_redirects = 1, rp_filter = 0). Ein Härtungsstandard (z. B. CIS oder Herstellerleitfaden) ist hier nicht geprüft."
step "8. Governance-Fehlersuche: Was hat sich zwischen zwei Ständen geändert?"
IN fwf nft add rule inet prod weiter ip saddr 10.22.1.50 tcp dport 3389 counter accept comment '"R070 rdp-test"'
IN fwf nft list chain inet prod weiter > jetzt.txt
run "diff <(sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/' nachher.txt | sed -E 's/ # handle [0-9]+//; s/^\\s+//') <(sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/; s/^\\s+//' jetzt.txt) | grep '^[<>]'"
echo "Ein Vergleich der gesicherten Stände zeigt die Änderung (neue Regel R070). Entscheidend ist, dass es zu jeder Änderung einen Antrag gibt: Abweichungen ohne Antrag sind ein Befund (Modul 13, Schritt 1). Die Konfigurationssicherung vor und nach jeder Änderung macht den Vergleich möglich."
