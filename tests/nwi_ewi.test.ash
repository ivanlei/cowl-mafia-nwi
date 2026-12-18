// tests/nwi_ewi.test.ash -- the Everybody Wins It resolver, on records built
// by hand.
//
// Run from inside KoLmafia:  call tests/nwi_ewi.test.ash
//
// WHAT IT IS FOR. Nobody Wants It has one rule and nwiTally() recomputes it
// from the picks every time, so a test can state the whole of it in a line.
// This game is a sequence: who is still playing depends on what has already
// been won, which round is next depends on whose list is used up, and a die
// roll cannot be recomputed at all. The rules that decide all of that live in
// relay/nwi_ewi.ash, and this is the file that says what they are.
//
// IT TOUCHES NOTHING. Every check below builds a `string [string]` by hand and
// hands it to a resolver -- no game file, no index, no preferences, nothing to
// put back afterwards. That is deliberate and it is why nwi_ewi.ash reads rows
// and only rows: a headless `--CLI` run is logged out, where set_property is a
// no-op and get_property answers "", so a resolver that read its own wording
// or its own pause could not be tested without a running KoL session. Measured
// on 2026-12-12, which is the reason the file is shaped the way it is.
//
// THE PRIZES ARE REAL ITEMS, by id, because nwiShelf() drops a row whose id is
// not one ($item[none]) and a fixture of invented numbers would test nothing
// but that guard.

import <nwi_ewi.ash>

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

// --- Building a record by hand -------------------------------------------------

// A player in the game. `said` is what they PM'd, which no rule here reads --
// it is in the fixture because leaving it out would make these rows a shape
// the real game never writes.
void seat(string [string] rows, string name) {
	nwi_player who;
	who.name = name;
	who.state = "in";
	who.joined = 1;
	who.said = "sign me up";
	rows["player:" + name.to_lower_case()] = nwiPlayerTo(who);
}

void gone(string [string] rows, string name) {
	nwi_player who;
	who.name = name;
	who.state = "kicked";
	who.joined = 1;
	rows["player:" + name.to_lower_case()] = nwiPlayerTo(who);
}

// Their ranked list, best first, as item ids -- written the way the record
// writes it, which is one comma-joined string. ASH has no plural constant for
// int and no varargs, and a fixture that built a map a line at a time would be
// three lines of bookkeeping for every one line of fixture.
void ranks(string [string] rows, string name, string ids) {
	nwi_list list;
	list.ids = ids;
	list.said = "a list";
	list.at = 1;
	rows["list:" + name.to_lower_case()] = nwiListTo(list);
}

void stock(string [string] rows, string ids) {
	rows["shelf:gen"] = "1";
	foreach i, id in ids.split_string(",") rows["shelf:1:" + id] = "1";
}

void awarded(string [string] rows, int what, string name, int round, string how) {
	nwi_won won;
	won.player = name.to_lower_case();
	won.round = round;
	won.how = how;
	rows[nwiWonKey(what)] = nwiWonTo(won);
}

// Three prizes that exist, named for what they actually are. They used to be
// named one off -- HAT was item 1, which is a seal-clubbing club, and TOOTH
// was the helmet turtle -- and a fixture whose names disagree with its ids is
// a trap for whoever reads a failure here next.
int CLUB = 1;        // seal-clubbing club
int TOOTH = 2;       // seal tooth
int HELMET = 3;      // helmet turtle

// --- One claimant, several claimants ------------------------------------------
//
// THE WHOLE OF THE FIRST ROUND IN ONE RECORD. Spile alone on the club, Tenon and
// Dowel both on the tooth: one is announced and one is rolled for, which is the
// decision nwiEwiContenders() makes and the only one the console draws from.

string [string] one;
one["mode"] = "ewi";
one["round"] = "1";
stock(one, "1,2,3");
seat(one, "Spile");
seat(one, "Tenon");
seat(one, "Dowel");
ranks(one, "Spile", "1,3");
ranks(one, "Tenon", "2,3");
ranks(one, "Dowel", "2,1");

check("the round comes off the record", nwiEwiRound(one), 1);
check("two prizes are in play at rank one", count(nwiEwiRoundItems(one, 1)), 2);
check("one name on the hat", count(nwiEwiContenders(one, CLUB)), 1);
check("and it is theirs", nwiEwiContenders(one, CLUB)[0], "spile");
check("two names on the club", count(nwiEwiContenders(one, TOOTH)), 2);
// NOBODY NAMED THE HELMET AT RANK ONE, and it is somebody's rank two: a prize
// is in play in the round its claimant ranked it in, and in no other.
check("and nothing on the tooth yet", count(nwiEwiContenders(one, HELMET)), 0);

// --- Who is still playing -------------------------------------------------------
//
// A WINNER LEAVES, AND A KICKED PLAYER WAS NEVER IN. Both are the same
// question -- whose rank-N choice counts -- and getting either wrong puts a
// prize in play for somebody who cannot win it.

string [string] two;
two["mode"] = "ewi";
two["round"] = "2";
stock(two, "1,2,3");
seat(two, "Spile");
seat(two, "Tenon");
gone(two, "Dowel");
ranks(two, "Spile", "1,3");
ranks(two, "Tenon", "2,3");
ranks(two, "Dowel", "3,1");
awarded(two, CLUB, "Spile", 1, "sole");

check("the winner is out", count(nwiEwiPlaying(two)), 1);
check("and so is the kicked one", (nwiEwiPlaying(two) contains "dowel"), false);
// THE HELMET IS RANK TWO FOR BOTH OF THEM AND RANK ONE FOR DOWEL. Only Tenon is
// still in and still empty-handed, so only Tenon is on it.
check("one name on the tooth at rank two", count(nwiEwiContenders(two, HELMET)), 1);
check("and it is the one still playing", nwiEwiContenders(two, HELMET)[0], "tenon");

// --- AND SOMEBODY WHO NEVER SENT A LIST ------------------------------------------
//
// COwliCK, 2026-12-13: they sit the game out. Not an error, not a refusal and
// not a round that will not open -- which is what it was until a review found
// that one such player ended the game: every round was refused while anybody
// was missing, and in the stage where the rounds run there is no way to
// empty that list, so a stocked Display Case went home with the host.
//
// IT IS A SILENT NOTHING for the player, and that is the trade: the rounds
// run, and the host is told their name every time one opens.

string [string] mute;
mute["mode"] = "ewi";
mute["round"] = "1";
stock(mute, "1,2,3");
seat(mute, "Spile");
seat(mute, "Quiet");
ranks(mute, "Spile", "1,2");

check("the one with a list is playing", count(nwiEwiPlaying(mute)), 1);
check("and the silent one is not",
	(nwiEwiPlaying(mute) contains "quiet"), false);
// NOT COUNTED AGAINST THE SHELF EITHER, or a room of fifty with three people
// who never answered would read as short of prizes for ever.
check("they are not counted against the shelf",
	nwiEwiEnoughPrizes(mute), true);
// AND NOT IN THE FINAL ROUND'S HAT. This is the one that would hurt: a player
// who never sent a list cannot be handed a prize ahead of somebody who did.
string [string] muteFinal = mute;
muteFinal["final"] = "true";
muteFinal["round"] = "0";
check("nor in the final round's hat",
	count(nwiEwiContenders(muteFinal, HELMET)), 1);
check("which holds only the player who sent one",
	nwiEwiContenders(muteFinal, HELMET)[0], "spile");

// A LIST ROW WITH NO IDS IS NOT A LIST, which is the shape a held message and
// a refused one both leave behind.
string [string] held = mute;
held["list:quiet"] = "" + NWI_SEP + "cocoa of yoof" + NWI_SEP + "0" + NWI_SEP + "held";
check("a held list does not make them a player",
	(nwiEwiPlaying(held) contains "quiet"), false);

// --- The skip rule --------------------------------------------------------------
//
// COwliCK, 2026-12-13: a rank-N choice that was already given out in an
// earlier round "skips the round". The player is not refused and not moved on
// -- their rank N is simply not in play, and their rank N+1 is considered in
// round N+1 like anybody else's. This is the rule a player hits whenever they
// and somebody else wanted the same thing in a different order.

string [string] skip;
skip["mode"] = "ewi";
skip["round"] = "2";
stock(skip, "1,2,3");
seat(skip, "Spile");
seat(skip, "Tenon");
ranks(skip, "Spile", "1,2");
ranks(skip, "Tenon", "3,1");       // rank two is the club, already gone
awarded(skip, CLUB, "Dowel", 1, "roll");

check("an already-won prize is not in play again",
	count(nwiEwiContenders(skip, CLUB)), 0);
check("so round two has one prize in it", count(nwiEwiRoundItems(skip, 2)), 1);
check("and it is the one nobody has", nwiEwiRoundItems(skip, 2)[0], TOOTH);

// --- Which round is next ---------------------------------------------------------
//
// AN EMPTY ROUND IS NEVER ANNOUNCED. Everybody's rank three might be a prize
// that has gone, and a game that opened round three to say nothing and then
// needed round four pressed as well would be a game whose buttons lie about
// where it is. nwiEwiNextRound() walks forward to the first round that has
// something in it.

string [string] next;
next["mode"] = "ewi";
next["round"] = "1";
stock(next, "1,2,3");
seat(next, "Spile");
ranks(next, "Spile", "1,2,3");
awarded(next, TOOTH, "Tenon", 1, "sole");  // Spile's rank two, gone

check("round one is still live", nwiEwiRoundLive(next), true);
awarded(next, CLUB, "Spile", 1, "sole");   // now Spile has won
check("a player who has won has no next round", nwiEwiNextRound(next), 0);

string [string] deep;
deep["mode"] = "ewi";
deep["round"] = "1";
stock(deep, "1,2,3");
seat(deep, "Spile");
ranks(deep, "Spile", "2,1,3");
awarded(deep, TOOTH, "Tenon", 1, "roll");  // their rank one is gone
awarded(deep, CLUB, "Dowel", 1, "sole");   // and so is their rank two

check("the empty rounds are skipped over", nwiEwiNextRound(deep), 3);
check("round one has nothing in it", nwiEwiRoundLive(deep), false);

// --- The final round ---------------------------------------------------------------
//
// COwliCK, 2026-12-13: "we need a final round where we pick the prizes not
// given out and roll a winner for each. if # of prizes is >= number of players
// this works that everybody wins." Two things change at once: the contenders
// stop coming from the lists, and the prizes stop coming from them too.

string [string] last;
last["mode"] = "ewi";
last["round"] = "2";
last["final"] = "true";
stock(last, "1,2,3");
seat(last, "Spile");
seat(last, "Tenon");
seat(last, "Dowel");
ranks(last, "Spile", "1");
ranks(last, "Tenon", "1");
ranks(last, "Dowel", "1");
awarded(last, CLUB, "Spile", 1, "roll");

check("the final round knows itself", nwiEwiFinal(last), true);
check("two prizes are left", count(nwiEwiLeftovers(last)), 2);
// EVERYBODY STILL EMPTY-HANDED IS ON EVERY ONE OF THEM, which is what a final
// round is -- their lists are used up and had nothing in them anyway.
check("and both of them are everybody's", count(nwiEwiContenders(last, TOOTH)), 2);
check("the one already won is nobody's", count(nwiEwiContenders(last, CLUB)), 0);
// AND THE GAME CAN COME TRUE TO ITS NAME: two left, two prizes.
check("enough prizes to go round", nwiEwiEnoughPrizes(last), true);

string [string] short;
short["mode"] = "ewi";
short["final"] = "true";
stock(short, "1");
seat(short, "Spile");
seat(short, "Tenon");
// BOTH OF THEM HAVE A LIST, and they have to: a seat alone stopped counting
// as a player when somebody who never sent a list became somebody who sits
// the game out. Without these two lines this check reads "enough prizes" for
// two players and one prize, which is the opposite of what it is here to say.
ranks(short, "Spile", "1");
ranks(short, "Tenon", "1");
check("and not enough when there are not", nwiEwiEnoughPrizes(short), false);

// --- A roll in the air ------------------------------------------------------------
//
// THE CLAIMANTS ARE FROZEN IN THE ROW, in the order the room heard them read
// out: the numbers go out a minute before the die lands, and anything that
// recomputed the list in between could hand the prize to a different number
// from the one they were told.

string [string] mid;
mid["mode"] = "ewi";
mid["round"] = "1";
stock(mid, "1,2,3");
seat(mid, "Spile");
seat(mid, "Tenon");
ranks(mid, "Spile", "2");
ranks(mid, "Tenon", "2");
mid[nwiRollKey(TOOTH)] = "spile,tenon" + NWI_SEP + "1000";

check("a pending roll is found", nwiEwiPending(mid).what, TOOTH);
check("with its players in order", nwiRollPlayers(nwiEwiPending(mid))[0], "spile");
check("and the moment it was announced", nwiEwiPending(mid).at, 1000);

// SPENT IS NOT PENDING, and the record says both for one instant: nwiEwiReveal
// writes the won: row before it clears the roll: row, on purpose, so that a
// run which stopped between the two offers nothing twice.
awarded(mid, TOOTH, "Tenon", 1, "roll");
check("a roll whose prize is won is spent", nwiEwiPending(mid).what, 0);

// --- Reading the winners back ---------------------------------------------------
//
// BY PRIZE AND BY PLAYER, because both questions get asked: the console draws
// a row a prize, and the row's own Send button has to find what one player is
// owed. Two readers of one set of rows rather than two sets of rows.

string [string] done;
done["mode"] = "ewi";
stock(done, "1,2,3");
seat(done, "Spile");
seat(done, "Tenon");
awarded(done, CLUB, "Spile", 1, "sole");
awarded(done, TOOTH, "Tenon", 2, "roll");

check("two prizes have been won", count(nwiEwiWon(done)), 2);
check("and the roll says so", nwiEwiWon(done)[TOOTH].how, "roll");
check("the round is remembered", nwiEwiWon(done)[TOOTH].round, 2);
check("a player's prize is found by name", nwiEwiWonBy(done)["spile"], CLUB);
check("nobody is left empty-handed", count(nwiEwiPlaying(done)), 0);
// THE NAME AS KOL SPELLS IT, from the roster row, because every key in here is
// lower-cased and announcing one of those would say "spile wins" to a room.
check("and their name comes back capitalised",
	nwiEwiNameOf(done, "spile"), "Spile");

// --- A Nobody Wants It record is not one of these ----------------------------------
//
// THE ~50 GAMES ALREADY ON DISK HAVE NO `mode` ROW, and every one of them is a
// Nobody Wants It game. If nwiEwi() answered true for a missing row, the
// history page would read all of them by this game's rules and find no winners
// at all in any of them.

string [string] old;
old["phase"] = "done";
check("a record with no mode row is the other game", nwiEwi(old), false);
old["mode"] = "nwi";
check("and so is one that says so", nwiEwi(old), false);
old["mode"] = "ewi";
check("only ewi is ewi", nwiEwi(old), true);

if (failures == 0) print("nwi ewi: all checks passed", "green");
else print("nwi ewi: " + failures + " check(s) failed", "red");
