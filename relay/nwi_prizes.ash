// nwi_prizes.ash -- getting a won item out of the Display Case and to its winner.
//
// NEVER WITHOUT SOMEBODY PRESSING SOMETHING. This is the only part of the
// script that moves the host's property, and nothing in here goes off on a
// clock or on a message from a player.
//
// It used to say one winner at a time as well, and refuse any loop: "a loop
// that sends the wrong list is not a thing an apology fixes". That was right
// about the danger and wrong about where it was. Reading the winners out now
// sends the prizes with it (nwiWinners in nwi_run.ash), and the list it loops
// over is the tally that was read aloud a line earlier -- so a prize going to
// the wrong person would mean the host had announced the wrong person too.
//
// What the old rule cost was the thing it was meant to prevent: on
// 2026-11-28 three winners were read out and not one prize was sent, because
// the four presses that end a game included three that looked optional. The
// record says tally -> prizes -> done with no `sent:` row in it.
//
// This function is still the whole of sending, still one winner per call, and
// still refuses to send twice. The console keeps a button per winner for
// whatever is left over.
//
// THROUGH KOLMAFIA'S OWN `send`, not a hand-built sendmessage.php. That
// command resolves the recipient's player id, splits a send that is over KoL's
// eleven-attachment limit, and -- the part worth having -- sends a GIFT rather
// than a kmail when the recipient cannot receive one, which is exactly the
// case NWI runs into: the wiki's own note on the game is "HC/RONIN FRIENDLY?
// Yes but any prize will be Kmailed". Rebuilding that would be rebuilding it
// worse.
//
// THE ITEM IS NAMED BY ID, as `[9596]`. KoLmafia's send takes a comma-separated
// item list, and item names contain commas.
//
// AND IT IS WRITTEN DOWN BEFORE IT IS SENT, as "sending" and not as "ok". A
// send that happened with no record of it reads as still to do and the winner
// gets two; a record claiming success for a send that failed is worse, because
// the script may not survive the failure to correct it. See nwiSendPrize().

// AND THE ROW SAYS HOW MANY, as "ok|11107|30". The state word already says
// whether the send happened; the count says how big it was, in every state, so
// the three readings are "30 went", "30 was being attempted" and "a send of 30
// did not happen" rather than three rows that all look alike.
//
// WHY IT IS THERE AT ALL: the prize that went short on 2026-11-29 -- one of a
// stack of thirty -- left a record reading `ok|11107` exactly as a correct send
// does. The quantity was the thing that was wrong and the one thing the record
// could not show, so the bug was only visible in KoLmafia's session log, and a
// regression would be invisible again. The shelf row already records how many
// were offered (`shelf:1:11107  30`), so with this the record holds both halves
// and a short prize is a comparison rather than an archaeology dig.
//
// A ROW WITHOUT IT IS A ROW FROM BEFORE, not a prize of nought: every game
// played up to 2026-11-29 wrote two fields. nwiSentCountOf() answers 0 for
// those, meaning "the record does not say", which is why it is not 1 -- a
// guess of 1 would have invented exactly the wrong number for the stacks of
// thirty that prompted all this.

import <nwi_game.ash>
import <nwi_shelf.ash>
import <nwi_chat.ash>

record nwi_sent {
	boolean ok;
	string why;
	item what;
};

// ONE PLACE THE ROW IS SPELLED, since it is written from five of them and read
// from three, and the reader cannot be checked against a writer that is five
// different string concatenations.
//
// The count goes last so that everything which has ever read one of these rows
// -- `starts_with("ok")`, `indexOf('dry') === 0`, a search for the item id --
// goes on working against a row that has one and a row that does not.
// AND THE REASON, as a fourth field. A send that fails has always had one --
// it went into the move's answer, which the Results box shows and the next
// poll replaces. The row is what survives, and a row that said only "failed"
// sent the host back to the gCLI to guess.
//
// FOURTH, for the reason the count went third: every reader that has ever
// looked at one of these splits and indexes, so "ok" still starts the string,
// the count is still parts[2], and a row written before today simply has no
// parts[3].
//
// "|" IS THE FIELD SEPARATOR and a reason is a sentence somebody reads, so the
// one character it may not contain is taken out rather than escaped. nwiWrite()
// deals with the tab and the newline; neither of them can reach here anyway.
string nwiSentRow(string state, int id, int many, string why) {
	string clean = why.replace_string("|", "/");
	// NOTHING TO SAY, NOTHING WRITTEN. A send that went fine writes the row it
	// always wrote, byte for byte -- a trailing separator on every row in the
	// file would be one more thing to explain to anybody reading a record, and
	// the field exists for the exception.
	if (clean == "") return state + "|" + id + "|" + many;
	return state + "|" + id + "|" + many + "|" + clean;
}

// THE ITEM FORM, for the paths that have one. It cannot be the only form: the
// failure this was written for is an item KoLmafia does not know, where
// to_item() is $item[none] and to_int() is -1 -- so the row would record a
// prize of nothing and the console could not even name what was owed.
string nwiSentRow(string state, item what, int many) {
	return nwiSentRow(state, what.to_int(), many, "");
}

// HOW MANY THE SEND WAS FOR, or 0 when the row does not say.
//
// 0 MEANS UNRECORDED, NOT NONE. Rows written before 2026-11-29 have two fields,
// and a caller that cannot tell the difference will report a stack of thirty as
// a prize of nothing. Anything showing this to a host has to say "not recorded"
// for 0 rather than print it as a number -- see nwiSentCount().
int nwiSentCountOf(string value) {
	string [int] parts = value.split_string("\\|");
	if (count(parts) < 3) return 0;
	return parts[2].to_int();
}

// WHY IT DID NOT GO, off the row, or "" when the row does not say -- which is
// every row written before today and every row that went fine.
string nwiSentWhyOf(string value) {
	string [int] parts = value.split_string("\\|");
	if (count(parts) < 4) return "";
	// A reason can hold anything but the separator, and split_string gives
	// back every piece -- so a reason that somehow held one is rejoined rather
	// than truncated at the first.
	string out = parts[3];
	for i from 4 upto count(parts) - 1 out = out + "/" + parts[i];
	return out;
}

// The item id the row was written for, which is NOT always an item this
// KoLmafia can resolve -- see nwiSentRow(). 0 when the row does not say.
int nwiSentIdOf(string value) {
	string [int] parts = value.split_string("\\|");
	if (count(parts) < 2) return 0;
	return parts[1].is_integer() ? parts[1].to_int() : 0;
}

// What the record says about one winner, so the console knows which buttons
// are still to press.
// TAKING A GAME'S ROWS, so a game that is not the current one can be asked --
// which is what the history view does for every game on record. The same split
// nwiPlayers/nwiPicks/nwiTally keep, and for the same reason: everything that
// reads a record has to be able to read an old one.
string nwiPrizeStateIn(string [string] rows, string player) {
	string want = "sent:" + player.to_lower_case();
	foreach key, value in rows {
		if (key == want) return value;
	}
	return "";
}

// BELOW the version it calls: ASH resolves against what it has already read.
string nwiPrizeState(string player) {
	return nwiPrizeStateIn(nwiRead(), player);
}

boolean nwiPrizeSent(string player) {
	return nwiPrizeState(player).starts_with("ok");
}

// How many reached one winner, as this game's record has it. 0 for a winner
// with no row, a send that failed, and a game played before the count was
// written down -- all three being "the record does not say they got any", which
// is the same thing to a host and a different thing from zero.
int nwiSentCount(string player) {
	return nwiSentCountOf(nwiPrizeState(player));
}

// The note that goes with it. Its own setting, since it is the last thing the
// winner hears from the host.
// A SEMICOLON WOULD CUT IT IN HALF AND RUN THE REST. This goes into
// cli_execute(), and KoLmafiaCLI.executeLine splits a line on ";" -- so
// "Enjoy; see you next week" would mail "Enjoy" and then ask KoLmafia to
// execute `see you next week`. "||" is the send command's own separator
// between the recipient and the message, so a second one would truncate it
// too. Both are dropped rather than refused: a host editing the thing their
// winners read should not have it silently stop working.
string nwiNoteSafe(string said) {
	// One at a time, assigned to a string each step. replace_string() hands
	// back a BUFFER when its result is chained, and this repository has been
	// bitten three times by what that does to the next call -- see the
	// ash-kolmafia gotchas. A return value is not a conversion, but the habit
	// is cheaper than finding out.
	string noSemi = said.replace_string(";", ",");
	string clean = noSemi.replace_string("||", " ");
	return clean;
}

string nwiPrizeNote() {
	return nwiNoteSafe(nwiPref("nwiPrizeNote",
		"Nobody else wanted it! Thanks for playing."));
}

// THE ONLY PLACE A MYSTERY IS EVER REVEALED.
//
// Nothing said in a channel names what is inside one -- not the !shelf kmail,
// not the winners line, not the line that goes out with the prize. COwliCK's
// own wording for it, 2026-12-09: "the message in the package is like
// 'surprise! there was a <blah> inside your <white elephant|box|...>'".
//
// <items> is what actually went; <prize> is the token they picked off the
// shelf, which is the only name they have ever heard for it.
string nwiPrizeNoteMystery() {
	return nwiNoteSafe(nwiPref("nwiPrizeNoteMystery",
		"Surprise! There was <items> inside your <prize>."));
}

// HOW MANY OF IT WERE OFFERED, out of the shelf this game recorded.
//
// A PRIZE IS A STACK, NOT A THING. The Display Case shelf says "3 soda water"
// and that is what the host put up, so the winner is owed three. The send used
// to be written `send 1 [<id>]` with the quantity hard-coded, so a stack of
// three sent one and left two sitting in the Display Case -- reported after a
// real game on 2026-11-29. The count was parsed, recorded, shown in the shelf
// list and handed to the page all along; it simply never reached the send.
//
// THE GAME'S RECORD AND NOT A FRESH READ, because that is what the players
// were offered. Re-reading the Display Case now would answer about whatever is
// in it after the game, which is a different question and the wrong one.
//
// Falls back to one rather than nothing for an item the shelf has no row for:
// a prize that somehow is not on the recorded shelf is still a prize somebody
// won, and sending one of it beats refusing on a technicality.
// SPLIT THE WAY nwiShelfListOf/nwiShelfList IS, and for the same reason: the
// decision is testable on a shelf built in a test, where the one that reads the
// game needs a game, a phase preference and a logged-in session to write one.
// The bug this fixes shipped because nothing covered the quantity at all.
int nwiPrizeCountOf(nwi_prize [item] shelf, item what) {
	if (!(shelf contains what)) return 1;
	int many = shelf[what].count;
	return many < 1 ? 1 : many;
}

int nwiPrizeCount(item what) {
	return nwiPrizeCountOf(nwiShelf(), what);
}

// WHAT A WINNER IS OWED, off the game's record.
//
// nwiOwedOf() lives in nwi_extra.ash, which imports nothing but the record so
// that the decision can be checked headless. This is the half that needs a
// shelf: the shelf is where the prize's count comes from.
nwi_owed nwiOwed(string [string] rows, int prizeId) {
	item token = prizeId.to_item();
	int many = token == $item[none]
		? 1
		: nwiPrizeCountOf(nwiShelf(rows), token);
	return nwiOwedOf(nwiExtras(rows), prizeId, many);
}

// --- What actually went -------------------------------------------------------

// `sent:` RECORDS THE PRIZE, `gave:` RECORDS THE ATTACHMENTS, and for an
// ordinary prize they say the same thing twice.
//
// They stop agreeing exactly where this feature lives. A mystery's `sent:` row
// names the TOKEN -- the white elephant off the tally, which is what the
// winner picked and what pairs with the `shelf:` row that says how many were
// offered -- and the token is the one item that did NOT go. A bonus's row
// names the prize and not the three things that went with it.
//
// So `gave:` is the second half: what was put in the kmail, in the order it
// was attached. Every reader that has ever looked at a `sent:` row is
// untouched, which is the point -- that row's shape is pinned by
// tests/nwi_prizes.test.ash and it stays byte for byte what it was.
void nwiGave(string player, nwi_part [int] parts) {
	nwiWrite("gave:" + player.to_lower_case(), nwiPartsRow(parts));
}

nwi_part [int] nwiGaveIn(string [string] rows, string player) {
	nwi_part [int] out;
	string key = "gave:" + player.to_lower_case();
	if (!(rows contains key)) return out;
	return nwiPartsOf(rows[key]);
}

// NOT nwiGave(), which is the writer. ASH overloads on parameters and these
// two differ, but a void writer and a reader sharing a name is a thing to read
// twice, and this file has already paid for one of those.
nwi_part [int] nwiGaveTo(string player) {
	return nwiGaveIn(nwiRead(), player);
}

// EVERY REFUSAL IS WRITTEN DOWN, which is the whole of what went wrong on
// 2026-12-06.
//
// Three of this function's exits returned without writing a row at all, so
// the console had nothing to draw: the winner's row showed no state and an
// unspent Send button, pressing it did exactly the same thing again, and the
// only account of the failure was one line in the Results box that the next
// three-second poll replaced. The host pressed it several times and was told
// nothing. A prize nobody could send looked identical to a prize nobody had
// got round to sending.
//
// The ROW is what survives a repaint, a move, and the console being closed,
// so the row is where the reason belongs. "failed" is not "ok", so
// nwiPrizeSent() still answers no, the button stays, and a retry still works.
void nwiSendRefused(nwi_sent out, string player, int id, int want, string why) {
	nwiWrite("sent:" + player.to_lower_case(), nwiSentRow("failed", id, want, why));
	out.why = why;
}

// WHAT IS OWED, BY ITS ID AS WELL AS AS AN ITEM.
//
// The tally records an item id, and the id is the one thing that is always
// true: a KoLmafia whose item data is older than the prize cannot turn that id
// into an item at all, and then `what` is $item[none] and what.to_int() is -1.
// Everything this function says and writes would be about a prize of nothing.
//
// NOT HYPOTHETICAL -- it is how the 2026-12-06 game failed in the first place.
// KoLmafia LEARNS an item it meets in a page, which is why the shelf read, the
// matching and the tally all worked on an item its data had never heard of.
// What it does not learn is where that item is: see the Display Case note
// further down, which is the half that actually lost the prize.
nwi_sent nwiSendPrizeOwed(string player, int id, item what) {
	nwi_sent out;
	out.what = what;

	// NO ROW FOR THIS ONE, and it is the only exit without one: the row is
	// keyed on the winner's name, so there is nowhere to write it.
	if (player == "") {
		out.why = "no winner named";
		return out;
	}

	string [string] rows = nwiRead();
	int want = what == $item[none] ? 1 : nwiPrizeCountOf(nwiShelf(rows), what);

	// EVERYTHING THAT IS GOING, WORKED OUT ONCE.
	//
	// For an ordinary prize this list is the shelf item and nothing else, and
	// every line below reads exactly as it did before this feature existed.
	// A bonus adds to it; a mystery replaces it -- the shelf item is not in
	// the list at all, because the winner gets the replacement instead and the
	// token stays in the host's Display Case.
	nwi_owed owed = nwiOwed(rows, id);

	if (nwiPrizeSent(player)) {
		// NOT AN ERROR, and not a resend. A console left open and pressed
		// twice is the ordinary way this happens.
		out.why = "already sent";
		return out;
	}

	// A MYSTERY WITH NOTHING BEHIND IT. nwiExtraRefusal() will not let one be
	// saved, so this is reachable only through a hand-edited record -- and the
	// failure it would otherwise cause is the quiet one: a kmail with no
	// attachment, which KoL sends and KoLmafia calls a success.
	if (count(owed.items) == 0) {
		nwiSendRefused(out, player, id, want,
			"this prize is set up as a mystery with nothing to send in its"
			+ " place, so there is nothing to give " + player + ". Set its"
			+ " replacement on the prize shelf, or make it an ordinary prize.");
		return out;
	}

	// EVERY ATTACHMENT IS CHECKED, not just the prize.
	//
	// The two checks below were written for the shelf item and are the same
	// two questions for a bonus item or a replacement: can KoLmafia name it,
	// and will KoL attach it. A mystery's token is not in this list and is
	// therefore not asked about -- it is never mailed, so an untradeable
	// stand-in is a perfectly good mystery box.
	foreach i, part in owed.items {
		item piece = part.id.to_item();

		// AN ITEM THIS KoLmafia DOES NOT KNOW. Said in full, because every
		// part of it is something the host would otherwise have to work out:
		// which winner, which id, and that the fix is not in the Display Case
		// but in KoLmafia.
		//
		// It happens to a prize newer than the KoLmafia being run -- the item
		// data ships with the build. KoLmafia picks the item up from the page
		// while the case is being stocked, which is enough for the shelf and
		// the matcher and not enough for this.
		if (piece == $item[none]) {
			nwiSendRefused(out, player, id, want,
				"this KoLmafia does not know item " + part.id + ", so it cannot"
				+ " send it to " + player + ". It is newer than this KoLmafia's"
				+ " item data: update KoLmafia, or hand the prize over"
				+ " yourself.");
			return out;
		}

		// KoL WILL NOT ATTACH IT, so refuse before anything moves.
		//
		// TransferItemRequest.generateSubInstances() silently drops any
		// attachment failing isGiftable() -- which is TRADEABLE || GIFT -- and
		// sendEmpty is true, so the kmail goes out with nothing in it and
		// KoLmafia reports "Message sent". Checked HERE and not when the shelf
		// is read: a host may perfectly well put an untradeable prize out and
		// hand it over some other way, and dropping it from the shelf made it
		// unpickable and unexplainable -- which is exactly what happened to a
		// player on 2026-11-28, six messages running.
		//
		// Before take_display(), so a prize that cannot be sent is not left
		// out of the Display Case and in the host's inventory.
		if (!is_giftable(piece)) {
			nwiSendRefused(out, player, id, want,
				nwiItemName(piece) + " cannot be mailed -- KoL will not attach"
				+ " it to a kmail. Give it to " + player + " another way.");
			return out;
		}
	}

	// THE NOTE THE WINNER READS, and the one place a mystery is ever revealed.
	string note = owed.mystery
		? nwiFill(nwiFill(nwiPrizeNoteMystery(),
			"items", nwiExtraList(owed.items)),
			"prize", nwiPrizeNameOf(id))
		: nwiPrizeNote();

	if (nwiDryRun()) {
		nwiWrite("sent:" + player.to_lower_case(),
			nwiSentRow("dry", id, want, ""));
		nwiGave(player, owed.items);
		out.ok = true;
		out.why = "dry run: would send " + nwiExtraList(owed.items) + " to "
			+ player;
		print("[nwi dry run] send " + nwiPartsRow(owed.items) + " to " + player
			+ " || " + note, "olive");
		return out;
	}

	// Out of the case first, and ALL OF THEM. A prize that is still in the
	// Display Case cannot be attached to anything, and a stack half out of it
	// is how one of three got sent.
	//
	// ONLY THE SHELF ITEM COMES OUT OF THE CASE. The extras come from the
	// inventory and nowhere else (COwliCK, 2026-12-09, asked for exactly that:
	// "inventory only"), so there is no case or closet handling for them --
	// and the Display Case trap below stays a story about one item.
	//
	// Only the shortfall is taken, because some of the stack may already be in
	// the inventory -- a retry after a failed send is exactly that case, and
	// taking `want` again would pull a second stack out of the case.
	int missing = owed.mystery ? 0 : want - item_amount(what);
	if (missing > 0) {
		int there = display_amount(what);

		// display_amount() IS A CACHE, NOT THE CASE, and this is what lost the
		// prize on 2026-12-06.
		//
		// RuntimeLibrary.display_amount() fetches the Display Case once --
		// `if (!DisplayCaseManager.collectionRetrieved)` -- and answers out of
		// KoLConstants.collection for the rest of the session. Nothing in ASH
		// clears that: DisplayCaseManager.clearCache() has one caller, in
		// KoLCharacter, on login. So whatever the case held when KoLmafia
		// first looked is what display_amount() will say all evening.
		//
		// A HOST STOCKS THE SHELF DURING THE GAME. That is the whole order of
		// play -- open signups, see how many turned up, then put the prizes
		// out -- so a prize put out after that first look reads as absent, and
		// goes on reading as absent however many times the button is pressed.
		//
		// The old code believed it, refused before trying, and wrote nothing
		// down. Measured in the session log of the game that failed: two
		// prizes KoLmafia already had in its cached case were taken out and
		// mailed, and for the third there is no `remove from display case`
		// line at all -- it was never attempted.
		//
		// SO THE SHELF IS BELIEVED OVER THE CACHE. This script read that
		// Display Case page itself, which is where this prize came from (see
		// nwi_shelf.ash, which exists because KoLmafia will not tell us what
		// is on a shelf). take_display() does not consult the cache either --
		// RuntimeLibrary builds ItemPool.get(id, count) and posts the request,
		// and KoL answers -- so when our own shelf says the prize is there,
		// the honest thing is to ask for it and let KoL be the one to refuse.
		//
		// `there` is still used when it has something to say: a cache that
		// knows about fewer than are wanted is a real shortfall, and asking
		// for more than that fails outright, which would turn "two of the
		// three are left" into sending nothing at all.
		int take = (there > 0 && there < missing) ? there : missing;
		if (!take_display(what, take)) {
			nwiSendRefused(out, player, id, want,
				"could not take " + nwiItemName(what) + " out of your Display"
				+ " Case for " + player + " -- asked for " + take + " of the "
				+ want + " on the shelf. KoLmafia has " + there + " of it in"
				+ " its copy of the case and " + item_amount(what) + " in your"
				+ " inventory. Is it still on the shelf?");
			return out;
		}
	}

	// WHAT IS ACTUALLY IN HAND, PART BY PART, which is what gets sent.
	//
	// KoLmafia's send attaches whatever it can find and reports success either
	// way, so asking it for three when two exist is a silently short prize --
	// the same shape of bug as the half-empty care packages. Counted here
	// instead, and said out loud below when it is short.
	//
	// A BONUS ITEM THE HOST RAN OUT OF DOES NOT COST THE WINNER THEIR PRIZE.
	// It is dropped from the attachment list and named in the reason, which is
	// the whole difference between this and the failure it is modelled on: the
	// prize still goes, and the host is told exactly what did not.
	nwi_part [int] going;
	string shortfall = "";
	foreach i, part in owed.items {
		item piece = part.id.to_item();
		int have = item_amount(piece);
		int many = have < part.many ? have : part.many;
		if (many != part.many) {
			if (shortfall != "") shortfall = shortfall + "; ";
			shortfall = shortfall + many + " of the " + part.many + " "
				+ nwiItemName(piece);
		}
		if (many < 1) continue;
		nwi_part go;
		go.id = part.id;
		go.many = many;
		going[count(going)] = go;
	}

	// THE PRIZE ITSELF HAS TO GO. A bonus arriving on its own is not the prize
	// anybody announced, and the host is the only one who can put it right.
	int prizeGoing = 0;
	foreach i, go in going {
		if (go.id == id) prizeGoing = go.many;
	}
	if (!owed.mystery && prizeGoing < 1) {
		// AFTER THE TAKE, so this is the honest version of the check the old
		// code made BEFORE it: KoL has been asked for the item and it is still
		// not in hand.
		nwiSendRefused(out, player, id, want,
			nwiItemName(what) + " is in neither your inventory nor your Display"
			+ " Case, so there is nothing to send " + player + ". Put it back"
			+ " on the shelf and press Send again, or give it to them yourself.");
		return out;
	}
	if (count(going) == 0) {
		nwiSendRefused(out, player, id, want,
			"none of what this mystery is meant to send is in your inventory,"
			+ " so there is nothing to give " + player + ": " + shortfall
			+ ". Put it back and press Send again, or hand it over yourself.");
		return out;
	}

	// HOW MANY OF THE PRIZE THE ROW RECORDS. For a mystery that is the token,
	// which did not go -- the row says what was WON, which is what pairs with
	// the `shelf:` row, and `gave:` below says what went.
	int recorded = owed.mystery ? want : prizeGoing;

	// WRITTEN DOWN FIRST, AND NOT AS DONE.
	//
	// The record has to exist before the send -- a send with no record of it
	// reads as still to do and the winner gets two. But it must not say "ok"
	// yet, because THE STATEMENT AFTER cli_execute() MAY NEVER RUN:
	// cli_execute() reports failure by leaving KoLmafia's error state set, and
	// BasicScope.execute() checks permitsContinue() after every command and
	// exits the script.
	//
	// So the rollback below was unreachable. A failed send left "ok" in the
	// record for ever: the Winners box showed "sent", the button was replaced
	// by the word, and that winner could never be paid from the console again.
	// It also killed the rest of the loop in nwiWinners() and the whole relay
	// response with it, taking the winners announcement that had not been
	// written out yet.
	//
	// "sending" survives all of that honestly. nwiPrizeSent() accepts only
	// "ok", so the button stays, a second press retries, and nothing claims a
	// prize went that did not.
	nwiWrite("sent:" + player.to_lower_case(),
		nwiSentRow("sending", id, recorded,
			"KoLmafia was asked to send this and did not come back. Press Send"
			+ " again -- nothing is ever sent twice."));

	// ONE KMAIL FOR ALL OF IT. SendMessageCommand takes a comma-separated list
	// -- `<item> [, <item>]... to <recipient> [ || <message> ]` -- and
	// TransferItemRequest splits a send past KoL's eleven-attachment limit by
	// itself, so a ten-piece outfit bonus arrives as two messages without this
	// having to know about it.
	//
	// THE ITEMS ARE NAMED BY ID, as `[9596]`, which matters more here than it
	// did with one: item names contain commas, and the command splits the
	// recipient off at the first " to " -- neither of which an id list can
	// contain.
	string list = "";
	foreach i, go in going {
		if (list != "") list = list + ", ";
		list = list + go.many + " [" + go.id + "]";
	}

	boolean done = cli_execute("send " + list + " to " + player + " || " + note);
	if (!done) {
		// Reached only when KoLmafia lets the script carry on. When it does
		// not, the "sending" record above is what the host is left with, which
		// says the same thing.
		nwiSendRefused(out, player, id, recorded,
			"KoLmafia would not send " + nwiExtraList(going) + " to " + player
			+ " -- the gCLI says why.");
		return out;
	}

	nwiWrite("sent:" + player.to_lower_case(),
		nwiSentRow("ok", id, recorded, ""));
	nwiGave(player, going);
	out.ok = true;
	// SHORT IS A SUCCESS THAT SAYS SO. The prize went, so the record is "ok"
	// and the button must not offer to send it again -- but the host is the
	// only one who can make up the difference, and they can only do that if
	// they are told.
	if (shortfall != "") {
		out.why = "sent " + player + " what there was -- " + shortfall
			+ ". The rest are no longer in your Display Case or inventory.";
	}
	return out;
}

// THE TWO WAYS IN, both thin, so there is one body and one set of messages.
//
// Callers hold an item id -- nwiTally() records ids, because an id is the one
// thing a game's record can keep that does not depend on which KoLmafia reads
// it back -- so the id form is the one they should use, and it is the only one
// that can describe an item this KoLmafia cannot resolve.
nwi_sent nwiSendPrize(string player, item what) {
	return nwiSendPrizeOwed(player, what.to_int(), what);
}

nwi_sent nwiSendPrize(string player, int id) {
	return nwiSendPrizeOwed(player, id, id.to_item());
}
