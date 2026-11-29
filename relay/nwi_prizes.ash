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
string nwiSentRow(string state, item what, int many) {
	return state + "|" + what.to_int() + "|" + many;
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
string nwiPrizeNote() {
	// One at a time, assigned to a string each step. replace_string() hands
	// back a BUFFER when its result is chained, and this repository has been
	// bitten three times by what that does to the next call -- see the
	// ash-kolmafia gotchas. A return value is not a conversion, but the habit
	// is cheaper than finding out.
	string said = nwiPref("nwiPrizeNote",
		"Nobody else wanted it! Thanks for playing.");
	string noSemi = said.replace_string(";", ",");
	string clean = noSemi.replace_string("||", " ");
	return clean;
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

nwi_sent nwiSendPrize(string player, item what) {
	nwi_sent out;
	out.what = what;

	if (player == "" || what == $item[none]) {
		out.why = "no winner or no prize";
		return out;
	}
	int want = nwiPrizeCount(what);

	if (nwiPrizeSent(player)) {
		// NOT AN ERROR, and not a resend. A console left open and pressed
		// twice is the ordinary way this happens.
		out.why = "already sent";
		return out;
	}

	// KoL WILL NOT ATTACH IT, so refuse before anything moves.
	//
	// TransferItemRequest.generateSubInstances() silently drops any attachment
	// failing isGiftable() -- which is TRADEABLE || GIFT -- and sendEmpty is
	// true, so the kmail goes out with nothing in it and KoLmafia reports
	// "Message sent". Checked HERE and not when the shelf is read: a host may
	// perfectly well put an untradeable prize out and hand it over some other
	// way, and dropping it from the shelf made it unpickable and unexplainable
	// -- which is exactly what happened to a player on 2026-11-28, six
	// messages running.
	//
	// Before take_display(), so a prize that cannot be sent is not left out of
	// the Display Case and in the host's inventory.
	if (!is_giftable(what)) {
		nwiWrite("sent:" + player.to_lower_case(), nwiSentRow("failed", what, want));
		out.why = what + " cannot be mailed -- KoL will not attach it. "
			+ "Give it to " + player + " another way.";
		return out;
	}

	if (nwiDryRun()) {
		nwiWrite("sent:" + player.to_lower_case(), nwiSentRow("dry", what, want));
		out.ok = true;
		out.why = "dry run: would send " + what + " to " + player;
		print("[nwi dry run] send " + want + " [" + what.to_int() + "] to "
			+ player, "olive");
		return out;
	}

	// Out of the case first, and ALL OF THEM. A prize that is still in the
	// Display Case cannot be attached to anything, and a stack half out of it
	// is how one of three got sent.
	//
	// Only the shortfall is taken, because some of the stack may already be in
	// the inventory -- a retry after a failed send is exactly that case, and
	// taking `want` again would pull a second stack out of the case.
	int missing = want - item_amount(what);
	if (missing > 0) {
		int there = display_amount(what);
		if (there < 1 && item_amount(what) < 1) {
			out.why = what + " is neither in your inventory nor your Display Case";
			return out;
		}
		// AS MANY AS ARE THERE, not as many as are wanted: take_display with a
		// count the case cannot cover fails outright, which would turn "two of
		// the three are left" into sending nothing at all.
		if (there > 0 && !take_display(what, missing < there ? missing : there)) {
			out.why = "could not take " + what + " out of the Display Case";
			return out;
		}
	}

	// WHAT IS ACTUALLY IN HAND, which is what gets sent. KoLmafia's send
	// attaches whatever it can find and reports success either way, so asking
	// it for three when two exist is a silently short prize -- the same shape
	// of bug as the half-empty care packages. Counted here instead, and said
	// out loud below when it is short.
	int have = item_amount(what);
	if (have < 1) {
		out.why = what + " is neither in your inventory nor your Display Case";
		return out;
	}
	int sending = have < want ? have : want;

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
	nwiWrite("sent:" + player.to_lower_case(), nwiSentRow("sending", what, sending));

	boolean done = cli_execute("send " + sending + " [" + what.to_int() + "] to "
		+ player + " || " + nwiPrizeNote());
	if (!done) {
		// Reached only when KoLmafia lets the script carry on. When it does
		// not, the "sending" record above is what the host is left with, which
		// says the same thing.
		nwiWrite("sent:" + player.to_lower_case(), nwiSentRow("failed", what, sending));
		out.why = "KoLmafia would not send it -- see the gCLI";
		return out;
	}

	nwiWrite("sent:" + player.to_lower_case(), nwiSentRow("ok", what, sending));
	out.ok = true;
	// SHORT IS A SUCCESS THAT SAYS SO. The prize went, so the record is "ok"
	// and the button must not offer to send it again -- but the host is the
	// only one who can make up the difference, and they can only do that if
	// they are told.
	if (sending < want) {
		out.why = "sent " + sending + " of the " + want + " on the shelf -- the"
			+ " rest are no longer in your Display Case or inventory";
	}
	return out;
}
