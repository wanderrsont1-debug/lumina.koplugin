#!/bin/sh
# Adds icons to icons/, always in the one style that Lumina uses: Lucide's, 24 x 24, black, stroke 2,
# round ends. tests/icons_test.lua checks it.
#
#   tools/icon.sh book-open trophy     the drawings with these names at https://lucide.dev/icons
#   tools/icon.sh sun=brightness       Lucide's "sun", kept as brightness.svg
#
# LUCIDE is the folder or address the drawings come from. Needs curl for an address.
set -eu
LUCIDE=${LUCIDE:-https://unpkg.com/lucide-static@1.96.0/icons}
cd "$(dirname "$0")/.."
[ $# -ge 1 ] || { echo "Use: tools/icon.sh name [name=other-name ...]" >&2; exit 1; }

HEAD='<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="black" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
for one in "$@"; do
    from=${one%%=*} to=${one#*=}
    case "$LUCIDE" in
        http*) svg=$(curl -fsSL "$LUCIDE/$from.svg") || { echo "Lucide has no $from" >&2; exit 1; } ;;
        *) svg=$(cat "$LUCIDE/$from.svg") ;;
    esac
    # What is inside <svg>, on one line, in black
    shapes=$(printf '%s' "$svg" | tr '\n' ' ' | sed -e 's/<!--[^>]*-->//g' -e 's/.*<svg[^>]*>//' -e 's/<\/svg>.*//' \
        -e 's/  */ /g' -e 's/> </></g' -e 's/ *\/>/\/>/g' -e 's/^ //' -e 's/ $//' -e 's/currentColor/black/g')
    printf '%s%s</svg>\n' "$HEAD" "$shapes" > "icons/$to.svg"
done
