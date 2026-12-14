// nwi_history.ash -- every game that has been played, folded for the console.
//
// WHAT IT IS FOR. The record of a game is complete and unreadable: one
// tab-separated line a change, in the order the changes happened, keyed by
// things like "pick:nwiplayertrowel". The questions a host asks are not shaped
// like that -- "what did Dowel end up with", "who else wanted the plover's
// egg", "has anybody ever taken the muffin tin" -- and `nwi results` answers
// the first kind in text. This answers all of them on the page.
//
// IT DECIDES NOTHING, exactly as nwi_results.ash decides nothing. The win is
// nwiTally()'s -- one picker takes the item, two or more and nobody does --
// and those four lines must exist once. This folds a record and writes it out.
//
// NOT IN THE POLL. The console asks nwi_api.ash for the whole state every
// three seconds, and this is the one answer that must never ride along with
// it: it opens every game file on disk, which is 37 of them today and 365 in a
// year of nightly games. It is its own request, made when the host opens the
// section and not again until they ask.
//
// THREE OUTCOMES AND NOT TWO. A prize is won, or contested and nobody gets it,
// or nobody picked it at all -- and the third is the commonest. Across the
// games on record at the time of writing: 68 won, 20 contested, 86 that nobody
// chose. A view with a green row and a red row and nothing else would colour
// half the history as a failure, when nobody lost those at all.

import <nwi_json.ash>
import <nwi_results.ash>
import <nwi_prizes.ash>

// --- One game ------------------------------------------------------------------

// One player, said both ways. See the comment on "playing" below for why both.
void nwiHistoryWho(buffer out, string name) {
	out.append("{\"who\":" + nwiQuote(name));
	out.append(",\"shown\":" + nwiQuote(nwiShown(name)) + "}");
}

// A prize row: what it was, how many, who went for it, and how that ended.
void nwiHistoryPrize(buffer out, boolean first, item what, int qty,
		string pickers, string outcome, string sent) {
	nwiComma(out, first);
	out.append("{\"item\":" + nwiQuote(nwiItemName(what)));
	out.append(",\"qty\":" + qty);
	// Both namings, as the losers box does: `who` is KoL's and `shown` is what
	// the host calls them. The page prints and copies `shown`.
	out.append(",\"who\":" + nwiQuote(pickers));
	out.append(",\"shown\":" + nwiQuote(nwiShownJoined(pickers)));
	out.append(",\"outcome\":" + nwiQuote(outcome));
	out.append(",\"sent\":" + nwiQuote(sent) + "}");
}

void nwiHistoryGame(buffer out, string id) {
	string [string] rows = nwiReadGame(id);
	out.append("{\"id\":" + nwiQuote(id));
	out.append(",\"when\":" + nwiQuote(nwiWhen(id)));
	out.append(",\"phase\":" + nwiQuote(rows contains "phase" ? rows["phase"] : ""));
	// WHICH GAME IT WAS. COwliCK, 2026-12-13: "just mark the mode and show
	// winners." Every game before 2026-12-13 has no `mode` row and is a
	// Nobody Wants It game, which is what nwiEwi() answers for one.
	boolean ewi = nwiEwi(rows);
	out.append(",\"mode\":" + nwiQuote(ewi ? "ewi" : "nwi"));

	nwi_player [string] all = nwiPlayers(rows);
	nwi_pick [string] picks = nwiPicks(rows);
	nwi_list [string] lists = nwiLists(rows);
	nwi_tally got = nwiTally(rows);
	nwi_prize [item] shelf = nwiShelf(rows);

	// BOTH NAMES, EVERY TIME somebody is named. `shown` is what the host calls
	// them and is what the page prints and matches prizes by; `who` is KoL's
	// own, and the search has to find them under it -- a host who only knows
	// somebody as "Dowel" and a host typing the name they see in chat are the
	// same host on different days, and one of them was finding nothing.
	out.append(",\"playing\":[");
	boolean f = true;
	foreach key, who in all {
		if (who.state != "in") continue;
		nwiComma(out, f); f = false;
		nwiHistoryWho(out, who.name);
	}
	out.append("],\"gone\":[");
	f = true;
	foreach key, who in all {
		if (who.state == "in") continue;
		nwiComma(out, f); f = false;
		nwiHistoryWho(out, who.name);
	}
	// In, and never picked anything. A fact about players rather than prizes,
	// so it sits beside them and not in the shelf below. A plain name here:
	// it is a line of text under the shelf and nothing searches it.
	out.append("],\"nopick\":[");
	f = true;
	foreach key, who in all {
		if (who.state != "in") continue;
		// EITHER GAME'S CHOICE COUNTS AS HAVING CHOSEN -- see nwiChoseFrom()
		// in nwi_game.ash, which is here so that an Everybody Wins It game
		// does not come back with every player down as having never picked.
		if (nwiChoseFrom(picks, lists, ewi, key)) continue;
		nwiComma(out, f); f = false;
		out.append(nwiQuote(nwiShown(who.name)));
	}
	out.append("]");

	// THE OTHER GAME'S PRIZES, read off its `won:` rows rather than folded out
	// of picks. Two outcomes where Nobody Wants It has three: a prize was won
	// or it was never given out. "Nobody gets this" cannot happen here -- that
	// is the rule this game exists to not have.
	//
	// `who` IS THE WINNER AND ONLY THE WINNER, which is why the By Item and By
	// Player views skip these games (see nwi_history.js): there, `who` means
	// everybody who wanted it, and a roll's losers are not in the record once
	// the die has landed. Marking the mode and showing the winners is what
	// COwliCK asked for, and a column that quietly means something else in
	// some games is worse than a view that says it leaves them out.
	if (ewi) {
		nwi_won [int] won = nwiEwiWon(rows);
		out.append(",\"prizes\":[");
		f = true;
		foreach what, prize in shelf {
			int key = what.to_int();
			boolean taken = won contains key;
			// ABOUT THIS PRIZE, BY FIELD. The picks path below splits the
			// sent row and requires its id field to match, for the reason
			// written there -- `ok|11107|308` contains "|308" and would read
			// as a row about item 308. This game awards one prize per player
			// (a winner leaves, so nwiEwiContenders stops offering them
			// anything), so there is no reachable case here either; the same
			// split costs the same four lines and the comment can stop being
			// the only thing holding it.
			string ewiSent = "";
			if (taken) {
				string said = nwiPrizeStateIn(rows,
					nwiEwiNameOf(rows, won[key].player));
				string [int] field = said.split_string("\\|");
				if (count(field) > 1 && field[1] == key.to_string()) {
					ewiSent = said;
				}
			}
			nwiHistoryPrize(out, f, what, prize.count,
				taken ? nwiEwiNameOf(rows, won[key].player) : "",
				// `leftover` AND NOT `unwanted`, which is this game's whole
				// difference here: nobody turned these down. A prize four
				// people had at rank two and nobody reached is left over, and
				// the game's own summary row already says "N left over" --
				// so the rows under it saying "unwanted" contradicted the
				// line they were folded beneath.
				taken ? "won" : "leftover",
				ewiSent);
			f = false;
		}
		// WON BUT NOT ON THE FINAL SHELF, the same case the picks path handles
		// below and for its reason: a shelf read twice would otherwise lose
		// half the game.
		foreach key, win in won {
			if (shelf contains key.to_item()) continue;
			nwiHistoryPrize(out, f, key.to_item(), 0,
				nwiEwiNameOf(rows, win.player), "won", "");
			f = false;
		}
		out.append("]}");
		return;
	}

	out.append(",\"prizes\":[");
	f = true;
	foreach what, prize in shelf {
		string key = what.to_int().to_string();
		boolean wanted = got.pickedBy contains key;
		string pickers = wanted ? got.pickedBy[key] : "";
		// ONE PICKER IS A WIN, two or more and nobody gets it, none at all and
		// nobody wanted it. nwiTally() has already decided the first two; the
		// third is the shelf less everything anybody chose.
		string outcome = !wanted ? "unwanted"
			: (pickers.contains_text(", ") ? "nobody" : "won");
		string sent = "";
		if (outcome == "won") {
			string said = nwiPrizeStateIn(rows, pickers);
			// Only when it is about THIS prize: a winner can only win one, but
			// a record from a game that was re-run could say otherwise.
			//
			// BY FIELD, NOT BY SUBSTRING. A sent row is state|id|count, so
			// contains_text("|" + key) also matched the COUNT -- `ok|11107|308`
			// contains "|308" and would have read as a row about item 308. No
			// reachable case today, because a winner has one pick and so one
			// sent row, but the test was weaker than the comment above it
			// claimed and the fix costs a split.
			string [int] field = said.split_string("\\|");
			if (count(field) > 1 && field[1] == key) sent = said;
		}
		nwiHistoryPrize(out, f, what, prize.count, pickers, outcome, sent);
		f = false;
	}
	// PICKED BUT NOT ON THE FINAL SHELF -- an earlier shelf generation, almost
	// always. Shown rather than dropped: the pick happened, and a game whose
	// shelf was read twice would otherwise lose half its story.
	foreach key, who in got.pickedBy {
		item what = key.to_int().to_item();
		if (shelf contains what) continue;
		nwiHistoryPrize(out, f, what, 0, who,
			who.contains_text(", ") ? "nobody" : "won", "");
		f = false;
	}
	out.append("]}");
}

// --- All of them ----------------------------------------------------------------

// NEWEST FIRST, because the question is almost always about last night.
//
// From the INDEX and not the directory: ASH cannot list a folder, which is why
// nwiIndexGame() exists -- and it is also the more correct answer, since the
// fixture games the test suites leave on disk were never opened as games and
// are not in it.
string nwiHistoryJSON() {
	buffer out;
	out.append("{\"ok\":true,\"games\":[");
	string [int] ids = nwiGameIds();
	boolean first = true;
	for i from count(ids) - 1 downto 0 {
		nwiComma(out, first);
		first = false;
		nwiHistoryGame(out, ids[i]);
	}
	out.append("]}");
	return out.to_string();
}
