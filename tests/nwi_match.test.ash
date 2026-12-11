// tests/nwi_match.test.ash -- reading a pick the way a player actually sends one.
//
// Run from inside KoLmafia:  call tests/nwi_match.test.ash
//
// WHAT IT IS FOR. This is the one place in the game where the script decides
// something nobody can check afterwards. A wrong match is not a crash and not
// a blank page: it is a plausible prize going to the wrong person, or two
// people colliding on an item only one of them named, and the only trace is a
// player saying "but I asked for the other one".
//
// So every case below is a real line out of the /talkie and PM logs this was
// built from, or the shape of one, and the shelf is a real shelf -- items that
// have actually been NWI prizes. Three kinds of case, and the third is the one
// that matters most:
//
//   it matches what it should;
//   it matches what it should through a typo or a fragment;
//   IT REFUSES what is not a pick at all. Players chat to the host in the same
//   window they send picks in -- "oh my plox. you said turkey! rule breaker!"
//   -- and a matcher eager enough to find "turkey" in that has entered
//   somebody for a prize they never asked for.

import <nwi_match.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

// A shelf is a map, built one item at a time. Taking $items[...] as a
// parameter would mean naming the type of a plural constant, which is an
// aggregate of booleans rather than the item[int] it reads as.
void stock(nwi_prize [item] shelf, item what) {
	nwi_prize prize;
	prize.what = what;
	prize.count = 1;
	shelf[what] = prize;
}

void main() {
	// A shelf of twelve, the size the host stocks for a middling game.
	nwi_prize [item] shelf;
	foreach what in $items[
		earthenware muffin tin,
		Hodgman's blanket,
		cocoa of youth,
		peace turkey outline,
		Tales from the Fireside,
		warbear empathy chip,
		Frosty's frosty mug,
		fudge spork,
		gift card,
		boxed Apriling band helmet,
		grimstone mask,
		karma shawarma
	] stock(shelf, what);
	check("the shelf is the size it should be", count(shelf), 12);

	string reads(string said) {
		nwi_match got = nwiMatch(said, shelf);
		return got.what == $item[none] ? "(none)" : got.what.to_string();
	}
	string how(string said) {
		return nwiMatch(said, shelf).how;
	}

	// --- Said exactly, which is most of them --------------------------------

	check("an exact name", reads("Hodgman's blanket"), "Hodgman's blanket");
	check("and it says so", how("Hodgman's blanket"), "exact");
	check("punctuation and case are noise", reads("hodgmans blanket"),
		"Hodgman's blanket");
	// AND BY THE EXACT RUNG, which is the half that pins the stripping. With
	// the apostrophe left in, this still lands on the right item -- one rung
	// lower, as a typo -- so checking only the answer would miss it entirely.
	// It did: dropping the punctuation strip from nwiNormal() was a planted
	// fault this test passed.
	check("stripped before matching, not guessed at afterwards",
		how("hodgmans blanket"), "exact");
	check("a title", reads("Tales from the Fireside"), "Tales from the Fireside");
	check("a leading article is dropped", reads("the cocoa of youth"),
		"cocoa of youth");

	// --- A typo -------------------------------------------------------------
	//
	// the author's own pick on 2026-11-22, two letters transposed.
	check("earthenwaer muffin tin", reads("earthenwaer muffin tin"),
		"earthenware muffin tin");
	check("by the typo rung", how("earthenwaer muffin tin"), "typo");
	check("a plural", reads("fudge sporks"), "fudge spork");
	// AND NOT A DIFFERENT WORD. "sport" is one letter from "spork" and five
	// from the prize's actual name, which is what the budget scaling is for:
	// a flat allowance generous enough for a long name lets a short wrong
	// word in.
	check("a word that is merely similar", reads("sport"), "(none)");

	// --- A fragment ---------------------------------------------------------
	//
	// People drop the words that feel like packaging. "boxed" is exactly that.
	check("a name with a word missing", reads("apriling band helmet"),
		"boxed Apriling band helmet");
	check("one distinctive word", reads("shawarma"), "karma shawarma");
	check("and a word that is only in one name", reads("mug"),
		"Frosty's frosty mug");

	// --- What it must refuse -------------------------------------------------
	//
	// REAL CHATTER, both of these, sent to the host during a game. The first
	// contains the word "turkey" and the shelf has a turkey in it, which is
	// exactly the trap.
	check("chatter with a prize's word in it",
		reads("oh my plox. you said turkey! rule breaker!"), "(none)");
	check("chatter about somebody else",
		reads("also nwiplayercrate may have tried to signup by accidentally messaging me a bit ago"),
		"(none)");
	check("a signup line sent in the wrong phase",
		reads("please sign me up"), "(none)");
	check("nothing at all", reads(""), "(none)");

	// --- Two prizes that are nearly the same name ----------------------------
	//
	// The case the ladder exists for. With both chips on the shelf, the exact
	// name must still take the plain one, and a fragment common to both must
	// take neither.
	// Two pairs of near-identical names, which is where a fuzzy match goes
	// wrong if it is going to.
	nwi_prize [item] pair;
	foreach what in $items[
		warbear empathy chip,
		warbear empathy chip (used),
		peace turkey outline,
		fist turkey outline
	] stock(pair, what);
	nwi_match chip = nwiMatch("warbear empathy chip", pair);
	check("an exact name beats its near-twin",
		chip.what.to_string(), "warbear empathy chip");
	check("by the exact rung", chip.how, "exact");
	nwi_match vague = nwiMatch("chip", pair);
	check("a fragment both share matches neither",
		vague.what == $item[none] ? "(none)" : vague.what.to_string(), "(none)");
	nwi_match outline = nwiMatch("turkey outline", pair);
	check("and so does one both outlines share",
		outline.what == $item[none] ? "(none)" : outline.what.to_string(), "(none)");
	// AND IT SAYS WHAT IT WAS BETWEEN, which is the whole point of matching
	// against a shelf rather than the item database.
	check("the refusal names the candidates", count(outline.near) >= 2, true);

	// --- An empty shelf ------------------------------------------------------
	//
	// Picks arrive before the host has stocked anything; nwi_game holds those
	// rather than refusing them, but the matcher still has to answer.
	nwi_prize [item] nothing;
	check("no shelf, no match",
		nwiMatch("cocoa of youth", nothing).what == $item[none] ? "(none)" : "?",
		"(none)");

	// --- The budget ----------------------------------------------------------
	//
	// Stated here because it is a judgement rather than a fact: a fifth of the
	// longer string, at least one and at most four.
	check("a short name gets one letter of slack", nwiTypoBudget("wand", "wads"), 1);
	check("a long one gets four", nwiTypoBudget("boxed Apriling band helmet", ""), 4);

	// --- And the cap is the host's -------------------------------------------
	//
	// nwiTypoMax() narrows the budget above. The case that matters is 0, which
	// turns the typo rung OFF rather than making it slightly stricter -- and
	// which the floor of one would quietly undo if it were applied last.

	string wasMax = get_property("nwiTypoMax");
	string wasNear = get_property("nwiNearCount");

	set_property("nwiTypoMax", "2");
	check("the cap narrows a long name's budget",
		nwiTypoBudget("boxed Apriling band helmet", ""), 2);
	check("and leaves a short one alone", nwiTypoBudget("wand", "wads"), 1);

	set_property("nwiTypoMax", "0");
	check("zero is no slack at all", nwiTypoBudget("wand", "wads"), 0);
	nwi_prize [item] strict;
	foreach what in $items[earthenware muffin tin, cocoa of youth] stock(strict, what);
	check("so a typo is refused",
		nwiMatch("earthenwaer muffin tin", strict).what == $item[none] ? "(none)" : "?",
		"(none)");
	// THE SUGGESTION STILL WORKS, which is the point of nwiNearRadius being
	// its own rule: turning matching off makes rejections commoner, so the
	// line that goes with a rejection is the last thing that should stop.
	check("but it is still told what was nearly meant",
		nwiNearText(nwiMatch("earthenwaer muffin tin", strict).near),
		"The closest I have is earthenware muffin tin. Send that name if it is"
		+ " the one you want.");
	check("and the exact rungs are untouched",
		nwiMatch("cocoa of youth", strict).what.to_string(), "cocoa of youth");

	// How many a rejection names, checked while the typo rung is still off so
	// that there is certainly a rejection to name them on.
	set_property("nwiNearCount", "1");
	check("the host says how many are offered",
		count(nwiMatch("earthenwaer muffin tin", strict).near), 1);
	set_property("nwiNearCount", "3");
	check("and asking for more than the shelf holds is not an error",
		count(nwiMatch("earthenwaer muffin tin", strict).near) <= 2, true);
	set_property("nwiNearCount", wasNear);
	set_property("nwiTypoMax", wasMax);

	// --- How a list of them reads ----------------------------------------------
	//
	// A list, and the last one takes the "or": three of these used to read
	// "A or B or C".
	//
	// AND NOT ONE OF THEM IS A QUESTION, which is the thing this block is
	// really pinning now. These lines read "Did you mean X or Y?" until
	// 2026-12-11, and players answered them -- "Yes", "No" -- to a matcher
	// that can read nothing but item names. Every sentence here has to say
	// what to SEND, so a reply to it is a pick or nothing.

	string [int] one;
	one[0] = "breakfast mess";
	check("one is named, not asked about", nwiNearText(one),
		"The closest I have is breakfast mess. Send that name if it is the one"
		+ " you want.");
	string [int] two;
	two[0] = "Uncle Buck"; two[1] = "breakfast mess";
	check("two take an or", nwiNearText(two),
		"The closest I have are Uncle Buck or breakfast mess. Send the name of"
		+ " the one you want.");
	string [int] three;
	three[0] = "Uncle Buck"; three[1] = "breakfast mess"; three[2] = "R'lyeh";
	check("three take commas and one or", nwiNearText(three),
		"The closest I have are Uncle Buck, breakfast mess or R'lyeh. Send the"
		+ " name of the one you want.");
	string [int] none;
	check("none says nothing", nwiNearText(none), "");

	// THE WHOLE REFUSAL, as a player reads it, with no question mark anywhere
	// in it. Checked on the sentence rather than on the pieces: the wrapper and
	// the suggestion are two settings, and a question mark reappearing in
	// either of them is the fault worth catching.
	// Hand-built rather than matched, so the sentence under test does not
	// depend on where the typo rungs happen to be set by the block above.
	nwi_match nearMiss;
	nearMiss.near = two;
	string nearSaid = nwiPickRefusal(nearMiss, 12);
	check("the refusal names the closest",
		nearSaid.contains_text("Uncle Buck or breakfast mess"), true);
	check("and still says it did not find the pick",
		nearSaid.contains_text("couldn't find"), true);
	check("and asks the player nothing", nearSaid.contains_text("?"), false);

	// --- Several is not none ---------------------------------------------------
	//
	// A player, 2026-11-28 at 10:34, sent "bean burrito" to a shelf
	// holding three of them and was told "I couldn't find that on the shelf."
	// It had found three. Refusing is right -- handing over the wrong burrito
	// is worse -- but saying it found nothing is untrue and leaves a player
	// with nothing to do except guess again, which is what they did.

	nwi_prize [item] burritos;
	stock(burritos, $item[insanely spicy bean burrito]);
	stock(burritos, $item[insanely spicy enchanted bean burrito]);
	stock(burritos, $item[insanely spicy jumping bean burrito]);

	nwi_match many = nwiMatch("bean burrito", burritos);
	check("an ambiguous pick is still not taken", many.what, $item[none]);
	check("but it kept what it found", count(many.several), 3);

	string saidBack = nwiPickRefusal(many, count(burritos));
	check("and the refusal says how many", saidBack.contains_text("There are 3 of those"), true);
	check("naming them", saidBack.contains_text("jumping bean burrito"), true);
	check("and does not claim it found nothing",
		saidBack.contains_text("couldn't find"), false);
	// "... Which one?" invited exactly the reply this matcher cannot read.
	check("and asks the player nothing", saidBack.contains_text("?"), false);
	check("it says what to send instead",
		saidBack.contains_text("Send the name of the one you want"), true);

	// --- Nothing close still says something -------------------------------------
	//
	// Six identical refusals in a row, each ending on a dangling space,
	// because nwiNearText() is empty whenever no shelf item is within the typo
	// budget. The list is the one answer that always helps.

	nwi_match miss = nwiMatch("turtle pheromones", burritos);
	check("nothing matches", miss.what, $item[none]);
	check("and nothing is near enough to suggest", count(miss.near), 0);

	string missed = nwiPickRefusal(miss, count(burritos));
	check("the refusal points at the list",
		missed.contains_text(nwiShelfCommand()), true);
	check("and says how many there are", missed.contains_text("all 3"), true);
	check("and does not end on a dangling space", missed.ends_with(" "), false);

	if (failures == 0) print("nwi_match: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
