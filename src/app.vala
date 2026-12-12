// SPDX-License-Identifier: GPL-2.0-or-later
//
// The background instance. It owns the switcher; the Alt+Tab shortcut runs
// `budgie-classic-alttab-switcher next`, which GApplication forwards here over
// D-Bus, so the switcher opens without starting a new process.

namespace AltTab {
	public class App : Gtk.Application {
		private Switcher? switcher = null;
		private SwitcherWindow? window = null;
		private bool held = false;

		public App() {
			Object(application_id: Config.APP_ID, flags: ApplicationFlags.HANDLES_COMMAND_LINE);
		}

		protected override void startup() {
			base.startup();
			if (!GtkLayerShell.is_supported()) return;
			// Exists up front so new config files are noticed without a restart
			DirUtils.create_with_parents(Util.config_dir(), 0755);
			switcher = new Switcher(new WindowList(), new IconResolver());
			window = new SwitcherWindow(switcher);
		}

		protected override void shutdown() {
			if (window != null) window.destroy();
			window = null;
			switcher = null;
			base.shutdown();
		}

		private void keep_running() {
			if (held) return;
			hold();
			held = true;
		}

		protected override int command_line(ApplicationCommandLine cl) {
			string[] args = cl.get_arguments();
			string cmd = args.length > 1 ? args[1] : "";

			if (switcher == null) {
				cl.printerr("This needs a Wayland compositor with layer-shell support, such as labwc.\n");
				return 1;
			}

			switch (cmd) {
				case "":
					keep_running();
					return 0;
				case "next":
				case "prev":
					keep_running();
					switcher.step(cmd == "prev");
					return 0;
				case "cancel":
					// Bound to Alt+Esc, which also arrives when nothing is open
					switcher.cancel();
					return 0;
				case "list":
					if (!held) {
						cl.printerr("The switcher is not running.\n");
						return 1;
					}
					cl.print("%s", describe());
					return 0;
				case "quit":
					if (held) release();
					held = false;
					quit();
					return 0;
				default:
					// Only reachable from an older or newer instance forwarding its arguments
					cl.printerr("Unknown command: %s\n", cmd);
					return 1;
			}
		}

		// The `list` command
		private string describe() {
			var sb = new StringBuilder();
			foreach (var w in switcher.windows.all()) {
				var match = switcher.icons.resolve(w);
				sb.append_printf("%s\n", (w.get_name() ?? "").strip());
				sb.append_printf("    app ID: %s\n", string.joinv(", ", IconResolver.class_ids(w)));
				sb.append_printf("    icon: %s (%s)\n", match.icon.to_string() ?? "?", match.source);
				if (!switcher.windows.is_switchable(w)) sb.append("    (not shown in the switcher)\n");
			}
			if (sb.len == 0) sb.append("No windows.\n");
			sb.append_printf("\nIcon overrides: %s\n", IconResolver.overrides_path());
			sb.append_printf("Style overrides: %s\n", Theme.user_css_path());
			return sb.str;
		}
	}
}
