// SPDX-License-Identifier: GPL-2.0-or-later
//
// Icons for games started by Steam.
//
// Proton games usually get the window class steam_app_<id>. Native games keep
// their own class (Crusader Kings III is just "ck3"), so those are found
// through the process: Steam puts SteamAppId / SteamGameId in the environment
// of everything it launches.

namespace AltTab {
	public class SteamLibrary : Object {
		private string[]? roots_cache = null;

		/* ---- app IDs ---- */

		private static bool all_digits(string s) {
			if (s == "") return false;
			for (int i = 0; i < s.length; i++) {
				if (!s[i].isdigit()) return false;
			}
			return true;
		}

		// Non-Steam shortcuts have a 64-bit game ID; the upper half is the app ID
		// their files are named after. "0" means no app.
		private static string? app_id(string? digits) {
			if (digits == null || !all_digits(digits)) return null;
			uint64 n = uint64.parse(digits);
			if (n > uint32.MAX) n >>= 32;
			return n == 0 ? null : n.to_string();
		}

		// "steam_app_1091500" -> "1091500"
		public static string? id_from_class(string class_id) {
			string c = class_id.down();
			if (!c.has_prefix("steam_app_")) return null;
			return app_id(c.substring("steam_app_".length));
		}

		// "steam steam://rungameid/1091500" -> "1091500"
		public static string? id_from_commandline(string? cmdline) {
			if (cmdline == null) return null;
			int i = cmdline.index_of("rungameid/");
			if (i < 0) return null;
			int start = i + "rungameid/".length;
			int end = start;
			while (end < cmdline.length && cmdline[end].isdigit()) end++;
			return app_id(cmdline.substring(start, end - start));
		}

		/* ---- running games ---- */

		// NUL-separated file -> its entries
		private static string[] read_nul_list(string path) {
			uint8[] data;
			try {
				if (!FileUtils.get_data(path, out data)) return {};
			} catch (FileError e) {
				return {};
			}
			string[] items = {};
			var sb = new StringBuilder();
			foreach (uint8 b in data) {
				if (b == 0) {
					items += sb.str;
					sb.truncate();
				} else {
					sb.append_c((char) b);
				}
			}
			if (sb.len > 0) items += sb.str;
			return items;
		}

		private static string? app_id_from_environ(string pid) {
			string? app = null, game = null;
			foreach (unowned string entry in read_nul_list("/proc/%s/environ".printf(pid))) {
				if (entry.has_prefix("SteamAppId=")) app = entry.substring("SteamAppId=".length);
				else if (entry.has_prefix("SteamGameId=")) game = entry.substring("SteamGameId=".length);
			}
			return app_id(app) ?? app_id(game);
		}

		// Short name, program file and argv[0]. For Proton games argv[0] is the
		// Windows path of the .exe ("C:\...\HeroesOfTheStorm_x64.exe").
		private static string[] process_names(string pid) {
			string[] names = {};
			string? comm = Util.read_text("/proc/%s/comm".printf(pid));
			if (comm != null) names += comm.strip();
			try {
				names += Path.get_basename(FileUtils.read_link("/proc/%s/exe".printf(pid)));
			} catch (FileError e) {
				// not ours to read
			}
			string[] argv = read_nul_list("/proc/%s/cmdline".printf(pid));
			if (argv.length > 0) {
				string arg0 = argv[0].replace("\\", "/");
				names += Path.get_basename(arg0);
			}
			return names;
		}

		// The Steam app whose running process has the same name as one of the window's app IDs
		public string? running_app_id(string[] class_ids) {
			var wanted = new GenericSet<string>(str_hash, str_equal);
			foreach (unowned string id in class_ids) {
				foreach (unowned string key in AppKey.variants(id)) wanted.add(key);
			}
			if (wanted.length == 0) return null;

			try {
				var proc = Dir.open("/proc");
				unowned string? pid;
				while ((pid = proc.read_name()) != null) {
					if (!all_digits(pid)) continue;
					string? app = app_id_from_environ(pid);
					if (app == null) continue;
					foreach (unowned string name in process_names(pid)) {
						if (wanted.contains(AppKey.normalize(name))) return app;
					}
				}
			} catch (FileError e) {
				debug("no /proc: %s", e.message);
			}
			return null;
		}

		/* ---- icon files ---- */

		// Native, ~/.steam symlinks and Flatpak installs; looked up once
		private unowned string[] roots() {
			if (roots_cache != null) return roots_cache;
			string home = Environment.get_home_dir();
			string[] candidates = {
				Path.build_filename(Environment.get_user_data_dir(), "Steam"),
				Path.build_filename(home, ".steam", "steam"),
				Path.build_filename(home, ".steam", "root"),
				Path.build_filename(home, ".var", "app", "com.valvesoftware.Steam", ".local", "share", "Steam"),
				Path.build_filename(home, ".var", "app", "com.valvesoftware.Steam", "data", "Steam"),
			};
			string[] found = {};
			foreach (unowned string c in candidates) {
				if (!FileUtils.test(c, FileTest.IS_DIR)) continue;
				string real = Posix.realpath(c) ?? c;
				if (!(real in found)) found += real;
			}
			roots_cache = found;
			return roots_cache;
		}

		private static FileIcon? existing(string path) {
			return FileUtils.test(path, FileTest.EXISTS) ? new FileIcon(File.new_for_path(path)) : null;
		}

		// root/userdata/<each user>/<rest>
		private static string[] per_user(string root, string rest) {
			string[] paths = {};
			try {
				var dir = Dir.open(Path.build_filename(root, "userdata"));
				unowned string? user;
				while ((user = dir.read_name()) != null) {
					paths += Path.build_filename(root, "userdata", user, rest);
				}
			} catch (FileError e) {
				// no userdata
			}
			return paths;
		}

		private static bool is_hash_name(string name) {
			if (name.last_index_of(".") != 40) return false;
			for (int i = 0; i < 40; i++) {
				if (!name[i].isxdigit()) return false;
			}
			return true;
		}

		// The game's small icon in Steam's library cache. Newer Steam keeps it as
		// librarycache/<id>/<sha1>.jpg next to the header and cover art (the icon
		// is the smallest of them); older Steam used librarycache/<id>_icon.jpg.
		private static Icon? cache_icon(string root, string id) {
			string cache = Path.build_filename(root, "appcache", "librarycache");
			string? best = null;
			int64 best_size = int64.MAX;
			try {
				var e = File.new_for_path(Path.build_filename(cache, id))
					.enumerate_children("standard::name,standard::size", FileQueryInfoFlags.NONE);
				FileInfo? info;
				while ((info = e.next_file()) != null) {
					if (is_hash_name(info.get_name()) && info.get_size() < best_size) {
						best_size = info.get_size();
						best = Path.build_filename(cache, id, info.get_name());
					}
				}
				e.close();
			} catch (Error err) {
				// no folder for this game
			}
			if (best != null) return new FileIcon(File.new_for_path(best));
			return existing(Path.build_filename(cache, id + "_icon.jpg"));
		}

		// Custom icons set in Steam's library
		private static Icon? grid_icon(string root, string id) {
			foreach (unowned string ext in new string[] { "png", "jpg", "ico" }) {
				foreach (unowned string path in per_user(root, "config/grid/%s_icon.%s".printf(id, ext))) {
					Icon? icon = existing(path);
					if (icon != null) return icon;
				}
			}
			return null;
		}

		// Index of `key` written as <type byte> key <NUL> in binary KeyValues, or -1
		private static int find_key(uint8[] data, uint8 type, string key, int from, int to) {
			int n = key.length;
			for (int i = from; i + n + 2 <= to; i++) {
				if (data[i] != type || data[i + n + 1] != 0) continue;
				bool match = true;
				for (int j = 0; j < n && match; j++) {
					match = ((char) data[i + 1 + j]).tolower() == key[j];
				}
				if (match) return i;
			}
			return -1;
		}

		// The icon picked for a non-Steam game, from userdata/<user>/config/shortcuts.vdf.
		// Each entry has 0x02 "appid" NUL <uint32 LE> and 0x01 "icon" NUL <path> NUL.
		private static Icon? shortcut_icon(string root, string id) {
			uint32 want = (uint32) uint64.parse(id);
			foreach (unowned string path in per_user(root, "config/shortcuts.vdf")) {
				uint8[] data;
				try {
					if (!FileUtils.get_data(path, out data)) continue;
				} catch (FileError e) {
					continue;
				}
				int at = find_key(data, 0x02, "appid", 0, data.length);
				while (at >= 0 && at + 11 <= data.length) {
					int value = at + 7;
					uint32 got = data[value] | (data[value + 1] << 8) | (data[value + 2] << 16) | (data[value + 3] << 24);
					int next = find_key(data, 0x02, "appid", value + 4, data.length);
					int end = next >= 0 ? next : data.length;
					if (got == want) {
						int icon_at = find_key(data, 0x01, "icon", value + 4, end);
						if (icon_at < 0) break;
						var sb = new StringBuilder();
						for (int i = icon_at + 6; i < end && data[i] != 0; i++) sb.append_c((char) data[i]);
						string file = sb.str.strip().replace("\"", "");
						// An .exe as icon means "use the program's own icon", which GTK can't read
						if (file == "" || file.down().has_suffix(".exe")) break;
						Icon? icon = existing(file);
						if (icon != null) return icon;
						break;
					}
					at = next;
				}
			}
			return null;
		}

		// `launcher` is the icon of a .desktop file that starts this game, if any
		public IconMatch? icon(string id, Icon? launcher) {
			// Desktop shortcuts made by Steam install steam_icon_<id> into the icon theme
			string themed = "steam_icon_" + id;
			if (Gtk.IconTheme.get_default().has_icon(themed)) {
				return new IconMatch(new ThemedIcon(themed), "Steam shortcut icon");
			}
			if (launcher != null) return new IconMatch(launcher, "Steam launcher (.desktop)");

			foreach (unowned string root in roots()) {
				Icon? i = grid_icon(root, id);
				if (i != null) return new IconMatch(i, "Steam custom icon");
				i = shortcut_icon(root, id);
				if (i != null) return new IconMatch(i, "Steam non-Steam game icon");
				i = cache_icon(root, id);
				if (i != null) return new IconMatch(i, "Steam library cache");
			}
			return null;
		}
	}
}
