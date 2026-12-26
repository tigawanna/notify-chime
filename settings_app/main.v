// The optional settings window. The listener does not need it.
module main

import common
import gui
import os
import time

@[heap]
struct App {
mut:
	settings  common.Settings
	apps      []AppEntry
	status    string // what systemd says: active, inactive, failed...
	autostart bool
	playing   bool
	choosing  bool
	problem   string
}

struct AppEntry {
	name  string // as sent with the notification
	label string // as shown to people
}

fn main() {
	// V draws through X11, also on Wayland. This setting would make the
	// graphics driver expect a Wayland window and crash.
	if os.getenv('EGL_PLATFORM') == 'wayland' {
		os.setenv('EGL_PLATFORM', 'x11', true)
	}
	settings := common.load_settings()
	mut window := gui.window(
		state:   &App{
			settings: settings
			apps:     list_apps(settings)
			status:   'starting'
		}
		title:   'Notify Chime'
		width:   460
		height:  620
		on_init: fn (mut w gui.Window) {
			set_window_class()
			w.update_view(main_view)
			spawn start_and_watch(mut w)
		}
	)
	window.set_theme(app_theme(prefers_dark()))
	window.run()
}

fn prefers_dark() bool {
	res := os.exec(['gsettings', 'get', 'org.gnome.desktop.interface', 'color-scheme'])
	return res.output.contains('prefer-dark')
}

// list_apps includes muted apps, so they can always be unmuted.
fn list_apps(settings common.Settings) []AppEntry {
	mut names := common.seen_apps()
	for name in settings.muted {
		if name !in names {
			names << name
		}
	}
	mut entries := names.map(AppEntry{ name: it, label: app_label(it) })
	entries.sort(a.label.to_lower() < b.label.to_lower())
	return entries
}

// app_label turns an id such as org.gnome.Nautilus into the app's real name.
fn app_label(name string) string {
	if !name.contains('.') || name.contains('/') {
		return name
	}
	data_dirs := os.getenv_opt('XDG_DATA_DIRS') or { '/usr/local/share:/usr/share' }
	mut dirs := [os.join_path(os.home_dir(), '.local', 'share')]
	dirs << data_dirs.split(':')
	for dir in dirs {
		lines := os.read_lines(os.join_path(dir, 'applications', '${name}.desktop')) or { continue }
		for line in lines {
			if line.starts_with('Name=') {
				return line[5..]
			}
		}
	}
	return name
}

// ---- The listener service ----

fn systemctl(args ...string) os.Result {
	mut command := ['systemctl', '--user']
	command << args
	return os.exec(command)
}

// start_and_watch starts the listener, then keeps the window up to date.
fn start_and_watch(mut w gui.Window) {
	control_service(mut w, 'start')
	for {
		time.sleep(2 * time.second)
		refresh(mut w)
	}
}

fn control_service(mut w gui.Window, action string) {
	res := systemctl(action, common.service)
	problem := if res.exit_code == 0 { '' } else { res.output.trim_space() }
	w.queue_command(fn [problem] (mut w gui.Window) {
		mut app := w.state[App]()
		app.problem = problem
	})
	refresh(mut w)
}

fn refresh(mut w gui.Window) {
	status := systemctl('is-active', common.service).output.trim_space()
	autostart := systemctl('is-enabled', common.service).output.trim_space() == 'enabled'
	w.queue_command(fn [status, autostart] (mut w gui.Window) {
		mut app := w.state[App]()
		apps := list_apps(app.settings)
		if app.status == status && app.autostart == autostart && app.apps == apps {
			return
		}
		app.status = status
		app.autostart = autostart
		app.apps = apps
		w.update_window()
	})
}

// ---- Sound ----

fn listener_path() string {
	return os.join_path(os.dir(os.executable()), 'notify-chime')
}

fn play(mut w gui.Window) {
	mut app := w.state[App]()
	if app.playing {
		return
	}
	app.playing = true
	spawn fn (mut w gui.Window) {
		res := os.exec([listener_path(), '--test'])
		problem := if res.exit_code == 0 { '' } else { res.output.trim_space() }
		w.queue_command(fn [problem] (mut w gui.Window) {
			mut app := w.state[App]()
			app.playing = false
			app.problem = problem
			w.update_window()
		})
	}(mut w)
}

// choose_sound opens the desktop's file picker without freezing this window.
fn choose_sound(mut w gui.Window) {
	mut app := w.state[App]()
	if app.choosing {
		return
	}
	app.choosing = true
	mut command := ['zenity', '--file-selection', '--title=Choose a sound',
		'--file-filter=Sounds | *.wav *.mp3 *.ogg *.oga *.opus *.flac *.aiff',
		'--file-filter=All files | *']
	if app.settings.sound != '' {
		command << '--filename=${app.settings.sound}'
	}
	spawn fn [command] (mut w gui.Window) {
		res := os.exec(command)
		// zenity may print warnings before the path.
		path := res.output.trim_space().all_after_last('\n')
		w.queue_command(fn [res, path] (mut w gui.Window) {
			mut app := w.state[App]()
			app.choosing = false
			if res.exit_code == 0 {
				use_sound(path, mut w)
			} else if res.exit_code != 1 { // 1 means cancelled
				app.problem = 'Could not open the file picker: ${res.output.trim_space()}'
			}
			w.update_window()
		})
	}(mut w)
}

// use_sound keeps the old sound if the new file cannot be played.
fn use_sound(path string, mut w gui.Window) {
	mut app := w.state[App]()
	if path != '' {
		res := os.exec([listener_path(), '--check', path])
		if res.exit_code != 0 {
			app.problem = res.output.trim_space()
			return
		}
	}
	app.settings.sound = path
	if save(mut app) {
		play(mut w)
	}
}

fn save(mut app App) bool {
	app.settings.save() or {
		app.problem = 'Could not save settings: ${err}'
		return false
	}
	app.problem = ''
	return true
}
