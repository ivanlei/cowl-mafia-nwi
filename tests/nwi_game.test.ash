// tests/nwi_game.test.ash -- a whole game, played against itself.
//
// Run from inside KoLmafia:  call tests/nwi_game.test.ash
//
// It forces dry run on for its duration and puts it back afterwards, so
// nothing is said anywhere. It does write a real game file under data/ and
// does move the nwiPhase preference, which is the point: this is the stage
// machine and the record, exercised the way a game exercises them.
//
// WHAT IT IS FOR, in three parts.
//
// THE STAGE MACHINE. The same private message is somebody joining, a pick, or
// chatter, and which one it is depends entirely on the stage. Get that wrong
// and the failure is not an error: it is a player entered into a game they
// were talking about, or a pick read as a signup and silently dropped. So
// every stage is driven through here in order, with a message arriving in each
// one.
//
// THE RULE. Exactly one person on an item wins it; two or more and nobody
// does. That is the whole game, it is four lines of code, and it is the four
// lines that decide who gets a prize.
//
// AND WHAT A KICK TAKES WITH IT. A kicked player's pick is withdrawn, because
// otherwise somebody who never sent a selection goes on holding an item out of
// a late arrival's reach -- and the late arrival is in the game precisely
// because the first one was kicked.
//
// AND WHAT HAVING NO KEYWORD COSTS. Every PM while signups are open enters
// somebody, so a PM about a mall price enters them too; and every PM from a
// player in the pick window is tried as a pick, so chatter is tried as one.
// Neither is a thing a keyword would fix -- the host reads "we who are about
// to rob the museum salute you!" as a signup and no test would -- so what is
// checked here is the two things that make it safe: nothing a player wrote is
// thrown away, and the host can take a name off for good.

import <nwi_run.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

// A shelf, written straight into the game's record rather than fetched. The
// fetch has its own test against a captured page; what is wanted here is a
// shelf to pick from without a page in the way.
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

// What they PM'd to join, which is the whole of the host's evidence that a
// name belongs in the game.
string said(string player) {
	nwi_player [string] all = nwiPlayers();
	string key = player.to_lower_case();
	if (!(all contains key)) return "(not in)";
	return all[key].said;
}

string picked(string player) {
	nwi_pick [string] picks = nwiPicks();
	string key = player.to_lower_case();
	if (!(picks contains key)) return "(nothing)";
	if (picks[key].item < 1) return "(held)";
	return picks[key].item.to_item().to_string();
}

void main() {
	// IT WILL NOT RUN OVER A LIVE GAME. This opens a game, drives it to the
	// end, and moves nwiPhase as it goes -- and it puts the phase back only if
	// it reaches its own last line. A failing check does not stop it, but an
	// abort does, and on 2026-11-28 a run against a live install left a host's
	// open signups reading `idle` in front of their players.
	//
	// The record was never in danger: a game is one file named for the second
	// it started and this writes its own. It is the two preferences saying
	// WHICH game is live that cannot be shared with a real one -- and the
	// INDEX, which this missed until 2026-12-14, when a run in COwliCK's own
	// root (the only place this suite can run, since it needs the login) put a
	// game played by nwiPlayer* names on their history page and it had to come
	// off by hand. tests/nwi_results.test.ash's header has the reasoning for
	// why putting the index back with buffer_to_file is right where rewriting
	// it otherwise is not; the orphaned record file stays on disk, unreachable,
	// because an id missing from the index is a game no script can open.
	string live = nwiPhase();
	if (live != "idle" && live != "done") {
		print("nwi_game: a game is live (" + live + ") -- not running over it.", "red");
		print("Finish or abandon it first; this test moves nwiPhase.", "red");
		return;
	}

	string wasDry = get_property("nwiDryRun");
	string wasMode = get_property("nwiMode");
	string wasPhase = get_property("nwiPhase");
	string wasGame = get_property("nwiGameId");
	// Read before this opens anything, and written back at the end.
	buffer wasIndex = file_to_buffer("data/nwi_games.txt");

	// AND THE SETTINGS IT LEANS ON ARE PINNED, not inherited. Every one of
	// these is something a host changes from the page, so a test that reads
	// them passes or fails on what the host last did rather than on the code.
	// Measured: a player cap of 2 made "five joined" report 2, and two
	// channels ticked off made "the announcement goes to every channel"
	// report 1. Neither was a fault in anything being tested.
	string wasCap = get_property("nwiPlayerCap");
	string wasTalkie = get_property("nwiSayInTalkie");
	string wasGames = get_property("nwiSayInGames");
	string wasClan = get_property("nwiSayInClan");
	string wasPlayIn = get_property("nwiPlayIn");
	string wasMinutes = get_property("nwiSignupMinutes");
	string wasEvery = get_property("nwiAnnounceEvery");
	// Nicknames outlive a game, so a real one on this character would change
	// what the roster line says and fail checks about it.
	string wasNicks = get_property("nwiNicknames");
	set_property("nwiNicknames", "");
	set_property("nwiPlayerCap", "0");
	set_property("nwiSayInTalkie", "true");
	set_property("nwiSayInGames", "true");
	set_property("nwiSayInClan", "true");
	set_property("nwiPlayIn", "talkie");

	set_property("nwiDryRun", "true");
	// AND WHICH GAME THIS IS, pinned like every other preference above and for
	// their reason: a host's own setting must not decide what a test means.
	// This one is newer than the rest and bit immediately -- a live install
	// with nwiMode = ewi opened this test's game as Everybody Wins It, so
	// every pick below was read as a ranked list and fourteen checks failed
	// with nothing wrong in the code they were about. Measured 2026-12-13.
	set_property("nwiMode", "nwi");
	set_property("nwiPhase", "idle");
	set_property("nwiGameId", "");

	// --- The ladder is worked out, not listed ---------------------------------
	//
	// It used to be the literal string "25,20,15,10,5", which a host had to
	// keep in step with their signup window by hand -- shorten the window and
	// the first rungs are already in the past before anybody reads them.
	//
	// THE FIRST LINE BELOW IS THE WHOLE ARGUMENT: thirty minutes every five
	// gives back exactly the list it replaced, so nothing anyone already knew
	// has changed. The second is why it was worth doing -- three minutes every
	// one makes the ladder something you can watch run in an evening.
	//
	// No game is open yet, so nwiWindowMinutes() falls back to the preference,
	// which is what these set.

	string rungsFor(int window, int every) {
		set_property("nwiSignupMinutes", window.to_string());
		set_property("nwiAnnounceEvery", every.to_string());
		string out = "";
		foreach i, at in nwiLadderRungs() {
			if (out != "") out = out + ",";
			out = out + at;
		}
		return out;
	}

	check("thirty every five is the list it replaced", rungsFor(30, 5), "25,20,15,10,5");
	check("three every one, which is what makes it testable", rungsFor(3, 1), "2,1");
	check("an interval as long as the window has no rungs", rungsFor(5, 5), "");
	check("nor one longer than the window", rungsFor(5, 10), "");
	check("and zero leaves only the final warning", rungsFor(30, 0), "");

	// Back to the shape the rest of this file assumes.
	set_property("nwiSignupMinutes", "30");
	set_property("nwiAnnounceEvery", "5");

	// --- Opening ---------------------------------------------------------------

	nwi_move open = nwiOpen(30);
	check("a game opens", open.ok, true);
	check("and the stage says so", nwiPhase(), "signups");

	// THE INDEX IS THE ONLY WAY BACK TO A PAST GAME. ASH cannot list a
	// directory, so a game whose id was never written there can never be found
	// again however complete its own record is -- which makes this one append
	// the thing every later reading depends on.
	boolean indexed = false;
	foreach i, at in nwiGameIds() if (at == nwiGameId()) indexed = true;
	check("and it is in the index", indexed, true);
	// FOUR LINES: the radio, then three channels.
	//
	// KoL's /talkie is a walkie-talkie with a frequency and `/kenneth <n>` is
	// how it is tuned. A line said while tuned somewhere else goes to whoever
	// is on THAT frequency, which is not the game -- and typing "/talkie 42"
	// instead gets "Unknown command: /talkie /talkie 42", which is what the
	// real chat log shows somebody doing by hand on 2026-11-28.
	//
	// FIRST, and that is the whole point of it: it is the line before the
	// first thing said in the channel.
	check("the radio is tuned", open.said[0].contains_text("/kenneth"), true);
	check("to the frequency the signposts quote",
		open.said[0].contains_text(nwiTalkieFrequency()), true);
	check("the announcement goes to every channel", count(open.said), 4);
	check("the home channel gets the PM-to-join wording",
		open.said[1].contains_text("PM to join"), true);
	check("and the others point at it",
		open.said[2].contains_text("/talkie"), true);

	check("opening twice is refused", nwiOpen(30).ok, false);

	// --- Signing up --------------------------------------------------------------
	//
	// Every one of these is a real line somebody sent the host to join a game.
	// There is no keyword among them, which is the point.

	nwiChat("nwiPlayerBasket", "please sign me up", "");
	nwiChat("nwiPlayerTrowel", "sign me up... but im ambien", "");
	nwiChat("NWIplAyerGrommet", "we who are about to rob the museum salute you!", "");
	nwiChat("nwiPlayerCrate", "sign me up please. and consider removing bat wings", "");
	nwiChat("nwiPlayerLadle", "o/", "");
	check("five joined", nwiPlayerCount(), 5);

	// WHAT THEY WROTE IS KEPT, and it is the only thing that makes the removal
	// below possible: nothing here can tell a signup from a PM about something
	// else, so the host tells them apart by reading them.
	check("the signup message is kept", said("NWIplAyerGrommet"),
		"we who are about to rob the museum salute you!");

	// Twice from the same person is one entry.
	nwiChat("nwiPlayerBasket", "sorry, did that work?", "");
	check("and a second message is not a second entry", nwiPlayerCount(), 5);
	// It is not thrown away either. A player who can pick has whatever they say
	// read as a choice, in this window too, so it is kept against a shelf that
	// is not up yet rather than lost -- see what the shelf makes of it below.
	// Nothing is said back about it: nobody has been asked to choose yet.
	check("their second message is kept as a choice", picked("nwiPlayerBasket"), "(held)");

	// --- A PM THAT WAS NEVER A SIGNUP -------------------------------------------
	//
	// The cost of having no keyword, and the host's undo for it.

	nwiChat("nwiPlayerSatchel", "hey, do you have a spare mosquito?", "");
	check("a PM about anything at all enters them", nwiPlayerCount(), 6);
	check("with their own words to show for it", said("nwiPlayerSatchel"),
		"hey, do you have a spare mosquito?");

	nwi_move off = nwiRemovePlayer("nwiplayersatchel");
	check("the host takes the name off", off.ok, true);
	check("and the count drops", nwiPlayerCount(), 5);
	// NOTHING IS SAID ANYWHERE. A kick is announced; a removal is between the
	// host and one person, and how it is put is theirs.
	// BOTH LISTS. `said` alone could not fail -- nwiRemovePlayer() never calls
	// nwiMoveSaid(), so it is structurally empty -- and `say` is the one that
	// would catch somebody giving a removal a channel line, which is the thing
	// this is really asserting must never happen.
	check("nothing is said to them", count(off.said), 0);
	check("and nothing about them in channel", count(off.say), 0);
	check("and they are named as KoL spells it",
		off.note.contains_text("nwiPlayerSatchel"), true);

	// AND IT STICKS. Every PM is a signup, so a removal that did not survive
	// the next thing they said would last right up until they said anything at
	// all -- and they would be back in the game with nobody told.
	nwiChat("nwiPlayerSatchel", "sorry! sign me up then", "");
	check("and nothing they send puts them back", nwiPlayerCount(), 5);
	check("removing them twice is refused", nwiRemovePlayer("nwiPlayerSatchel").ok, false);
	// A removal is NOT a kick: there was never a player, so there is no spot
	// for anybody to take.
	check("and it opens no spot", nwiOpenSpots(), 0);

	// --- And the host can change their mind ------------------------------------
	//
	// The roster row is a tick now, not a Remove button, and the direction it
	// never had is the one tested here. Removal is still final for the PLAYER
	// -- the check above proves nothing they send puts them back -- and that is
	// the point: it is a decision rather than a filter, and only the person who
	// made it can unmake it.
	//
	// nwiPlayerSatchel is already off, so ticking them on and off again leaves the game
	// exactly as the rest of this file expects to find it.

	check("the tick puts them back", nwiSetInGame("nwiPlayerSatchel", true).ok, true);
	check("and the count returns", nwiPlayerCount(), 6);
	check("ticking an already-in player is refused",
		nwiSetInGame("nwiPlayerSatchel", true).ok, false);

	check("and the tick takes them off again", nwiSetInGame("nwiplayersatchel", false).ok, true);
	check("the count drops", nwiPlayerCount(), 5);
	check("somebody who was never here is refused",
		nwiSetInGame("nwiPlayerPliers", true).ok, false);

	// --- A nickname is what every line will say --------------------------------
	//
	// the host reads nicknames out, never KoL names. The script talks TO the real
	// name -- chat_private() needs it -- and says the nickname.

	nwiSetNickname("nwiPlayerTrowel", "Trowel");
	check("the nickname is kept", nwiNickname("nwiplayertrowel"), "Trowel");
	check("and it is what they are called", nwiShown("nwiPlayerTrowel"), "Trowel");
	check("somebody without one keeps their own name",
		nwiShown("nwiPlayerBasket"), "nwiPlayerBasket");

	nwiSetNickname("nwiPlayerTrowel", "");
	check("an empty one forgets it", nwiShown("nwiPlayerTrowel"), "nwiPlayerTrowel");

	// A CHANNEL MESSAGE IS NOT A SIGNUP. KoLmafia hands a chatbot script
	// /talkie and /clan as well as private messages, and the game is announced
	// in those -- so reading them would enter the host in their own game.
	nwiChat("nwiPlayerTrellis", "whoo nwi!", "/talkie");
	check("talking in the channel does not enter you", nwiPlayerCount(), 5);

	// --- Closing, and reading the roster back ---------------------------------------

	check("signups close", nwiClose().ok, true);
	check("the stage moves on", nwiPhase(), "closed");
	nwi_move roster = nwiRoster();
	check("the roster goes out", roster.ok, true);
	check("with everybody on it", roster.said[0].contains_text("nwiPlayerTrowel"), true);
	check("and not the name that was taken off",
		roster.said[0].contains_text("nwiPlayerSatchel"), false);

	// THE LINE SAYS THE NICKNAME. Everything above proves the store works;
	// this is the only check that proves it reaches chat, which is the whole
	// feature. The roster can be read again from `closed`, so the same move
	// answers twice with different words.
	// "Spile", not "Trowel": a nickname that is a SUBSTRING of the KoL name
	// would pass the first check below whether or not the feature worked,
	// since the line would contain it either way.
	nwiSetNickname("nwiPlayerTrowel", "Spile");
	nwi_move again = nwiRoster();
	check("the roster goes out again", again.ok, true);
	check("saying what the host calls them",
		again.said[0].contains_text("Spile"), true);
	check("and not their KoL name",
		again.said[0].contains_text("nwiPlayerTrowel"), false);
	set_property("nwiNicknames", "");

	// A message now, before the shelf is up. HELD, not refused: people answer
	// "PM me the name of an item" while the host is still stocking the case.
	nwiChat("nwiPlayerLadle", "cocoa of youth", "");
	check("a pick before the shelf is held", picked("nwiPlayerLadle"), "(held)");
	check("and they are still owed a selection",
		count(nwiMissing()), 5);

	// --- The shelf ---------------------------------------------------------------

	// The real move reads the Display Case; here the shelf is planted and the
	// stage moved by hand, since the fetch has its own test.
	check("the stage advances to the shelf", nwiAdvance("shelf"), true);
	plantShelf();
	check("the shelf is there", count(nwiShelf()), 5);

	// --- "!shelf", the list a player can ask for ------------------------------

	check("the shelf reads as a list",
		nwiShelfList().contains_text("earthenware muffin tin"), true);
	// A COUNT ONLY WHERE THERE IS MORE THAN ONE. "(1)" after forty names is
	// forty pieces of noise and the name is the thing being scanned for.
	check("with no (1) after a single prize",
		nwiShelfList().contains_text("(1)"), false);

	nwiWrite("shelf:" + nwiShelfGeneration() + ":" + $item[cocoa of youth].to_int(), "3");
	check("and a count where there is more than one",
		nwiShelfList().contains_text("cocoa of youth (3)"), true);
	nwiWrite("shelf:" + nwiShelfGeneration() + ":" + $item[cocoa of youth].to_int(), "1");
	check("the shelf is still five prizes", count(nwiShelf()), 5);

	// --- Mystery and bonus prizes, and what may not be saved -------------------
	//
	// nwi_extra.ash holds the rule and tests/nwi_extra.test.ash pins it with no
	// game in the way; this is the half that needs one -- that the move
	// ENFORCES the rule, that a refused move leaves the record exactly as it
	// was, and that the row reaches nwiOwed() by way of the record rather than
	// by way of the variable the move happened to be holding.
	int secret = $item[cocoa of youth].to_int();
	int extra = $item[soda water].to_int();

	// A MYSTERY WITH NOTHING TO SEND IS A PRIZE OF NOTHING. Refused rather
	// than warned about, because a warning is a state the record can reach,
	// and then every reader after it has to cope with a mystery that cannot
	// be fulfilled.
	check("a mystery with nothing in it is refused",
		nwiSetExtra(to_string(secret), "mystery").ok, false);
	check("and the prize is still ordinary",
		nwiOwed(nwiRead(), secret).mystery, false);
	check("an empty bonus is refused too",
		nwiSetExtra(to_string(secret), "bonus").ok, false);

	check("a mystery with a replacement is saved",
		nwiSetExtra(to_string(secret), "mystery|" + extra + ",2").ok, true);
	check("and the record says so", nwiOwed(nwiRead(), secret).mystery, true);
	// THE TOKEN IS NOT IN THE LIST: the winner is sent the replacement
	// instead, and the cocoa stays in the Display Case.
	check("the token is not what goes", nwiPartsRow(nwiOwed(nwiRead(), secret).items),
		extra + ",2");

	// CLEARING THE LAST REPLACEMENT IS THE SAME REFUSAL, and the saved row
	// has to still be there afterwards -- this is the case a console that
	// reverted its control but not its state would get wrong.
	check("clearing the last replacement is refused",
		nwiSetExtra(to_string(secret), "mystery").ok, false);
	check("and the saved mystery stands", nwiOwed(nwiRead(), secret).mystery, true);

	// KoL WILL NOT ATTACH IT. The suggestion list does not offer an
	// ungiftable item, so the only way to name one is to type it, and this is
	// where that is answered -- by name, for the reason nwiUnmailable names
	// rather than counts.
	nwi_move cannot = nwiSetExtra(to_string(secret),
		"bonus|" + $item[turtle pheromones].to_int() + ",1");
	check("an extra KoL will not mail is refused", cannot.ok, false);
	check("and it is named", cannot.why.contains_text("turtle pheromones"),
		true);
	check("and the mystery is still what was saved", nwiOwed(nwiRead(), secret).mystery,
		true);

	// A PRIZE THAT IS NOT ON THE SHELF is not a prize. Typing an id by hand
	// is the only way to reach this, and a row nobody can win is a row
	// nobody would ever find again.
	check("an item that is not on the shelf is refused",
		nwiSetExtra(to_string($item[seal-clubbing club].to_int()),
			"bonus|" + extra + ",1").ok, false);

	// BACK TO NORMAL IS A ROW LIKE ANY OTHER. The record is append-only, so
	// this is a later line rather than a deletion -- and it must be allowed
	// to carry no items, which is the one case the refusal above must not
	// catch.
	check("a prize goes back to ordinary", nwiSetExtra(to_string(secret), "normal").ok,
		true);
	check("and is ordinary again", nwiOwed(nwiRead(), secret).mystery, false);
	check("and is itself once more", nwiPartsRow(nwiOwed(nwiRead(), secret).items),
		secret + ",1");

	nwi_rematch caught = nwiRematch();
	check("the held pick is read now", caught.matched, 1);
	check("and lands where it should", picked("nwiPlayerLadle"), "cocoa of youth");
	// nwiPlayerBasket's "sorry, did that work?" was kept too, and the shelf cannot make
	// anything of it. It stays -- the host can read it, and those words appear
	// nowhere else -- but it is still not a pick, and she is told nothing,
	// because she was never told anything about it in the first place.
	check("what the shelf cannot read stays unread", caught.stillHeld, 1);
	check("and is still not a pick", picked("nwiPlayerBasket"), "(held)");
	check("so they are still owed a selection", count(nwiMissing()), 4);

	// --- Picking -------------------------------------------------------------------

	// --- A prize nobody could be sent stops the picks -------------------------
	//
	// turtle pheromones is displayable and neither tradeable nor giftable, so
	// KoL will not attach it to a kmail: it sends the message empty and
	// KoLmafia reports success. A player choosing it would win nothing and be
	// told they had won.
	//
	// This was briefly solved by dropping such items from the shelf, which was
	// worse -- a host really had one out as a prize, and the player asking for
	// it got "I couldn't find that on the shelf" six times while the matcher
	// was right every time. The shelf tells the truth; the picks refuse.

	int cleanGen = nwiShelfGeneration();
	nwiWrite("shelf:" + cleanGen + ":" + $item[turtle pheromones].to_int(), "1");
	check("the shelf admits it is there", count(nwiShelf()), 6);
	check("and it is named as unsendable",
		nwiUnmailable()[0], "turtle pheromones");

	nwi_move stopped = nwiPicksOpen();
	check("the picks will not open", stopped.ok, false);
	check("saying which prize", stopped.why.contains_text("turtle pheromones"), true);
	check("and the stage has not moved", nwiPhase(), "shelf");

	// A fresh generation without it, which is what taking it out of the
	// Display Case and pressing Refresh does.
	plantShelf();
	check("a refreshed shelf is clean", count(nwiUnmailable()), 0);

	check("picks open", nwiPicksOpen().ok, true);

	// A COMMAND IS NOT A PICK. Every PM in this stage is tried as an item
	// name, so without routing it first "!shelf" would be refused as a pick
	// and the player told it was not on the shelf -- which is the opposite of
	// what they asked.
	string beforeCommand = picked("nwiPlayerTrowel");
	nwiChat("nwiPlayerTrowel", "!shelf", "");
	check("asking for the shelf does not change a pick",
		picked("nwiPlayerTrowel"), beforeCommand);
	check("and does not take them out of the game", nwiIsPlayer("nwiPlayerTrowel"), true);
	check("and the stage says so", nwiPhase(), "picks");

	nwiChat("nwiPlayerBasket", "earthenwaer muffin tin", "");          // a typo
	nwiChat("nwiPlayerTrowel", "hodgmans blanket", "");             // punctuation
	nwiChat("NWIplAyerGrommet", "peace turkey outline", "");
	// NWIPLAYERCRATE COLLIDES WITH NWIPLAYERBASKET, which is the game.
	nwiChat("nwiPlayerCrate", "earthenware muffin tin", "");
	check("a typo lands", picked("nwiPlayerBasket"), "earthenware muffin tin");
	check("so does a missing apostrophe", picked("nwiPlayerTrowel"), "Hodgman's blanket");
	check("everybody has picked", count(nwiMissing()), 0);

	// A MESSAGE THE MATCHER CANNOT READ DOES NOT REPLACE ONE IT COULD. Chatter
	// arrives in the same window as picks and from the same people -- this is
	// a real line, from somebody who had already chosen -- and recording it
	// over their choice would take a prize off them for talking.
	nwiChat("nwiPlayerLadle", "oh my plox. you said turkey! rule breaker!", "");
	check("chatter does not change a pick", picked("nwiPlayerLadle"), "cocoa of youth");

	// A second pick replaces the first, which is what an append-only record
	// keyed by player gets for free.
	nwiChat("nwiPlayerLadle", "Tales from the Fireside", "");
	check("a change of mind replaces", picked("nwiPlayerLadle"), "Tales from the Fireside");

	// But from somebody with nothing to lose it IS kept, because those words
	// are the only thing the host can act on and they read them better than
	// the matcher does. Taken off again straight after, so the counts the rest
	// of this test makes are the game's own.
	nwiJoin("nwiPlayerGravel", "in please");
	nwiChat("nwiPlayerGravel", "do you have a wand of nagamar", "");
	check("an unreadable pick is kept as their words", picked("nwiPlayerGravel"), "(held)");
	check("and counts as no pick at all", nwiTally().picked, 5);
	nwiRemove("nwiPlayerGravel");
	check("the roster is back to the game's own", nwiPlayerCount(), 5);

	// --- The rule --------------------------------------------------------------------

	nwi_tally got = nwiTally();
	check("five picks counted", got.picked, 5);
	check("three win", count(got.winners), 3);
	check("one item nobody gets", count(got.contested), 1);
	check("and it is the one two people asked for",
		got.contested[0].to_int().to_item().to_string(), "earthenware muffin tin");
	check("with both their names on it",
		got.pickedBy[got.contested[0]].contains_text("nwiPlayerBasket")
			&& got.pickedBy[got.contested[0]].contains_text("nwiPlayerCrate"), true);
	check("the colliders win nothing", got.won contains "nwiplayerbasket", false);
	check("a winner is recorded against their prize",
		got.won["nwiplayertrowel"].to_item().to_string(), "Hodgman's blanket");

	// --- A kick, and the spot it leaves ------------------------------------------------

	// Somebody new, who has not picked, so there is a straggler to chase.
	nwiAdvance("idle");
	set_property("nwiPhase", "picks");
	nwiJoin("nwiPlayerMantle", "sign me up");
	check("six players now", nwiPlayerCount(), 6);
	check("one of them owes a pick", count(nwiMissing()), 1);

	// --- NOBODY IS A STRAGGLER STRAIGHT AWAY -------------------------------------------
	//
	// nwiIdle() is nwiMissing() plus a clock, and the clock is why a nudge in
	// the first minute of the phase does not name the whole roster back to
	// itself. Checked BEFORE the kick below, because a kick built on the
	// wrong one of those two lists ends the game.

	string wasWait = get_property("nwiNudgeAfterMinutes");
	set_property("nwiNudgeAfterMinutes", "10");
	check("they owe a pick but have not been quiet long", count(nwiIdle()), 0);
	nwi_move early = nwiNudge();
	check("so the nudge holds off", early.ok, false);
	check("and says which it is", early.why.contains_text("still to pick"), true);
	check("the kick holds off too", nwiKickIdle().ok, false);
	check("and nobody was kicked", nwiPlayerCount(), 6);

	// 0 is the other end of the same setting: chase them at once.
	set_property("nwiNudgeAfterMinutes", "0");
	check("with no wait they are idle at once", count(nwiIdle()), 1);
	check("the nudge names them", nwiNudge().said[0].contains_text("nwiPlayerMantle"), true);

	// Somebody not signed up, while no spots are open: nothing happens.
	nwiChat("nwiPlayerHinge", "can I get in?", "");
	check("a stranger with no spot open stays out", nwiPlayerCount(), 6);

	nwi_move kick = nwiKickIdle();
	check("the kick goes through", kick.ok, true);
	check("and names them", kick.said[0].contains_text("nwiPlayerMantle"), true);
	// ONE NAME READS AS ONE NAME. The host writes both forms -- "<name> is
	// kicked for innactivity. First PM gets the open spot." against "<name>
	// and <name> are kicked" -- so there are two templates and this is the one
	// that must have been chosen.
	check("in the singular", kick.said[0].contains_text("nwiPlayerMantle is kicked"), true);
	check("five left", nwiPlayerCount(), 5);
	check("with a spot open", nwiOpenSpots(), 1);

	// AND THE ONE PERSON THE SPOT IS NOT FOR IS THE ONE WHO LOST IT. The line
	// that just went out says "First PM NOT SIGNED UP gets the open spot", so
	// a kicked player PMing "sorry!" must not take their own place back.
	//
	// It used to, and it quietly broke the count for the rest of the night:
	// the rejoin moved nwiOpenSpots() twice -- the kicked tally fell as their
	// state changed, and the late-join path then added one to spots:filled --
	// and `filled` never comes back down, so every later kick announced a spot
	// that no PM could take, with nothing said.
	nwiChat("nwiPlayerMantle", "sorry! i'm here", "");
	check("the kicked player cannot let themselves back in", nwiPlayerCount(), 5);
	check("and the spot is still there for somebody else", nwiOpenSpots(), 1);

	// NOW the stranger gets in -- "First PMs not signed up get the open spots."
	//
	// Taken through nwiBotLateJoin() directly rather than nwiChat(), because
	// what it says is the half that was missing and nwiChat() throws the answer
	// away. The path is the same one nwiChat() takes at this stage.
	nwi_late late = nwiBotLateJoin("nwiPlayerHinge", "me please!");
	check("and now the stranger is in", nwiPlayerCount(), 6);
	check("the spot is used up", nwiOpenSpots(), 0);
	check("the late join reports itself", late.joined, true);

	// THE ROOM IS TOLD WHO TOOK THE SPOT. The kick announces that a spot is
	// going; until this was added nothing announced who got it, so a game
	// watched from the channel gained players it had never heard of.
	check("the channel is told, in one line", count(late.toldRoom.text), 1);
	check("naming who took it",
		late.toldRoom.text[0].contains_text("nwiPlayerHinge is in"), true);
	// AND ASKED FOR THE PICK, which is the whole reason the line is not just
	// "is in": a late joiner missed the picks announcement and the tally is
	// waiting on them.
	check("and asking for the pick",
		late.toldRoom.text[0].contains_text("PM your pick"), true);
	// IN THE CHANNEL THE GAME IS IN, not wherever else it is signposted.
	check("in the home channel",
		late.toldRoom.text[0].contains_text("/" + nwiHomeChannel()), true);

	// AND THE PLAYER IS TOLD WHERE TO LOOK. "Confirmed" on its own leaves
	// somebody with a spot and no idea the shelf exists, since the message
	// that explains it went out before they were on the roster.
	check("the player is messaged", count(late.toldPlayer.text), 1);
	check("with the shelf's name in it",
		late.toldPlayer.text[0].contains_text(nwiShelfName()), true);
	check("and told to be quick",
		late.toldPlayer.text[0].contains_text("right away"), true);
	check("and it is not the bare confirmation",
		late.toldPlayer.text[0] == nwiSayConfirmed(), false);
	// --- AND IT ACTUALLY REACHES THE CHANNEL ---------------------------------
	//
	// EVERY CHECK ABOVE ASKS WHETHER THE LINE WAS BUILT, and all of them
	// passed for as long as the announcement was never once said. A channel
	// line can only be posted by the console; a move the host pressed hands
	// its lines back in the answer, and the chatbot has no answer to hand
	// anything back in, so nwiChat() dropped this one on the floor. It is
	// parked in the record now and the console says it on its next poll --
	// see nwiParked() in nwi_game.ash.
	//
	// A DRY RUN PARKS NOTHING, which is this suite's own state and the first
	// thing to pin: parking a dry run's lines would mean a dry run really
	// saying things a few seconds later, out of the console.
	check("a dry run parks nothing", count(nwiParked()), 0);

	// The live path is exercised directly rather than by turning the dry run
	// off. nwiBotLateJoin() also sends a private message, and this suite must
	// not send one -- the same reason plantShelf() writes a shelf instead of
	// fetching one.
	nwi_said pretend;
	pretend.text[0] = "/" + nwiHomeChannel() + " nwiPlayerHinge is in. PM your pick now please!";
	pretend.toPage = true;
	nwiParkSaid(pretend);
	string [int] parked = nwiParked();
	check("a channel line with no page to say it is parked", count(parked), 1);
	int parkedId = -1;
	foreach n, graf in parked parkedId = n;
	check("and it is the line that was built",
		parked[parkedId].contains_text("nwiPlayerHinge is in"), true);

	// CLEARED BY WHAT THE CONSOLE SAYS IT TOOK, and not by more than that: a
	// line queued behind the one it got to is still owed.
	nwiUnparkUpto(parkedId - 1);
	check("a report short of it leaves it parked", count(nwiParked()), 1);
	nwiUnparkUpto(parkedId);
	check("the report that took it clears it", count(nwiParked()), 0);

	// IDS NEVER COME ROUND AGAIN. "Everything up to N" only means anything
	// while they rise, and a cleared row is still a row in an append-only
	// record -- so the count has to come from the rows, not from what is live.
	nwiParkSaid(pretend);
	string [int] reparked = nwiParked();
	int secondId = -1;
	foreach n, graf in reparked secondId = n;
	check("the next parked line gets an id of its own", secondId > parkedId, true);
	nwiUnparkUpto(secondId);
	check("and nothing is left parked", count(nwiParked()), 0);

	// AND THE DRY-RUN RULE FROM THE OTHER SIDE: toPage is what decides, not
	// whether there is text, because a dry run fills the text and prints it.
	nwi_said quiet;
	quiet.text[0] = "/" + nwiHomeChannel() + " this must never be said";
	quiet.toPage = false;
	nwiParkSaid(quiet);
	check("a line a dry run already printed is not parked", count(nwiParked()), 0);

	nwiChat("nwiPlayerTrellis", "me too?", "");
	check("the next one is too late", nwiPlayerCount(), 6);

	// --- A kicked player takes their pick with them --------------------------------------

	nwiJoin("nwiPlayerBurlap", "me as well");
	nwiChat("nwiPlayerBurlap", "cocoa of youth", "");
	check("they picked", picked("nwiPlayerBurlap"), "cocoa of youth");
	nwiKick("nwiPlayerBurlap");
	check("and a kick withdraws it", picked("nwiPlayerBurlap"), "(nothing)");

	// And the list-making the kick line is built from, since a sentence names
	// people differently from the way a list does.
	string [int] three;
	three[0] = "nwiPlayerDustpan"; three[1] = "nwiPlayerThimble"; three[2] = "nwiPlayerSpatula";
	check("three names read as a sentence", nwiJoinAnd(three), "nwiPlayerDustpan, nwiPlayerThimble and nwiPlayerSpatula");
	string [int] alone;
	alone[0] = "nwiPlayerGravel";
	check("and one name is just the name", nwiJoinAnd(alone), "nwiPlayerGravel");
	check("small counts are words", nwiCountWord(3), "three");
	check("and large ones are not", nwiCountWord(14), "14");
	// nwiPlayerLadle had cocoa of youth earlier and changed their mind, so nobody
	// is on it now; the tally should not be holding it against the kicked one.
	nwi_tally after = nwiTally();
	check("the item is free again",
		after.pickedBy contains $item[cocoa of youth].to_int().to_string(), false);

	// --- Closing up ---------------------------------------------------------------------

	// SAID, not just done. The picks closing used to be the one move in the
	// game that changed the stage without telling the room, so the players
	// sat watching nothing between their last pick and the winner list.
	nwi_move closedPicks = nwiTallyUp();
	check("picks close", closedPicks.ok, true);
	check("and the room is told they have",
		closedPicks.said[0].contains_text("Picks are now CLOSED"), true);
	check("the stage is the tally", nwiPhase(), "tally");

	// A STACK ON THE SHELF, so that the send below has a quantity to get wrong.
	// plantShelf() puts up one of everything, which is the shape that let the
	// hard-coded `send 1` pass every test there was while shorting a real
	// winner thirty whet stones. Set after the picks, so nothing about the
	// matching or the tally changes -- the only thing downstream of it is how
	// many the prize is for.
	nwiWrite("shelf:" + nwiShelfGeneration() + ":"
		+ $item[Hodgman's blanket].to_int(), "7");

	nwi_move winners = nwiWinners();
	check("the winner list goes out", winners.ok, true);
	check("naming a winner and their prize",
		winners.said[0].contains_text("nwiPlayerTrowel (Hodgman's blanket)"), true);
	// AND IT IS THE END OF THE EVENING, which it did not use to be: this move
	// read the winners out, sent the prizes and left the game standing in
	// `prizes` for a Finish nobody had a reason to press. COwliCK, 2026-12-18,
	// put the thank-you and the close at the end of each winners run.
	//
	// IT PASSES THROUGH `prizes` ON THE WAY, which is not visible here and
	// matters: the sends happen in that stage (nwiSendOne refuses outside it),
	// so a close that skipped it would send nothing. What is checked is where
	// it comes to rest.
	check("and reading it out closes the game", nwiPhase(), "done");
	check("thanking the room on the way", nwiThanked(nwiRead()), true);

	// AND THE LINE OUTLIVES THE SENDS. The check above reads `said`, which is
	// where a DRY RUN's line goes and where this suite's does. Live, the line
	// is PARKED instead: the sends further down nwiWinners() can end the
	// script where they stand -- cli_execute("send ...") can leave KoLmafia's
	// error state set and BasicScope.execute() then exits -- so the response
	// is never written and an announcement that lived only in that response is
	// gone, from a move that did send the prizes. See nwiMoveParked().
	//
	// Exercised directly, since this suite is in a dry run on purpose and the
	// live branch is the one worth pinning.
	nwi_move liveMove;
	nwi_said liveLine;
	liveLine.text[0] = "/" + nwiHomeChannel() + " and the winners are: somebody";
	liveLine.toPage = true;
	nwiMoveParked(liveMove, liveLine);
	check("a live winners line is parked", count(nwiParked()), 1);
	// AND NOT HANDED BACK AS WELL, or one answer carries it twice -- once in
	// `did` and once in `parked` -- and the room hears it twice.
	check("and not handed back in the move as well", count(liveMove.say), 0);
	int wonParked = -1;
	foreach n, graf in nwiParked() wonParked = n;
	nwiUnparkUpto(wonParked);
	check("and clears like any other", count(nwiParked()), 0);

	// The other branch: a dry run, or a refusal with nothing said, is reported
	// in the move and parks nothing.
	nwi_move dryMove;
	nwi_said dryLine;
	dryLine.text[0] = "/" + nwiHomeChannel() + " this was only ever printed";
	dryLine.toPage = false;
	nwiMoveParked(dryMove, dryLine);
	check("a dry run's line is reported, not parked", count(dryMove.said), 1);
	check("and parks nothing at all", count(nwiParked()), 0);

	// AND THE PRIZES WENT WITH IT. This is the check that would have caught
	// 2026-11-28, where three winners were read out and nothing was sent: the
	// announcement and the sending were two presses and only one of them
	// looked necessary.
	//
	// "dry", not "ok": the dry run records what it would have sent and sends
	// nothing, which is the whole reason this test can exercise the path at
	// all.
	check("every prize is recorded as sent",
		nwiPrizeState("nwiPlayerTrowel").starts_with("dry"), true);
	check("and it is the prize they won",
		nwiPrizeState("nwiPlayerTrowel").contains_text($item[Hodgman's blanket].to_int().to_string()),
		true);

	// AND HOW MANY OF IT, which is the half the record could not say until
	// 2026-11-29. Seven on the shelf, seven in the row: this is the only check
	// anywhere that follows a quantity from the shelf, through the decision,
	// into what the record claims went -- which is the exact path a stack of
	// thirty went short along, with every test passing.
	check("and how many of it were on the shelf",
		nwiSentCount("nwiPlayerTrowel"), 7);
	check("the note says how many went", winners.note.contains_text("3 sent"), true);

	// PRESSING IT AGAIN IS NOW REFUSED, because there is no longer a game to
	// press it in: everybody was paid, so the run closed. The resume this move
	// used to offer is still there and is reached the other way round -- a
	// failed send leaves the game in `prizes` (see the `stuck` guard in
	// nwiWinners()), and that is the only state in which pressing again has
	// anything to do. Pinned as a refusal rather than left out, since "allowed"
	// and "refused" differ here only by whether a prize is owed.
	nwi_move twice = nwiWinners();
	check("reading them out again is refused once the game is closed",
		twice.ok, false);
	check("and says why", twice.why,
		"the winners are read out after the picks close");
	check("and nothing moved", nwiPhase(), "done");

	// A pick arriving now is a player talking, not a pick.
	string was = picked("nwiPlayerTrowel");
	nwiChat("nwiPlayerTrowel", "cocoa of youth", "");
	check("a message after the picks close changes nothing",
		picked("nwiPlayerTrowel"), was);

	// AND FINISH HAS NOTHING LEFT TO DO. It is the quiet close, for a host who
	// read everything out themselves; a game the winners run has already closed
	// is refused by it, which is the same answer as pressing it twice.
	check("finishing an already-closed game is refused", nwiFinish().ok, false);
	check("and nothing is live", nwiPhase(), "done");

	// --- Stages cannot be skipped or wound back -------------------------------------------

	check("a finished game will not re-open picks", nwiAdvance("picks"), false);
	check("nor go back a step", nwiAdvance("tally"), false);
	check("but it can be abandoned", nwiAdvance("idle"), true);

	set_property("nwiNudgeAfterMinutes", wasWait);
	set_property("nwiPlayerCap", wasCap);
	set_property("nwiSayInTalkie", wasTalkie);
	set_property("nwiSayInGames", wasGames);
	set_property("nwiSayInClan", wasClan);
	set_property("nwiPlayIn", wasPlayIn);
	set_property("nwiSignupMinutes", wasMinutes);
	set_property("nwiAnnounceEvery", wasEvery);
	set_property("nwiNicknames", wasNicks);
	set_property("nwiDryRun", wasDry);
	set_property("nwiMode", wasMode);
	set_property("nwiPhase", wasPhase);
	set_property("nwiGameId", wasGame);
	buffer_to_file(wasIndex, "data/nwi_games.txt");

	if (failures == 0) print("nwi_game: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
