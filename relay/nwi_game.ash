// nwi_game.ash -- what stage the game is in, who is in it, and what they picked.
//
// ONE APPEND-ONLY FILE PER GAME, under data/, named for the moment it started.
// Every write is one `key<tab>value` line appended; every read is file_to_map,
// which lets a later line for a key win. That is what makes a changed pick
// free -- the second one is simply a later line -- and it is also the only
// shape that is safe to write to while something else may be reading, because
// map_to_file TRUNCATES its target the moment it opens it. A record that
// briefly empties itself is a record that can lose a game.
//
// The stage lives in a preference rather than in the file, because it is the
// one thing the chatbot handler reads on every single message and a preference
// read costs nothing.
//
// WHAT A PM MEANS DEPENDS ENTIRELY ON THE STAGE, which is why the stage is a
// first-class thing here and why nothing advances it on its own:
//
//   signups  a PM is somebody joining, whatever it says. Players write
//            "please sign me up", "sign me up... but im ambien" and "we who
//            are about to rob the museum salute you!", so there is no keyword
//            to look for and looking for one would turn players away. What
//            they wrote is KEPT, because the host is the one who decides
//            whether a message was a signup at all -- a PM that had nothing
//            to do with the game reads as a signup here, and the only way the
//            host can tell is to see it and take the name off.
//   closed   the roster is being read out and the host is stocking the shelf.
//   shelf    the shelf has been read. Picks are not open yet.
//   picks    a PM is a pick -- or, from somebody not signed up, a bid for a
//            spot left by a kick.
//   tally    picks are closed and the winners are worked out.
//   prizes   winners announced, prizes going out one at a time.
//
// A pick that arrives before the shelf is up is HELD, not refused: people read
// "PM me the name of an item" and send one while the host is still stocking,
// and throwing that away would cost them the game for being quick.

import <nwi_prefs.ash>

// --- Where it is kept -------------------------------------------------------

string NWI_PHASE_PREF = "nwiPhase";
string NWI_GAME_PREF = "nwiGameId";

// Not a tab and not a newline, since those are the file's own structure, and
// not a character KoL allows in a player name.
string NWI_SEP = "|";

string nwiPhase() {
	string at = get_property(NWI_PHASE_PREF);
	return at == "" ? "idle" : at;
}

string nwiGameId() {
	return get_property(NWI_GAME_PREF);
}

string nwiGameFile(string id) {
	return "nwi_game_" + id + ".txt";
}

string nwiGameFile() {
	return nwiGameFile(nwiGameId());
}

// --- Writing ----------------------------------------------------------------

// One line, appended. Everything that changes the game goes through here, so
// there is one place that knows the file's shape and one place that strips
// what would break it.
// A CARRIAGE RETURN ENDS A LINE TOO, which this did not know and which is the
// whole of the bug it used to have.
//
// The record is one key, a tab, a value, a newline -- so a tab or a newline in
// either half was already dropped. KoLmafia reads it back with file_to_map(),
// which goes through FileUtilities.readData() and a BufferedReader, and
// readLine() ends a line on "\r" as readily as on "\n". So a lone carriage
// return in a VALUE did not make an odd-looking row, it made TWO rows, and the
// second one was whatever came after it.
//
// Measured rather than reasoned about. Three lines written, one of them
// carrying "hi\rphase<tab>done", and file_to_map handed back FOUR rows:
//
//     [phase] = [done|1|]          <- nobody wrote this
//     [pick:attacker] = [0|hi]
//
// That is any key at all -- `phase`, `sent:somebody`, `shelf:1:308` -- written
// into the game record by whoever typed the value, and file_to_map keeps the
// LAST value for a repeated key.
//
// Nothing can reach here with one today: nwiSaidClean() takes a player's words
// at the door and a carriage return is not on its allow list. This is the
// second lock, on the writer itself, because the door is a thing somebody has
// to remember and this is not -- the next nwiWrite() call added to this file
// is safe without its author knowing any of the above.
string nwiRecordSafe(string text) {
	return text.replace_string("\t", " ").replace_string("\n", " ")
		.replace_string("\r", " ");
}

void nwiWrite(string key, string value) {
	string id = nwiGameId();
	if (id == "") return;
	buffer line;
	line.append(nwiRecordSafe(key));
	line.append("\t");
	line.append(nwiRecordSafe(value));
	line.append("\n");
	append_buffer_to_file(line, "data/" + nwiGameFile(id));
}

// Any game's record, not only the one running. `nwi results` reads games that
// finished weeks ago; everything that folds a record takes these rows.
string [string] nwiReadGame(string id) {
	string [string] rows;
	if (id == "") return rows;
	file_to_map(nwiGameFile(id), rows);
	return rows;
}

string [string] nwiRead() {
	return nwiReadGame(nwiGameId());
}

// --- Which of the two games this is -----------------------------------------
//
// OFF THE RECORD AND NOT OFF THE PREFERENCE. nwiStart() wrote `mode` when the
// game opened; nwiMode() is never asked again while one is running. See
// nwiMode() in nwi_prefs.ash.
//
// A RECORD WITH NO `mode` ROW IS NOBODY WANTS IT, which is what every game
// recorded before this feature existed is -- so the fifty-odd files already on
// disk read correctly, and so does a game opened by a console that was sitting
// open across the update.
boolean nwiEwi(string [string] rows) {
	return (rows contains "mode") && rows["mode"] == "ewi";
}

boolean nwiEwi() {
	return nwiEwi(nwiRead());
}

// --- Channel lines nothing could say at the time -------------------------------
//
// A CHANNEL LINE CAN ONLY BE POSTED BY THE BROWSER. KoLmafia refuses
// submitnewchat.php from a script, so every announcement is built in ASH and
// handed to the console, which posts it -- see nwi_said.toPage in nwi_chat.ash
// and sayThem() in nwi_relay.js.
//
// That works for a move the console asked for, because the grafs ride back in
// the answer. It does not work for a move the CHATBOT made: nothing asked the
// chatbot for a response, so there is nowhere for a graf to ride. The late-join
// announcement was written, shipped and never once said for exactly that
// reason -- nwiSayIn() built the graf, handed it back, and nwiChat() dropped
// it on the floor. The guard meant to catch that asked whether a line had been
// BUILT, which it had; and in a dry run it looked right, because a dry run
// prints the graf itself.
//
// So a graf with no page to carry it is parked here, in the record, and the
// console says it on its next poll. The record is already the thing both sides
// share and it already survives a restart, which a queue in memory would not.
//
// ONE ATTEMPT EACH, NEVER A RETRY LOOP. The console clears a parked graf when
// it takes it, whether or not KoL accepted it, and shows a refusal on the page
// the way it already does for a line a move handed over. Retrying would mean a
// line KoL is refusing -- the day's chat cap, most likely -- going back at it
// every three seconds for the rest of the game.
string [int] nwiParked(string [string] rows) {
	string [int] out;
	foreach key, value in rows {
		if (!key.starts_with("park:")) continue;
		// Cleared once the console has taken it, the same way an empty value
		// means a withdrawn pick in nwiPicks().
		if (value == "") continue;
		out[key.substring(5).to_int()] = value;
	}
	return out;
}

string [int] nwiParked() {
	return nwiParked(nwiRead());
}

// Counting cleared rows too, so an id is never reused: the console clears
// "everything up to N", which only means anything while ids rise.
void nwiParkGraf(string graf) {
	if (graf == "") return;
	int next = 0;
	foreach key, value in nwiRead() {
		if (!key.starts_with("park:")) continue;
		int n = key.substring(5).to_int();
		if (n >= next) next = n + 1;
	}
	nwiWrite("park:" + next, graf);
}

// Everything the console reports taking, cleared in one write each. Cleared
// rather than removed, because the record is append-only.
void nwiUnparkUpto(int highest) {
	foreach n, graf in nwiParked() {
		if (n <= highest) nwiWrite("park:" + n, "");
	}
}

// --- The index of games ------------------------------------------------------
//
// AN INDEX IS THE ONLY WAY TO FIND A PAST GAME. ASH cannot list a directory:
// the library has file_to_map, file_to_array, file_to_buffer and the two
// writers, and nothing at all that enumerates. So a game whose id was never
// written down here is a game no script can ever open again, however complete
// its own record is.
//
// APPENDED, NEVER REWRITTEN, for the reason this file's header gives about the
// record: map_to_file truncates its target the moment it opens it, so rewriting
// an index is a way to lose every game at once.
//
// It holds ids and nothing else. A summary line would be a second copy of facts
// that are already in the game's own file, and the two would drift.
string NWI_INDEX = "nwi_games.txt";

void nwiIndexGame(string id) {
	if (id == "") return;
	buffer line;
	line.append(id);
	line.append("\n");
	append_buffer_to_file(line, "data/" + NWI_INDEX);
}

// Oldest first, which is the order they were played and the order they were
// written. A repeated id is folded out rather than shown twice: an append-only
// file that somebody edited, or a game opened twice through some path nobody
// has thought of yet, should not become two games.
string [int] nwiGameIds() {
	string [int] out;
	boolean [string] seen;
	foreach i, raw in file_to_array(NWI_INDEX) {
		string id = nwiTrim(raw);
		if (id == "") continue;
		if (seen contains id) continue;
		seen[id] = true;
		out[count(out)] = id;
	}
	return out;
}

// --- Players ----------------------------------------------------------------
//
// Keyed by the lower-cased name, because that is what arrives on a PM and what
// a later line has to overwrite; the name as KoL spells it is kept in the
// value so the roster can be read back the way people wrote it.

// `state` has three values and they are three different things. `kicked` is
// the inactivity kick, which opens a spot for somebody else to take. `removed`
// is the host saying this was never a signup -- it opens nothing, and it
// STICKS: nothing the player sends afterwards puts them back (see nwiJoin).
//
// `said` is the message that signed them up, kept because the host is the one
// interpreting it. There is no keyword, so a PM about anything at all enters
// somebody into the game, and the host can only undo that if they can see what
// it was.
record nwi_player {
	string name;       // as KoL spells it
	string state;      // in | kicked | removed
	int joined;        // epoch seconds
	string said;       // the private message that put them in
};

// An item's name as a person reads it.
//
// KoLmafia's items.txt STORES HTML ENTITIES, because that is how KoL's own
// pages carry them: item 9843 is `&quot;Remember the Trees&quot; Shirt` and 45
// items are like it. So to_string() hands back the encoded form, and without
// this it reaches the console, the confirmation a player gets for their pick,
// the winners line and the kmail the shelf is sent in -- all of which are read
// by people, none of whom type `&quot;`.
//
// nwiNormal() decodes too, so matching compares what a player can see rather
// than what KoL's markup says.
string nwiItemName(item what) {
	return what.to_string().entity_decode();
}

// A PRIZE'S NAME WHEN THERE MAY NOT BE ONE.
//
// A game's record keeps item IDS, which is right: an id means the same thing
// to every KoLmafia that reads the record back. An item does not -- a prize
// newer than the KoLmafia reading it is $item[none], and nwiItemName() of that
// is the word "none".
//
// Which would be read out loud. The winners line is built from the tally, so
// an unresolvable prize announced the host saying somebody had won "none" in
// the channel. Said as "item #12404" instead: wrong-looking, which it is, and
// nobody is told they won nothing.
string nwiPrizeNameOf(int id) {
	item what = id.to_item();
	return what == $item[none] ? "item #" + id : nwiItemName(what);
}

string nwiKey(string player) {
	return "player:" + player.to_lower_case();
}

string nwiPickKey(string player) {
	return "pick:" + player.to_lower_case();
}

// UP HERE WITH THE OTHER TWO KEYS and not down with the rest of the ranked
// list, which is where it was first written. ASH resolves a call against what
// it has already read, and nwiKick() and nwiRemove() -- a hundred lines below
// this and four hundred above the list section -- both clear a player's list
// along with their pick. The whole file would not compile, which the
// repository's own gate cannot see (it checks that a name exists SOMEWHERE)
// and a relay script that will not compile is served as a one-byte 404 with no
// error anywhere. Measured 2026-12-13, by running the tests headless.
string nwiListKey(string player) {
	return "list:" + player.to_lower_case();
}

nwi_player nwiPlayerFrom(string value) {
	nwi_player out;
	string [int] bits = value.split_string("\\" + NWI_SEP);
	if (count(bits) > 0) out.name = bits[0];
	if (count(bits) > 1) out.state = bits[1];
	if (count(bits) > 2 && bits[2].is_integer()) out.joined = bits[2].to_int();
	// LAST, so that a record written before this field existed still reads --
	// and the count guard is what makes that true rather than hopeful.
	if (count(bits) > 3) out.said = bits[3];
	return out;
}

string nwiPlayerTo(nwi_player who) {
	return who.name + NWI_SEP + who.state + NWI_SEP + who.joined
		+ NWI_SEP + who.said.replace_string(NWI_SEP, " ");
}

// Everyone who has ever been in this game, kicked ones included -- a kick is a
// state rather than a deletion, so the record still says who was there and the
// console can show it.
// THE ROWS ARE A PARAMETER so that a game which is not the current one can be
// folded the same way. `nwi results` reads games that finished weeks ago, and
// the alternative -- a second reader that works out players and picks and
// winners for itself -- would be a second copy of the only rule in the game.
//
// The no-argument version is what every existing caller uses and means exactly
// what it did: fold the game that is running.
nwi_player [string] nwiPlayers(string [string] rows) {
	nwi_player [string] out;
	foreach key, value in rows {
		if (!key.starts_with("player:")) continue;
		out[key.substring(7)] = nwiPlayerFrom(value);
	}
	return out;
}

nwi_player [string] nwiPlayers() {
	return nwiPlayers(nwiRead());
}

boolean nwiIsPlayerIn(string [string] rows, string player) {
	nwi_player [string] all = nwiPlayers(rows);
	string key = player.to_lower_case();
	return (all contains key) && all[key].state == "in";
}

boolean nwiIsPlayer(string player) {
	return nwiIsPlayerIn(nwiRead(), player);
}

// Returns false when they did not join, so the caller knows whether to say
// "Confirmed". Saying it twice to somebody who sent two messages is worse than
// saying nothing: it reads as a second entry.
//
// A REMOVAL STICKS, and this is the line that makes it stick. Signups have no
// keyword, so every PM is a signup -- which means the host removing a name
// would last exactly until that person said anything else, and they would be
// back in the game with nobody told. A host pressing Remove is a decision, not
// a filter, so it survives whatever arrives afterwards.
boolean nwiJoin(string player, string said) {
	nwi_player [string] all = nwiPlayers();
	string key = player.to_lower_case();
	if (all contains key) {
		if (all[key].state == "in") return false;
		if (all[key].state == "removed") return false;
		// AND A KICKED PLAYER CANNOT LET THEMSELVES BACK IN. The line that
		// goes out when somebody is kicked says "First PM NOT SIGNED UP gets
		// the open spot", so the one player the spot is not for is the one who
		// lost it.
		//
		// It also used to corrupt the count for the rest of the night. A
		// rejoin moved nwiOpenSpots() twice -- the kicked tally fell by one as
		// their state changed, and nwiBotLateJoin() then added one to
		// spots:filled -- and `filled` never comes back down, so every later
		// kick announced a spot no PM could take. Silently.
		//
		// The host can still put them back: nwiSetInGame() goes through
		// nwiRestore(), which is a decision rather than a message.
		if (all[key].state == "kicked") return false;
	}
	nwi_player who;
	who.name = player;
	who.state = "in";
	who.joined = now_to_int() / 1000;
	who.said = said;
	nwiWrite(nwiKey(player), nwiPlayerTo(who));
	return true;
}

void nwiKick(string player) {
	nwi_player [string] all = nwiPlayers();
	string key = player.to_lower_case();
	if (!(all contains key)) return;
	nwi_player who = all[key];
	who.state = "kicked";
	nwiWrite(nwiKey(player), nwiPlayerTo(who));
	// Their pick goes with them. A kicked player's choice must not keep an
	// item out of somebody else's hands -- the whole reason for the kick is
	// that they never sent one, but a late arrival could have.
	//
	// BOTH ROWS, because only one of them is ever written and this does not
	// know which game it is in. Clearing the one that was never there writes
	// an empty row nothing reads, which is cheaper than asking.
	nwiWrite(nwiPickKey(player), "");
	nwiWrite(nwiListKey(player), "");
}

// Putting somebody back, which is the other half of a tick rather than a
// button.
//
// A REMOVAL USED TO BE FINAL, and the comment on nwiJoin() still says why
// nothing a player SENDS can undo one: a removal that lasted until that person
// said anything else would be a filter rather than a decision. That is
// unchanged. This is the host changing their own mind, which is a different
// thing entirely and the only way back in.
//
// Their pick does not come back with them. nwiRemove() withdrew it so that a
// name out of the game could not hold an item out of somebody's hands, and
// there is no honest way to know they still want it -- if they do, they can
// send it again.
void nwiRestore(string player) {
	nwi_player [string] all = nwiPlayers();
	string key = player.to_lower_case();
	if (!(all contains key)) return;
	nwi_player who = all[key];
	who.state = "in";
	nwiWrite(nwiKey(player), nwiPlayerTo(who));
}

// The host saying this was never a signup. NOT A KICK, and the difference is
// what each one does next: a kick opens the spot it leaves, because the player
// was in the game and stopped answering, and the line that goes out invites
// somebody to take it. A removal opens nothing -- nwiOpenSpots() counts only
// the kicked -- because there was no player, only a message the script read as
// one. Nothing is said anywhere: how a mistaken entry is explained, if it is
// explained at all, is the host's to put.
void nwiRemove(string player) {
	nwi_player [string] all = nwiPlayers();
	string key = player.to_lower_case();
	if (!(all contains key)) return;
	nwi_player who = all[key];
	who.state = "removed";
	nwiWrite(nwiKey(player), nwiPlayerTo(who));
	// Same reason a kick withdraws one: a name that is not in the game must
	// not be holding an item out of somebody else's hands. Both rows, for the
	// reason nwiKick() gives.
	nwiWrite(nwiPickKey(player), "");
	nwiWrite(nwiListKey(player), "");
}

// THE ROWS-TAKING HALF, which every one of these now has, for the reason
// nwiStateJson() gives: one answer should describe one moment. The no-argument
// version is for a caller with nothing else to do; a caller already holding the
// rows passes them, and gets numbers that agree with the roster beside them.
int nwiPlayerCount(string [string] rows) {
	int n = 0;
	foreach key, who in nwiPlayers(rows) if (who.state == "in") n = n + 1;
	return n;
}

int nwiPlayerCount() {
	return nwiPlayerCount(nwiRead());
}

// How many spots a kick has left open, which is what decides whether a PM from
// somebody not signed up is a late entry or just chatter. The host's wording:
// "First 2 PMs not signed up get the open spots."
int nwiOpenSpots(string [string] rows) {
	int kicked = 0;
	int joinedSince = 0;
	foreach key, value in rows {
		if (key == "spots:filled" && value.is_integer()) joinedSince = value.to_int();
	}
	foreach key, who in nwiPlayers(rows) if (who.state == "kicked") kicked = kicked + 1;
	int open = kicked - joinedSince;
	return open < 0 ? 0 : open;
}

int nwiOpenSpots() {
	return nwiOpenSpots(nwiRead());
}

void nwiFillSpot() {
	int filled = 0;
	foreach key, value in nwiRead() {
		if (key == "spots:filled" && value.is_integer()) filled = value.to_int();
	}
	nwiWrite("spots:filled", (filled + 1).to_string());
}

// --- Picks ------------------------------------------------------------------
//
// `item` is 0 while a pick is unread, and the record is kept anyway: there is
// no keyword for a pick, so anything a player types in the window is tried as
// one, and what the matcher could not read is exactly where the host's own
// reading is wanted. Those words appear nowhere else.
//
// `state` IS ABOUT WHAT THE PLAYER IS OWED, and there are only two answers:
//
//   held   they sent it while the shelf was still being stocked and were told
//          "I'll check your pick against it when it is". That is a promise,
//          and nwiRematch is where it is kept.
//   ""     nothing is owed. Either the pick matched, or the shelf has already
//          rejected it once, or nobody was ever told anything about it -- a
//          second message during signups, when nobody has been asked to
//          choose yet. The host re-reads the shelf every time they add a
//          prize, so anything not `held` must not be answered again.
//
// `said` is always what they actually wrote, so an unread pick can be matched
// later and a wrong match can be explained.

record nwi_pick {
	int item;
	string said;
	int at;
	string state;      // held = owed an answer | "" = owed nothing
};

nwi_pick nwiPickFrom(string value) {
	nwi_pick out;
	string [int] bits = value.split_string("\\" + NWI_SEP);
	if (count(bits) > 0 && bits[0].is_integer()) out.item = bits[0].to_int();
	if (count(bits) > 1) out.said = bits[1];
	if (count(bits) > 2 && bits[2].is_integer()) out.at = bits[2].to_int();
	if (count(bits) > 3) out.state = bits[3];
	return out;
}

string nwiPickTo(nwi_pick pick) {
	return pick.item + NWI_SEP + pick.said + NWI_SEP + pick.at
		+ NWI_SEP + pick.state;
}

nwi_pick [string] nwiPicks(string [string] rows) {
	nwi_pick [string] out;
	foreach key, value in rows {
		if (!key.starts_with("pick:")) continue;
		// An empty value is a pick withdrawn -- see nwiKick.
		if (value == "") continue;
		out[key.substring(5)] = nwiPickFrom(value);
	}
	return out;
}

nwi_pick [string] nwiPicks() {
	return nwiPicks(nwiRead());
}

// A HELD PICK IS STORED AS ZERO, not as $item[none]. ASH's $item[none] is
// item -1, so handing it straight to to_int() writes -1 into the record and
// every "is this held?" test written as `== 0` quietly answers no. The whole
// held-pick path failed that way the first time it was run end to end: a pick
// sent before the shelf was up was recorded as a pick for nothing at all, the
// player was never chased for a selection, and the rematch skipped them.
void nwiSetPick(string player, item what, string said, string state) {
	nwi_pick pick;
	pick.item = what == $item[none] ? 0 : what.to_int();
	pick.said = said.replace_string(NWI_SEP, " ");
	pick.at = now_to_int() / 1000;
	pick.state = state;
	nwiWrite(nwiPickKey(player), nwiPickTo(pick));
}

// Whether they already have a pick the shelf could read.
//
// A MESSAGE THE MATCHER CANNOT READ MUST NOT OVERWRITE ONE IT COULD. Picks and
// chatter arrive in the same window from the same people -- "oh my plox. you
// said turkey! rule breaker!" came in from somebody who had already chosen --
// and recording that over their choice would take a prize off them for
// talking. So an unreadable message is kept only when there is nothing of
// theirs to lose.
boolean nwiHasPick(string player) {
	nwi_pick [string] picks = nwiPicks();
	string key = player.to_lower_case();
	return (picks contains key) && picks[key].item > 0;
}

// --- A ranked list, which is Everybody Wins It's pick ------------------------
//
// `list:<slug>` AND NOT `pick:<slug>`, which is the one decision in this
// feature that everything else rests on. nwiPicks(), nwiTally(), nwi results
// and all three views of the history page fold `pick:` rows, and every one of
// them reads them under Nobody Wants It's rule -- one pick each, two pickers
// and nobody gets it. An Everybody Wins It record read that way would hand out
// prizes by the wrong rule, so it is a row those readers cannot see at all.
//
// `ids` is the item ids, comma-joined, IN RANK ORDER, which is the whole of
// what makes this a ranked list rather than a set. Comma-joined into one field
// rather than a map in the record, because every other record in this file is
// flat and a splitter beside it costs less than being the exception.
//
// `said` and `state` are the pick record's, field for field and for its
// reasons: the host reads what somebody wrote better than the matcher does,
// and a list sent before the shelf is stocked is owed an answer once it is
// (see nwiRematch).
record nwi_list {
	string ids;        // item ids, comma-joined, best first
	string said;       // what they actually wrote
	int at;
	string state;      // held = owed an answer | "" = owed nothing
};

nwi_list nwiListFrom(string value) {
	nwi_list out;
	string [int] bits = value.split_string("\\" + NWI_SEP);
	if (count(bits) > 0) out.ids = bits[0];
	if (count(bits) > 1) out.said = bits[1];
	if (count(bits) > 2 && bits[2].is_integer()) out.at = bits[2].to_int();
	if (count(bits) > 3) out.state = bits[3];
	return out;
}

string nwiListTo(nwi_list list) {
	return list.ids + NWI_SEP + list.said + NWI_SEP + list.at
		+ NWI_SEP + list.state;
}

// The ids, in order, as numbers. Anything that is not a number is dropped
// rather than answered with a zero: `0` is this file's own word for "held, no
// item" (see nwiSetPick) and a stray one in a ranked list would be a rank
// nobody can win.
int [int] nwiListItems(nwi_list list) {
	int [int] out;
	if (list.ids == "") return out;
	int n = 0;
	foreach i, bit in list.ids.split_string(",") {
		if (!bit.is_integer()) continue;
		int id = bit.to_int();
		if (id <= 0) continue;
		out[n] = id;
		n = n + 1;
	}
	return out;
}

nwi_list [string] nwiLists(string [string] rows) {
	nwi_list [string] out;
	foreach key, value in rows {
		if (!key.starts_with("list:")) continue;
		// An empty value is a list withdrawn -- see nwiKick.
		if (value == "") continue;
		out[key.substring(5)] = nwiListFrom(value);
	}
	return out;
}

nwi_list [string] nwiLists() {
	return nwiLists(nwiRead());
}

void nwiSetList(string player, int [int] ids, string said, string state) {
	nwi_list list;
	string joined = "";
	foreach i, id in ids {
		if (joined != "") joined = joined + ",";
		joined = joined + id;
	}
	list.ids = joined;
	list.said = said.replace_string(NWI_SEP, " ");
	list.at = now_to_int() / 1000;
	list.state = state;
	nwiWrite(nwiListKey(player), nwiListTo(list));
}

// Whether they already have a list the shelf could read.
//
// nwiHasPick()'s rule, for nwiHasPick()'s reason: a message the matcher cannot
// read must not overwrite one it could. It matters more here, not less -- a
// list is five choices rather than one, and losing all five to a typo in a
// sixth is a worse evening than losing a pick.
boolean nwiHasList(string player) {
	nwi_list [string] lists = nwiLists();
	string key = player.to_lower_case();
	return (lists contains key) && count(nwiListItems(lists[key])) > 0;
}

// WHETHER ANYTHING OF THEIRS IS STANDING AS THEIR LIST, read or not -- the
// question the held window has to ask, where nwiHasList() is the question
// every other window asks.
//
// THE DIFFERENCE IS THE ONE THAT COST A RANKING. Before the case is stocked
// there is nothing to match against, so a list is kept with no ids and
// nwiHasList() is false of it -- which let the next thing the player said
// overwrite it. "cocoa of youth, Hodgman's blanket, pail" and then "how long
// till it's up?" left the question standing as their list, and when the shelf
// arrived they were refused for asking it. COwliCK, 2026-12-13: the first one
// held is the one kept; somebody who really has changed their mind resends
// once the shelf is up, which is the window where a replacement is answered.
boolean nwiHasListSaid(string player) {
	nwi_list [string] lists = nwiLists();
	string key = player.to_lower_case();
	return (lists contains key) && lists[key].said != "";
}
// --- Reading a list back ---------------------------------------------------------

// A STORED LIST AS THE PLAYER READS IT: the prize names, in rank order,
// comma-joined.
//
// ONE RENDERER, because there are now four places that need these words --
// the echo when a list is taken, the sentence that says an old list still
// stands, the roster column and `nwi status` -- and a list said back in two
// different orders is worse than a list not said back at all.
//
// nwiPrizeNameOf(), NOT nwiItemName(): a prize newer than the KoLmafia doing
// the reading is $item[none], whose name is the word "none", and a player
// told their first choice is "none" has been told they are getting nothing.
// See nwiPrizeNameOf() in nwi_game.ash for the day that happened.
string nwiEwiListNames(nwi_list list) {
	string out = "";
	foreach i, id in nwiListItems(list) {
		if (out != "") out = out + ", ";
		out = out + nwiPrizeNameOf(id);
	}
	return out;
}

// The same, for a player who may have no list at all -- "" when they have
// nothing, which is what every caller wants to test anyway.
string nwiEwiListNamesOf(string [string] rows, string player) {
	nwi_list [string] lists = nwiLists(rows);
	string key = player.to_lower_case();
	if (!(lists contains key)) return "";
	return nwiEwiListNames(lists[key]);
}

// --- Has this player chosen? ------------------------------------------------
//
// THE ONE QUESTION BOTH GAMES ASK, in the one place both games can be asked
// it. The nudge, the inactivity kick and the console's "still to choose" box
// all want it, and all three of them asked `picks contains key && item > 0`
// directly -- which in an Everybody Wins It game is a question about a row
// that game never writes, so every player would have looked like a straggler
// for ever.
//
// Takes the picks and lists already read rather than reading them per player:
// every caller is inside a loop over the roster.
boolean nwiChoseFrom(nwi_pick [string] picks, nwi_list [string] lists,
	boolean ewi, string key) {
	if (ewi) {
		return (lists contains key) && count(nwiListItems(lists[key])) > 0;
	}
	return (picks contains key) && picks[key].item > 0;
}

// --- The tally --------------------------------------------------------------
//
// THE WHOLE GAME, in one rule: an item exactly one person picked goes to that
// person, an item two or more picked goes to nobody. Both halves are wanted --
// the winners to send prizes to, and the collisions because that is what the
// host's story is made of, one paragraph per group who went for the same thing.
//
// Only players still in count. A kicked player's pick was withdrawn when they
// were kicked, but reading the state here as well means a record edited by
// hand cannot hand a prize to somebody who is not playing.

record nwi_tally {
	string [int] winners;         // player names, as KoL spells them
	int [string] won;             // player (lower) -> item id
	// Item ids as strings. The order is whatever iterating a string-keyed map
	// gives -- lexicographic by id, so "10215" comes before "3398" -- which is
	// neither shelf order nor numeric. Nothing reads it in order today.
	string [int] contested;
	string [string] pickedBy;     // item id -> comma-joined names
	int picked;                   // how many players have picked at all
};

nwi_tally nwiTally(string [string] rows) {
	nwi_tally out;
	nwi_player [string] all = nwiPlayers(rows);
	nwi_pick [string] picks = nwiPicks(rows);

	// item id -> the players on it
	string [string] pickers;
	int [string] howMany;
	foreach key, pick in picks {
		if (!(all contains key) || all[key].state != "in") continue;
		if (pick.item < 1) continue;            // held, not matched yet
		out.picked = out.picked + 1;
		string id = pick.item.to_string();
		if (pickers contains id) {
			pickers[id] = pickers[id] + ", " + all[key].name;
			howMany[id] = howMany[id] + 1;
		} else {
			pickers[id] = all[key].name;
			howMany[id] = 1;
		}
	}

	int w = 0;
	int c = 0;
	foreach id, who in pickers {
		out.pickedBy[id] = who;
		if (howMany[id] == 1) {
			out.winners[w] = who;
			out.won[who.to_lower_case()] = id.to_int();
			w = w + 1;
		} else {
			out.contested[c] = id;
			c = c + 1;
		}
	}
	return out;
}

// BELOW the version it calls, not above it. ASH resolves a call against what
// it has already read, so a delegating overload written first is a compile
// error -- and .github/check.py would not say so, since it resolves names and
// not the order they appear in.
nwi_tally nwiTally() {
	return nwiTally(nwiRead());
}

// --- What has already been said out loud ---------------------------------------
//
// A ROW THE HOST ANNOUNCED THEMSELVES. The story names the people who went for
// the same prize, so by the time anything scripted reads the winners out some
// of them have already been named -- and saying it a second time is what this
// records against. It is a tick on the console beside each of those rows.
//
// TWO NAMESPACES IN ONE MAP, "w:<player lower>" for a winner and "c:<item id>"
// for a contested prize. One map because they are one question asked of two
// boxes; two prefixes because a player's name and an item's id are not from
// the same alphabet and nothing should depend on their not colliding.
//
// THE PAGE NEVER BUILDS A KEY. Each winner and each contested row carries its
// own key in the state the console is sent, and the console hands that string
// straight back -- so the two sides cannot spell a key differently, which is
// the whole class of bug a key built at both ends has.
//
// IN THE RECORD RATHER THAN ON THE PAGE, for two reasons either of which would
// be enough: the console repaints every three seconds out of the server's
// answer, so anything it held itself would be wiped; and the scripted finish
// reads these to decide what it still has to say.
string nwiAnnouncedKey(string kind, string what) {
	return kind + ":" + what.to_lower_case();
}

boolean [string] nwiAnnounced(string [string] rows) {
	boolean [string] out;
	foreach key, value in rows {
		if (!key.starts_with("announced:")) continue;
		// AN EMPTY VALUE IS AN UNTICK. file_to_map lets the last line for a
		// key win, so clearing one is a write and not a deletion -- the same
		// shape a withdrawn pick has in nwiPicks(), and the only shape an
		// append-only record can have.
		if (value == "") continue;
		out[key.substring(10)] = true;
	}
	return out;
}

boolean [string] nwiAnnounced() {
	return nwiAnnounced(nwiRead());
}

void nwiSetAnnounced(string key, boolean said) {
	nwiWrite("announced:" + key, said ? "true" : "");
}

// --- The scripted finish's own state --------------------------------------------
//
// THREE ROWS, AND WHAT IS LEFT TO DO IS NOT ONE OF THEM. The announcements
// still owed are the rows nwiAnnounced() does not hold; the prizes still owed
// are the winners who are announced and have no `sent:` row. A count of steps
// taken would be a fourth thing to keep in step with those two, and it is the
// one that would go wrong -- a step that half-finished would leave the count
// right and the work undone.
//
//   complete       running | stopped | done
//   completeat     when the last step was taken, epoch seconds
//   completescope  losers | winners -- which half of the finish is running
//   thanked        set once the last line has been said
//
// `completeat` IS WHAT MAKES THE PACE REAL ON BOTH SIDES. The page holds the
// clock, because the page is the only thing that can speak; the server checks
// the same gap before it takes a step, so two consoles open on one game cannot
// take two -- the same guard nwiWarned() gives the warning ladder.
string NWI_COMPLETE_RUNNING = "running";
string NWI_COMPLETE_STOPPED = "stopped";
string NWI_COMPLETE_DONE = "done";

// --- Which half of the finish a run is saying ---------------------------------
//
// The finish was always a scoped run with its scope hard-coded to "everything":
// every collision, then every winner, then the thank-you, behind one button
// called Complete game. A host at the end of a game wants those halves
// separately -- the losers read out while they are telling the story, the
// winners read out once they are ready to hand the prizes over -- and could not
// have them. COwliCK, 2026-12-18: "the host sometimes wants to just let
// automation read out the results and end the game. it's confusing what to
// push."
//
// NWI_SCOPE_ALL IS WHAT NO BUTTON SENDS. It is what an empty `completescope`
// means, so a run started by the old Complete game -- from a page that was
// already open when this shipped, which is this repository's recurring hazard
// -- finishes the way it was started instead of silently dropping half of what
// it still owes a room.
string NWI_SCOPE_ALL = "";
string NWI_SCOPE_LOSERS = "losers";
string NWI_SCOPE_WINNERS = "winners";

// Whether a scope says a given kind of line.
//
// THE THANK-YOU BELONGS TO THE WINNERS RUN. COwliCK, 2026-12-18, put it at the
// end of each winners run rather than on the way out -- so a losers run says it
// never, and a winners run says it last. A losers run that thanked the room
// would be closing a game whose prizes nobody has handed over yet.
boolean nwiScopeSays(string scope, string kind) {
	if (scope == NWI_SCOPE_ALL) return true;
	if (scope == NWI_SCOPE_LOSERS) return kind == "loser";
	if (scope == NWI_SCOPE_WINNERS) return kind == "winner" || kind == "thanks";
	return false;
}

// Whether a run thanks the room and closes the game when it runs out.
//
// NORMALLY THE SCOPE ANSWERS THIS, and nwiScopeSays() is the answer: a winners
// run ends the evening and a losers run leaves the game open, because the
// winners are still to come.
//
// EXCEPT IN A GAME NOBODY WON ANYTHING IN, which is not a strange case in a
// game whose premise is that most people go home with nothing: every prize
// contested means no winners, so neither winners button is even drawn (see
// READS in nwi_relay.js -- the fast one is hidden on an empty winner list) and
// the collisions ARE the whole result. Without this a host could read that
// game out and then have no way to close it but Abort, which marks the night
// unfinished in the history for a game that went perfectly. COwliCK,
// 2026-12-18: "the host shouldn't need to click anything after".
//
// IT TAKES THE ROWS because the tally is what decides it, which is also why
// nwiCompleteLeft() reads it: the number on the button and the lines actually
// said have to be one answer, and the thank-you is one of those lines.
boolean nwiScopeEnds(string [string] rows, string scope) {
	if (nwiScopeSays(scope, "thanks")) return true;
	return scope == NWI_SCOPE_LOSERS && count(nwiTally(rows).winners) == 0;
}

string nwiCompleteState(string [string] rows) {
	return rows contains "complete" ? rows["complete"] : "";
}

string nwiCompleteState() {
	return nwiCompleteState(nwiRead());
}

boolean nwiCompleting(string [string] rows) {
	return nwiCompleteState(rows) == NWI_COMPLETE_RUNNING;
}

int nwiCompleteAt(string [string] rows) {
	if (!(rows contains "completeat")) return 0;
	return rows["completeat"].is_integer() ? rows["completeat"].to_int() : 0;
}

// WHICH RUN IS GOING, and NWI_SCOPE_ALL for a record that does not say -- which
// is every record written before this shipped. See the scope constants above.
string nwiCompleteScope(string [string] rows) {
	return rows contains "completescope" ? rows["completescope"] : NWI_SCOPE_ALL;
}

string nwiCompleteScope() {
	return nwiCompleteScope(nwiRead());
}

boolean nwiThanked(string [string] rows) {
	return (rows contains "thanked") && rows["thanked"] != "";
}

// --- What the finish says next ----------------------------------------------------
//
// PURE OVER THE RECORD, which is why it is here and not in nwi_run.ash beside
// the move that drives it. The ORDER is the decision worth pinning -- every
// collision, then every winner, then the thank-you, then nothing -- and a test
// can state it against a hand-built map with no logged-in session. Building the
// line needs preferences; choosing the row does not.
//
// `kind` is "loser", "winner", "thanks", or "" for nothing left to say.
// `what` is the item id for a loser and the player's name as KoL spells it for
// a winner. `key` is what nwiSetAnnounced() takes, so the caller does not build
// one either.
record nwi_step {
	string kind;
	string what;
	string key;
};

// HOW MANY LINES THE RUN STILL OWES, counting the thank-you as one.
//
// For the console's status line while the run is going, for a step's own note,
// and for the count each button carries in its own label. A host watching the
// script talk on their behalf wants to know how long it has left, and this
// number is the only honest answer -- it is counted off the same two things
// nwiNextStep() reads, through the same nwiScopeSays(), so it cannot disagree
// with what actually happens next.
int nwiCompleteLeft(string [string] rows, string scope) {
	nwi_tally got = nwiTally(rows);
	boolean [string] said = nwiAnnounced(rows);
	int left = (nwiThanked(rows) || !nwiScopeEnds(rows, scope)) ? 0 : 1;
	if (nwiScopeSays(scope, "loser")) {
		foreach i, id in got.contested {
			if (!(said contains nwiAnnouncedKey("c", id))) left = left + 1;
		}
	}
	if (nwiScopeSays(scope, "winner")) {
		foreach i, who in got.winners {
			if (!(said contains nwiAnnouncedKey("w", who))) left = left + 1;
		}
	}
	return left;
}

int nwiCompleteLeft(string [string] rows) {
	return nwiCompleteLeft(rows, NWI_SCOPE_ALL);
}

nwi_step nwiNextStep(string [string] rows, string scope) {
	nwi_step out;
	nwi_tally got = nwiTally(rows);
	boolean [string] said = nwiAnnounced(rows);
	// DECLARED ONCE rather than inside each loop. ASH scoping inside a foreach
	// body is not a thing to find out the hard way, and a second declaration
	// of a name is an error rather than a shadow -- see nwiCanAdvance()'s note
	// about `from`.
	string key = "";

	// THE COLLISIONS FIRST, and all of them, which is the host's own order:
	// what nobody got is the story, and the winners are the end of it. A scope
	// does not reorder this -- it only decides which of the three kinds this
	// run is allowed to say, so a winners run starts at the winners and a
	// losers run stops after them.
	if (nwiScopeSays(scope, "loser")) {
		foreach i, id in got.contested {
			key = nwiAnnouncedKey("c", id);
			if (said contains key) continue;
			out.kind = "loser";
			out.what = id;
			out.key = key;
			return out;
		}
	}
	if (nwiScopeSays(scope, "winner")) {
		foreach i, who in got.winners {
			key = nwiAnnouncedKey("w", who);
			if (said contains key) continue;
			out.kind = "winner";
			out.what = who;
			out.key = key;
			return out;
		}
	}
	if (nwiScopeEnds(rows, scope) && !nwiThanked(rows)) {
		out.kind = "thanks";
		return out;
	}
	return out;
}

nwi_step nwiNextStep(string [string] rows) {
	return nwiNextStep(rows, NWI_SCOPE_ALL);
}

// Who has not picked yet, which is what the nudge and then the kick are built
// from.
//
// A HELD PICK IS NOT A PICK. One sent before the shelf was up carries no item
// until nwiRematch() finds it one, and if it never does -- because what they
// sent matched nothing -- then they still owe the host a selection. Counting
// it would hide them from the nudge and then kick somebody else in their
// place.
// When the picks opened, as a unix second, or 0 before they have. Written by
// nwiPicksOpen() -- see nwiIdle() below for the one thing it is for.
int nwiPicksAt(string [string] rows) {
	foreach key, value in rows {
		if (key == "picksAt" && value.is_integer()) return value.to_int();
	}
	return 0;
}

int nwiPicksAt() {
	return nwiPicksAt(nwiRead());
}

string [int] nwiMissing(string [string] rows) {
	string [int] out;
	nwi_pick [string] picks = nwiPicks(rows);
	nwi_list [string] lists = nwiLists(rows);
	boolean ewi = nwiEwi(rows);
	int n = 0;
	foreach key, who in nwiPlayers(rows) {
		if (who.state != "in") continue;
		if (nwiChoseFrom(picks, lists, ewi, key)) continue;
		out[n] = who.name;
		n = n + 1;
	}
	return out;
}

string [int] nwiMissing() {
	return nwiMissing(nwiRead());
}

// The stragglers worth chasing: everybody who has not picked AND has been
// quiet for nwiNudgeAfterMinutes().
//
// THIS IS NOT nwiMissing(), and the difference is the whole point. The moment
// picks open, every player is missing -- so a nudge built on that list names
// the entire roster to itself, and a kick built on it would end the game. The
// clock starts when the picks opened, or when the player JOINED if they were
// backfilled into somebody else's spot, since a player who arrived two minutes
// ago has not been quiet for ten.
string [int] nwiIdle(string [string] rows) {
	int wait = nwiNudgeAfterMinutes() * 60;
	int opened = nwiPicksAt(rows);
	int at = now_to_int() / 1000;
	string [int] out;
	nwi_pick [string] picks = nwiPicks(rows);
	nwi_list [string] lists = nwiLists(rows);
	boolean ewi = nwiEwi(rows);
	int n = 0;
	foreach key, who in nwiPlayers(rows) {
		if (who.state != "in") continue;
		if (nwiChoseFrom(picks, lists, ewi, key)) continue;
		int since = who.joined > opened ? who.joined : opened;
		if (wait > 0 && at - since < wait) continue;
		out[n] = who.name;
		n = n + 1;
	}
	return out;
}

string [int] nwiIdle() {
	return nwiIdle(nwiRead());
}

// --- Moving from one stage to the next --------------------------------------
//
// NOTHING HERE HAPPENS ON A CLOCK. Every one of these is called by a button on
// the console or a word in the gCLI, because the host is the one who knows
// whether the shelf is stocked, whether the stragglers have had long enough,
// and whether the story is written. The ladder of warnings is the only thing
// that runs on its own, and it stays inside the signups stage.
//
// The order is fixed and each step checks the one before it, so a console left
// open on a stale page cannot push a game backwards or skip the shelf.

string [int] NWI_STAGES = { "idle", "signups", "closed", "shelf", "picks", "tally", "prizes", "done" };

int nwiStageIndex(string stage) {
	foreach i, name in NWI_STAGES if (name == stage) return i;
	return -1;
}

boolean nwiCanAdvance(string to) {
	// Not `from`: ASH reserves it for `for i from 0 to n`, and the error it
	// gives is four lines further down than the word it objects to.
	int at = nwiStageIndex(nwiPhase());
	int want = nwiStageIndex(to);
	if (at < 0 || want < 0) return false;
	// Forward one step only, or back to idle, which is what abandoning a game
	// is. Anything else is a page that has been sitting open.
	return want == at + 1 || to == "idle";
}

boolean nwiAdvance(string to) {
	if (!nwiCanAdvance(to)) return false;
	nwiWrite("phase", to);
	set_property(NWI_PHASE_PREF, to);
	return true;
}

// Starting a game is the one transition that makes the file it writes into.
string nwiStart() {
	string id = now_to_string("yyyyMMddHHmmss");
	set_property(NWI_GAME_PREF, id);
	set_property(NWI_PHASE_PREF, "signups");
	// Indexed as it opens rather than as it finishes, so a game that is
	// abandoned is still findable. It had choices in it, and "what happened
	// the night it went wrong" is a question worth being able to ask.
	nwiIndexGame(id);
	nwiWrite("phase", "signups");
	nwiWrite("opened", id);
	nwiWrite("cap", nwiPlayerCap().to_string());
	// WHICH GAME THIS IS, written down once and never read from the
	// preference again. See nwiMode() in nwi_prefs.ash for why: a game is the
	// game it opened as, and a setting changed halfway through one would leave
	// a record half resolved by each rule.
	nwiWrite("mode", nwiMode());
	return id;
}

void nwiAbandon() {
	nwiWrite("phase", "idle");
	set_property(NWI_PHASE_PREF, "idle");
}
