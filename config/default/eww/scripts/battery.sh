#!/bin/bash

BAT=$(ls /sys/class/power_supply/ | grep BAT | head -n 1)
ICON_DIR="$HOME/.config/eww/images"

ANIM_FRAMES=(
    "$ICON_DIR/bat-20.svg"
    "$ICON_DIR/bat-40.svg"
    "$ICON_DIR/bat-60.svg"
    "$ICON_DIR/bat-80.svg"
    "$ICON_DIR/bat-100.svg"
)

if [ "$1" == "icon" ]; then
    idx=0
    while true; do
        CAPACITY=$(cat /sys/class/power_supply/$BAT/capacity)
        STATUS=$(cat /sys/class/power_supply/$BAT/status)

        if [ "$STATUS" == "Charging" ]; then
            echo "${ANIM_FRAMES[$idx]}"
            idx=$(( (idx + 1) % ${#ANIM_FRAMES[@]} ))
            sleep 0.5
        else
            idx=0
            if [ "$CAPACITY" -ge 100 ]; then
                echo "$ICON_DIR/bat-100.svg"
            elif [ "$CAPACITY" -ge 80 ]; then
                echo "$ICON_DIR/bat-80.svg"
            elif [ "$CAPACITY" -ge 60 ]; then
                echo "$ICON_DIR/bat-60.svg"
            elif [ "$CAPACITY" -ge 40 ]; then
                echo "$ICON_DIR/bat-40.svg"
            elif [ "$CAPACITY" -ge 20 ]; then
                echo "$ICON_DIR/bat-20.svg"
            elif [ "$CAPACITY" -ge 10 ]; then
                echo "$ICON_DIR/bat-10.svg"
            else
                echo "$ICON_DIR/bat-0.svg"
            fi
            sleep 2
        fi
    done
elif [ "$1" == "percent" ]; then
    CAPACITY=$(cat /sys/class/power_supply/$BAT/capacity)
    echo "${CAPACITY}%"
fi

