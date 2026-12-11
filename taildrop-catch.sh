#!/usr/bin/env bash
# This script is used to catch the output of taildrop and move it.
set -e -u -o pipefail

src="${TAILDROP_INPUT:-$HOME/Taildrop}"
dest=""
count=1
move=false
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/taildrop-catch"
last_file="$config_dir/last_dest"

warn() { printf 'warning: %s\n' "$1" >&2; }
die() { printf 'error: %s\n' "$1" >&2; exit 1; }

usage() {
    cat <<EOF
Usage: taildrop-catch.sh [-s INBOX] [-d DEST] [-n COUNT] [-m] [-h]

 -s INBOX   folder where output gets saved
-d DEST    folder where output gets moved to
 -n COUNT   number of files to move (default: 1)
 -m         move files instead of copying
 -h         show help

USAGE
}

expand_tilde() { printf '%s\n' "${1/#\~/$HOME}"; }

