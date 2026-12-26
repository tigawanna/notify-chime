module main

#pkgconfig dbus-1
#include <dbus/dbus.h>

@[typedef]
struct C.DBusConnection {}

@[typedef]
struct C.DBusMessage {}

@[typedef]
struct C.DBusMessageIter {}

@[typedef]
struct C.DBusError {
	name    &char
	message &char
}

fn C.dbus_error_init(err &C.DBusError)
fn C.dbus_bus_get_private(bus int, err &C.DBusError) &C.DBusConnection
fn C.dbus_message_new_method_call(dest &char, path &char, iface &char, method &char) &C.DBusMessage
fn C.dbus_message_iter_init_append(msg &C.DBusMessage, iter &C.DBusMessageIter)
fn C.dbus_message_iter_open_container(iter &C.DBusMessageIter, typ int, sig &char, sub &C.DBusMessageIter) u32
fn C.dbus_message_iter_append_basic(iter &C.DBusMessageIter, typ int, value voidptr) u32
fn C.dbus_message_iter_close_container(iter &C.DBusMessageIter, sub &C.DBusMessageIter) u32
fn C.dbus_connection_send_with_reply_and_block(conn &C.DBusConnection, msg &C.DBusMessage, timeout int, err &C.DBusError) &C.DBusMessage
fn C.dbus_connection_read_write(conn &C.DBusConnection, timeout int) u32
fn C.dbus_connection_pop_message(conn &C.DBusConnection) &C.DBusMessage
fn C.dbus_message_unref(msg &C.DBusMessage)
fn C.dbus_message_is_method_call(msg &C.DBusMessage, iface &char, method &char) u32
fn C.dbus_message_iter_init(msg &C.DBusMessage, iter &C.DBusMessageIter) u32
fn C.dbus_message_iter_next(iter &C.DBusMessageIter) u32
fn C.dbus_message_iter_get_arg_type(iter &C.DBusMessageIter) int
fn C.dbus_message_iter_get_basic(iter &C.DBusMessageIter, value voidptr)

// GNOME's notification helper forwards every notification on to the shell, so
// each one crosses the bus twice. Matching the destination keeps only the
// first hop.
const match_rules = [
	"type='method_call',interface='org.freedesktop.Notifications',member='Notify',destination='org.freedesktop.Notifications'",
	"type='method_call',interface='org.gtk.Notifications',member='AddNotification',destination='org.gtk.Notifications'",
]

enum Event {
	other
	arrived
	updated // an existing notification changed in place, e.g. a progress bar
}

// open_monitor returns a receive-only connection that is sent copies of
// notification calls. It cannot answer, alter or block them.
fn open_monitor() !&C.DBusConnection {
	err := C.DBusError{
		name:    unsafe { nil }
		message: unsafe { nil }
	}
	C.dbus_error_init(&err)
	conn := C.dbus_bus_get_private(C.DBUS_BUS_SESSION, &err)
	if conn == unsafe { nil } {
		return error('cannot reach the session bus: ${unsafe { cstring_to_vstring(err.message) }}')
	}
	msg := C.dbus_message_new_method_call(c'org.freedesktop.DBus', c'/org/freedesktop/DBus',
		c'org.freedesktop.DBus.Monitoring', c'BecomeMonitor')
	args := C.DBusMessageIter{}
	list := C.DBusMessageIter{}
	C.dbus_message_iter_init_append(msg, &args)
	C.dbus_message_iter_open_container(&args, C.DBUS_TYPE_ARRAY, c's', &list)
	for rule in match_rules {
		text := &char(rule.str)
		C.dbus_message_iter_append_basic(&list, C.DBUS_TYPE_STRING, voidptr(&text))
	}
	C.dbus_message_iter_close_container(&args, &list)
	flags := u32(0)
	C.dbus_message_iter_append_basic(&args, C.DBUS_TYPE_UINT32, voidptr(&flags))
	reply := C.dbus_connection_send_with_reply_and_block(conn, msg, -1, &err)
	C.dbus_message_unref(msg)
	if reply == unsafe { nil } {
		return error('cannot monitor notifications: ${unsafe { cstring_to_vstring(err.message) }}')
	}
	C.dbus_message_unref(reply)
	return conn
}

struct Notification {
	event Event
	app   string
}

// classify reads the call type, the app's name and the "replaces" id. It never
// reads the notification's title or text.
fn classify(msg &C.DBusMessage) Notification {
	is_gtk := C.dbus_message_is_method_call(msg, c'org.gtk.Notifications', c'AddNotification') != 0
	if !is_gtk
		&& C.dbus_message_is_method_call(msg, c'org.freedesktop.Notifications', c'Notify') == 0 {
		return Notification{}
	}
	// Notify(app_name string, replaces_id u32, ...)
	// AddNotification(app_id string, ...)
	args := C.DBusMessageIter{}
	mut app := ''
	if C.dbus_message_iter_init(msg, &args) != 0
		&& C.dbus_message_iter_get_arg_type(&args) == C.DBUS_TYPE_STRING {
		text := &char(unsafe { nil })
		C.dbus_message_iter_get_basic(&args, voidptr(&text))
		app = unsafe { cstring_to_vstring(text) }.trim_space().limit(100)
	}
	if app == '' {
		app = 'Unknown app'
	}
	replaces := u32(0)
	if !is_gtk && C.dbus_message_iter_next(&args) != 0
		&& C.dbus_message_iter_get_arg_type(&args) == C.DBUS_TYPE_UINT32 {
		C.dbus_message_iter_get_basic(&args, voidptr(&replaces))
	}
	return Notification{
		event: if replaces == 0 { .arrived } else { .updated }
		app:   app
	}
}
