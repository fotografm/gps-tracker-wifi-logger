#!/usr/bin/env python3
"""
wifi-logger: database initialisation
Creates wifi_logger.db with WAL mode, access_points and sightings tables,
and useful indexes.  Safe to re-run — all statements use IF NOT EXISTS.
"""

import os
import sqlite3
import sys

sys.path.insert(0, os.path.dirname(__file__))
from config import DB_PATH


def init_db() -> None:
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    conn = sqlite3.connect(DB_PATH)
    conn.execute('PRAGMA journal_mode=WAL')

    conn.executescript('''
        -- One row per unique BSSID encountered
        CREATE TABLE IF NOT EXISTS access_points (
            bssid        TEXT PRIMARY KEY,      -- e.g. aa:bb:cc:dd:ee:ff
            ssid         TEXT,                  -- empty string = hidden network
            encryption   TEXT,                  -- OPEN / WEP / WPA / WPA2 / WPA3 / WPA/WPA2
            capabilities TEXT,                  -- raw Scapy cap flags string
            first_seen   TEXT NOT NULL,         -- ISO-8601 UTC
            last_seen    TEXT NOT NULL          -- ISO-8601 UTC
        );

        -- One row per throttled sighting (max 1 per BSSID per 30 s, or on GPS movement)
        CREATE TABLE IF NOT EXISTS sightings (
            id             INTEGER PRIMARY KEY AUTOINCREMENT,
            bssid          TEXT    NOT NULL REFERENCES access_points(bssid),
            signal_dbm     INTEGER,             -- NULL if RadioTap doesn't report it
            channel        INTEGER,
            frequency_mhz  INTEGER,
            latitude       REAL,               -- NULL when no GPS fix
            longitude      REAL,
            altitude_m     REAL,
            gps_fix        INTEGER NOT NULL DEFAULT 0,   -- 0 = no fix, 1 = fix
            timestamp      TEXT    NOT NULL     -- ISO-8601 UTC
        );

        CREATE INDEX IF NOT EXISTS idx_sightings_bssid
            ON sightings(bssid);
        CREATE INDEX IF NOT EXISTS idx_sightings_timestamp
            ON sightings(timestamp DESC);
        CREATE INDEX IF NOT EXISTS idx_sightings_latlon
            ON sightings(latitude, longitude)
            WHERE latitude IS NOT NULL;
    ''')

    conn.commit()
    conn.close()
    print(f'Database ready: {DB_PATH}')


if __name__ == '__main__':
    init_db()
