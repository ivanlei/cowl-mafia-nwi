// nwi.ash -- the gCLI side of hosting a game.
//
// KoLmafia makes a script in scripts/ a command by its filename, so this is
// `nwi` in the gCLI with no registration anywhere. One word per move, the same
// moves the console's buttons make, calling the same functions -- so a host
// without the relay browser open can run a whole game, and so the state is
// inspectable from the place everything else about KoLmafia is.
//
// VARARGS, so that a bare `nwi` is a legal call. With `void main(string args)`
// KoLmafia has no value for the parameter, asks for one with a modal dialog,
// and every gCLI command typed behind it queues up until somebody notices.

import <nwi_run.ash>
import <nwi_results.ash>

string nwiHelp() {
	buffer out;
	out.append("<table>");
	void row(string command, string what) {
		out.append("<tr><td><b>nwi " + command + "</b></td><td>&nbsp;" + what + "</td></tr>");
	}
	row("status", "where the game is up to");
	row("results [all] [text]",
		"every game played, newest first -- filter by date, player, nickname or item");
	row("open [minutes]", "announce signups, ladder counting down to this (default nwiSignupMinutes)");
	row("warn", "send whichever warning is due");
	row("close", "close signups");
	row("roster", "read the roster back");
	row("shelf", "read the Display Case shelf -- again, to pick up late prizes");
	row("shelfmail &lt;player&gt;", "kmail that player the shelf as it is now. No game needed");
	// THE PROCLAMATION ROWS, here rather than down with the game's moves
	// because none of them needs a game and none of them disturbs one -- the
	// same ground `shelfmail` and `testpick` stand on. See
	// relay/nwi_proclaim.ash.
	row("proclaim", "list the name proclamations you own and which is active. No game needed");
	row("proclaim next", "move to the next one by hand, and say why if it cannot");
	row("proclaim on|off", "whether saying anything moves it on (nwiProclaimRotate)");
	row("testpick &lt;item&gt;", "what a player saying that would be told. Changes nothing");
	row("picks", "tell everyone to go and choose");
	row("nudge", "name whoever has not picked");
	row("kick", "kick whoever has not picked and open their spots");
	row("remove &lt;player&gt;", "take a name off -- a PM that was never a signup. Says nothing");
	row("tally", "close the picks and work out the game");
	// THE THREE READS, in the order a host uses them: what nobody got, then the
	// winners either slowly or all at once. The page calls the last two
	// "Winners & Send (SLOW)" and "(FAST)" (see READS in relay/nwi_relay.js)
	// and these are the same two moves, so the words here name the same
	// difference -- a host who learns one is not learning the other from
	// scratch -- and both say that the prizes go with them.
	row("readlosers", "read out what nobody got, a line every nwiCompleteGapSeconds");
	row("readwinners", "read the winners out one at a time, each prize behind its announcement, then thank everybody and close");
	row("winners", "read the winner list out in one go AND send every prize, then thank everybody and close -- again for any left");
	// EVERYBODY WINS IT'S OWN WORDS, named for what the host would say rather
	// than for the record row behind them. They are in the same table as the
	// rest because they are the same game up to here, and a second help table
	// would be a page a host has to know to ask for.
	row("round", "Everybody Wins It: open the next round");
	row("award &lt;item id&gt;", "give a prize nobody else chose at this rank");
	row("roll &lt;item id&gt;", "start the roll for a prize several people chose");
	row("reveal", "roll the die now, once the pause is up");
	row("final", "open the final round: what is left, among whoever is left");
	row("unwin &lt;item id&gt;", "take a win back, while the prize is unsent");
	row("send &lt;player&gt;", "send that winner their prize");
	row("finish", "close the game");
	row("abort", "abandon it without finishing");
	out.append("</table>");
	return out.to_string();
}

// --- The proclamation rows -----------------------------------------------------

// WHAT THE HOST OWNS, FROM KoL AND NOT FROM THE CACHE. A host asking this
// question is usually asking it because they have just bought one, so the
// cached list is exactly the wrong answer -- it is forgotten first and the
// reply is whatever charsheet.php says now, which also refills the cache for
// the rotation.
void nwiCliProclaimList() {
	nwiProclaimForget();
	nwi_proclamation [int] owned = nwiProclaimOwned();
	if (count(owned) == 0) {
		print("nwi: could not read the proclamation list -- are you logged in?", "red");
		return;
	}
	foreach i, row in owned {
		print("  " + row.which + "  "
			// None is the row with no name. Printed as words rather than as an
			// empty column, because a blank line in a list reads as a fault.
			+ (row.name == "" ? "(the plain name)" : row.name)
			+ (row.blurb == "" ? "" : " -- " + row.blurb)
			+ (row.active ? "   <-- active" : ""),
			row.active ? "green" : "black");
	}
	// THE TWO SETTINGS WITH THE LIST, because what the list means depends on
	// them: a host looking at four proclamations wants to know whether the
	// rotation is even on, and whether the plain name is one of the turns.
	int turns = count(nwiProclaimCycle());
	print("nwi: rotation is " + (nwiProclaimOn() ? "ON" : "off")
		+ ", the plain name is "
		+ (nwiProclaimIncludesNone() ? "in the cycle" : "out of the cycle")
		+ ", so there "
		+ (turns == 1 ? "is 1 turn" : "are " + turns + " turns") + " in it",
		nwiProclaimOn() && turns < 2 ? "red" : "olive");
	// A ROTATION THAT CANNOT ROTATE IS WORTH SAYING ONCE, here, where a host is
	// looking. nwiProclaimTurn() deliberately says nothing at all -- it runs on
	// the chat script's queue, where a line would arrive detached from anything
	// the host did.
	if (nwiProclaimOn() && turns < 2) {
		print("nwi: nothing to rotate between -- own another proclamation, or"
			+ " put the plain name in the cycle (nwiProclaimNone)", "red");
	}
}

void nwiCliProclaim(string rest) {
	string asked = rest.to_lower_case();
	switch (asked) {
	case "":
		nwiCliProclaimList();
		return;
	case "next":
		nwi_proclaimed went = nwiProclaimNext();
		if (!went.ok) {
			print("nwi: " + (went.why == "" ? "did nothing" : went.why), "red");
			return;
		}
		print("nwi: now wearing "
			+ (went.name == "" ? "the plain name" : went.name)
			+ " (" + went.which + ")", "green");
		return;
	case "on":
	case "off":
		set_property("nwiProclaimRotate", asked == "on" ? "true" : "false");
		print("nwi: rotation is " + (asked == "on" ? "ON" : "off"), "olive");
		// ON WITH NOTHING TO ROTATE BETWEEN IS THE ONE CASE WORTH CHECKING
		// IMMEDIATELY, since the feature then does nothing and says nothing,
		// and the host has just told it to start.
		if (asked == "on" && count(nwiProclaimCycle()) < 2) {
			print("nwi: but there is nothing to rotate between -- `nwi proclaim`"
				+ " says why", "red");
		}
		return;
	}
	print("nwi: don't know \"proclaim " + rest + "\". Try `nwi proclaim`,"
		+ " `nwi proclaim next` or `nwi proclaim on|off`.", "red");
}

void nwiSayMove(nwi_move move) {
	if (!move.ok) {
		print("nwi: " + (move.why == "" ? "did nothing" : move.why), "red");
	} else if (move.note != "") {
		print("nwi: " + move.note, "green");
	} else {
		print("nwi: done", "green");
	}
	foreach i, line in move.said print("  said: " + line, "olive");
	// PARKED, NOT DROPPED. A channel line is posted by the NWI page, because
	// mafia refuses submitnewchat.php from a script -- see nwi_said.toPage in
	// nwi_chat.ash -- and there is no browser behind a gCLI command. These
	// used to be printed in red and go nowhere; now they wait in the record
	// and the console says them on its next poll, the same way the chatbot's
	// do. See nwiParked() in nwi_game.ash.
	//
	// IT MATTERS MOST FOR A KICK. nwiKickIdle() is written so that the room is
	// told BEFORE anybody is removed -- a kick nobody hears about is the one
	// shape of that move which cannot be undone from the channel -- and its
	// guard asks whether a line was built, which it was. So `nwi kick` from
	// the gCLI removed players from a game that was never told they had gone.
	//
	// A dry run does not reach here: nwiMoveSaid() puts a dry run's lines in
	// `said`, not in `say`, because nwiSayIn() leaves toPage false for them.
	foreach i, line in move.say {
		nwiParkGraf(line);
		print("  parked for the NWI page to say: " + line, "olive");
	}
}

void nwiStatus() {
	string stage = nwiPhase();
	print("nwi: " + stage + (nwiGameId() == "" ? "" : " (game " + nwiGameId() + ")"));
	if (stage == "idle" || nwiGameId() == "") return;

	print("  " + nwiPlayerCount() + " players, " + nwiOpenSpots() + " spot(s) open");

	// WHAT EACH OF THEM WROTE, while signups are open. There is no keyword, so
	// a PM about anything at all is a signup, and this is the list the host
	// reads to find the one that was not -- `nwi remove <name>` takes it off.
	// Only in this stage: it is one line per player, which is forty-odd lines
	// in a real game, and this is the only window where it is the question.
	if (stage == "signups") {
		foreach key, who in nwiPlayers() {
			if (who.state != "in") continue;
			print("    " + who.name + ": " + (who.said == "" ? "(nothing recorded)"
				: "\"" + who.said + "\""), "olive");
		}
	}
	nwi_prize [item] shelf = nwiShelf();
	print("  shelf: " + (count(shelf) == 0 ? "not read yet" : count(shelf) + " prizes"));

	string [string] rows = nwiRead();
	boolean ewi = nwiEwi(rows);

	string [int] missing = nwiMissing();
	if (count(missing) > 0) {
		print("  still to " + (ewi ? "send a list" : "pick")
			+ " (" + count(missing) + "): " + nwiJoinNames(missing));
	}

	// EVERYBODY WINS IT INSTEAD OF THE TALLY, because this game has no tally:
	// nwiTally() reads `pick:` rows and an Everybody Wins It record holds
	// `list:` rows and the prizes it has already given out.
	//
	// WITH EVERY PRIZE'S ITEM ID, which is the whole reason this block is
	// worth printing: `nwi award` and `nwi roll` take an id, and without this
	// a host at the gCLI would have no way to learn one but to go and look it
	// up. The console's rows carry the same ids.
	if (ewi) {
		print("  " + (nwiEwiFinal(rows) ? "the final round"
			: (nwiEwiRound(rows) == 0 ? "no round open yet"
				: "round " + nwiEwiRound(rows)))
			+ ": " + count(nwiEwiPlaying(rows)) + " still empty-handed, "
			+ count(nwiEwiLeftovers(rows)) + " prize(s) not given out");
		if (!nwiEwiEnoughPrizes(rows)) {
			print("    fewer prizes than players: somebody goes home with"
				+ " nothing unless the shelf grows", "red");
		}
		nwi_roll pending = nwiEwiPending(rows);
		if (pending.what != 0) {
			print("    rolling for " + nwiPrizeNameOf(pending.what) + " among "
				+ nwiJoinNames(nwiEwiShownAll(rows, nwiRollPlayers(pending)))
				+ " -- `nwi reveal` when the pause is up", "olive");
		} else {
			int [int] offering;
			if (nwiEwiFinal(rows)) offering = nwiEwiLeftovers(rows);
			else offering = nwiEwiRoundItems(rows, nwiEwiRound(rows));
			foreach i, id in offering {
				string [int] who = nwiEwiContenders(rows, id);
				if (count(who) == 0) continue;
				print("    " + id + "  " + nwiPrizeNameOf(id) + ": "
					+ nwiJoinNames(nwiEwiShownAll(rows, who))
					+ (count(who) == 1 ? "  (`nwi award " + id + "`)"
						: "  (`nwi roll " + id + "`)"), "olive");
			}
		}
		foreach id, won in nwiEwiWon(rows) {
			print("    won: " + nwiPrizeNameOf(id) + " -- "
				+ nwiShown(nwiEwiNameOf(rows, won.player))
				+ (won.how == "roll" ? " (a roll)" : ""), "green");
		}
		if (nwiDryRun()) print("  DRY RUN: nothing is actually said", "olive");
		return;
	}

	nwi_tally got = nwiTally();
	if (got.picked > 0) {
		print("  " + got.picked + " picks: " + count(got.winners) + " unique, "
			+ count(got.contested) + " item(s) contested");
		// THE CONTESTED ONES WITH THEIR PEOPLE, because that is what the
		// host's story is made of -- one paragraph per group who went for the
		// same thing -- and it is the one thing here that is not bookkeeping.
		foreach i, id in got.contested {
			print("    " + id.to_int().to_item() + ": " + got.pickedBy[id], "olive");
		}
	}

	if (nwiDryRun()) print("  DRY RUN: nothing is actually said", "olive");
}

void main(string ... words) {
	string command = count(words) > 0 ? words[0] : "";
	string rest = "";
	// foreach, NOT `for i from 1 to count(words) - 1`, which aborted every
	// command this script has ever had.
	//
	// KoLmafia hands a script its arguments as ONE string unless the call is
	// parenthesised -- CallScriptCommand: "Without parentheses, the parameters
	// are a single string", arguments = new String[] {argumentString}. So
	// count(words) is 1 for `nwi status` and 0 for a bare `nwi`, and the bound
	// was 0.
	//
	// ASH's `for ... to` then COUNTS DOWN when the end is below the start
	// (ForLoop: `up = current <= end`), so the first thing it did was read
	// words[1] of a one-element array: "Array index [1] out of bounds (1)",
	// and the script stopped there. The re-split below exists precisely
	// because the arguments arrive as one word, and it was never reached.
	foreach i, word in words {
		if (i == 0) continue;
		rest = rest + (rest == "" ? "" : " ") + word;
	}
	// A quoted call arrives as one word, so the verb is re-split out of it.
	if (rest == "" && command.contains_text(" ")) {
		int space = command.index_of(" ");
		rest = command.substring(space + 1);
		command = command.substring(0, space);
	}

	switch (command.to_lower_case()) {
	case "":
	case "help":
		print_html(nwiHelp());
		nwiStatus();
		return;
	case "status":
		nwiStatus();
		return;
	// `wanted` and `everyGame`, not `want` and `all`: an ASH switch body is one
	// scope, so every case's locals share it, and a name used twice is an
	// error rather than a shadow.
	case "results":
		string wanted = rest;
		boolean everyGame = false;
		if (wanted == "all") {
			everyGame = true;
			wanted = "";
		} else if (wanted.starts_with("all ")) {
			everyGame = true;
			wanted = wanted.substring(4);
		}
		foreach i, line in nwiResultsReport(wanted, everyGame) print(line);
		return;
	case "open":
		int minutes = rest.is_integer() ? rest.to_int() : nwiSignupMinutes();
		nwiSayMove(nwiOpen(minutes));
		return;
	case "warn":
		int due = nwiWarningDue();
		if (due == 0) {
			print("nwi: no warning is due yet", "olive");
			return;
		}
		nwiSayMove(nwiWarn(due));
		return;
	case "close":
		nwiSayMove(nwiClose());
		return;
	case "roster":
		nwiSayMove(nwiRoster());
		return;
	case "shelf":
		nwiSayMove(nwiShelfRead());
		return;
	// BOTH OF THESE READ THE DISPLAY CASE LIVE and keep no record, so neither
	// needs a game and neither disturbs one that is running. `shelfmail` is for
	// a player who asked before the game; `testpick` is for the host checking
	// the matcher against a real shelf -- it is the pick path with the writing
	// taken out, so what it prints is what the player would be told.
	case "shelfmail":
		if (rest == "") {
			print("nwi: shelfmail to whom?", "red");
			return;
		}
		nwi_shelf_live mailing = nwiShelfLive();
		if (!mailing.ok) {
			print("nwi: " + mailing.why, "red");
			return;
		}
		if (count(mailing.prizes) == 0) {
			print("nwi: the \"" + nwiShelfName() + "\" shelf has nothing on it", "red");
			return;
		}
		nwiMailShelf(rest, mailing.prizes);
		print("nwi: kmailed " + count(mailing.prizes) + " prizes to " + rest, "green");
		return;
	// READS THE CHARACTER SHEET LIVE, keeps no record, needs no game. A host
	// asking what they own is asking KoL, not this script's cache -- so this
	// clears it first and the answer is the page's.
	case "proclaim":
		nwiCliProclaim(rest);
		return;
	case "testpick":
		if (rest == "") {
			print("nwi: testpick what?", "red");
			return;
		}
		nwi_shelf_live trying = nwiShelfLive();
		if (!trying.ok) {
			print("nwi: " + trying.why, "red");
			return;
		}
		if (count(trying.prizes) == 0) {
			// What a real pick gets with no shelf up, which is a hold rather
			// than a refusal -- see nwiBotPick.
			print("nwi: the shelf is empty. A player would be told:", "olive");
			print("  " + nwiSayPickHeld());
			return;
		}
		nwi_match tried = nwiMatch(rest, trying.prizes);
		if (tried.what == $item[none]) {
			print("nwi: no pick (" + count(trying.prizes) + " prizes on the shelf)", "red");
			print("  " + nwiPickRefusal(tried, count(trying.prizes)));
			return;
		}
		print("nwi: " + nwiItemName(tried.what) + " (how: " + tried.how + ")", "green");
		print("  " + nwiFill(nwiSayPickTaken(), "item", nwiItemName(tried.what)));
		return;
	case "picks":
		nwiSayMove(nwiPicksOpen());
		return;
	case "nudge":
		nwiSayMove(nwiNudge());
		return;
	case "kick":
		nwiSayMove(nwiKickIdle());
		return;
	case "remove":
		if (rest == "") {
			print("nwi: remove who?", "red");
			return;
		}
		nwiSayMove(nwiRemovePlayer(rest));
		return;
	case "tally":
		nwiSayMove(nwiTallyUp());
		return;
	case "winners":
		nwiSayMove(nwiWinners());
		return;
	// A SCRIPTED READ STARTED FROM HERE STILL NEEDS A CONSOLE OPEN. These two
	// only mark the run as going; the lines themselves are said by the page,
	// which asks for each one as it comes due (see nwiCompleteStep()). Worth
	// knowing before pressing one from the gCLI with no relay page up: the game
	// will sit there owing the room its lines.
	case "readlosers":
		nwiSayMove(nwiReadLosers());
		return;
	case "readwinners":
		nwiSayMove(nwiReadWinners());
		return;
	// THE SAME MOVES THE CONSOLE'S BUTTONS SEND. `award` and `roll` take an
	// item id rather than a name: both are read off the page's own rows, and
	// a fuzzy match is the wrong thing to put between a host and fifty people
	// waiting on a prize. `nwi status` prints the shelf with its ids.
	case "round":
		nwiSayMove(nwiEwiBeginRound());
		return;
	case "award":
		if (rest == "") {
			print("nwi: award which prize? (an item id)", "red");
			return;
		}
		nwiSayMove(nwiEwiAward(rest));
		return;
	case "roll":
		if (rest == "") {
			print("nwi: roll for which prize? (an item id)", "red");
			return;
		}
		nwiSayMove(nwiEwiRollFor(rest));
		return;
	case "reveal":
		nwiSayMove(nwiEwiReveal());
		return;
	case "final":
		nwiSayMove(nwiEwiFinalRound());
		return;
	case "unwin":
		if (rest == "") {
			print("nwi: take back which prize? (an item id)", "red");
			return;
		}
		nwiSayMove(nwiEwiUnwin(rest));
		return;
	case "send":
		if (rest == "") {
			print("nwi: send who?", "red");
			return;
		}
		nwiSayMove(nwiSendOne(rest));
		return;
	case "finish":
		nwiSayMove(nwiFinish());
		return;
	case "abort":
		nwiAbandon();
		print("nwi: game abandoned", "olive");
		return;
	}
	print("nwi: don't know \"" + command + "\". Try `nwi help`.", "red");
}
