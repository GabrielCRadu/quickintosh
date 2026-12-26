#!/bin/sh
# Keep authentication in the user session. The setup program invokes pkexec
# only for the package manager, never for the UI or this launcher.
set -u
has_agent() {
    pgrep -f '^(/[^ ]*/)?(hyprpolkitagent|lxpolkit|xfce-polkit|lxqt-policykit-agent|polkit-mate-authentication-agent-1|polkit-kde-authentication-agent-1|polkit-gnome-authentication-agent-1)( |$)' >/dev/null
}

if ! has_agent; then
    systemctl --user start hyprpolkitagent >/dev/null 2>&1
    sleep 1
fi
if ! has_agent; then
    for file in /usr/lib/hyprpolkitagent/hyprpolkitagent /usr/libexec/hyprpolkitagent \
        /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 \
        /usr/libexec/polkit-gnome-authentication-agent-1 \
        /usr/lib/polkit-kde-authentication-agent-1 \
        /usr/lib/x86_64-linux-gnu/libexec/polkit-kde-authentication-agent-1
    do
        if [ -x "$file" ]; then
            setsid "$file" </dev/null >/dev/null 2>&1 &
            sleep 2
            break
        fi
    done
fi
if ! has_agent; then
    echo 'Aucun agent polkit actif : installe hyprpolkitagent ou lance ./setup.fish dans un terminal' >&2
    exit 1
fi
export QUICKINTOSH_ROOT_CMD=pkexec
exec fish "$1" --cli -y --deps-only
