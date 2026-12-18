// tests/nwi_ewilist.test.ash -- reading a ranked list out of one chat message.
//
// Run from inside KoLmafia:  call tests/nwi_ewilist.test.ash
//
// WHAT IT IS FOR. Everybody Wins It's whole input is one private message
// holding several item names: "spice melange, pottery hat, foul line". There
// is no keyword and no form -- COwliCK, 2026-12-13: "comma separated in chat"
// -- so everything about what a player meant is read out of that one string,
// by nwiReadList() in relay/nwi_match.ash, and this is the file that says what
// it reads.
//
// IT WRITES NOTHING, like tests/nwi_ewi.test.ash and for its reason: the shelf
// is built here rather than read from a game, so there is no record and no
// index, and nothing here changes a preference.
//
// IT DOES READ SOME, and this is the caveat to run it with. The matcher's own
// settings (nwiTypoMax, nwiNearCount) fall back to their defaults when
// get_property answers "" -- which is what a logged-out headless run answers,
// so the typo budget below is the real one. The REFUSALS are a different
// matter: nwiListRefusal() reads five wording preferences, and the checks
// below match on phrases from their DEFAULTS. A host who has reworded their
// refusals will see those checks go red against perfectly good code, and the
// answer is to read what their wording actually says, not to change this file.
// Everything up to "The refusals" is wording-free.
//
// WHAT IS NOT HERE. "A refused list must not overwrite one that read" and "a
// second readable list replaces the first, whole" are rules about the RECORD,
// kept by nwiBotList() through nwiHasList() and nwiSetList(), and a record
// needs a game id, which needs a preference. They are checked in the dry run
// instead -- see the README's own note on that.

import <nwi_match.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

void check(string what, int got, int want) {
	check(what, got.to_string(), want.to_string());
}

void check(string what, boolean got, boolean want) {
	check(what, got.to_string(), want.to_string());
}

// A shelf, built the way nwiShelf() would hand one over.
nwi_prize [item] shelf;

void stock(item what, int n) {
	nwi_prize prize;
	prize.what = what;
	prize.count = n;
	shelf[what] = prize;
}

stock($item[seal tooth], 1);
stock($item[helmet turtle], 2);
stock($item[pail], 1);

// The ids, so a resolved list can be checked against them rather than against
// numbers written out by hand.
int TOOTH = $item[seal tooth].to_int();
int HELMET = $item[helmet turtle].to_int();
int PAIL = $item[pail].to_int();

// The resolved list as one readable string, which is the only thing worth
// comparing: it carries the ORDER, and the order is half of what a player sent.
string ids(nwi_listread got) {
	string out = "";
	foreach i, id in got.ids {
		if (out != "") out = out + ",";
		out = out + id;
	}
	return out;
}

// --- The plain case ---------------------------------------------------------

nwi_listread three = nwiReadList("seal tooth, helmet turtle, pail", shelf);
check("three names read", three.ok, true);
check("in the order they were sent", ids(three),
	TOOTH + "," + HELMET + "," + PAIL);
// READ BACK IN THE SAME ORDER, because a fuzzy matcher is only safe if the
// player can see what it made of them -- and here the ranking is theirs too.
check("and named back in that order", three.named,
	"seal tooth, helmet turtle, pail");

// ONE NAME IS A LIST OF ONE. A player who wants one thing and nothing else
// should not have to learn a syntax to say so.
nwi_listread single = nwiReadList("pail", shelf);
check("one name is a list", single.ok, true);
check("of one", count(single.ids), 1);

// --- What people actually type -----------------------------------------------
//
// THE SPACES ARE THEIRS, not the format's. "a, b ,c" is a thing people send
// and refusing it would be refusing somebody over whitespace.

nwi_listread loose = nwiReadList("  pail ,seal tooth  ,  helmet turtle", shelf);
check("spacing anywhere is fine", loose.ok, true);
check("and the order survives it", ids(loose),
	PAIL + "," + TOOTH + "," + HELMET);

// A TRAILING COMMA IS NOT AN ENTRY, and neither is a doubled one: both are
// punctuation, and a list refused over punctuation is a list refused for
// nothing.
nwi_listread trailing = nwiReadList("pail, seal tooth,", shelf);
check("a trailing comma is ignored", trailing.ok, true);
check("and changes nothing", count(trailing.ids), 2);

nwi_listread doubled = nwiReadList("pail,,seal tooth", shelf);
check("so is an empty entry in the middle", doubled.ok, true);
check("and it changes nothing either", count(doubled.ids), 2);

// --- Duplicates ----------------------------------------------------------------
//
// COwliCK, 2026-12-13: "echo back the cleaned up picks to the user but drop
// silently." A name twice is a rank that cannot be reached -- the first one
// wins the prize or nobody does -- so there is nothing for the player to
// decide and nothing worth a sentence about it.

nwi_listread twice = nwiReadList("pail, seal tooth, pail", shelf);
check("a repeat is dropped", twice.ok, true);
check("leaving the first of them", ids(twice), PAIL + "," + TOOTH);
// AND THE ECHO IS THE CLEANED LIST, which is how a player finds out: they are
// told what was taken, not what was thrown away.
check("and the echo says what was taken", twice.named, "pail, seal tooth");

// TWO SPELLINGS OF ONE PRIZE ARE ONE DUPLICATE, which is why the
// de-duplication is on the resolved id and not on the words: the matcher is
// case-insensitive, takes aliases and takes typos, so the same prize can
// arrive twice without the two entries looking alike at all.
nwi_listread spelled = nwiReadList("PAIL, pail", shelf);
check("two spellings of one prize are one entry", count(spelled.ids), 1);
check("and it is the prize", ids(spelled), PAIL.to_string());

// --- One bad entry refuses the whole list ------------------------------------
//
// COwliCK, 2026-12-13, asked what to do with a list holding one unreadable
// name: "Refuse the whole list." The reason it is the safer of the two: a
// player who sent five and had four taken has no way to see which four without
// reading carefully, and the ranking they get is not the ranking they sent.

nwi_listread bad = nwiReadList("pail, a sack of doorknobs, seal tooth", shelf);
check("one bad entry refuses it", bad.ok, false);
check("nothing is resolved", count(bad.ids), 0);
// THE WORDS COME BACK, which is the whole reason this path has its own
// refusal: "I couldn't find that on the shelf" is answerable when one name was
// sent and unanswerable when three were.
check("and the words that failed are named", bad.failed, "a sack of doorknobs");

string refusal = nwiListRefusal(bad.near, count(shelf), bad.failed);
check("the refusal quotes them",
	refusal.contains_text("\"a sack of doorknobs\""), true);
check("and says nothing was taken",
	refusal.contains_text("haven't taken any of it"), true);
// NO QUESTION IN IT, which is the rule the whole pick path was reworded for on
// 2026-12-11: players answer a question with "Yes", and a matcher that reads
// item names can only refuse that.
check("and asks nothing", refusal.contains_text("?"), false);

// NOTHING CLOSE IS NOT NOTHING TO SAY: with no suggestion to offer, the
// refusal points at the one thing that always helps, which is the list.
check("with nothing close it offers the shelf",
	refusal.contains_text(nwiShelfCommand()), true);

// --- The other two refusals --------------------------------------------------
//
// THE MATCH IS BUILT BY HAND HERE, and that is the point rather than a
// shortcut: these two branches are about WORDING, and reaching them through
// the matcher would mean finding a phrase that is close to a shelf item
// without matching it -- a phrase whose existence depends on nwiTypoMax, on
// the alias table and on which three prizes this fixture happens to stock. A
// test that fragile would be testing the matcher, which
// tests/nwi_match.test.ash already does, instead of the sentence.

nwi_match oneClose;
oneClose.near[0] = "seal tooth";
string closest = nwiListRefusal(oneClose, count(shelf), "seel tooth");
check("one suggestion reads as one", closest.contains_text("closest I have is"), true);
check("and names it", closest.contains_text("seal tooth"), true);
check("and names their words too",
	closest.contains_text("\"seel tooth\""), true);

nwi_match twoClose;
twoClose.near[0] = "seal tooth";
twoClose.near[1] = "helmet turtle";
string closer = nwiListRefusal(twoClose, count(shelf), "seal turtle");
// "The closest I have are X" WITH ONE NAME IN IT is the kind of thing nobody
// notices until a player is reading it, which is why there are two settings.
check("two suggestions read as two", closer.contains_text("closest I have are"), true);
check("joined with or", closer.contains_text("seal tooth or helmet turtle"), true);

// SEVERAL MATCHED IS NOT NONE MATCHED, and in a list it is still the list that
// has to come again: the pick path says "send the name of the one you want",
// which is the wrong instruction for somebody who sent five names.
nwi_match ambiguous;
ambiguous.several[0] = "helmet turtle";
ambiguous.several[1] = "seal tooth";
string several = nwiListRefusal(ambiguous, count(shelf), "the thing");
check("several matched names them", several.contains_text("seal tooth"), true);
check("and still asks for the whole list",
	several.contains_text("whole list again"), true);

// SEVERAL ENTRIES FAILED, which is the common shape of a bad list and the one
// the refusal used to answer by naming the first and saying "with that one
// fixed" -- so a player with three bad entries learned about them one round
// trip at a time. `failed` stays the first (the near misses beside it are
// about that entry); `bad` carries them all.

// ON THIS FIXTURE'S SHELF: pail, then two entries that are not. "spice
// melange" would have been a third bad entry -- it reads as an item name but
// this shelf does not stock it, which is the whole point of the matcher
// taking a shelf.
nwi_listread many = nwiReadList(
	"pail, a sack of doorknobs, seal tooth, wrong thing entirely",
	shelf);
check("a list with two bad entries is refused", many.ok, false);
check("and every bad entry is kept", count(many.bad), 2);
check("the first is still `failed`", many.failed, "a sack of doorknobs");
string plural = nwiListRefusalMany(many.bad);
check("the plural refusal names them both",
	plural.contains_text("\"a sack of doorknobs\"")
		&& plural.contains_text("\"wrong thing entirely\""), true);
check("joined with and", plural.contains_text("and \"wrong thing entirely\""), true);
check("and asks for the whole list again",
	plural.contains_text("whole list again"), true);
// THE RULE THAT HOLDS FOR ALL FOUR REFUSALS, not just the one above: a
// question is answered with "Yes" by somebody, and nothing here can read that.
check("no refusal asks a question",
	refusal.contains_text("?") || closest.contains_text("?")
		|| closer.contains_text("?") || several.contains_text("?")
		|| plural.contains_text("?"), false);

// --- A message that was not a list at all --------------------------------------
//
// THE PICK WINDOW IS A CONVERSATION. People talk in it, and "thanks!" is not a
// ranked list -- it comes back as a refusal with nothing to quote, which is
// what nwiBotList() hands to the pick path's own wording rather than this one.

nwi_listread chat = nwiReadList("thanks!", shelf);
check("talking is not a list", chat.ok, false);
check("and it does name what failed", chat.failed, "thanks!");

nwi_listread nothing = nwiReadList("", shelf);
check("an empty message is not a list", nothing.ok, false);
// NOTHING TO QUOTE, which is the one case the pick path's refusal is the right
// words for: there is no entry to name back.
check("and has no words to name", nothing.failed, "");

nwi_listread commas = nwiReadList(",,,", shelf);
check("and neither is punctuation", commas.ok, false);
check("with nothing to name there either", commas.failed, "");

if (failures == 0) print("nwi ewi list: all checks passed", "green");
else print("nwi ewi list: " + failures + " check(s) failed", "red");
