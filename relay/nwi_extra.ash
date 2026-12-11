// nwi_extra.ash -- the two kinds of prize that are not what they look like.
//
// A MYSTERY REPLACES, A BONUS ADDS. That is the whole of it, and everything
// else here falls out of those two sentences:
//
//   normal   the shelf item goes, as it always has.
//   mystery  the shelf item does NOT go. Something else does, and nothing
//            said out loud ever names it -- the reveal is in the kmail the
//            winner opens. Ryu Gin puts a white elephant or a box on the
//            shelf: "Those are both mystery boxes... They represent mystery
//            prizes... yeah, just something fun from my prizes."
//   bonus    the shelf item goes AND so do the extras, and the extras are
//            named everywhere -- in the !shelf kmail and in both winner
//            announcements. "like last week giving out all 10 of the hells
//            bells outfit parts would have been a fun prize."
//
// THE TOKEN IS NEVER MAILED AND THE REPLACEMENT ALWAYS IS. Which is the thing
// to keep hold of while reading the rest of this: a mystery's white elephant
// stays in the host's Display Case for ever, so none of the case-handling or
// the mailability checks apply to it -- they apply to the REPLACEMENT, which
// is the item that actually has to reach somebody.
//
// KEYED BY ITEM ID AND NOT BY SHELF GENERATION, which is the one decision here
// that is not obvious. nwiShelfFetch() writes the whole shelf under a new
// generation number every time it is read, so that a prize taken off the shelf
// stops being pickable (see nwi_shelf.ash). Re-reading the shelf mid-game is
// ordinary -- "a few more players than I expected. Give me like 5 min to toss
// in some more prizes" -- and if these rows were generation-keyed, every
// refresh would quietly throw away the mystery boxes the host had just spent
// ten minutes setting up. So they are keyed by the item alone, and an item
// that leaves the shelf leaves a row nothing reads, the same way old shelf
// generations are already left in place.
//
// AND BY ID RATHER THAN BY ITEM, for the reason the tally records ids: a
// KoLmafia whose item data is older than the prize cannot turn the id into an
// item at all, and 2026-12-06 is what that costs -- a prize that could not be
// resolved was described, recorded and announced as nothing.

import <nwi_game.ash>

string NWI_NORMAL = "normal";
string NWI_MYSTERY = "mystery";
string NWI_BONUS = "bonus";

// ONE ITEM AND HOW MANY, AND IN A LIST RATHER THAN A MAP.
//
// `int [int]` keyed by item id would have been the obvious shape and it is the
// wrong one: an ASH map iterates in KEY order, so a bonus of three outfit
// pieces would be read back sorted by item id rather than in the order the
// host typed them -- and that order is what the !shelf kmail and the
// announcement print. Keyed by position instead, which an int-keyed map
// iterates in exactly as well, and the order survives.
record nwi_part {
	int id;
	int many;
};

record nwi_extra {
	string kind;            // NWI_NORMAL, NWI_MYSTERY or NWI_BONUS
	nwi_part [int] items;   // by position, so the host's order is kept
};

// WHAT A WINNER IS OWED, which is the one answer the send, the prize kmail,
// the !shelf listing and both announcements all have to agree about. Worked
// out once, here, so they cannot drift apart.
record nwi_owed {
	nwi_part [int] items;   // the shelf item first, when there is one
	boolean mystery;
	boolean bonus;
};

string nwiExtraKey(int id) {
	return "extra:" + id;
}

// --- The row ----------------------------------------------------------------

// A LIST OF ITEMS AND COUNTS, which is the half of this shape that two
// different rows need: `extra:` carries one behind its kind word, and `gave:`
// (nwi_prizes.ash) is one on its own.
//
//     6789,1|4321,2
//
// "|" between entries and "," inside one. Neither can appear in either half --
// both are integers -- so nothing has to be escaped and nothing has to be
// guessed at when reading it back.
string nwiPartsRow(nwi_part [int] parts) {
	string out = "";
	foreach i, part in parts {
		if (part.id == 0) continue;
		if (out != "") out = out + "|";
		out = out + part.id + "," + (part.many < 1 ? 1 : part.many);
	}
	return out;
}

// ANYTHING THAT IS NOT A PAIR OF INTEGERS IS SKIPPED, not guessed at. This is
// read out of a file a host may have edited by hand; a half-written entry that
// turned into item 0 or a count of nought would be a prize nobody could see
// was missing.
nwi_part [int] nwiPartsOf(string value) {
	nwi_part [int] out;
	foreach i, piece in value.split_string("\\|") {
		string [int] both = piece.split_string(",");
		if (count(both) < 2) continue;
		if (!both[0].is_integer() || !both[1].is_integer()) continue;
		int id = both[0].to_int();
		if (id == 0) continue;
		int many = both[1].to_int();
		nwi_part part;
		part.id = id;
		part.many = many < 1 ? 1 : many;
		out[count(out)] = part;
	}
	return out;
}

// ONE PLACE THE ROW IS SPELLED, the same rule nwiSentRow() keeps and for the
// same reason: a reader cannot be checked against a writer that is several
// different string concatenations.
//
//     mystery|6789,1|4321,2
//     bonus|1111,1
//     normal
string nwiExtraRow(nwi_extra e) {
	string kind = e.kind == "" ? NWI_NORMAL : e.kind;
	string parts = nwiPartsRow(e.items);
	return parts == "" ? kind : kind + "|" + parts;
}

// AN UNKNOWN KIND READS AS NORMAL, rather than as an error or as itself.
//
// This is read out of a file that a host may have edited by hand and that a
// future version of this script may have written -- and the failure that
// matters is the one where a prize quietly stops being sent. Normal is the
// only reading where the shelf item still goes out, so it is the only safe
// thing to fall back to.
nwi_extra nwiExtraOf(string value) {
	nwi_extra out;
	out.kind = NWI_NORMAL;
	int bar = value.index_of("|");
	string kind = (bar < 0 ? value : value.substring(0, bar)).to_lower_case();
	if (kind == NWI_MYSTERY || kind == NWI_BONUS) out.kind = kind;
	if (bar >= 0) out.items = nwiPartsOf(value.substring(bar + 1));
	return out;
}

// Every configured prize in a game's record, by the shelf item's id.
//
// Rows as a parameter, the shape every folder of a record in this repository
// takes (nwiPlayers, nwiShelf, nwiAnnounced): a game that is over has to be
// readable the same way the running one is.
nwi_extra [int] nwiExtras(string [string] rows) {
	nwi_extra [int] out;
	foreach key, value in rows {
		if (!key.starts_with("extra:")) continue;
		string id = key.substring(6);
		if (!id.is_integer()) continue;
		nwi_extra e = nwiExtraOf(value);
		// A ROW THAT SAYS `normal` IS NOT A CONFIGURED PRIZE. It is how a host
		// takes a mystery back off, and the record is append-only so it cannot
		// be deleted -- a later line saying `normal` is the only way to undo
		// one. Leaving it out here means every reader can ask `contains`
		// rather than remembering to check the kind as well.
		if (e.kind == NWI_NORMAL) continue;
		out[id.to_int()] = e;
	}
	return out;
}

nwi_extra [int] nwiExtras() {
	return nwiExtras(nwiRead());
}

// --- What may be saved ------------------------------------------------------

// A MYSTERY WITH NOTHING TO SEND IS A PRIZE OF NOTHING, and the record never
// holds one. COwliCK, 2026-12-09: "we shouldn't let a mystery without a
// replacement item be set/saved."
//
// Refused at the save rather than warned about at the shelf, which is a real
// difference and not a stylistic one: a warning is a state the record CAN
// reach, which means every reader downstream has to cope with it and the host
// has to notice a line. A refusal means the state does not exist.
//
// The same rule covers an empty bonus, which would have the !shelf kmail
// promise a BoNuS PrIzE and then name nothing.
//
// Returns the reason, or "" when it is fine -- the shape nwiSendRefused() and
// the moves use, so the console has a sentence to show rather than a boolean
// to interpret.
string nwiExtraRefusal(nwi_extra e) {
	if (e.kind == NWI_NORMAL || e.kind == "") return "";
	if (count(e.items) == 0) {
		return e.kind == NWI_MYSTERY
			? "a mystery has to have something to send in place of the prize"
			+ " on the shelf -- name at least one item"
			: "a bonus has to have something to send along with the prize --"
			+ " name at least one item";
	}
	foreach i, part in e.items {
		item what = part.id.to_item();
		// AN ITEM THIS KoLmafia CANNOT RESOLVE, which is the 2026-12-06 shape:
		// the build's item data is older than the item. It is refused here
		// rather than at the send, because the host is choosing it now and can
		// choose something else; at the send it is a winner left unpaid.
		if (what == $item[none]) {
			return "this KoLmafia does not know item " + part.id + ", so it"
				+ " cannot send it. Update KoLmafia, or pick something else.";
		}
		// KoL WILL NOT ATTACH IT. TransferItemRequest.generateSubInstances()
		// drops an attachment failing isGiftable() -- TRADEABLE || GIFT -- and
		// sendEmpty is true, so the kmail goes out with nothing in it and
		// KoLmafia reports "Message sent".
		//
		// The suggestion list does not offer these at all, so the only way to
		// name one is to type it -- and the honest moment to say KoL will not
		// mail it is while the host is still choosing.
		if (!is_giftable(what)) {
			return nwiItemName(what) + " cannot be mailed -- KoL will not"
				+ " attach it to a kmail. Pick something else.";
		}
	}
	return "";
}

// --- What a winner is owed --------------------------------------------------

// THE SHELF COUNT IS GIVEN RATHER THAN LOOKED UP, so that this file imports
// nothing but the record. nwiPrizeCountOf() lives in nwi_prizes.ash, which
// imports nwi_shelf.ash, which imports this -- asking for it here would be a
// cycle. The caller has the shelf in its hand anyway.
nwi_owed nwiOwedOf(nwi_extra [int] extras, int prizeId, int shelfCount) {
	nwi_owed out;
	int many = shelfCount < 1 ? 1 : shelfCount;

	nwi_extra e;
	e.kind = NWI_NORMAL;
	if (extras contains prizeId) e = extras[prizeId];

	out.mystery = e.kind == NWI_MYSTERY;
	out.bonus = e.kind == NWI_BONUS;

	// THE SHELF ITEM FIRST, except for a mystery, which does not send it at
	// all. First because it is the prize everybody has been told about, and
	// the kmail's attachment order is the order the winner reads.
	if (!out.mystery) {
		nwi_part prize;
		prize.id = prizeId;
		prize.many = many;
		out.items[count(out.items)] = prize;
	}

	// THE REPLACEMENTS ARE NOT MULTIPLIED BY THE SHELF STACK.
	//
	// A shelf holding two white elephants is still ONE mystery, because only
	// one person can ever win a prize -- two people picking it is a collision
	// and nobody gets it. The stack count is a fact about the token, and the
	// token is not what is being sent. Multiplying here would hand out two of
	// everything the host listed, which is the sort of mistake that is only
	// visible after the kmail has gone.
	foreach i, part in e.items {
		out.items[count(out.items)] = part;
	}
	return out;
}

// --- Saying what they are ---------------------------------------------------

// The extras written out for somebody to read:
//
//     hell's bells pants, hell's bells shoes (2)
//
// A COUNT ONLY WHERE THERE IS MORE THAN ONE, the convention nwiShelfListOf()
// already keeps: "(1)" after every name is noise, and the thing anybody is
// scanning for is the name.
//
// Named through nwiPrizeNameOf(), so an item this KoLmafia cannot resolve
// reads as "item #12404" rather than as the word "none" -- which is a thing a
// host would otherwise read out loud in a channel.
string nwiExtraList(nwi_part [int] parts) {
	string out = "";
	foreach i, part in parts {
		if (out != "") out = out + ", ";
		out = out + nwiPrizeNameOf(part.id);
		if (part.many > 1) out = out + " (" + part.many + ")";
	}
	return out;
}

string nwiExtraList(nwi_extra e) {
	return nwiExtraList(e.items);
}
