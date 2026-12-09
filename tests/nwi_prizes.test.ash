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

void checkSame(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got \"" + got + "\", wanted \"" + want + "\"", "red");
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

	// --- What the record says it sent -----------------------------------------
	//
	// THE SECOND HALF OF THE SAME BUG. The quantity above is now decided
	// correctly, and until this change the record could not show whether it
	// had been: a prize that went short left `ok|11107` behind, which is byte
	// for byte what a correct send leaves. The bug was found in KoLmafia's
	// session log, and a regression would have had to be found the same way.
	//
	// Written and read through one pair of functions, because five call sites
	// building the string by hand is how the reader and the writer drift.
	// The id is asked of KoLmafia rather than written out, the way
	// nwi_game.test.ash does it: a literal here would pin nothing the shape
	// does not and would fail the day KoL renumbered an item.
	string blanketRow = nwiSentRow("ok", $item[Hodgman's blanket], 3);
	checkSame("a sent row says the state, the item and how many", blanketRow,
		"ok|" + $item[Hodgman's blanket].to_int() + "|3");
	check("and the count reads back", nwiSentCountOf(blanketRow), 3);
	check("double digits too", nwiSentCountOf("ok|11598|30"), 30);

	// 0 IS "THE RECORD DOES NOT SAY", NOT "NONE WENT", and the difference
	// matters because every game played up to 2026-11-29 wrote two fields.
	// Answering 1 for those would have invented the exact wrong number for
	// the stacks of thirty that prompted the whole change.
	check("a row from before the count says nothing",
		nwiSentCountOf("ok|11598"), 0);
	check("and so does an empty row", nwiSentCountOf(""), 0);

	// A failed send is recorded with the size of the send that did not happen,
	// so "a send of thirty failed" is distinguishable from "a send of one
	// failed" without going to the shelf for it.
	string mugRow = nwiSentRow("failed", $item[Frosty's frosty mug], 11);
	checkSame("a failed row still says how big the send was", mugRow,
		"failed|" + $item[Frosty's frosty mug].to_int() + "|11");
	check("and it reads back as eleven", nwiSentCountOf(mugRow), 11);

	// --- A send that did not go, and what the row remembers of it --------------
	//
	// WHAT THIS IS FOR. On 2026-12-06 a prize would not send and the console
	// said nothing: three of nwiSendPrize()'s exits returned without writing a
	// row at all, so the winner's row showed no state and an unspent Send
	// button, and the only account of the failure was a line in the Results
	// box that the next three-second poll replaced. The reason lives in the
	// row now, which is the thing that survives a repaint.

	// A ROW WITH NOTHING TO EXPLAIN is the row it always was, byte for byte --
	// the field is written only when there is a reason, so a record file does
	// not grow a trailing separator on every line for the sake of the
	// exception. The two checks above this pin that.
	checkSame("no reason, no field", nwiSentRow("ok", 3628, 2, ""),
		"ok|3628|2");

	checkSame("a row carries the reason",
		nwiSentRow("failed", 12404, 1, "this KoLmafia does not know it"),
		"failed|12404|1|this KoLmafia does not know it");
	checkSame("and the reason reads back",
		nwiSentWhyOf("failed|12404|1|this KoLmafia does not know it"),
		"this KoLmafia does not know it");

	// THE ID IS THE REAL ONE, not what.to_int(). An item this KoLmafia cannot
	// resolve is $item[none], whose to_int() is -1 -- so the row would record
	// a prize of nothing, and nothing could say afterwards what was owed. That
	// is the exact case the reason exists for, so it is the one case the row
	// must not lose.
	check("the id is kept whole", nwiSentIdOf("failed|12404|1|unknown"), 12404);
	check("even for a prize that sent", nwiSentIdOf("ok|3628|2|"), 3628);

	// A ROW FROM BEFORE TODAY has three fields and must read as a send with
	// nothing to explain, not as a broken row.
	checkSame("an old row has no reason", nwiSentWhyOf("ok|3628|2"), "");
	checkSame("and nor does a short one", nwiSentWhyOf("ok|3628"), "");
	check("an old row still gives its id", nwiSentIdOf("ok|3628|2"), 3628);
	check("and its count", nwiSentCountOf("ok|3628|2"), 2);
	// THE COUNT IS STILL THE THIRD FIELD with a reason behind it, which is why
	// the reason went last: every reader that has ever looked at one of these
	// splits and indexes.
	check("a new row still gives its count", nwiSentCountOf("failed|12404|3|why"), 3);

	// "|" IS THE FIELD SEPARATOR, so a reason may not contain one. Taken out
	// on the way in rather than escaped -- a reason is a sentence somebody
	// reads, and the alternative is a row that reads back truncated.
	checkSame("a separator in the reason cannot split the row",
		nwiSentRow("failed", 1, 1, "a|b"), "failed|1|1|a/b");
	// And if one ever reached a row by another route, it reads whole rather
	// than as its first clause.
	checkSame("and one that got in anyway reads whole",
		nwiSentWhyOf("failed|1|1|a|b"), "a/b");

	// --- Naming a prize this KoLmafia may not know -----------------------------
	//
	// A record keeps item IDS, because an id means the same thing to every
	// KoLmafia that reads the record back. An item does not: a prize newer
	// than the build is $item[none], and nwiItemName() of that is the word
	// "none" -- which the winners line would have read out loud in a channel.
	checkSame("a prize it knows is named",
		nwiPrizeNameOf(3628), "pair of ragged claws");
	// 999999 is past any item KoL has, so this case cannot stop being true the
	// way naming a real-but-new id would.
	checkSame("and one it does not is named by its id",
		nwiPrizeNameOf(999999), "item #999999");

	// --- What actually went, beside what was won -------------------------------
	//
	// `sent:` RECORDS THE PRIZE AND `gave:` RECORDS THE ATTACHMENTS, and for
	// an ordinary prize they say the same thing twice. They stop agreeing
	// where mystery prizes live: a mystery's `sent:` row names the TOKEN --
	// what the winner picked, and what pairs with the `shelf:` row saying how
	// many were offered -- and the token is the one item that did not go.
	//
	// So the two rows are read apart, and `sent:` keeps the shape every reader
	// written before today expects. The checks above this pin that shape; these
	// pin the second half.
	string [string] rows;
	rows["gave:tenon"] = "12404,1|" + $item[soda water].to_int() + ",2";
	check("the record says how many things went",
		count(nwiGaveIn(rows, "Tenon")), 2);
	check("the first of them is the first that was attached",
		nwiGaveIn(rows, "Tenon")[0].id, 12404);
	check("and how many of it", nwiGaveIn(rows, "Tenon")[0].many, 1);

	// KEYED LOWER-CASE, like every other row about a player: KoL hands a name
	// back in whatever case the host typed it and the record has to find it.
	check("a winner is found whatever case their name is in",
		nwiGaveIn(rows, "TENON")[0].id, 12404);

	// A WINNER WITH NO ROW GAVE NOTHING, which is every game played before
	// today and every prize not yet sent -- read as empty rather than as a
	// broken row.
	check("a winner with no row of their own gave nothing",
		count(nwiGaveIn(rows, "Spile")), 0);
	string [string] noRows;
	check("and neither did anybody in an empty record",
		count(nwiGaveIn(noRows, "Tenon")), 0);

	// AN ID THIS KoLmafia CANNOT RESOLVE SURVIVES HERE TOO. 12404 is the prize
	// that was lost on 2026-12-06 for exactly that reason, which is why it is
	// the id in the fixture above.
	check("an id the build may not know is kept whole",
		nwiGaveIn(rows, "Tenon")[0].id, 12404);

	if (failures == 0) print("nwi_prizes: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
