#!/bin/sh
# Builds both programs and installs them for this user. No root needed.
#   ./install.sh            build and install (start at login stays as it is)
#   ./install.sh --remove   uninstall; your settings are kept
set -eu
cd "$(dirname "$0")"

bin="$HOME/.local/bin"
units="$HOME/.config/systemd/user"
menu="$HOME/.local/share/applications"
icons="$HOME/.local/share/icons/hicolor/scalable/apps"

if [ "${1:-}" = "--remove" ]; then
	systemctl --user disable --now notify-chime.service || true
	rm -f "$bin/notify-chime" "$bin/notify-chime-settings" \
		"$units/notify-chime.service" "$menu/notify-chime-settings.desktop" \
		"$icons/notify-chime.svg"
	systemctl --user daemon-reload
	echo "Removed. Settings are still in ~/.config/notify-chime"
	exit 0
fi

# V and its gui and vglyph modules live together in one folder.
v_home="${V_HOME:-$HOME/.local/opt/vlang-weekly.2026.50}"
export VMODULES="$v_home/vmodules"
# Stop V from uploading reports about failed builds.
export V_C_ERROR_BUG_REPORT_DISABLED=1

# This V build mixes up types of the same name in gui and gg, which makes every
# click miss. The patch gives them the same size.
if git -C "$VMODULES/gui" apply --check "$PWD/packaging/gui-clicks.patch" 2>/dev/null; then
	git -C "$VMODULES/gui" apply "$PWD/packaging/gui-clicks.patch"
fi

mkdir -p build "$bin" "$units" "$menu" "$icons"
echo "Building (about half a minute)..."
"$v_home/v/v" -prod -cc gcc -o build/notify-chime . &
listener=$!
# Not -prod: gui does not pass V's stricter checks in that mode yet.
"$v_home/v/v" -w -cc gcc -o build/notify-chime-settings settings_app
wait "$listener"

install -m 755 build/notify-chime build/notify-chime-settings "$bin/"
install -m 644 packaging/notify-chime.service "$units/"
install -m 644 packaging/notify-chime.svg "$icons/"
cat > "$menu/notify-chime-settings.desktop" <<END
[Desktop Entry]
Type=Application
Name=Notify Chime
Comment=Choose the sound for desktop notifications
Exec=$bin/notify-chime-settings
Icon=notify-chime
Categories=Utility;
Keywords=notification;sound;chime;mute;
StartupWMClass=notify-chime-settings
END
systemctl --user daemon-reload
systemctl --user try-restart notify-chime.service
echo "Installed. Open Notify Chime from the app menu."
