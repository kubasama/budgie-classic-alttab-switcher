// SPDX-License-Identifier: GPL-2.0-or-later
//
// Finds an icon for a window.
//
// On Wayland, libxfce4windowing only knows the window's app ID, and when no
// .desktop file has exactly that name it falls back to a fuzzy search, which
// picks wrong icons (Heroes of the Storm got its profile uploader's). So its
// answer is used only after every exact match has failed, and never for
// Wine/Proton windows, where the fuzzy search is most often wrong.
//
// Order: icons.conf, Steam by window class, .desktop files, Steam by running
// process, libxfce4windowing, window title.

namespace AltTab {
	public class IconMatch : Object {
		public Icon icon { get; construct; }
		// Where the icon came from, for the `list` command
		public string source { get; construct; }
		internal uint generation;

		public IconMatch(Icon icon, string source) {
			Object(icon: icon, source: source);
		}
	}

	public class IconResolver : Object {
		const string CACHE_KEY = "budgie-classic-alttab-switcher-icon";
		const string OVERRIDES_FILE = "icons.conf";

		private DesktopIndex desktop = new DesktopIndex();
		private SteamLibrary steam = new SteamLibrary();
		// lowercase app ID -> icon, from icons.conf
		private HashTable<string, Icon> overrides = new HashTable<string, Icon>(str_hash, str_equal);
		private FileMonitor? config_monitor;
		// Bumped whenever cached results may be stale
		private uint generation = 1;

		public static string overrides_path() {
			return Util.config_file(OVERRIDES_FILE);
		}

		construct {
			load_overrides();
			desktop.changed.connect(() => generation++);
			config_monitor = Util.watch_dir(Util.config_dir(), (name) => {
				if (name == OVERRIDES_FILE) {
					load_overrides();
					generation++;
				}
			});
		}

		private static Icon icon_from_string(string s) {
			if (s.has_prefix("~/")) {
				return new FileIcon(File.new_for_path(Path.build_filename(Environment.get_home_dir(), s.substring(2))));
			}
			if (Path.is_absolute(s)) return new FileIcon(File.new_for_path(s));
			return new ThemedIcon(s);
		}

		// One "app-id = icon-name or /path/to/image" per line, # for comments
		private void load_overrides() {
			overrides.remove_all();
			Util.parse_pairs(Util.read_text(overrides_path()), "=").foreach((id, icon) => {
				overrides.insert(id.down(), icon_from_string(icon));
			});
		}

		public static string[] class_ids(Xfw.Window w) {
			string[] ids = {};
			unowned string[]? raw = w.get_class_ids();
			if (raw != null) {
				foreach (unowned string s in raw) {
					if (s != null && s != "") ids += s;
				}
			}
			return ids;
		}

		// The answer is kept on the window until the icon index or icons.conf changes
		public IconMatch resolve(Xfw.Window w) {
			IconMatch? cached = w.get_data<IconMatch>(CACHE_KEY);
			if (cached != null && cached.generation == generation) return cached;

			IconMatch? found = find(w);
			if (found == null) {
				// Not cached: a Steam game's process can show up after its window
				return new IconMatch(new ThemedIcon("application-x-executable"), "not found");
			}
			found.generation = generation;
			w.set_data<IconMatch>(CACHE_KEY, found);
			return found;
		}

		private IconMatch? find(Xfw.Window w) {
			string[] ids = class_ids(w);

			foreach (unowned string id in ids) {
				Icon? icon = overrides.lookup(id.down());
				if (icon != null) return new IconMatch(icon, "icons.conf");
			}

			foreach (unowned string id in ids) {
				string? app = SteamLibrary.id_from_class(id);
				if (app == null) continue;
				IconMatch? m = steam.icon(app, desktop.steam_launcher(app));
				if (m != null) return m;
			}

			IconMatch? m = from_desktop_files(ids);
			if (m != null) return m;

			string? running = steam.running_app_id(ids);
			if (running != null) {
				m = steam.icon(running, desktop.steam_launcher(running));
				if (m != null) return m;
			}

			if (!is_windows_program(ids)) {
				unowned Xfw.Application? app = w.get_application();
				Icon? icon = app != null ? app.get_gicon() : null;
				if (icon != null && !is_fallback(icon)) return new IconMatch(icon, "libxfce4windowing");
			}

			return from_title(w.get_name());
		}

		// Exact names first for every app ID, then the looser ones
		private IconMatch? from_desktop_files(string[] ids) {
			foreach (bool loose in new bool[] { false, true }) {
				foreach (unowned string id in ids) {
					foreach (unowned string key in AppKey.variants(id)) {
						Icon? icon = loose ? desktop.lookup_loose(key) : desktop.lookup_exact(key);
						if (icon != null) return new IconMatch(icon, ".desktop");
					}
				}
			}
			return null;
		}

		// The whole title as an app name, or its last part ("notes.txt - Text Editor")
		private IconMatch? from_title(string? raw) {
			string title = (raw ?? "").strip();
			if (title == "") return null;
			string[] candidates = { title };
			foreach (unowned string sep in new string[] { " — ", " – ", " - ", " | " }) {
				int at = title.last_index_of(sep);
				if (at > 0) candidates += title.substring(at + sep.length);
			}
			foreach (unowned string c in candidates) {
				Icon? icon = desktop.lookup_any(c);
				if (icon != null) return new IconMatch(icon, "window title");
			}
			return null;
		}

		private static bool is_windows_program(string[] ids) {
			foreach (unowned string id in ids) {
				string l = id.down();
				if (l.has_suffix(".exe") || l.has_prefix("steam_app_") || l.has_prefix("steam_proton")) return true;
			}
			return false;
		}

		// libxfce4windowing's generic icons (XFW_*_FALLBACK_ICON_NAME)
		private static bool is_fallback(Icon icon) {
			var themed = icon as ThemedIcon;
			if (themed == null) return false;
			unowned string[] names = themed.get_names();
			return names.length > 0 &&
				(names[0] == "application-x-executable-symbolic" || names[0] == "window-maximize-symbolic");
		}
	}
}
