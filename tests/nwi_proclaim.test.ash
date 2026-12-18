// tests/nwi_proclaim.test.ash -- reading the cog's popup, and walking the cycle.
//
// Run from inside KoLmafia:  call tests/nwi_proclaim.test.ash
//
// NOTHING HERE TOUCHES A PREFERENCE, A FILE OR THE NETWORK, which is why it
// runs in a KoLmafia with nobody logged in -- the same ground
// tests/nwi_finish.test.ash stands on. Every function under test takes what it
// needs as an argument: the page as a string, the list and the cycle position
// as values. The two that do reach KoL (nwiProclaimFetch, nwiProclaimSet) are
// not called from here at all, and could not be checked without changing the
// host's own name.
//
// THE MARKUP BELOW IS WRITTEN BY HAND, NOT CAPTURED. A real charsheet.php
// carries the session password in every unbuff link and in the popup's own
// hidden field, so a fixture cut from one would put it in the repository. The
// shapes here were read off a real page and then retyped: one radio per
// proclamation plus None, the name and blurb in a <small> beside it, and the
// decoration's own <style> block and spans in between -- which is the part
// that makes the parsing worth pinning, because a pattern reaching across it
// picks up the next row's label instead of this one's.
//
// WHAT IS WORTH PINNING. A wrong answer here is the host's name quietly set to
// something they did not choose, or a rotation that stops without saying so.
// The cycle's order, its wrap, and what it does with a list it cannot read are
// the whole of the behaviour.

import <nwi_proclaim.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": \"" + got + "\"");
	else {
		print("FAIL " + what + ": got \"" + got + "\", wanted \"" + want + "\"", "red");
		failures = failures + 1;
	}
}

void checkInt(string what, int got, int want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

void checkBool(string what, boolean got, boolean want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

// --- The fixtures ------------------------------------------------------------

// One row of the popup, in KoL's own shape. `extra` is where "checked" goes.
string radio(int which, string extra) {
	return "<tr><td valign=middle><input type=\"radio\" name=\"whichcgi\" value=\""
		+ which + "\" id=\"ncgi" + which + "\"" + extra + "></td><td>";
}

// None: a grey <small> with no bold name, which is how the parser tells it
// apart. Not by the number being zero -- see nwiProclaimParse().
string noneRow(string extra) {
	return radio(0, extra)
		+ "<label for=\"ncgi0\"><b>COWLick</b><br>"
		+ "<small style=\"color: gray\">None</small></label></td></tr>";
}

// A real one, with the decoration's <style> and spans between the radio and
// its label -- the part a greedy pattern runs straight through.
string realRow(int which, string name, string blurb, string extra) {
	return radio(which, extra)
		+ "<label for=\"ncgi" + which + "\"><b><style>\n"
		+ "@keyframes ncgi" + which + "pulse { 0%,100% { color: var(--base); } }\n"
		+ ".ncgi" + which + "c { position: relative; display: inline-block; }\n"
		+ "</style><span class=\"ncgi" + which + "\">"
		+ "<i style=\"left:2%\"></i><span class=\"ncgi" + which + "t\">COWLick</span>"
		+ "</span></b><br><small><b>" + name + "</b>: " + blurb
		+ "</small></label></td></tr>";
}

string popup(string rows) {
	return "<div><form method=\"post\" action=\"charsheet.php\">"
		+ "<input type=\"hidden\" name=\"action\" value=\"namecgi\">"
		+ "<table cellpadding=4 cellspacing=0>" + rows + "</table>"
		+ "<center><input class=button type=\"submit\" value=\"Activate\"></center>"
		+ "</form></div>";
}

// What COwliCK's own sheet looked like on 2026-12-18: None, and Fiery active.
string onlyFiery() {
	return popup(noneRow("") + realRow(1, "Fiery", "This name is on fire.", " checked"));
}

// The same account once it owns three, so the cycle has something to walk.
string threeOwned() {
	return popup(noneRow(" checked")
		+ realRow(1, "Fiery", "This name is on fire.", "")
		+ realRow(4, "Frosty", "This name is chilly.", "")
		+ realRow(9, "Regal", "This name has airs.", ""));
}

// A list built by hand, for the cycle tests, so they do not depend on the
// parser being right as well.
nwi_proclamation [int] listOf(string spec) {
	nwi_proclamation [int] out;
	foreach i, part in spec.split_string(",") {
		if (part == "") continue;
		int at = part.index_of(":");
		nwi_proclamation row;
		row.which = part.substring(0, at).to_int();
		row.name = part.substring(at + 1);
		out[count(out)] = row;
	}
	return out;
}

string whichesOf(nwi_proclamation [int] rows) {
	buffer out;
	foreach i, row in rows {
		if (out.length() > 0) out.append(",");
		out.append(row.which.to_string());
	}
	return out.to_string();
}

void main() {
	// --- Reading the popup ---------------------------------------------------

	nwi_proclamation [int] got = nwiProclaimParse(onlyFiery());
	checkInt("a sheet with one proclamation reads two rows", count(got), 2);
	checkInt("None first, numbered zero", got[0].which, 0);
	check("and with no name, which is how None is known", got[0].name, "");
	checkBool("and not active", got[0].active, false);
	checkInt("then the proclamation, at its own id", got[1].which, 1);
	check("named", got[1].name, "Fiery");
	check("with its blurb", got[1].blurb, "This name is on fire.");
	checkBool("and active, from the checked radio", got[1].active, true);

	// THE LABEL BELONGS TO ITS OWN ROW. This is the assertion the <style>
	// block in the fixture exists for: a pattern spanning from a radio to the
	// next <small> runs through the decoration's markup and lands on the
	// following row's label, so a three-row page would report every name one
	// row early -- and the last row would take whatever came after the table.
	got = nwiProclaimParse(threeOwned());
	checkInt("three owned reads four rows", count(got), 4);
	check("in the page's order, which is ascending", whichesOf(got), "0,1,4,9");
	check("each name with its own row", got[1].name + "/" + got[2].name + "/" + got[3].name,
		"Fiery/Frosty/Regal");
	check("and the blurbs likewise", got[3].blurb, "This name has airs.");
	checkBool("None is the one checked here", got[0].active, true);
	checkBool("and the first real one is not", got[1].active, false);

	// A PAGE THAT PARSES TO NOTHING IS A FAILURE, NOT AN EMPTY LIST. A failed
	// fetch, a logged-out client and markup KoL changed all arrive as this,
	// and the callers check the count before they act on it.
	checkInt("an empty page reads as no list", count(nwiProclaimParse("")), 0);
	checkInt("and so does a page with no popup in it",
		count(nwiProclaimParse("<html><body>Nothing to see</body></html>")), 0);

	// --- Which ones the cycle may use ----------------------------------------

	nwi_proclamation [int] owned = listOf("0:,1:Fiery,4:Frosty");
	check("with None in, every row is a turn",
		whichesOf(nwiProclaimEligible(owned, true)), "0,1,4");
	check("with None out, only the real ones",
		whichesOf(nwiProclaimEligible(owned, false)), "1,4");

	// The case that dates: one proclamation owned, which is where COwliCK
	// stood when this was written.
	nwi_proclamation [int] one = listOf("0:,1:Fiery");
	check("one owned, None in, is a cycle of two",
		whichesOf(nwiProclaimEligible(one, true)), "0,1");
	check("one owned, None out, is a cycle of one",
		whichesOf(nwiProclaimEligible(one, false)), "1");

	// --- Walking it ----------------------------------------------------------

	nwi_proclamation [int] cycle = nwiProclaimEligible(owned, true);
	checkInt("from None it goes to the first proclamation",
		nwiProclaimStep(cycle, "0"), 1);
	checkInt("then on to the next", nwiProclaimStep(cycle, "1"), 4);
	checkInt("and wraps back to None", nwiProclaimStep(cycle, "4"), 0);

	// AN UNKNOWN POSITION STARTS AT THE TOP. Every one of these is a real
	// state: never run before, a preference KoLmafia never stored because
	// nobody was logged in, a value left by a cycle the None setting has since
	// changed, and a preference holding something that is not a number at all.
	checkInt("an unset position starts at the top", nwiProclaimStep(cycle, ""), 0);
	checkInt("so does one naming something not in the cycle",
		nwiProclaimStep(cycle, "7"), 0);
	checkInt("and one that is not a number", nwiProclaimStep(cycle, "Fiery"), 0);

	// A CYCLE OF ONE GOES NOWHERE, and says so with -1 rather than setting the
	// one it is already on. nwiProclaimNext() turns this into a reason.
	checkInt("a cycle of one has no next",
		nwiProclaimStep(nwiProclaimEligible(one, false), "1"), -1);
	checkInt("and neither has a cycle of none",
		nwiProclaimStep(nwiProclaimEligible(listOf(""), true), ""), -1);

	// --- The cache's own round trip ------------------------------------------
	//
	// PACKED AND UNPACKED, because what goes through a preference is where a
	// list silently loses a row. The blurb is deliberately not carried.
	string packed = nwiProclaimPack(nwiProclaimParse(threeOwned()));
	check("the list packs to one field", packed, "0:|1:Fiery|4:Frosty|9:Regal");
	nwi_proclamation [int] back = nwiProclaimUnpack(packed);
	checkInt("and comes back whole", count(back), 4);
	check("with the numbers intact", whichesOf(back), "0,1,4,9");
	check("and the names", back[1].name + "/" + back[3].name, "Fiery/Regal");

	// HALF A LIST IS WORSE THAN NONE: the cycle would walk the half it could
	// read and never reach the rest, so a field that does not parse is treated
	// as no cache at all and the next caller refetches.
	checkInt("a packed list with a bad number reads as nothing",
		count(nwiProclaimUnpack("0:|x:Fiery|4:Frosty")), 0);
	checkInt("an empty field likewise", count(nwiProclaimUnpack("")), 0);

	// --- Who said it ---------------------------------------------------------
	//
	// THE CASE THIS FEATURE CREATES FOR ITSELF. Turning a proclamation on makes
	// the host's own name arrive as markup, so a comparison against my_name()
	// that does not expect it works until the first switch and never again.
	// The shapes below were read off real chat: data-pname wrapping a
	// decorated span, and the decoration falling between letters.

	check("a plain name is left alone", nwiProclaimPlain("COWLick"), "COWLick");
	check("a decorated one comes back whole",
		nwiProclaimPlain("<span data-pname=\"COWLick\"><span class=\"ncgi1c\">C<i></i>"
			+ "</span>OWLick</span>"),
		"COWLick");

	// WITHOUT data-pname, the tags come off and nothing goes in their place.
	// The decoration falls BETWEEN letters -- "C" and "OWLick" are one name --
	// so a tag replaced by a space would make "C OWLick" of it.
	check("and without data-pname the tags simply come off",
		nwiProclaimPlain("<b><span class=\"ncgi1c\">C<i></i></span>OWLick</b>"),
		"COWLick");
	check("a name with no markup and no angle bracket is untouched",
		nwiProclaimPlain("Wembley Fraggle"), "Wembley Fraggle");
	check("and nothing is still nothing", nwiProclaimPlain(""), "");

	if (failures == 0) print("nwi_proclaim: all cases passed", "green");
	else print("nwi_proclaim: " + failures + " failure(s)", "red");
}
