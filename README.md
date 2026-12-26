# Notify Chime

Plays a chime when a desktop notification arrives on Linux. The sound is built
into the program, so it doesn't use or change your system's notification sounds.

There are two programs, both written in [V](https://vlang.io):

- **`notify-chime`** is a small listener that runs in the background.
- **`notify-chime-settings`** is an optional app for choosing the sound and
  volume, silencing apps, and turning on start at login.

It was built and tested on Zorin OS 18 with GNOME 46. Other desktops are
untested. It needs a systemd user session, D-Bus, and PulseAudio or PipeWire.

## Install

These steps are for 64-bit Intel/AMD systems based on Ubuntu 24.04.

**1. Install the build tools and libraries.**

```bash
sudo apt install gcc git curl unzip zenity libsndfile1 libpulse0 \
  libdbus-1-dev libpango1.0-dev libatk-bridge2.0-dev libgl-dev libegl-dev \
  libx11-dev libxi-dev libxcursor-dev libxrandr-dev
```

**2. Download V and its GUI libraries.** They go in one folder, and nothing is
installed system-wide. Use these exact versions, because `gui` is still changing
quickly.

```bash
v_home="$HOME/.local/opt/vlang-weekly.2026.50"
mkdir -p "$v_home/vmodules"
curl -L -o /tmp/v_linux.zip https://github.com/vlang/v/releases/download/weekly.2026.50/v_linux.zip
unzip -q /tmp/v_linux.zip -d "$v_home"
git clone https://github.com/vlang/gui.git "$v_home/vmodules/gui"
git -C "$v_home/vmodules/gui" checkout 3893fbf085a687fe57c03f493675bb53ed7399d5
git clone https://github.com/vlang/vglyph.git "$v_home/vmodules/vglyph"
git -C "$v_home/vmodules/vglyph" checkout 408aed5bb51be452f48e5bacc223dc86c2e9ed4b
```

**3. Build and install Notify Chime.**

```bash
git clone https://github.com/tigawanna/notify-chime.git
cd notify-chime
./install.sh
```

The build prints some deprecation warnings from `gui`, which are harmless. If you
put V in a different folder, run `V_HOME=/path/to/folder ./install.sh`.

`install.sh` also applies a small patch to the downloaded copy of `gui`, because
clicks miss their targets with this version of V. The patch is
[packaging/gui-clicks.patch](packaging/gui-clicks.patch).

## Use

Open **Notify Chime** from your app menu. That starts the listener, which keeps
running after you close the window. Turn on **Start at login** to have it start
by itself from then on.

- **Sound:** WAV, MP3, OGG or FLAC. Only the first 10 seconds play. If the file
  goes missing, the built-in chime plays instead.
- **Silencing apps:** an app appears in the list after its first notification.
- **When it stays silent:** Do Not Disturb is on, or an app updates a
  notification that is already showing. A burst of notifications chimes once.

The listener also works from a terminal:

```
notify-chime                listen until stopped
notify-chime --verbose      also log what it did (never notification text)
notify-chime --test         play the chosen sound once and exit
notify-chime --check FILE   say whether FILE can be used as a sound
```

## Privacy

The listener asks D-Bus for a copy of each notification message. It looks only at
the kind of message, the app's name and whether it updates an earlier
notification. It never reads, stores or sends the title or text.

App names are saved on your computer so the settings app can list them:

- `~/.config/notify-chime/settings.json` holds your settings.
- `~/.local/state/notify-chime/apps.json` holds the names of apps seen so far.

## Uninstall

```bash
./install.sh --remove
```

This keeps the two files above. Delete them yourself if you don't want them.

## Develop

To change the built-in sound, replace `chime.wav` with another 16-bit WAV and run
`./install.sh` again. To run the tests:

```bash
v_home="$HOME/.local/opt/vlang-weekly.2026.50"
V_C_ERROR_BUG_REPORT_DISABLED=1 VMODULES="$v_home/vmodules" "$v_home/v/v" -cc gcc test .
```

`V_C_ERROR_BUG_REPORT_DISABLED=1` stops V from uploading a report when a build
fails. `install.sh` sets it too.

## Licence

[MIT](LICENSE)
