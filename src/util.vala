// SPDX-License-Identifier: GPL-2.0-or-later
//
// Small helpers shared by the rest of the program: where things live, reading
// simple config files, and watching them for changes.

namespace AltTab.Util {
	public const string APP_NAME = "budgie-classic-alttab-switcher";

	public string config_dir() {
		return Path.build_filename(Environment.get_user_config_dir(), APP_NAME);
	}

	public string config_file(string name) {
		return Path.build_filename(config_dir(), name);
	}

	public string binary_path() {
		return Path.build_filename(Config.BINDIR, APP_NAME);
	}

	// The file's contents, or null if it can't be read
	public string? read_text(string path) {
		try {
			string contents;
			if (FileUtils.get_contents(path, out contents)) return contents;
		} catch (FileError e) {
			// missing or unreadable
		}
		return null;
	}

	// "key<sep>value" lines, split at the first separator. Blank lines, # comments
	// and lines with an empty key or value are skipped.
	public HashTable<string, string> parse_pairs(string? contents, string sep) {
		var pairs = new HashTable<string, string>(str_hash, str_equal);
		if (contents == null) return pairs;
		foreach (unowned string line in contents.split("\n")) {
			string l = line.strip();
			if (l == "" || l.has_prefix("#")) continue;
			int at = l.index_of(sep);
			if (at <= 0) continue;
			string key = l.substring(0, at).strip();
			string val = l.substring(at + sep.length).strip();
			if (key != "" && val != "") pairs.insert(key, val);
		}
		return pairs;
	}

	// null when the schema isn't installed (e.g. outside Budgie)
	public GLib.Settings? open_settings(string schema_id) {
		var source = SettingsSchemaSource.get_default();
		if (source == null || source.lookup(schema_id, true) == null) return null;
		return new GLib.Settings(schema_id);
	}

	public delegate void FileChanged(string basename);

	// Watches a folder rather than a file, because config files are often
	// replaced or symlinked instead of edited in place. Keep the returned
	// monitor alive for as long as the callback should run.
	public FileMonitor? watch_dir(string dir, owned FileChanged on_change) {
		try {
			var monitor = File.new_for_path(dir).monitor_directory(FileMonitorFlags.WATCH_MOVES, null);
			monitor.changed.connect((file, other, event) => {
				on_change(file.get_basename());
				if (other != null) on_change(other.get_basename());
			});
			return monitor;
		} catch (Error e) {
			debug("not watching %s: %s", dir, e.message);
			return null;
		}
	}
}
