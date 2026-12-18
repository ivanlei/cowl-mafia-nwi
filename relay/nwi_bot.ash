// nwi_bot.ash -- what happens when a message arrives.
//
// THIS RUNS ON KOLMAFIA'S CHAT POLLER THREAD, inline, in stock KoLmafia:
// ChatManager.invokeChatScript() calls the interpreter and waits for it. Every
// millisecond spent here is a millisecond the poller is not polling, and a
// message that arrives meanwhile waits behind this one. So the rule for this
// file is that it does as little as it can get away with:
//
//   it reads a preference to find the stage, which costs nothing;
//   it reads the game's own file, which is a few dozen lines;
//   it matches against a shelf that was cached when the host said the shelf
//   was ready, so a signup or a pick makes NO page fetch at all;
//   and it sends exactly one private message.
//
// WITH ONE EXCEPTION, WRITTEN DOWN BECAUSE THE RULE ABOVE USED TO CLAIM THERE
// WAS NONE: the shelf command. nwiBotShelf() mails the shelf list, and
// nwiKmail() is a real KoL round trip per message -- plus a nwiPace() wait
// before each, and a /whois behind get_player_id() if the sender's id is not
// already cached, which it normally is from their own PM. A forty-prize shelf
// is two kmails, so somebody typing it costs this thread a couple of requests
// and a couple of gaps. Bounded (see NWI_GAP_MAX) and rare, since it takes a
// player deliberately asking, but it is not nothing and it is not what the
// three lines above promised.
//
// Everything expensive -- reading the Display Case, announcing, tallying,
// sending prizes -- belongs to the console and the gCLI, where it can take as
// long as it takes.
//
// WHAT A MESSAGE MEANS IS THE STAGE'S ANSWER, NOT A KEYWORD'S. This is the
// thing most worth getting right, and the logs make it plain. People join
// with "please sign me up", "sign me up... but im ambien", "we who are about
// to rob the museum salute you!" and "sign me up please. and consider removing
// bat wings just today as a social experiment." There is no word in common.
// Looking for one would turn players away, and the host does not look for one
// either -- a PM while signups are open IS a signup, and a PM from somebody
// who can pick IS a pick.
//
// WHICH MEANS THIS READS MESSAGES THAT WERE NEVER MEANT FOR IT. A host gets
// PMs about other things while a game is running. The answer is not a keyword
// -- it is that nothing a player wrote is thrown away, so the host can see the
// message and take the name off (nwiRemove) or read the words themselves. This
// file therefore KEEPS TEXT IT COULD NOT USE, which is the one thing it does
// beyond the minimum, and it costs a line in a file that is being appended to
// anyway.

import <nwi_game.ash>
import <nwi_match.ash>
import <nwi_chat.ash>
import <nwi_proclaim.ash>

// --- Signing up ---------------------------------------------------------------

// WHETHER A LINE CARRIES THE OFFER OF A NICKNAME: the command is on, and they
// have not got one yet.
//
// Two callers -- the signup confirmation and a player the host typed in -- and
// they have to agree. Somebody offered it twice in two different sentences
// reads two different invitations, and one of them would be stale the moment
// they took the other.
boolean nwiNickOffer(string player) {
	return nwiNickCommandOn() && nwiNickname(player) == "";
}

// WHAT A SIGNUP IS ANSWERED WITH, which is two lines rather than one.
//
// "Confirmed, <shown>" is the whole of the right answer to somebody who already
// has a nickname: there is nothing in it for them to decide, and the script
// already knows what to call them. For everybody else the signup is the one
// moment they are certain to read something from the host, so it is where the
// offer of a nickname belongs -- and that line names them by the only name it
// has, which is the one they PM'd from.
//
// ONLY WHILE THE COMMAND IS ON. With the tick clear !nick is not a command at
// all -- the message falls through and is read as a signup or a pick (see
// nwiChat) -- so offering it would be asking forty people to send something
// that gets tried as an item name.
//
// Apart from the sending because it is a CHOICE and the send is not: the reply
// goes through the dry run, which prints to the gCLI, and nothing can read the
// gCLI back. It still reads the nickname store and the tick, so it is not a
// thing a session-less test can call -- the split here buys one call to read
// rather than a branch in the middle of nwiBotSignup().
string nwiConfirmLine(string player) {
	if (!nwiNickOffer(player))
		return nwiFill(nwiSayConfirmed(), "shown", nwiShown(player));
	return nwiFill(nwiFill(nwiSayConfirmedNick(), "name", player),
		"command", nwiNickCommand());
}

void nwiBotSignup(string sender, string said) {
	// The same door. A signup's words are kept in the record and shown on the
	// roster, and they are the first thing a stranger sends.
	said = nwiSaidClean(said);
	if (nwiJoin(sender, said)) {
		nwiSayTo(sender, nwiConfirmLine(sender));
		return;
	}
	// They did not join, and there are two reasons for that.
	//
	// NOT IN: the host removed them. Nothing they send puts them back, and
	// nothing is said -- see nwiJoin and nwiRemove.
	if (!nwiIsPlayer(sender)) return;

	// ALREADY IN: a second message. No second "Confirmed", because that reads
	// as a second entry and there is no such thing -- but it is not thrown
	// away either, because a player eligible to pick has whatever they say
	// read as a choice, and this window is no exception. It is kept with no
	// item against it and matched the moment the shelf arrives.
	//
	// AND NOTHING IS SAID ABOUT IT, which is the whole reason this is not
	// nwiBotPick. Nobody has been told to go and choose yet, so answering
	// "sorry, did that work?" with "the prize shelf isn't up yet, I'll check
	// your pick against it" is a reply to a question they did not ask. If it
	// turns out to be a pick, nwiRematch tells them what it read; if it turns
	// out to be nothing, they hear nothing -- which is the state the pick is
	// written in here, "" rather than "held".
	//
	// AND IT GOES IN THE ROW THIS GAME READS. A pick row is matched later by
	// nwiRematchPicks(), a list row by nwiRematchLists(), and each walks its
	// own keyspace -- so a ranked list kept here as a pick is a ranked list
	// nothing ever reads again. That was not a gap but a silent loss: the
	// player showed as having sent nothing, and before the fix above they
	// could then hold the whole game up from a stage where they could neither
	// resend nor be removed. The commonest way in was the obvious one --
	// "sign me up", then the list, both before the shelf went up.
	if (nwiEwi()) {
		if (!nwiHasList(sender)) {
			int [int] none;
			nwiSetList(sender, none, said, "");
		}
		return;
	}
	if (!nwiHasPick(sender)) nwiSetPick(sender, $item[none], said, "");
}

// --- Picking --------------------------------------------------------------------

void nwiBotPick(string sender, string said) {
	// AT THE DOOR, BEFORE ANYTHING READS IT. One filtered value from here on,
	// so the matcher, the record and the console cannot disagree about what
	// somebody typed. It is deliberately matching-neutral -- see
	// NWI_SAID_OK -- so this changes what is kept and shown and not which
	// prize a pick lands on.
	said = nwiSaidClean(said);
	nwi_prize [item] shelf = nwiShelf();

	// HELD, NOT REFUSED. People read "PM me the name of an item" and send one
	// while the host is still stocking the Display Case. Throwing that away
	// would cost them the game for being quick, so it is recorded with no
	// item against it and matched when the shelf arrives -- see nwiRematch().
	if (count(shelf) == 0) {
		if (!nwiHasPick(sender)) nwiSetPick(sender, $item[none], said, "held");
		nwiSayTo(sender, nwiSayPickHeld());
		return;
	}

	nwi_match got = nwiMatch(said, shelf);
	if (got.what == $item[none]) {
		// KEPT, BUT NOT AS A PICK. It carries no item, so the tally cannot
		// hand anything to it and the nudge still counts them as owing a
		// selection -- nwiMissing() asks for item > 0. What it is for is the
		// console: the host sees the words and decides for themselves whether
		// that was a pick the matcher fumbled or somebody talking.
		//
		// Only when they have nothing to lose. See nwiHasPick.
		//
		// AND IT IS OWED NOTHING FURTHER -- state "", not "held": the
		// rejection goes out on the next line, so a later shelf read must not
		// send it again. See nwiRematch.
		if (!nwiHasPick(sender)) nwiSetPick(sender, $item[none], said, "");
		nwiSayTo(sender, nwiPickRefusal(got, count(shelf)));
		return;
	}

	nwiSetPick(sender, got.what, said, "");
	// SAID BACK, EVERY TIME. This is what makes a fuzzy matcher safe: the
	// player sees what it read and can correct it, so a wrong match is caught
	// by them in a minute rather than by the tally at the end.
	nwiSayTo(sender, nwiFill(nwiSayPickTaken(), "item", nwiItemName(got.what)));
}

// --- The other game's pick: a ranked list -------------------------------------
//
// nwiBotPick()'s twin, decision for decision, because the two have to behave
// the same way about everything except the shape of what arrived: the same
// door, the same held-until-the-shelf-is-up promise, the same refusal to let
// an unreadable message overwrite a readable one, and the same reading back of
// what it made of them.
void nwiBotList(string sender, string said) {
	// THE SAME DOOR, for nwiBotPick()'s reason: one filtered value from here
	// on, so the matcher, the record and the console cannot disagree about
	// what somebody typed.
	said = nwiSaidClean(said);
	nwi_prize [item] shelf = nwiShelf();

	// HELD, NOT REFUSED -- see nwiBotPick(). A list sent while the host is
	// still stocking the case is recorded with no ids against it and read
	// again when the shelf arrives (nwiRematch).
	if (count(shelf) == 0) {
		// nwiHasListSaid(), NOT nwiHasList(): a held list has no ids, so the
		// other test is false of it and the next message overwrote it. See
		// nwiHasListSaid() in nwi_game.ash for what that cost.
		if (!nwiHasListSaid(sender)) {
			int [int] none;
			nwiSetList(sender, none, said, "held");
		}
		nwiSayTo(sender, nwiSayPickHeld());
		return;
	}

	nwi_listread got = nwiReadList(said, shelf);
	if (!got.ok) {
		// KEPT, BUT NOT AS A LIST, and only when there is nothing of theirs to
		// lose: nwiHasList() is nwiHasPick()'s rule and matters more here,
		// since a list is five choices and a sixth one's typo must not cost
		// the five. The words are still recorded so the host can read them.
		if (!nwiHasList(sender)) {
			int [int] none;
			nwiSetList(sender, none, said, "");
		}
		// A LIST WITH NO READABLE ENTRY AND NOTHING TO QUOTE gets the pick
		// path's refusal, because there is no entry to name back at them;
		// anything with a bad entry in it gets that entry quoted. Note which
		// one that is: a message of ordinary words is NOT the first case --
		// "thanks!" is a perfectly good thing to quote -- so the pick path's
		// wording is reached only by an empty message, bare punctuation, or
		// one that nwiSaidClean() empties.
		string refusal;
		if (got.failed == "") {
			refusal = nwiPickRefusal(got.near, count(shelf));
		} else if (count(got.bad) > 1) {
			refusal = nwiListRefusalMany(got.bad);
		} else {
			refusal = nwiListRefusal(got.near, count(shelf), got.failed);
		}
		// AND WHAT IS STILL STANDING, when anything is. See
		// nwiSayEwiListStands() for why a refusal that stops there misleads
		// exactly the player it most matters to.
		if (nwiHasList(sender)) {
			refusal = refusal + " " + nwiFill(nwiSayEwiListStands(), "items",
				nwiEwiListNamesOf(nwiRead(), sender));
		}
		nwiSayTo(sender, refusal);
		return;
	}

	nwiSetList(sender, got.ids, said, "");
	// SAID BACK, IN ORDER, EVERY TIME. The pick path reads one item back
	// because a fuzzy matcher is only safe if the player can see what it made
	// of them; here the ORDER is half of what they sent, so it is half of what
	// has to be read back.
	nwiSayTo(sender, nwiFill(nwiSayEwiTakenList(), "items", got.named));
}

// The chatbot's half of nwiMoveSaid(). A move made from the console hands its
// channel grafs back in the answer and the page says them; the chatbot has no
// answer to hand anything back in, so its grafs are parked for the console to
// find -- see nwiParked() in nwi_game.ash.
//
// KEYED ON toPage, NOT ON text, which is the same test nwiMoveSaid() makes and
// matters for the same reason: a dry run fills `text` and prints it, and
// leaves toPage false. Parking on `text` would mean a dry run really said
// things, a few seconds later, out of the console.
void nwiParkSaid(nwi_said said) {
	if (!said.toPage) return;
	foreach i, graf in said.text nwiParkGraf(graf);
}

// --- Taking a spot a kick left open ----------------------------------------------

// WHAT IT DID, HANDED BACK, so both halves can be tested rather than taken on
// trust. Neither of them can be seen from outside otherwise: the player's
// message and the channel's line both go through the dry run in a test, which
// prints to the gCLI and returns, and a test cannot read the gCLI. The last bug
// in this repository was exactly this shape -- a number that was parsed,
// recorded and displayed, and never reached the one call that used it, with
// every one of those covered and the call itself not.
//
// nwiChat() ignores it. It is here for the tests and for a caller that wants to
// report.
record nwi_late {
	boolean joined;
	nwi_said toldPlayer;
	nwi_said toldRoom;
};

nwi_late nwiBotLateJoin(string sender, string said) {
	nwi_late out;
	// THE SAME DOOR AS THE OTHER TWO. nwiBotSignup() and nwiBotPick() both
	// filter at the top so that the matcher, the record and the console cannot
	// disagree about what somebody typed; this one stored the raw message, so
	// one roster row kept characters every other row had spaced out. It was
	// never unsafe -- nwiPlayerTo() strips the field separator, nwiRecordSafe()
	// the line separators, and nwiQuote() everything JSON minds -- it was just
	// the one row that did not match the others.
	said = nwiSaidClean(said);
	if (nwiOpenSpots() <= 0) return out;
	if (!nwiJoin(sender, said)) return out;
	nwiFillSpot();
	out.joined = true;

	// THE PLAYER FIRST, THE ROOM SECOND, which is the opposite order to the
	// kick and for the opposite reason. A kick is said first because a kick
	// nobody is told about cannot be undone from the channel. This can: the
	// harm in an unannounced arrival is only that the room does not know, where
	// the harm in an unsent confirmation is a player sitting there with a spot
	// and no idea the shelf exists. So they are told even if the channel line
	// cannot go.
	//
	// nwiSayConfirmedLate() AND NOT nwiSayConfirmed(), because "Confirmed" is
	// the whole of what the latter says and this player missed the message that
	// explains where to look. See it in nwi_prefs.ash.
	//
	// AND WHICH GAME IT IS, for nwiSayEwiPicks()' reason: this line is the
	// only instruction this player ever gets, and the other game's version of
	// it asks for one item -- which reads as a ranked list of one and costs
	// them every round after the first.
	out.toldPlayer = nwiSayTo(sender,
		nwiFill(nwiEwi() ? nwiSayEwiConfirmedLate() : nwiSayConfirmedLate(),
			"shelf", nwiShelfName()));

	// AND THE ROOM IS TOLD WHO TOOK IT. The kick announces that a spot is
	// going; until this, nothing announced who got it, so a game watched from
	// the channel had players appearing in the tally it had never heard of.
	//
	// A FAILURE IS THE HOST'S TO SEE. This runs from the chatbot, where there
	// is nobody to return a refusal to, and the day's chat cap is a real way
	// for it to fail -- so it goes to the gCLI rather than nowhere. The player
	// is in either way: that is already written down, and unwriting it over an
	// unsaid line would cost them the spot they asked for.
	out.toldRoom = nwiSayIn(nwiHomeChannel(),
		nwiFill(nwiSayJoinedLate(), "names", nwiShown(sender)));
	// PARKED, because there is no page listening to this. Without it the graf
	// was built, returned and dropped, and this announcement had never once
	// been said outside a dry run.
	nwiParkSaid(out.toldRoom);
	if (count(out.toldRoom.text) == 0) {
		print("nwi: " + sender + " took an open spot, but the channel could not"
			+ " be told" + (out.toldRoom.why == "" ? ""
				: " -- " + out.toldRoom.why), "red");
	}
	return out;
}

// --- The one entry point ----------------------------------------------------------

// Somebody asking what the prizes are.
//
// A KMAIL, not a private message, because a shelf of forty prizes is four or
// five chat lines and this is one message they can read standing at the
// Display Case. If the kmail will not go -- an unknown name, the day's cap --
// the list goes by PM instead, because the player asked a question and silence
// reads as being ignored.
// Sending somebody the shelf, in as many kmails as KoL's length limit needs.
//
// Taken out of nwiBotShelf() so the gCLI's `nwi shelfmail <player>` sends
// exactly what a player asking for it gets -- the same template, the same
// splitting, the same private-message fallback. A host checking the wording
// before a game should be reading the real thing.
// ONE PRIZE A LINE, which is what the players asked for after the game on
// 2026-11-29: a comma-run of thirteen names is one paragraph to pick through,
// and a column is something you run an eye down while standing at your Display
// Case. KoL keeps the line breaks -- KoLmafia's own /recent mails a chat log
// joined with "\n" the same way, and a received kmail comes back with <br> in
// it -- so nothing has to be encoded for this to work.
//
// THE FALLBACK STILL GETS COMMAS. If the kmail will not go the list goes by
// private message instead, and a chat line cannot carry a newline: nwiSayTo()
// splits on spaces and would post the breaks into the graf. So the piece is
// turned back into a comma list for that one path. Turning it BACK is safe in
// a way that taking it apart would not be -- an item name can hold a comma and
// cannot hold a newline.
//
// TAKES THE SHELF, NOT A LIST ALREADY JOINED, since it now needs the same
// prizes said two ways and a joined string cannot be taken apart again.
// THE EXTRAS ARE GIVEN rather than read in here, so that a test can word a
// shelf with a mystery on it without a game to hold the rows -- the same split
// nwiShelfListOf and nwiPrizeCountOf keep.
void nwiMailShelf(string who, nwi_prize [item] shelf, nwi_extra [int] extras) {
	// ROOM FOR THE WORDS AROUND IT. The template carries a sentence and the
	// shelf's name, and a split list carries "(2 of 3)" as well, so the
	// entries get what is left of KoL's 2000 rather than all of it. Measured
	// by filling the template with nothing and counting what that costs.
	// NAMED ONCE, FILLED TWICE. `said` still carries <items> -- what is
	// measured is `empty`, the same sentence with nothing in it. Filling the
	// measured one would leave no <items> to put the prizes in, and every
	// kmail would go out as the sentence alone.
	string said = nwiFill(nwiSayShelfList(), "shelf", nwiShelfName());
	string empty = nwiFill(said, "items", "");
	int room = NWI_KMAIL - empty.length() - 16;

	string [int] parts = nwiChunk(nwiShelfListOf(shelf, extras, "\n"), room, "\n");
	foreach i, chunk in parts {
		// A LINE OF ITS OWN FOR THE FIRST PRIZE TOO. The template reads "On
		// the shelf marked <shelf>: <items>", so without this the first name
		// hangs on the end of the sentence and the rest form a column under
		// it. The break is put here rather than in the setting because a
		// KoLmafia preference is one line of a file and cannot hold one.
		string body = nwiFill(said, "items", "\n" + chunk);
		string flat = nwiFill(said, "items", chunk.replace_string("\n", ", "));
		// Numbered only when there is more than one, so the ordinary case --
		// which is every game anybody has played -- reads as one sentence.
		if (count(parts) > 1) {
			body = body + "\n(" + (i + 1) + " of " + count(parts) + ")";
			flat = flat + " (" + (i + 1) + " of " + count(parts) + ")";
		}
		// A private message is the fallback for each piece on its own: if the
		// kmail will not go for one it will not go for the next, but the
		// player should still get what there is.
		if (!nwiKmail(who, body)) nwiSayTo(who, flat);
	}
}

// WHATEVER THE GAME SAYS, for the two callers that have no extras in hand: the
// !shelf handler and the gCLI's `nwi shelfmail`. With no game running
// nwiExtras() answers an empty map, so `nwi shelfmail` outside a game words
// the shelf exactly as it always did.
void nwiMailShelf(string who, nwi_prize [item] shelf) {
	nwiMailShelf(who, shelf, nwiExtras());
}

// --- Calling yourself something ------------------------------------------------

// WHAT THEY ASKED TO BE CALLED, out of what they typed. Pure, and apart from
// both the store and the game: given the message and the command word it
// answers the nickname and nothing else, so the parsing can be checked without
// a logged-in session to hold a preference. The same split nwiShelfListOf and
// nwiPrizeCountOf keep.
//
// THE COMMAND WORD IS TAKEN OFF BY LENGTH, not by splitting on a space: a host
// may set the command to anything, and "!call me" is a perfectly good command
// word that a split would tear in half. The caller has already decided this
// message starts with it.
//
// Case is not touched. "!nick BIRDY" means BIRDY -- it is their name for
// themselves and not ours to tidy.
string nwiNickFrom(string said, string command) {
	string rest = said;
	while (rest.starts_with(" ")) rest = rest.substring(1);
	if (rest.length() < command.length()) return "";
	rest = rest.substring(command.length());
	// A colon or an equals after the command, which people type: "!nick: Birdy".
	while (rest.starts_with(" ") || rest.starts_with(":")) rest = rest.substring(1);
	return nwiCleanNick(rest);
}

// A NICKNAME THAT IS SOMEBODY'S REAL NAME, which is not a nickname at all.
//
// Pure, and apart from both the roster and the store for the reason
// nwiNickFrom() is: given the name asked for, who asked for it, and the names
// it may not be, it answers that and nothing else -- so every case can be
// checked without a logged-in session to hold a preference.
//
// THEIR OWN NAME IS THEIRS. "!nick Spile" from Spile asks to be called what
// they are already called, which is a no-op and not an offence.
//
// AN UNDERSCORE READS AS A SPACE, both ways. KoL writes a name with spaces in
// chat and with underscores in a URL, and both spellings reach here -- a
// player's own PM arrives as "Dr Ragon" while the nickname they type may well
// be "Dr_Ragon". Comparing the two literally would let exactly one of them
// through, and it would be the deliberate one.
//
// NICKNAMES ARE NOT CHECKED AGAINST EACH OTHER, only against real names. Two
// players calling themselves the same thing is the host's to sort out in the
// channel; one player answering to another player's REAL name is a prize read
// out to the wrong person.
string nwiNickFold(string name) {
	return name.to_lower_case().replace_string("_", " ");
}

boolean nwiNickTaken(string nick, string asker, string [int] names) {
	if (nick == "") return false;
	string want = nwiNickFold(nick);
	if (want == nwiNickFold(asker)) return false;
	foreach i, name in names {
		if (nwiNickFold(name) == want) return true;
	}
	return false;
}

// Every name in this game a nickname may not be: everybody on the roster and
// the host.
//
// WHATEVER THEIR STATE. A removed or a kicked player is still a real person
// whose name gets said in this channel, and the host can put them back with
// the in-game tick at any point up to the picks closing -- so a nickname taken
// while they were off would come back to the wrong person.
string [int] nwiNickTakenNames() {
	string [int] out;
	foreach key, who in nwiPlayers() out[count(out)] = who.name;
	out[count(out)] = my_name();
	return out;
}

// Somebody naming themselves.
//
// IT ANSWERS EITHER WAY, because silence after a command reads as being
// ignored -- the same reason nwiBotShelf() falls back to a private message.
// Hands back what it set so the behaviour can be checked: the reply goes
// through the dry run, which prints to the gCLI and returns, and a test cannot
// read the gCLI. See nwiBotLateJoin() for the bug that shape prevents.
record nwi_nicked {
	boolean changed;
	string nick;       // what was stored, which is not always what was typed
	nwi_said told;
};

nwi_nicked nwiBotNick(string sender, string said) {
	nwi_nicked out;
	out.nick = nwiNickFrom(said, nwiNickCommand());
	// SOMEBODY ELSE'S NAME IS REFUSED AND NOTHING IS STORED. `nick` still
	// holds what they asked for, because that is what the refusal has to quote
	// back, and `changed` stays false -- which is now a thing worth reading,
	// where before it was set on every call.
	//
	// The host's own box on the console is not checked, deliberately: they are
	// the one reading the names out, and the roster row shows them the KoL name
	// beside the nickname. See nwiNickTaken().
	if (nwiNickTaken(out.nick, sender, nwiNickTakenNames())) {
		out.told = nwiSayTo(sender,
			nwiFill(nwiSayNickTaken(), "nickname", out.nick));
		return out;
	}
	// LAST ONE WINS. nwiSetNickname() rebuilds the map, so this overwrites
	// whatever the host typed on the console and the host typing on the
	// console overwrites this. Neither outranks the other.
	nwiSetNickname(sender, out.nick);
	out.changed = true;
	out.told = nwiSayTo(sender, out.nick == ""
		? nwiSayNickCleared()
		: nwiFill(nwiSayNickSet(), "nickname", out.nick));
	return out;
}

void nwiBotShelf(string sender) {
	nwi_prize [item] shelf = nwiShelf();
	if (count(shelf) == 0) {
		nwiSayTo(sender, nwiSayShelfNotUp());
		return;
	}
	nwiMailShelf(sender, shelf);
}

void nwiChat(string sender, string message, string channel) {
	// THE HOST'S OWN LINES FIRST, because every guard below throws them away:
	// the stage test returns when no game is running, and the sender test
	// returns on the host's own name. Rotating the proclamation has to happen
	// when they are chatting about nothing in particular as much as when a
	// game is on, so it cannot sit behind either.
	//
	// EVERY WAY THE HOST SPEAKS ARRIVES HERE. submitnewchat.php from the relay
	// browser goes ChatSender.sendMessage -> ChatPoller.handleNewChat ->
	// ChatManager.processMessages -> processMessage -> processCommand ->
	// invokeChatScript, and mafia's own chat window and the CLI reach
	// processMessages the same way. processMessage has no self-filter for a
	// public channel, so the host's own lines are handed over like anybody
	// else's -- which includes the announcements this script makes, since the
	// console posts those to submitnewchat.php as well. One hook covers the
	// lot, and nothing has to intercept a send: a relay override cannot
	// anyway, because RelayRequest.run() answers a chat request and returns
	// before it ever considers an override.
	nwiProclaimTurn(sender);

	// Cheapest tests first, and in this order: the common case by a long way
	// is a channel message during no game at all, and it must cost two
	// preference reads -- the rotation's own switch, read above, and this one.
	string stage = nwiPhase();
	if (stage == "idle" || stage == "done") return;
	// PRIVATE MESSAGES ONLY. KoLmafia hands a chatbot script PMs with an empty
	// channel, and gives it /clan and /talkie as well -- the game is announced
	// in those, so reading them as picks would enter the host in their own
	// game.
	if (channel != "") return;
	if (sender == "" || sender.to_lower_case() == my_name().to_lower_case()) return;
	if (nwiGameId() == "") return;

	// A COMMAND IS NEITHER A SIGNUP NOR A PICK, so it is read before both.
	// Every other private message in this game is one or the other -- there is
	// no keyword for either -- so "!shelf" arriving during signups would
	// otherwise enter somebody on the strength of a question, and during the
	// picks would be tried as an item name and refused.
	string asked = message;
	while (asked.starts_with(" ")) asked = asked.substring(1);
	// OFF MEANS IT IS NOT A COMMAND, exactly as the tick below means it for
	// !nick: the message falls through and is read as a signup or a pick like
	// any other, rather than being answered with a refusal. A host who does not
	// want their Display Case mailed out clears the tick and nothing in the
	// game mentions the command again -- nwiPicksOpen() reads the same setting
	// before it offers it.
	if (nwiShelfCommandOn()
		&& asked.to_lower_case().starts_with(nwiShelfCommand().to_lower_case())) {
		nwiBotShelf(sender);
		return;
	}
	// OFF MEANS IT IS NOT A COMMAND, rather than a command that refuses. With
	// the tick clear the message falls through and is read as a signup or a
	// pick like any other, which is what "!nick Birdy" did before this
	// existed.
	if (nwiNickCommandOn()
		&& asked.to_lower_case().starts_with(nwiNickCommand().to_lower_case())) {
		nwiBotNick(sender, asked);
		return;
	}

	// ONE READ OF THE RECORD FROM HERE DOWN. Everything below asks the same
	// file the same question: nwiIsPlayer() reads it, nwiEwi() reads it again,
	// and in signups nwiPlayerCount() reads it a third time -- on KoLmafia's
	// chat thread, once per private message, with fifty people answering at
	// once. The reads above this line stay as they are, because the common
	// case by a long way is a message with no game running at all and that
	// must stay at one preference read.
	string [string] rows = nwiRead();

	if (stage == "signups") {
		int cap = nwiPlayerCap();
		// A cap turns away the player who was too slow, and says nothing,
		// because the host is the one who should decide how that is put. The
		// console shows them as turned away.
		if (cap > 0 && nwiPlayerCount(rows) >= cap
			&& !nwiIsPlayerIn(rows, sender)) {
			nwiWrite("turnedaway:" + sender.to_lower_case(), sender);
			return;
		}
		nwiBotSignup(sender, message);
		return;
	}

	// From here on the stage is closed, shelf, picks, tally or prizes.
	if (nwiIsPlayerIn(rows, sender)) {
		// A player talking after the picks are closed is talking, not picking.
		if (stage == "tally" || stage == "prizes") return;
		// WHICH GAME IT IS decides what a message from a player is: one item
		// in Nobody Wants It, a ranked list in Everybody Wins It. Off the
		// record and not the preference -- see nwiEwi() in nwi_game.ash.
		if (nwiEwi(rows)) nwiBotList(sender, message);
		else nwiBotPick(sender, message);
		return;
	}

	// Not a player. The one thing this can be is somebody taking a spot a kick
	// left open -- "First 2 PMs not signed up get the open spots" -- and only
	// while picks are actually open.
	if (stage == "picks") nwiBotLateJoin(sender, message);
}

// --- Catching up with a shelf that arrived late ------------------------------------
//
// Called by the console the moment the shelf is read, not by the chat handler:
// it walks every held pick, and walking them on the poller's thread is exactly
// what this file exists to avoid.
//
// Returns how many were matched, so the console can say so.

record nwi_rematch {
	int matched;
	int stillHeld;
};

nwi_rematch nwiRematchPicks() {
	nwi_rematch out;
	nwi_prize [item] shelf = nwiShelf();
	if (count(shelf) == 0) return out;
	nwi_player [string] players = nwiPlayers();

	foreach key, pick in nwiPicks() {
		if (pick.item > 0) continue;
		if (!(players contains key) || players[key].state != "in") continue;
		string who = players[key].name;
		nwi_match got = nwiMatch(pick.said, shelf);
		if (got.what == $item[none]) {
			out.stillHeld = out.stillHeld + 1;
			// ONE REJECTION PER MESSAGE, and only to somebody owed one. A
			// pick sent while the shelf was still being stocked was answered
			// with "I'll check it when the shelf is up" -- that is `held`, and
			// this is the promise being kept. Everything else here is either a
			// message that has already been rejected once, or one nobody was
			// ever told anything about, and the host re-reads the shelf every
			// time they add a prize: without this test both would be rejected
			// again on every refresh.
			if (pick.state == "held") {
				nwiSayTo(who, nwiPickRefusal(got, count(shelf)));
				nwiSetPick(who, $item[none], pick.said, "");
			}
			continue;
		}
		nwiSetPick(who, got.what, pick.said, "");
		out.matched = out.matched + 1;
		nwiSayTo(who, nwiFill(nwiSayPickTaken(), "item", nwiItemName(got.what)));
	}
	return out;
}

// THE SAME PROMISE, KEPT FOR A RANKED LIST. A list sent while the case was
// still being stocked was answered with "I'll check it when the shelf is up",
// and this is where that is honoured.
//
// ALL OR NOTHING, exactly as a list arriving live is -- nwiReadList() refuses
// the whole thing over one bad entry, and a list rematched against a shelf
// that still does not hold one of its entries is in the same position. The
// difference is only that this one has already been waiting.
nwi_rematch nwiRematchLists() {
	nwi_rematch out;
	nwi_prize [item] shelf = nwiShelf();
	if (count(shelf) == 0) return out;
	nwi_player [string] players = nwiPlayers();

	foreach key, list in nwiLists() {
		if (count(nwiListItems(list)) > 0) continue;
		if (!(players contains key) || players[key].state != "in") continue;
		string who = players[key].name;
		nwi_listread got = nwiReadList(list.said, shelf);
		if (!got.ok) {
			out.stillHeld = out.stillHeld + 1;
			// ONE REJECTION PER MESSAGE, AND ONLY TO SOMEBODY OWED ONE, which
			// is nwiRematchPicks()'s rule and matters for its reason: the host
			// re-reads the shelf every time they add a prize, and without this
			// test every unreadable message would be rejected again on each
			// refresh.
			if (list.state == "held") {
				int [int] none;
				string why;
				if (got.failed == "") {
					why = nwiPickRefusal(got.near, count(shelf));
				} else if (count(got.bad) > 1) {
					why = nwiListRefusalMany(got.bad);
				} else {
					why = nwiListRefusal(got.near, count(shelf), got.failed);
				}
				nwiSayTo(who, why);
				nwiSetList(who, none, list.said, "");
			}
			continue;
		}
		nwiSetList(who, got.ids, list.said, "");
		out.matched = out.matched + 1;
		nwiSayTo(who, nwiFill(nwiSayEwiTakenList(), "items", got.named));
	}
	return out;
}

// The one the console calls, either way. Which game it is comes off the
// record -- see nwiEwi() in nwi_game.ash.
nwi_rematch nwiRematch() {
	return nwiEwi() ? nwiRematchLists() : nwiRematchPicks();
}
