#!/bin/bash
# Hotspot-Test auf dem Stick der Test-VM: zwei simulierte WLAN-Karten, die zweite spielt das Handy
exec > /dev/ttyS0 2>&1
say() { echo "@@ $*"; echo; }
ok() { if [ "$1" = 0 ]; then say "ok   $2"; else say "FEHL $2"; fi; }
modprobe mac80211_hwsim radios=2; sleep 1
ip netns add handy; B=$(ls -d /sys/class/net/wlan1/phy80211 | xargs readlink -f | xargs basename); iw phy "$B" set netns name handy
H="ip netns exec handy"; $H ip link set lo up; $H ip link set wlan1 up
for _ in $(seq 40); do nmcli -t -f NAME connection show --active | grep -q raidpool-hotspot && break; sleep 3; done
nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device
nmcli -t -f NAME connection show --active | grep -q raidpool-hotspot; ok $? "Hotspot geht ohne Kabel von allein auf"
say "bild hotspot"; sleep 6
printf 'network={\nssid="RAIDPool OS Setup"\npsk="raidpool-os"\n}\n' > /run/handy.conf
link() { [ -e /run/handy.pid ] && kill "$(cat /run/handy.pid)"; sleep 2; $H wpa_supplicant -B -P /run/handy.pid -i wlan1 -c /run/handy.conf >/dev/null; for _ in $(seq 25); do $H iw wlan1 link | grep -q Connected && break; sleep 2; done; $H ip addr replace 10.42.0.50/24 dev wlan1; $H ip route replace default via 10.42.0.1; sleep 2; }
link; $H iw wlan1 link | head -2
mkdir -p /etc/netns/handy; echo nameserver 10.42.0.1 > /etc/netns/handy/resolv.conf
R=$($H curl -s -m 10 -o /dev/null -w '%{http_code} %{redirect_url}' http://connectivitycheck.gstatic.com/generate_204); say "Anmeldeseite: $R"; [ "$R" = "302 http://10.42.0.1/" ]; ok $? "Handy öffnet das Setup von selbst"
C="$H curl -s -m 15 -b /run/k -c /run/k -H X-Setup:1 -H Content-Type:application/json"
$C -d '{"claim":true}' http://10.42.0.1/api/hello | head -c 200; echo
say "WLAN: $($C -d '{"name":"Gibt es nicht","password":"geheim-geheim"}' http://10.42.0.1/api/wifi)"
sleep 20; for _ in $(seq 50); do nmcli -t -f NAME connection show --active | grep -q raidpool-hotspot && break; sleep 3; done
nmcli -t -f NAME connection show --active | grep -q raidpool-hotspot; ok $? "Nach falschem WLAN kommt der Hotspot zurück"
link; rm -f /run/k; N=$($C -d '{}' http://10.42.0.1/api/hello); echo "$N" | grep -q "nicht gefunden"; ok $? "mit Erklärung"
$C -d '{"claim":true}' http://10.42.0.1/api/hello >/dev/null; $C http://10.42.0.1/api/net | grep -q '"online": false'; ok $? "noch offline"
say kabel; for _ in $(seq 30); do N=$($C http://10.42.0.1/api/net); echo "$N" | grep -q '"online": true' && break; sleep 2; done; say "Netz: $(echo "$N" | head -c 200)"
echo "$N" | grep -q '"online": true.*"lan": true'; ok $? "Kabel nachträglich eingesteckt wird erkannt"
echo "$N" | grep -q '"ap": {'; ok $? "Handy bleibt dabei verbunden"
journalctl -u raidpool-setup --no-pager | tail -12
say ende
