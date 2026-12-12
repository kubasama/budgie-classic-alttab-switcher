// SPDX-License-Identifier: GPL-2.0-or-later
//
// The open windows, most recently used first, and which of them the switcher
// shows.

namespace AltTab {
	public class WindowList : Object {
		private Xfw.Screen screen;
		private GLib.Settings? wm_settings;
		// Entries are removed in on_closed()
		private List<unowned Xfw.Window> recency = new List<unowned Xfw.Window>();

		public signal void window_closed(Xfw.Window w);

		construct {
			// The "Show all windows in tab switcher" option, where Budgie provides it
			wm_settings = Util.open_settings("com.solus-project.budgie-wm");
			screen = Xfw.Screen.get_default();

			// Wayland doesn't expose stacking order; this is only a starting guess
			unowned List<Xfw.Window>? stacked = screen.get_windows_stacked();
			if (stacked != null) {
				foreach (unowned Xfw.Window w in stacked) recency.prepend(w);
			}

			screen.window_opened.connect(on_opened);
			screen.window_closed.connect(on_closed);
			screen.active_window_changed.connect(on_active_changed);
		}

		public override void dispose() {
			if (screen != null) SignalHandler.disconnect_by_data(screen, this);
			base.dispose();
		}

		private void on_opened(Xfw.Window w) {
			if (recency.index(w) < 0) recency.prepend(w);
		}

		private void on_active_changed(Xfw.Window? previous) {
			unowned Xfw.Window? active = screen.get_active_window();
			if (active == null) return;
			recency.remove(active);
			recency.prepend(active);
		}

		private void on_closed(Xfw.Window w) {
			recency.remove(w);
			window_closed(w);
		}

		/* ---- filtering ---- */

		private bool all_workspaces() {
			return wm_settings != null && wm_settings.get_boolean("show-all-windows-tabswitcher");
		}

		private unowned Xfw.Workspace? active_workspace() {
			unowned List<Xfw.WorkspaceGroup>? groups = screen.get_workspace_manager().list_workspace_groups();
			return groups != null ? groups.data.get_active_workspace() : null;
		}

		// Compositors that don't report workspaces (like labwc today) show every window
		public bool is_switchable(Xfw.Window w) {
			if (w.is_skip_tasklist() || w.is_skip_pager()) return false;
			if (all_workspaces()) return true;

			unowned Xfw.Workspace? active = active_workspace();
			unowned Xfw.Workspace? ws = w.get_workspace();
			return active == null || ws == null || ws.get_id() == active.get_id();
		}

		// Most recently used first
		public Xfw.Window[] all() {
			Xfw.Window[] list = {};
			foreach (unowned Xfw.Window w in recency) list += w;
			return list;
		}

		public Xfw.Window[] switchable() {
			Xfw.Window[] list = {};
			foreach (unowned Xfw.Window w in recency) {
				if (is_switchable(w)) list += w;
			}
			return list;
		}

		/* ---- acting on windows ---- */

		// Geometry of the monitor showing the focused window
		public bool active_monitor_geometry(out Gdk.Rectangle geometry) {
			geometry = {};
			unowned Xfw.Window? active = screen.get_active_window();
			unowned List<Xfw.Monitor>? monitors = active != null ? active.get_monitors() : null;
			if (monitors == null) return false;
			geometry = monitors.data.get_logical_geometry();
			return true;
		}

		public void activate(Xfw.Window w, uint32 time) {
			debug("activate: %s", w.get_name() ?? "?");
			unowned List<Xfw.Seat>? seats = screen.get_seats();
			try {
				w.activate(seats != null ? seats.data : null, time);
			} catch (Error e) {
				warning("Could not activate window: %s", e.message);
			}
		}
	}
}
