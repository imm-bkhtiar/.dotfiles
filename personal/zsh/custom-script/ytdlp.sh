#!/bin/env bash

yd() {
  local default_dir="/mnt/windows/Videos/Youtube"
  local firefox_profile="$HOME/.mozilla/firefox/8meu2y15.default-release-1"
  local state_dir="$HOME/.local/share/yt-dlp"
  local log_file="$state_dir/download.log"
  local queue_file="$state_dir/queue.txt"
  local failed_file="$state_dir/failed.txt"

  local mode="video"
  local res="720"
  local url=""
  local custom_dir=""
  local verbose=0
  local from_queue=0

  mkdir -p "$state_dir"
  touch "$log_file" "$queue_file" "$failed_file"

  # Subcommand antrean & log yang berdiri sendiri
  case "${1:-}" in
    -qa|--queue-add)
      shift
      if [[ $# -gt 0 ]]; then
        printf '%s\n' "$@" >> "$queue_file"
        echo "Ditambahkan ke antrean ($# URL)."
      else
        local clip_content=""
        if command -v xclip >/dev/null 2>&1; then
          clip_content="$(xclip -o -selection clipboard 2>/dev/null | sed '/^[[:space:]]*$/d')"
        elif [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-paste >/dev/null 2>&1; then
          clip_content="$(wl-paste 2>/dev/null | sed '/^[[:space:]]*$/d')"
        else
          echo "Berikan URL atau install xclip."
          return 1
        fi

        if [[ -z "$clip_content" ]]; then
          echo "Clipboard kosong."
          return 1
        fi
        printf '%s\n' "$clip_content" >> "$queue_file"
        echo "URL dari clipboard ditambahkan ke antrean."
      fi
      return 0
      ;;
    -qs|--queue-show)
      if [[ -s "$queue_file" ]]; then
        echo "Sisa antrean ($queue_file):"
        nl -ba "$queue_file"
      else
        echo "Antrean kosong."
      fi
      return 0
      ;;
    -l|--log)
      local target_date="${2:-$(date +%Y-%m-%d)}"
      echo "Download tanggal $target_date:"
      if grep -q "^\[$target_date" "$log_file" 2>/dev/null; then
        grep "^\[$target_date" "$log_file" \
          | sed -E "s/^\[$target_date [0-9:]*\] (.*)$/  \1/"
      else
        echo "Belum ada download."
      fi
      return 0
      ;;
    -q|--queue)
      shift
      echo "Menjalankan antrean live dari $queue_file (Ctrl+C untuk berhenti)..."
      while true; do
        local next_url=""
        local tmp_file="${queue_file}.tmp.$$"
        : > "$tmp_file"

        while IFS= read -r line || [[ -n "$line" ]]; do
          local trimmed="${line#"${line%%[![:space:]]*}"}"
          trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
          if [[ -z "$next_url" && -n "$trimmed" && "$trimmed" != \#* ]]; then
            next_url="$trimmed"
          elif [[ -n "$trimmed" ]]; then
            printf '%s\n' "$trimmed" >> "$tmp_file"
          fi
        done < "$queue_file"

        if [[ -z "$next_url" ]]; then
          rm -f "$tmp_file"
          echo "Antrean selesai."
          break
        fi

        echo "Memproses: $next_url"
        if yd --_from-queue "$@" "$next_url"; then
          # Gabungkan sisa antrean lama dengan baris baru yang mungkin di-append saat proses berjalan
          local merged_file="${queue_file}.merged.$$"
          {
            cat "$tmp_file"
            # Ambil baris setelah next_url yang belum ada di tmp_file secara aman via lock/snapshot
          } > "$merged_file" 2>/dev/null || true
          rm -f "$tmp_file" "$merged_file"

          local keep_file="${queue_file}.keep.$$"
          awk -v target="$next_url" '
            !done && $0 == target { done = 1; next }
            { print }
          ' "$queue_file" > "$keep_file" && mv "$keep_file" "$queue_file"
        else
          rm -f "$tmp_file"
          echo "Gagal download: $next_url (dipindah ke $failed_file)"
          printf '%s\n' "$next_url" >> "$failed_file"
          local keep_file="${queue_file}.keep.$$"
          awk -v target="$next_url" '
            !done && $0 == target { done = 1; next }
            { print }
          ' "$queue_file" > "$keep_file" && mv "$keep_file" "$queue_file"
        fi
      done
      return 0
      ;;
  esac

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --_from-queue) from_queue=1; shift ;;
      -a|--audio) mode="audio"; shift ;;
      -p|--playlist) mode="playlist"; shift ;;
      -r|--res)
        [[ -z "${2:-}" ]] && { echo "Flag -r butuh nilai resolusi."; return 1; }
        res="$2"; shift 2
        ;;
      -v|--verbose) verbose=1; shift ;;
      -h|--help)
        cat <<'EOF'
Usage:
  yd [-a|--audio] [-p|--playlist] [-r 1080] [-v] <url> [output_dir]
  yd -q [-a|--audio] [-p|--playlist] [-r 1080]   (jalankan antrean live)
  yd -qa [url...]                                (tambah URL / dari clipboard ke antrean)
  yd -qs                                         (lihat sisa antrean)
  yd -l [YYYY-MM-DD]                             (lihat log harian + path)
EOF
        return 0
        ;;
      -*)
        echo "Opsi tidak dikenal: $1"
        return 1
        ;;
      *)
        if [[ -z "$url" ]]; then
          url="$1"
        else
          custom_dir="$1"
        fi
        shift
        ;;
    esac
  done

  if [[ -z "$url" ]]; then
    echo "URL wajib diisi. Jalankan 'yd -h' untuk bantuan."
    return 1
  fi

  local out_dir="${custom_dir:-$default_dir}"
  mkdir -p "$out_dir" || { echo "Gagal membuat/mengakses folder: $out_dir"; return 1; }

  local now
  now="$(date '+%Y-%m-%d %H:%M')"

  local common_args=(
    --cookies-from-browser "firefox:$firefox_profile"
    --js-runtime node
    --extractor-args "youtube:player_js_variant=tv"
    --windows-filenames
    --no-mtime
    --retries 10
    --fragment-retries 10
    --print-to-file "after_move:[$now] [ %(webpage_url)s ] %(title)s" "$log_file")

  if (( verbose == 0 )); then
    common_args+=(
      --quiet --no-warnings --progress
      --progress-template "download:[%(progress._percent_str)s | %(progress._speed_str)s | ETA %(progress._eta_str)s] %(info.title)s"
    )
  fi

  local -a cmd_args=()
  case "$mode" in
    audio)
      cmd_args=(
        -x --audio-format mp3 --audio-quality 0
        --embed-thumbnail --embed-metadata
        -P "$out_dir"
        -o "%(title)s.%(ext)s"
      )
      ;;
    playlist)
      cmd_args=(
        -S "vcodec:avc,res:${res},ext:mp4"
        --yes-playlist
        --embed-metadata
        -P "$out_dir"
        -o "%(playlist_title)s/%(playlist_index)02d - %(title)s.%(ext)s"
      )
      ;;
    video)
      cmd_args=(
        -S "vcodec:avc,res:${res},ext:mp4"
        --no-playlist
        --embed-metadata
        -P "$out_dir"
        -o "%(title)s.%(ext)s"
      )
      ;;
  esac

  local rc=0
  if (( verbose == 0 )); then
    # Filter baris ekstraksi cookie di stderr; izinkan pipefail/exit status asli yt-dlp
    local prev_pipefail=0
    [[ -o pipefail ]] && prev_pipefail=1
    setopt local_options pipefail
    yt-dlp "${common_args[@]}" "${cmd_args[@]}" "$url" \
      2> >(grep -vE "Extracting cookies|Extracted [0-9]+ cookies|Loading Chrome/Firefox" >&2)
    rc=$?
    (( prev_pipefail == 0 )) && set +o pipefail 2>/dev/null || true
  else
    yt-dlp "${common_args[@]}" "${cmd_args[@]}" "$url"
    rc=$?
  fi

  (( from_queue == 0 )) && echo ""
  return $rc
}




#
#
#
#
#
# function yd() {
#   VIDEO_DOWNLOAD_DIR="/mnt/windows/Videos/Youtube/"
#
#   if [[ $2 != "" ]]; then
#      yt-dlp \
#     -S "vcodec:avc,res:720,ext:mp4" \
#     --cookies-from-browser "firefox:$HOME/.mozilla/firefox/8meu2y15.default-release-1" \
#     --js-runtime node \
#     --extractor-args "youtube:player_js_variant=tv" \
#     -o "$2%(title)s.%(ext)s" \
#     "$1"
#
#      return 0
#   fi
#      yt-dlp \
#     -S "vcodec:avc,res:720,ext:mp4" \
#     --cookies-from-browser "firefox:$HOME/.mozilla/firefox/8meu2y15.default-release-1" \
#     --js-runtime node \
#     --extractor-args "youtube:player_js_variant=tv" \
#     -o "$VIDEO_DOWNLOAD_DIR%(title)s.%(ext)s" \
#     "$1"
#   # yt-dlp -S vcodec:avc,res:720,ext:mp4 $1 --cookies-from-browser firefox:$HOME/.mozilla/firefox/ --js-runtime node -o "$HOME/Videos/Youtube/%(title)s.%(ext)s"
# }
