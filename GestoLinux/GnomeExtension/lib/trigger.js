// The modifier questions of the daemon, and the grab that shows when the modifiers come up: under Wayland a key
// release reaches only the focused app, so the extension takes the keyboard for that moment with its own invisible
// element. Keys that arrive during the grab are read for their release only and then dropped. When the grab ends is
// decided in lib/logic/trigger-state.js; the one timer is its upper limit.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import Shell from 'gi://Shell';
import St from 'gi://St';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {matches} from './logic/modifiers.js';
import {TriggerState} from './logic/trigger-state.js';

export class TriggerControl {
    /** `send(message)` sends to the daemon over the main connection. */
    constructor({send, onError}) {
        this._onError = onError;
        this._element = null;
        this._eventSignal = 0;
        this._grab = null;
        this._timer = 0;
        this._state = new TriggerState({
            grab: () => this._takeGrab(),
            release: () => this._releaseGrab(),
            startTimer: milliseconds => this._startTimer(milliseconds),
            stopTimer: () => this._stopTimer(),
            send,
        });
    }

    /** `reply(message)` answers on the connection the message came from. */
    handle(message, reply) {
        this._guard(() => {
            if (message.type === 'modifiers-query')
                reply({type: 'modifiers-match', id: message.id, matches: matches(this._modifierState(), message.mask)});
            else if (message.type === 'modifiers-wait')
                this._state.wait(message.id, message.mask, this._modifierState());
            else if (message.type === 'modifiers-wait-cancel')
                this._state.cancelWait(message.id);
        });
    }

    /** The daemon is gone: nothing will ask for the grab to end. */
    disconnected() {
        this._guard(() => this._state.reset());
    }

    disable() {
        this.disconnected();
        // Also when the state machine did not get that far.
        this._releaseGrab();
        this._stopTimer();
    }

    _modifierState() {
        const [, , state] = global.get_pointer();
        return state;
    }

    _takeGrab() {
        this._releaseGrab();
        this._element = new St.Widget({reactive: true, can_focus: true, width: 1, height: 1});
        Main.uiGroup.add_child(this._element);
        this._eventSignal = this._element.connect('captured-event', (_element, event) => {
            this._guard(() => this._onEvent(event));
            return Clutter.EVENT_STOP;
        });
        this._grab = Main.pushModal(this._element, {actionMode: Shell.ActionMode.NORMAL});
        // Another grab, such as an open menu of the shell, may keep the keyboard: then no release would arrive.
        if ((this._grab.get_seat_state() & Clutter.GrabState.KEYBOARD) === 0) {
            this._releaseGrab();
            return false;
        }
        return true;
    }

    _onEvent(event) {
        if (event.type() === Clutter.EventType.KEY_RELEASE)
            this._state.keyReleased(this._modifierState(), event.get_key_symbol());
        else if (event.type() !== Clutter.EventType.KEY_PRESS)
            this._state.moved(this._modifierState());
    }

    /** Safe to call without a grab. */
    _releaseGrab() {
        const [element, grab, signal] = [this._element, this._grab, this._eventSignal];
        this._element = null;
        this._grab = null;
        this._eventSignal = 0;
        if (element === null)
            return;
        try {
            if (grab !== null)
                Main.popModal(grab);
        } finally {
            if (signal !== 0)
                element.disconnect(signal);
            element.destroy();
        }
    }

    _startTimer(milliseconds) {
        this._stopTimer();
        this._timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, milliseconds, () => {
            this._timer = 0;
            this._guard(() => this._state.expired());
            return GLib.SOURCE_REMOVE;
        });
    }

    _stopTimer() {
        if (this._timer !== 0)
            GLib.source_remove(this._timer);
        this._timer = 0;
    }

    /** No error may reach the shell, and none may leave a grab behind. */
    _guard(body) {
        try {
            body();
        } catch (error) {
            this._onError(error);
            try {
                this._releaseGrab();
                this._state.reset();
            } catch (secondError) {
                this._onError(secondError);
            }
        }
    }
}
