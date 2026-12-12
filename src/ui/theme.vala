// SPDX-License-Identifier: GPL-2.0-or-later
//
// The switcher's CSS: layout, colors from Palette (the selection always uses
// the GTK accent color), and ~/.config/budgie-classic-alttab-switcher/style.css
// on top. Reloads when any of them change.

namespace AltTab {
	const string LAYOUT_CSS = """
		window.budgie-classic-alttab-switcher { background-color: transparent; }
		window.budgie-classic-alttab-switcher > box {
			border-radius: 10px;
			padding: 10px;
		}
		window.budgie-classic-alttab-switcher .tile {
			padding: 4px;
			border-radius: 6px;
			background-color: transparent;
		}
		window.budgie-classic-alttab-switcher .tile.selected {
			background-color: @theme_selected_bg_color;
		}
		window.budgie-classic-alttab-switcher label.title {
			font-weight: 600;
			margin: 8px 6px 2px 6px;
		}
	""";

	// background, border, text, hover
	const string COLORS_CSS = """
		window.budgie-classic-alttab-switcher > box {
			background-color: %s;
			border: 1px solid %s;
		}
		window.budgie-classic-alttab-switcher label { color: %s; }
		window.budgie-classic-alttab-switcher .tile.hover:not(.selected) { background-color: %s; }
	""";

	class Theme : Object {
		const string USER_CSS_FILE = "style.css";

		private Gtk.CssProvider color_provider = new Gtk.CssProvider();
		private Gtk.CssProvider user_provider = new Gtk.CssProvider();
		private GenericArray<FileMonitor> monitors = new GenericArray<FileMonitor>();

		public static string user_css_path() {
			return Util.config_file(USER_CSS_FILE);
		}

		public Theme(Gdk.Screen screen) {
			var layout_provider = new Gtk.CssProvider();
			load(layout_provider, LAYOUT_CSS);
			Gtk.StyleContext.add_provider_for_screen(screen, layout_provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
			Gtk.StyleContext.add_provider_for_screen(screen, color_provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
			Gtk.StyleContext.add_provider_for_screen(screen, user_provider, Gtk.STYLE_PROVIDER_PRIORITY_USER);

			load_colors();
			load_user_css();

			foreach (unowned string path in Palette.themerc_paths()) {
				watch(Path.get_dirname(path), (name) => {
					if (name == "themerc-override") load_colors();
				});
			}
			watch(Util.config_dir(), (name) => {
				if (name == USER_CSS_FILE) load_user_css();
			});
		}

		private void watch(string dir, owned Util.FileChanged on_change) {
			var m = Util.watch_dir(dir, (owned) on_change);
			if (m != null) monitors.add(m);
		}

		private static void load(Gtk.CssProvider provider, string css) {
			try {
				provider.load_from_data(css);
			} catch (Error e) {
				warning("CSS: %s", e.message);
			}
		}

		private void load_colors() {
			var p = Palette.current();
			load(color_provider, COLORS_CSS.printf(p.background, p.border, p.text, p.hover));
		}

		private void load_user_css() {
			string path = user_css_path();
			if (!FileUtils.test(path, FileTest.EXISTS)) {
				load(user_provider, "");
				return;
			}
			try {
				user_provider.load_from_path(path);
			} catch (Error e) {
				warning("%s: %s", path, e.message);
			}
		}
	}
}
