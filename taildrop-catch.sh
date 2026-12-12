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
stats=false
clean=false
prefix=false
extract=false
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/taildrop-catch"
last_file="$config_dir/last_dest"
log_file="$config_dir/history.log"
printf -v today '%(%F)T' -1

n_done=0
n_skipped=0
n_extracted=0
total_bytes=0


warn() { printf 'warning: %s\n' "$1" >&2; }
die() { printf 'error: %s\n' "$1" >&2; exit 1; }

usage() {
    cat <<EOF
Usage: taildrop-catch.sh [-s INBOX] [-d DEST] [-n COUNT] [-m] [-h] [-D] [-e EXT] [-l] [-S ] [-c] [-p] [-x]

    -s INBOX    folder where output gets saved
    -d DEST     folder where output gets moved to
    -n COUNT    number of files to move (default: 1)
    -m          move files instead of copying
    -h          show help
    -D          show what would be done without actually doing it
    -e EXT      only move files with the given extension (e.g., .txt)
    -l          show log
    -S          show statistics
    -c          clean filenames
    -p          add prefix to filenames (YYYY-MM-DD_)
    -x          extract archives
EOF
}

human_readable() {
    local bytes="$1"
    local kib=$((1024))
    local mib=$((kib * 1024))
    local gib=$((mib * 1024))
    local tib=$((gib * 1024))

    if ((bytes >= tib)); then
        printf '%.2f TiB' "$(bc -l <<< "$bytes / $tib")"
    elif ((bytes >= gib)); then
        printf '%.2f GiB' "$(bc -l <<< "$bytes / $gib")"
    elif ((bytes >= mib)); then
        printf '%.2f MiB' "$(bc -l <<< "$bytes / $mib")"
    elif ((bytes >= kib)); then
        printf '%.2f KiB' "$(bc -l <<< "$bytes / $kib")"
    else
        printf '%d B' "$bytes"
    fi
}

expand_tilde() { printf '%s\n' "${1/#\~/$HOME}"; }

final_name() {
    local name="$1"
    if [[ "$clean" == true ]]; then
        name="${name//$'\n'/_}"
        name="${name//[![:alnum:]._-]/_}"
        while [[ "$name" == *__* ]]; do name="${name//__/_}"; done
        name="${name//_./.}"
        name="${name#_}"
        [[ -n "$name" ]] || name="file"
    fi
    if [[ "$prefix" == true ]]; then
        name="${today}_${name}"
    fi
    printf '%s\n' "$name"
}

archive_stem()
{
    local name="$1"
    case "$name" in
        *.tar.gz | *.tar.bz2 | *.tar.xz | *tar.zst | *.tar) printf '%s\n' "${name%.*.*}" ;;
        *.zip | *.7z | *.tar | *.tgz ) printf '%s\n' "${name%.*}" ;;
        
    esac
}

while getopts "s:d:n:mDhe:lScpx" opt; do
    case "$opt" in
        s) src="$(expand_tilde "$OPTARG")" ;;
        d) dest="$(expand_tilde "$OPTARG")" ;;
        n) count="$OPTARG" ;;
        m) move=true ;;
        D) dry_run=true ;;
        h) usage; exit 0 ;;
        e) ext="$OPTARG" ;;
        l) showlog=true ;;
        S) stats=true ;;
        c) clean=true ;;
        p) prefix=true ;;
        x) extract=true ;;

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

if [[ "$stats" == true ]]; then
    show_stats
    exit 0
fi

shift $((OPTIND - 1))
[[ "$count" =~ ^[1-9][0-9]*$ ]] || die "Count must be a positive integer"
[[ -d "$src" ]] || die "Source folder '$src' does not exist"

mapfile -d '' -t files < <(find "$src" -maxdepth 1 -type f -printf '%T@ %p\0' | sort -z -nr | cut -z -d ' ' -f 2-)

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
files=("${files[@]:0:$count}")
if [[ "${#files[@]}" -eq 0 ]]; then
    warn "No files found in '$src'."
    exit 0
fi

printf 'File(s) in %s:\n' "$src"
for file in "${files[@]}"; do
    printf '  %s\n' "$(basename "$file")"
done


lastdest=""
if [[ -f "$last_file" ]]; then
    lastdest="$(<"$last_file")"
fi

if [[ -z "$dest" ]]; then
    if [[ -t 0 ]]; then
        prompt_default="${lastdest:-$PWD}"
        read -r -p "Enter destination folder [$prompt_default]: " input_dest
        dest="${input_dest:-$prompt_default}"
    elif [[ -n "$lastdest" ]]; then
        dest="$lastdest"
    else
        die "Destination folder not specified and no previous destination found. use -d option to specify destination."
    fi
fi

dest="$(expand_tilde "$dest")"
[[ -n "$dest" ]] || die "Destination folder cannot be empty"
if [[ "$dry_run" == true ]]; then
    printf 'Destination folder: %s\n' "$dest"
else
    mkdir -p "$config_dir" "$dest"
    printf '%s\n' "$dest" > "$last_file"
fi


for file in "${files[@]}"; do
    base="$(basename "$file")"
    target="$dest/$base"

    
    if [[ -e "$target" ]]; then
        warn "skipped file (exists): $target"
        continue
    fi

    if [[ "$move" == true ]]; then
        label="MOVE"; past="moved"
        else
        label="COPY"; past="copied"
    fi

    if [[ "$dry_run" == true ]]; then
        printf 'Would have %s: %s -> %s\n' "$past" "$base" "$target"
        continue
    fi

    if [[ "$move" == true ]]; then
        mv -n -- "$file" "$target"
    else
        cp -pn -- "$file" "$target"
    fi

    printf '%s: %s -> %s\n' "$past" "$base" "$target"
    printf '%s | %s | %s -> %s\n' \
    "$(date '+%Y-%m-%d %H:%M:%S')" "$label" "$base" "$target" >> "$log_file"
done