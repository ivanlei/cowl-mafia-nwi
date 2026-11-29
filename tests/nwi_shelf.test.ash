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

	string [int] names = nwiShelfNames(page);
	check("every shelf is listed", count(names), 4);
	check("decoded, not as KoL wrote them", names[3], "Odds & Ends");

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

	if (failures == 0) print("nwi_shelf: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
