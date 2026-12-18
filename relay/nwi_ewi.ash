// nwi_ewi.ash -- Everybody Wins It: who wins what, round by round.
//
// THE OTHER GAME. Nobody Wants It has one rule and nwiTally() is all of it: a
// prize exactly one person asked for goes to them, a prize two or more asked
// for goes to nobody, and about seven players in ten go home with nothing.
// This one takes a ranked list from each player and resolves it a round at a
// time until everybody has a prize.
//
// THE RULES, as COwliCK settled them on 2026-12-13:
//
//   - In round N, every item that is some remaining player's rank-N choice is
//     awarded in round N. One claimant wins it outright; several go to a die
//     roll, 1d<claimants>, with nwiRollPauseSeconds() of quiet in between.
//   - A winner leaves the game. Losing a roll does not: that player's rank-N+1
//     choice is in the next round like everybody else's.
//   - A rank-N choice already awarded in an EARLIER round SKIPS THE ROUND --
//     the player sits that one out, and their rank-N+1 choice is considered in
//     round N+1. COwliCK chose this over compacting the list, because round N
//     then means everybody's Nth choice and can be said out loud as much.
//   - When no round has anything left in it there is a FINAL ROUND: each prize
//     not given out is rolled for among everybody still empty-handed. With
//     prizes >= players, that is what makes the name true.
//
// IT READS ROWS AND NOTHING ELSE -- no preferences, which is a constraint and
// not an accident. A headless `--CLI` run is logged out, so get_property()
// answers "" and set_property() does nothing (measured 2026-12-11), and a
// resolver that asked for wording or a pause length could not be tested there
// at all. Every rule in this file is checkable against a hand-built record.
// The words live in nwi_prefs.ash and the presses in nwi_run.ash.
//
// AND IT IS RECORDED, NOT DERIVED, which is the one place this differs in kind
// from nwiTally(). A tally can be recomputed from the picks any time because
// its rule is a function of them. A die roll is not: nothing in a record of
// lists says who the die gave the pottery hat to, so the outcome is written
// down as it happens and read back from there.

import <nwi_shelf.ash>

// --- What is written down ----------------------------------------------------
//
//   round        the round the game is in. Absent until the first one opens.
//   final        "true" once the final round has opened.
//   won:<id>     <player>|<round>|<how>, how being `sole` or `roll`.
//   roll:<id>    <players>|<at> -- a roll that has been announced and not yet
//                revealed. The claimants are FROZEN HERE, in the order they
//                were numbered in the channel, because the line that goes out
//                a minute later says which of those numbers came up. Cleared
//                by the reveal, which writes a won: row in its place.

record nwi_won {
	string player;     // lower-cased key, as the roster is keyed
	int round;         // 0 for the final round
	string how;        // sole | roll
};

record nwi_roll {
	int what;          // the prize, 0 when there is no roll pending
	string players;    // lower-cased keys, comma-joined, in numbered order
	int at;            // when the tie was announced
};

string nwiWonKey(int id) {
	return "won:" + id;
}

string nwiRollKey(int id) {
	return "roll:" + id;
}

// --- The same answers, from pieces already in hand -------------------------------
//
// WHY THESE EXIST. Every function above takes `rows` and rebuilds what it
// needs, which is right for a host pressing a button once -- and wrong for
// nwi_api.ash, which answers the console every three seconds and used to ask
// nwiEwiContenders() once per prize. Each of those calls rebuilt the round's
// choices, which rebuilds the lists, the winners and the playing set, which
// rebuilds the winners again; and nwiEwiNameOf() rebuilt the whole roster per
// contender. Forty prizes in a final round was thousands of map walks every
// three seconds, per open console, in a relay script that blocks the host's
// browser while it runs.
//
// The rule-bearing code stays in one place: each `…In` function holds the
// rule and the `rows` version calls it with freshly read pieces.
//
// AND THEY SIT ABOVE EVERY CALLER, which is not a style choice: ASH
// resolves a call against what it has already read, so one of these left
// below nwiEwiClaimants() or nwiEwiNameOf() is undefined at run time.
// .github/check.py does not catch it -- it asks whether a name exists
// somewhere in the imports, not whether it exists yet.

int [int] nwiEwiItemsIn(string [string] choices) {
	int [int] out;
	int n = 0;
	foreach what, who in choices {
		if (!what.is_integer()) continue;
		out[n] = what.to_int();
		n = n + 1;
	}
	return out;
}

string [int] nwiEwiClaimantsIn(string [string] choices, int what) {
	string [int] out;
	string at = what.to_string();
	if (!(choices contains at)) return out;
	int n = 0;
	foreach i, who in choices[at].split_string(",") {
		if (who == "") continue;
		out[n] = who;
		n = n + 1;
	}
	return out;
}

string nwiEwiNameIn(nwi_player [string] players, string key) {
	if (players contains key) return players[key].name;
	return key;
}

nwi_won nwiWonFrom(string value) {
	nwi_won out;
	string [int] bits = value.split_string("\\" + NWI_SEP);
	if (count(bits) > 0) out.player = bits[0];
	if (count(bits) > 1 && bits[1].is_integer()) out.round = bits[1].to_int();
	if (count(bits) > 2) out.how = bits[2];
	return out;
}

string nwiWonTo(nwi_won won) {
	return won.player + NWI_SEP + won.round + NWI_SEP + won.how;
}

// --- Who has won what ---------------------------------------------------------

// Keyed by the prize, which is the direction the announcements read in.
nwi_won [int] nwiEwiWon(string [string] rows) {
	nwi_won [int] out;
	foreach key, value in rows {
		if (!key.starts_with("won:")) continue;
		if (value == "") continue;
		string id = key.substring(4);
		if (!id.is_integer()) continue;
		out[id.to_int()] = nwiWonFrom(value);
	}
	return out;
}

// And keyed by the player, which is the direction every "are they still in?"
// test reads in. Built off the same rows rather than a second set, so the two
// cannot disagree.
int [string] nwiEwiWonBy(string [string] rows) {
	int [string] out;
	foreach id, won in nwiEwiWon(rows) {
		if (won.player == "") continue;
		out[won.player] = id;
	}
	return out;
}

// --- Where the game is up to -----------------------------------------------------

int nwiEwiRound(string [string] rows) {
	if (!(rows contains "round")) return 0;
	return rows["round"].is_integer() ? rows["round"].to_int() : 0;
}

boolean nwiEwiFinal(string [string] rows) {
	return (rows contains "final") && rows["final"] == "true";
}

// THE ROLL ON THE TABLE, if there is one. At most one at a time, which the
// moves in nwi_run.ash enforce rather than this: a room is waiting on one line
// and two overlapping reveals is the one thing a minute-long pause cannot
// survive. Read as "the first one found" so that a hand-edited record with two
// in it still behaves, rather than picking one at random per call.
nwi_roll nwiEwiPending(string [string] rows) {
	nwi_roll out;
	// Read once, outside the walk: this is called on every poll of a game with
	// forty prizes in it.
	nwi_won [int] won = nwiEwiWon(rows);
	foreach key, value in rows {
		if (!key.starts_with("roll:")) continue;
		if (value == "") continue;
		string id = key.substring(5);
		if (!id.is_integer()) continue;
		int what = id.to_int();
		// A roll whose prize has since been awarded is spent, not pending: the
		// reveal writes the won: row and clears this one, and a record where
		// the clear did not land must not keep offering the same reveal.
		if (won contains what) continue;
		if (out.what != 0 && what > out.what) continue;
		string [int] bits = value.split_string("\\" + NWI_SEP);
		out.what = what;
		if (count(bits) > 0) out.players = bits[0];
		if (count(bits) > 1 && bits[1].is_integer()) out.at = bits[1].to_int();
	}
	return out;
}

// The claimants of a roll, in the order they were numbered out loud.
string [int] nwiRollPlayers(nwi_roll roll) {
	string [int] out;
	if (roll.players == "") return out;
	int n = 0;
	foreach i, who in roll.players.split_string(",") {
		if (who == "") continue;
		out[n] = who;
		n = n + 1;
	}
	return out;
}

// --- Who is still playing ---------------------------------------------------------

// In the game, and without a prize. Keyed low, like the roster.
//
// A KICKED OR REMOVED PLAYER IS NOT PLAYING, which matters more here than it
// does in Nobody Wants It: their list was withdrawn with them (nwiKick), so
// they contend for nothing, and a final round that put them in the hat would
// be rolling prizes for somebody who left.
boolean [string] nwiEwiPlaying(string [string] rows) {
	boolean [string] out;
	int [string] won = nwiEwiWonBy(rows);
	nwi_list [string] lists = nwiLists(rows);
	foreach key, who in nwiPlayers(rows) {
		if (who.state != "in") continue;
		if (won contains key) continue;
		// AND A LIST, which is the one thing a player can be in this game
		// without. COwliCK, 2026-12-13: somebody who never sent a readable
		// list sits the game out rather than holding it up.
		//
		// IT IS A SILENT NOTHING, and that is the choice: they are not in a
		// round's claimants, not in the final round's hat, and not counted
		// against the shelf by nwiEwiEnoughPrizes -- so a room of fifty with
		// three people who never answered still plays. The host is told who
		// they are every time a round opens (see nwiEwiBeginRound) and the
		// roster shows an empty list column beside their name, which is as
		// loud as this gets without refusing to start.
		//
		// BEFORE THIS, a single listless player ended the game: every round
		// was refused while nwiMissing() was non-empty, and in `prizes` they
		// could not send a list, be removed, be kicked, or be waited out.
		// The only buttons left were Finish and Abandon, over a stocked case.
		if (!(lists contains key)) continue;
		if (count(nwiListItems(lists[key])) == 0) continue;
		out[key] = true;
	}
	return out;
}

// --- What a round is -------------------------------------------------------------

// EVERY PRIZE IN PLAY AT THIS RANK, and who wants it: item id -> the player
// keys, comma-joined.
//
// THE SKIP RULE LIVES HERE, and is the `won contains` line. A player whose
// rank-N choice was taken in an earlier round is simply not in round N's map
// -- not moved along to their next live choice, which was the other way this
// could have gone and is not the one COwliCK picked. Their rank-N+1 choice is
// in round N+1 like anybody else's.
//
// ROUND N IS RESOLVED WHEN THIS IS EMPTY. Nothing records that a round is
// finished: an awarded item drops out of this map, so a round with nothing
// left in it has nothing left to award. One less thing to keep in step.
string [string] nwiEwiChoices(string [string] rows, int round) {
	string [string] out;
	if (round < 1) return out;
	nwi_list [string] lists = nwiLists(rows);
	nwi_won [int] won = nwiEwiWon(rows);
	boolean [string] playing = nwiEwiPlaying(rows);
	foreach key in playing {
		if (!(lists contains key)) continue;
		int [int] ids = nwiListItems(lists[key]);
		if (count(ids) < round) continue;
		int want = ids[round - 1];
		if (won contains want) continue;
		string at = want.to_string();
		out[at] = (out contains at) ? out[at] + "," + key : key;
	}
	return out;
}

// The claimants of one prize in one round, in the order they will be numbered.
string [int] nwiEwiClaimants(string [string] rows, int round, int what) {
	return nwiEwiClaimantsIn(nwiEwiChoices(rows, round), what);
}

// THE LONGEST LIST ANYBODY STILL PLAYING SENT, which is how far the rounds can
// possibly run. Without it the walk below has no end.
int nwiEwiDeepest(string [string] rows) {
	nwi_list [string] lists = nwiLists(rows);
	int deepest = 0;
	foreach key in nwiEwiPlaying(rows) {
		if (!(lists contains key)) continue;
		int many = count(nwiListItems(lists[key]));
		if (many > deepest) deepest = many;
	}
	return deepest;
}

// THE NEXT ROUND WITH ANYTHING IN IT, or 0 when the ranked rounds are done.
//
// NOT `round + 1`. A round can be empty -- everybody whose rank-3 choice is
// still live has already won, say, while two players have live rank-4 choices
// -- and announcing "beginning winners for round 3" with nothing to award
// would be a line about nothing. So the walk skips to the first round that
// has something, which is also what makes the skip rule above harmless: a hole
// in one player's list costs them a round and not the rest of their list.
int nwiEwiNextRound(string [string] rows) {
	int deepest = nwiEwiDeepest(rows);
	int at = nwiEwiRound(rows);
	// AND NOT BACKWARDS. `deepest` counts only the players still playing, so
	// it shrinks as winners leave, while `at` only grows -- and ASH's
	// `for … from … to` counts DOWN when the second bound is the smaller,
	// without a word about it. The descent asks whether a round BELOW this
	// one is live and would hand the answer back as "the next round", which
	// nwiEwiBeginRound() would then write into `round` and announce. Every
	// descent reachable today happens to find nothing, so this guard fixes
	// no symptom; it stops the trap from being one state change away.
	if (deepest <= at) return 0;
	for r from at + 1 to deepest {
		if (count(nwiEwiChoices(rows, r)) > 0) return r;
	}
	return 0;
}

// Whether the round the game is in still has prizes to give out.
boolean nwiEwiRoundLive(string [string] rows) {
	return count(nwiEwiChoices(rows, nwiEwiRound(rows))) > 0;
}

// --- The final round ----------------------------------------------------------------

// Prizes with nobody's name on them yet.
//
// OFF THE SHELF AND NOT OFF THE LISTS, which is the point of it: a prize
// nobody ranked at all is exactly as available as one whose rankers have all
// won something else, and COwliCK's answer to "what happens to the prizes
// nobody picked" was this round.
int [int] nwiEwiLeftovers(string [string] rows) {
	int [int] out;
	nwi_won [int] won = nwiEwiWon(rows);
	int n = 0;
	foreach what in nwiShelf(rows) {
		int id = what.to_int();
		if (won contains id) continue;
		out[n] = id;
		n = n + 1;
	}
	return out;
}

// WHETHER THE NAME OF THE GAME CAN STILL COME TRUE. Not a rule -- nothing
// refuses a game with too few prizes, because stocking the Display Case is the
// host's job and they may have a reason -- but the console says so while there
// is still time to put more out.
boolean nwiEwiEnoughPrizes(string [string] rows) {
	return count(nwiEwiLeftovers(rows)) >= count(nwiEwiPlaying(rows));
}

// A player's name as KoL spells it, from their roster row.
//
// NEEDED BECAUSE THE KEYS ARE LOW. Everything in this file is keyed by the
// lower-cased name, which is what arrives on a PM -- and handing that straight
// to nwiShown() would announce "spile wins the pottery hat" for anybody
// without a nickname, since the nickname lookup lower-cases its own key and
// so cannot tell a key from a name.
string nwiEwiNameOf(string [string] rows, string key) {
	return nwiEwiNameIn(nwiPlayers(rows), key);
}

// THE SAME, FOR A COLLECTION OF KEYS, which is what every one of this game's
// own maps holds. nwiShownAll() takes NAMES -- nwiShown() hands back whatever
// it was given when the player has no nickname, so a key passed to it comes
// out lower-cased and a channel line and a console row that agree with each
// other both disagree with `nwi status`. Going through nwiEwiNameOf() first
// is the whole of the fix.
string [int] nwiEwiShownAll(string [string] rows, string [int] keys) {
	string [int] out;
	foreach i, key in keys out[i] = nwiShown(nwiEwiNameOf(rows, key));
	return out;
}

// WHO IS IN FOR THIS PRIZE, RIGHT NOW, which is two different questions
// wearing one name.
//
// In a ranked round it is whoever has this prize as their rank-N choice. In
// the final round every list has been used up, so it is everybody still
// empty-handed -- that is the whole of what the final round is.
//
// ONE RULE OUT OF BOTH: one contender means the prize is announced, several
// mean a roll. Which keeps the one-player case out of the rolls, where
// "rolling 1d1" would be a sentence about nothing.
string [int] nwiEwiContenders(string [string] rows, int what) {
	if (nwiEwiFinal(rows)) {
		string [int] out;
		nwi_won [int] won = nwiEwiWon(rows);
		if (won contains what) return out;
		int n = 0;
		foreach key in nwiEwiPlaying(rows) {
			out[n] = key;
			n = n + 1;
		}
		return out;
	}
	return nwiEwiClaimants(rows, nwiEwiRound(rows), what);
}

// THE ROUND'S PRIZES AS A LIST OF IDS, which is what both readers of a round
// actually want: the console draws a row a prize and the gCLI prints one.
//
// nwiEwiChoices() IS KEYED BY A STRING, because a record's keys are strings
// and that map is built straight off them; turning that into ids is a loop
// nobody should have to write twice -- and the first two places that did
// write it disagreed about whether to check `is_integer()`, which is the kind
// of difference that only shows up on a hand-edited record.
int [int] nwiEwiRoundItems(string [string] rows, int round) {
	return nwiEwiItemsIn(nwiEwiChoices(rows, round));
}
