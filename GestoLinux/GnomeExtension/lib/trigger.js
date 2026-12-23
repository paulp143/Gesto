// The gesture trigger as far as only the compositor can see it: the modifier questions of the daemon, the binding of
// a key alone, the movement with modifiers alone, and the grab that shows when keys come up. Under Wayland a key
// release reaches only the focused app, so the extension takes the keyboard for that moment with its own invisible
// element. Keys that arrive during the grab are read for their release only and then dropped; no key code ever goes
// to the daemon. What happens when is decided in lib/logic/trigger-state.js.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import Shell from 'gi://Shell';
import St from 'gi://St';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {ALT, CONTROL, SHIFT, SUPER, matches} from './logic/modifiers.js';
import {playWithModifiers} from './logic/replay.js';
import {TriggerState, WAIT_ACTION_MODE, XKB_OFFSET} from './logic/trigger-state.js';

const ACCELERATOR_NAMES = [[CONTROL, '<Control>'], [ALT, '<Alt>'], [SHIFT, '<Shift>'], [SUPER, '<Super>']];

export class TriggerControl {
    /** `send(message)` sends to the daemon over the main connection. */
    constructor({send, onError}) {
        this._onError = onError;
        this._element = null;
        this._eventSignal = 0;
        this._grab = null;
        this._timer = 0;
        this._rebindTimer = 0;
        this._action = 0;
        this._bindingName = null;
        this._activationSignal = 0;
        this._tracker = null;
        this._motionSignal = 0;
        this._keyboard = null;
        this._state = new TriggerState({
            grab: isStroke => this._takeGrab(isStroke),
            release: () => this._releaseGrab(),
            startTimer: milliseconds => this._startTimer(milliseconds),
            stopTimer: () => this._stopTimer(),
            bind: (code, mask) => this._bind(code, mask),
            unbind: () => this._unbind(),
            track: () => this._track(),
            untrack: () => this._untrack(),
            playKey: (code, missing) => this._playKey(code, missing),
            isModal: () => Main.actionMode !== Shell.ActionMode.NORMAL,
            startRebindTimer: milliseconds => this._startRebindTimer(milliseconds),
            stopRebindTimer: () => this._stopRebindTimer(),
            modifierState: () => this._modifierState(),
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
            else if (message.type === 'trigger-watch')
                this._state.watch(message.kind, message.code, message.mask);
            else if (message.type === 'trigger-replay')
                this._state.replay();
        });
    }

    /** The daemon is gone: nothing will ask for the grab to end, and the key belongs to the apps again. */
    disconnected() {
        this._guard(() => this._state.reset());
    }

    disable() {
        this.disconnected();
        // Also when the state machine did not get that far.
        this._releaseEverything();
        this._keyboard?.run_dispose();
        this._keyboard = null;
    }

    _releaseEverything() {
        for (const release of [
            () => this._releaseGrab(), () => this._stopTimer(), () => this._stopRebindTimer(),
            () => this._unbind(), () => this._untrack(),
        ]) {
            try {
                release();
            } catch (error) {
                this._onError(error);
            }
        }
    }

    _modifierState() {
        const [, , state] = global.get_pointer();
        return state;
    }

    // The grab

    _takeGrab(isStroke) {
        this._releaseGrab();
        this._element = new St.Widget({reactive: true, can_focus: true, width: 1, height: 1});
        Main.uiGroup.add_child(this._element);
        this._eventSignal = this._element.connect('captured-event', (_element, event) => {
            this._guard(() => this._onEvent(event));
            return Clutter.EVENT_STOP;
        });
        // No action mode for a stroke: a shortcut of the shell, such as the window switcher, must not open above the
        // grab. A wait has a mode of its own (see WAIT_ACTION_MODE): there the own binding and the bindings for every
        // mode work, and the second press of a trigger key with modifiers, which are still held, is not lost.
        this._grab = Main.pushModal(this._element, {actionMode: isStroke ? Shell.ActionMode.NONE : WAIT_ACTION_MODE});
        // The first grab on the stage takes the seat and every later one, also above an open menu of the shell,
        // reports the same state. Without the keyboard no release would arrive.
        if ((this._grab.get_seat_state() & Clutter.GrabState.KEYBOARD) === 0) {
            this._releaseGrab();
            return false;
        }
        return true;
    }

    _onEvent(event) {
        if (event.type() === Clutter.EventType.KEY_RELEASE)
            this._state.keyReleased(this._modifierState(), event.get_key_symbol(), event.get_key_code());
        else if (event.type() === Clutter.EventType.KEY_PRESS)
            this._state.keyPressed(this._modifierState(), event.get_key_code());
        else
            this._state.movedInGrab(this._modifierState());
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

    // A key alone

    _bind(code, mask) {
        this._unbind();
        const prefix = ACCELERATOR_NAMES.filter(([bit]) => (mask & bit) !== 0).map(([, name]) => name).join('');
        const action = global.display.grab_accelerator(
            `${prefix}0x${(code + XKB_OFFSET).toString(16)}`, Meta.KeyBindingFlags.IGNORE_AUTOREPEAT);
        if (action === Meta.KeyBindingAction.NONE)
            return false;
        this._action = action;
        this._bindingName = Meta.external_binding_name_for_action(action);
        // Without this the shell filters the key out. Also for the grab of a wait, which has a mode of its own.
        Main.wm.allowKeybinding(this._bindingName, Shell.ActionMode.NORMAL | WAIT_ACTION_MODE);
        this._activationSignal = global.display.connect('accelerator-activated', (_display, activated) => {
            if (activated === this._action)
                this._guard(() => this._state.activated());
        });
        return true;
    }

    _unbind() {
        if (this._activationSignal !== 0)
            global.display.disconnect(this._activationSignal);
        this._activationSignal = 0;
        if (this._action === 0)
            return;
        const action = this._action;
        this._action = 0;
        Main.wm.allowKeybinding(this._bindingName, Shell.ActionMode.NONE);
        this._bindingName = null;
        global.display.ungrab_accelerator(action);
    }

    _playKey(code, missing) {
        this._keyboard ??= Clutter.get_default_backend().get_default_seat()
            .create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
        let time = GLib.get_monotonic_time();
        playWithModifiers(code, missing, (key, isPressed) => {
            time += 1000;
            this._keyboard.notify_key(time, key, isPressed ? Clutter.KeyState.PRESSED : Clutter.KeyState.RELEASED);
        });
    }

    _startRebindTimer(milliseconds) {
        this._stopRebindTimer();
        this._rebindTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, milliseconds, () => {
            this._rebindTimer = 0;
            this._guard(() => this._state.rebind());
            return GLib.SOURCE_REMOVE;
        });
    }

    _stopRebindTimer() {
        if (this._rebindTimer !== 0)
            GLib.source_remove(this._rebindTimer);
        this._rebindTimer = 0;
    }

    // Modifiers alone

    /** Connected only while modifiers alone are the trigger, so no other setting costs anything at a movement. */
    _track() {
        this._untrack();
        this._tracker = Meta.CursorTracker.get_for_display(global.display);
        this._tracker.track_position?.();
        this._motionSignal = this._tracker.connect('position-invalidated', () => {
            this._guard(() => {
                const [x, y, state] = global.get_pointer();
                this._state.pointerMoved(x, y, state);
            });
        });
    }

    _untrack() {
        if (this._tracker === null)
            return;
        const tracker = this._tracker;
        this._tracker = null;
        if (this._motionSignal !== 0)
            tracker.disconnect(this._motionSignal);
        this._motionSignal = 0;
        tracker.untrack_position?.();
    }

    /** No error may reach the shell, and none may leave a grab or a binding behind. */
    _guard(body) {
        try {
            body();
        } catch (error) {
            this._onError(error);
            try {
                this._state.failed();
            } catch (secondError) {
                this._onError(secondError);
            }
            this._releaseEverything();
        }
    }
}
