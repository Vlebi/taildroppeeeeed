#!/usr/bin/env bash
# This script is used to catch the output of taildrop and move it.
set -e -u -o pipefail

src = "${TAILDROP-INPUT:-$HOME/Taildrop}"
dest=""
count=1
move=false
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/taildrop-catch"
last_file="$config_dir/last_dest"