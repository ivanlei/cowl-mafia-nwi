// nwi_shelf.ash -- the prizes, read off one shelf of the host's Display Case.
//
// KOLMAFIA WILL NOT TELL US. It does model shelves -- DisplayCaseManager parses
// them out of managecollectionshelves.php and the GUI shows them -- but nothing of
// that reaches ASH: get_display() answers item->count for the whole case with
// no shelf anywhere in it. So the page is fetched and read here, with the two
// patterns DisplayCaseManager itself uses, which is the nearest thing to a
// supported shape there is.
//
// READ ON DEMAND, NEVER AT GAME START. The order the host works in is: open
// signups, see how many turned up, THEN stock the shelf to that number -- "I
// wont know how many prizes to have up until I know how many players there
// are". A shelf read when the game opened would be a shelf that does not exist
// yet. It is read when the host says it is ready, and re-read whenever they
// say so again, because adding prizes late is normal: "a few more players than
// I expected. Give me like 5 min to toss in some more prizes".
//
// AND IT IS CACHED IN THE GAME'S OWN FILE, because the thing that needs it
// most is the chatbot handler, which in stock KoLmafia runs inline on the chat
// poller's thread. A page fetch there would stall chat for every player's PM.
//
// A REFRESH REPLACES RATHER THAN ADDS. The record is append-only, so the way
// to drop an item that has left the shelf is a generation number: every read
// writes its items under a new one, and only the current generation is read
// back. Without it a prize taken off the shelf would stay pickable for ever.

import <nwi_game.ash>
import <nwi_extra.ash>

// `</tr><tr...><td>NAME (COUNT)</td> ... javascript:addform(ITEMID, SHELF,`
// -- one row of the case. The count is optional: KoL writes it only when there
// is more than one.
string NWI_ROW_PATTERN =
	"</tr><tr[^>]*><td>(.*?)(?: \\((\\d+)\\))?</td>.*?javascript:addform\\((\\d+), (\\d+),";

// `var shelves = {"0":"Books","1":"NWI"};` in a <script> near the top.
string NWI_SHELVES_PATTERN = "var shelves = \\{(.*?)\\}";
string NWI_SHELF_PATTERN = "\"(\\d+)\":\"([^\"]*)\"";

// SHELF 0 IS NOT A SHELF. It is the Display Case itself -- everything the host
// has put in the case and not filed under a heading -- and KoL lists it first,
// labelled "-none-". So it is in the shelves map, it has items on it, and it
// answers to nwiShelfOn() exactly like a real shelf does.
//
// Which made it reachable by accident, and the accident was expensive. The
// match below is by substring, because a heading is typed by hand into KoL and
// will not match a setting exactly -- and "-none-" contains "none", "one",
// "no", "n" and "e". `set nwiShelfName = none`, meaning "I have not set one
// up", therefore loaded the host's whole unshelved Display Case as the prize
// shelf. Nothing complained, because a shelf WAS found: the "no shelf called
// X" error that exists for a mistyped name cannot fire for a name that
// matched. Picks then open on those items and nwiWinners() mails them out.
//
// So every reader skips it, rather than every caller remembering to -- the
// list the console offers used to filter "-none-" by name at the one place it
// was displayed, which left the two readers that decide things unguarded.
int NWI_UNSHELVED = 0;

record nwi_prize {
	item what;
	int count;
};

// --- Reading the page -------------------------------------------------------

// Which shelf is the one the host named, by its heading. Case-insensitive and
// by substring, so "NWI" finds "NWI prizes" and "nwi" -- the heading is typed
// by hand into KoL and is not going to match a setting exactly. Never shelf 0,
// whatever it is asked for: see NWI_UNSHELVED.
//
// -1 when no shelf matches, which is a thing the console has to say out loud:
// a mistyped shelf name reads exactly like an empty shelf otherwise.
int nwiShelfNumber(string page, string want) {
	// NOTHING MATCHES NOTHING, though Java disagrees: String.contains("") is
	// true, so an empty setting matched whichever heading KoL happened to list
	// first -- and KoL lists shelf 0 first. A host who blanks the setting gets
	// told there is no such shelf, which is the truth.
	if (want == "") return -1;
	matcher all = create_matcher(NWI_SHELVES_PATTERN, page);
	if (!all.find()) return -1;
	string list = all.group(1);
	string lower = want.to_lower_case();
	matcher one = create_matcher(NWI_SHELF_PATTERN, list);
	while (one.find()) {
		int number = one.group(1).to_int();
		if (number == NWI_UNSHELVED) continue;
		// DECODED FIRST. KoL writes the headings into the page as HTML, so a
		// shelf called "Skills & Crap" arrives as "Skills &amp; Crap" and a
		// host who types its name gets told there is no such shelf.
		string name = one.group(2).entity_decode().to_lower_case();
		if (name.contains_text(lower)) return number;
	}
	return -1;
}

// Every shelf's heading, in order, so the console can offer them rather than
// make the host guess at the spelling. Keyed by KoL's own shelf number, so the
// keys are not contiguous once shelf 0 is left out -- see NWI_UNSHELVED. It is
// left out here rather than where the list is drawn, so that a second place
// offering shelves cannot offer the one that is not a shelf.
string [int] nwiShelfNames(string page) {
	string [int] out;
	matcher all = create_matcher(NWI_SHELVES_PATTERN, page);
	if (!all.find()) return out;
	matcher one = create_matcher(NWI_SHELF_PATTERN, all.group(1));
	while (one.find()) {
		int number = one.group(1).to_int();
		if (number == NWI_UNSHELVED) continue;
		out[number] = one.group(2).entity_decode();
	}
	return out;
}

// The items on one shelf. Keyed by item so a case holding two of a thing on
// one shelf is one prize with a count, which is what KoL's own page says.
nwi_prize [item] nwiShelfOn(string page, int shelf) {
	nwi_prize [item] out;
	// Shelf 0 reads as empty rather than as the whole Display Case, so the
	// invariant holds even for a number that did not come from nwiShelfNumber()
	// -- a hand-written `nwi shelf 0`, or a caller added later. See
	// NWI_UNSHELVED.
	if (shelf <= NWI_UNSHELVED) return out;
	matcher row = create_matcher(NWI_ROW_PATTERN, page);
	while (row.find()) {
		if (row.group(4).to_int() != shelf) continue;
		int id = row.group(3).to_int();
		item what = id.to_item();
		// An item this KoLmafia has never heard of cannot be matched against
		// or sent, so it is left out rather than listed as something nobody
		// can pick. Rare, and worth the console saying the counts differ.
		if (what == $item[none]) continue;
		// AN ITEM THAT CANNOT BE MAILED STAYS ON THE SHELF. It was dropped
		// here for one afternoon and that was wrong twice over: turtle
		// pheromones is untradeable, a host really had put it out as a prize,
		// and a player spent six messages trying to choose something the
		// script could not see and would not explain. A shelf is a record of
		// what is on the shelf.
		//
		// The real problem it was trying to solve is real -- KoL drops an
		// ungiftable attachment and sends the kmail empty, and KoLmafia calls
		// that success -- so the check lives in nwiSendPrize() now, where the
		// failure actually happens and can be reported to the host.
		nwi_prize prize;
		prize.what = what;
		// A step at a time: group(2) is empty when KoL wrote no count, and
		// "".to_int() is 0, which would read as a prize that is not there.
		string many = row.group(2);
		prize.count = (many != "" && many.is_integer()) ? many.to_int() : 1;
		out[what] = prize;
	}
	return out;
}

// --- The cache, in the game's file ------------------------------------------

// Rows as a parameter, so a game that is over can be read the same way -- see
// the same shape on nwiPlayers() in nwi_game.ash. `nwi results` needs the
// shelf to say which prizes nobody picked at all.
int nwiShelfGeneration(string [string] rows) {
	foreach key, value in rows {
		if (key == "shelf:gen" && value.is_integer()) return value.to_int();
	}
	return 0;
}

int nwiShelfGeneration() {
	return nwiShelfGeneration(nwiRead());
}

// When the current generation was read, so the console can say how stale it is.
int nwiShelfReadAt(string [string] rows) {
	foreach key, value in rows {
		if (key == "shelf:at" && value.is_integer()) return value.to_int();
	}
	return 0;
}

int nwiShelfReadAt() {
	return nwiShelfReadAt(nwiRead());
}

nwi_prize [item] nwiShelf(string [string] rows) {
	nwi_prize [item] out;
	int gen = nwiShelfGeneration(rows);
	if (gen == 0) return out;
	string want = "shelf:" + gen + ":";
	foreach key, value in rows {
		if (!key.starts_with(want)) continue;
		string id = key.substring(want.length());
		if (!id.is_integer()) continue;
		item what = id.to_int().to_item();
		if (what == $item[none]) continue;
		nwi_prize prize;
		prize.what = what;
		prize.count = value.is_integer() ? value.to_int() : 1;
		out[what] = prize;
	}
	return out;
}

// BELOW the version it calls: ASH resolves against what it has already read.
nwi_prize [item] nwiShelf() {
	return nwiShelf(nwiRead());
}

// The prizes on the shelf that KoL will not let anybody mail.
//
// TransferItemRequest.generateSubInstances() drops an attachment failing
// isGiftable() -- TRADEABLE || GIFT -- and sendEmpty is true, so the kmail
// goes out empty and KoLmafia calls it a success. An item can be displayable
// and still be neither: turtle pheromones is exactly that, and a host had one
// out as a prize.
//
// Named rather than counted, because the host has to go and find them in the
// Display Case.
// A MYSTERY'S TOKEN IS EXEMPT, and it is the only exemption.
//
// The white elephant on the shelf is never mailed and never taken out of the
// case -- the winner gets the replacement instead -- so whether KoL would
// attach it is not a question anybody has to answer. That is what makes an
// untradeable stand-in a perfectly good mystery box, which it should be: the
// whole point of a token is that it is not the prize.
//
// The replacements are not checked here. They cannot be ungiftable, because
// nwiExtraRefusal() will not let one be saved and the suggestion list does not
// offer one -- and if a hand-edited record somehow held one, the sentence this
// list produces ("take these out of the Display Case") would be wrong anyway:
// extras come from the inventory. nwiSendPrizeOwed() catches that case where
// it belongs, on the winner's row, with the reason on it.
string [int] nwiUnmailableOf(nwi_prize [item] shelf, nwi_extra [int] extras) {
	string [int] out;
	foreach what, prize in shelf {
		if (is_giftable(what)) continue;
		int id = what.to_int();
		if ((extras contains id) && extras[id].kind == NWI_MYSTERY) continue;
		out[count(out)] = nwiItemName(what);
	}
	return out;
}

string [int] nwiUnmailable(string [string] rows) {
	return nwiUnmailableOf(nwiShelf(rows), nwiExtras(rows));
}

string [int] nwiUnmailable() {
	return nwiUnmailable(nwiRead());
}

// HOW MANY OF EACH EXTRA THE WHOLE SHELF PROMISES, which is the one thing
// about mystery and bonus prizes that cannot be refused one row at a time.
//
// The same bonus item attached to three different prizes is three winners
// expecting it, and the host may hold one. No single row is wrong -- the row
// that tips it over is not the row that caused it -- so it is counted across
// the shelf and said in the console, where the host is looking.
//
// It is the 2026-11-29 bug class exactly: a send attaching fewer than it
// promised reports success either way, and the only account of it is a winner
// counting their kmail.
//
// ONLY WHAT IS STILL ON THE SHELF COUNTS. Rows survive a shelf refresh on
// purpose (see nwi_extra.ash), so a prize the host has taken away may still
// have a row -- and a warning about a prize nobody can win is a warning that
// teaches hosts to ignore warnings.
int [int] nwiExtraPromised(nwi_prize [item] shelf, nwi_extra [int] extras) {
	int [int] out;
	foreach id, e in extras {
		item token = id.to_item();
		if (token == $item[none] || !(shelf contains token)) continue;
		foreach i, part in e.items {
			out[part.id] = out[part.id] + part.many;
		}
	}
	return out;
}

int [int] nwiExtraPromised(string [string] rows) {
	return nwiExtraPromised(nwiShelf(rows), nwiExtras(rows));
}

// The shelf written out for somebody to read.
//
//     pie crust, adder bladder (3), flaming crutch
//
// A COUNT ONLY WHERE THERE IS MORE THAN ONE, because "(1)" after forty names
// is forty pieces of noise and the thing a player is scanning for is the name.
//
// Shelf order is whatever KoL's page gave, which is the order the host put
// them in -- and the order they will see when they go and look.
// Taking a prize map rather than a game's rows, so something which has read
// the live Display Case and kept no record -- `nwi shelfmail`, `nwi testpick`
// -- words the shelf exactly as a game does.
// SEPARATED BY WHATEVER IS ASKED FOR, because the same shelf is read in two
// places that cannot carry the same thing. A kmail is a page the player reads
// standing at the Display Case, and players asked for one prize a line so they
// can run an eye down it -- "\n". A chat line cannot hold a newline at all, so
// the private-message fallback is still ", ". One shelf, two renderings, and
// the sender picks.
// AND A PRIZE THAT IS NOT WHAT IT LOOKS LIKE SAYS SO, which is the half of
// mystery and bonus prizes the players ever see:
//
//     white elephant -- MyStErY GiFt
//     hell's bells hat -- BoNuS PrIzE: hell's bells pants, hell's bells shoes
//
// A MYSTERY NAMES ITS TOKEN AND NOTHING ELSE. A bonus names its extras,
// because a bonus is meant to be picked for. COwliCK, 2026-12-09: "the !shelf
// command can let people know what is a mystery gift (but not what's in it) or
// what extra stuff comes with a prize."
//
// Both wordings are settings, like every other line this script says.
string nwiShelfEntry(nwi_prize [item] shelf, nwi_extra [int] extras, item what) {
	string named = nwiItemName(what);
	if (shelf[what].count > 1) named = named + " (" + shelf[what].count + ")";
	int id = what.to_int();
	if (!(extras contains id)) return named;
	nwi_extra e = extras[id];
	if (e.kind == NWI_MYSTERY) {
		return nwiFill(nwiSayShelfMystery(), "item", named);
	}
	if (e.kind == NWI_BONUS) {
		return nwiFill(nwiFill(nwiSayShelfBonus(), "item", named),
			"bonus", nwiExtraList(e));
	}
	return named;
}

string nwiShelfListOf(nwi_prize [item] shelf, nwi_extra [int] extras, string sep) {
	string out = "";
	foreach what, prize in shelf {
		if (out != "") out = out + sep;
		out = out + nwiShelfEntry(shelf, extras, what);
	}
	return out;
}

// --- And what the channel is told when the picks open ---------------------------
//
// THE SAME TWO FACTS AS THE !shelf LIST, said out loud to everybody rather
// than kmailed to whoever asked. COwliCK, 2026-12-09: "can we have the
// announce describe the bonus boxes and mystery boxes just after the !shelf
// announce is made?" -- which is where nwiOpenPicks() puts them.
//
// ONE LINE FOR ALL THE MYSTERIES, THEN ONE EACH FOR THE BONUSES, in shelf
// order, so the bonus lines and the !shelf list read in the same order as each
// other and as the Display Case the players are standing at.
//
// A MYSTERY NAMES ITS TOKEN AND NOTHING ELSE here too. This is the loudest
// place in the game and the easiest one to leak a surprise from, so what it
// reads is nwiItemName() of the shelf item -- nwiExtraList() is never called
// on a mystery anywhere on this path.
//
// NOTHING AT ALL WHEN THERE IS NOTHING TO SAY: a shelf with no mystery and no
// bonus on it gets no lines, and a game played the way every game before today
// was played says exactly what it used to.

// "A", "A & B", "A, B, & C" -- the host's own format, from 2026-12-09:
// "<itemA>(, <itemB>, & <itemC>)". Two items join with "&" alone, since "A, &
// B" is not a thing anybody writes.
//
// HERE AND NOT BESIDE nwiJoinAnd(), which does the same job with the word
// "and": that one lives in nwi_run.ash, which imports this file rather than
// the other way about, so it cannot be reached from here.
string nwiJoinAmp(string [int] names) {
	int n = count(names);
	if (n == 0) return "";
	if (n == 1) return names[0];
	if (n == 2) return names[0] + " & " + names[1];
	string out = "";
	int i = 0;
	foreach j, name in names {
		if (i == 0) out = name;
		else if (i == n - 1) out = out + ", & " + name;
		else out = out + ", " + name;
		i = i + 1;
	}
	return out;
}

string [int] nwiKindLinesOf(nwi_prize [item] shelf, nwi_extra [int] extras) {
	string [int] out;
	if (count(extras) == 0) return out;

	string [int] mysteries;
	string [int] bonuses;
	foreach what, prize in shelf {
		int id = what.to_int();
		if (!(extras contains id)) continue;
		nwi_extra e = extras[id];
		if (e.kind == NWI_MYSTERY) {
			mysteries[count(mysteries)] = nwiItemName(what);
		} else if (e.kind == NWI_BONUS) {
			bonuses[count(bonuses)] = nwiFill(
				nwiFill(nwiSayBonusPrize(), "item", nwiItemName(what)),
				"bonus", nwiExtraList(e));
		}
	}

	// THE COUNT IS OF PRIZES AND NOT OF COPIES. A shelf holding two of the
	// same white elephant is one mystery -- only one person can win a prize,
	// since two picking it is a collision and nobody gets it -- so the number
	// the room hears is the number of surprises there are to win.
	if (count(mysteries) == 1) {
		out[count(out)] = nwiFill(nwiSayMysteryOne(), "items", mysteries[0]);
	} else if (count(mysteries) > 1) {
		out[count(out)] = nwiFill(
			nwiFill(nwiSayMysteries(), "count", count(mysteries).to_string()),
			"items", nwiJoinAmp(mysteries));
	}
	foreach i, line in bonuses out[count(out)] = line;
	return out;
}

// NO EXTRAS IS STILL A SHELF. `nwi testpick` and a half-written test have a
// prize map and no game to read rows out of, and the plain list is what they
// want -- so the extras-free form stays, rather than every caller building an
// empty map to pass in.
string nwiShelfListOf(nwi_prize [item] shelf, string sep) {
	nwi_extra [int] noExtras;
	return nwiShelfListOf(shelf, noExtras, sep);
}

// BELOW the version it calls: ASH resolves against what it has already read.
string nwiShelfListOf(nwi_prize [item] shelf) {
	return nwiShelfListOf(shelf, ", ");
}

string nwiShelfList(string [string] rows) {
	return nwiShelfListOf(nwiShelf(rows), nwiExtras(rows), ", ");
}

string nwiShelfList() {
	return nwiShelfList(nwiRead());
}

// The same pair for the announcement lines: the decision takes data and is
// testable without a game, the convenience reads the record.
string [int] nwiKindLines(string [string] rows) {
	return nwiKindLinesOf(nwiShelf(rows), nwiExtras(rows));
}

string [int] nwiKindLines() {
	return nwiKindLines(nwiRead());
}

// --- The fetch ---------------------------------------------------------------

record nwi_shelf_read {
	boolean ok;
	string why;        // why not, when it is not ok
	int shelf;         // which shelf number was read
	int items;         // how many prizes are on it
	// Prizes KoLmafia cannot see in its own copy of the Display Case. Not a
	// refusal -- see nwiShelfUnseen() -- but the host should hear it now
	// rather than from a Send button at the end of the evening.
	int unseen;
};

// THE PRIZES KoLmafia CANNOT SEE, which is not the same as the prizes that are
// not there.
//
// display_amount() answers out of a list KoLmafia fetched once this session
// and cannot be made to fetch again from ASH -- DisplayCaseManager.clearCache()
// has one caller and it is the login. If that fetch happened before a prize
// reached the case, or before KoLmafia had ever heard of the item, the prize
// reads as absent for the rest of the evening. nwiSendPrize() no longer
// believes it, and asks KoL instead; this is so the host is told while they
// are still standing at the case.
//
// COUNTED HERE BECAUSE THIS IS THE FIRST MOMENT IT CAN BE. Reading the shelf
// is also what makes display_amount() fetch the case for the first time in
// most sessions -- which is the right moment, because the host has just
// finished stocking it.
//
// A MYSTERY'S TOKEN IS EXEMPT, for the reason it is exempt from
// nwiUnmailable(): it is never taken out of the case, so whether KoLmafia can
// find it there is not a question that decides anything.
int nwiShelfUnseen(nwi_prize [item] prizes, nwi_extra [int] extras) {
	int unseen = 0;
	foreach what, prize in prizes {
		int id = what.to_int();
		if ((extras contains id) && extras[id].kind == NWI_MYSTERY) continue;
		if (display_amount(what) + item_amount(what) < prize.count) {
			unseen = unseen + 1;
		}
	}
	return unseen;
}

int nwiShelfUnseen(nwi_prize [item] prizes) {
	nwi_extra [int] noExtras;
	return nwiShelfUnseen(prizes, noExtras);
}

// The one page fetch this feature makes outside of sending a prize. Called by
// the console's "Read shelf" and "Refresh", never by the chat handler.
// What is on the shelf RIGHT NOW, read from the Display Case and written
// nowhere.
//
// Split out of nwiShelfFetch() so that something which is not a game can ask:
// `nwi shelfmail` sends somebody the prize list with no game running, and the
// page-reading and the good "no shelf called that, yours are:" message should
// exist once.
record nwi_shelf_live {
	boolean ok;
	string why;
	int shelf;
	nwi_prize [item] prizes;
};

nwi_shelf_live nwiShelfLive() {
	nwi_shelf_live out;
	out.shelf = -1;

	// managecollectionSHELVES.php, not managecollection.php. The latter is the
	// put-in/take-out form and has no shelf in it anywhere, which is a
	// half-hour nobody else needs to spend.
	string page = visit_url("managecollectionshelves.php", false);
	if (page == "" || !page.contains_text("addform(")) {
		// Same lesson as reading a mall store: a page that did not arrive and
		// a case with nothing in it are both "no rows", and reporting the
		// first as the second sends the host looking at a shelf that is fine.
		out.why = "the Display Case shelves page did not load";
		return out;
	}

	string want = nwiShelfName();
	int shelf = nwiShelfNumber(page, want);
	if (shelf < 0) {
		// NAMED, NOT DUMPED. The first version put the shelves map through
		// to_json(), which on a real Display Case is twenty-one headings of
		// raw JSON across the page. What the host needs is the list they can
		// pick the right spelling out of.
		string list = "";
		// No "-none-" test here any more: nwiShelfNames() does not return it.
		// Two places deciding the same thing is how the readers that matter
		// came to be the unguarded ones -- see NWI_UNSHELVED.
		foreach i, name in nwiShelfNames(page) {
			if (list != "") list = list + ", ";
			list = list + name;
		}
		out.why = "no shelf called \"" + want + "\". Yours are: " + list;
		return out;
	}

	out.prizes = nwiShelfOn(page, shelf);
	out.shelf = shelf;
	out.ok = true;
	return out;
}

nwi_shelf_read nwiShelfFetch() {
	nwi_shelf_read out;
	out.shelf = -1;
	if (nwiGameId() == "") {
		out.why = "there is no game to read a shelf for";
		return out;
	}

	nwi_shelf_live live = nwiShelfLive();
	if (!live.ok) {
		out.why = live.why;
		return out;
	}

	nwi_prize [item] prizes = live.prizes;
	int gen = nwiShelfGeneration() + 1;
	buffer lines;
	foreach what, prize in prizes {
		lines.append("shelf:" + gen + ":" + what.to_int() + "\t" + prize.count + "\n");
	}
	lines.append("shelf:at\t" + (now_to_int() / 1000) + "\n");
	// THE GENERATION LAST, so a read interrupted half way through leaves the
	// previous shelf intact rather than a new one with some of its items.
	lines.append("shelf:gen\t" + gen + "\n");
	append_buffer_to_file(lines, "data/" + nwiGameFile());

	out.ok = true;
	out.shelf = live.shelf;
	out.items = count(prizes);
	out.unseen = nwiShelfUnseen(prizes, nwiExtras());
	return out;
}
