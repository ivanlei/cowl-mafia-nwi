// tests/nwi_history.test.ash -- the digest the console's history reads.
//
// Run from inside KoLmafia:
//   call tests/nwi_history.test.ash
//
// IT WRITES ITS OWN GAMES, under ids in 1997 so they cannot collide with a
// real one, and it does NOT touch the live index -- it reads them by id. That
// is the difference from nwi_results.test.ash, which plants games AND index
// lines and says in its own header that the two 1999 lines have to be deleted
// afterwards. Nothing here needs cleaning up by hand.
//
// WHAT IS WORTH PINNING is the fold, not the drawing. The outcome of a prize
// is nwiTally()'s decision and this must not take a second opinion on it --
// so what is checked is that the three outcomes come out of a known game in
// the right places, that a stack keeps its count, and that a prize nobody
// picked is `unwanted` rather than missing.

import <nwi_history.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got \"" + got + "\", wanted \"" + want + "\"", "red");
		failures = failures + 1;
	}
}

void checkHas(string what, string haystack, string needle) {
	check(what, haystack.contains_text(needle) ? "yes" : "no: " + haystack, "yes");
}

string PLANTED = "19970101120000";

void plant() {
	buffer b;
	b.append("phase\tsignups\n");
	b.append("opened\t" + PLANTED + "\n");
	// Three players in, one kicked -- a kick is a state and not a deletion,
	// so the record still says who was there.
	b.append("player:nwitestalder\tnwiTestAlder|in|1|me\n");
	b.append("player:nwitestbirch\tnwiTestBirch|in|1|in please\n");
	b.append("player:nwitestcedar\tnwiTestCedar|in|1|yes\n");
	b.append("player:nwitestdogwood\tnwiTestDogwood|kicked|1|hello\n");
	// A shelf of three: a stack, a single, and one nobody will pick.
	b.append("shelf:1:" + $item[Hodgman's blanket].to_int() + "\t7\n");
	b.append("shelf:1:" + $item[cocoa of youth].to_int() + "\t1\n");
	b.append("shelf:1:" + $item[pie crust].to_int() + "\t1\n");
	b.append("shelf:gen\t1\n");
	// Alder alone on the stack -- a win. Birch and Cedar on the same single --
	// nobody gets it. Nobody at all on the pie crust.
	b.append("pick:nwitestalder\t" + $item[Hodgman's blanket].to_int() + "|blanket|2|\n");
	b.append("pick:nwitestbirch\t" + $item[cocoa of youth].to_int() + "|cocoa|2|\n");
	b.append("pick:nwitestcedar\t" + $item[cocoa of youth].to_int() + "|the cocoa|2|\n");
	b.append("sent:nwitestalder\tok|" + $item[Hodgman's blanket].to_int() + "|7\n");
	b.append("phase\tdone\n");
	buffer_to_file(b, "data/nwi_game_" + PLANTED + ".txt");
}

void main() {
	plant();

	buffer out;
	nwiHistoryGame(out, PLANTED);
	string j = out.to_string();

	check("the game is named by its id",
		j.contains_text("\"id\":\"" + PLANTED + "\"") ? "yes" : "no", "yes");
	checkHas("and said as a date", j, "\"when\":\"1997-01-01 12:00\"");

	// THREE OUTCOMES AND NOT TWO, which is the whole shape of the view.
	checkHas("one picker wins it", j, "\"outcome\":\"won\"");
	checkHas("two pickers and nobody does", j, "\"outcome\":\"nobody\"");
	// The commonest row in a real game, and the one a two-colour view has no
	// place for.
	checkHas("and a prize nobody picked is its own thing", j, "\"outcome\":\"unwanted\"");

	// A PRIZE IS A STACK. Seven on the shelf is seven on the row.
	checkHas("a stack keeps its count", j, "\"qty\":7");
	checkHas("and the record says seven went", j, "\"sent\":\"ok|"
		+ $item[Hodgman's blanket].to_int() + "|7\"");

	// BOTH NAMES FOR EVERY PLAYER, because the search has to find somebody
	// under either. A host who only knows them as "Dowel" and a host typing
	// the name they just read in chat are the same host on different days,
	// and one of them was finding nothing at all.
	checkHas("a player carries their KoL name", j, "\"who\":\"nwiTestAlder\"");
	checkHas("and what the host calls them", j, "\"shown\":\"nwiTestAlder\"");
	// A kicked player is in the same shape, not a bare string -- the page maps
	// over `gone` and would print [object Object] otherwise.
	checkHas("a kicked player too", j, "\"who\":\"nwiTestDogwood\"");

	// BOTH NAMINGS, because the page prints one and acts on the other.
	checkHas("the losers are named", j, "nwiTestBirch, nwiTestCedar");
	checkHas("the kicked player is kept, not dropped", j, "nwiTestDogwood");
	checkHas("and the winner is in the playing list", j, "nwiTestAlder");

	// A player who was in and never picked is a fact about players, so it
	// rides beside them rather than in the shelf.
	checkHas("who never picked is said", j, "\"nopick\":[");

	// IT MUST BE READABLE. ASH has no JSON writer, so the whole thing rests on
	// nwiQuote() -- a single raw control character makes the console answer
	// "The script did not answer. Is it installed?" and blame the install.
	check("nothing unbalanced the braces",
		(j.index_of("{") == 0 && j.ends_with("}")) ? "yes" : "no", "yes");

	if (failures == 0) print("nwi_history: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
