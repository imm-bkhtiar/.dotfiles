#!/bin/bash

get_workspaces() {
    i3-msg -t get_workspaces | jq -c 'sort_by(.num)'
}

get_workspaces

i3-msg -t subscribe -m '["workspace"]' | while read -r _; do
    get_workspaces
done
