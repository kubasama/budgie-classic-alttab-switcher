// SPDX-License-Identifier: GPL-2.0-or-later

namespace AltTab {
	// One app icon in the grid
	class Tile : Gtk.EventBox {
		const int ICON_SIZE = 48;

		public signal void clicked();

		public bool selected {
			set { toggle_class("selected", value); }
		}

		public Tile(Icon icon) {
			visible_window = true;
			add_events(Gdk.EventMask.ENTER_NOTIFY_MASK | Gdk.EventMask.LEAVE_NOTIFY_MASK);
			get_style_context().add_class("tile");

			var image = new Gtk.Image.from_gicon(icon, Gtk.IconSize.DIALOG);
			image.pixel_size = ICON_SIZE;
			image.margin = 10;
			add(image);
		}

		private void toggle_class(string name, bool on) {
			if (on) {
				get_style_context().add_class(name);
			} else {
				get_style_context().remove_class(name);
			}
		}

		public override bool enter_notify_event(Gdk.EventCrossing event) {
			toggle_class("hover", true);
			return false;
		}

		public override bool leave_notify_event(Gdk.EventCrossing event) {
			toggle_class("hover", false);
			return false;
		}

		public override bool button_release_event(Gdk.EventButton event) {
			clicked();
			return true;
		}
	}
}
