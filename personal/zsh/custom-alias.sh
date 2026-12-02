#!/bin/zsh

export _Z_CMD="j"

#ls settings
eval "$(dircolors -b $HOME/.dircolors)"
alias la="ls -hla"
alias ls="ls --color=auto"
alias ll="ls -shl"

# Alias Section
alias codir="cd $HOME/BAKHTIAR/source-code/ && cd $1"
alias tuton="cd /mnt/windows/immbkhtiar/Documents/UT/"
alias app="cd $HOME/BAKHTIAR/Apps/portable/"
alias update="sudo apt update && sudo apt upgrade"
alias shutdown="systemctl poweroff"
alias reboot="systemctl reboot"
alias logout="i3-msg exit"
alias scrcpy="scrcpy --video-encoder=OMX.google.h264.encoder"
alias todo=$HOME/.dotfiles/personal/zsh/todo.js
alias hfirefox="firefox -P Heanux9503 --class=FirefoxHack"
