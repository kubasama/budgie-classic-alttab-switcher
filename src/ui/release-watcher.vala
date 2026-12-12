// SPDX-License-Identifier: GPL-2.0-or-later
//
// Notices that Alt was let go, which ends a switch. A key released before the
// switcher got the keyboard never arrives as an event, so this also polls the
// modifier state.

namespace AltTab {
	class ReleaseWatcher : Object {
		const uint POLL_MS = 50;
		const uint NO_FOCUS_TIMEOUT_MS = 600;
		// If Alt is never seen held after the keyboard arrives, treat it as a quick tap
		const int64 DEFAULT_QUICK_TAP_MS = 250;

		// Alt is up: switch
		public signal void released();
		// No keyboard, or it was taken away: give up
		public signal void lost();

		private unowned Gtk.Window window;
		private bool running = false;
		private uint poll_id = 0;
		private uint no_focus_id = 0;
		private bool got_focus = false;
		private bool alt_seen = false;
		private int64 focus_time = 0;
		private int64 quick_tap_ms = DEFAULT_QUICK_TAP_MS;

		public ReleaseWatcher(Gtk.Window window) {
			this.window = window;
			string? env = Environment.get_variable("BUDGIE_CLASSIC_ALTTAB_SWITCHER_QUICK_MS");
			if (env != null) quick_tap_ms = int64.max(0, int64.parse(env));

			window.focus_in_event.connect(() => {
				got_focus = true;
				focus_time = get_monotonic_time();
				return false;
			});
			window.focus_out_event.connect(() => {
				if (running && got_focus) lost();
				return false;
			});
		}

		public override void dispose() {
			stop();
			base.dispose();
		}

		public void start() {
			stop();
			running = true;
			got_focus = false;
			alt_seen = false;
			poll_id = Timeout.add(POLL_MS, poll);
			no_focus_id = Timeout.add(NO_FOCUS_TIMEOUT_MS, () => {
				no_focus_id = 0;
				// Without the keyboard there's no way to see Alt being released
				if (running && !got_focus) {
					debug("no keyboard focus, closing");
					lost();
				}
				return Source.REMOVE;
			});
		}

		public void stop() {
			running = false;
			if (poll_id != 0) Source.remove(poll_id);
			if (no_focus_id != 0) Source.remove(no_focus_id);
			poll_id = 0;
			no_focus_id = 0;
		}

		// Key presses carry the modifier state too
		public void note_key(Gdk.EventKey event) {
			if ((event.state & Gdk.ModifierType.MOD1_MASK) != 0) alt_seen = true;
		}

		private bool poll() {
			if (!got_focus) return Source.CONTINUE;

			var mods = (Gdk.ModifierType) Gdk.Keymap.get_for_display(window.get_display()).get_modifier_state();
			if ((mods & Gdk.ModifierType.MOD1_MASK) != 0) {
				alt_seen = true;
				return Source.CONTINUE;
			}

			// Alt released, or never seen held (quick tap, or released before we got the keyboard)
			int64 since_focus_ms = (get_monotonic_time() - focus_time) / 1000;
			if (!alt_seen && since_focus_ms < quick_tap_ms) return Source.CONTINUE;

			debug("Alt is up (seen held: %s)", alt_seen.to_string());
			poll_id = 0;
			released();
			return Source.REMOVE;
		}
	}
}
