# Created by newuser for 5.9
# Default Settings export ZSH="/home/immbkhtiar/.oh-my-zsh"
# source $ZSH/oh-my-zsh.sh
export ZSH="/home/immbkhtiar/.oh-my-zsh"
ENABLE_CORRECTION="true"
zstyle ":completion:*" matcher-list "m:{a-zA-Z}={A-Za-z}"

# ZSH_THEME="robbyrussell"

# ZSH Plugins
plugins=(
  git
  zsh-syntax-highlighting
  zsh-autosuggestions
  # emoji
  # qrcode
  # zsh-vi-mode
)

source $ZSH/oh-my-zsh.sh

unsetopt correct
unsetopt correct_all

# bun completions
[ -s "/home/immbkhtiar/.bun/_bun" ] && source "/home/immbkhtiar/.bun/_bun"

export BUN_INSTALL="/home/immbkhtiar/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"
export PATH="$PATH:/usr/local/bin:/usr/bin:/bin:/usr/local/games:/usr/games"
export PATH="$PATH:/home/immbkhtiar/build/nvim-linux-x86_64/bin"
export PATH="$PATH:/usr/sbin"
export PATH="$PATH:/home/immbkhtiar/.local/bin"
export PATH="$PATH:/home/immbkhtiar/.local/kitty.app/bin"
export PATH="$PATH:/home/immbkhtiar/.local/go/bin"
export PATH="$PATH:/home/immbkhtiar/.cargo/bin"
export PATH="$PATH:/home/immbkhtiar/.dotnet/"
export NVM_DIR="/home/immbkhtiar/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"

export PKG_CONFIG_PATH=":/usr/lib/x86_64-linux-gnu/pkgconfig"


normal="%f%k"                     # reset warna
white="%F{white}"                 # putih
clock="%F{#475055}"               # RGB 205,215,155
dir="%F{#E9AD6B}"                # RGB 230,180,90
git="%F{#4D758E}"                 # RGB 90,230,195
user="%F{#424334}"

function get_git_branch() {
  if [ -d ".git" ]; then
    git branch --show-current 2>/dev/null
  else
    echo ""
  fi
}

function is_root(){
  if [[ $EUID == 0 ]]; then
    echo "root"
  else
    echo "user"
  fi
}

# setopt PROMPT_SUBST
# PS1="${user}  \$(is_root) ${white}:: ${dir}  %2~/ ${white}:: ${git} \$(get_git_branch) ${normal}> "
source /home/immbkhtiar/.dotfiles/personal/zsh/prompt.sh

# Custom Function
source /home/immbkhtiar/.dotfiles/personal/zsh/custom-script.sh
source /home/immbkhtiar/.dotfiles/personal/zsh/custom-alias.sh
source /home/immbkhtiar/.dotfiles/personal/zsh/z-master/z.sh
