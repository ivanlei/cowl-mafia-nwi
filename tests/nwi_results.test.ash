// tests/nwi_results.test.ash -- reading back games that are over.
//
// Run from inside KoLmafia:  call tests/nwi_results.test.ash
//
// WHAT IT IS FOR. A game's record is append-only and complete, and nothing has
// ever read one except the game it belongs to. This reads games that finished
// weeks ago, which puts weight on two things that were never load-bearing
// before: the INDEX, because ASH cannot list a directory and a game missing
// from it can never be found again; and the row-taking overloads of
// nwiPlayers(), nwiPicks() and nwiTally(), because a reader that worked out
// its own winners would be the game's only rule written twice.
//
// IT WRITES REAL GAMES, under ids in 1999 so they cannot collide with one
// somebody played, and it puts the index back afterwards. The restore rewrites
// the index with buffer_to_file, which is the one thing nwi_game.ash's header
// says never to do to a record -- here it is correct, because the contents
// were read first and the alternative is leaving two invented games in a
// host's history forever. If this aborts before the end, the index keeps them:
// the fix is to delete the two 1999 lines from data/nwi_games.txt.

import <nwi_results.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

// Does any line of a report contain this?
boolean reportHas(string [int] lines, string text) {
	foreach i, line in lines {
		if (line.contains_text(text)) return true;
	}
	return false;
}

int reportCount(string [int] lines, string text) {
	int n = 0;
	foreach i, line in lines {
		if (line.contains_text(text)) n = n + 1;
	}
	return n;
}

string FIRST = "19990101203000";
string SECOND = "19990102213000";

// A game, written through the real writers rather than by hand, so the fixture
// cannot drift from the format the game actually uses.
void plant(string id, string [int] players, item [string] picks, item [int] shelf) {
	set_property("nwiGameId", id);
	set_property("nwiMode", "nwi");
	set_property("nwiPhase", "signups");
	nwiIndexGame(id);
	nwiWrite("phase", "signups");
	nwiWrite("opened", id);
	foreach i, who in players nwiJoin(who, "sign me up");
	// The shelf is written the way nwi_shelf.ash writes it -- every prize
	// under a generation, and the generation last, since that is the key the
	// reader looks up first.
	if (count(shelf) > 0) {
		foreach i, what in shelf nwiWrite("shelf:1:" + what.to_int(), "1");
		nwiWrite("shelf:at", (now_to_int() / 1000).to_string());
		nwiWrite("shelf:gen", "1");
	}
	// "" AND NOT "taken", which no production path has ever written: nwiSetPick()
	// documents exactly two states, `held` for a pick sent before the shelf was
	// up and "" for every settled one. Harmless today, since nwiRematch() is
	// the only reader of the state and it only looks for `held` -- but a
	// fixture that does not match the format is a fixture that stops being
	// evidence the moment somebody trusts it.
	foreach who, what in picks nwiSetPick(who, what, what.to_string(), "");
}

void main() {
	// IT WILL NOT RUN OVER A LIVE GAME, the same guard nwi_game.test.ash
	// carries and for a sharper reason: plant() repoints nwiGameId at a 1999
	// fixture, so every PM arriving during a real game would be written into
	// the fixture's file and the host's own record would be orphaned. An
	// abort before the restore at the end leaves it that way.
	string live = nwiPhase();
	if (live != "idle" && live != "done") {
		print("nwi_results: a game is live (" + live + ") -- not running over it.", "red");
		print("Finish or abandon it first; this test repoints nwiGameId.", "red");
		return;
	}

	string wasGame = get_property("nwiGameId");
	string wasPhase = get_property("nwiPhase");
	// WHICH GAME THIS IS, pinned for the reason nwi_game.test.ash gives:
	// a host whose own nwiMode is `ewi` would otherwise have this file open
	// its games as the other game and read every pick by the wrong rule.
	string wasMode = get_property("nwiMode");
	string wasNicks = get_property("nwiNicknames");
	// Read before anything is appended, and written back at the end.
	buffer wasIndex = file_to_buffer("data/nwi_games.txt");
	set_property("nwiNicknames", "");

	// --- Two games, one with a collision in it --------------------------------

	string [int] one;
	one[0] = "nwiPlayerTrowel";
	one[1] = "nwiPlayerAwning";
	one[2] = "nwiPlayerCrate";
	item [string] onePicks;
	onePicks["nwiPlayerTrowel"] = $item[earthenware muffin tin];
	onePicks["nwiPlayerAwning"] = $item[cocoa of youth];
	// nwiPlayerCrate picks nothing, which is a row the report has to say something about.
	//
	// AND A PRIZE NOBODY PICKS AT ALL. The game is named for it: the shelf is
	// stocked with things nobody wants, and the ones nobody even asked for are
	// a different fact from the ones two people asked for.
	item [int] oneShelf;
	oneShelf[0] = $item[earthenware muffin tin];
	oneShelf[1] = $item[cocoa of youth];
	oneShelf[2] = $item[peace turkey outline];
	plant(FIRST, one, onePicks, oneShelf);

	string [int] two;
	two[0] = "nwiPlayerTrowel";
	two[1] = "nwiPlayerAwning";
	item [string] twoPicks;
	// BOTH ON THE SAME ITEM, which is the whole game: nobody gets it.
	twoPicks["nwiPlayerTrowel"] = $item[cocoa of youth];
	twoPicks["nwiPlayerAwning"] = $item[cocoa of youth];
	// No shelf on this one, so the report must not claim anything about what
	// went unwanted in it.
	item [int] noShelf;
	plant(SECOND, two, twoPicks, noShelf);

	// --- The index ------------------------------------------------------------

	string [int] ids = nwiGameIds();
	check("both games are in the index",
		(ids[count(ids) - 2] == FIRST) && (ids[count(ids) - 1] == SECOND), true);

	// An append-only file that somebody edited, or a path nobody has thought of
	// yet, must not turn one game into two.
	int before = count(nwiGameIds());
	nwiIndexGame(SECOND);
	check("a repeated id is folded out", count(nwiGameIds()), before);

	// --- One game, folded -----------------------------------------------------

	// `oneLines`, NOT `first`: ASH identifiers are CASE-INSENSITIVE, so a local
	// named `first` is the same name as the file-scope FIRST and shadows it --
	// legally, since findVariable() does not recurse into the outer scope. Every
	// check above this line passed and every check below it read a game id of
	// "aggregate string [int]".
	string [int] oneLines = nwiResultLines(FIRST);
	check("the date reads as a date", oneLines[0].contains_text("1999-01-01 20:30"), true);
	check("two won", reportHas(oneLines, "earthenware muffin tin"), true);
	check("and the winner is named", reportHas(oneLines, "nwiPlayerTrowel"), true);
	check("somebody who never picked is said so",
		reportHas(oneLines, "no pick"), true);
	check("by name", reportHas(oneLines, "nwiPlayerCrate"), true);

	// --- What nobody wanted ---------------------------------------------------
	//
	// Not the same as what two people wanted, which is the line above. This is
	// the shelf less everything anybody asked for, and in a game called Nobody
	// Wants It it is the part the host tells the story from.

	check("a prize nobody picked is named", reportHas(oneLines, "unwanted"), true);
	check("and it is the right one",
		reportHas(oneLines, "peace turkey outline"), true);
	check("the count is on the first line",
		oneLines[0].contains_text("1 unwanted"), true);
	// ONE line, not three. The shelf held three prizes and two of them were
	// picked; counting the indented label rather than the word keeps the
	// summary line on top -- which also says "1 unwanted" -- out of it.
	check("only the prize nobody picked gets a line",
		reportCount(oneLines, "    unwanted"), 1);

	// A game with no shelf read must not claim nothing went unwanted -- there
	// were no prizes to go unwanted, which is the absence of a fact.
	check("no shelf, no claim about it",
		nwiResultLines(SECOND)[0].contains_text("unwanted"), false);

	string [int] twoLines = nwiResultLines(SECOND);
	// THE RULE, read back out of a record rather than decided here.
	check("two on one item is nobody's", reportHas(twoLines, "nobody"), true);
	check("and both are named", reportHas(twoLines, "nwiPlayerTrowel, nwiPlayerAwning")
		|| reportHas(twoLines, "nwiPlayerAwning, nwiPlayerTrowel"), true);
	check("with nothing won", reportHas(twoLines, "won  "), false);

	// --- Finding one ----------------------------------------------------------

	check("by the date as stored", nwiResultMatches(FIRST, "19990101"), true);
	check("by the date as written", nwiResultMatches(FIRST, "1999-01-01"), true);
	check("by a KoL name", nwiResultMatches(FIRST, "nwiplayercrate"), true);
	check("not by somebody who was not there", nwiResultMatches(SECOND, "nwiplayercrate"), false);
	check("by an item", nwiResultMatches(FIRST, "muffin"), true);
	// FOUND THROUGH THE SHELF, since nobody picked it. Searching for a prize
	// should find the night it was put out, and never more so than when it is
	// the one that sat there all evening.
	check("by an item nobody picked", nwiResultMatches(FIRST, "peace turkey"), true);
	check("not by an item that was never there",
		nwiResultMatches(FIRST, "disco ball"), false);
	check("an empty filter matches everything", nwiResultMatches(FIRST, ""), true);

	// A NICKNAME IS READ NOW. nwiPlayerTrowel played these games under their KoL
	// name; a host who shortens it today should still find them.
	nwiSetNickname("nwiPlayerTrowel", "Spile");
	check("by a nickname set long afterwards",
		nwiResultMatches(FIRST, "spile"), true);
	check("and the report says it", reportHas(nwiResultLines(FIRST), "Spile"), true);
	check("rather than the KoL name",
		reportHas(nwiResultLines(FIRST), "nwiPlayerTrowel"), false);
	set_property("nwiNicknames", "");

	// --- The report -----------------------------------------------------------

	string [int] report = nwiResultsReport("muffin", true);
	check("a filter that matches says so", reportHas(report, "muffin tin"), true);
	check("and not the game it does not match",
		reportHas(report, "1999-01-02"), false);

	string [int] nothing = nwiResultsReport("zzzznosuchthing", true);
	check("a filter matching nothing says that",
		reportHas(nothing, "Nothing matching"), true);
	check("rather than printing an empty frame", count(nothing), 1);

	set_property("nwiNicknames", wasNicks);
	set_property("nwiGameId", wasGame);
	set_property("nwiMode", wasMode);
	set_property("nwiPhase", wasPhase);
	buffer_to_file(wasIndex, "data/nwi_games.txt");

	if (failures == 0) print("nwi_results: all checks passed", "green");
	else print(failures + " failure(s)", "red");
}
