// tests/nwi_finish.test.ash -- the order the scripted finish says things in.
//
// Run from inside KoLmafia:  call tests/nwi_finish.test.ash
//
// NOTHING HERE TOUCHES A PREFERENCE OR A FILE, and that is the reason this is
// a file of its own rather than a section of nwi_game.test.ash. The rows are
// built by hand, every function under test takes them as an argument, and
// every answer is a decision rather than a line -- so it runs in a KoLmafia
// with nobody logged in, where set_property and get_property do nothing at all
// and the rest of this suite fails for that reason alone.
//
// WHAT IS WORTH PINNING. The run hands a room one line every thirty seconds
// and sends real prizes behind them, and what decides which line is
// nwiNextStep. Its order -- every collision, then every winner, then the
// thank-you, then nothing -- is the shape of the end of a game, and a wrong
// answer is somebody announced twice, somebody never announced at all, or a
// game that never closes.
//
// nwi_game.ash AND NOT nwi_run.ash, deliberately: if choosing the next row
// ever needs the moves, the preferences or the shelf, this import stops
// compiling and says so.

import <nwi_game.ash>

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

// A game in the shape every game ends in: two prizes one person each wanted,
// and two that two people each wanted.
//
// The field layouts are nwiPlayerTo()'s and nwiPickTo()'s -- name|state|
// joined|said and item|said|at|state -- written out rather than built, so that
// a change to either one fails here instead of being carried along by the
// same function that wrote it.
//
// THE IDS ARE CHOSEN SO THE ORDER IS SAYABLE. nwiTally() walks a string-keyed
// map, which iterates lexicographically, so "201" comes before "202" and both
// come after "101". Any order would do for the rule; a KNOWN one is what lets
// the cases below say which row is next rather than that some row is.
string [string] game() {
	string [string] rows;
	rows["player:spile"] = "Spile|in|100|please sign me up";
	rows["player:tenon"] = "Tenon|in|101|me too";
	rows["player:dowel"] = "Dowel|in|102|in please";
	rows["player:gudgeon"] = "Gudgeon|in|103|hi";
	rows["player:ada"] = "Ada|in|104|hello";
	rows["player:bob"] = "Bob|in|105|hello";

	rows["pick:spile"] = "101|hamster|200|";
	rows["pick:tenon"] = "102|turkey|201|";
	rows["pick:dowel"] = "201|plovers egg|202|";
	rows["pick:gudgeon"] = "201|plover egg|203|";
	rows["pick:ada"] = "202|muffin tin|204|";
	rows["pick:bob"] = "202|muffin|205|";
	return rows;
}

// A GAME NOBODY WON ANYTHING IN, which the other game's premise makes ordinary
// rather than strange: every prize two people deep, so nwiTally() finds two
// collisions and no winners. Built from the same field layouts as game() above
// and for the same reason.
string [string] noWinners() {
	string [string] rows;
	rows["player:dowel"] = "Dowel|in|102|in please";
	rows["player:gudgeon"] = "Gudgeon|in|103|hi";
	rows["player:ada"] = "Ada|in|104|hello";
	rows["player:bob"] = "Bob|in|105|hello";

	rows["pick:dowel"] = "201|plovers egg|202|";
	rows["pick:gudgeon"] = "201|plover egg|203|";
	rows["pick:ada"] = "202|muffin tin|204|";
	rows["pick:bob"] = "202|muffin|205|";
	return rows;
}

void main() {
	string [string] rows = game();

	// --- What the record says has been said ---------------------------------------

	check("a winner's key is their name, lower-cased",
		nwiAnnouncedKey("w", "Spile"), "w:spile");
	check("and a prize's is its item id", nwiAnnouncedKey("c", "201"), "c:201");

	checkInt("nothing is announced in a fresh game", count(nwiAnnounced(rows)), 0);
	rows["announced:c:201"] = "true";
	checkInt("a row written is a row announced", count(nwiAnnounced(rows)), 1);
	// AN EMPTY VALUE IS AN UNTICK. The record is append-only, so taking a tick
	// back is a later line rather than a deletion -- the same shape a withdrawn
	// pick has. A reader that counted the line rather than its value would
	// leave a host unable to undo a tick, which is the one thing a tick has to
	// be able to do.
	rows["announced:c:201"] = "";
	checkInt("and an empty one is the untick", count(nwiAnnounced(rows)), 0);

	// --- The order ------------------------------------------------------------------

	rows = game();
	nwi_step step = nwiNextStep(rows);
	// THE COLLISIONS FIRST, which is the host's own order: what nobody got is
	// the story, and the winners are the end of it.
	check("the first thing said is a prize nobody got", step.kind, "loser");
	check("and it is named by its item id", step.what, "201");
	check("which is also its key", step.key, "c:201");

	rows["announced:c:201"] = "true";
	step = nwiNextStep(rows);
	check("then the other collision", step.kind, "loser");
	check("", step.key, "c:202");

	rows["announced:c:202"] = "true";
	step = nwiNextStep(rows);
	check("then a winner", step.kind, "winner");
	// NAMED AS KoL SPELLS IT, not lower-cased: the caller sends this player a
	// prize, and a kmail addressed to "spile" goes nowhere.
	check("as KoL spells them", step.what, "Spile");
	check("keyed lower-cased", step.key, "w:spile");

	rows["announced:w:spile"] = "true";
	step = nwiNextStep(rows);
	check("then the other winner", step.what, "Tenon");

	rows["announced:w:tenon"] = "true";
	step = nwiNextStep(rows);
	check("then the thank-you", step.kind, "thanks");
	check("which names nothing", step.what, "");

	rows["thanked"] = "true";
	step = nwiNextStep(rows);
	// NOTHING LEFT IS WHAT CLOSES THE GAME. An empty kind is the run's only
	// way of knowing it is finished, so a kind that never emptied would be a
	// game that never ended.
	check("and then there is nothing left to say", step.kind, "");

	// --- A row the host announced themselves ----------------------------------------
	//
	// The whole point of the tick: the host named these people in the story, so
	// the run must not name them again. The prize is not this function's
	// business and goes out either way -- see nwiCompleteStep().
	rows = game();
	rows["announced:c:201"] = "true";
	rows["announced:c:202"] = "true";
	rows["announced:w:spile"] = "true";
	step = nwiNextStep(rows);
	check("a ticked winner is skipped entirely", step.what, "Tenon");

	// --- How much is left ------------------------------------------------------------

	rows = game();
	// Two collisions, two winners and the thank-you.
	checkInt("a whole finish is five lines", nwiCompleteLeft(rows), 5);
	rows["announced:c:201"] = "true";
	rows["announced:w:tenon"] = "true";
	checkInt("two ticked leaves three", nwiCompleteLeft(rows), 3);
	rows["announced:c:202"] = "true";
	rows["announced:w:spile"] = "true";
	checkInt("the thank-you is the last one", nwiCompleteLeft(rows), 1);
	rows["thanked"] = "true";
	checkInt("and then none", nwiCompleteLeft(rows), 0);

	// --- The run's own three rows -----------------------------------------------------

	rows = game();
	check("a game nobody has handed over has no state", nwiCompleteState(rows), "");
	checkBool("and is not running", nwiCompleting(rows), false);
	rows["complete"] = NWI_COMPLETE_RUNNING;
	checkBool("handed over, it is", nwiCompleting(rows), true);
	rows["complete"] = NWI_COMPLETE_STOPPED;
	// STOPPED IS NOT RUNNING AND NOT DONE. The page asks for a step only while
	// the run is running, so this is what Stop has to leave behind -- a value
	// that is neither of the other two would quietly keep the run going.
	checkBool("stopped, it is not", nwiCompleting(rows), false);
	rows["complete"] = NWI_COMPLETE_DONE;
	checkBool("finished, it is not either", nwiCompleting(rows), false);

	checkInt("a run that has said nothing has no timestamp", nwiCompleteAt(rows), 0);
	rows["completeat"] = "1764700000";
	checkInt("and one that has, has", nwiCompleteAt(rows), 1764700000);
	// NOT A NUMBER IS NOUGHT, which means "due now" rather than a step that can
	// never come round: a record edited by hand must not be able to stop a run
	// for ever.
	rows["completeat"] = "soon";
	checkInt("anything else is due now", nwiCompleteAt(rows), 0);

	checkBool("nobody has been thanked yet", nwiThanked(rows), false);
	rows["thanked"] = "true";
	checkBool("until they have", nwiThanked(rows), true);

	// --- Which half of the finish a run is saying -------------------------------------
	//
	// The two buttons a host presses are the two scopes, so these cases are the
	// buttons: Read Losers says what nobody got and stops, Read Winners says
	// the winners and thanks the room. Everything above this line is the
	// unscoped behaviour, which no button sends any more and which a page open
	// since before this shipped still relies on -- see NWI_SCOPE_ALL.

	rows = game();
	check("a record that does not say has no scope",
		nwiCompleteScope(rows), NWI_SCOPE_ALL);
	rows["completescope"] = NWI_SCOPE_LOSERS;
	check("and one that does, has", nwiCompleteScope(rows), NWI_SCOPE_LOSERS);

	// WHAT EACH SCOPE WILL SAY. The thank-you belongs to the winners run alone:
	// a losers run that thanked the room would be ending a game whose prizes
	// nobody has handed over.
	checkBool("a losers run says the collisions",
		nwiScopeSays(NWI_SCOPE_LOSERS, "loser"), true);
	checkBool("and not the winners",
		nwiScopeSays(NWI_SCOPE_LOSERS, "winner"), false);
	checkBool("and never the thank-you",
		nwiScopeSays(NWI_SCOPE_LOSERS, "thanks"), false);
	checkBool("a winners run says the winners",
		nwiScopeSays(NWI_SCOPE_WINNERS, "winner"), true);
	checkBool("and the thank-you after them",
		nwiScopeSays(NWI_SCOPE_WINNERS, "thanks"), true);
	checkBool("and not the collisions",
		nwiScopeSays(NWI_SCOPE_WINNERS, "loser"), false);
	checkBool("the old everything-run still says all of it",
		nwiScopeSays(NWI_SCOPE_ALL, "loser")
			&& nwiScopeSays(NWI_SCOPE_ALL, "winner")
			&& nwiScopeSays(NWI_SCOPE_ALL, "thanks"), true);

	// A LOSERS RUN, start to finish. Both collisions in the known order, and
	// then nothing -- which is what tells nwiCompleteStep() the run is over,
	// and is why that step leaves the stage alone instead of closing the game.
	rows = game();
	step = nwiNextStep(rows, NWI_SCOPE_LOSERS);
	check("a losers run starts at the first collision", step.key, "c:201");
	rows["announced:c:201"] = "true";
	step = nwiNextStep(rows, NWI_SCOPE_LOSERS);
	check("then the other one", step.key, "c:202");
	rows["announced:c:202"] = "true";
	step = nwiNextStep(rows, NWI_SCOPE_LOSERS);
	check("and then it is done, with nobody thanked", step.kind, "");
	checkBool("and the thank-you still owed", nwiThanked(rows), false);

	// A WINNERS RUN SKIPS STRAIGHT PAST THEM, even with both collisions unread.
	// This is the case the whole change is for: a host who wants the winners
	// read out and the game ended, without the story being told for them.
	rows = game();
	step = nwiNextStep(rows, NWI_SCOPE_WINNERS);
	check("a winners run starts at the first winner", step.key, "w:spile");
	rows["announced:w:spile"] = "true";
	step = nwiNextStep(rows, NWI_SCOPE_WINNERS);
	check("then the other winner", step.what, "Tenon");
	rows["announced:w:tenon"] = "true";
	step = nwiNextStep(rows, NWI_SCOPE_WINNERS);
	check("then the thank-you", step.kind, "thanks");

	// THE TICK IS OBEYED IN EITHER SCOPE, which is the whole point of it: a row
	// the host named in their own words is not named again by a script.
	rows = game();
	rows["announced:c:201"] = "true";
	rows["announced:w:spile"] = "true";
	check("a ticked collision is skipped in a losers run",
		nwiNextStep(rows, NWI_SCOPE_LOSERS).key, "c:202");
	check("and a ticked winner in a winners run",
		nwiNextStep(rows, NWI_SCOPE_WINNERS).what, "Tenon");

	// COUNTED IN THE SCOPE THAT IS RUNNING, off the same nwiScopeSays() the
	// step itself reads -- so the number on the button, the number in the
	// status line and the lines that actually get said are one answer.
	rows = game();
	checkInt("a losers run owes two lines",
		nwiCompleteLeft(rows, NWI_SCOPE_LOSERS), 2);
	checkInt("a winners run owes three, the thank-you among them",
		nwiCompleteLeft(rows, NWI_SCOPE_WINNERS), 3);
	checkInt("and the two together are the whole finish",
		nwiCompleteLeft(rows, NWI_SCOPE_ALL), 5);
	rows["announced:c:201"] = "true";
	checkInt("a tick takes one off its own scope",
		nwiCompleteLeft(rows, NWI_SCOPE_LOSERS), 1);
	checkInt("and none off the other",
		nwiCompleteLeft(rows, NWI_SCOPE_WINNERS), 3);
	rows["thanked"] = "true";
	checkInt("a thanked room leaves the winners alone",
		nwiCompleteLeft(rows, NWI_SCOPE_WINNERS), 2);
	checkInt("and the losers run untouched",
		nwiCompleteLeft(rows, NWI_SCOPE_LOSERS), 1);

	// --- The night nobody won anything -----------------------------------------------
	//
	// A LOSERS RUN ENDS THAT EVENING, which is the one case where the scope
	// alone gives the wrong answer. No winners means neither winners button is
	// drawn at all (READS hides the fast one on an empty list), so the
	// collisions are the whole result -- and without this the host could read
	// the game out and have no way to close it but Abort, which marks a night
	// that went perfectly as unfinished. COwliCK, 2026-12-18: "the host
	// shouldn't need to click anything after".

	rows = game();
	checkBool("a winners run ends the evening",
		nwiScopeEnds(rows, NWI_SCOPE_WINNERS), true);
	checkBool("and a losers run does not, with winners still to come",
		nwiScopeEnds(rows, NWI_SCOPE_LOSERS), false);
	checkBool("the old everything-run ends it too",
		nwiScopeEnds(rows, NWI_SCOPE_ALL), true);

	rows = noWinners();
	checkInt("a game nobody won has collisions", count(nwiTally(rows).contested), 2);
	checkInt("and no winners", count(nwiTally(rows).winners), 0);
	checkBool("so its losers run ends the evening",
		nwiScopeEnds(rows, NWI_SCOPE_LOSERS), true);

	// AND THE THANK-YOU IS ONE OF ITS LINES, counted and said. These two have
	// to agree: nwiCompleteLeft() is the number on the button and in the status
	// line, and nwiNextStep() is what actually gets said.
	checkInt("its losers run owes a line for the thank-you",
		nwiCompleteLeft(rows, NWI_SCOPE_LOSERS), 3);
	rows["announced:c:201"] = "true";
	rows["announced:c:202"] = "true";
	check("and reaches it once the collisions are read",
		nwiNextStep(rows, NWI_SCOPE_LOSERS).kind, "thanks");
	rows["thanked"] = "true";
	check("and then has nothing left",
		nwiNextStep(rows, NWI_SCOPE_LOSERS).kind, "");
	checkInt("and owes nothing", nwiCompleteLeft(rows, NWI_SCOPE_LOSERS), 0);

	// THE ORDINARY GAME IS UNTOUCHED BY IT, which is the half worth pinning
	// twice: a losers run there still stops without thanking anybody, because
	// the winners have not been read out yet.
	rows = game();
	rows["announced:c:201"] = "true";
	rows["announced:c:202"] = "true";
	check("a losers run in an ordinary game still stops",
		nwiNextStep(rows, NWI_SCOPE_LOSERS).kind, "");
	checkBool("with the room unthanked", nwiThanked(rows), false);

	if (failures == 0) print("nwi_finish: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
