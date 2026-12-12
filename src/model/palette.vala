// SPDX-License-Identifier: GPL-2.0-or-later
//
// The switcher's colors. They follow the labwc titlebar theme (on Budgie: the
// "Labwc Compositor Theme" setting), so the switcher matches window headers.
// Without a labwc theme file the GTK theme's colors are used.

namespace AltTab {
	public class Palette : Object {
		const double BG_ALPHA = 0.90;
		const double HOVER_ALPHA = 0.12;
		const double BORDER_ALPHA = 0.08;

		// CSS color expressions
		public string background { get; construct; }
		public string text { get; construct; }
		public string hover { get; construct; }
		public string border { get; construct; }

		public Palette(string background, string text, string hover, string border) {
			Object(background: background, text: text, hover: hover, border: border);
		}

		public static string[] themerc_paths() {
			string cfg = Environment.get_user_config_dir();
			return {
				Path.build_filename(cfg, "budgie-desktop", "labwc", "themerc-override"),
				Path.build_filename(cfg, "labwc", "themerc-override"),
			};
		}

		public static Palette from_gtk() {
			return new Palette(
				"alpha(@theme_bg_color, %s)".printf(css_number(BG_ALPHA)),
				"@theme_fg_color",
				"alpha(@theme_fg_color, %s)".printf(css_number(HOVER_ALPHA)),
				"alpha(@theme_fg_color, %s)".printf(css_number(BORDER_ALPHA)));
		}

		// The first themerc-override that exists, or null if none has usable colors
		public static Palette? from_labwc() {
			foreach (unowned string path in themerc_paths()) {
				string? contents = Util.read_text(path);
				if (contents == null) continue;
				var t = Util.parse_pairs(contents, ":");
				string? bg = t.lookup("window.active.title.bg.color") ?? t.lookup("osd.bg.color");
				string? fg = t.lookup("window.active.label.text.color") ?? t.lookup("osd.label.text.color");
				string? background = to_rgba(bg, BG_ALPHA);
				string? text = to_rgba(fg, 1.0);
				if (background == null || text == null) return null;
				debug("colors from %s", path);
				return new Palette(background, text, to_rgba(fg, HOVER_ALPHA), to_rgba(fg, BORDER_ALPHA));
			}
			return null;
		}

		public static Palette current() {
			return from_labwc() ?? from_gtk();
		}

		// "#rgb", "#rrggbb" or "#rrggbbaa" -> "rgba(r,g,b,a)", alpha multiplied by `alpha`
		private static string? to_rgba(string? hex, double alpha) {
			if (hex == null) return null;
			string h = hex.strip();
			if (!h.has_prefix("#")) return null;
			h = h.substring(1);
			if (h.length == 3) h = "%c%c%c%c%c%c".printf(h[0], h[0], h[1], h[1], h[2], h[2]);
			if (h.length != 6 && h.length != 8) return null;

			uint64 rgba[4] = { 0, 0, 0, 255 };
			for (int i = 0; i < h.length / 2; i++) {
				if (!uint64.try_parse(h.substring(i * 2, 2), out rgba[i], null, 16)) return null;
			}

			return "rgba(%d,%d,%d,%s)".printf((int) rgba[0], (int) rgba[1], (int) rgba[2],
				css_number(rgba[3] / 255.0 * alpha));
		}

		// Always a "." decimal point, whatever the locale
		private static string css_number(double d) {
			char[] buf = new char[double.DTOSTR_BUF_SIZE];
			return d.to_str(buf);
		}
	}
}
