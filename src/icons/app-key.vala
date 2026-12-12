// SPDX-License-Identifier: GPL-2.0-or-later
//
// Turns app IDs, .desktop names, program names and window titles into one
// comparable form, so "Crusader Kings III", "crusader-kings-iii" and
// "CrusaderKingsIII.exe" all meet.

namespace AltTab.AppKey {
	const string[] FILE_SUFFIXES = { ".desktop", ".appimage", ".exe" };
	// Windows games often name their program after the game plus its architecture
	const string[] ARCH_SUFFIXES = { "win64", "win32", "x64", "x86", "64", "32" };

	private string strip_file_suffix(string s) {
		string r = s.strip().down();
		foreach (unowned string suffix in FILE_SUFFIXES) {
			if (r.has_suffix(suffix)) return r.substring(0, r.length - suffix.length);
		}
		return r;
	}

	// Lowercase letters and digits only: "HeroesOfTheStorm_x64.exe" -> "heroesofthestormx64"
	public string normalize(string s) {
		string r = strip_file_suffix(s);
		var sb = new StringBuilder();
		int i = 0;
		unichar c;
		while (r.get_next_char(ref i, out c)) {
			if (c.isalnum()) sb.append_unichar(c);
		}
		return sb.str;
	}

	private bool has_letter(string s) {
		for (int i = 0; i < s.length; i++) {
			if (s[i].isalpha()) return true;
		}
		return false;
	}

	// The forms an app ID can take in a .desktop file, most exact first:
	// the whole ID, then the last part of a reverse-DNS ID (org.gnome.Nautilus ->
	// nautilus), then without an architecture suffix (heroesofthestormx64 ->
	// heroesofthestorm).
	public string[] variants(string id) {
		string full = normalize(id);
		string[] candidates = { full };

		string bare = strip_file_suffix(id);
		int dot = bare.last_index_of(".");
		if (dot >= 0) {
			string last = bare.substring(dot + 1);
			if (has_letter(last)) candidates += normalize(last);
		}

		foreach (unowned string arch in ARCH_SUFFIXES) {
			if (full.has_suffix(arch) && full.length > arch.length + 2) {
				candidates += full.substring(0, full.length - arch.length);
				break;
			}
		}

		string[] keys = {};
		foreach (unowned string c in candidates) {
			if (c != "" && !(c in keys)) keys += c;
		}
		return keys;
	}
}
