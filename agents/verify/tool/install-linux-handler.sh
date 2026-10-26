#!/usr/bin/env bash
set -euo pipefail
# Run only after verifying the institution's signed package. No root helper is installed.
binary="$(realpath "${1:?Pass the absolute path to the installed Verify binary}")"
[[ -x "$binary" && "$binary" != *'"'* && "$binary" != *'%'* && "$binary" != *'`'* && "$binary" != *'$'* ]] || exit 1
appdir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$appdir"
cat > "$appdir/com.e24online.online_verify.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=24online Verify
Exec="$binary" %u
Terminal=false
NoDisplay=false
MimeType=x-scheme-handler/onlineverify;
Categories=Utility;Security;
EOF
update-desktop-database "$appdir"
xdg-mime default com.e24online.online_verify.desktop x-scheme-handler/onlineverify
