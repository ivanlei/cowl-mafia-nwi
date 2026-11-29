// tests/nwi_prizes.test.ash -- how many of a prize goes to the winner.
//
// Run from inside KoLmafia:
//   cp testdata/managecollectionshelves.html <KoLmafia root>/data/
//   call tests/nwi_prizes.test.ash
//
// WHY THIS EXISTS, and it is a bug that reached a real game. The send was
// written `send 1 [<id>]` with the quantity hard-coded, so a shelf holding
// three of a thing sent the winner one and left two sitting in the Display
// Case. Nothing caught it: the count was parsed off the page, recorded in the
// game file, shown in the shelf list and handed to the console, and every one
// of those was covered -- the number simply never reached the send, and no
// test asked what the send would use.
//
// A PRIZE IS A STACK, NOT A THING. That is the rule the whole file turns on.
// The host puts "3 soda water" on the shelf, one player wins it, and they are
// owed three.
//
// Only nwiPrizeCountOf() is exercised here, not nwiSendPrize(). The decision
// is the part that was wrong, and it is the part that can be checked without
// a game, a phase preference or a logged-in session -- which is the same split
// nwiShelfListOf/nwiShelfList keeps, for the same reason.

import <nwi_prizes.ash>

int failures = 0;

void check(string what, int got, int want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

void main() {
	string page = file_to_buffer("data/managecollectionshelves.html").to_string();
	if (page == "") {
		print("No data/managecollectionshelves.html -- copy it out of testdata/ first.", "red");
		return;
	}

	// The same shelf the shelf tests read, so the counts here are the fixture's
	// own and not a second set to keep in step.
	nwi_prize [item] shelf = nwiShelfOn(page, 2);

	// THE ONE THAT WAS BROKEN. Three on the shelf, three to the winner.
	check("a stack of three sends three",
		nwiPrizeCountOf(shelf, $item[Hodgman's blanket]), 3);
	// Double digits, because a one-character parse would have passed the test
	// above and still sent 1 of 11.
	check("and eleven sends eleven",
		nwiPrizeCountOf(shelf, $item[Frosty's frosty mug]), 11);
	check("a single prize still sends one",
		nwiPrizeCountOf(shelf, $item[cocoa of youth]), 1);

	// NOT ZERO, EVER. An item the recorded shelf has no row for is still a
	// prize somebody won -- sending one of it beats refusing on a
	// technicality, and sending none of it is the bug this file is about.
	check("an item that is not on the shelf falls back to one",
		nwiPrizeCountOf(shelf, $item[seal-clubbing club]), 1);
	nwi_prize [item] empty;
	check("and so does anything at all on an empty shelf",
		nwiPrizeCountOf(empty, $item[Hodgman's blanket]), 1);

	// A row claiming nought would otherwise mail nothing and report success,
	// since KoLmafia's send attaches what it can find and says "Message sent"
	// either way.
	nwi_prize [item] odd;
	nwi_prize none_at_all;
	none_at_all.what = $item[soda water];
	none_at_all.count = 0;
	odd[$item[soda water]] = none_at_all;
	check("a count of nought is read as one, not nothing",
		nwiPrizeCountOf(odd, $item[soda water]), 1);
	nwi_prize negative;
	negative.what = $item[soda water];
	negative.count = -2;
	odd[$item[soda water]] = negative;
	check("and so is a negative one", nwiPrizeCountOf(odd, $item[soda water]), 1);

	if (failures == 0) print("nwi_prizes: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
