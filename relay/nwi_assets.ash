// nwi_assets.ash -- the address to load this repository's stylesheet or script
// from, so that a browser fetches it again after an update.
//
// KoLmafia serves a user relay file with a Last-Modified and no Expires, so it
// revalidates and an edit is picked up at once. The version still earns its
// place: a new version is a new address the browser has never cached, which
// right after an update -- when every file may have changed -- is exactly what
// is wanted.
//
// The commit and the file's own length, both. The commit changes with every
// `git update`, which is what a normal install needs; the length changes with
// most edits, which is what trying a change out needs, since a file copied
// into the relay folder by hand sits under a commit that has not moved.

// THE NAME KoLmafia GIVES THE INSTALLED PROJECT, which it derives from the
// clone URL and not from anything in here: ScriptManager.getProjectIdentifier
// takes the URL's path and turns every "/" into "-", and GitManager.getRepoId
// strips a trailing ".git" first and appends "-<branch>" if one was named. So
// `git checkout https://github.com/ivanlei/cowl-mafia-nwi` installs as
// "ivanlei-cowl-mafia-nwi", which is what git_info() below has to be asked
// about.
//
// GET IT WRONG AND NOTHING BREAKS LOUDLY: git_info() returns an empty commit,
// nwiAssetVersion falls back to "n", and the stylesheet stops getting a new
// address after an update -- a stale cache rather than an error. Checked
// against what an installed project is really called: a `git/` folder beside
// `relay/` holds one directory per project, named exactly this way.
//
// INSTALLING A BRANCH CHANGES IT, to "ivanlei-cowl-mafia-nwi-<branch>". That is
// one more reason the shipping code lives on the default branch.
string NWI_GIT_PROJECT = "ivanlei-cowl-mafia-nwi";

string nwiAssetVersion(string file) {
	string commit = git_info(NWI_GIT_PROJECT).commit;
	string at = commit.length() > 12 ? commit.substring(0, 12) : commit;
	return (at == "" ? "n" : at + "-") + file_to_buffer(file).length();
}

string nwiAsset(string file) {
	return "/" + file + "?v=" + nwiAssetVersion(file);
}

// In <head>, where the rules are in hand before the first row is parsed.
// Appending a stylesheet after the page is the obvious thing and the wrong
// one: the browser has painted by the time it reaches the link, and everything
// snaps into place a moment later.
string nwiStyle(string file) {
	return "<link rel='stylesheet' type='text/css' href='" + nwiAsset(file) + "'>\n";
}

string nwiScript(string file) {
	return "<script type='text/javascript' src='" + nwiAsset(file) + "'></script>\n";
}
