#!/usr/bin/env bash
# Modul 7: WLAN-Grundlagen. Im Container gibt es weder WLAN-Hardware noch hostapd; deshalb werden die Rechnungen (Freiraumdämpfung, Kanäle, Link-Budget, Airtime, WPA2-Schlüsselableitung) mit Python ausgeführt und die Client-Isolation (AP-Funktion) mit nftables auf einer Bridge nachgebaut. Funk selbst ist nicht ausgeführt.
. "$(dirname "$0")/../lab.sh"
lab_up
step "1. Freiraumdämpfung (FSPL) und Reichweite: 2,4 GHz gegen 5 GHz"
python3 - <<'P'
import math
def fspl(d_m, f_mhz): return 20*math.log10(d_m/1000) + 20*math.log10(f_mhz) + 32.44   # dB
print('Freiraumdämpfung nach FSPL = 20 log10(d/km) + 20 log10(f/MHz) + 32,44 dB')
for f in (2437, 5180):
    print('  %d MHz: ' % f + ', '.join('%3d m = %5.1f dB' % (d, fspl(d, f)) for d in (10, 20, 40, 80)))
print('Verdopplung der Entfernung kostet jeweils 6,0 dB: %.2f dB' % (fspl(40, 2437) - fspl(20, 2437)))
print('5 GHz dämpft bei gleicher Entfernung %.1f dB mehr als 2,4 GHz' % (fspl(20, 5180) - fspl(20, 2437)))
print('Wände und Mehrwegeausbreitung kommen real hinzu; die Formel gilt nur für freie Sicht.')
P
step "2. Link-Budget: reicht der Empfangspegel für eine Datenrate?"
python3 - <<'P'
import math
def fspl(d, f): return 20*math.log10(d/1000) + 20*math.log10(f) + 32.44
tx_dbm = 17; g_tx = 3; g_rx = 0; wand = 12; f = 5180
for d in (10, 25, 50):
    rx = tx_dbm + g_tx + g_rx - fspl(d, f) - wand
    snr = rx - (-92)       # Annahme Rauschpegel -92 dBm
    print('Entfernung %2d m: Empfangspegel %6.1f dBm, SNR %4.1f dB -> %s' % (d, rx, snr, 'gut (>25 dB)' if snr > 25 else 'brauchbar (15-25 dB)' if snr > 15 else 'schwach'))
print('Annahmen: Sendeleistung 17 dBm, Antenne 3 dBi, eine Wand mit 12 dB, Rauschen -92 dBm; die Schwellen 25 und 15 dB sind Übungswerte. Alles ist Beispielrechnung, keine Messung.')
P
step "3. Kanalplanung: 2,4 GHz hat nur drei überlappungsfreie Kanäle, 5 GHz viele"
python3 - <<'P'
f24 = {k: 2407 + 5*k for k in range(1, 14)}
print('2,4 GHz Kanal -> Mittenfrequenz:', ', '.join('%d=%d' % (k, v) for k, v in f24.items() if k in (1, 6, 11, 13)))
print('Bandbreite 20 MHz, Kanalabstand 5 MHz: Kanäle überlappen, wenn der Abstand unter 5 Kanälen liegt')
print('überlappungsfrei bei 20 MHz Breite: 1, 6, 11 (je 5 Kanäle Abstand)')
f5 = {k: 5000 + 5*k for k in (36, 40, 44, 48, 100, 149, 165)}
print('5 GHz Kanal -> Mittenfrequenz:', ', '.join('%d=%d' % kv for kv in f5.items()))
print('Kanalbreite verdoppeln: 20/40/80/160 MHz -> weniger überlappungsfreie Kanäle (Fachwissen)')
P
echo "DFS-Kanäle (5 GHz, ca. 52-144) verlangen Radarerkennung; welche Kanäle in welchem Land erlaubt sind, regelt die jeweilige Regulierung (Fachwissen, bitte aktuell prüfen)."
step "4. Airtime: ein langsamer Client bremst alle (geteiltes Medium)"
python3 - <<'P'
# Modell: eine Zelle, jeder Client sendet gleich viele Daten (hier 10 MB); Zeit = Datenmenge / Rate
daten_mbit = 80
for name, raten in (('alle schnell (300 Mbit/s)', [300, 300, 300, 300]), ('einer langsam (6 Mbit/s)', [300, 300, 300, 6])):
    zeit = sum(daten_mbit / r for r in raten)
    print('%-26s Gesamtzeit %.2f s -> Durchsatz je Client im Schnitt %.1f Mbit/s' % (name, zeit, daten_mbit / zeit))
print('Ein einziger Client mit niedriger Rate belegt die Funkzeit überproportional; Gegenmittel: niedrige Datenraten abschalten, Roaming fördern, Airtime-Fairness.')
P
step "5. WPA2-Personal: der Schlüssel wird nie übertragen, sondern aus Passwort und SSID abgeleitet (PBKDF2, 4096 Runden)"
python3 - <<'P'
import hashlib
pmk = hashlib.pbkdf2_hmac('sha1', b'password', b'IEEE', 4096, 32).hex()
soll = 'f42c6fc52df0ebef9ebb4b90b38a5f902e83fe1b135a70e23aed762e9710a12e'
print('PMK für Passwort "password", SSID "IEEE":', pmk)
print('Übereinstimmung mit dem Prüfwert aus der IEEE-802.11i-Norm (Anhang H, Testvektor):', pmk == soll)
print('Gleiche SSID und gleiches Passwort ergeben immer denselben PMK; deshalb sind SSID-Namen wie "default" ein Risiko (vorberechnete Tabellen).')
P
step "6. Client-Isolation: Geräte im Gast-WLAN dürfen das Internet, aber einander nicht erreichen (Bridge-Filter)"
ns_up ntap ntg1 ntg2 ntgw
ip -n ntap link add br0 type bridge; ip -n ntap link set br0 up
link ntg1 w0 ntap pa; link ntg2 w0 ntap pb; link ntgw g0 ntap pg
for p in pa pb pg; do ip -n ntap link set $p master br0; done
ip -n ntg1 addr add 10.23.70.11/24 dev w0; ip -n ntg2 addr add 10.23.70.12/24 dev w0; ip -n ntgw addr add 10.23.70.1/24 dev g0
run "IN ntg1 ping -c1 -W1 10.23.70.12 | grep transmitted"
IN ntap nft -f - <<'N'
table bridge isolierung {
  chain weiter {
    type filter hook forward priority -200; policy accept;
    iifname "pg" accept
    oifname "pg" accept
    counter drop
  }
}
N
echo "--- Isolierung aktiv: Verkehr nur noch zum und vom Gateway (Port pg):"
run "IN ntg1 ping -c1 -W1 10.23.70.12 | grep transmitted"
run "IN ntg1 ping -c1 -W1 10.23.70.1 | grep transmitted"
echo "Das entspricht der Funktion „Client Isolation“ eines Zugangspunktes; im echten Gerät setzt der Zugangspunkt sie selbst um. Hier ist es ein Modell auf einer Bridge, kein WLAN."
step "7. SSID-zu-VLAN-Zuordnung prüfen: jede SSID gehört in genau ein VLAN, Gäste dürfen nicht ins Verwaltungs-VLAN"
cat > ssid_plan.csv <<'C'
ssid,sicherheit,vlan,zweck
Firma,WPA2-Enterprise,10,Mitarbeiter
Gast,WPA2-Personal,30,Gaeste
Drucker,WPA2-Personal,10,Drucker
Offen,offen,10,Test
C
python3 - <<'P'
import csv
VERWALTUNG = 10
for z in csv.DictReader(open('ssid_plan.csv')):
    prob = []
    if z['sicherheit'] == 'offen': prob.append('keine Verschlüsselung')
    if z['zweck'] in ('Gaeste', 'Test') and int(z['vlan']) == VERWALTUNG: prob.append('Gast/Test im Verwaltungs-VLAN')
    if z['zweck'] == 'Drucker' and z['sicherheit'] != 'WPA2-Enterprise' and int(z['vlan']) == VERWALTUNG: prob.append('Gerät mit Personal-Schlüssel im Verwaltungs-VLAN (Schlüssel wird weitergegeben)')
    print('%-8s %s' % (z['ssid'], 'ok' if not prob else 'Befund: ' + '; '.join(prob)))
P
