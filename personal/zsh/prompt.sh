#!/bin/env bash
# ╭─────────────────────────────────────────╮
# │ NORD DARK ZSH PROMPT                    │
# ╰─────────────────────────────────────────╯
setopt PROMPT_SUBST

# Ambil nama parent partisi / mount point dari $PWD
_prompt_partition() {
  local mp
  # Gunakan findmnt (standar Linux) untuk cari mount point dari $PWD
  mp=$(findmnt -no TARGET -T "$PWD" 2>/dev/null)
  if [[ -z "$mp" || "$mp" == "/" ]]; then
    print -n "/"
  elif [[ "$mp" == "/home" ]]; then
    print -n "home"
  else
    print -n "${mp:t}"
  fi
}

# Ambil git branch & status (menggunakan icon dari daftar kamu)
_prompt_git() {
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    # Kalau bukan repo git, langsung tutup segmen folder (#2E3440) dengan round_right
    print -n "%k%F{#2E3440}%f"
    return
  }

  local branch status_str=""
  branch=$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)
  [[ -z "$branch" ]] && {
    print -n "%k%F{#2E3440}%f"
    return
  }

  local porcelain
  porcelain=$(git status --porcelain 2>/dev/null)

  # Staged (✚)
  if echo "$porcelain" | grep -qE '^[MADRC]'; then
    status_str+=" %F{#A3BE8C}✚%f"
  fi
  # Unstaged/Modified ()
  if echo "$porcelain" | grep -qE '^.[MD]'; then
    status_str+=" %F{#EBCB8B}%f"
  fi
  # Untracked ()
  if echo "$porcelain" | grep -qE '^\?\?'; then
    status_str+=" %F{#BF616A}%f"
  fi

  # Transisi mulus dari #2E3440 (folder) -> #3B4252 (git) lalu tutup pakai 
  print -n "%K{#3B4252}%F{#2E3440}%f %F{#EBCB8B} ${branch}%f${status_str} %k%F{#3B4252}%f"
}

# Warna dasar Nord Dark:
# #2E3440 (bg0), #3B4252 (bg1), #434C5E (bg2), #4C566A (bg3)
# #81A1C1 (frost blue), #88C0D0 (cyan), #A3BE8C (green), #EBCB8B (yellow), #BF616A (red), #ECEFF4 (white)

PROMPT=$'%F{#4C566A}╭─%f %F{#434C5E}%f%K{#434C5E}%F{#ECEFF4} %n %K{#3B4252}%F{#434C5E}%f %F{#81A1C1}󰒋 $(_prompt_partition) %K{#2E3440}%F{#3B4252}%f %F{#88C0D0} %2~ $(_prompt_git)\n%F{#4C566A}╰─%f %(?.%F{#A3BE8C}.%F{#BF616A})❯%f '

