#!/bin/sh
# Settings owns the mode. Only select a theme installed on this machine.
case "$1" in
    light) icons=MacTahoe-light ;;
    dark) icons=MacTahoe-dark ;;
    *) exit 2 ;;
esac
config=${XDG_CONFIG_HOME:-"$HOME/.config"}
interface_value() {
    if command -v dconf >/dev/null; then
        dconf write "/org/gnome/desktop/interface/$1" "'$2'"
    elif command -v gsettings >/dev/null; then
        gsettings set org.gnome.desktop.interface "$1" "$2"
    fi
}
interface_value color-scheme "prefer-$1"
for base in "${XDG_DATA_HOME:-$HOME/.local/share}/icons" "$HOME/.icons" /usr/share/icons; do
    [ -d "$base/$icons" ] || continue
    interface_value icon-theme "$icons"
    for version in 3 4; do
        file="$config/gtk-$version.0/settings.ini"
        if [ -f "$file" ]; then sed -i "s/^gtk-icon-theme-name=.*/gtk-icon-theme-name=$icons/" "$file"; fi
    done
    for version in 5 6; do
        file="$config/qt${version}ct/qt${version}ct.conf"
        if [ -f "$file" ]; then sed -i "s/^icon_theme=.*/icon_theme=$icons/" "$file"; fi
    done
    if [ -f "$config/kdeglobals" ]; then
        sed -i "/^\[Icons\]/,/^\[/ s/^Theme=.*/Theme=$icons/" "$config/kdeglobals"
    fi
    break
done
colors="$(dirname "$0")/../tools/quickintosh-colors"
if [ -f "$colors" ]; then exec sh "$colors" "$1"; fi
