#!/usr/bin/env bash
# Gemeinsame Hilfen der Übungsreihe Firewall, Netzwerkdesign und DMZ. Nur im Testlabor als root ausführen (virtuelle Maschine, nicht auf einem Produktivsystem).
# Alle Dateien liegen unter /tmp/fw22; Namensräume (Präfix fw), Hintergrunddienste und Dateien werden am Ende wieder entfernt.
# Hinweis: Das sind Linux-Werkzeuge in Netzwerk-Namensräumen (nftables, nginx, OpenVPN, Suricata). Es laufen keine Firewalls eines Herstellers.
W=/tmp/fw22
step() { echo; echo "## $*"; }
cmd() { echo "\$ $*"; "$@" 2>&1; return $?; }             # einzelner Befehl, Ausgabe samt Fehlermeldung
run() { echo "\$ $1"; bash -c "$1" 2>&1; return $?; }       # Zeile mit Pipe oder Umleitung als Text
ns_up() { for n in "$@"; do ip netns add "$n" 2>/dev/null; ip -n "$n" link set lo up; done; }
# Verbindung zweier Namensräume: link NS1 IF1 NS2 IF2
link() { ip link add "$2" type veth peer name "$4"; ip link set "$2" netns "$1"; ip link set "$4" netns "$3"; ip -n "$1" link set "$2" up; ip -n "$3" link set "$4" up; }
fwd() { for n in "$@"; do ip netns exec "$n" sysctl -qw net.ipv4.ip_forward=1; done; }   # Router: Weiterleiten an
IN() { local n=$1; shift; ip netns exec "$n" "$@"; }
export -f IN
lab_down() {
  for f in "$W"/*.pid "$W"/*/*.pid; do [ -f "$f" ] && kill "$(cat "$f")" 2>/dev/null; done      # Hintergrunddienste mit PID-Datei
  for n in $(ip netns list 2>/dev/null | awk '{print $1}' | grep "^fw"); do ip netns pids "$n" 2>/dev/null | xargs -r kill 2>/dev/null; sleep 0.1; ip netns del "$n" 2>/dev/null; done
  for l in $(ip -br link 2>/dev/null | awk '{print $1}' | grep "^fw"); do ip link del "${l%@*}" 2>/dev/null; done
  for p in /proc/[0-9]*; do c=$(readlink "$p/cwd" 2>/dev/null); case $c in "$W"|"$W"/*|"$W (deleted)"|"$W"/*" (deleted)") [ "${p#/proc/}" != "$$" ] && kill "${p#/proc/}" 2>/dev/null;; esac; done
  rm -rf "$W"
}
lab_up() { lab_down >/dev/null 2>&1; mkdir -p "$W"; chmod 777 "$W"; cd "$W" || exit 1; export NO_PROXY="*" no_proxy="*"; unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy ALL_PROXY all_proxy; }
trap 'lab_down >/dev/null 2>&1' EXIT
# Dienst im Hintergrund starten und auf den Port warten: bgstart NAMENSRAUM NAME PORT BEFEHL...   (PID in $W/NAME.pid)
bgstart() { local ns=$1 n=$2 p=$3; shift 3; (ip netns exec "$ns" "$@" >"$W/$n.log" 2>&1 & echo $! > "$W/$n.pid"); for i in $(seq 1 40); do ip netns exec "$ns" ss -ltnu 2>/dev/null | grep -q ":$p " && return 0; sleep 0.25; done; echo "Dienst $n kam nicht hoch (siehe $W/$n.log)"; return 1; }
# Standardaufbau mit vier Zonen: fwc (Client, 10.22.1.10), fwf (Firewall), fwd (DMZ-Server 10.22.2.10), fwo (Außen 203.0.113.10)
topo() {
  ns_up fwc fwf fwd fwo
  link fwc c0 fwf f_c; link fwd d0 fwf f_d; link fwo o0 fwf f_o
  ip -n fwc addr add 10.22.1.10/24 dev c0; ip -n fwf addr add 10.22.1.1/24 dev f_c
  ip -n fwd addr add 10.22.2.10/24 dev d0; ip -n fwf addr add 10.22.2.1/24 dev f_d
  ip -n fwo addr add 203.0.113.10/24 dev o0; ip -n fwf addr add 203.0.113.1/24 dev f_o
  ip -n fwc route add default via 10.22.1.1; ip -n fwd route add default via 10.22.2.1; ip -n fwo route add 10.22.0.0/16 via 203.0.113.1
  fwd_on
}
fwd_on() { ip netns exec fwf sysctl -qw net.ipv4.ip_forward=1; }
# Hilfsprogramme: lauscher.py ADRESSE PORT (nimmt Verbindungen an), tcp.py ADRESSE PORT (offen/zu/gefiltert), banner.py (Server meldet die Quelladresse)
tools() {
cat > lauscher.py <<'P'
import socket, sys
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[1], int(sys.argv[2]))); s.listen(5)
while True:
    c, a = s.accept(); c.sendall(('Verbindung von %s\n' % a[0]).encode()); c.close()
P
cat > tcp.py <<'P'
import socket, sys
try:
    s = socket.create_connection((sys.argv[1], int(sys.argv[2])), 1)
except ConnectionRefusedError: print('zu (RST: Port geschlossen oder Reject)'); sys.exit()
except socket.timeout: print('gefiltert (keine Antwort: Drop)'); sys.exit()
except OSError as e: print('Fehler:', e.strerror); sys.exit()
try: print('offen:', s.recv(100).decode(errors='replace').strip() or '(ohne Banner)')
except socket.timeout: print('offen: (ohne Banner)')
except OSError: print('offen: (Verbindung danach beendet)')
s.close()
P
}
# Prüfmatrix: pruefe NS ADRESSE PORT SOLL [BEZEICHNUNG]   (SOLL = offen oder zu); pruefe_summe gibt die Bilanz aus
OKN=0; ABW=0
pruefe() { local r; r=$(ip netns exec "$1" python3 tcp.py "$2" "$3" 2>&1); case $r in offen*) r=offen;; *) r=zu;; esac
  if [ "$r" = "$4" ]; then OKN=$((OKN+1)); m="ok  "; else ABW=$((ABW+1)); m="ABW "; fi
  printf '%s %-34s %-5s soll %-5s ist %s\n' "$m" "${5:-$1 -> $2:$3}" "" "$4" "$r"; }
pruefe_summe() { echo "Bilanz: $OKN wie erwartet, $ABW Abweichungen"; OKN=0; ABW=0; }
# Server, der die Verbindung offen hält: halter.py ADRESSE PORT
halter() { cat > halter.py <<'P'
import socket, sys, time
s = socket.socket(); s.setsockopt(1, 2, 1); s.bind((sys.argv[1], int(sys.argv[2]))); s.listen(9); k = []
while True: c, a = s.accept(); k.append(c)
P
}
