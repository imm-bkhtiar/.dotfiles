# ╭─────────────────────────────────────────╮
# │ NORD DARK ZSH PROMPT (MODULAR)          │
# ╰─────────────────────────────────────────╯

export VIRTUAL_ENV_DISABLE_PROMPT=1
setopt PROMPT_SUBST

_prompt_user() {
  if [[ $EUID -eq 0 ]]; then
    print -n "%F{#434C5E}%f%K{#434C5E}%F{#BF616A} root %f"
  else
    print -n "%F{#434C5E}%f%K{#434C5E}%F{#ECEFF4} user %f"
  fi
}

_prompt_partition() {
  local mp
  mp=$(findmnt -no TARGET -T "$PWD" 2>/dev/null)

  if [[ -z "$mp" || "$mp" == "/" ]]; then
    mp="/"
  elif [[ "$mp" == "/home" ]]; then
    mp="home"
  else
    mp="${mp:t}"
  fi

  print -n "%K{#3B4252}%F{#434C5E}%f %F{#81A1C1}󰒋 ${mp} %f"
}

_prompt_path() {
  print -n "%K{#2E3440}%F{#3B4252}%f %F{#88C0D0} %2~ %f"
}

_prompt_git() {
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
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

  if echo "$porcelain" | grep -qE '^[MADRC]'; then
    status_str+=" %F{#A3BE8C}✚%f"
  fi
  if echo "$porcelain" | grep -qE '^.[MD]'; then
    status_str+=" %F{#EBCB8B}%f"
  fi
  if echo "$porcelain" | grep -qE '^\?\?'; then
    status_str+=" %F{#BF616A}%f"
  fi

  print -n "%K{#3B4252}%F{#2E3440}%f %F{#EBCB8B} ${branch}%f${status_str} %k%F{#3B4252}%f"
}

_prompt_symbol() {
  print -n $'\n%F{#4C566A}╰─%f %(?.%F{#A3BE8C}.%F{#BF616A})❯%f '
}

_prompt_venv() {
  [[ -n "${VIRTUAL_ENV:-}" ]] || return
  local venv_name="${VIRTUAL_ENV:t}"
  print -n "%F{#4C566A}%f%K{#434C5E}%F{#A3BE8C} ${venv_name} %f"
}

_prompt_user() {
  local sep="%F{#434C5E}%f"
  [[ -n "${VIRTUAL_ENV:-}" ]] && sep="%K{#434C5E}%F{#3B4252}%f"

  if [[ $EUID -eq 0 ]]; then
    print -n "${sep}%K{#434C5E}%F{#BF616A} root %f"
  else
    print -n "${sep}%K{#434C5E}%F{#ECEFF4} user %f"
  fi
}

PROMPT='%F{#4C566A}╭─%f $(_prompt_venv)$(_prompt_user)$(_prompt_partition)$(_prompt_path)$(_prompt_git)$(_prompt_symbol)'
