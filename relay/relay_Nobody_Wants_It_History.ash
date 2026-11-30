// relay_Nobody_Wants_It_History.ash -- every game so far, on its own page.
//
// KoLmafia lists any relay/relay_<Name>.ash in the relay browser's Scripts
// menu, underscores becoming spaces, so this file's NAME is the menu entry:
// "Nobody Wants It History", which sorts directly under the console's own
// "Nobody Wants It". That is the only reason for the mouthful -- a shorter
// "NWI Results" would read better and would sit nowhere near the thing it
// belongs to.
//
// A SHELL, like the console, and for a different reason. The console is a
// shell because the game changes underneath it; this is a shell because the
// history is tens of kilobytes of JSON folded out of every game file on disk,
// and a page rendered server-side would mean building all of it before the
// host sees anything. nwi_history.js asks for it once, on load.
//
// THE HASH IS HERE FOR THE SAME REASON IT IS ON THE CONSOLE: nwi_api.ash
// refuses every request without it, this one included. A finished game's
// record is not a secret worth much, but the endpoint has one door and not
// two.

import <nwi_assets.ash>

void main() {
	buffer out;
	out.append("<!DOCTYPE html>\n<html><head>\n");
	// &mdash; rather than the character: KoLmafia does send charset=UTF-8 for a
	// relay script's output (RelayRequest.java), so a literal would be right --
	// but the console writes "loading&hellip;" the same way, and an entity needs
	// nothing of the server to be true.
	out.append("<title>Nobody Wants It &mdash; Every Game So Far</title>\n");
	out.append("<meta name='viewport' content='width=device-width, initial-scale=1'>\n");
	// KoL's own stylesheet first, so the page looks like the rest of the
	// relay browser before anything of ours is applied.
	out.append("<link rel='stylesheet' type='text/css' href='/images/styles.css'>\n");
	// ONE STYLESHEET FOR BOTH PAGES, not a split. The history's own rules are
	// a contiguous block in it, so splitting them out would be easy and would
	// buy a few kilobytes on a page that is opened by hand -- at the price of
	// two files to keep in step for every shared thing on both pages, which
	// is every button, box and bar on them.
	out.append(nwiStyle("nwi_relay.css"));
	out.append("<script type='text/javascript'>\n");
	out.append("var nwiPwd = \"" + my_hash() + "\";\n");
	out.append("var nwiWho = \"" + my_name() + "\";\n");
	out.append("</script>\n");
	out.append("</head><body>\n");

	out.append("<div id='nwi'>\n");
	out.append("<div id='nwi-head'>");
	// Named by nwi_history.js, not here -- see HEADING there. The console does
	// the same with its stage.
	out.append("<span id='nwi-stage'>&nbsp;</span>");
	out.append("</div>\n");
	// The whole page. Empty here and filled by nwi_history.js, which draws
	// "Reading every game..." into it until the answer lands.
	out.append("<div id='nwi-history'></div>\n");
	out.append("</div>\n");

	// nwi_common.js first: nwi_history.js aliases root.nwiUI at load.
	out.append(nwiScript("nwi_common.js"));
	out.append(nwiScript("nwi_history.js"));
	out.append("</body></html>\n");
	out.write();
}
