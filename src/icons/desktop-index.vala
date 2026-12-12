// SPDX-License-Identifier: GPL-2.0-or-later
//
// Every installed .desktop file, indexed by the names a window could match it
// by. Only exact matches (after AppKey.normalize) count: a fuzzy search is how
// a game ends up with the icon of its uploader tool.

namespace AltTab {
	public class DesktopIndex : Object {
		// Programs that launch something else, so their name says nothing about the window
		const string[] LAUNCHERS = {
			"env", "sh", "bash", "flatpak", "snap", "steam", "wine", "wine64", "xdg-open",
			"gamemoderun", "python", "python3", "lutris", "heroic", "bottles",
		};

		// Exact matches, most trustworthy first: the .desktop file name (what an
		// app ID is supposed to be), its StartupWMClass, then the program it runs.
		// Program names come last because web apps and wrappers share them: every
		// Firefox web app runs "firefox".
		private HashTable<string, Icon> by_id = new HashTable<string, Icon>(str_hash, str_equal);
		private HashTable<string, Icon> by_class = new HashTable<string, Icon>(str_hash, str_equal);
		private HashTable<string, Icon> by_program = new HashTable<string, Icon>(str_hash, str_equal);
		// App name and the last part of the .desktop file name
		private HashTable<string, Icon> loose = new HashTable<string, Icon>(str_hash, str_equal);
		// Steam app ID -> icon, from .desktop files that run steam://rungameid/<id>
		private HashTable<string, Icon> steam_launchers = new HashTable<string, Icon>(str_hash, str_equal);
		private AppInfoMonitor app_monitor;

		public signal void changed();

		construct {
			rebuild();
			app_monitor = AppInfoMonitor.get();
			app_monitor.changed.connect(() => {
				rebuild();
				changed();
			});
		}

		// First .desktop file wins
		private static void put(HashTable<string, Icon> table, string? name, Icon icon) {
			if (name == null) return;
			string key = AppKey.normalize(name);
			if (key != "" && !table.contains(key)) table.insert(key, icon);
		}

		private void rebuild() {
			by_id.remove_all();
			by_class.remove_all();
			by_program.remove_all();
			loose.remove_all();
			steam_launchers.remove_all();

			foreach (var info in AppInfo.get_all()) {
				var app = info as DesktopAppInfo;
				Icon? icon = app != null ? app.get_icon() : null;
				if (icon == null) continue;

				put(by_class, app.get_startup_wm_class(), icon);

				string? id = app.get_id();
				if (id != null) {
					string[] keys = AppKey.variants(id);
					for (int i = 0; i < keys.length; i++) put(i == 0 ? by_id : loose, keys[i], icon);
				}

				string? exe = app.get_executable();
				if (exe != null) {
					string program = Path.get_basename(exe);
					if (!(program.down() in LAUNCHERS)) put(by_program, program, icon);
				}

				put(loose, app.get_name(), icon);

				string? steam_id = SteamLibrary.id_from_commandline(app.get_commandline());
				if (steam_id != null && !steam_launchers.contains(steam_id)) {
					steam_launchers.insert(steam_id, icon);
				}
			}
			debug("icon index: %u ids, %u classes, %u programs, %u loose keys",
				by_id.size(), by_class.size(), by_program.size(), loose.size());
		}

		public Icon? lookup_exact(string name) {
			string key = AppKey.normalize(name);
			return by_id.lookup(key) ?? by_class.lookup(key) ?? by_program.lookup(key);
		}

		public Icon? lookup_loose(string name) {
			return loose.lookup(AppKey.normalize(name));
		}

		public Icon? lookup_any(string name) {
			return lookup_exact(name) ?? lookup_loose(name);
		}

		public Icon? steam_launcher(string app_id) {
			return steam_launchers.lookup(app_id);
		}
	}
}
