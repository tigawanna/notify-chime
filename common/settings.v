// Settings and paths shared by the listener and the settings app.
module common

import json2
import os

pub const service = 'notify-chime.service'

const max_seen_apps = 200

// Settings is written only by the settings app.
pub struct Settings {
pub mut:
	sound  string // path to a sound file; empty means the built-in chime
	volume int = 100 // 0 to 100
	muted  []string // names of apps that should not chime
}

struct SeenApps {
	apps []string
}

fn settings_file() string {
	return os.join_path(os.config_dir() or { os.home_dir() }, 'notify-chime', 'settings.json')
}

fn seen_apps_file() string {
	base := os.getenv_opt('XDG_STATE_HOME') or { os.join_path(os.home_dir(), '.local', 'state') }
	return os.join_path(base, 'notify-chime', 'apps.json')
}

// load_settings falls back to the defaults if there is no readable file.
pub fn load_settings() Settings {
	text := os.read_file(settings_file()) or { return Settings{} }
	mut s := json2.decode[Settings](text) or { return Settings{} }
	s.volume = if s.volume < 0 {
		0
	} else if s.volume > 100 {
		100
	} else {
		s.volume
	}
	return s
}

pub fn (s Settings) save() ! {
	write_whole(settings_file(), json2.encode(s,
		prettify:       true
		legacy_layout:  true
		escape_unicode: true
		time_as_unix:   true
	))!
}

// seen_apps lists the apps that have sent a notification, by name.
pub fn seen_apps() []string {
	text := os.read_file(seen_apps_file()) or { return [] }
	seen := json2.decode[SeenApps](text) or { return [] }
	return seen.apps
}

// remember_app is called only by the listener. Only the name is stored.
pub fn remember_app(name string) ! {
	mut apps := seen_apps()
	if name in apps || apps.len >= max_seen_apps {
		return
	}
	apps << name
	apps.sort_ignore_case()
	write_whole(seen_apps_file(), json2.encode(SeenApps{ apps: apps },
		prettify:       true
		legacy_layout:  true
		escape_unicode: true
		time_as_unix:   true
	))!
}

// write_whole replaces a file in one step, so a reader never sees half of it.
fn write_whole(path string, text string) ! {
	os.mkdir_all(os.dir(path))!
	temp := '${path}.new'
	os.write_file(temp, text)!
	os.rename(temp, path)!
}
