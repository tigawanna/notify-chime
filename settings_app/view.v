module main

import gui
import os

fn main_view(window &gui.Window) gui.View {
	width, height := window.window_size()
	app := window.state[App]()
	mut content := []gui.View{}
	if app.problem != '' {
		content << gui.text(
			text:       app.problem
			mode:       .wrap
			text_style: gui.TextStyle{
				...gui.theme().text_style
				color: gui.rgb(218, 54, 51)
			}
		)
	}
	content << listener_section(app)
	content << sound_section(app)
	content << apps_section(app)
	return gui.column(
		width:       width
		height:      height
		sizing:      gui.fixed_fixed
		padding:     gui.pad_all(16)
		spacing:     14
		size_border: 0
		content:     content
	)
}

fn listener_section(app &App) gui.View {
	on := app.status == 'active'
	return section('Listener', gui.fill_fit, [
		setting_row(match app.status {
			'active' { 'Listening for notifications' }
			'starting', 'activating' { 'Starting…' }
			'failed' { 'Stopped because of an error' }
			else { 'Stopped' }
		}, button(1, if on { 'Stop' } else { 'Start' }, fn [on] (_ &gui.Layout, mut _ gui.Event, mut w gui.Window) {
			spawn control_service(mut w, if on { 'stop' } else { 'start' })
		})),
		setting_row('Start at login', gui.switch(
			id_focus: 2
			select:   app.autostart
			on_click: fn (_ &gui.Layout, mut _ gui.Event, mut w gui.Window) {
				action := if w.state[App]().autostart { 'disable' } else { 'enable' }
				spawn control_service(mut w, action)
			}
		)),
	])
}

fn sound_section(app &App) gui.View {
	built_in := app.settings.sound == ''
	mut buttons := [
		button(3, if app.playing { 'Playing…' } else { 'Play' }, fn (_ &gui.Layout, mut _ gui.Event, mut w gui.Window) {
			play(mut w)
			w.update_window()
		}),
		button(4, 'Choose file…', fn (_ &gui.Layout, mut _ gui.Event, mut w gui.Window) {
			choose_sound(mut w)
		}),
	]
	if !built_in {
		buttons << button(5, 'Use built-in', fn (_ &gui.Layout, mut _ gui.Event, mut w gui.Window) {
			use_sound('', mut w)
			w.update_window()
		})
	}
	return section('Sound', gui.fill_fit, [
		gui.text(
			text: if built_in { 'Built-in chime' } else { os.file_name(app.settings.sound) }
			mode: .wrap
		),
		plain_row(buttons),
		setting_row('Volume', gui.text(text: '${app.settings.volume}%')),
		gui.range_slider(
			id:          'volume'
			id_focus:    6
			value:       app.settings.volume
			round_value: true
			sizing:      gui.fill_fit
			on_change:   fn (value f32, mut _ gui.Event, mut w gui.Window) {
				mut app := w.state[App]()
				app.settings.volume = int(value)
				save(mut app)
			}
		),
	])
}

fn apps_section(app &App) gui.View {
	mut rows := []gui.View{}
	for i, entry in app.apps {
		name := entry.name
		rows << setting_row(entry.label, gui.switch(
			id_focus: u32(100 + i)
			select:   name !in app.settings.muted
			on_click: fn [name] (_ &gui.Layout, mut _ gui.Event, mut w gui.Window) {
				mut app := w.state[App]()
				if name in app.settings.muted {
					app.settings.muted = app.settings.muted.filter(it != name)
				} else {
					app.settings.muted << name
				}
				save(mut app)
				w.update_window()
			}
		))
	}
	if rows.len == 0 {
		rows << gui.text(
			text: 'Apps appear here after they send a notification. Switch one off to silence it.'
			mode: .wrap
		)
	}
	return section('Apps that chime', gui.fill_fill, [
		gui.column(
			id_scroll:   1
			sizing:      gui.fill_fill
			padding:     gui.padding(0, 14, 0, 0)
			spacing:     10
			size_border: 0
			content:     rows
		),
	])
}

// ---- Small building blocks ----

fn section(title string, sizing gui.Sizing, content []gui.View) gui.View {
	mut all := [
		gui.View(gui.text(
			text:       title
			text_style: gui.TextStyle{
				...gui.theme().text_style
				typeface: .bold
			}
		)),
	]
	all << content
	return gui.column(
		sizing:  sizing
		padding: gui.pad_all(14)
		spacing: 10
		radius:  8
		color:   gui.theme().color_panel
		content: all
	)
}

// shorten keeps a long app name from pushing its switch out of the window.
fn shorten(label string) string {
	letters := label.runes()
	return if letters.len > 40 { letters[..39].string() + '…' } else { label }
}

// setting_row puts a label on the left and its control on the right.
fn setting_row(label string, control gui.View) gui.View {
	return gui.row(
		sizing:      gui.fill_fit
		padding:     gui.padding_none
		size_border: 0
		v_align:     .middle
		content:     [
			gui.row(
				sizing:      gui.fill_fit
				padding:     gui.padding_none
				size_border: 0
				content:     [gui.text(text: shorten(label))]
			),
			control,
		]
	)
}

fn plain_row(content []gui.View) gui.View {
	return gui.row(
		sizing:      gui.fill_fit
		padding:     gui.padding_none
		size_border: 0
		content:     content
	)
}

fn button(id_focus u32, label string, on_click fn (&gui.Layout, mut gui.Event, mut gui.Window)) gui.View {
	return gui.button(
		id_focus: id_focus
		padding:  gui.pad_tblr(6, 12)
		content:  [gui.text(text: label)]
		on_click: on_click
	)
}
