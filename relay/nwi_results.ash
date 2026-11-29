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
// SPLIT ON ", " AND JOINED AGAIN rather than reaching for nwiJoinNames(),
// which lives in nwi_run.ash with the moves -- importing that here to borrow
// three lines would pull the whole move layer into a reader. The split is safe
// because a KoL name cannot contain a comma, and ", " has no regex character
// in it, which split_string would otherwise read as one.
string nwiResultNames(string joined) {
	string out = "";
	foreach i, name in joined.split_string(", ") {
		if (name == "") continue;
		if (out != "") out = out + ", ";
		out = out + nwiShown(name);
	}
	return out;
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
