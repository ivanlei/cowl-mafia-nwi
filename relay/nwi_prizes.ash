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

import <nwi_game.ash>
import <nwi_chat.ash>

record nwi_sent {
	boolean ok;
	string why;
	item what;
};

// What the record says about one winner, so the console knows which buttons
// are still to press.
string nwiPrizeState(string player) {
	string want = "sent:" + player.to_lower_case();
	foreach key, value in nwiRead() {
		if (key == want) return value;
	}
	return "";
}

boolean nwiPrizeSent(string player) {
	return nwiPrizeState(player).starts_with("ok");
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

nwi_sent nwiSendPrize(string player, item what) {
	nwi_sent out;
	out.what = what;

	if (player == "" || what == $item[none]) {
		out.why = "no winner or no prize";
		return out;
	}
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
		nwiWrite("sent:" + player.to_lower_case(), "failed|" + what.to_int());
		out.why = what + " cannot be mailed -- KoL will not attach it. "
			+ "Give it to " + player + " another way.";
		return out;
	}

	if (nwiDryRun()) {
		nwiWrite("sent:" + player.to_lower_case(), "dry|" + what.to_int());
		out.ok = true;
		out.why = "dry run: would send " + what + " to " + player;
		print("[nwi dry run] send 1 [" + what.to_int() + "] to " + player, "olive");
		return out;
	}

	// Out of the case first. A prize that is still in the Display Case cannot
	// be attached to anything.
	if (item_amount(what) < 1) {
		if (display_amount(what) < 1) {
			out.why = what + " is neither in your inventory nor your Display Case";
			return out;
		}
		if (!take_display(what, 1)) {
			out.why = "could not take " + what + " out of the Display Case";
			return out;
		}
	}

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
	nwiWrite("sent:" + player.to_lower_case(), "sending|" + what.to_int());

	boolean done = cli_execute("send 1 [" + what.to_int() + "] to " + player
		+ " || " + nwiPrizeNote());
	if (!done) {
		// Reached only when KoLmafia lets the script carry on. When it does
		// not, the "sending" record above is what the host is left with, which
		// says the same thing.
		nwiWrite("sent:" + player.to_lower_case(), "failed|" + what.to_int());
		out.why = "KoLmafia would not send it -- see the gCLI";
		return out;
	}

	nwiWrite("sent:" + player.to_lower_case(), "ok|" + what.to_int());
	out.ok = true;
	return out;
}
