// tests/nwi_shelf.test.ash -- reading one shelf out of the Display Case.
//
// Run from inside KoLmafia:
//   cp testdata/managecollectionshelves.html <KoLmafia root>/data/
//   call tests/nwi_shelf.test.ash
//
// WHAT IT IS FOR. Nothing of KoLmafia's shelf model reaches ASH -- get_display()
// is item->count for the whole case with no shelf in it -- so this parses the
// page itself, with the two patterns DisplayCaseManager uses. That makes it
// exactly as fragile as any page scrape, and the way it fails is quiet: a
// pattern that stops matching gives an empty shelf, an empty shelf reads as a
// host who has not stocked one yet, and the game sits there waiting.
//
// The fixture is KoL's own shape, taken from a live page and then rewritten:
// made-up shelf headings and a handful of real items, because a real Display
// Case page carries the name of whoever's case it is and this repository is
// meant to be public.
//
// THE HEADINGS ARE HTML. A shelf called "Odds & Ends" arrives as
// "Odds &amp; Ends", and a host typing its name would be told there is no such
// shelf. That is a planted-fault-shaped bug that nobody would find by reading.

import <nwi_shelf.ash>

int failures = 0;

void check(string what, string got, string want) {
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

	// --- Finding the shelf ---------------------------------------------------

	check("the named shelf is found", nwiShelfNumber(page, "NWI"), 2);
	check("whatever case it is typed in", nwiShelfNumber(page, "nwi"), 2);
	check("and by part of its name", nwiShelfNumber(page, "Book"), 1);
	// An entity in the heading, which is the one that bites.
	check("a heading with an & in it", nwiShelfNumber(page, "Odds & Ends"), 3);
	check("a shelf that is not there says so", nwiShelfNumber(page, "Prizes"), -1);

	// SHELF 0 IS NOT A SHELF, and these are the names that used to reach it.
	// KoL labels the unshelved Display Case "-none-" and lists it first, and
	// the match is by substring, so every one of these returned 0 and loaded
	// the host's whole case as the prize shelf. The console said nothing,
	// because a shelf had been found. See NWI_UNSHELVED in nwi_shelf.ash.
	check("\"none\" does not find the unshelved case",
		nwiShelfNumber(page, "none"), -1);
	check("nor \"one\"", nwiShelfNumber(page, "one"), -1);
	check("nor \"no\"", nwiShelfNumber(page, "no"), -1);
	// Single letters, because "-none-" is five characters of which four are
	// somebody's plausible typo. These two do still find something -- "n" is
	// in "NWI" and "e" is in "Odds & Ends" -- and that is right: a letter that
	// matches a real heading should find that heading. What they must not do is
	// find shelf 0, which both did, in preference to the real shelf, because
	// KoL lists the unshelved case first and the first match wins.
	check("a bare \"n\" finds the real shelf, not the case",
		nwiShelfNumber(page, "n"), 2);
	check("and a bare \"e\" likewise", nwiShelfNumber(page, "e"), 3);
	// And the other way in: Java's String.contains("") is true, so a blanked
	// setting matched whichever heading KoL listed first -- shelf 0.
	check("a blank shelf name finds nothing", nwiShelfNumber(page, ""), -1);

	string [int] names = nwiShelfNames(page);
	// THREE, not the four KoL writes: the offer list cannot offer shelf 0.
	check("every real shelf is listed", count(names), 3);
	check("and the unshelved case is not one of them",
		names contains 0, false);
	// Keyed by KoL's own shelf number, so leaving 0 out leaves a gap at the
	// front rather than renumbering what follows.
	check("decoded, not as KoL wrote them", names[3], "Odds & Ends");
	check("and the first real shelf keeps its own number", names[1], "Books");

	// --- Reading its items ----------------------------------------------------

	nwi_prize [item] prizes = nwiShelfOn(page, 2);
	check("the shelf's items", count(prizes), 5);
	check("one of them", prizes contains $item[cocoa of youth], true);
	// A count is written only when there is more than one, so the absence of
	// one means one -- not none, which is what to_int() on an empty string
	// would have said.
	check("a single item counts as one", prizes[$item[cocoa of youth]].count, 1);
	check("and several as several", prizes[$item[Hodgman's blanket]].count, 3);
	check("a double-digit count", prizes[$item[Frosty's frosty mug]].count, 11);

	// --- And nothing from the other shelves ------------------------------------
	//
	// The whole point. A case has hundreds of items in it and only one shelf
	// is the game.
	check("an item on another shelf is not a prize",
		prizes contains $item[Tales from the Fireside], false);
	check("nor one on the shelf after", prizes contains $item[seal-clubbing club], false);

	nwi_prize [item] books = nwiShelfOn(page, 1);
	check("the other shelf reads too", count(books), 1);
	check("a shelf that does not exist is empty", count(nwiShelfOn(page, 9)), 0);
	check("and so is a negative one", count(nwiShelfOn(page, -1)), 0);
	// AND SO IS SHELF 0, which is the Display Case rather than nothing. Asked
	// for by number it used to answer with every unshelved item in the case.
	//
	// NOT AGAINST THE CAPTURE, which has rows on shelves 1, 2 and 3 and none
	// unshelved -- the case it was taken from had nothing loose in it that day.
	// Checked against that page this passes whether the reader is guarded or
	// not, which is the hollow kind of check. So the page is built here, and
	// testdata/ stays a faithful capture.
	string loose = "var shelves = {\"0\":\"-none-\",\"1\":\"Books\"};"
		+ "</tr><tr><td>" + $item[seal-clubbing club] + "</td>"
		+ "<td><a href=\"javascript:addform("
		+ $item[seal-clubbing club].to_int() + ", 0,\"></a></td>"
		+ "</tr><tr><td>" + $item[cocoa of youth] + "</td>"
		+ "<td><a href=\"javascript:addform("
		+ $item[cocoa of youth].to_int() + ", 1,\"></a></td>";
	check("an unshelved item is not a prize",
		count(nwiShelfOn(loose, 0)), 0);
	// The other half, or a reader that answered nothing for everything would
	// pass the line above.
	check("while the shelf beside it reads as it should",
		count(nwiShelfOn(loose, 1)), 1);

	// --- A page that is not the page --------------------------------------------
	//
	// nwiShelfFetch refuses anything without addform( in it, for the reason a
	// mall store read refuses anything without KoL's own item count: a page
	// that did not arrive and an empty case are both no rows, and reporting
	// the first as the second sends the host looking at a shelf that is fine.
	check("nothing at all finds no shelf", nwiShelfNumber("", "NWI"), -1);
	check("and no items", count(nwiShelfOn("", 2)), 0);

	// --- The list, from prizes rather than a game ------------------------------
	//
	// nwiShelfListOf() is what `nwi shelfmail` and `nwi testpick` word the shelf
	// with: they read the Display Case live and keep no record, so they have a
	// prize map and no rows to fold. nwiShelfList(rows) now goes through it, so
	// a game's wording and a gameless command's cannot drift apart -- this pins
	// the overload itself, since nwiShelfLive() is a network read and cannot be
	// checked here.
	string said = nwiShelfListOf(prizes);
	check("the list names an item", said.contains_text("cocoa of youth"), true);
	check("a count only where there is more than one",
		said.contains_text("cocoa of youth (1)"), false);
	check("and where there is", said.contains_text("Hodgman's blanket (3)"), true);
	check("every prize is in it", count(said.split_string(", ")), count(prizes));
	check("an empty shelf words as nothing", nwiShelfListOf(nwiShelfOn(page, 9)), "");

	// --- One prize a line, for the kmail ---------------------------------------
	//
	// WHAT THE PLAYERS ASKED FOR after the game on 2026-11-29: a comma-run of
	// thirteen names is a paragraph to pick through, and a column is something
	// you run an eye down standing at your Display Case.
	string column = nwiShelfListOf(prizes, "\n");
	check("a line a prize", count(column.split_string("\n")), count(prizes));
	check("the counts come with them",
		column.contains_text("Hodgman's blanket (3)"), true);
	check("and no commas were left joining them",
		column.contains_text("), "), false);

	// THE INVARIANT THE FALLBACK RESTS ON. A kmail that will not go is sent as
	// a private message instead, and a chat line cannot carry a newline -- so
	// nwiMailShelf() turns the column back into a comma list for that one
	// path. Turning it BACK is safe in a way that taking the comma list apart
	// would not be: an item name can hold a comma and cannot hold a newline.
	check("the column reads back as the comma list",
		column.replace_string("\n", ", "), said);

	// The default is still what every other caller gets.
	check("asking for no separator is still commas", nwiShelfListOf(prizes), said);
	check("an empty shelf is nothing however it is joined",
		nwiShelfListOf(nwiShelfOn(page, 9), "\n"), "");

	// --- A prize that is not what it looks like --------------------------------
	//
	// THE HALF OF MYSTERY AND BONUS PRIZES THE PLAYERS EVER SEE. A mystery
	// names its token and nothing else -- that is the whole of what makes it
	// one -- and a bonus names what comes with it, because a bonus is meant to
	// be picked for. COwliCK, 2026-12-09: "the !shelf command can let people
	// know what is a mystery gift (but not what's in it) or what extra stuff
	// comes with a prize."

	nwi_extra [int] kinds;
	nwi_extra secret;
	secret.kind = NWI_MYSTERY;
	nwi_part claws;
	claws.id = $item[pair of ragged claws].to_int();
	claws.many = 1;
	secret.items[0] = claws;
	kinds[$item[cocoa of youth].to_int()] = secret;

	nwi_extra withMore;
	withMore.kind = NWI_BONUS;
	nwi_part fizz;
	fizz.id = $item[soda water].to_int();
	fizz.many = 2;
	withMore.items[0] = fizz;
	kinds[$item[Hodgman's blanket].to_int()] = withMore;

	string marked = nwiShelfListOf(prizes, kinds, "\n");
	check("a mystery says so", marked.contains_text("MyStErY GiFt"), true);
	// THE ONE THING IT MUST NOT DO. The reveal lives in the kmail the winner
	// opens; a !shelf kmail naming the replacement would hand it to everybody
	// before anybody had picked.
	check("and never names what is in it",
		marked.contains_text("pair of ragged claws"), false);
	check("the token is still named", marked.contains_text("cocoa of youth"),
		true);

	check("a bonus says so", marked.contains_text("BoNuS PrIzE"), true);
	check("and names what comes with it",
		marked.contains_text("soda water (2)"), true);
	// The prize's own count is still on it: a bonus is a stack like any other
	// prize, and the extras are extra.
	check("beside the prize's own count",
		marked.contains_text("Hodgman's blanket (3)"), true);

	// AN ORDINARY PRIZE IS WORDED EXACTLY AS IT ALWAYS WAS, which is every
	// prize in every game played before this feature existed.
	check("an ordinary prize is untouched",
		marked.contains_text("Frosty's frosty mug (11)"), true);
	check("and the list is still a line a prize",
		count(marked.split_string("\n")), count(prizes));

	// --- A token nobody has to be able to mail ---------------------------------
	//
	// A MYSTERY'S TOKEN IS NEVER MAILED, so whether KoL would attach it is not
	// a question anybody has to answer -- which is what makes an untradeable
	// stand-in a perfectly good mystery box. The replacement is the item that
	// has to reach somebody, and nwi_extra.ash refuses to save an unmailable
	// one.
	nwi_prize [item] bound;
	nwi_prize pheromones;
	pheromones.what = $item[turtle pheromones];
	pheromones.count = 1;
	bound[$item[turtle pheromones]] = pheromones;
	nwi_extra [int] nothingSet;
	check("an ordinary prize KoL will not mail is named",
		count(nwiUnmailableOf(bound, nothingSet)), 1);

	nwi_extra [int] asToken;
	asToken[$item[turtle pheromones].to_int()] = secret;
	check("the same prize as a mystery token is not",
		count(nwiUnmailableOf(bound, asToken)), 0);

	// --- Promised across the shelf ---------------------------------------------
	//
	// The one thing about these prizes that cannot be refused one row at a
	// time: the same bonus item on two prizes is two winners expecting it.
	nwi_extra [int] both;
	both[$item[cocoa of youth].to_int()] = withMore;
	both[$item[Hodgman's blanket].to_int()] = withMore;
	int [int] owed = nwiExtraPromised(prizes, both);
	check("two prizes promising the same item add up",
		owed[$item[soda water].to_int()], 4);

	// A ROW FOR A PRIZE THAT HAS LEFT THE SHELF COUNTS FOR NOTHING. Rows
	// survive a shelf refresh on purpose, so an orphan is ordinary -- and a
	// warning about a prize nobody can win is a warning that teaches hosts to
	// ignore warnings.
	nwi_extra [int] orphan;
	orphan[$item[seal-clubbing club].to_int()] = withMore;
	check("a row for a prize that is gone promises nothing",
		count(nwiExtraPromised(prizes, orphan)), 0);

	// --- And what the channel is told when the picks open ----------------------
	//
	// THE LOUDEST PLACE IN THE GAME, and the easiest one to leak a surprise
	// from: these lines go to everybody about to choose, where the !shelf
	// kmail only reaches whoever asked for it.

	string [int] lines = nwiKindLinesOf(prizes, kinds);
	// One line for all the mysteries, then one for each bonus. Here that is
	// one mystery and one bonus, so two.
	check("a shelf with both kinds says two things", count(lines), 2);
	check("the mysteries come first",
		lines[0].contains_text("MyStErY PrIzE"), true);
	check("and they are counted as one",
		lines[0].contains_text("Tonight we have a"), true);
	check("by name", lines[0].contains_text("cocoa of youth"), true);
	// THE ONE THING IT MUST NOT DO, in the one place everybody is listening.
	check("and never by what is inside",
		lines[0].contains_text("pair of ragged claws"), false);

	check("then the bonus", lines[1].contains_text("BoNuS PrIzE"), true);
	check("named", lines[1].contains_text("Hodgman\'s blanket"), true);
	check("with what comes with it",
		lines[1].contains_text("soda water (2)"), true);

	// A SHELF LIKE EVERY SHELF BEFORE TODAY SAYS NOTHING NEW. Not an empty
	// line, not a "no mystery prizes tonight" -- nothing at all, so a game
	// played the old way is announced exactly as it used to be.
	nwi_extra [int] nothingSet2;
	check("a shelf with neither kind says nothing",
		count(nwiKindLinesOf(prizes, nothingSet2)), 0);

	// A ROW FOR A PRIZE THAT HAS LEFT THE SHELF IS NOT ANNOUNCED, for the
	// reason nwiExtraPromised() does not count one: rows survive a shelf
	// refresh on purpose, so an orphan is ordinary -- and a room told about a
	// mystery nobody can pick is a room looking for it.
	nwi_extra [int] gone;
	gone[$item[seal-clubbing club].to_int()] = secret;
	check("a row for a prize that is gone is not announced",
		count(nwiKindLinesOf(prizes, gone)), 0);

	// TWO MYSTERIES ARE ONE LINE, not two -- a mystery has nothing to say
	// about itself beyond being one, so forty would be forty copies of the
	// same sentence.
	nwi_extra [int] two;
	two[$item[cocoa of youth].to_int()] = secret;
	two[$item[peace turkey outline].to_int()] = secret;
	string [int] both2 = nwiKindLinesOf(prizes, two);
	check("two mysteries are still one line", count(both2), 1);
	check("and it counts them", both2[0].contains_text("2 MyStErY PrIzEs"),
		true);
	check("and names them both",
		both2[0].contains_text("cocoa of youth")
			&& both2[0].contains_text("peace turkey outline"), true);

	// TWO BONUSES ARE TWO LINES, because each names different items -- and
	// each is its own message, since a chat line has a length.
	nwi_extra [int] twoBonus;
	twoBonus[$item[cocoa of youth].to_int()] = withMore;
	twoBonus[$item[peace turkey outline].to_int()] = withMore;
	check("two bonuses are two lines",
		count(nwiKindLinesOf(prizes, twoBonus)), 2);

	// --- How a list of prizes is read out ---------------------------------------
	//
	// COwliCK\'s own format, 2026-12-09: "<itemA>(, <itemB>, & <itemC>)".
	string [int] one;
	one[0] = "A";
	check("one name is itself", nwiJoinAmp(one), "A");
	// Two join with "&" alone: "A, & B" is not a thing anybody writes.
	string [int] pair2;
	pair2[0] = "A";
	pair2[1] = "B";
	check("two join with an ampersand", nwiJoinAmp(pair2), "A & B");
	string [int] three;
	three[0] = "A";
	three[1] = "B";
	three[2] = "C";
	check("three take the comma before it", nwiJoinAmp(three), "A, B, & C");
	string [int] empty2;
	check("none is nothing", nwiJoinAmp(empty2), "");

	if (failures == 0) print("nwi_shelf: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
