#!/bin/bash

count=$(i3-msg -t get_tree | jq -r '.. | select(.name? == "__i3_scratch") | .floating_nodes | length')

if [ "$count" -gt 0 ]; then
    echo "󰆓 $count"
else
    echo ""
fi
