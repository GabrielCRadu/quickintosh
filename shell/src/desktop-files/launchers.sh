#!/bin/sh
# NUL-delimited pairs preserve tabs and newlines in launcher filenames.
for file in "$1"/*.desktop "$1"/.[!.]*.desktop; do
    [ -f "$file" ] && [ -r "$file" ] || continue
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            Icon=*)
                printf '%s\000%s\000' "${file##*/}" "${line#Icon=}"
                break
                ;;
        esac
    done < "$file"
done
