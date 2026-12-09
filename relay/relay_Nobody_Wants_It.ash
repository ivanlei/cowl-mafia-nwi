// relay_Nobody_Wants_It.ash -- the console.
//
// KoLmafia lists any relay/relay_<Name>.ash in the relay browser's Scripts
// menu, underscores becoming spaces, so this file's NAME is the menu entry.
// It has to sit at the top of relay/: a subdirectory serves fine and never
// appears in the menu.
//
// A SHELL AND NOTHING ELSE. Every number on this page comes from nwi_api.ash
// and arrives as JSON, because the page has to keep up with a game that is
// changing underneath it -- players joining, picks arriving -- and a page
// rendered server-side would show whatever was true when it was asked for.
// The one thing inlined here is the password hash, which every move has to
// carry back.
//
// THE HISTORY IS NOT ON THIS PAGE. "Every game so far" used to be a folded
// section here; it is relay_Nobody_Wants_It_History.ash now, for the reason
// that section was folded in the first place -- it reads every game's file on
// the server, and this page asks the endpoint for everything every three
// seconds.

import <nwi_assets.ash>

void main() {
	buffer out;
	out.append("<!DOCTYPE html>\n<html><head>\n");
	out.append("<title>Nobody Wants It</title>\n");
	out.append("<meta name='viewport' content='width=device-width, initial-scale=1'>\n");
	// KoL's own stylesheet first, so the page looks like the rest of the
	// relay browser before anything of ours is applied.
	out.append("<link rel='stylesheet' type='text/css' href='/images/styles.css'>\n");
	out.append(nwiStyle("nwi_relay.css"));
	// The suggestion box under a mystery's or a bonus's item field. Its own
	// file rather than more of nwi_relay.css, because the control is a port of
	// cowl-mafia-ar's and keeping it whole is what makes the two comparable.
	out.append(nwiStyle("nwi_combo.css"));
	out.append("<script type='text/javascript'>\n");
	out.append("var nwiPwd = \"" + my_hash() + "\";\n");
	out.append("var nwiWho = \"" + my_name() + "\";\n");
	out.append("</script>\n");
	out.append("</head><body>\n");

	out.append("<div id='nwi'>\n");
	out.append("<div id='nwi-head'>");
	out.append("<span id='nwi-stage'>loading&hellip;</span>");
	out.append("<span id='nwi-dry'></span>");
	out.append("</div>\n");
	// Filled by nwi_relay.js. Empty here rather than half-drawn: a page that
	// paints a stage it has not asked about yet is a page that flickers
	// through the wrong one on every load.
	out.append("<div id='nwi-moves'></div>\n");
	out.append("<div id='nwi-said'></div>\n");
	out.append("<div id='nwi-body'></div>\n");
	out.append("<div id='nwi-settings'></div>\n");
	out.append("</div>\n");

	// At the end of <body>, and in order: nwi_common.js first, because
	// nwi_relay.js aliases root.nwiUI at load and throws without it; and both
	// read nwiPwd, which the <script> above has already set.
	out.append(nwiScript("nwi_common.js"));
	// Before nwi_relay.js, which reads root.nwiCombo when it draws the shelf.
	// A half-install leaves the item field a plain text box that still works
	// -- you can type a name, and nothing is saved without an id -- which is
	// the right way for a suggestion list to be missing.
	out.append(nwiScript("nwi_combo.js"));
	out.append(nwiScript("nwi_relay.js"));
	out.append("</body></html>\n");
	out.write();
}
