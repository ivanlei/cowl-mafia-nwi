// tests/nwi_chat.test.ash -- which channels a line goes to, and which one of
// them is the game's own.
//
// Run from inside KoLmafia:  call tests/nwi_chat.test.ash
//
// It forces dry run on for its duration and puts back every preference it
// touches, so nothing is said anywhere.
//
// WHAT IT IS FOR. Where announcements go used to be a comma-separated
// nwiChannels and is now a tick a channel, and the ORDER that list carried was
// doing work which is easy to drop in such a change: THE FIRST CHANNEL ON IS
// WHERE THE GAME IS PLAYED. It gets "Signups ... PM to join." while the rest
// get "now OPEN in /talkie <freq>" -- and nwi_run.ash sends six more of the
// game's own lines to that one channel and nowhere else: the roster, the pick
// instruction, the nudge, both kick lines and the winners.
//
// So the case worth a test is not the default, where everything is on and any
// implementation looks right. It is /talkie turned OFF. A host who does that
// is running their game somewhere else, and getting it wrong is not an error:
// it is every line in the channel people are reading pointing them at a radio
// frequency nobody is tuned to.
//
// AND EVERY CHANNEL OFF, which has to be silence -- a host may reasonably run
// the whole game on private messages. nwiHomeChannel() answers "" there, and
// "" arriving at nwiSayIn() would build the graf "/ Signups are now CLOSED.":
// KoL reads a graf whose command it does not recognise as an ordinary chat
// message, so a line meant for nowhere would be said somewhere public. That is
// the planted-fault-shaped bug in this file, and the reason nwiSayIn() refuses
// an empty channel rather than trusting its callers.

import <nwi_chat.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

// The graf that went to one channel, or "" when none did. Matched on the
// prefix nwiSayIn() builds, which is what KoL actually reads.
string grafIn(nwi_said said, string channel) {
	foreach i, line in said.text {
		if (line.starts_with("/" + channel + " ")) return line;
	}
	return "";
}

void ticks(boolean talkie, boolean games, boolean clan) {
	set_property("nwiSayInTalkie", talkie ? "true" : "false");
	set_property("nwiSayInGames", games ? "true" : "false");
	set_property("nwiSayInClan", clan ? "true" : "false");
}

void main() {
	string wasDry = get_property("nwiDryRun");
	string wasTalkie = get_property("nwiSayInTalkie");
	string wasGames = get_property("nwiSayInGames");
	string wasClan = get_property("nwiSayInClan");
	string wasFreq = get_property("nwiTalkieFrequency");
	string wasPlayIn = get_property("nwiPlayIn");
	set_property("nwiDryRun", "true");

	// Distinctive on purpose: the question is which WORDING reached which
	// channel, and the real lines differ by a clause it is easy to miss.
	string here = "HOME";
	string elsewhere = "SIGNPOST <freq>";

	// --- The frequency ---------------------------------------------------------
	//
	// An unset preference reads as the empty string, and the default lives in
	// the reader rather than in KoLmafia's defaults file -- so "never set" and
	// "set to 42" have to answer the same.

	set_property("nwiTalkieFrequency", "");
	check("an unset frequency is 42", nwiTalkieFrequency(), "42");
	set_property("nwiTalkieFrequency", "7");
	check("and a set one is used", nwiTalkieFrequency(), "7");

	// --- All three ticked, playing in talkie, which is the default -------------

	set_property("nwiPlayIn", "talkie");
	ticks(true, true, true);
	check("home is where the preference says", nwiHomeChannel(), "talkie");

	nwi_said all = nwiAnnounce(here, elsewhere);
	check("every channel on is a line", count(all.text), 3);
	check("talkie gets the home wording", grafIn(all, "talkie"), "/talkie HOME");
	check("games gets the signpost", grafIn(all, "games"), "/games SIGNPOST 7");
	check("and so does clan", grafIn(all, "clan"), "/clan SIGNPOST 7");

	// --- Playing somewhere else -----------------------------------------------
	//
	// The ticks have not moved. Under the rule this replaced -- "home is the
	// first channel ticked on" -- this case could not be expressed at all: a
	// host wanting their game in /clan had to untick /talkie to get there.

	set_property("nwiPlayIn", "clan");
	check("home follows the preference, not the ticks", nwiHomeChannel(), "clan");

	nwi_said moved = nwiAnnounce(here, elsewhere);
	check("still three lines", count(moved.text), 3);
	check("clan now gets the home wording", grafIn(moved, "clan"), "/clan HOME");
	check("and talkie points at it", grafIn(moved, "talkie"), "/talkie SIGNPOST 7");

	// --- The play-in channel is announced to with its own tick OFF -------------
	//
	// A host cannot sensibly ask for a game in /clan that /clan is never told
	// about, which is why the page draws that row's tick on and disabled. This
	// is the rule it is drawing.

	ticks(false, false, false);
	check("the play-in channel is still home", nwiHomeChannel(), "clan");

	nwi_said lone = nwiAnnounce(here, elsewhere);
	check("one line, and it is the game's own channel", count(lone.text), 1);
	check("with the home wording", grafIn(lone, "clan"), "/clan HOME");
	check("nothing in talkie", grafIn(lone, "talkie"), "");
	check("nothing in games", grafIn(lone, "games"), "");

	// --- There is always somewhere -------------------------------------------
	//
	// Running silently is nwiDryRun(), not unticking everything: with a radio
	// there is always a channel the game is in. An unknown value answers
	// talkie rather than nothing, so nwiSayIn() can never be handed "" from
	// here -- see nwiPlayIn().

	set_property("nwiPlayIn", "nonsense");
	check("an unknown channel falls back", nwiHomeChannel(), "talkie");

	// The guard itself, which is now unreachable through nwiHomeChannel() and
	// kept anyway: six callers in nwi_run.ash hand its answer straight over.
	nwi_said bare = nwiSayIn("", "Signups are now CLOSED.");
	check("an empty channel says nothing", count(bare.text), 0);
	check("and says why", bare.why, "no channel to say it in");

	// --- With the dry run OFF, which is now a thing a test may do -------------
	//
	// nwiSayIn() no longer says anything in either mode: it builds the grafs
	// and hands them to the console, which is the only half of this script
	// mafia will let speak. So the live path can be exercised here without a
	// word reaching chat -- which was NOT true of the version this replaced,
	// and is why its live path was never tested and shipped broken.
	//
	// WHAT IS CHECKED IS WHERE THE LINES GO. `toPage` is what nwiMoveSaid()
	// routes on, and getting it wrong is silent: the lines would land in the
	// move's `said` list, the page would never be asked to say them, and the
	// Results box would show an announcement that went nowhere. That is
	// exactly the failure this rewrite is for.

	// THE DRY RUN IS OFF FOR THE NEXT FEW LINES, and an abort inside them
	// leaves it off on a live install -- the one guard this whole project
	// leans on. There is no `finally` in ASH. If this file ever stops
	// part-way, check `get nwiDryRun` before touching anything else.
	//
	// Nothing in this section can say a word: nwiSayIn() builds grafs and
	// hands them back, and no PM is sent until the dry run is back on below.
	set_property("nwiDryRun", "false");
	ticks(true, true, true);

	nwi_said liveSaid = nwiAnnounce(here, elsewhere);
	check("a live announcement still builds every line", count(liveSaid.text), 3);
	check("and the console has to say them", liveSaid.toPage, true);
	// `liveSaid.sent` on its own pinned nothing: nwiAnnounce() never assigns
	// `sent` at all, so it could only ever be false. The contrast below, in
	// the dry-run section, is what actually says something.

	nwi_said oneLive = nwiSayIn("talkie", "a line");
	check("one live channel line is the console's too", oneLive.toPage, true);

	// A refusal is still a refusal, and must not be handed over as work.
	nwi_said noneLive = nwiSayIn("", "a line");
	check("an empty channel is not handed over", noneLive.toPage, false);

	set_property("nwiDryRun", "true");

	nwi_said drySaid = nwiAnnounce(here, elsewhere);
	check("a dry run is never handed over", drySaid.toPage, false);
	check("but it still shows every line", count(drySaid.text), 3);

	// THE CONTRAST IS THE POINT, and it is the whole architecture in two
	// lines: a private message really does go out from here, so nwiSayTo()
	// marks it sent even in a dry run, while a channel line never can and
	// nwiSayIn() leaves `sent` false and sets toPage instead.
	//
	// Safe here and nowhere above: the dry run is back on, so nwiSayTo()
	// prints and sends nothing.
	nwi_said pm = nwiSayTo("nwiPlayerPliers", "a line");
	check("a private message goes out from here", pm.sent, true);
	check("a channel line never does", drySaid.sent, false);

	// --- A shelf too long for one kmail ----------------------------------------
	//
	// KoL's limit is 2000 characters. Thirteen prizes is 282 and forty is
	// about 900, so this is not a case anybody has met -- which is exactly why
	// it is worth pinning: the failure would be a player reading a list that
	// stopped early and believing it was the whole shelf.
	//
	// BROKEN BETWEEN ENTRIES, NEVER INSIDE ONE. Half an item name is worse
	// than no item name: it reads as a prize that is not there.

	string shortList = "aaa, bbb, ccc";
	check("a list that fits is one piece", count(nwiChunk(shortList, 100)), 1);
	check("and is unchanged", nwiChunk(shortList, 100)[0], shortList);

	string [int] cut = nwiChunk(shortList, 8);
	check("a list that does not fit is split", count(cut) > 1, true);
	check("on an entry boundary", cut[0], "aaa, bbb");
	check("with the rest after it", cut[count(cut) - 1], "ccc");

	// Nothing is lost: every piece joined back is the list again.
	string rebuilt = "";
	foreach i, piece in cut {
		if (rebuilt != "") rebuilt = rebuilt + ", ";
		rebuilt = rebuilt + piece;
	}
	check("and nothing is dropped", rebuilt, shortList);

	// One entry longer than a whole kmail goes long rather than being lost.
	check("an entry too big to split survives",
		nwiChunk("aaaaaaaaaaaaaaaaaaaa", 5)[0], "aaaaaaaaaaaaaaaaaaaa");

	// --- Broken on whatever joined it ------------------------------------------
	//
	// The kmail puts one prize a line, so the pieces have to break on the line
	// and not on a comma. It is worth saying that the comma was never quite
	// safe: KoL ITEM NAMES CONTAIN COMMAS -- it is why nwiSendPrize() names a
	// prize by id rather than by name -- so a shelf holding one of those could
	// be cut in the middle of it. A newline cannot appear in an item name, so
	// the kmail's splitting is exact for the first time.

	string column = "aaa\nbbb\nccc";
	check("a column that fits is one piece", count(nwiChunk(column, 100, "\n")), 1);
	string [int] lines = nwiChunk(column, 5, "\n");
	check("a column that does not fit is split", count(lines) > 1, true);
	check("on a line boundary", lines[0], "aaa");
	check("with the rest after it", lines[count(lines) - 1], "ccc");

	// The one that matters: a comma INSIDE an entry is not a place to break.
	string commaName = "Doc Clock's thyme cocktail, 2\nwhet stone (30)";
	string [int] safe = nwiChunk(commaName, 30, "\n");
	check("a comma inside a name is not a break",
		safe[0], "Doc Clock's thyme cocktail, 2");
	check("and the entry after it is whole", safe[count(safe) - 1], "whet stone (30)");

	// Asking for no separator is still the comma list every other caller sends.
	check("the default separator is unchanged",
		nwiChunk(shortList, 8)[0], nwiChunk(shortList, 8, ", ")[0]);
	check("and an empty separator splits nothing",
		count(nwiChunk(column, 5, "")), 0);

	// --- The daily ceiling, which is off ---------------------------------------
	//
	// It was 600. What reaching a ceiling does is REFUSE, quietly, in the
	// middle of a game -- a nudge that names nobody, a roster that stops half
	// way, a winners line that never goes. Zero is no ceiling and is the
	// default; a host who wants one sets it and it is still obeyed.
	//
	// The counter is driven here rather than read, so this says the same thing
	// on a fresh install and on one that has run games all day.

	string wasCap = get_property("nwiDailySendCap");
	string wasSent = get_property("_nwiSent");
	set_property("_nwiSent", "5");

	set_property("nwiDailySendCap", "0");
	check("zero is no ceiling", nwiMaySend(), true);
	set_property("nwiDailySendCap", "10");
	check("below a ceiling it may send", nwiMaySend(), true);
	set_property("nwiDailySendCap", "5");
	check("at the ceiling it may not", nwiMaySend(), false);

	set_property("nwiDailySendCap", wasCap);
	set_property("_nwiSent", wasSent);

	set_property("nwiDryRun", wasDry);
	set_property("nwiSayInTalkie", wasTalkie);
	set_property("nwiSayInGames", wasGames);
	set_property("nwiSayInClan", wasClan);
	set_property("nwiTalkieFrequency", wasFreq);
	set_property("nwiPlayIn", wasPlayIn);

	if (failures == 0) print("nwi chat: all checks passed", "green");
	else print(failures + " check(s) failed", "red");
}
