// One empty GTK 4 window with a given application id, so that a test has a window that takes the focus. GNOME Shell
// reports the id as the window's WM_CLASS.
// With GESTO_WINDOW_INPUT_LOG set, the window is maximized and prints every key ("key <keyval>") and click ("click")
// that reaches it.
// With GESTO_WINDOW_SELECTION=<word>, the window holds a text field with that word, which Ctrl+A selects.
// Usage: gjs -m window.js <application id>

import GLib from 'gi://GLib';
import Gtk from 'gi://Gtk?version=4.0';

const [id] = ARGV;
GLib.set_prgname(id);
const application = new Gtk.Application({application_id: id});
application.connect('activate', () => {
    const window = new Gtk.ApplicationWindow({application});
    if (GLib.getenv('GESTO_WINDOW_INPUT_LOG')) {
        const keys = new Gtk.EventControllerKey({propagation_phase: Gtk.PropagationPhase.CAPTURE});
        keys.connect('key-pressed', (_controller, keyval) => {
            print(`key ${keyval}`);
            return false;
        });
        window.add_controller(keys);
        const clicks = new Gtk.GestureClick({propagation_phase: Gtk.PropagationPhase.CAPTURE});
        clicks.connect('pressed', () => print('click'));
        window.add_controller(clicks);
        window.maximize();
    }
    const word = GLib.getenv('GESTO_WINDOW_SELECTION');
    if (word) {
        const entry = new Gtk.Entry({text: word});
        window.set_child(entry);
        window.present();
        entry.grab_focus_without_selecting();
        return;
    }
    window.present();
});
application.run([]);
