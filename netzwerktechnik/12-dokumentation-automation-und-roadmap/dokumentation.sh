#!/usr/bin/env bash
# Modul 12: Dokumentation, Automatisierung und Betrieb. Echt: Netzinventar als YAML mit Konsistenzprüfung, Konfigurationserzeugung aus dem Inventar (Jinja2), Ansible-Playbook gegen localhost (Idempotenz, Abweichungserkennung mit --check --diff), Änderung mit Sicherung, Prüfung und Rückfall. Rechenmodelle mit erfundenen Zahlen: Priorisierung und Migrationskosten.
. "$(dirname "$0")/../lab.sh"
lab_up
export ANSIBLE_LOCALHOST_WARNING=False ANSIBLE_NOCOLOR=1 ANSIBLE_FORCE_COLOR=0 ANSIBLE_DEPRECATION_WARNINGS=False
step "1. Netzinventar als Datei: eine Quelle der Wahrheit für Geräte, Adressen und VLANs"
cat > netz.yml <<'C'
vlans:
  - {id: 10, name: Verwaltung, subnet: 10.23.10.0/24, gateway: 10.23.10.1}
  - {id: 20, name: Server,     subnet: 10.23.20.0/24, gateway: 10.23.20.1}
  - {id: 30, name: Gaeste,     subnet: 10.23.30.0/24, gateway: 10.23.30.1}
geraete:
  - {name: sw-core,   rolle: Switch, vlan: 10, ip: 10.23.10.2}
  - {name: fw-1,      rolle: Firewall, vlan: 10, ip: 10.23.10.3}
  - {name: srv-dns,   rolle: Server, vlan: 20, ip: 10.23.20.10}
  - {name: srv-web,   rolle: Server, vlan: 20, ip: 10.23.20.11}
  - {name: ap-gast,   rolle: Zugangspunkt, vlan: 30, ip: 10.23.30.5}
C
cat > inventar_pruefen.py <<'P'
#!/usr/bin/env python3
# Prüft das Inventar: doppelte Adressen/Namen, Adresse im Subnetz des VLANs, bekanntes VLAN, überschneidende Subnetze
import ipaddress, sys, yaml
d = yaml.safe_load(open(sys.argv[1])); fehler = []
v = {x['id']: ipaddress.ip_network(x['subnet']) for x in d['vlans']}
nets = list(v.items())
for i, (a, na) in enumerate(nets):
    for b, nb in nets[i+1:]:
        if na.overlaps(nb): fehler.append('Subnetze von VLAN %d und %d überschneiden sich' % (a, b))
ips, namen = {}, {}
for g in d['geraete']:
    if g['vlan'] not in v: fehler.append('%s: VLAN %s unbekannt' % (g['name'], g['vlan'])); continue
    ip = ipaddress.ip_address(g['ip'])
    if ip not in v[g['vlan']]: fehler.append('%s: %s liegt nicht im Subnetz von VLAN %d (%s)' % (g['name'], ip, g['vlan'], v[g['vlan']]))
    if g['ip'] in ips: fehler.append('Adresse %s doppelt: %s und %s' % (g['ip'], ips[g['ip']], g['name']))
    if g['name'] in namen: fehler.append('Name %s doppelt' % g['name'])
    ips[g['ip']] = namen[g['name']] = g['name']
print('\n'.join(fehler) if fehler else 'Inventar ohne Befund (%d VLANs, %d Geräte)' % (len(d['vlans']), len(d['geraete']))); sys.exit(1 if fehler else 0)
P
run "python3 inventar_pruefen.py netz.yml; echo Rückgabewert \$?"
sed -e 's/ip: 10.23.20.11}/ip: 10.23.20.10}/' -e 's/ip: 10.23.30.5}/ip: 10.23.10.5}/' netz.yml > netz_fehler.yml
run "python3 inventar_pruefen.py netz_fehler.yml; echo Rückgabewert \$?"
step "2. Dokumentation und Konfiguration aus dem Inventar erzeugen (Jinja2): Tabelle und DHCP-Reservierungen"
cat > erzeugen.py <<'P'
import yaml, jinja2
d = yaml.safe_load(open('netz.yml'))
tab = jinja2.Template('''| Name | Rolle | VLAN | Adresse |
|---|---|---|---|
{% for g in geraete %}| {{ g.name }} | {{ g.rolle }} | {{ g.vlan }} | {{ g.ip }} |
{% endfor %}''').render(**d)
open('geraete.md', 'w').write(tab)
dns = jinja2.Template('{% for g in geraete %}host-record={{ g.name }}.lab.example,{{ g.ip }}\n{% endfor %}').render(**d)
open('dns-hosts.conf', 'w').write(dns)
P
python3 erzeugen.py; run "cat geraete.md"; run "head -3 dns-hosts.conf"
echo "Aus einer Quelle entstehen Dokumentation und Konfiguration; Änderungen werden einmal im Inventar gemacht, nicht an mehreren Stellen."
step "3. Ansible: dieselbe Konfiguration zweimal anwenden (Idempotenz) und Abweichung erkennen"
mkdir -p ziel; cat > pb.yml <<'C'
- hosts: localhost
  connection: local
  gather_facts: false
  vars_files: [netz.yml]
  tasks:
    - name: DNS-Hosts aus dem Inventar schreiben
      ansible.builtin.copy:
        dest: "{{ playbook_dir }}/ziel/dns-hosts.conf"
        content: |
          # verwaltet durch Ansible, Handänderungen werden überschrieben
          {% for g in geraete %}
          host-record={{ g.name }}.lab.example,{{ g.ip }}
          {% endfor %}
        mode: "0644"
    - name: Zeile in einer zweiten Datei sicherstellen (lineinfile ist idempotent)
      ansible.builtin.lineinfile:
        path: "{{ playbook_dir }}/ziel/hinweis.txt"
        line: "Konfiguration wird aus netz.yml erzeugt"
        create: true
C
echo "--- erster Lauf:"; run "ansible-playbook pb.yml 2>&1 | grep -E '^localhost' | sed -E 's/ +/ /g'"
echo "--- zweiter Lauf (nichts mehr zu tun, changed=0):"; run "ansible-playbook pb.yml 2>&1 | grep -E '^localhost' | sed -E 's/ +/ /g'"
echo "--- Handänderung am Ziel (Abweichung):"; echo "host-record=schatten.lab.example,10.23.20.99" >> ziel/dns-hosts.conf
run "ansible-playbook pb.yml --check --diff 2>&1 | grep -E '^[+-]host|^localhost' | sed -E 's/ +/ /g'"
echo "Mit --check --diff zeigt Ansible die Abweichung, ohne etwas zu ändern. Hinweis: eine Zeile, die nicht in der Sollvorlage steht, wird hier wegen der kompletten Neuschreibung der Datei erkannt und beim echten Lauf entfernt."
run "ansible-playbook pb.yml 2>&1 | grep -E '^localhost' | sed -E 's/ +/ /g'"
run "grep -c schatten ziel/dns-hosts.conf | sed 's/^/Zeilen mit der Handänderung nach dem Lauf: /'"
step "4. Änderung mit Sicherung, Prüfung und Rückfall"
cat > aendern.sh <<'S'
#!/usr/bin/env bash
# Ändert eine Konfigurationsdatei kontrolliert: Sicherung, Änderung, Prüfung; bei Fehlschlag Rückfall auf die Sicherung
set -u
datei=$1; neu=$2
cp -p "$datei" "$datei.bak" && echo "1 Sicherung: $datei.bak"
cp "$neu" "$datei" && echo "2 Änderung eingespielt"
if grep -q '^host-record=' "$datei" && ! grep -q 'FEHLER' "$datei"; then echo "3 Prüfung: ok"; rm "$datei.bak"
else echo "3 Prüfung: FEHLGESCHLAGEN -> Rückfall"; mv "$datei.bak" "$datei"; echo "4 Rückfall erledigt"; exit 1; fi
S
chmod +x aendern.sh; cp ziel/dns-hosts.conf alt.conf
printf '# gut\nhost-record=neu.lab.example,10.23.20.50\n' > gut.conf; printf '# kaputt\nFEHLER\n' > schlecht.conf
echo "-- gute Änderung:"; ./aendern.sh ziel/dns-hosts.conf gut.conf
cp alt.conf ziel/dns-hosts.conf; echo "-- fehlerhafte Änderung:"; ./aendern.sh ziel/dns-hosts.conf schlecht.conf; true
run "diff -q ziel/dns-hosts.conf alt.conf && echo 'Datei nach dem Rückfall identisch mit dem Stand vorher'"
step "5. Priorisierung von Verbesserungen: Risiko mal Wirkung durch Aufwand (Beispielrechnung, erfundene Bewertungen)"
python3 - <<'P'
massnahmen = [('Konfigurationssicherung automatisieren', 4, 5, 2), ('Monitoring für Kernlinks', 5, 4, 3), ('Gast-WLAN vom Verwaltungsnetz trennen', 5, 5, 2), ('Alte Firmware aktualisieren', 3, 3, 4), ('Netzplan aktualisieren', 2, 3, 1)]
print('%-42s %s' % ('Maßnahme', 'Risiko x Wirkung / Aufwand'))
for n, r, w, a in sorted(massnahmen, key=lambda m: -m[1] * m[2] / m[3]): print('%-42s %.1f' % (n, r * w / a))
print('Bewertungen 1 bis 5 sind frei gewählt; die Rangfolge entsteht nur aus diesen Annahmen und gehört im echten Projekt mit dem Betreiber abgestimmt.')
P
step "6. Migrationsrechnung: ein Standortumzug auf neue Hardware (erfundene Zahlen)"
python3 - <<'P'
alt = dict(wartung=6000, strom=2400, ausfallstunden=10)
neu = dict(invest=30000, wartung=3500, strom=1500, ausfallstunden=2)
kosten_stunde = 800
jahre = 5
alt_gesamt = jahre * (alt['wartung'] + alt['strom'] + alt['ausfallstunden'] * kosten_stunde)
neu_gesamt = neu['invest'] + jahre * (neu['wartung'] + neu['strom'] + neu['ausfallstunden'] * kosten_stunde)
print('Kosten über %d Jahre: alt %d, neu %d, Unterschied %d' % (jahre, alt_gesamt, neu_gesamt, alt_gesamt - neu_gesamt))
print('Annahmen: Ausfallstunde kostet %d, feste Preise, keine Zinsen. Echte Rechnung braucht echte Zahlen des Betriebs.' % kosten_stunde)
P
