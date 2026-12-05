#!/usr/bin/env bash

get_iface() {
  local iface
  iface=$(ip route show default 2>/dev/null | awk '/default/ {print $5; exit}')
  if [ -z "$iface" ]; then
    iface=$(ls /sys/class/net 2>/dev/null | grep -E '^wl' | head -n 1)
  fi
  echo "$iface"
}

is_connected() {
  local iface=$1
  [ -z "$iface" ] && return 1
  [ ! -r "/sys/class/net/$iface/operstate" ] && return 1

  local state
  state=$(cat "/sys/class/net/$iface/operstate")
  [ "$state" != "up" ] && return 1

  # Pastikan ada default route aktif (artinya punya gateway/koneksi jaringan)
  ip route show default 2>/dev/null | grep -q "dev $iface"
}

format_speed() {
  local bytes=$1
  if [ "$bytes" -ge 1048576 ]; then
    awk "BEGIN { printf \"%.1f MB/s\", $bytes / 1048576 }"
  elif [ "$bytes" -ge 1024 ]; then
    awk "BEGIN { printf \"%.0f KB/s\", $bytes / 1024 }"
  else
    echo "${bytes} B/s"
  fi
}

get_wifi_icon() {
  local bytes=$1
  if [ "$bytes" -ge 5242880 ]; then
    echo "󰤨"
  elif [ "$bytes" -ge 1048576 ]; then
    echo "󰤥"
  elif [ "$bytes" -ge 102400 ]; then
    echo "󰤢"
  elif [ "$bytes" -gt 0 ]; then
    echo "󰤟"
  else
    echo "󰤯"
  fi
}

get_level_class() {
  local bytes=$1
  if [ "$bytes" -ge 5242880 ]; then
    echo "full"
  elif [ "$bytes" -ge 1048576 ]; then
    echo "high"
  elif [ "$bytes" -ge 102400 ]; then
    echo "mid"
  elif [ "$bytes" -gt 0 ]; then
    echo "low"
  else
    echo "idle"
  fi
}

IFACE=""
RX_FILE=""
PREV_RX=""

while true; do
  CURR_IFACE=$(get_iface)

  if ! is_connected "$CURR_IFACE"; then
    IFACE=""
    RX_FILE=""
    PREV_RX=""
    echo '{"icon":"󰤭","speed":"Offline","level":"offline"}'
    sleep 1
    continue
  fi

  RX_FILE="/sys/class/net/$CURR_IFACE/statistics/rx_bytes"
  if [ ! -r "$RX_FILE" ]; then
    echo '{"icon":"󰤭","speed":"Offline","level":"offline"}'
    sleep 1
    continue
  fi

  # Inisialisasi PREV_RX saat baru connect atau ganti interface
  if [ "$CURR_IFACE" != "$IFACE" ] || [ -z "$PREV_RX" ]; then
    IFACE="$CURR_IFACE"
    PREV_RX=$(cat "$RX_FILE")
    echo '{"icon":"󰤯","speed":"0 B/s","level":"idle"}'
    sleep 1
    continue
  fi

  CURR_RX=$(cat "$RX_FILE")
  DIFF_RX=$((CURR_RX - PREV_RX))
  [ "$DIFF_RX" -lt 0 ] && DIFF_RX=0
  PREV_RX=$CURR_RX

  ICON=$(get_wifi_icon "$DIFF_RX")
  SPEED_STR=$(format_speed "$DIFF_RX")
  LEVEL=$(get_level_class "$DIFF_RX")

  printf '{"icon":"%s","speed":"%s","level":"%s"}\n' "$ICON" "$SPEED_STR" "$LEVEL"
  sleep 1
done
