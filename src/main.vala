// SPDX-License-Identifier: GPL-2.0-or-later
//
// Command-line entry point. Setup commands run right here; everything else
// goes to the background instance (see App).

namespace AltTab {
	const string USAGE = """Usage: budgie-classic-alttab-switcher [COMMAND]

Without a command, starts the switcher in the background.

Commands:
  next       open the switcher, or select the next window
  prev       open the switcher, or select the previous window
  cancel     close the switcher without switching
  list       show open windows with their app ID and icon
  enable     bind Alt+Tab to this switcher and start it
  disable    give Alt+Tab back to the compositor's switcher
  status     show whether Alt+Tab is bound and the switcher is running
  quit       stop the background switcher
""";

	// Handled by App
	const string[] APP_COMMANDS = { "", "next", "prev", "cancel", "list", "quit" };

	bool daemon_running() {
		try {
			var bus = Bus.get_sync(BusType.SESSION);
			var reply = bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
				"NameHasOwner", new Variant("(s)", Config.APP_ID), new VariantType("(b)"),
				DBusCallFlags.NONE, 1000);
			bool has_owner;
			reply.get("(b)", out has_owner);
			return has_owner;
		} catch (Error e) {
			return false;
		}
	}

	// Start the background instance in its own session, so it keeps running
	// after the terminal that ran `enable` is closed
	void start_daemon() {
		string[] argv = { Util.binary_path() };
		try {
			Process.spawn_async(null, argv, null,
				SpawnFlags.STDOUT_TO_DEV_NULL | SpawnFlags.STDERR_TO_DEV_NULL,
				() => { Posix.setsid(); }, null);
			print("The switcher is running. From now on it starts at login.\n");
		} catch (SpawnError e) {
			print("Could not start the switcher (%s). It starts at your next login.\n", e.message);
		}
	}

	static string yes_no(bool b) {
		return b ? "yes" : "no";
	}

	public static int main(string[] args) {
		string cmd = args.length > 1 ? args[1] : "";

		switch (cmd) {
			case "-h":
			case "--help":
			case "help":
				print("%s", USAGE);
				return 0;
			case "-v":
			case "--version":
				print("%s %s\n%s\n", Util.APP_NAME, Config.VERSION, Config.WEBSITE);
				return 0;
			case "enable":
				if (!Keybindings.enable()) return 1;
				if (!daemon_running()) start_daemon();
				return 0;
			case "disable":
				return Keybindings.disable() ? 0 : 1;
			case "status":
				print("Alt+Tab bound: %s\n", yes_no(Keybindings.is_enabled()));
				print("Switcher running: %s\n", yes_no(daemon_running()));
				return 0;
		}

		if (cmd in APP_COMMANDS) return new App().run(args);

		printerr("Unknown command: %s\n\n%s", cmd, USAGE);
		return 1;
	}
}
