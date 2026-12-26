module main

import common
import os
import os.filelock
import time

// Notifications this soon after a chime share it, so a burst chimes once.
const quiet_gap = 300 * time.millisecond

const usage = 'notify-chime: plays a chime when a desktop notification arrives

  notify-chime                listen until stopped
  notify-chime --verbose      also log what it did (never notification text)
  notify-chime --test         play the chosen sound once and exit
  notify-chime --check FILE   say whether FILE can be used as a sound'

fn main() {
	unbuffer_stdout()
	args := os.args[1..]
	run(args) or {
		eprintln('notify-chime: ${err}')
		exit(1)
	}
}

fn run(args []string) ! {
	option := if args.len > 0 { args[0] } else { '' }
	match true {
		args.len == 0 {
			listen(false)!
		}
		args.len == 2 && option == '--check' {
			load_sound(args[1])!
		}
		args.len == 1 && option == '--verbose' {
			listen(true)!
		}
		args.len == 1 && option == '--test' {
			settings := common.load_settings()
			chosen_sound(settings)!.at_volume(settings.volume).play()!
		}
		args.len == 1 && option in ['--help', '-h'] {
			println(usage)
		}
		else {
			eprintln(usage)
			exit(2)
		}
	}
}

fn listen(verbose bool) ! {
	// Two listeners would chime twice.
	runtime_dir := os.getenv_opt('XDG_RUNTIME_DIR') or { os.temp_dir() }
	mut only_one := filelock.new(os.join_path(runtime_dir, 'notify-chime.lock'))
	if !only_one.try_acquire() {
		println('notify-chime is already running')
		return
	}
	conn := open_monitor()!
	log(verbose, 'listening')
	mut last := u64(0)
	for C.dbus_connection_read_write(conn, -1) != 0 {
		for {
			msg := C.dbus_connection_pop_message(conn)
			if msg == unsafe { nil } {
				break
			}
			note := classify(msg)
			C.dbus_message_unref(msg)
			if note.event == .other {
				continue
			}
			common.remember_app(note.app) or { eprintln('notify-chime: ${err}') }
			// Read every time, so changes apply without a restart.
			settings := common.load_settings()
			if note.event == .updated {
				log(verbose, 'update: silent')
			} else if note.app in settings.muted {
				log(verbose, 'muted app: silent')
			} else if last != 0 && time.sys_mono_now() - last < u64(quiet_gap) {
				log(verbose, 'burst: silent')
			} else if do_not_disturb() {
				log(verbose, 'do not disturb: silent')
			} else {
				chime(settings) or { eprintln('notify-chime: ${err}') }
				last = time.sys_mono_now()
				log(verbose, 'chime')
			}
		}
	}
	return error('lost the session bus')
}

// chime plays the chosen sound, or the built-in one if that file is unusable.
fn chime(settings common.Settings) ! {
	sound := chosen_sound(settings) or {
		eprintln('notify-chime: ${err}; using the built-in chime')
		built_in_sound()!
	}
	sound.at_volume(settings.volume).play()!
}

fn chosen_sound(settings common.Settings) !Sound {
	return if settings.sound == '' { built_in_sound()! } else { load_sound(settings.sound)! }
}

fn built_in_sound() !Sound {
	file := $embed_file('chime.wav')
	return parse_wav(file.to_bytes())!
}

// do_not_disturb reads GNOME's switch, which turns banners off.
fn do_not_disturb() bool {
	res := os.exec(['gsettings', 'get', 'org.gnome.desktop.notifications', 'show-banners'])
	return res.exit_code == 0 && res.output.trim_space() == 'false'
}

fn log(verbose bool, text string) {
	if verbose {
		println(text)
	}
}
