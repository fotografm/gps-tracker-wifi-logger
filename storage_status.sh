#!/usr/bin/env bash
# wifi-logger storage status
# Shows SD card usage and size of all databases that grow over time.
# No external dependencies beyond coreutils and sqlite3.

INSTALL_DIR=/home/user/wifi-logger

# ── Colours ───────────────────────────────────────────────────
BOLD='\033[1m'
DIM='\033[2m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
RESET='\033[0m'

# ── human <bytes> ─────────────────────────────────────────────
# Pure bash: prints e.g. "1.4 GB", "237 MB", "88 KB", "512 B"
human() {
    local b=$1
    if   [ "$b" -ge 1073741824 ]; then
        printf "%d.%d GB" $(( b / 1073741824 )) $(( (b % 1073741824) * 10 / 1073741824 ))
    elif [ "$b" -ge 1048576 ]; then
        printf "%d.%d MB" $(( b / 1048576 )) $(( (b % 1048576) * 10 / 1048576 ))
    elif [ "$b" -ge 1024 ]; then
        printf "%d.%d KB" $(( b / 1024 )) $(( (b % 1024) * 10 / 1024 ))
    else
        printf "%d B" "$b"
    fi
}

# ── bar <pct> <width> ─────────────────────────────────────────
bar() {
    local pct=$1 width=${2:-48}
    local filled=$(( pct * width / 100 ))
    local empty=$(( width - filled ))
    local col="$GREEN"
    [ "$pct" -ge 60 ] && col="$YELLOW"
    [ "$pct" -ge 85 ] && col="$RED"
    printf "${col}"
    local i=0
    while [ $i -lt $filled ]; do printf '█'; i=$(( i + 1 )); done
    printf "${DIM}"
    i=0
    while [ $i -lt $empty ];  do printf '░'; i=$(( i + 1 )); done
    printf "${RESET}"
}

# ── db_info <label> <path> <description> ─────────────────────
db_info() {
    local label="$1" path="$2" desc="$3"
    if [ -f "$path" ]; then
        local bytes
        bytes=$(stat -c%s "$path" 2>/dev/null || echo 0)
        local size
        size=$(human "$bytes")
        local rows=""
        if command -v sqlite3 &>/dev/null; then
            local tbl
            tbl=$(sqlite3 "$path" \
                "SELECT name FROM sqlite_master WHERE type='table' LIMIT 1;" 2>/dev/null || true)
            if [ -n "$tbl" ]; then
                local count
                count=$(sqlite3 "$path" "SELECT COUNT(*) FROM $tbl;" 2>/dev/null || echo "?")
                rows="  (${count} rows in ${tbl})"
            fi
        fi
        printf "  ${CYAN}%-24s${RESET} ${BOLD}%9s${RESET}  ${DIM}%s%s${RESET}\n" \
            "$label" "$size" "$desc" "$rows"
    else
        printf "  ${CYAN}%-24s${RESET}  ${DIM}not yet created   %s${RESET}\n" \
            "$label" "$desc"
    fi
}

# ── dir_size <label> <path> <description> ────────────────────
dir_size() {
    local label="$1" path="$2" desc="$3"
    if [ -d "$path" ]; then
        local size count
        size=$(du -sh "$path" 2>/dev/null | cut -f1)
        count=$(find "$path" -type f 2>/dev/null | wc -l)
        printf "  ${CYAN}%-24s${RESET} ${BOLD}%9s${RESET}  ${DIM}%s · %d files${RESET}\n" \
            "$label" "$size" "$desc" "$count"
    else
        printf "  ${CYAN}%-24s${RESET}  ${DIM}not found         %s${RESET}\n" \
            "$label" "$desc"
    fi
}

# ═════════════════════════════════════════════════════════════
echo ""
echo -e "${BOLD}═══ SD Card${RESET}"
echo ""

read -r total_kb used_kb avail_kb pct_str <<< \
    "$(df -k / | awk 'NR==2 {print $2, $3, $4, $5}')"
pct=${pct_str//%/}
total_b=$(( total_kb * 1024 ))
used_b=$(( used_kb  * 1024 ))
avail_b=$(( avail_kb * 1024 ))

printf "  Total   : ${BOLD}%s${RESET}\n" "$(human $total_b)"
printf "  Used    : ${BOLD}%s${RESET}  (%d%%)\n" "$(human $used_b)" "$pct"
printf "  Free    : ${BOLD}%s${RESET}\n" "$(human $avail_b)"
echo ""
printf "  "
bar "$pct" 48
printf "  %d%%\n" "$pct"
echo ""

# ═════════════════════════════════════════════════════════════
echo -e "${BOLD}═══ WiFi Logger Databases${RESET}"
echo ""
db_info "wifi_logger.db"  "$INSTALL_DIR/db/wifi_logger.db"  "AP sightings and access points"
db_info "gps_history.db"  "$INSTALL_DIR/db/gps_history.db"  "24h satellite history (skyplot/graphs)"
echo ""

# ═════════════════════════════════════════════════════════════
echo -e "${BOLD}═══ Map Tile Cache (MBTiles)${RESET}"
echo ""

TILES_DB="$INSTALL_DIR/tiles/tiles.mbtiles"
if [ -f "$TILES_DB" ]; then
    tile_b=$(stat -c%s "$TILES_DB" 2>/dev/null || echo 0)
    printf "  ${CYAN}%-24s${RESET} ${BOLD}%9s${RESET}  ${DIM}Map tile cache${RESET}\n" \
        "tiles.mbtiles" "$(human $tile_b)"
    if command -v sqlite3 &>/dev/null; then
        tile_total=$(sqlite3 "$TILES_DB" "SELECT COUNT(*) FROM tiles;"          2>/dev/null || echo "?")
        z14=$(sqlite3 "$TILES_DB"        "SELECT COUNT(*) FROM tiles WHERE zoom_level=14;" 2>/dev/null || echo "?")
        z15=$(sqlite3 "$TILES_DB"        "SELECT COUNT(*) FROM tiles WHERE zoom_level=15;" 2>/dev/null || echo "?")
        z16=$(sqlite3 "$TILES_DB"        "SELECT COUNT(*) FROM tiles WHERE zoom_level=16;" 2>/dev/null || echo "?")
        printf "  ${DIM}%-24s  %9s  %s tiles total${RESET}\n" "" "" "$tile_total"
        printf "  ${DIM}%-24s  %9s  zoom 14: %s   zoom 15: %s   zoom 16: %s${RESET}\n" \
            "" "" "$z14" "$z15" "$z16"
    fi
else
    printf "  ${CYAN}%-24s${RESET}  ${DIM}not yet created   Map tile cache${RESET}\n" "tiles.mbtiles"
fi
echo ""

# ═════════════════════════════════════════════════════════════
echo -e "${BOLD}═══ Total wifi-logger footprint${RESET}"
echo ""
dir_size "wifi-logger/"  "$INSTALL_DIR"              "entire install directory"
dir_size "  venv/"       "$INSTALL_DIR/venv"         "Python virtual environment"
dir_size "  static/"     "$INSTALL_DIR/static"       "Leaflet JS/CSS"
dir_size "  db/"         "$INSTALL_DIR/db"           "SQLite databases"
dir_size "  tiles/"      "$INSTALL_DIR/tiles"        "MBTiles map cache"
echo ""

# ═════════════════════════════════════════════════════════════
echo -e "${BOLD}═══ Projected growth rates${RESET}"
echo ""
echo -e "  ${DIM}wifi_logger.db   grows with wardriving  (APs + sightings)"
echo -e "  gps_history.db   ~2–3 MB/day max  (24 h window, auto-pruned)"
echo -e "  tiles.mbtiles    grows on first browse, stable once area is cached"
echo -e "  venv + static    static, does not grow${RESET}"
echo ""
