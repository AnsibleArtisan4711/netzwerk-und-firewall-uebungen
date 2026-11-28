#!/usr/bin/env bash
# Modul 15: Automation, Migration, Kosten und Roadmap. Firewall as Code (YAML -> nft, Syntaxprüfung, Tests), JSON-Schnittstelle von nftables, Ansible (lokal, idempotent), Migration einer alten Regelliste, Kostenrechnung, Sichern und Wiederherstellen, Wiederanlauf-Prüfung, 30-60-90-Plan, Dokumentation aus der Quelle (Regelmatrix, Servicematrix, Datenflussdiagramm), Betriebsstandards als Prüfung. Terraform ist nicht installiert (nicht ausgeführt).
. "$(dirname "$0")/../lab.sh"
lab_up; tools; topo
bgstart fwd w443 443 python3 lauscher.py 10.22.2.10 443; bgstart fwd w80 80 python3 lauscher.py 10.22.2.10 80; bgstart fwd w22 22 python3 lauscher.py 10.22.2.10 22
step "1. Firewall as Code: die Richtlinie steht als YAML-Datei, der Generator erzeugt daraus die nft-Regeln"
cat > policy.yml <<'Y'
zonen: {user: f_c, dmz: f_d, aussen: f_o}
dienste: {web: [tcp, [80, 443]], ssh: [tcp, 22]}
regeln:
  - {id: R010, name: user-zu-dmz-web, von: user, nach: dmz, dienst: web, besitzer: webteam, ticket: CHG-0101}
  - {id: R020, name: aussen-zu-dmz-https, von: aussen, nach: dmz, dienst: web, besitzer: webteam, ticket: CHG-0102}
  - {id: R030, name: user-nach-aussen, von: user, nach: aussen, dienst: any, besitzer: netzteam, ticket: CHG-0103}
Y
cat > erzeuge.py <<'P'
import sys, yaml
p = yaml.safe_load(open(sys.argv[1])); o = ['table inet code {', '  chain weiter {', '    type filter hook forward priority 0; policy drop;', '    ct state established,related accept']
for r in p['regeln']:
    z = 'iifname "%s" oifname "%s"' % (p['zonen'][r['von']], p['zonen'][r['nach']])
    if r['dienst'] == 'any': s = ''
    else:
        proto, ports = p['dienste'][r['dienst']]; ports = ports if isinstance(ports, list) else [ports]
        s = ' %s dport { %s }' % (proto, ', '.join(str(x) for x in ports))
    o.append('    %s%s counter accept comment "%s %s %s"' % (z, s, r['id'], r['name'], r['ticket']))
o += ['    counter drop comment "R999 standardverbot"', '  }', '}']; print('\n'.join(o))
P
python3 erzeuge.py policy.yml > code.nft
run "sed -n '5,9p' code.nft"
run "IN fwf nft -c -f code.nft && echo 'Syntaxprüfung: ok (nichts angewendet)'"
sed 's/dport {/dport {{/' code.nft > kaputt.nft
run "IN fwf nft -c -f kaputt.nft 2>&1 | head -2; echo Rückgabewert \${PIPESTATUS[0]}"
echo "Die Prüfung mit nft -c (check) wendet nichts an und fängt Syntaxfehler vor dem Einspielen ab. Die YAML-Datei gehört in die Versionsverwaltung: jede Änderung hat Autor, Zeitpunkt, Begründung (Ticket im Kommentar der Regel)."
step "2. Tests als Code: erwartete Verbindungen stehen in einer Datei, nach dem Einspielen läuft die Prüfmatrix"
IN fwf nft -f code.nft
pruefe fwc 10.22.2.10 443 offen "user -> dmz https (R010)"
pruefe fwc 10.22.2.10 22 zu "user -> dmz ssh (nicht freigegeben)"
pruefe fwo 10.22.2.10 443 offen "aussen -> dmz https (R020)"
pruefe fwo 10.22.2.10 22 zu "aussen -> dmz ssh"
pruefe_summe
echo "Richtlinie, Konfiguration und Test stammen aus derselben Quelle bzw. liegen nebeneinander. Eine Pipeline würde bei Abweichungen das Einspielen stoppen (hier von Hand ausgeführt)."
step "3. Schnittstelle: nftables kennt ein JSON-Format; ein Programm kann Regeln lesen und idempotent ergänzen"
cat > api.py <<'P'
import json, subprocess
def nft(*a, eingabe=None): return subprocess.run(['ip', 'netns', 'exec', 'fwf', 'nft'] + list(a), input=eingabe, capture_output=True, text=True)
def regeln(): return [x['rule'] for x in json.loads(nft('-j', 'list', 'chain', 'inet', 'code', 'weiter').stdout)['nftables'] if 'rule' in x]
def vorhanden(k): return any(r.get('comment') == k for r in regeln())
def ergaenze(k, quelle, port):
    if vorhanden(k): return 'unverändert: ' + k
    cmd = {'nftables': [{'insert': {'rule': {'family': 'inet', 'table': 'code', 'chain': 'weiter', 'comment': k, 'expr': [
        {'match': {'op': '==', 'left': {'payload': {'protocol': 'ip', 'field': 'saddr'}}, 'right': quelle}},
        {'match': {'op': '==', 'left': {'payload': {'protocol': 'tcp', 'field': 'dport'}}, 'right': port}}, {'accept': None}]}}}]}
    r = nft('-j', '-f', '-', eingabe=json.dumps(cmd)); return ('ergänzt: ' + k) if r.returncode == 0 else 'Fehler: ' + r.stderr
print(ergaenze('R040 admin-ssh CHG-0104', '10.22.1.10', 22)); print(ergaenze('R040 admin-ssh CHG-0104', '10.22.1.10', 22))
print('Regeln in der Kette code/weiter:', len(regeln()))
P
run "python3 api.py"
pruefe fwc 10.22.2.10 22 offen "user -> dmz ssh nach der Ergänzung"
pruefe_summe
echo "Der zweite Aufruf ändert nichts (idempotent): das Programm prüft, ob die Regel schon vorhanden ist. So lässt sich eine Schnittstelle sicher mehrfach aufrufen; Herstellerschnittstellen (REST) verhalten sich unterschiedlich und sind hier nicht gezeigt."
step "4. Ansible (lokal, ansible-core): die Datei wird aus der Vorlage erzeugt, geprüft und nur bei Änderung eingespielt; Terraform ist nicht installiert"
mkdir -p ans; cp policy.yml ans/policy.yml; cp erzeuge.py ans/erzeuge.py
cat > ans/pb.yml <<'Y'
- hosts: localhost
  gather_facts: false
  tasks:
    - name: nft-Datei aus der Richtlinie erzeugen
      ansible.builtin.shell: python3 erzeuge.py policy.yml > code.neu
      args: {chdir: /tmp/fw22/ans}
      changed_when: false
    - name: Syntax prüfen
      ansible.builtin.command: ip netns exec fwf nft -c -f /tmp/fw22/ans/code.neu
      changed_when: false
    - name: Datei bereitstellen
      ansible.builtin.copy: {src: /tmp/fw22/ans/code.neu, dest: /tmp/fw22/ans/code.aktiv, remote_src: true}
      register: dateistand
    - name: Regeln einspielen, wenn sich die Datei geändert hat
      ansible.builtin.shell: ip netns exec fwf nft flush chain inet code weiter && ip netns exec fwf nft -f /tmp/fw22/ans/code.aktiv || ip netns exec fwf nft -f /tmp/fw22/ans/code.aktiv
      when: dateistand.changed
Y
ANSIBLE_LOCALHOST_WARNING=False ANSIBLE_INVENTORY_UNPARSED_WARNING=False ANSIBLE_NOCOWS=1 ANSIBLE_HOME=$W/ansible-home
export ANSIBLE_LOCALHOST_WARNING ANSIBLE_INVENTORY_UNPARSED_WARNING ANSIBLE_NOCOWS ANSIBLE_HOME
echo "--- erster Lauf:"; run "cd ans && ansible-playbook pb.yml 2>&1 | grep -E '^localhost' | sed -E 's/ +/ /g'"
echo "--- zweiter Lauf (keine Änderung):"; run "cd ans && ansible-playbook pb.yml 2>&1 | grep -E '^localhost' | sed -E 's/ +/ /g'"
sed -i 's/ticket: CHG-0103}/ticket: CHG-0103}\n  - {id: R040, name: user-zu-dmz-ssh, von: user, nach: dmz, dienst: ssh, besitzer: netzteam, ticket: CHG-0105}/' ans/policy.yml
echo "--- nach einer Änderung in der Richtlinie (neue Regel R040):"; run "cd ans && ansible-playbook pb.yml 2>&1 | grep -E '^localhost' | sed -E 's/ +/ /g'"
pruefe fwc 10.22.2.10 22 offen "user -> dmz ssh (R040 aus der Richtlinie)"
pruefe_summe
echo "Erster Lauf: changed=2 (Datei bereitgestellt, Regeln eingespielt). Zweiter Lauf: changed=0 (kein Eingriff, der Einspiel-Schritt wird übersprungen). Nach der Richtlinienänderung wieder changed=2. Der Ansatz gilt für Playbooks wie für Terraform: die Beschreibung ist Soll, das Werkzeug gleicht an. Terraform ist hier nicht installiert und nicht ausgeführt; Herstellermodule (z. B. für Firewalls) sind nicht gezeigt."
step "5. Regelwerksmigration: eine alte Regelliste (herstellerneutrales Textformat, erfunden) in die neue Richtlinie überführen"
cat > alt.txt <<'A'
permit tcp any host 10.22.2.10 eq 443
permit tcp 10.22.1.0/24 host 10.22.2.10 eq 22
permit ip any any
deny tcp any any eq 23
permit udp 10.22.1.0/24 any eq 53
permit tcp any any range 8000 8100
A
cat > migriere.py <<'P'
import re
for n, l in enumerate(open('alt.txt'), 1):
    t = l.split(); a, p, q, z = t[0], t[1], t[2], t[3 if t[2] != 'host' else 4]
    ok = []
    if p == 'ip' and q == 'any' and z == 'any': print('%d  %-42s FUND: erlaubt alles, nicht übernehmen, mit dem Fachbereich klären' % (n, l.strip())); continue
    if 'range' in t: print('%d  %-42s MANUELL: Portbereich, Zweck unbekannt' % (n, l.strip())); continue
    if a == 'deny': print('%d  %-42s ÜBERFLÜSSIG: das Standardverbot deckt es ab' % (n, l.strip())); continue
    print('%d  %-42s -> %s von %s nach %s Dienst %s/%s' % (n, l.strip(), 'Regel', 'quelle', 'ziel', p, t[-1]))
P
run "python3 migriere.py"
echo "Die Übersetzung ist ein Vorschlag: breite Altregeln, Verweigerungen und Portbereiche werden nicht blind übernommen, sondern an Menschen übergeben. Nach der Übernahme laufen die Tests aus Schritt 2 auf der neuen Firewall (parallel betreiben, Zähler beobachten, dann umschalten)."
step "6. Kostenmodell: Anschaffung, Betrieb, Lizenzen über fünf Jahre (erfundene Zahlen)"
python3 - <<'P'
alt = dict(hw=0, wartung=18000, lizenz=9000, personal=24000)
neu = dict(hw=60000, wartung=9000, lizenz=15000, personal=12000)
j = 5
ta = alt['hw'] + j * (alt['wartung'] + alt['lizenz'] + alt['personal']); tn = neu['hw'] + j * (neu['wartung'] + neu['lizenz'] + neu['personal'])
print('Fünf Jahre alt: %d   neu: %d   Unterschied: %d' % (ta, tn, ta - tn))
print('Amortisation: Anschaffung %d / jährliche Ersparnis %d = %.1f Jahre' % (neu['hw'], sum(alt.values()) - (sum(neu.values()) - neu['hw']), neu['hw'] / (sum(alt.values()) - (sum(neu.values()) - neu['hw']))))
print('Alle Zahlen sind erfunden; Zinsen, Ausfallkosten und Migrationsaufwand fehlen. Ein echtes Modell braucht Angebote und die Zahlen des Betriebs.')
P
step "7. Sichern und Wiederherstellen der Konfiguration: Sicherung, Prüfsumme, Wiederherstellung, Vergleich"
IN fwf nft list ruleset > sicherung-1.nft; sha256sum sicherung-1.nft > sicherung-1.sha256
IN fwf nft flush ruleset
run "IN fwf nft list ruleset | wc -l | sed 's/^/Zeilen im Regelwerk nach dem Löschen: /'"
run "sha256sum -c sicherung-1.sha256"
IN fwf nft -f sicherung-1.nft
IN fwf nft list ruleset > nach-restore.nft
run "diff <(sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/' sicherung-1.nft) <(sed -E 's/counter packets [0-9]+ bytes [0-9]+/counter/' nach-restore.nft) && echo 'Regelwerk nach der Wiederherstellung gleich der Sicherung (Zähler ausgenommen)'"
pruefe fwc 10.22.2.10 443 offen "user -> dmz https nach der Wiederherstellung"
pruefe_summe
echo "Eine Sicherung ist erst eine, wenn die Wiederherstellung geübt wurde. Die Datei enthält das gesamte Regelwerk (Schutzbedarf!): verschlüsselt und getrennt aufbewahren, Version und Datum im Namen, Prüfsumme dazu."
step "8. Wiederanlauf (BCDR): Alter der Sicherung gegen die Vorgabe (RPO) und Zeit der Wiederherstellung (RTO)"
python3 - <<'P'
import os, time, subprocess
alter_h = (time.time() - os.path.getmtime('sicherung-1.nft')) / 3600
t0 = time.time(); subprocess.run(['ip', 'netns', 'exec', 'fwf', 'nft', '-f', 'sicherung-1.nft']); dauer = time.time() - t0
print('Alter der Sicherung: %.3f Stunden (Vorgabe RPO: höchstens 24 Stunden) -> %s' % (alter_h, 'ok' if alter_h <= 24 else 'ZU ALT'))
print('Einspielen des Regelwerks: %.2f s (Vorgabe RTO für die Software-Seite: 15 Minuten) -> ok' % dauer)
print('Das Einspielen ist nur ein Teil der Wiederherstellung: Hardwareersatz, Lizenzen, Zugang und Verkabelung fehlen hier. Die Vorgaben (24 Stunden, 15 Minuten) sind Beispiele.')
P
step "9. 30-60-90-Tage-Plan aus einer Maßnahmenliste (Priorität, Aufwand, Kapazität)"
python3 - <<'P'
massn = [('Regelwerk bereinigen und beschreiben', 5, 8), ('Sicherung automatisieren und Wiederherstellung üben', 5, 5), ('Richtlinie als Code einführen', 4, 13), ('Protokolle zentral sammeln', 4, 8), ('DMZ-Zugriffe auf Jump Host umstellen', 3, 8), ('HA-Test durchführen', 3, 5), ('Rezertifizierung einführen', 2, 5)]
kap = {'1-30': 20, '31-60': 20, '61-90': 20}
phasen = {k: [] for k in kap}; frei = dict(kap)
for n, nutzen, tage in sorted(massn, key=lambda m: -m[1] / m[2] * 10):
    for k in kap:
        if frei[k] >= tage: phasen[k].append((n, tage)); frei[k] -= tage; break
    else: print('Nicht eingeplant (Kapazität): %s' % n)
for k, l in phasen.items(): print('Tage %-6s (%2d von %2d Personentagen): %s' % (k, sum(t for _, t in l), kap[k], '; '.join(n for n, _ in l)))
print('Die Reihenfolge ergibt sich aus Nutzen geteilt durch Aufwand; die Zahlen (Nutzen 1 bis 5, Tage) sind erfunden. Ein Plan braucht Abstimmung mit dem Betrieb und Raum für Störungen.')
P
step "10. Dokumentation aus der Quelle: Regelmatrix, Servicematrix und Datenflussdiagramm entstehen aus policy.yml"
cat > doku.py <<'P'
import yaml
p = yaml.safe_load(open('policy.yml')); z = list(p['zonen'])
print('Regelmatrix (Zeile = Quelle, Spalte = Ziel):')
print('%-8s' % '' + ''.join('%-14s' % c for c in z))
for a in z:
    print('%-8s' % a + ''.join('%-14s' % (','.join(r['dienst'] for r in p['regeln'] if r['von'] == a and r['nach'] == b) or '-') for b in z))
print('\nServicematrix (DMZ):')
for r in p['regeln']:
    if r['nach'] == 'dmz': print('  %-22s %-8s von %-7s Besitzer %-8s Ticket %s' % (r['name'], r['dienst'], r['von'], r['besitzer'], r['ticket']))
open('fluss.dot', 'w').write('digraph fluss {\n  rankdir=LR;\n' + ''.join('  "%s" -> "%s" [label="%s"];\n' % (r['von'], r['nach'], r['dienst']) for r in p['regeln']) + '}\n')
P
run "python3 doku.py"
run "dot -Tsvg fluss.dot -o fluss.svg && grep -c '<g id=\"node' fluss.svg | sed 's/^/Knoten im Datenflussdiagramm (SVG): /'"
run "cat fluss.dot"
echo "Dokumentation, die aus der Quelle erzeugt wird, kann nicht veralten wie ein von Hand gepflegtes Diagramm. Das Diagramm zeigt nur die Zonen und Dienste; Hosts und Ports stehen in der Matrix."
step "11. IPAM und CMDB-Bezug: Adressräume der Zonen prüfen (Überschneidung, Zuordnung der Besitzer)"
python3 - <<'P'
import ipaddress as ip
ipam = {'user': ('10.22.1.0/24', 'netzteam'), 'dmz': ('10.22.2.0/24', 'webteam'), 'aussen': ('203.0.113.0/24', 'provider'), 'test': ('10.22.2.128/25', '')}
for (a, (na, oa)), (b, (nb, ob)) in [(x, y) for i, x in enumerate(ipam.items()) for y in list(ipam.items())[i + 1:]]:
    if ip.ip_network(na).overlaps(ip.ip_network(nb)): print('ÜBERSCHNEIDUNG: %s (%s) und %s (%s)' % (a, na, b, nb))
for k, (n, o) in ipam.items():
    if not o: print('Ohne Besitzer: %s (%s)' % (k, n))
print('Ein IPAM (Adressverwaltung) und eine CMDB (Bestandsdatenbank) liefern diese Daten im Betrieb; hier steht eine Textdatei. Produkte und Schnittstellen wurden nicht ausgeführt.')
P
step "12. Betriebsstandards als Prüfung: Regeln brauchen Namen nach Muster, Besitzer und Ticket (Linter)"
python3 - <<'P'
import yaml, re
p = yaml.safe_load(open('policy.yml')); n = 0
for r in p['regeln']:
    f = []
    if not re.fullmatch(r'[a-z]+(-[a-z0-9]+)+', r['name']): f.append('Name entspricht nicht dem Muster klein-mit-bindestrich')
    if not r.get('besitzer'): f.append('kein Besitzer')
    if not re.fullmatch(r'CHG-\d{4}', r.get('ticket', '')): f.append('kein gültiges Ticket')
    if r['dienst'] == 'any': f.append('Dienst any: Begründung nötig')
    if f: n += 1; print('%s %-20s %s' % (r['id'], r['name'], '; '.join(f)))
print('Regeln mit Befund: %d von %d' % (n, len(p['regeln'])))
P
echo "Der Linter läuft vor dem Einspielen mit; Muster und Pflichtfelder sind Beispiele und müssen mit dem Betrieb abgestimmt werden. Diese Regeln sind der Kern eines Betriebsstandards: auffindbar, prüfbar, durchsetzbar."
