// SPDX-License-Identifier: GPL-2.0-or-later
//
// `enable`, `disable` and `status`.
//
// Alt+Tab is bound as a Budgie custom shortcut. Budgie's labwc bridge writes
// custom shortcuts into labwc's rc.xml and keeps them whenever it regenerates
// the file. Alt+Tab and Alt+Esc are also removed from the window manager's
// own switching shortcuts; their previous values are saved and restored by
// `disable`.

namespace AltTab.Keybindings {
	const string WM_SCHEMA = "org.gnome.desktop.wm.keybindings";
	const string MK_SCHEMA = "org.buddiesofbudgie.settings-daemon.plugins.media-keys";
	const string CK_SCHEMA = MK_SCHEMA + ".custom-keybinding";
	const string PREFIX = "/org/buddiesofbudgie/settings-daemon/plugins/media-keys/custom-keybindings/";
	const string LIST_KEY = "custom-keybindings";
	const string BACKUP_FILE = "wm-keybindings.backup";

	struct Shortcut {
		// Also the command-line argument it runs
		unowned string command;
		unowned string name;
		unowned string gtk_accel;
		unowned string labwc_key;

		public string path() {
			return PREFIX + "custom-classic-alttab-switcher-" + command + "/";
		}

		public string command_line() {
			return Util.binary_path() + " " + command;
		}
	}

	const Shortcut[] SHORTCUTS = {
		{ "next", "Classic Alt+Tab Switcher", "<Alt>Tab", "A-Tab" },
		{ "prev", "Classic Alt+Tab Switcher (backwards)", "<Shift><Alt>Tab", "A-S-Tab" },
		{ "cancel", "Classic Alt+Tab Switcher (cancel)", "<Alt>Escape", "A-Escape" },
	};

	string backup_path() {
		return Util.config_file(BACKUP_FILE);
	}

	// Alt+Tab and Alt+Esc, with or without Shift, in any spelling, but not e.g.
	// <Super><Alt>Tab. Alt+Esc has to be taken over too: it is pressed while Alt
	// is still held, and the compositor would otherwise open its own switcher.
	bool is_taken_over(string accel) {
		uint key;
		Gdk.ModifierType mods;
		Gtk.accelerator_parse(accel, out key, out mods);
		if (key != Gdk.Key.Tab && key != Gdk.Key.ISO_Left_Tab && key != Gdk.Key.Escape) return false;
		if ((mods & Gdk.ModifierType.MOD1_MASK) == 0) return false;
		return (mods & ~(Gdk.ModifierType.MOD1_MASK | Gdk.ModifierType.SHIFT_MASK)) == 0;
	}

	// key=value lines; values are GVariant text
	void write_backup(HashTable<string, string> table) throws Error {
		DirUtils.create_with_parents(Util.config_dir(), 0755);
		var sb = new StringBuilder();
		table.foreach((key, val) => sb.append_printf("%s=%s\n", key, val));
		FileUtils.set_contents(backup_path(), sb.str);
	}

	bool is_listed(GLib.Settings mk, string path) {
		return path in mk.get_strv(LIST_KEY);
	}

	void add_shortcut(GLib.Settings mk, Shortcut sc) {
		var s = new GLib.Settings.with_path(CK_SCHEMA, sc.path());
		s.set_string("name", sc.name);
		s.set_string("binding", sc.gtk_accel);
		s.set_string("command", sc.command_line());

		if (!is_listed(mk, sc.path())) {
			string[] list = mk.get_strv(LIST_KEY);
			list += sc.path();
			mk.set_strv(LIST_KEY, list);
		}
	}

	void remove_shortcut(GLib.Settings mk, Shortcut sc) {
		string[] kept = {};
		foreach (unowned string p in mk.get_strv(LIST_KEY)) {
			if (p != sc.path()) kept += p;
		}
		mk.set_strv(LIST_KEY, kept);

		var s = new GLib.Settings.with_path(CK_SCHEMA, sc.path());
		foreach (unowned string key in new string[] { "name", "binding", "command" }) s.reset(key);
	}

	public bool enable() {
		var mk = Util.open_settings(MK_SCHEMA);
		var wm = Util.open_settings(WM_SCHEMA);
		if (mk == null || wm == null) {
			print("Budgie's shortcut settings were not found, so Alt+Tab has to be bound by hand.\n");
			print("For labwc, add this to the <keyboard> section of rc.xml:\n");
			foreach (unowned Shortcut sc in SHORTCUTS) {
				print("  <keybind key=\"%s\"><action name=\"Execute\" command=\"%s\" /></keybind>\n",
					sc.labwc_key, sc.command_line());
			}
			return false;
		}

		var backup = Util.parse_pairs(Util.read_text(backup_path()), "=");
		var schema = wm.settings_schema;
		foreach (unowned string key in schema.list_keys()) {
			if (!schema.get_key(key).get_value_type().equal(VariantType.STRING_ARRAY)) continue;

			string[] current = wm.get_strv(key);
			string[] kept = {};
			foreach (unowned string accel in current) {
				if (!is_taken_over(accel)) kept += accel;
			}
			if (kept.length == current.length) continue;

			// Keep the oldest value if enable runs more than once
			if (!backup.contains(key)) backup.insert(key, wm.get_value(key).print(false));
			wm.set_strv(key, kept);
			print("  removed from built-in shortcut “%s”\n", key);
		}
		try {
			write_backup(backup);
		} catch (Error e) {
			print("Warning: could not save %s: %s\n", backup_path(), e.message);
		}

		foreach (unowned Shortcut sc in SHORTCUTS) add_shortcut(mk, sc);
		GLib.Settings.sync();

		print("Alt+Tab now opens the classic switcher.\n");
		return true;
	}

	public bool disable() {
		var mk = Util.open_settings(MK_SCHEMA);
		var wm = Util.open_settings(WM_SCHEMA);
		if (mk == null || wm == null) {
			print("Budgie's shortcut settings were not found, nothing to undo.\n");
			return false;
		}

		foreach (unowned Shortcut sc in SHORTCUTS) remove_shortcut(mk, sc);

		var schema = wm.settings_schema;
		Util.parse_pairs(Util.read_text(backup_path()), "=").foreach((key, val) => {
			if (!schema.has_key(key)) return;
			try {
				wm.set_value(key, Variant.parse(VariantType.STRING_ARRAY, val));
				print("  restored “%s”\n", key);
			} catch (Error e) {
				print("Warning: could not restore %s: %s\n", key, e.message);
			}
		});
		FileUtils.unlink(backup_path());
		GLib.Settings.sync();

		print("Alt+Tab is back to the compositor's own switcher.\n");
		return true;
	}

	public bool is_enabled() {
		var mk = Util.open_settings(MK_SCHEMA);
		return mk != null && is_listed(mk, SHORTCUTS[0].path());
	}
}
