#!/bin/bash

# Ambil semua window di scratchpad dalam format: "ID | [Class] Judul Window"
list=$(i3-msg -t get_tree | jq -r '
  .. | select(.name? == "__i3_scratch") |
  .floating_nodes[]? |
  .nodes[]? |
  "\(.id) | [\(.window_properties.class // "App")] \(.name)"
')

# Kalau scratchpad kosong, keluar saja
if [ -z "$list" ]; then
    exit 0
fi

# Tampilkan daftar pakai Rofi (atau ganti dmenu kalau tidak pakai rofi)
selected=$(echo "$list" | rofi -dmenu -i -p "Scratchpad" -theme $HOME/.config/rofi/config_flat.rasi)

# Jika user memilih salah satu (tidak tekan Esc)
if [ -n "$selected" ]; then
    # Ambil ID window-nya (angka sebelum tanda |)
    win_id=$(echo "$selected" | awk -F ' | ' '{print $1}')
    
    # Munculkan window spesifik tersebut, lalu ubah jadi tiling
    i3-msg "[con_id=$win_id] scratchpad show" > /dev/null
fi
