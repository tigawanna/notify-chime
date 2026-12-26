module common

import os

fn testsuite_begin() {
	dir := os.join_path(os.temp_dir(), 'notify_chime_settings_${os.getpid()}')
	os.setenv('XDG_CONFIG_HOME', os.join_path(dir, 'config'), true)
	os.setenv('XDG_STATE_HOME', os.join_path(dir, 'state'), true)
}

fn testsuite_end() {
	os.rmdir_all(os.dir(os.getenv('XDG_CONFIG_HOME'))) or {}
}

fn test_defaults_then_round_trip() {
	assert load_settings() == Settings{}
	assert Settings{}.volume == 100
	s := Settings{
		sound:  '/tmp/a "quoted" name.ogg'
		volume: 40
		muted:  ['Slack', 'Unknown app']
	}
	s.save()!
	assert load_settings() == s
}

fn test_damaged_settings_fall_back() {
	os.write_file(settings_file(), '{"volume": 900}')!
	assert load_settings().volume == 100
	os.write_file(settings_file(), '{"sound": "x"}')!
	assert load_settings().volume == 100
	os.write_file(settings_file(), 'garbage')!
	assert load_settings() == Settings{}
}

fn test_apps_are_remembered_once() {
	assert seen_apps() == []
	remember_app('Zoom')!
	remember_app('discord')!
	remember_app('Zoom')!
	assert seen_apps() == ['discord', 'Zoom']
}
