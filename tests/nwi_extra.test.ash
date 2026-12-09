// tests/nwi_extra.test.ash -- the two kinds of prize that are not what they
// look like, and what a winner is owed because of them.
//
// Run from inside KoLmafia:
//   call tests/nwi_extra.test.ash
//
// NO GAME, NO SHELF, NO LOGIN. Everything here is the decision rather than the
// doing: a row turned into a record and back, and what that record says should
// go in the kmail. The halves that need a game -- writing the row, refusing to
// write it, taking the prize out of the Display Case -- are elsewhere, and
// this is the split nwiShelfListOf/nwiShelfList and nwiPrizeCountOf/
// nwiPrizeCount already keep, for the reason they keep it: the decision is the
// part that was wrong when something was wrong.
//
// WHAT IT IS GUARDING. Two of these cases are faults that have shipped in this
// repository in another shape, and one is a fault in the thing being built:
//
//   a count of nought, written into a row, mails nothing and KoLmafia reports
//   success -- the half-empty prize of 2026-11-29;
//
//   an item id this KoLmafia cannot resolve must survive whole, because the
//   id is the only thing a record can keep that means the same to every
//   KoLmafia reading it back -- the lost prize of 2026-12-06;
//
//   a mystery's replacements must NOT be multiplied by the shelf's stack
//   count. A shelf holding two white elephants is still one mystery, and
//   multiplying would hand out two of everything the host listed, which is
//   visible only after the kmail has gone.

import <nwi_extra.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got \"" + got + "\", wanted \"" + want + "\"", "red");
		failures = failures + 1;
	}
}

void checkInt(string what, int got, int want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

void checkTrue(string what, boolean got) {
	if (got) print("ok   " + what);
	else {
		print("FAIL " + what, "red");
		failures = failures + 1;
	}
}

// The owed list, written out so one check can pin the whole answer: order,
// ids and counts together. Order is half of what is being tested -- the shelf
// item goes first, and the host's own order of the extras is kept -- and three
// separate checks could all pass on a list in the wrong order.
string owedRow(nwi_owed owed) {
	return nwiPartsRow(owed.items);
}

nwi_extra made(string kind, int [int] items) {
	nwi_extra out;
	out.kind = kind;
	foreach id, many in items {
		nwi_part part;
		part.id = id;
		part.many = many;
		out.items[count(out.items)] = part;
	}
	return out;
}

void main() {
	// THE FIXTURE ITEMS, checked first and on their own. Two of the cases
	// below turn on one item being mailable and another not, and if KoL ever
	// changes that the failure should say so rather than show up as a refusal
	// that did not happen for reasons nobody can see from the message.
	item fine = $item[soda water];
	item bound = $item[turtle pheromones];
	checkTrue("the fixture's mailable item really is", is_giftable(fine));
	checkTrue("and the bound one really is not", !is_giftable(bound));

	// --- The row -------------------------------------------------------------

	int [int] two;
	two[fine.to_int()] = 1;
	nwi_extra mystery = made(NWI_MYSTERY, two);
	check("a mystery row is the kind and its items", nwiExtraRow(mystery),
		"mystery|" + fine.to_int() + ",1");

	// NORMAL CARRIES NOTHING. The record is append-only, so taking a mystery
	// back off is a later line saying `normal` rather than a deletion -- and
	// that line has to be the word on its own.
	nwi_extra plain;
	plain.kind = NWI_NORMAL;
	check("normal is the word on its own", nwiExtraRow(plain), "normal");
	// A kind nobody set reads as normal rather than as an empty string, so a
	// record never grows a row beginning with "|".
	nwi_extra blank;
	check("and so is a row with no kind at all", nwiExtraRow(blank), "normal");

	check("a row reads back as its kind", nwiExtraOf("bonus|11,2").kind,
		NWI_BONUS);
	checkInt("and its items", count(nwiExtraOf("bonus|11,2|12,1").items), 2);
	checkInt("with the right id", nwiExtraOf("bonus|11,2").items[0].id, 11);
	checkInt("and the right count", nwiExtraOf("bonus|11,2").items[0].many, 2);

	// AN UNKNOWN KIND READS AS NORMAL, which is the only safe fallback: normal
	// is the one reading where the shelf item still goes out. A record written
	// by a later version of this script, or edited by hand, must not turn a
	// prize into something nobody is sent.
	check("a kind nobody knows reads as normal",
		nwiExtraOf("surprise|11,2").kind, NWI_NORMAL);
	check("and so does an empty row", nwiExtraOf("").kind, NWI_NORMAL);
	// Case is not the host's to get right: a hand-edited record saying
	// "Mystery" means a mystery.
	check("the kind is not case-sensitive", nwiExtraOf("MYSTERY|11,1").kind,
		NWI_MYSTERY);

	// THE WHOLE ROW SURVIVES A TRIP THROUGH BOTH, which is the pair of
	// functions nothing else in the file may spell by hand.
	check("a row round-trips", nwiExtraRow(nwiExtraOf("bonus|11,2|12,1")),
		"bonus|11,2|12,1");

	// --- Items and counts ----------------------------------------------------

	// ANYTHING THAT IS NOT A PAIR OF INTEGERS IS SKIPPED, not guessed at. A
	// half-written entry that became item 0 would be a prize nobody could see
	// was missing.
	checkInt("a one-sided entry is skipped", count(nwiPartsOf("11")), 0);
	checkInt("and so is a non-numeric id", count(nwiPartsOf("eleven,2")), 0);
	checkInt("and a non-numeric count", count(nwiPartsOf("11,two")), 0);
	checkInt("and item 0", count(nwiPartsOf("0,2")), 0);
	checkInt("a good entry beside a bad one still reads",
		count(nwiPartsOf("11,2|rubbish|12,1")), 2);

	// A COUNT OF NOUGHT IS READ AS ONE, which is the 2026-11-29 bug class: a
	// row claiming nought mails nothing and KoLmafia reports success either
	// way, so there is no number a reader could notice was wrong.
	checkInt("nought is read as one", nwiPartsOf("11,0")[0].many, 1);
	checkInt("and so is a negative count", nwiPartsOf("11,-3")[0].many, 1);
	check("and nought is written as one", nwiPartsRow(nwiPartsOf("11,0")),
		"11,1");

	// THE HOST'S ORDER IS KEPT, and this is why nwi_part is a list rather than
	// an id-keyed map: an ASH map iterates in KEY order, so a bonus of three
	// outfit pieces would be read back sorted by item id. That order is what
	// the !shelf kmail and the winner's announcement print.
	check("the order is the host's, not the ids'",
		nwiPartsRow(nwiPartsOf("99,1|11,1|55,1")), "99,1|11,1|55,1");

	// AN ID THIS KoLmafia CANNOT RESOLVE SURVIVES WHOLE. 999999 is past any
	// item KoL has, so this case cannot stop being true the way a real-but-new
	// id would. The lost prize of 2026-12-06 is exactly an id the build could
	// not turn into an item.
	checkInt("an id nobody knows is kept", nwiPartsOf("999999,2")[0].id,
		999999);
	check("and written back unchanged", nwiPartsRow(nwiPartsOf("999999,2")),
		"999999,2");

	// --- What a winner is owed ------------------------------------------------

	nwi_extra [int] none;
	int token = $item[Hodgman's blanket].to_int();
	int extra = fine.to_int();

	// A prize nobody has set up is the shelf item at its shelf count, which is
	// every prize in every game played before this feature existed.
	check("an ordinary prize is itself, at its shelf count",
		owedRow(nwiOwedOf(none, token, 3)), token + ",3");
	checkTrue("and is neither a mystery nor a bonus",
		!nwiOwedOf(none, token, 3).mystery && !nwiOwedOf(none, token, 3).bonus);
	// NOT ZERO, EVER, for the reason nwiPrizeCountOf() falls back to one: a
	// prize the shelf has no count for is still a prize somebody won.
	check("a shelf count of nought still sends one",
		owedRow(nwiOwedOf(none, token, 0)), token + ",1");

	nwi_extra [int] set;
	int [int] replacement;
	replacement[extra] = 2;
	set[token] = made(NWI_MYSTERY, replacement);

	// THE TOKEN IS NOT IN THE LIST. The white elephant stays in the host's
	// Display Case; the winner gets the replacement instead.
	check("a mystery sends the replacement and not the token",
		owedRow(nwiOwedOf(set, token, 1)), extra + ",2");
	checkTrue("and says it is one", nwiOwedOf(set, token, 1).mystery);

	// AND IT IS NOT MULTIPLIED BY THE STACK. A shelf of two white elephants is
	// still one mystery -- only one person can ever win a prize, since two
	// picking it is a collision and nobody gets it. Multiplying would send two
	// of everything the host listed.
	check("a stack of two tokens is still one mystery",
		owedRow(nwiOwedOf(set, token, 2)), extra + ",2");

	set[token] = made(NWI_BONUS, replacement);
	check("a bonus sends the prize first, then the extras",
		owedRow(nwiOwedOf(set, token, 3)), token + ",3|" + extra + ",2");
	checkTrue("and says it is one", nwiOwedOf(set, token, 3).bonus);
	checkTrue("and not a mystery", !nwiOwedOf(set, token, 3).mystery);

	// A ROW FOR ANOTHER PRIZE IS ANOTHER PRIZE'S. The map is keyed by the
	// shelf item, and a prize with no row of its own is ordinary.
	check("a prize with no row of its own is ordinary",
		owedRow(nwiOwedOf(set, extra, 1)), extra + ",1");

	// --- What may not be saved ------------------------------------------------
	//
	// A MYSTERY WITH NOTHING TO SEND IS A PRIZE OF NOTHING, and the record
	// never holds one: this is the refusal, and it is a refusal rather than a
	// warning because a warning is a state the record CAN reach -- every
	// reader downstream would then have to cope with it.

	check("an ordinary prize with nothing in it is fine",
		nwiExtraRefusal(plain), "");

	nwi_extra emptyMystery;
	emptyMystery.kind = NWI_MYSTERY;
	checkTrue("an empty mystery is refused",
		nwiExtraRefusal(emptyMystery) != "");
	checkTrue("and it says what to do about it",
		nwiExtraRefusal(emptyMystery).contains_text("name at least one item"));

	nwi_extra emptyBonus;
	emptyBonus.kind = NWI_BONUS;
	checkTrue("an empty bonus is refused too",
		nwiExtraRefusal(emptyBonus) != "");

	int [int] good;
	good[extra] = 1;
	check("a mystery with something in it is fine",
		nwiExtraRefusal(made(NWI_MYSTERY, good)), "");

	// KoL WILL NOT ATTACH IT. TransferItemRequest drops an attachment failing
	// isGiftable() and sends the kmail anyway, which KoLmafia calls a success
	// -- so an unmailable extra is a kmail that arrives empty. The suggestion
	// list does not offer one, so the only way to name one is to type it, and
	// this is where that is answered.
	int [int] cannot;
	cannot[bound.to_int()] = 1;
	checkTrue("an extra KoL will not mail is refused",
		nwiExtraRefusal(made(NWI_BONUS, cannot)) != "");
	checkTrue("and it is named",
		nwiExtraRefusal(made(NWI_BONUS, cannot))
			.contains_text(nwiItemName(bound)));

	int [int] unknown;
	unknown[999999] = 1;
	checkTrue("an extra this KoLmafia cannot resolve is refused",
		nwiExtraRefusal(made(NWI_MYSTERY, unknown)) != "");
	checkTrue("and said by its id",
		nwiExtraRefusal(made(NWI_MYSTERY, unknown)).contains_text("999999"));

	// --- Saying what they are --------------------------------------------------

	int [int] pair;
	pair[extra] = 1;
	nwi_extra listed = made(NWI_MYSTERY, pair);
	// A COUNT ONLY WHERE THERE IS MORE THAN ONE, the convention
	// nwiShelfListOf() keeps: "(1)" after every name is noise.
	check("one of something is named without a count", nwiExtraList(listed),
		nwiItemName(fine));
	listed.items[0].many = 3;
	check("more than one says how many", nwiExtraList(listed),
		nwiItemName(fine) + " (3)");
	// Named through nwiPrizeNameOf(), so an item the build cannot resolve
	// reads as "item #999999" and not as the word "none" -- which a host
	// would otherwise read out loud in a channel.
	check("and one nobody knows is named by its id",
		nwiExtraList(made(NWI_BONUS, unknown)), "item #999999");
	check("nothing at all is nothing", nwiExtraList(plain), "");

	if (failures == 0) print("nwi_extra: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
