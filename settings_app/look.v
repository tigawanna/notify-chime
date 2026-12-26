module main

import gui
import sokol.sapp

#flag linux -lX11
#include <X11/Xlib.h>
#include <X11/Xutil.h>

@[typedef]
struct C.XClassHint {
	res_name  &char
	res_class &char
}

fn C.XSetClassHint(display voidptr, window voidptr, hint &C.XClassHint) int

// set_window_class lets the dock match this window to its menu entry and icon.
fn set_window_class() {
	hint := C.XClassHint{
		res_name:  c'notify-chime-settings'
		res_class: c'notify-chime-settings'
	}
	C.XSetClassHint(sapp.x11_get_display(), sapp.x11_get_window(), &hint)
}

fn app_theme(dark bool) gui.Theme {
	accent := gui.rgb(50, 110, 230)
	if dark {
		return gui.theme_maker(gui.ThemeCfg{
			...gui.theme_dark_bordered_cfg
			name:               'notify-chime-dark'
			color_background:   gui.rgb(30, 31, 34)
			color_panel:        gui.rgb(42, 44, 48)
			color_interior:     gui.rgb(58, 60, 66)
			color_hover:        gui.rgb(68, 71, 78)
			color_focus:        gui.rgb(68, 71, 78)
			color_active:       gui.rgb(80, 84, 92)
			color_border:       gui.rgb(78, 81, 88)
			color_border_focus: accent
			color_select:       gui.rgb(96, 150, 255)
		})
	}
	return gui.theme_maker(gui.ThemeCfg{
		...gui.theme_light_bordered_cfg
		name:               'notify-chime-light'
		color_background:   gui.rgb(243, 244, 246)
		color_panel:        gui.rgb(255, 255, 255)
		color_interior:     gui.rgb(240, 241, 244)
		color_hover:        gui.rgb(228, 230, 235)
		color_focus:        gui.rgb(228, 230, 235)
		color_active:       gui.rgb(210, 214, 222)
		color_border:       gui.rgb(205, 209, 216)
		color_border_focus: accent
		color_select:       accent
	})
}
