#!/usr/bin/zsh

# Terminate already running bar instances
killall -q polybar
killall -q eww-x11

# Wait until the processes have been shut down
while pgrep -u $UID -x $1 >/dev/null; do
  sleep 1; 
done

cacheFileState=$HOME/.cache/polybarState
if [[ ! -f $cacheFileState ]]; then
  touch $cacheFileState
  printf "mode=default\npowerBtn=false" > $cacheFileState
fi

# Launch polybar
if [[ $1 == "eww" ]]; then
  eww-x11 daemon
  eww-x11 open bar &
else
  polybar &
  sleep 0.2
  $HOME/.config/i3/polybarStateCheck.sh
fi

