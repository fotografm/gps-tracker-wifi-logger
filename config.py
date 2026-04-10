"""
wifi-logger — shared configuration
Edit WIFI_IFACE to match your AC1300 adapter if it differs from wlan1.
Run: iw dev    to see all wireless interfaces.
"""

import os

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

# ── Hardware ───────────────────────────────────────────────────────────────────
WIFI_IFACE      = 'wlan1'          # MT7612U AC1300 adapter (set to monitor mode by service)

# ── Paths ──────────────────────────────────────────────────────────────────────
DB_PATH         = os.path.join(BASE_DIR, 'db', 'wifi_logger.db')
TILES_DB_PATH   = os.path.join(BASE_DIR, 'tiles', 'tiles.mbtiles')

# ── GPS (gpsd) ────────────────────────────────────────────────────────────────
GPS_HOST        = '127.0.0.1'
GPS_PORT        = 2947

# ── Web server ports ──────────────────────────────────────────────────────────
LANDING_PORT    = 80          # Landing / start page
WEB_HOST        = '0.0.0.0'
WEB_PORT        = 8091        # WiFi AP logger + map
GPS_WEB_PORT    = 8092        # GPS dashboard (satellite display)

# ── Scanner behaviour ─────────────────────────────────────────────────────────
CHANNEL_DWELL     = 0.3     # seconds to dwell on each channel before hopping
SIGHTING_INTERVAL = 30      # min seconds between DB sightings for the same BSSID
SIGHTING_DISTANCE = 0.0001  # min degrees movement (~10 m) to force a new sighting

# EU 2.4 GHz channels (1-13) + EU 5 GHz channels (ETSI, incl. DFS)
CHANNELS_24 = list(range(1, 14))
CHANNELS_50 = [36, 40, 44, 48, 52, 56, 60, 64,
               100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140,
               149, 153, 157, 161, 165]
ALL_CHANNELS = CHANNELS_24 + CHANNELS_50

# ── Tile caching ──────────────────────────────────────────────────────────────
OSM_TILE_URL     = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'
OSM_USER_AGENT   = 'wifi-logger/1.0 (private use; Raspberry Pi scanner)'
CACHE_RADIUS_KM  = 5.0
CACHE_ZOOM_MIN   = 8
CACHE_ZOOM_MAX   = 16
TILE_RATE_LIMIT  = 0.15     # seconds between OSM requests
ONLINE_CHECK_TTL = 30       # seconds to cache the online/offline status

# ── Hotspot ───────────────────────────────────────────────────────────────────
HOTSPOT_IFACE   = 'wlan0'
HOTSPOT_SUBNET  = '10.42.0.0/24'
HOTSPOT_IP      = '10.42.0.1'
