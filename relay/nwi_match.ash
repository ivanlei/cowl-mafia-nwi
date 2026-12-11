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
	// trim
	while (out.starts_with(" ")) out = out.substring(1);
	while (out.ends_with(" ")) out = out.substring(0, out.length() - 1);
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
		near = nwiFill(nwiSayPickNoneClose(), "command", nwiShelfCommand());
		near = nwiFill(near, "n", onShelf.to_string());
	}
	return nwiFill(nwiSayPickUnmatched(), "near", near);
}
