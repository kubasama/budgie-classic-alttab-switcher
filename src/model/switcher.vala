// SPDX-License-Identifier: GPL-2.0-or-later
//
// What the switcher is doing, without any drawing: whether it's open, which
// windows it offers and which one is selected. SwitcherWindow shows this and
// passes key presses back.

namespace AltTab {
	public class SwitcherItem : Object {
		public Xfw.Window window { get; construct; }
		public Icon icon { get; construct; }

		public string title {
			owned get { return (window.get_name() ?? "").strip(); }
		}

		public SwitcherItem(Xfw.Window window, Icon icon) {
			Object(window: window, icon: icon);
		}
	}

	public class Switcher : Object {
		// Right after startup the window list arrives asynchronously
		const int64 STARTUP_GRACE_MS = 2000;
		const uint STARTUP_RETRY_MS = 100;

		public WindowList windows { get; construct; }
		public IconResolver icons { get; construct; }

		public GenericArray<SwitcherItem> items { get; private set; default = new GenericArray<SwitcherItem>(); }
		public int selected { get; private set; default = -1; }
		public bool is_open { get; private set; default = false; }

		public SwitcherItem? current {
			get { return selected >= 0 && selected < items.length ? items[selected] : null; }
		}

		public signal void opened();
		public signal void closed();
		// The items were rebuilt while open
		public signal void items_changed();
		public signal void selection_changed();

		private int64 started_at;
		private uint retry_id = 0;

		public Switcher(WindowList windows, IconResolver icons) {
			Object(windows: windows, icons: icons);
		}

		construct {
			started_at = get_monotonic_time();
			windows.window_closed.connect(on_window_closed);
		}

		public override void dispose() {
			if (retry_id != 0) {
				Source.remove(retry_id);
				retry_id = 0;
			}
			if (windows != null) SignalHandler.disconnect_by_data(windows, this);
			base.dispose();
		}

		private void load_items() {
			items = new GenericArray<SwitcherItem>();
			foreach (var w in windows.switchable()) items.add(new SwitcherItem(w, icons.resolve(w).icon));
		}

		/* Every Alt+Tab (backwards = Shift+Alt+Tab): open, or move the selection */
		public void step(bool backwards) {
			if (is_open) {
				int n = items.length;
				int from = selected < 0 ? 0 : selected;
				select(backwards ? (from - 1 + n) % n : (from + 1) % n);
				return;
			}
			if (retry_id != 0) return;  // still waiting for the window list

			load_items();
			int n = items.length;
			if (n == 0) {
				// Started by this very key press: windows are still being announced
				if ((get_monotonic_time() - started_at) / 1000 < STARTUP_GRACE_MS) {
					retry_id = Timeout.add(STARTUP_RETRY_MS, () => {
						retry_id = 0;
						step(backwards);
						return Source.REMOVE;
					});
				}
				return;
			}

			// The first press goes to the previously used window
			selected = n == 1 ? 0 : (backwards ? n - 1 : 1);
			is_open = true;
			debug("show: %d windows", n);
			opened();
		}

		public void select(int index) {
			if (index < 0 || index >= items.length || index == selected) return;
			selected = index;
			if (is_open) selection_changed();
		}

		/* Switch to the selected window */
		public void commit(uint32 time) {
			if (!is_open) return;
			// Activate before hiding. Hiding first would briefly hand the keyboard
			// back to the previous window, and some apps react by raising
			// themselves again. Both requests use the same Wayland connection, so
			// the compositor handles the activation first.
			if (current != null) windows.activate(current.window, time);
			close();
		}

		public void cancel() {
			if (is_open) close();
		}

		private void close() {
			is_open = false;
			items = new GenericArray<SwitcherItem>();
			selected = -1;
			closed();
		}

		// Rebuild without it, keeping the same selection if possible
		private void on_window_closed(Xfw.Window w) {
			if (!is_open) return;
			Xfw.Window? keep = current != null && current.window != w ? current.window : null;

			load_items();
			if (items.length == 0) {
				close();
				return;
			}
			int index = 0;
			for (int i = 0; i < items.length; i++) {
				if (items[i].window == keep) index = i;
			}
			selected = index;
			items_changed();
		}
	}
}
