#!/usr/bin/env bash
# This script is used to catch the output of taildrop and move it.
set -e -u -o pipefail

src="${TAILDROP_INPUT:-$HOME/Taildrop}"
dest=""
count=1
move=false
dry_run=false
ext=""
showlog=false
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/taildrop-catch"
last_file="$config_dir/last_dest"
log_file="$config_dir/history.log"

warn() { printf 'warning: %s\n' "$1" >&2; }
die() { printf 'error: %s\n' "$1" >&2; exit 1; }

usage() {
    cat <<EOF
Usage: taildrop-catch.sh [-s INBOX] [-d DEST] [-n COUNT] [-m] [-h] [-D] [-e EXT] [-l]

    -s INBOX    folder where output gets saved
    -d DEST     folder where output gets moved to
    -n COUNT    number of files to move (default: 1)
    -m          move files instead of copying
    -h          show help
    -D          show what would be done without actually doing it
    -e EXT      only move files with the given extension (e.g., .txt)
    -l          show log
EOF
}

expand_tilde() { printf '%s\n' "${1/#\~/$HOME}"; }

while getopts "s:d:n:mDhe:l" opt; do
    case "$opt" in
        s) src="$(expand_tilde "$OPTARG")" ;;
        d) dest="$(expand_tilde "$OPTARG")" ;;
        n) count="$OPTARG" ;;
        m) move=true ;;
        D) dry_run=true ;;
        h) usage; exit 0 ;;
        e) ext="$OPTARG" ;;
        l) showlog=true ;;
        :) die "Option -$OPTARG requires an argument." ;;
        \?) die "Invalid option: -$OPTARG" ;;
    esac

done

ext="${ext#.}"  
ext="${ext,,}"

if [[ "$showlog" == true ]]; then
    if [[ -f "$log_file" ]]; then
        tail -n 15 -- "$log_file"
    else
        warn "Log file does not exist."
    fi
    exit 0
fi



shift $((OPTIND - 1))
[[ "$count" =~ ^[1-9][0-9]*$ ]] || die "Count must be a positive integer"
[[ -d "$src" ]] || die "Source folder '$src' does not exist"

mapfile -t files < <(find "$src" -maxdepth 1 -type f -printf '%T@ %p\0' | sort -z -nr | cut -z -d ' ' -f 2- | tr '\0' '\n')

if [[ -n "$ext" ]]; then
filtered_files=()
for file in "${files[@]}"; do
    base="$(basename "$file")"
    if [[ "${base,,}" == *".${ext}" ]]; then
        filtered_files+=("$file")
    fi
done
files=("${filtered_files[@]}")
fi

if [[ "${#files[@]}" -eq 0 ]]; then
    warn "No files found in '$src'."
    exit 0
fi

printf 'File(s) in %s:\n' "$src"
for file in "${files[@]}"; do
    printf '  %s\n' "$(basename "$file")"
done

if [[ -z "$dest" && -f $last_file ]]; then
    dest="$(<"$last_file")"
fi

if [[ -z "$dest" ]]; then
    prompt_default="${dest:-$PWD}"
    read -r -p "Enter destination folder [$prompt_default]: " input_dest
    dest="${input_dest:-$prompt_default}"
fi

dest="$(expand_tilde "$dest")"
[[ -n "$dest" ]] || die "Destination folder cannot be empty"
mkdir -p "$config_dir" "$dest"
printf '%s\n' "$dest" > "$last_file"

for file in "${files[@]}"; do
    base="$(basename "$file")"
    target="$dest/$base"

     timestamp="$(date +%Y%m%d_%H%M%S)"
    if [[ -e "$target" ]]; then
        warn "skipped file (exists): $target"
        continue
    fi

    if [[ "$move" == true ]]; then
        if [[ "$dry_run" == true ]]; then
        printf 'Would have moved: %s -> %s\n' "$base" "$target"
            
        
        else
        mv -n -- "$file" "$target"
        printf 'Moved: %s -> %s\n' "$base" "$target"
        printf '%s | MOVE | %s -> %s\n' "$timestamp" "$base" "$target" >> "$log_file"
        fi
        else
        if [[ "$dry_run" == true ]]; then
            printf 'Would have copied: %s -> %s\n' "$base" "$target"
        else
        cp -pn -- "$file" "$target"
        printf 'Copied: %s -> %s\n' "$base" "$target"
        printf '%s | COPY | %s -> %s\n' "$timestamp" "$base" "$target" >> "$log_file"
        fi
    fi
done