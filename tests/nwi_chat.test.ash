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
// For nwiPhase() alone, which the live-game guard in main() reads. nwi_chat.ash
// does not import nwi_game.ash -- what it says and where it says it does not
// depend on what stage a game is at -- so the guard has to ask for it.
import <nwi_game.ash>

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
	// NOT OVER A LIVE GAME, which is the guard nwi_game.test.ash and
	// nwi_results.test.ash both carry and this one did not.
	//
	// It writes no phase and repoints no game, so the record is not in danger
	// the way it is in those two. What it moves is where a game is PLAYED:
	// nwiPlayIn goes to "clan" and then to "nonsense" to prove the fallback,
	// and nwiTalkieFrequency to "" and then "7". Run during open signups, the
	// console's radio and nwiHomeChannel() move under a running game, every
	// line already said points at the old place, and the frequency is left
	// tuned to a number nobody is listening on.
	//
	// And the one that outlives the run: nwiDryRun is turned OFF partway
	// through, on purpose, to check that a live line is handed to the page. An
	// abort anywhere between there and the restore at the foot of this file
	// leaves a fresh install with the dry run off -- which is the single guard
	// the whole project leans on. A note asking the reader to check `get
	// nwiDryRun` afterwards was doing that job, and a note is a hope.
	string live = nwiPhase();
	if (live != "idle" && live != "done") {
		print("nwi_chat: a game is live (" + live + ") -- not running over it.", "red");
		print("Finish or abandon it first; this test moves nwiPlayIn and the"
			+ " dry run.", "red");
		return;
	}

	string wasDry = get_property("nwiDryRun");
	// WHICH GAME THIS IS, pinned for the reason nwi_game.test.ash gives:
	// a host whose own nwiMode is `ewi` would otherwise have this file open
	// its games as the other game and read every pick by the wrong rule.
	string wasMode = get_property("nwiMode");
	string wasTalkie = get_property("nwiSayInTalkie");
	string wasGames = get_property("nwiSayInGames");
	string wasClan = get_property("nwiSayInClan");
	string wasFreq = get_property("nwiTalkieFrequency");
	string wasPlayIn = get_property("nwiPlayIn");
	// The real wording of the signpost is checked below, so the preference that
	// can override it has to be out of the way and put back.
	string wasSignpost = get_property("nwiSayOpenElsewhere");
	set_property("nwiDryRun", "true");
	set_property("nwiMode", "nwi");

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

	// --- The signpost names WHERE THE GAME IS ---------------------------------
	//
	// Which channel got which wording was already pinned above. What was not is
	// what the signpost SAYS, and that is where this went wrong in public: the
	// two elsewhere defaults wrote "/talkie <freq>" out by hand, so Ryu Gin's
	// game in /games on 2026-12-09 was announced in /talkie, to the people
	// already sitting in /talkie, as being in /talkie 42. The channel they were
	// told to go to was the one they were reading it in.
	//
	// So the signpost takes <channel> now, and this is the case the old wording
	// could not express at all.

	string signpost = "GO TO <channel>";

	set_property("nwiPlayIn", "games");
	nwi_said inGames = nwiAnnounce(here, signpost);
	check("a game in games is named in talkie",
		grafIn(inGames, "talkie"), "/talkie GO TO /games");
	check("and in clan", grafIn(inGames, "clan"), "/clan GO TO /games");
	check("while games itself gets the home wording",
		grafIn(inGames, "games"), "/games HOME");

	// A GAME IN /talkie STILL NAMES ITS FREQUENCY, which is the whole reason
	// the old wording hard-coded one: "/talkie" on its own is a radio nobody is
	// tuned to. nwiChannelSaid() carries it, so the fix costs that nothing.
	set_property("nwiPlayIn", "talkie");
	nwi_said inTalkie = nwiAnnounce(here, signpost);
	check("a talkie game is named with its frequency",
		grafIn(inTalkie, "games"), "/games GO TO /talkie 7");

	// And the shipped default, since the wording is the thing that was wrong --
	// a host who never touches a preference is the host this happened to.
	set_property("nwiSayOpenElsewhere", "");
	set_property("nwiPlayIn", "games");
	nwi_said shipped = nwiAnnounce(nwiSayOpen(), nwiSayOpenElsewhere());
	check("the default signpost points at the game, not at talkie",
		grafIn(shipped, "talkie"),
		"/talkie Signups for Nobody Wants It are now OPEN in /games.");
	set_property("nwiSayOpenElsewhere", wasSignpost);

	// Back where the block below expects it: that one unticks everything and
	// reads home as clan.
	set_property("nwiPlayIn", "clan");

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
	// THE OTHER HALF OF THIS CONTRAST WAS toPage, NOT `sent`. A check on
	// drySaid.sent sat here and pinned nothing: nwiAnnounce() never assigns
	// `sent` at all, so it could only ever be false and the check could only
	// ever pass. That is exactly why the live one further up was removed --
	// and this one was left behind in the same breath. liveSaid.toPage and
	// drySaid.toPage above are the statements that can fail.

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

	// --- The two numbers a host can set to something harmful ----------------
	//
	// THE GAP IS PAID ON SOMEBODY ELSE'S THREAD NOW. nwiPace() waits it out
	// with waitq(), and the chatbot runs inline on KoLmafia's chat poller --
	// in stock KoLmafia, inside whatever chatbot script the host has
	// installed. Two minutes a reply parks that thread, with the host's other
	// handlers not running and incoming chat queued behind it.
	string wasGap = get_property("nwiSendGapSeconds");
	set_property("nwiSendGapSeconds", "120");
	check("an absurd gap is capped", nwiSendGapSeconds(), NWI_GAP_MAX);
	set_property("nwiSendGapSeconds", "5");
	check("a sane one is left alone", nwiSendGapSeconds(), 5);
	set_property("nwiSendGapSeconds", "-3");
	check("and a negative one is no gap, not a negative wait",
		nwiSendGapSeconds(), 0);
	set_property("nwiSendGapSeconds", wasGap);

	// A WINDOW OF NOUGHT IS NOT A WINDOW. nwiOpen() falls back to this when it
	// is handed nought or less, so a setting of 0 made that fallback answer 0
	// as well -- signups opening and closing inside one tick, which is the
	// hole the fallback was closing.
	string wasWindow = get_property("nwiSignupMinutes");
	set_property("nwiSignupMinutes", "0");
	check("a window of nought reads as the default", nwiSignupMinutes(), 30);
	set_property("nwiSignupMinutes", "-5");
	check("and so does a negative one", nwiSignupMinutes(), 30);
	set_property("nwiSignupMinutes", "20");
	check("a real one is its own", nwiSignupMinutes(), 20);
	set_property("nwiSignupMinutes", wasWindow);

	set_property("nwiDailySendCap", wasCap);
	set_property("_nwiSent", wasSent);

	set_property("nwiMode", wasMode);
	set_property("nwiDryRun", wasDry);
	set_property("nwiSayInTalkie", wasTalkie);
	set_property("nwiSayInGames", wasGames);
	set_property("nwiSayInClan", wasClan);
	set_property("nwiTalkieFrequency", wasFreq);
	set_property("nwiPlayIn", wasPlayIn);
	set_property("nwiSayOpenElsewhere", wasSignpost);

	if (failures == 0) print("nwi chat: all checks passed", "green");
	else print(failures + " check(s) failed", "red");
}
