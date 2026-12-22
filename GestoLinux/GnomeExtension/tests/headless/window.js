// One empty GTK 4 window with a given application id, so that a test has a window that takes the focus. GNOME Shell
// reports the id as the window's WM_CLASS.
// Usage: gjs -m window.js <application id>

import GLib from 'gi://GLib';
import Gtk from 'gi://Gtk?version=4.0';

const [id] = ARGV;
GLib.set_prgname(id);
const application = new Gtk.Application({application_id: id});
application.connect('activate', () => new Gtk.ApplicationWindow({application}).present());
application.run([]);
