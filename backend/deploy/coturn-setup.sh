#!/usr/bin/env bash
# Sets up the TURN relay (coturn) for Jhamgat voice calls on 172.16.56.111. Run with sudo on the server.
# Public address 103.198.9.103 must forward UDP+TCP 3478 and UDP 49160-49200 to this machine (same port numbers).
# Writes TURN_URLS and TURN_SECRET into /opt/tomcat/bin/setenv.sh (never printed); restart Tomcat afterwards.
set -euo pipefail
PUBLIC_IP=${PUBLIC_IP:-103.198.9.103}
PRIVATE_IP=${PRIVATE_IP:-172.16.56.111}
apt-get install -y coturn
SECRET=$(openssl rand -hex 32)
install -m 640 -o root -g turnserver /dev/null /etc/turnserver.conf
cat > /etc/turnserver.conf <<CONF
# Jhamgat voice-call relay. Credentials are short-lived HMACs made by the API (app.calls.turn-secret).
listening-port=3478
listening-ip=${PRIVATE_IP}
relay-ip=${PRIVATE_IP}
external-ip=${PUBLIC_IP}/${PRIVATE_IP}
min-port=49160
max-port=49200
use-auth-secret
static-auth-secret=${SECRET}
realm=jhamgat
fingerprint
no-tls
no-dtls
no-cli
no-multicast-peers
total-quota=60
stale-nonce=600
# Never relay into private networks (the office LAN, the server itself): only phone-to-phone audio.
denied-peer-ip=0.0.0.0-0.255.255.255
denied-peer-ip=10.0.0.0-10.255.255.255
denied-peer-ip=100.64.0.0-100.127.255.255
denied-peer-ip=127.0.0.0-127.255.255.255
denied-peer-ip=169.254.0.0-169.254.255.255
denied-peer-ip=172.16.0.0-172.31.255.255
denied-peer-ip=192.168.0.0-192.168.255.255
log-file=/var/log/turnserver/turn.log
simple-log
CONF
mkdir -p /var/log/turnserver && chown turnserver:turnserver /var/log/turnserver
sed -i 's/^#\?TURNSERVER_ENABLED=.*/TURNSERVER_ENABLED=1/' /etc/default/coturn 2>/dev/null || true
ufw allow 3478/udp
ufw allow 3478/tcp
ufw allow 49160:49200/udp
systemctl enable --now coturn
systemctl restart coturn
SETENV=/opt/tomcat/bin/setenv.sh
sed -i '/^export TURN_URLS=/d; /^export TURN_SECRET=/d' "$SETENV"
{
  echo "export TURN_URLS='turn:${PUBLIC_IP}:3478?transport=udp,turn:${PUBLIC_IP}:3478?transport=tcp'"
  echo "export TURN_SECRET='${SECRET}'"
} >> "$SETENV"
echo "coturn is running; TURN settings written to $SETENV. Restart Tomcat to pick them up."
