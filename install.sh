#!/usr/bin/env bash
# wifi-logger install.sh
# Run as root on the Pi (Pi OS Bookworm Lite 32-bit)
#
# All wifi-logger files (flat layout) must be in the same directory as
# this script.  Typical usage:
#   On h510:  scp /home/user/raspi50/*.* user@raspi50:~
#   On raspi: sudo bash ~/install.sh

set -euo pipefail

# ── Configuration ─────────────────────────────────────────────────────────────
INSTALL_DIR=/home/user/wifi-logger
APP_USER=user
GPS_DEVICE=/dev/ttyACM0
LEAFLET_VER=1.9.4
HOTSPOT_IFACE=wlan0
HOTSPOT_IP=10.42.0.1
HOTSPOT_SUBNET=10.42.0.0/24
HOTSPOT_DHCP_START=10.42.0.10
HOTSPOT_DHCP_END=10.42.0.50
HOTSPOT_PASS=reticulum
HOTSPOT_CHANNEL=6

# ── Root check ────────────────────────────────────────────────────────────────
if [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: run as root:  sudo bash install.sh" >&2
    exit 1
fi

# ── Source directory ──────────────────────────────────────────────────────────
SRC_DIR="$(dirname "$(realpath "$0")")"
DEVICE_HOSTNAME=$(hostname)

echo "=== wifi-logger installer ==="
echo "Source dir  : $SRC_DIR"
echo "Install dir : $INSTALL_DIR"
echo "Hostname    : $DEVICE_HOSTNAME"
echo "GPS device  : $GPS_DEVICE"
echo "Hotspot     : SSID=$DEVICE_HOSTNAME  pass=$HOTSPOT_PASS  IP=$HOTSPOT_IP"
echo ""

# ── Verify required source files ──────────────────────────────────────────────
REQUIRED_FILES=(
    config.py db_setup.py gps_reader.py scanner.py
    web.py gps_web.py landing.py requirements.txt
    index.html gps.html landing.html
    wifi-logger-scanner.service wifi-logger-web.service
    wifi-logger-gps-web.service wifi-logger-landing.service
)
MISSING=0
for f in "${REQUIRED_FILES[@]}"; do
    if [ ! -f "$SRC_DIR/$f" ]; then
        echo "ERROR: missing source file: $SRC_DIR/$f" >&2
        MISSING=1
    fi
done
if [ "$MISSING" -eq 1 ]; then
    echo "" >&2
    echo "Please scp all wifi-logger files to the same directory as install.sh." >&2
    exit 1
fi
echo "All source files present."
echo ""

# ── 1. System packages ────────────────────────────────────────────────────────
echo "--- Installing system packages ---"
apt-get update -qq
apt-get install -y \
    python3 python3-venv \
    python3-gps gpsd gpsd-clients \
    iw wireless-tools \
    libpcap-dev \
    hostapd dnsmasq \
    curl

# ── 2. Wireless interfaces ────────────────────────────────────────────────────
echo ""
echo "--- Wireless interfaces ---"
iw dev || true
echo ""
echo "NOTE: AC1300 (MT7612U) should appear as wlan1."
echo "      If different, edit WIFI_IFACE in $INSTALL_DIR/config.py"
echo ""

# ── 3. Configure gpsd ─────────────────────────────────────────────────────────
echo "--- Configuring gpsd ---"
cat > /etc/default/gpsd << GPSD_EOF
DEVICES="$GPS_DEVICE"
GPSD_OPTIONS="-n -s 115200"
START_DAEMON="true"
USBAUTO="false"
GPSD_EOF
systemctl enable gpsd
systemctl restart gpsd || true
echo "gpsd configured"

# ── 4. Create directory structure ─────────────────────────────────────────────
echo "--- Creating directories ---"
mkdir -p "$INSTALL_DIR"/{db,tiles,static,templates,systemd}
chown -R "$APP_USER":"$APP_USER" "$INSTALL_DIR"

# ── 5. Copy source files ───────────────────────────────────────────────────────
echo "--- Copying source files ---"
for f in config.py db_setup.py gps_reader.py scanner.py web.py gps_web.py landing.py requirements.txt; do
    cp "$SRC_DIR/$f" "$INSTALL_DIR/$f"
done
cp "$SRC_DIR/index.html"                    "$INSTALL_DIR/templates/index.html"
cp "$SRC_DIR/gps.html"                      "$INSTALL_DIR/templates/gps.html"
cp "$SRC_DIR/landing.html"                  "$INSTALL_DIR/templates/landing.html"
cp "$SRC_DIR/wifi-logger-scanner.service"   "$INSTALL_DIR/systemd/"
cp "$SRC_DIR/wifi-logger-web.service"       "$INSTALL_DIR/systemd/"
cp "$SRC_DIR/wifi-logger-gps-web.service"   "$INSTALL_DIR/systemd/"
cp "$SRC_DIR/wifi-logger-landing.service"   "$INSTALL_DIR/systemd/"
chown -R "$APP_USER":"$APP_USER" "$INSTALL_DIR"
echo "Files copied"

# ── 6. Python venv ────────────────────────────────────────────────────────────
echo "--- Creating Python venv ---"
sudo -u "$APP_USER" python3 -m venv --system-site-packages "$INSTALL_DIR/venv"
sudo -u "$APP_USER" "$INSTALL_DIR/venv/bin/pip" install --upgrade pip -q
sudo -u "$APP_USER" "$INSTALL_DIR/venv/bin/pip" install \
    "flask>=3.0.0" \
    "scapy>=2.5.0" \
    "requests>=2.31.0" \
    -q
echo "venv ready"

# ── 7. Download Leaflet ───────────────────────────────────────────────────────
echo "--- Downloading Leaflet $LEAFLET_VER ---"
BASE_URL="https://unpkg.com/leaflet@${LEAFLET_VER}/dist"
sudo -u "$APP_USER" curl -sSL "$BASE_URL/leaflet.css"               -o "$INSTALL_DIR/static/leaflet.css"
sudo -u "$APP_USER" curl -sSL "$BASE_URL/leaflet.js"                -o "$INSTALL_DIR/static/leaflet.js"
sudo -u "$APP_USER" curl -sSL "$BASE_URL/images/marker-icon.png"    -o "$INSTALL_DIR/static/marker-icon.png"
sudo -u "$APP_USER" curl -sSL "$BASE_URL/images/marker-icon-2x.png" -o "$INSTALL_DIR/static/marker-icon-2x.png"
sudo -u "$APP_USER" curl -sSL "$BASE_URL/images/marker-shadow.png"  -o "$INSTALL_DIR/static/marker-shadow.png"
echo "Leaflet downloaded"

# ── 8. Initialise database ────────────────────────────────────────────────────
echo "--- Initialising database ---"
sudo -u "$APP_USER" "$INSTALL_DIR/venv/bin/python3" "$INSTALL_DIR/db_setup.py"

# ── 9. Install systemd services ───────────────────────────────────────────────
echo "--- Installing systemd services ---"
cp "$INSTALL_DIR/systemd/wifi-logger-scanner.service"  /etc/systemd/system/
cp "$INSTALL_DIR/systemd/wifi-logger-web.service"      /etc/systemd/system/
cp "$INSTALL_DIR/systemd/wifi-logger-gps-web.service"  /etc/systemd/system/
cp "$INSTALL_DIR/systemd/wifi-logger-landing.service"  /etc/systemd/system/

# gpsd override — delay to let USB settle
mkdir -p /etc/systemd/system/gpsd.service.d
cat > /etc/systemd/system/gpsd.service.d/override.conf << 'OVR_EOF'
[Service]
ExecStartPre=/bin/sleep 10
OVR_EOF

systemctl daemon-reload
systemctl enable wifi-logger-scanner wifi-logger-web wifi-logger-gps-web wifi-logger-landing
echo "Services installed and enabled"

# ── 10. Hotspot setup ─────────────────────────────────────────────────────────
echo "--- Configuring WiFi hotspot on $HOTSPOT_IFACE ---"

# Static IP for wlan0 via dhcpcd
if ! grep -q "interface $HOTSPOT_IFACE" /etc/dhcpcd.conf 2>/dev/null; then
    cat >> /etc/dhcpcd.conf << DHCP_EOF

interface $HOTSPOT_IFACE
    static ip_address=$HOTSPOT_IP/24
    nohook wpa_supplicant
DHCP_EOF
    echo "dhcpcd: static IP added for $HOTSPOT_IFACE"
else
    echo "dhcpcd: $HOTSPOT_IFACE entry already present — skipping"
fi

# hostapd config — SSID uses device hostname
cat > /etc/hostapd/hostapd.conf << HOSTAPD_EOF
interface=$HOTSPOT_IFACE
driver=nl80211
ssid=$DEVICE_HOSTNAME
hw_mode=g
channel=$HOTSPOT_CHANNEL
wmm_enabled=0
macaddr_acl=0
auth_algs=1
ignore_broadcast_ssid=0
wpa=2
wpa_passphrase=$HOTSPOT_PASS
wpa_key_mgmt=WPA-PSK
wpa_pairwise=CCMP
rsn_pairwise=CCMP
HOSTAPD_EOF

# Tell hostapd daemon where its config lives
if grep -q '^#DAEMON_CONF' /etc/default/hostapd 2>/dev/null; then
    sed -i 's|^#DAEMON_CONF=.*|DAEMON_CONF="/etc/hostapd/hostapd.conf"|' /etc/default/hostapd
elif ! grep -q '^DAEMON_CONF' /etc/default/hostapd 2>/dev/null; then
    echo 'DAEMON_CONF="/etc/hostapd/hostapd.conf"' >> /etc/default/hostapd
fi

# dnsmasq — back up existing config, write ours
if [ -f /etc/dnsmasq.conf ] && [ ! -f /etc/dnsmasq.conf.orig ]; then
    mv /etc/dnsmasq.conf /etc/dnsmasq.conf.orig
fi
cat > /etc/dnsmasq.conf << DNSMASQ_EOF
interface=$HOTSPOT_IFACE
bind-interfaces
dhcp-range=$HOTSPOT_DHCP_START,$HOTSPOT_DHCP_END,255.255.255.0,24h
dhcp-option=3,$HOTSPOT_IP
dhcp-option=6,$HOTSPOT_IP
DNSMASQ_EOF

systemctl unmask hostapd 2>/dev/null || true
systemctl enable hostapd dnsmasq
echo "Hotspot configured — SSID: $DEVICE_HOSTNAME  pass: $HOTSPOT_PASS"

# ── 11. Sudoers for web shutdown ──────────────────────────────────────────────
echo "--- Installing sudoers for shutdown ---"
cat > /etc/sudoers.d/010-wifi-logger-shutdown << 'SUDO_EOF'
user ALL=(ALL) NOPASSWD: /sbin/reboot, /sbin/shutdown
SUDO_EOF
chmod 440 /etc/sudoers.d/010-wifi-logger-shutdown
visudo -c && echo "sudoers OK" || echo "WARNING: sudoers check failed"

# ── 12. Start all services ────────────────────────────────────────────────────
echo "--- Starting services ---"
systemctl start gpsd                  || true
sleep 2
systemctl start wifi-logger-scanner   || true
sleep 3
systemctl start wifi-logger-web       || true
sleep 1
systemctl start wifi-logger-gps-web   || true
sleep 1
systemctl start wifi-logger-landing   || true
sleep 2
systemctl restart hostapd             || true
systemctl restart dnsmasq             || true

# ── 13. Summary ───────────────────────────────────────────────────────────────
echo ""
echo "=== Install complete ==="
echo ""
echo "Service status:"
for svc in gpsd wifi-logger-scanner wifi-logger-web wifi-logger-gps-web wifi-logger-landing hostapd dnsmasq; do
    state=$(systemctl is-active "$svc" 2>/dev/null || echo "unknown")
    if [ "$state" = "active" ]; then
        printf "  %-30s running\n" "$svc"
    else
        printf "  %-30s FAILED (journalctl -u %s)\n" "$svc" "$svc"
    fi
done

PRIMARY_IP=$(hostname -I | awk '{print $1}')
echo ""
echo "Web interfaces:"
echo "  Landing page  : http://$PRIMARY_IP"
echo "  WiFi Logger   : http://$PRIMARY_IP:8091"
echo "  GPS Dashboard : http://$PRIMARY_IP:8092"
echo ""
echo "Hotspot:"
echo "  SSID     : $DEVICE_HOSTNAME"
echo "  Password : $HOTSPOT_PASS"
echo "  Gateway  : $HOTSPOT_IP (landing page at http://$HOTSPOT_IP)"
echo ""
echo "Useful commands:"
echo "  journalctl -fu wifi-logger-scanner"
echo "  journalctl -fu wifi-logger-web"
echo "  journalctl -fu wifi-logger-gps-web"
echo "  journalctl -fu wifi-logger-landing"
echo "  cgps -s   (GPS status)"
