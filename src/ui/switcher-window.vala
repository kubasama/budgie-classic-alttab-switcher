// SPDX-License-Identifier: GPL-2.0-or-later
//
// Shows a Switcher: app icons in centered rows, the selected window's title
// underneath. Key presses, clicks and the release of Alt go back to the
// Switcher, which decides what happens.

namespace AltTab {
	public class SwitcherWindow : Gtk.Window {
		const int MAX_PER_ROW = 8;
		const int SPACING = 6;
		const int TITLE_CHARS = 45;

		private Switcher switcher;
		private Theme theme;
		private ReleaseWatcher watcher;

		private Gtk.Box rows_box;
		private Gtk.Label title_label;
		private GenericArray<Tile> tiles = new GenericArray<Tile>();

		// The window is deliberately not attached to the Gtk.Application: GTK
		// would try to export D-Bus properties on it, which fails for a
		// layer-shell surface. The application stays alive through hold().
		public SwitcherWindow(Switcher switcher) {
			Object(type: Gtk.WindowType.TOPLEVEL);
			this.switcher = switcher;

			decorated = false;
			resizable = false;
			skip_taskbar_hint = true;
			skip_pager_hint = true;
			var visual = get_screen().get_rgba_visual();
			if (visual != null) set_visual(visual);

			// Overlay layer, exclusive keyboard while shown, centered (no anchors)
			GtkLayerShell.init_for_window(this);
			GtkLayerShell.set_layer(this, GtkLayerShell.Layer.OVERLAY);
			GtkLayerShell.set_keyboard_mode(this, GtkLayerShell.KeyboardMode.EXCLUSIVE);
			GtkLayerShell.set_namespace(this, Util.APP_NAME);

			get_style_context().add_class(Util.APP_NAME);
			theme = new Theme(get_screen());
			build_layout();

			watcher = new ReleaseWatcher(this);
			watcher.released.connect(() => switcher.commit(Gtk.get_current_event_time()));
			watcher.lost.connect(() => switcher.cancel());

			switcher.opened.connect(on_opened);
			switcher.closed.connect(on_closed);
			switcher.items_changed.connect(build_tiles);
			switcher.selection_changed.connect(show_selection);
		}

		public override void destroy() {
			if (watcher != null) watcher.stop();
			if (switcher != null) SignalHandler.disconnect_by_data(switcher, this);
			base.destroy();
		}

		private void build_layout() {
			var outer = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
			rows_box = new Gtk.Box(Gtk.Orientation.VERTICAL, SPACING);
			rows_box.halign = Gtk.Align.CENTER;

			title_label = new Gtk.Label("");
			title_label.halign = Gtk.Align.START;
			title_label.xalign = 0;
			title_label.ellipsize = Pango.EllipsizeMode.END;
			title_label.single_line_mode = true;
			title_label.width_chars = TITLE_CHARS;
			title_label.max_width_chars = TITLE_CHARS;
			title_label.get_style_context().add_class("title");

			outer.pack_start(rows_box, true, true, 0);
			outer.pack_start(title_label, false, false, 0);
			outer.show_all();
			add(outer);
		}

		/* ---- following the switcher ---- */

		private void on_opened() {
			build_tiles();
			place_on_active_monitor();
			show();
			watcher.start();
		}

		private void on_closed() {
			watcher.stop();
			hide();
			clear_tiles();
		}

		private void clear_tiles() {
			foreach (var row in rows_box.get_children()) row.destroy();
			tiles = new GenericArray<Tile>();
			title_label.label = "";
		}

		private void build_tiles() {
			clear_tiles();

			var items = switcher.items;
			int per_row = items.length.clamp(1, MAX_PER_ROW);
			Gtk.Box? row = null;
			for (int i = 0; i < items.length; i++) {
				if (i % per_row == 0) {
					row = new Gtk.Box(Gtk.Orientation.HORIZONTAL, SPACING);
					row.halign = Gtk.Align.CENTER;
					row.homogeneous = true;
					rows_box.pack_start(row, false, false, 0);
				}
				var tile = new Tile(items[i].icon);
				int index = i;
				tile.clicked.connect(() => {
					switcher.select(index);
					switcher.commit(Gtk.get_current_event_time());
				});
				tiles.add(tile);
				row.pack_start(tile, false, false, 0);
			}
			rows_box.show_all();
			show_selection();

			resize(1, 1);  // shrink to fit when there are fewer windows than last time
		}

		private void show_selection() {
			for (int i = 0; i < tiles.length; i++) tiles[i].selected = i == switcher.selected;
			title_label.label = switcher.current != null ? switcher.current.title : "";
		}

		// Open on the monitor of the window being switched away from
		private void place_on_active_monitor() {
			Gdk.Rectangle want;
			if (!switcher.windows.active_monitor_geometry(out want)) return;

			var display = get_display();
			for (int i = 0; i < display.get_n_monitors(); i++) {
				var monitor = display.get_monitor(i);
				Gdk.Rectangle g = monitor.get_geometry();
				if (g.x == want.x && g.y == want.y && g.width == want.width && g.height == want.height) {
					GtkLayerShell.set_monitor(this, monitor);
					return;
				}
			}
		}

		/* ---- input ---- */

		public override bool key_press_event(Gdk.EventKey event) {
			watcher.note_key(event);
			bool shift = (event.state & Gdk.ModifierType.SHIFT_MASK) != 0;

			switch (event.keyval) {
				case Gdk.Key.Tab:
					switcher.step(shift);
					break;
				case Gdk.Key.ISO_Left_Tab:
				case Gdk.Key.Left:
				case Gdk.Key.Up:
					switcher.step(true);
					break;
				case Gdk.Key.Right:
				case Gdk.Key.Down:
					switcher.step(false);
					break;
				case Gdk.Key.Escape:
					switcher.cancel();
					break;
				case Gdk.Key.Return:
				case Gdk.Key.KP_Enter:
				case Gdk.Key.space:
					switcher.commit(event.time);
					break;
			}
			return true;
		}

		public override bool key_release_event(Gdk.EventKey event) {
			switch (event.keyval) {
				case Gdk.Key.Alt_L:
				case Gdk.Key.Alt_R:
				case Gdk.Key.Meta_L:
				case Gdk.Key.Meta_R:
					switcher.commit(event.time);
					break;
			}
			return true;
		}
	}
}
