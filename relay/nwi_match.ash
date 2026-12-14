// nwi_match.ash -- turning what somebody typed into one of the prizes.
//
// THE PROBLEM, from the logs this was built from. Players PM the host free
// text, and it is wrong about as often as it is right:
//
//     earthenwaer muffin tin      (earthenware muffin tin)
//     warbear empathy chip        (warbear empathy chip (used))
//     cocoa of youth              (right, but only a fragment of the shelf
//                                  heading the host wrote)
//     peace turkey outline        (right)
//     Tales from the Fireside     (right)
//
// and it arrives mixed in with chatter from the same people in the same
// window -- "also nwiplayercrate may have tried to signup by accidentally
// messaging me a bit ago", "oh my plox. you said turkey! rule breaker!" --
// which must NOT be read as a pick.
//
// AGAINST THE SHELF, NEVER THE ITEM DATABASE. The host asked whether picks
// could be matched against every item in the game. They could, and it would be
// worse in three ways that get steadily more expensive: "mug" is ambiguous
// among thousands of items where it is unique among forty; to_item()'s own
// substring rule misfires in ways a sibling repository has already been bitten
// by; and a match outside the shelf can name something the host has not got to
// give, which is a prize that cannot be sent after the game is over.
//
// Forty candidates is also what makes the matcher EXPLAINABLE. It can say "the
// closest I have are X and Y" because it knows the whole set. Against the
// database it could only guess.
//
// AND EVERY MATCH IS SAID BACK. However it was reached, the player is PM'd the
// item as this read it, so a wrong match is caught by them and not by the
// tally. That is what makes a fuzzy ladder safe to have at all.

import <nwi_shelf.ash>

record nwi_match {
	item what;          // $item[none] when nothing matched
	string how;         // exact | alias | substring | typo
	string [int] near;  // the closest one or two, when nothing matched
	// WHEN IT FOUND SEVERAL, which is a different refusal from finding none.
	// "bean burrito" is on a shelf holding three of them; saying "I couldn't
	// find that" is untrue and leaves the player with nothing to do.
	string [int] several;
};

// --- Tidying up what arrived -------------------------------------------------

// Punctuation out, runs of space collapsed, lower-cased, and a leading article
// dropped. People write "the cocoa of youth" and "Hodgman's blanket".
// Apostrophes and commas are noise for comparing, and leaving them in is how
// "Hodgmans blanket" fails to match the real item, which is spelled with
// one.
// WHAT A PLAYER MAY TYPE AT US, filtered at the door and before anything is
// matched against it.
//
// THIS MUST NOT CHANGE WHAT THE MATCHER SEES, which is a stronger rule than it
// sounds and is why the list below is not shorter. nwiNormal() is already an
// allow list -- "[^a-z0-9 ]+" becomes a space -- and it is a tighter one than
// this; what it is not is a guard on the text that gets STORED in the game
// record and SHOWN on the console. That is what this is for.
//
// So the invariant is nwiNormal(nwiSaidClean(x)) == nwiNormal(x), pinned in
// tests/nwi_nick.test.ash, and two things in here exist only to keep it:
//
//   AN APOSTROPHE IS KEPT, because nwiNormal DELETES it rather than spacing
//   it -- "Hodgman's" has to become "hodgmans" and not "hodgman s". Dropping
//   it here would hand the matcher a space and move every such pick a rung
//   down. Both apostrophes, since chat sends the curly one.
//
//   "&", "#" AND ";" ARE KEPT, which looks wrong on a list meant to be
//   careful. KoL's chat sends an item's quotes as the ENTITY `&quot;` and
//   nwiNormal calls entity_decode() before anything else -- so spacing the
//   "&" would leave the matcher reading the word "quot" in the middle of
//   `"Remember the Trees" Shirt`. That shelf prize is on a real shelf.
//
// EVERYTHING ELSE BECOMES A SPACE, never nothing: a deleted character joins
// two words and "pie-man" would stop matching "pie man".
string NWI_SAID_OK =
	"abcdefghijklmnopqrstuvwxyz"
	+ "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	+ "0123456789"
	+ " '’&#;,.!?()-:\"";

string nwiSaidClean(string said) {
	return nwiOnly(said, NWI_SAID_OK, " ");
}

string nwiNormal(string text) {
	// DECODED FIRST. KoLmafia's items.txt stores HTML entities -- item 9843 is
	// `&quot;Remember the Trees&quot; Shirt` -- so without this every rung below
	// compares a player's words against KoL's markup, and the edit distance of
	// a name carrying two `&quot;` is six characters out before anybody types
	// anything.
	text = text.entity_decode();
	string out = text.to_lower_case();
	// AN APOSTROPHE IS DELETED, everything else becomes a space. The
	// difference is the whole point: "Hodgman's blanket" with the apostrophe
	// turned into a space is "hodgman s blanket", which does not equal the
	// "hodgmans blanket" a player types, and the pick then lands one rung
	// lower by luck rather than by this. KoL's own curly apostrophe gets the
	// same treatment, since chat sends it.
	out = out.replace_string("'", "");
	out = out.replace_string("’", "");
	out = create_matcher("[^a-z0-9 ]+", out).replace_all(" ");
	out = create_matcher("\\s+", out).replace_all(" ");
	out = out.replace_string("  ", " ");
	out = nwiTrim(out);
	if (out.starts_with("the ")) out = out.substring(4);
	if (out.starts_with("a ")) out = out.substring(2);
	if (out.starts_with("an ")) out = out.substring(3);
	return out;
}

// --- How far apart two strings are -------------------------------------------

// Levenshtein, which is the one that handles the mistakes people actually make
// -- "earthenwaer" is two letters transposed, which a substring test cannot
// see at all. Two rows rather than a full matrix: the strings here are item
// names, so the matrix would be tiny either way, but the shelf is walked once
// per pick and the pick arrives on the chat poller's thread.
int nwiDistance(string a, string b) {
	int la = a.length();
	int lb = b.length();
	if (la == 0) return lb;
	if (lb == 0) return la;

	int [int] prev;
	int [int] cur;
	for j from 0 to lb prev[j] = j;

	for i from 1 to la {
		cur[0] = i;
		string ca = a.substring(i - 1, i);
		for j from 1 to lb {
			string cb = b.substring(j - 1, j);
			int sub = prev[j - 1] + (ca == cb ? 0 : 1);
			int del = prev[j] + 1;
			int ins = cur[j - 1] + 1;
			int best = sub;
			if (del < best) best = del;
			if (ins < best) best = ins;
			cur[j] = best;
		}
		for j from 0 to lb prev[j] = cur[j];
	}
	return prev[lb];
}

// WHAT COUNTS AS CLOSE ENOUGH, and it has to scale with length or it is wrong
// at both ends: 2 would let "wand" match "wads" (both four letters, and two
// different prizes), while 2 on "warbear empathy chip (used)" would refuse a
// single fat-fingered letter plus a dropped space.
//
// A fifth of the longer string, at least one, and at most nwiTypoMax().
// Measured against the real picks in the logs: it takes "earthenwaer muffin
// tin" (1) and refuses every pair of distinct shelf items in the fixture.
//
// THE CAP IS THE HOST'S, which is the one lever worth giving them: a host who
// finds this matching things it should not lowers it, and a host who would
// rather refuse than guess sets it to 0, which turns the typo rung off
// altogether and leaves the four exact rungs above it. Hence the floor is
// applied AFTER the cap and not before -- a floor of one over a cap of zero
// would quietly put typo matching back.
int nwiTypoBudget(string a, string b) {
	int most = nwiTypoMax();
	if (most <= 0) return 0;
	int longer = a.length() > b.length() ? a.length() : b.length();
	int budget = longer / 5;
	if (budget < 1) budget = 1;
	if (budget > most) budget = most;
	return budget;
}

// How far away a shelf item may be and still be worth NAMING in a "did you
// mean" line. Three times the length rule, and deliberately NOT capped by
// nwiTypoMax(): a host who turns typo matching off has made rejections more
// common, not less, so the suggestion that goes with a rejection is the last
// thing that should stop working. Setting the cap to 0 would otherwise take
// the budget to 0 and silence every suggestion with it.
int nwiNearRadius(string a, string b) {
	int longer = a.length() > b.length() ? a.length() : b.length();
	int budget = longer / 5;
	if (budget < 1) budget = 1;
	if (budget > 4) budget = 4;
	return budget * 3;
}

// The n closest shelf items by edit distance, for the "did you mean" line.
// Only ones that are at all close: a chatter line matches nothing, and
// answering it with the two least unlike prizes would be nonsense.
string [int] nwiNearest(string want, nwi_prize [item] shelf, int n) {
	string [int] out;
	int found = 0;
	int [item] distance;
	foreach what, prize in shelf {
		int d = nwiDistance(want, nwiNormal(what.to_string()));
		// Close enough to be worth naming, far enough that it was not taken
		// as a match -- see nwiNearRadius above for why this is not the
		// matching budget.
		if (d <= nwiNearRadius(want, nwiNormal(what.to_string()))) {
			distance[what] = d;
		}
	}
	while (found < n && count(distance) > 0) {
		int best = -1;
		item pick = $item[none];
		foreach what, d in distance {
			if (best < 0 || d < best) { best = d; pick = what; }
		}
		if (pick == $item[none]) break;
		out[found] = nwiItemName(pick);
		found = found + 1;
		remove distance[pick];
	}
	return out;
}

// --- The ladder ---------------------------------------------------------------
//
// Each rung is tried only when the one above it found nothing, and every rung
// must land on EXACTLY ONE shelf item. Two candidates is not a match: the
// player is asked which they meant, which costs them a message and costs the
// game nothing, where a guess between two prizes costs somebody theirs.

nwi_match nwiMatch(string said, nwi_prize [item] shelf) {
	nwi_match out;
	string want = nwiNormal(said);
	if (want == "" || count(shelf) == 0) return out;

	// 1. Exactly the item's name.
	foreach what, prize in shelf {
		if (nwiNormal(what.to_string()) == want) {
			out.what = what;
			out.how = "exact";
			return out;
		}
	}

	// 2. KoLmafia's own reading of the name -- but only if it lands on the
	// shelf. to_item() knows the aliases KoL itself uses ("dusty bottle of bad
	// Muscat"), which is worth having; what it must not do is answer with
	// something that is not a prize, and its substring rule will happily do
	// that.
	item guess = said.to_item();
	if (guess != $item[none] && (shelf contains guess)) {
		out.what = guess;
		out.how = "alias";
		return out;
	}

	// 3. One shelf item contains what they wrote, or the other way about.
	// "Hodgman's blanket" is neither -- it is two fragments with a word
	// missing between them -- so this takes the easy half and rung 4 takes
	// the rest.
	item only = $item[none];
	int hits = 0;
	string [int] found;
	foreach what, prize in shelf {
		string name = nwiNormal(what.to_string());
		if (name.contains_text(want) || want.contains_text(name)) {
			only = what;
			hits = hits + 1;
			found[count(found)] = nwiItemName(what);
		}
	}
	if (hits == 1) {
		out.what = only;
		out.how = "substring";
		return out;
	}
	// Kept for the refusal. Several is a thing worth telling somebody.
	if (hits > 1) out.several = found;

	// 3b. Every word they wrote appears in the name, in any order. This is
	// what takes "warbear empathy chip" to "warbear empathy chip (used)" --
	// both real items, which the old example was not -- and it is
	// deliberately strict about the direction: every word of theirs must be in
	// the name, not the reverse, or one word would match half the shelf.
	string [int] words = want.split_string(" ");
	only = $item[none];
	hits = 0;
	string [int] alsoFound;
	foreach what, prize in shelf {
		string name = nwiNormal(what.to_string());
		boolean all = true;
		foreach i, word in words {
			if (word == "") continue;
			if (!name.contains_text(word)) { all = false; break; }
		}
		if (all) {
			only = what;
			hits = hits + 1;
			alsoFound[count(alsoFound)] = nwiItemName(what);
		}
	}
	if (hits == 1) {
		out.what = only;
		out.how = "substring";
		return out;
	}
	if (hits > 1 && count(out.several) == 0) out.several = alsoFound;

	// 4. A typo, by edit distance, and only when one item is closest -- a tie
	// is two prizes that are nearly the same name, which is exactly when
	// guessing is worst.
	int best = -1;
	int ties = 0;
	item closest = $item[none];
	foreach what, prize in shelf {
		int d = nwiDistance(want, nwiNormal(what.to_string()));
		if (best < 0 || d < best) {
			best = d;
			closest = what;
			ties = 1;
		} else if (d == best) {
			ties = ties + 1;
		}
	}
	if (ties == 1 && closest != $item[none]
		&& best <= nwiTypoBudget(want, nwiNormal(closest.to_string()))) {
		out.what = closest;
		out.how = "typo";
		return out;
	}

	// 5. Nothing. Offer the nearest few, which is the whole value of matching
	// against a shelf rather than the item database -- a list this short can
	// be asked about.
	out.near = nwiNearest(want, shelf, nwiNearCount());
	return out;
}

// What to put in the "I couldn't find that" line, or "" when there is nothing
// close enough to suggest -- which is the usual answer for a line of chatter.
// "A", "A or B", "A, B or C" -- commas up to the last one, which takes the
// "or", because three of these used to read "A or B or C".
//
// CAPPED, because the caller cannot promise a short list: a player who sends
// one letter can match a whole shelf, and forty names is four private messages
// nobody reads.
// THE SAME, WITH "and" -- for a list of things that are all true at once (the
// entries that failed) rather than a list of guesses (the near misses). Same
// cap, same reason.
string nwiAndList(string [int] names) {
	int n = count(names);
	if (n == 0) return "";
	int show = n > 6 ? 6 : n;
	string list = "";
	foreach i, name in names {
		if (i >= show) break;
		if (list == "") list = "\"" + name + "\"";
		else if (i == show - 1 && n == show) list = list + " and \"" + name + "\"";
		else list = list + ", \"" + name + "\"";
	}
	if (n > show) list = list + " and " + (n - show) + " more";
	return list;
}

string nwiOrList(string [int] names) {
	int n = count(names);
	if (n == 0) return "";
	int show = n > 6 ? 6 : n;
	string list = "";
	foreach i, name in names {
		if (i >= show) break;
		if (list == "") list = name;
		else if (i == show - 1 && n == show) list = list + " or " + name;
		else list = list + ", " + name;
	}
	if (n > show) list = list + " and " + (n - show) + " more";
	return list;
}

// NAMED, NOT ASKED ABOUT. This was "Did you mean X or Y?" -- a yes-or-no
// question from something that can read nothing but item names, and players
// answered it with "Yes". The wording is nwiSayPickNear()'s now, like every
// other line the game says; the one-suggestion case has its own.
string nwiNearText(string [int] near) {
	if (count(near) == 0) return "";
	string line = count(near) == 1 ? nwiSayPickNearOne() : nwiSayPickNear();
	return nwiFill(line, "items", nwiOrList(near));
}

// What to say when a pick was not taken, which is three different sentences.
//
// SEVERAL IS NOT NONE. "bean burrito" on a shelf holding three of them used to
// get "I couldn't find that on the shelf", which is untrue and leaves the
// player nothing to do but guess again -- which is exactly what happened on
// 2026-11-28.
//
// AND NOTHING CLOSE IS NOT NOTHING TO SAY. nwiNearText() is empty whenever no
// shelf item is within the typo budget, and the host's wording then ended on a
// dangling space: six identical refusals in a row with no information in any
// of them. Now it points at the one thing that always helps, which is the list.
string nwiPickRefusal(nwi_match got, int onShelf) {
	if (count(got.several) > 1) {
		string said = nwiFill(nwiSayPickSeveral(), "items", nwiOrList(got.several));
		return nwiFill(said, "n", count(got.several).to_string());
	}
	string near = nwiNearText(got.near);
	if (near == "") {
		// The same off-switch test the list path makes, for its reason.
		if (nwiShelfCommandOn()) {
			near = nwiFill(nwiSayPickNoneClose(), "command", nwiShelfCommand());
		} else {
			near = nwiSayPickNoneCloseOff();
		}
		near = nwiFill(near, "n", onShelf.to_string());
	}
	return nwiFill(nwiSayPickUnmatched(), "near", near);
}

// THE SAME REFUSAL FOR A RANKED LIST, which cannot borrow the one above.
//
// `nwiSayPickUnmatched()` says "I couldn't find THAT on the shelf", and `that`
// is answerable when one item was sent and unanswerable when five were: a
// player reading it has no way to know which of their five the script choked
// on. So this names the words back. The whole list is refused and nothing is
// recorded -- COwliCK, 2026-12-13 -- so it also has to say that, or a player
// reads a grumble about one entry and assumes the other four went in.
//
// SHARES THE SPLIT AND NOT THE SENTENCES. `several`, `near` and `nothing
// close` are the same three cases nwiPickRefusal() answers, decided the same
// way off the same nwi_match; only the words differ, and they differ because
// the remedy does -- there, send one name; here, send the list again.
// AND THE SAME, WHEN MORE THAN ONE ENTRY FAILED. Separate from the one below
// rather than a fourth branch inside it, because with several failures there
// is nothing useful to say about near misses: they would be about one of the
// failed entries and silent about the rest, which reads as the script having
// only noticed one.
string nwiListRefusalMany(string [int] bad) {
	return nwiFill(nwiSayEwiListRefusedMany(), "words", nwiAndList(bad));
}

string nwiListRefusal(nwi_match got, int onShelf, string words) {
	string line;
	if (count(got.several) > 1) {
		// SEVERAL EXACT HITS, which the pick path has always answered with a
		// sentence of its own and this used to fold into the near-miss one.
		line = nwiFill(nwiSayEwiListSeveral(), "items", nwiOrList(got.several));
		line = nwiFill(line, "n", count(got.several).to_string());
		return nwiFill(line, "words", words);
	}
	if (count(got.near) == 0) {
		// AND ONLY OFFER THE COMMAND IF IT IS ONE. See
		// nwiSayPickNoneCloseOff() for the loop this closes.
		if (nwiShelfCommandOn()) {
			line = nwiFill(nwiSayEwiListRefusedNone(), "command",
				nwiShelfCommand());
		} else {
			line = nwiSayEwiListRefusedNoneOff();
		}
		line = nwiFill(line, "n", onShelf.to_string());
	} else {
		line = count(got.near) == 1
			? nwiSayEwiListRefusedOne()
			: nwiSayEwiListRefused();
		line = nwiFill(line, "items", nwiOrList(got.near));
	}
	return nwiFill(line, "words", words);
}

// --- A ranked list, read ------------------------------------------------------
//
// Everybody Wins It's pick: "spice melange, pottery hat, foul line" in one
// private message, best first. COwliCK, 2026-12-13, on how it arrives:
// "comma separated in chat".
//
// WHY A COMMA AND NOTHING ELSE. A KoL chat message is one line -- there is no
// newline to split on -- and an item name can hold almost anything except a
// comma: KoLmafia's items.txt is tab-separated and `nwi results` is read by
// eye, but the real guarantee is KoL's own, since a comma inside a name would
// break the game's own inventory pages. Semicolons and " and " were considered
// and left out: a player who writes "A and B" gets one failed entry and a
// sentence telling them what to fix, which is better than a separator nobody
// announced quietly doing something else.

record nwi_listread {
	boolean ok;
	int [int] ids;      // resolved, deduplicated, best first
	string named;       // their names in that order, for reading back
	string failed;      // the FIRST entry that could not be read, as typed
	nwi_match near;     // what the matcher made of that entry
	string [int] bad;   // every entry that could not be read, in order
};

nwi_listread nwiReadList(string said, nwi_prize [item] shelf) {
	nwi_listread out;
	boolean [int] seen;
	int n = 0;
	foreach i, piece in said.split_string(",") {
		// NOT MY_NAME'S JOB TO TIDY: trimmed because a comma list is typed
		// by a person and "a, b ,c" is what people type. nwiTrim() is in
		// nwi_prefs.ash now -- four files had their own copy.
		string want = nwiTrim(piece);
		// A TRAILING COMMA IS NOT AN ENTRY. "a, b," and "a,,b" are both things
		// people send, and refusing a list over an empty piece would be
		// refusing it over punctuation.
		if (want == "") continue;
		nwi_match got = nwiMatch(want, shelf);
		if (got.what == $item[none]) {
			// THE WHOLE LIST GOES, which is COwliCK's decision of 2026-12-13
			// over keeping the entries that did read. The reason it is the
			// safer of the two: a player who sent five and had four taken has
			// no way to see which four without reading carefully, and the
			// ranking they get is not the ranking they sent.
			// NOTHING COMES BACK RESOLVED, and the entries that read before
			// this one are thrown away here rather than left in the record
			// for the caller to ignore. `ok` already says not to use them,
			// but a half-filled list in a field named `ids` is the exact
			// confusion the all-or-nothing rule exists to prevent, and the
			// next reader of this record will not be the one who wrote it.
			// EVERY ENTRY THAT FAILED, not the first one. The whole list is
			// discarded either way, so reading to the end costs one loop and
			// saves a player with three bad entries from learning about them
			// one round trip at a time -- which the refusal made worse by
			// saying "with that one fixed".
			// EVERY ENTRY THAT FAILED, not the first one. The whole list is
			// discarded either way, so reading to the end costs one loop and
			// saves a player with three bad entries from learning about them
			// one round trip at a time -- which the refusal made worse by
			// telling them to fix "that one".
			//
			// `failed` STAYS THE FIRST, so the near misses beside it are
			// about the entry it names; `bad` carries them all, and the
			// refusal reads from whichever fits. See nwiListRefusal().
			nwi_listread no;
			no.failed = want;
			no.near = got;
			no.bad[0] = want;
			int b = 1;
			foreach j, rest in said.split_string(",") {
				if (j <= i) continue;
				string more = nwiTrim(rest);
				if (more == "") continue;
				if (nwiMatch(more, shelf).what != $item[none]) continue;
				no.bad[b] = more;
				b = b + 1;
			}
			return no;
		}
		int id = got.what.to_int();
		// DUPLICATES GO QUIETLY. COwliCK, 2026-12-13: "echo back the cleaned
		// up picks to the user but drop silently". A name twice in a list is
		// a rank that cannot be reached -- the first one wins the prize or
		// nobody does -- so there is nothing for a player to decide and
		// nothing worth an extra sentence.
		if (seen contains id) continue;
		seen[id] = true;
		out.ids[n] = id;
		out.named = out.named == ""
			? nwiItemName(got.what)
			: out.named + ", " + nwiItemName(got.what);
		n = n + 1;
	}
	out.ok = n > 0;
	return out;
}
