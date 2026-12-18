// tests/nwi_ewigame.test.ash -- a whole Everybody Wins It game, played against
// itself.
//
// Run from inside KoLmafia:  call tests/nwi_ewigame.test.ash
//
// WHAT IT IS FOR, and why it is not tests/nwi_ewi.test.ash. That file checks
// the rules against records built by hand and touches nothing, which is what
// makes it runnable headless. This one PLAYS a game: it opens one, lets five
// players PM their lists, and presses every button a host presses, in order,
// through to a shelf that is empty and nobody empty-handed. The things only
// this can reach are the ones that live between the parts --
//
//   - that nwiOpen() records the mode and nwiChat() then routes a PM to
//     nwiBotList() instead of nwiBotPick();
//   - that a refused list does not overwrite a list that read, and a second
//     readable one replaces the first WHOLE -- both rules about the record,
//     which needs a game id, which needs a preference;
//   - that a list sent before the shelf is up is held and rematched;
//   - that closing the picks lands in `prizes` rather than `tally`;
//   - that the round moves refuse each other in the right order, which is the
//     whole of what stops two reveals overlapping in front of a room.
//
// IT FORCES DRY RUN ON and puts it back, so nothing is said and nothing is
// mailed. It does write a real game file under data/ and does move nwiPhase,
// which is the point -- see the guard at the top of main(), which is
// tests/nwi_game.test.ash's and is there for its reason: on 2026-11-28 a run
// against a live install left a host's open signups reading `idle` in front of
// their players.
//
// THE PAUSE IS SET TO ITS FLOOR, one second, and the test waits it out rather
// than reaching past it. A reveal that is not due yet is refused by
// nwiEwiReveal() and that refusal is the only thing keeping two consoles from
// rolling one prize twice, so it is checked rather than configured away.

import <nwi_run.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

void check(string what, int got, int want) {
	check(what, got.to_string(), want.to_string());
}

void check(string what, boolean got, boolean want) {
	check(what, got.to_string(), want.to_string());
}

// A shelf, written straight into the record rather than fetched -- the fetch
// has its own test against a captured page, and what is wanted here is five
// prizes to rank.
//
// FIVE PRIZES AND FIVE PLAYERS, which is the smallest shelf that can make the
// name true. The final round then has to place exactly the ones the lists did
// not, which is the case most likely to be wrong.
void plantShelf() {
	int gen = nwiShelfGeneration() + 1;
	buffer lines;
	foreach what in $items[
		earthenware muffin tin,
		Hodgman's blanket,
		cocoa of youth,
		peace turkey outline,
		Tales from the Fireside
	] lines.append("shelf:" + gen + ":" + what.to_int() + "\t1\n");
	lines.append("shelf:at\t" + (now_to_int() / 1000) + "\n");
	lines.append("shelf:gen\t" + gen + "\n");
	append_buffer_to_file(lines, "data/" + nwiGameFile());
}

// Their list as the record holds it: the prize names, in rank order, so a
// check reads like the sentence the player was sent back.
string listed(string player) {
	nwi_list [string] lists = nwiLists();
	string key = player.to_lower_case();
	if (!(lists contains key)) return "(nothing)";
	int [int] ids = nwiListItems(lists[key]);
	// HELD AND REFUSED BOTH HAVE NO IDS, and they are not the same row: a held
	// list is one sent before the shelf was stocked and owed an answer, a
	// refused one is words kept so the host can read them. Telling them apart
	// is the whole point of nwiHasListSaid(), so a helper that printed
	// "(held)" for either would hide exactly the bug this file now covers.
	if (count(ids) == 0) {
		return lists[key].state == "held" ? "(held)" : "(no ids)";
	}
	string out = "";
	foreach i, id in ids {
		if (out != "") out = out + ", ";
		out = out + nwiItemName(id.to_item());
	}
	return out;
}

string wonBy(string player) {
	int [string] won = nwiEwiWonBy(nwiRead());
	string key = player.to_lower_case();
	return (won contains key) ? nwiItemName(won[key].to_item()) : "(nothing)";
}

void main() {
	// IT WILL NOT RUN OVER A LIVE GAME -- tests/nwi_game.test.ash's guard,
	// word for word, because this moves the same two preferences.
	string live = nwiPhase();
	if (live != "idle" && live != "done") {
		print("nwi_ewigame: a game is live (" + live + ") -- not running over it.", "red");
		print("Finish or abandon it first; this test moves nwiPhase.", "red");
		return;
	}

	string wasDry = get_property("nwiDryRun");
	string wasMode = get_property("nwiMode");
	string wasPhase = get_property("nwiPhase");
	string wasGame = get_property("nwiGameId");
	string wasCap = get_property("nwiPlayerCap");
	string wasNicks = get_property("nwiNicknames");
	string wasPause = get_property("nwiRollPauseSeconds");
	// AND THE INDEX, for the reason tests/nwi_game.test.ash's guard gives: the
	// record is this suite's own file, but nwiIndexGame() appends to the one
	// list of games a host's history page reads, so a run without this leaves
	// a game played by nwiPlayer* names in their console.
	buffer wasIndex = file_to_buffer("data/nwi_games.txt");

	set_property("nwiDryRun", "true");
	set_property("nwiPlayerCap", "0");
	set_property("nwiNicknames", "");
	set_property("nwiRollPauseSeconds", "1");
	set_property("nwiMode", "ewi");
	set_property("nwiPhase", "idle");
	set_property("nwiGameId", "");

	// --- Opening ------------------------------------------------------------------

	nwi_move opened = nwiOpen(30);
	check("a game opens", opened.ok, true);
	// THE MODE IS IN THE RECORD, which is the decision everything else rests
	// on: from here the preference is never read again, so a host moving the
	// radio mid-game changes the next one and not this one.
	check("and it is this game", nwiEwi(), true);
	set_property("nwiMode", "nwi");
	check("even after the setting moves under it", nwiEwi(), true);
	set_property("nwiMode", "ewi");

	// --- A list that arrives before the shelf ---------------------------------------

	nwiChat("nwiPlayerBasket", "sign me up", "");
	nwiChat("nwiPlayerTrowel", "me too please", "");
	nwiChat("NWIplAyerGrommet", "o/", "");
	nwiChat("nwiPlayerCrate", "in!", "");
	nwiChat("nwiPlayerLadle", "yes please", "");
	check("five joined", nwiPlayerCount(), 5);

	check("signups close", nwiClose().ok, true);

	// HELD, NOT REFUSED. The case is not stocked yet, so there is nothing to
	// match against and the words are kept until there is.
	nwiChat("nwiPlayerBasket", "cocoa of youth, Hodgman's blanket", "");
	check("a list before the shelf is held", listed("nwiPlayerBasket"), "(held)");

	// THE STAGE MOVES BY HAND, as in tests/nwi_game.test.ash: the fetch from
	// the Display Case has its own test against a captured page, and what is
	// wanted here is five prizes to rank.
	check("the stage advances to the shelf", nwiAdvance("shelf"), true);
	plantShelf();
	check("the shelf is up", count(nwiShelf()), 5);

	// AND READ AGAIN WHEN IT ARRIVES, which is the promise the held answer
	// made. nwiRematch() is what the console's shelf button calls.
	nwi_rematch again = nwiRematch();
	check("the held list is rematched", again.matched, 1);
	check("and it reads in order", listed("nwiPlayerBasket"),
		"cocoa of youth, Hodgman's blanket");

	check("the picks open", nwiPicksOpen().ok, true);

	// --- Lists arriving live ----------------------------------------------------------

	// THE TYPO TOLERANCE WORKS INSIDE A LIST, which is not obvious from either
	// end: nwiMatch() is run once per entry, so nwiTypoMax applies to each as
	// it would to a single pick. Measured, after this test first expected the
	// opposite: "earthenwaer" reads as earthenware.
	nwiChat("nwiPlayerTrowel", "cocoa of youth, earthenwaer muffin tin", "");
	check("a near-miss inside a list still reads", listed("nwiPlayerTrowel"),
		"cocoa of youth, earthenware muffin tin");

	// AND ONE ENTRY NOBODY COULD READ REFUSES THE WHOLE LIST -- a ranking is
	// one thing, and a list taken with a hole in it is a ranking the player
	// never sent. Nothing is taken: their words are kept with no ids against
	// them so the host can read what they meant.
	nwiChat("nwiPlayerCrate", "seal tooth, cocoa of youth", "");
	// "(no ids)" AND NOT "(held)": a refused list and a held one both have no
	// ids, and listed() used to print "(held)" for both -- which read as this
	// check passing for the right reason when it would have passed either way.
	check("one unreadable entry takes nothing", listed("nwiPlayerCrate"),
		"(no ids)");
	nwiChat("nwiPlayerCrate", "cocoa of youth", "");
	check("and the list they send next reads", listed("nwiPlayerCrate"),
		"cocoa of youth");

	// A REFUSED LIST MUST NOT COST THEM THE ONE THAT READ, which is the rule
	// that matters most here: people talk in the pick window.
	nwiChat("nwiPlayerTrowel", "wait, do you have a wand of nagamar?", "");
	check("talking afterwards changes nothing", listed("nwiPlayerTrowel"),
		"cocoa of youth, earthenware muffin tin");

	// AND A SECOND READABLE ONE REPLACES IT WHOLE, rather than appending --
	// a player who changes their mind sends the whole ranking again.
	nwiChat("nwiPlayerTrowel", "Tales from the Fireside", "");
	check("a second list replaces the first", listed("nwiPlayerTrowel"),
		"Tales from the Fireside");
	nwiChat("nwiPlayerTrowel", "cocoa of youth", "");
	check("and one entry is a whole list", listed("nwiPlayerTrowel"),
		"cocoa of youth");

	// DUPLICATES GO QUIETLY, and the echo is the cleaned list.
	nwiChat("NWIplAyerGrommet",
		"peace turkey outline, cocoa of youth, peace turkey outline", "");
	check("a repeat is dropped", listed("NWIplAyerGrommet"),
		"peace turkey outline, cocoa of youth");

	// --- The player who never sent a list ------------------------------------------
	//
	// COwliCK, 2026-12-13: they sit the game out. The rounds run without
	// them, they are in nobody's claimants and nobody's hat, and they are not
	// counted against the shelf.
	//
	// THIS IS WHERE THE GAME USED TO DIE. The round was refused while anybody
	// had no list, and in `prizes` there is no way to empty that list: the
	// player cannot send one (nwiChat returns in this stage), cannot be
	// removed (nwiRemovePlayer stops at the picks -- checked below, since it
	// is what the console's own button calls), cannot be kicked, and the
	// final round refuses too. The only buttons left were Finish and Abandon.

	check("the picks close into the prizes stage", nwiTallyUp().ok, true);
	check("and not the tally", nwiPhase(), "prizes");

	check("somebody is still listless", count(nwiMissing()), 1);
	// nwiRemovePlayer(), NOT nwiRemove(): the first is the move behind the
	// console's Remove tick and `nwi remove`, the second is the record writer
	// underneath it. An earlier version of this test called the writer and so
	// pinned a remedy the host does not have.
	check("and the host cannot take them off this late",
		nwiRemovePlayer("nwiPlayerLadle").ok, false);
	check("nor say anything on their behalf",
		listed("nwiPlayerLadle"), "(nothing)");

	nwi_move opening = nwiEwiBeginRound();
	check("the round opens anyway", opening.ok, true);
	check("and the note says who is sitting out",
		opening.note.contains_text("nwiPlayerLadle"), true);
	check("the game is in round one", nwiEwiRound(nwiRead()), 1);
	check("and they are not playing",
		(nwiEwiPlaying(nwiRead()) contains "nwiplayerladle"), false);

	// --- Round one: one sole winner, one roll --------------------------------------------
	//
	// Basket, Trowel and Crate all lead with the cocoa and Grommet alone leads
	// with the turkey, so the turkey is announced and the cocoa is a roll
	// between three.
	//
	// AND THE FINAL ROUND IS REACHED WHATEVER THE DIE SAYS, which is the
	// point of Trowel's and Crate's lists being one entry deep: two of those
	// three lose the cocoa, at least one of the losers has no second choice,
	// and a player with no choices left and nothing in hand is exactly what
	// the final round is for. An earlier fixture gave everybody two entries,
	// and the game resolved in two rounds every time -- so the final round's
	// four checks never ran, and the file's own header claimed to cover the
	// case "most likely to be wrong" while skipping it.

	int COCOA = $item[cocoa of youth].to_int();
	int TURKEY = $item[peace turkey outline].to_int();
	int TALES = $item[Tales from the Fireside].to_int();
	int TIN = $item[earthenware muffin tin].to_int();
	int BLANKET = $item[Hodgman's blanket].to_int();

	check("two prizes are in play", count(nwiEwiRoundItems(nwiRead(), 1)), 2);
	check("three want the cocoa", count(nwiEwiContenders(nwiRead(), COCOA)), 3);
	check("one wants the turkey", count(nwiEwiContenders(nwiRead(), TURKEY)), 1);

	// THE WRONG MOVE FOR THE PRIZE IS REFUSED, both ways round: announcing a
	// prize three people want would hand it to whichever of them sorted first.
	check("a contested prize will not be announced",
		nwiEwiAward(COCOA.to_string()).ok, false);
	check("and an uncontested one will not be rolled for",
		nwiEwiRollFor(TURKEY.to_string()).ok, false);

	nwi_move sole = nwiEwiAward(TURKEY.to_string());
	check("the sole pick is announced", sole.ok, true);
	check("and the right player won it", wonBy("NWIplAyerGrommet"),
		"peace turkey outline");
	check("the winner is out of the game",
		(nwiEwiPlaying(nwiRead()) contains "nwiplayergrommet"), false);

	// --- The roll ------------------------------------------------------------------------

	nwi_move rolling = nwiEwiRollFor(COCOA.to_string());
	check("the roll is called", rolling.ok, true);
	check("with everybody in it numbered",
		count(nwiRollPlayers(nwiEwiPending(nwiRead()))), 3);

	// NOTHING ELSE WHILE IT IS IN THE AIR. The room has been told three names
	// and is waiting on a die; a second announcement on top of that is the one
	// thing a minute-long pause cannot survive.
	check("a second roll is refused", nwiEwiRollFor(TALES.to_string()).ok, false);
	check("so is an announcement", nwiEwiAward(TALES.to_string()).ok, false);
	check("and so is the next round", nwiEwiBeginRound().ok, false);

	// AND THE DIE IS NOT READY YET, which is the check that keeps two open
	// consoles from rolling one prize twice.
	nwi_move soon = nwiEwiReveal();
	check("the reveal is refused before it is due", soon.ok, false);
	check("and says how long is left", soon.why.contains_text("not due"), true);

	wait(2);
	nwi_move landed = nwiEwiReveal();
	check("the die lands once it is due", landed.ok, true);
	check("and says what it rolled", landed.note.contains_text("1d3"), true);
	check("the roll is spent", nwiEwiPending(nwiRead()).what, 0);
	check("and somebody has the cocoa",
		(nwiEwiWon(nwiRead()) contains COCOA), true);
	check("by a roll, which is recorded",
		nwiEwiWon(nwiRead())[COCOA].how, "roll");

	// THE LOSERS ARE STILL PLAYING, which is the difference from the other
	// game: two of those three lost a roll and are in the next round.
	check("two of the three are still in", count(nwiEwiPlaying(nwiRead())), 2);

	// --- Round two, and the skip rule ------------------------------------------------------

	check("round one is finished", nwiEwiRoundLive(nwiRead()), false);

	// WHETHER THERE IS A ROUND TWO AT ALL IS THE DIE'S ANSWER, and that is the
	// game rather than a flaw in it. All three cocoa contenders go to a 1d3,
	// two of them sent a one-entry list, and only nwiPlayerBasket ranked
	// anything second (the blanket). So if Basket is the one who wins the
	// cocoa, every list still in the game is used up and the final round is
	// what comes next -- nwiEwiNextRound() answers 0 and nwiEwiBeginRound()
	// says so.
	//
	// THIS WAS TWO UNCONDITIONAL CHECKS AND FAILED ON ONE ROLL IN THREE. They
	// passed for a year because Basket winning is the minority case; measured
	// 2026-12-18, three runs, two of them red. Everything after this point was
	// already written to take the rounds as it finds them -- the loops walk
	// nwiEwiRoundItems(), the final round absorbs whoever is left -- so these
	// were the only two lines in the file that assumed a particular winner.
	//
	// BOTH BRANCHES ARE PINNED, which is more than the old pair managed: the
	// "every list is used up" refusal had no test at all before this.
	int second = nwiEwiNextRound(nwiRead());
	if (second == 0) {
		check("with every list used up, no further ranked round opens",
			nwiEwiBeginRound().ok, false);
		check("and the game is still in round one",
			nwiEwiRound(nwiRead()), 1);
	} else {
		check("round two opens", nwiEwiBeginRound().ok, true);
		check("and the game says so", nwiEwiRound(nwiRead()), 2);
	}

	// WHOEVER WON THE COCOA IS GONE AND THE COCOA WITH THEM. Of the players
	// left, only one ranked anything second, and a player whose second choice
	// was the cocoa skips the round rather than sliding along to their third.
	// With no round two these loops walk an empty list, which is the right
	// answer and not a skipped check -- the count is pinned above.
	foreach i, id in nwiEwiRoundItems(nwiRead(), 2) {
		check("round two offers a prize nobody has won",
			(nwiEwiWon(nwiRead()) contains id), false);
	}

	// Give out whatever round two holds, one press a prize, as a host does.
	foreach i, id in nwiEwiRoundItems(nwiRead(), 2) {
		if (count(nwiEwiContenders(nwiRead(), id)) == 1) {
			check("round two's prize is announced",
				nwiEwiAward(id.to_string()).ok, true);
		} else {
			check("round two's prize goes to a roll",
				nwiEwiRollFor(id.to_string()).ok, true);
			wait(2);
			check("and the die lands", nwiEwiReveal().ok, true);
		}
	}

	// --- The final round ---------------------------------------------------------------
	//
	// COwliCK, 2026-12-13: "we need a final round where we pick the prizes not
	// given out and roll a winner for each." It is also where a prize nobody
	// ranked at all ends up -- the blanket, which only one list named and that
	// player may well have won something else by now.

	// BOUNDED, AND THE BOUND IS NOT PARANOIA. The first version of this loop
	// turned on a condition the loop body was supposed to change, and when an
	// earlier check failed -- the stage never reached `shelf`, so every move
	// in here was refused -- the body changed nothing and it span: eight
	// thousand refusals a second against a live KoLmafia, with nwiPhase held
	// where the test had put it. A test that moves a host's preferences must
	// be able to reach its own teardown even when every check in it fails.
	int guard = 0;
	while (nwiEwiNextRound(nwiRead()) != 0 && guard < 10) {
		guard = guard + 1;
		check("another ranked round opens", nwiEwiBeginRound().ok, true);
		foreach i, id in nwiEwiRoundItems(nwiRead(), nwiEwiRound(nwiRead())) {
			if (count(nwiEwiContenders(nwiRead(), id)) == 1) {
				nwiEwiAward(id.to_string());
			} else {
				nwiEwiRollFor(id.to_string());
				wait(2);
				nwiEwiReveal();
			}
		}
	}

	// NOT `if`, ANY MORE. With two of the three cocoa contenders holding a
	// one-entry list, somebody always reaches here with nothing -- so this is
	// a check that the final round is REACHED as well as that it works. The
	// `if` was how four checks sat in this file for a day without ever
	// running.
	check("somebody is still empty-handed",
		count(nwiEwiPlaying(nwiRead())) > 0, true);
	if (count(nwiEwiPlaying(nwiRead())) > 0) {
		check("the final round opens", nwiEwiFinalRound().ok, true);
		check("and it knows itself", nwiEwiFinal(nwiRead()), true);
		// EVERYBODY LEFT IS ON EVERY PRIZE LEFT, their lists being used up.
		int [int] left = nwiEwiLeftovers(nwiRead());
		check("there is something left to win", count(left) > 0, true);
		int spin = 0;
		while (count(nwiEwiPlaying(nwiRead())) > 0
			&& count(nwiEwiLeftovers(nwiRead())) > 0 && spin < 10) {
			spin = spin + 1;
			int id = nwiEwiLeftovers(nwiRead())[0];
			if (count(nwiEwiContenders(nwiRead(), id)) == 1) {
				nwiEwiAward(id.to_string());
			} else {
				nwiEwiRollFor(id.to_string());
				wait(2);
				nwiEwiReveal();
			}
		}
	}

	// --- The name of the game ---------------------------------------------------------
	//
	// THE ONE CHECK THE WHOLE FILE IS FOR. Four players, five prizes, and
	// nobody goes home with nothing.
	check("the rounds ran without spinning", guard < 10, true);
	check("everybody playing won something", count(nwiEwiPlaying(nwiRead())), 0);
	check("four prizes went out", count(nwiEwiWon(nwiRead())), 4);
	check("each of them to somebody different",
		count(nwiEwiWonBy(nwiRead())), 4);
	check("one prize is left over", count(nwiEwiLeftovers(nwiRead())), 1);
	// AND THE ONE WHO NEVER SENT A LIST GOT NOTHING, which is the cost of the
	// rule and the reason the host is told their name every round.
	check("the listless player won nothing", wonBy("nwiPlayerLadle"),
		"(nothing)");

	// --- What this game does not do -----------------------------------------------------
	//
	// All three reads are built out of nwiTally(), which this game never
	// writes, so all three are refused rather than left to answer "nobody won
	// anything". The page draws none of them here either -- EWI_STAGES gives
	// both reading stages an empty moves list -- and this is the half of that
	// pair which holds if somebody ever deletes the overlay.
	check("the bulk winners line is refused", nwiWinners().ok, false);
	check("so is reading the losers out", nwiReadLosers().ok, false);
	check("and so is reading the winners out", nwiReadWinners().ok, false);

	check("the game finishes", nwiFinish().ok, true);
	check("and nothing is live", nwiPhase(), "done");

	set_property("nwiRollPauseSeconds", wasPause);
	set_property("nwiNicknames", wasNicks);
	set_property("nwiPlayerCap", wasCap);
	set_property("nwiDryRun", wasDry);
	set_property("nwiMode", wasMode);
	set_property("nwiPhase", wasPhase);
	set_property("nwiGameId", wasGame);
	buffer_to_file(wasIndex, "data/nwi_games.txt");

	if (failures == 0) print("nwi_ewigame: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
