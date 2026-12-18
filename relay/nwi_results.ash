// nwi_results.ash -- what happened, in every game that has been played.
//
// WHAT IT IS FOR. A game's record is complete and unreadable: one
// tab-separated line a change, in the order the changes happened, keyed by
// things like "pick:nwiplayertrowel". The host's questions are not shaped like
// that -- "what did Dowel end up with", "who else wanted the plover's egg",
// "was that the night of the muffin tins" -- and every one of them is a
// question about games that finished weeks ago.
//
// IT DECIDES NOTHING. The win is nwiTally()'s, on rows this hands it: exactly
// one picker takes the item, two or more and nobody does. Those are four lines
// in nwi_game.ash and they must exist once, so this folds a record and formats
// what comes back and no more than that. A results view that worked out its
// own winners would be the same rule written twice, and the day they disagreed
// the one nobody was reading would be right.
//
// A NICKNAME IS READ NOW, NOT AS IT WAS. Searching for what you call somebody
// today finds the games they played before you ever shortened their name,
// which is what a host means by "find Spile's games". It does mean a renamed
// player's old games read under the new name, and that is the same choice.

import <nwi_shelf.ash>
import <nwi_ewi.ash>

// --- Saying when -------------------------------------------------------------

// A game's id is yyyyMMddHHmmss, which is how it sorts and not how it reads.
string nwiWhen(string id) {
	if (id.length() < 12) return id;
	return id.substring(0, 4) + "-" + id.substring(4, 6) + "-" + id.substring(6, 8)
		+ " " + id.substring(8, 10) + ":" + id.substring(10, 12);
}

// Columns, since ASH has no printf and a ragged list of forty winners is a
// list nobody reads down.
string nwiPad(string text, int width) {
	string out = text;
	while (out.length() < width) out = out + " ";
	return out;
}

string nwiCount(int n, string one, string many) {
	return n + " " + (n == 1 ? one : many);
}

// --- One game ----------------------------------------------------------------

// A tally's comma-joined picker list, said the way the host says names.
//
// NOW ONE LINE, and the three it used to be live in nwi_prefs.ash as
// nwiShownJoined(). They were written here first, with a note explaining that
// borrowing nwiJoinNames() from nwi_run.ash would pull the whole move layer
// into a reader -- which was right about nwi_run and wrong about where the
// lines belonged. The page needed the same fold for the losers box, and a
// second copy of it is how two lists of the same people start disagreeing.
// nwi_prefs.ash is already underneath everything.
string nwiResultNames(string joined) {
	return nwiShownJoined(joined);
}

string [int] nwiResultLines(string id) {
	string [int] out;
	string [string] rows = nwiReadGame(id);
	if (count(rows) == 0) {
		out[0] = nwiWhen(id) + "  --  no record kept";
		return out;
	}

	nwi_player [string] all = nwiPlayers(rows);
	nwi_pick [string] picks = nwiPicks(rows);
	nwi_tally got = nwiTally(rows);

	int playing = 0;
	foreach key, who in all if (who.state == "in") playing = playing + 1;

	// THE OTHER GAME, SAID AND NOT FOLDED. COwliCK, 2026-12-13, on what
	// looking back at an Everybody Wins It game should show: "just mark the
	// mode and show winners."
	//
	// ITS OWN BRANCH AND AN EARLY RETURN, because every line below this is
	// built out of nwiTally() -- winners, contested, "no pick" -- and a game
	// that wrote `list:` rows instead of `pick:` ones would come out of it as
	// a game where nothing happened: nought won, nought contested, everybody
	// down as having never picked.
	if (nwiEwi(rows)) {
		nwi_won [int] won = nwiEwiWon(rows);
		nwi_prize [item] ewiShelf = nwiShelf(rows);
		string ewiHead = nwiWhen(id) + "  --  Everybody Wins It, "
			+ nwiCount(playing, "player", "players") + ", "
			+ count(won) + " won";
		// LEFTOVERS, NOT SHELF MINUS WON. A send takes the prize out of the
		// Display Case (take_display, see nwiSendPrize), so a shelf read
		// again mid-game comes back as a generation that is missing exactly
		// the prizes already awarded -- and the subtraction then counts them
		// twice and goes NEGATIVE. nwiEwiLeftovers() is shelf-minus-won by
		// construction, equals the subtraction whenever the two agree, and is
		// what `nwi status` and the history row already count, so all three
		// stop disagreeing. The history code on this same branch handles the
		// same re-read for the same reason; see "WON BUT NOT ON THE FINAL
		// SHELF" in nwi_history.ash.
		int ewiLeft = count(nwiEwiLeftovers(rows));
		if (ewiLeft > 0) {
			ewiHead = ewiHead + ", " + ewiLeft + " not given out";
		}
		out[count(out)] = ewiHead;
		foreach what, win in won {
			out[count(out)] = "    "
				+ nwiPad(win.how == "roll" ? "a roll" : "won", 9)
				+ nwiPad(nwiShown(nwiEwiNameOf(rows, win.player)), 16)
				+ nwiPrizeNameOf(what);
		}
		// WHOEVER WON NOTHING, which in this game is the thing worth seeing:
		// it is named for everybody winning, so a game that left somebody out
		// is a game that did not come true to its name and the host should be
		// able to find it again.
		string empty = "";
		foreach key in nwiEwiPlaying(rows) {
			if (empty != "") empty = empty + ", ";
			empty = empty + nwiShown(nwiEwiNameOf(rows, key));
		}
		if (empty != "") out[count(out)] = "    " + nwiPad("nothing", 9) + empty;
		return out;
	}

	// WHAT NOBODY PICKED AT ALL, which is a different thing from what two
	// people picked and the game is named after. The shelf is in the record
	// the same way the picks are, so this is the shelf less everything
	// anybody chose -- got.pickedBy holds exactly the items somebody in the
	// game put their name to.
	nwi_prize [item] shelf = nwiShelf(rows);
	item [int] unwanted;
	foreach what, prize in shelf {
		if (got.pickedBy contains what.to_int().to_string()) continue;
		unwanted[count(unwanted)] = what;
	}

	string head = nwiWhen(id) + "  --  "
		+ nwiCount(playing, "player", "players") + ", "
		+ count(got.winners) + " won, "
		+ count(got.contested) + " contested";
	// Only when there was a shelf to count against. A game abandoned before
	// the Display Case was read has no prizes, and "0 unwanted" would read as
	// a fact about it rather than as the absence of one.
	if (count(shelf) > 0) head = head + ", " + count(unwanted) + " unwanted";
	out[count(out)] = head;

	foreach i, who in got.winners {
		item what = got.won[who.to_lower_case()].to_item();
		out[count(out)] = "    " + nwiPad("won", 9) + nwiPad(nwiShown(who), 16)
			+ nwiItemName(what);
	}

	// WHO ELSE WANTED IT is the half a winners list never says, and the half
	// the host tells the story from.
	foreach i, id2 in got.contested {
		item what = id2.to_int().to_item();
		string wanted = got.pickedBy contains id2 ? got.pickedBy[id2] : "";
		out[count(out)] = "    " + nwiPad("nobody", 9)
			+ nwiPad(nwiResultNames(wanted), 16) + nwiItemName(what);
	}

	foreach i, going in unwanted {
		out[count(out)] = "    " + nwiPad("unwanted", 9) + nwiPad("", 16) + nwiItemName(going);
	}

	string quiet = "";
	foreach key, who in all {
		if (who.state != "in") continue;
		if ((picks contains key) && picks[key].item > 0) continue;
		if (quiet != "") quiet = quiet + ", ";
		quiet = quiet + nwiShown(who.name);
	}
	if (quiet != "") out[count(out)] = "    " + nwiPad("no pick", 9) + quiet;

	return out;
}

// --- Finding one --------------------------------------------------------------

// Date, KoL name, nickname or item, in one box. A host looking for a game has
// one of those in mind and does not want to say which.
boolean nwiResultMatches(string id, string text) {
	if (text == "") return true;
	string want = text.to_lower_case();

	// BOTH SPELLINGS OF THE DATE. The id is 20261128094344 and the page says
	// 2026-11-28; somebody searching has one or the other in their head.
	if (id.to_lower_case().contains_text(want)) return true;
	if (nwiWhen(id).to_lower_case().contains_text(want)) return true;

	string [string] rows = nwiReadGame(id);
	if (count(rows) == 0) return false;

	foreach key, who in nwiPlayers(rows) {
		if (who.name.to_lower_case().contains_text(want)) return true;
		if (nwiShown(who.name).to_lower_case().contains_text(want)) return true;
	}

	foreach key, pick in nwiPicks(rows) {
		if (pick.item < 1) continue;
		if (nwiItemName(pick.item.to_item()).to_lower_case().contains_text(want)) {
			return true;
		}
	}

	// AND THE SHELF, not only what was picked off it. Searching for a prize
	// should find the night it was put out even if -- especially if -- nobody
	// wanted it.
	foreach what, prize in nwiShelf(rows) {
		if (nwiItemName(what).to_lower_case().contains_text(want)) return true;
	}
	return false;
}

// --- The report ---------------------------------------------------------------

int NWI_RESULTS_SHOWN = 10;

// Newest first, because the question is almost always about last night.
string [int] nwiResultsReport(string text, boolean everything) {
	string [int] out;
	string [int] ids = nwiGameIds();
	if (count(ids) == 0) {
		out[0] = "No games on record yet.";
		return out;
	}

	string [int] found;
	for i from count(ids) - 1 downto 0 {
		if (nwiResultMatches(ids[i], text)) found[count(found)] = ids[i];
	}

	if (count(found) == 0) {
		out[0] = text == ""
			? "No games on record yet."
			: "Nothing matching \"" + text + "\" in "
				+ nwiCount(count(ids), "game", "games") + ".";
		return out;
	}

	int shown = 0;
	foreach i, id in found {
		if (!everything && shown >= NWI_RESULTS_SHOWN) break;
		if (shown > 0) out[count(out)] = "";
		foreach j, line in nwiResultLines(id) out[count(out)] = line;
		shown = shown + 1;
	}

	out[count(out)] = "";
	string tail = shown + " of " + nwiCount(count(ids), "game", "games");
	if (shown < count(found)) {
		tail = tail + ", " + (count(found) - shown) + " more match"
			+ " -- `nwi results all" + (text == "" ? "" : " " + text) + "`";
	}
	out[count(out)] = tail + ".";
	return out;
}
