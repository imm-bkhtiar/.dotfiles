#!/usr/bin/env bash

SINK="@DEFAULT_SINK@"

get_vol_icon() {
  local vol=$1
  local muted=$2

  if [ "$muted" = "yes" ] || [ "$vol" -eq 0 ]; then
    echo "󰖁" # Muted / 0%
  elif [ "$vol" -lt 15 ]; then
    echo "󰕿" # Volume rendah
  elif [ "$vol" -lt 50 ]; then
    echo "󰖀" # Volume sedang
  elif [ "$vol" -lt 101 ]; then
    echo "󰕾" # Volume tinggi
  fi
}

output_volume() {
  local muted vol icon class_name

  muted=$(pactl get-sink-mute "$SINK" 2>/dev/null | awk '{print $2}')
  # Ambil persentase dari sink default (baris pertama yang punya %)
  vol=$(pactl get-sink-volume "$SINK" 2>/dev/null | awk -F'/' 'NR==1 {gsub(/[^0-9]/, "", $2); print $2; exit}')

  [ -z "$vol" ] && vol=0
  [ -z "$muted" ] && muted="no"

  icon=$(get_vol_icon "$vol" "$muted")

  if [ "$muted" = "yes" ]; then
    class_name="muted"
  else
    class_name="normal"
  fi

  printf '{"icon":"%s","vol":%d,"muted":%s,"class":"%s"}\n' \
    "$icon" "$vol" "$( [ "$muted" = "yes" ] && echo true || echo false )" "$class_name"
}

# Tampilkan nilai awal saat script pertama kali jalan
output_volume

# Dengarkan perubahan sink/server dari pactl
pactl subscribe 2>/dev/null | while read -r line; do
  if echo "$line" | grep -qE "Event 'change' on (sink|server)"; then
    output_volume
  fi
done
