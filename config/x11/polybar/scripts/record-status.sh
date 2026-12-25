#!/bin/bash

check_pid() {
    [[ -f "$1" ]] && kill -0 "$(cat "$1")" 2>/dev/null
}

if check_pid /tmp/recpid; then
    REC="%{F#98c379} REC%{F-}"
    if check_pid /tmp/aupid; then
      MIC="%{F#98c379}󰍬 MIC%{F-}"
    else
      MIC="%{F#e06c75}󰍭 MIC%{F-}"
    fi

    if check_pid /tmp/campid; then
      CAM="%{F#98c379}󰖠 CAM%{F-}"
    else
      CAM="%{F#e06c75}󱜷 CAM%{F-}"
    fi

    echo "| $REC  $MIC  $CAM |"
else
    REC=""
    echo "$REC  $MIC  $CAM"
fi


