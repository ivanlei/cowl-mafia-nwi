// nwi_prefs.ash -- every setting this script has, and the words it says.
//
// ALL IN PREFERENCES, ALL PREFIXED `nwi`. KoLmafia keeps user preferences per
// character in settings/<name>.txt and will hold any name you give it, so
// nothing here needs a file of its own. The prefix is what makes the whole set
// findable: `get nwi` in the gCLI lists them.
//
// THE DEFAULT LIVES IN THE READER, not in KoLmafia's defaults file. A
// defaults file is the installation's, not the repository's, so a default
// written there is one more thing to keep in step with an update -- and a
// preference that has never been set reads as the empty string, which every
// reader below already has to handle.
//
// AND THE WORDING IS A SETTING TOO. What the host says in channel is their
// voice, not this script's: "Signups for Nobody Wants It are now OPEN. PM to
// join." is the host's own sentence, said the same way 58 times in the logs
// this was built from. Keeping the lines in preferences means they can be
// reworded without touching a file that `git update` will overwrite.

string nwiPref(string name, string fallback) {
	string set = get_property(name);
	return set == "" ? fallback : set;
}

int nwiPrefInt(string name, int fallback) {
	string set = get_property(name);
	if (set == "") return fallback;
	// A step at a time rather than one chained call: ASH's to_int() on a
	// non-numeric string answers 0, and 0 is a meaningful value for several of
	// these (an unlimited player count, a dry run with no gap).
	return set.is_integer() ? set.to_int() : fallback;
}

// --- What the game is ------------------------------------------------------

// WHICH OF THE TWO GAMES THIS IS.
//
//   nwi   Nobody Wants It: one pick each, a prize exactly one person asked
//         for goes to them, a prize two or more asked for goes to nobody.
//   ewi   Everybody Wins It: a ranked list each, resolved a round at a time
//         until everybody has something. See nwi_ewi.ash.
//
// READ ONCE, AT nwiOpen(), AND WRITTEN INTO THE GAME. Everything after that
// asks the record (nwiEwi(rows)) and not this preference, because a game is
// the game it opened as: a host who switches the setting while one is running
// would otherwise have a record half resolved by each rule, which is not a
// state any of this code could be written to survive.
//
// An unknown value answers nwi. There is no third game, and a typo that
// silently ran the OTHER one is the worst way to find that out.
string nwiMode() {
	return nwiPref("nwiMode", "nwi") == "ewi" ? "ewi" : "nwi";
}

// The Display Case shelf the prizes sit on. Matched case-insensitively against
// the shelf headings KoL returns, so "NWI" finds a shelf called "nwi" or
// "NWI prizes".
string nwiShelfName() {
	return nwiPref("nwiShelfName", "NWI");
}

// 0 means unlimited, which is what the host runs: the shelf is stocked to
// however many turned up rather than the other way round ("I wont know how
// many prizes to have up until I know how many players there are").
int nwiPlayerCap() {
	return nwiPrefInt("nwiPlayerCap", 0);
}

// How long signups run for, in minutes. The number a host types on every
// single game, so it is a setting rather than a number in a box -- and it has
// to agree with the ladder below: a 20-minute window under a 25/20/15/10/5
// ladder opens with its first two warnings already past.
// AT LEAST A MINUTE, because this is what nwiOpen() falls back to when it is
// handed nought or less -- and a setting of 0 would have made that fallback
// answer 0 as well, which is the hole it was closing. Bounded here rather than
// there so that every reader of the window gets a usable number, including the
// label the console draws from it.
int nwiSignupMinutes() {
	int set = nwiPrefInt("nwiSignupMinutes", 30);
	return set < 1 ? 30 : set;
}

// --- Where it is said ------------------------------------------------------

// ONE TICK A CHANNEL, which is what replaced a comma-separated nwiChannels.
// The thing a host wants to change is "stop posting in /games", and under a
// list that was an edit which could also name a channel KoL does not have,
// name the same one twice, or carry a typo -- and a typo announced NOWHERE,
// with nothing anywhere to say that it had. A tick cannot be any of those.
//
// THE ORDER LIVES HERE now that the list no longer carries one, and it is
// load-bearing: nwiHomeChannel() takes the first channel that is on. See its
// header in nwi_chat.ash.
//
// Three, because they are the three the logs announce in. /games is not among
// the channels a chatbot script can READ (see nwi_bot.ash), which is no
// reason a line cannot go out TO it.
string [int] nwiChannelOrder() {
	string [int] out;
	out[0] = "talkie";
	out[1] = "clan";
	out[2] = "games";
	return out;
}

// WHERE THE GAME IS PLAYED, said out loud.
//
// This was "the first channel ticked on", which was clever and invisible: the
// order of three tickboxes silently decided which channel got "PM to join" and
// which got a signpost, and nothing on the page said so. A host reordering
// their ticks would have moved their game.
//
// An unknown value answers talkie rather than nothing. The page offers three
// radio buttons so there is no way to type a fourth, and a game with nowhere to
// be played is not a state worth having -- running silently is nwiDryRun().
string nwiPlayIn() {
	string set = nwiPref("nwiPlayIn", "talkie");
	foreach i, channel in nwiChannelOrder() {
		if (channel == set) return set;
	}
	return "talkie";
}

// All three on by default, which is what every game in the logs did.
//
// An unknown channel answers false rather than true. The only caller walks
// nwiChannelOrder(), so a name arriving here at all is a mistake, and a
// mistake that stays quiet beats one that posts.
boolean nwiChannelOn(string channel) {
	if (channel == "talkie") return nwiPref("nwiSayInTalkie", "true").to_boolean();
	if (channel == "games") return nwiPref("nwiSayInGames", "true").to_boolean();
	if (channel == "clan") return nwiPref("nwiSayInClan", "true").to_boolean();
	return false;
}

// The number /games and /clan tell people to tune to. KoL's /talkie is a radio
// with a frequency, and an announcement that does not say which one is an
// announcement nobody can act on.
string nwiTalkieFrequency() {
	return nwiPref("nwiTalkieFrequency", "42");
}

// WHERE THE GAME IS, as a player reads it: "/talkie 42", or "/clan".
//
// The channel's name on its own is not enough for /talkie, which is a radio --
// somebody told to listen in /talkie and not told which frequency hears
// nothing. The other two have no frequency to name, so naming one there would
// be noise.
//
// For a message to ONE PLAYER, which is the only thing that needs it: a line
// said IN a channel does not have to say where it is. See nwiSayAdded().
string nwiChannelSaid() {
	string channel = nwiPlayIn();
	return "/" + channel + (channel == "talkie" ? " " + nwiTalkieFrequency() : "");
}

// How often to say the game is open, in minutes, while signups run.
//
// AN INTERVAL RATHER THAN A LADDER. This was the literal string
// "25,20,15,10,5", which is a list a host has to keep in step with their signup
// length by hand: change the window to ten minutes and the first three rungs
// are already in the past before anybody reads them.
//
// The rungs are derived instead -- from signupMinutes - every, down to every --
// and 30 with a 5 gives back 25, 20, 15, 10, 5 exactly, which is the whole
// argument for the shape. A 3 minute window with a 1 gives 2 and 1, which is
// what makes the thing testable in an evening rather than half an hour at a
// time. See nwiLadderRungs() in nwi_run.ash.
//
// 0 turns the ladder off and leaves only the final warning.
int nwiAnnounceEvery() {
	return nwiPrefInt("nwiAnnounceEvery", 5);
}

// Whether the page closes signups itself when their time is up.
//
// ON, and the tick is for turning it off. KoLmafia's own guard against a
// runaway is nwiDryRun(), which is on until a host turns it off, so a fresh
// install cannot surprise anybody with this.
//
// It is only the CLOSE that is optional. The warnings are not: they say the
// game is still open, which is true whether or not anybody pressed a button,
// and a warning sent late is worth more than one not sent.
boolean nwiAutoClose() {
	return nwiPref("nwiAutoClose", "true").to_boolean();
}

// --- What the host calls people ---------------------------------------------
//
// The host does not read KoL names out. A real roster is forty nicknames of
// four or five letters, shortened by hand every night, because forty full
// names do not fit in two messages and nobody recognises themselves in one
// anyway.
//
// ONE PREFERENCE FOR ALL OF THEM, and they outlive the game: a nickname typed
// tonight is still there next week, which is the whole point of typing it.
//
// `name=nick|name=nick`. KoL names are letters, digits, spaces and
// underscores, so neither separator can appear in one; nwiSetNickname() strips
// both from the nickname, where a host could type anything.
//
// SPLIT ON "\\|", NOT "|". ASH's split_string takes a REGEX, and a bare "|"
// is alternation matching the empty string -- it would split between every
// character.
string [string] nwiNicknameMap() {
	string [string] out;
	string stored = nwiPref("nwiNicknames", "");
	if (stored == "") return out;
	foreach i, pair in stored.split_string("\\|") {
		string [int] bits = pair.split_string("=");
		if (count(bits) < 2) continue;
		if (bits[0] == "") continue;
		out[bits[0].to_lower_case()] = bits[1];
	}
	return out;
}

string nwiNickname(string player) {
	string [string] all = nwiNicknameMap();
	string key = player.to_lower_case();
	return all contains key ? all[key] : "";
}

// What to call somebody in anything said out loud. The KoL name is what the
// script talks TO -- chat_private() needs the real one -- and this is what it
// says about them.
string nwiShown(string player) {
	string nick = nwiNickname(player);
	return nick == "" ? player : nick;
}

string [int] nwiShownAll(string [int] names) {
	string [int] out;
	foreach i, name in names out[count(out)] = nwiShown(name);
	return out;
}

// The same, for a list that is already one comma-joined string -- which is how
// nwiTally() hands back everybody who went for a contested prize, and how the
// losers reach both the page and the results report.
//
// SPLIT ON ", " IS SAFE HERE in a way it is not for an item list: a KoL name
// cannot contain a comma, and ", " has no regex character in it that
// split_string would read as one.
string nwiShownJoined(string joined) {
	string out = "";
	foreach i, name in joined.split_string(", ") {
		if (name == "") continue;
		if (out != "") out = out + ", ";
		out = out + nwiShown(name);
	}
	return out;
}

// THE LONGEST NICKNAME ANYBODY GETS. A nickname is said in chat lines that are
// split to fit, and the point of one is that it is short -- short enough for
// forty of them to fit in two messages. It did not need a limit while only the
// host could set one; it does now that a player can set their own, and the
// answer to a three-hundred-character nickname is to take the front of it
// rather than to argue.
int NWI_NICK_MAX = 20;

// --- Keeping only what is asked for --------------------------------------------

// SPACE OFF BOTH ENDS, in the lowest file in this import graph, because four
// places had their own copy of this four-line loop: the matcher's normaliser
// and its list reader, the game-index reader, the typed-name reader and the
// nickname cleaner. ASH resolves a call against what it has already read, so
// the shared one has to live where everything can see it -- nwi_prefs.ash
// imports nothing and every other file reaches it.
//
// THREE LEADING-ONLY LOOPS ARE LEFT ALONE on purpose (nwi_chat.ash's splitter
// and the two command readers in nwi_bot.ash): they cut the space in front of
// a word they are about to measure or slice, and taking the trailing space as
// well would be a change in what they do, not a tidy-up.
string nwiTrim(string text) {
	string out = text;
	while (out.starts_with(" ")) out = out.substring(1);
	while (out.ends_with(" ")) out = out.substring(0, out.length() - 1);
	return out;
}


// AN ALLOW LIST, not a list of things to strip. The difference is which way
// the mistakes go: a blocklist is wrong every time somebody finds a character
// nobody thought of, and it is silent about it. This was a blocklist of "|"
// and "=" -- the store's own separators -- and it was right about those and
// said nothing about anything else.
//
// WALKED, NOT A REGEX. A character class has to escape "]", "^", "-" and "\"
// in the right places and the failure is a class that quietly means something
// else; this repository has been bitten by ASH's regex arguments three times.
// A chat line is 256 characters, so the loop is free.
//
// `instead` IS A SPACE AND NOT NOTHING, everywhere this is used. Deleting
// joins words that were apart -- "Big|Bird" becomes "BigBird" rather than
// "Big Bird" -- and for a pick it would change what the matcher sees. See
// nwiSaidClean().
string nwiOnly(string text, string allowed, string instead) {
	if (text == "" || allowed == "") return "";
	string out = "";
	for i from 0 upto text.length() - 1 {
		string c = text.substring(i, i + 1);
		out = out + (allowed.contains_text(c) ? c : instead);
	}
	return out;
}

// WHAT A NICKNAME MAY BE MADE OF. Letters, digits and a space, plus the
// punctuation that turns up in names people actually use -- O'Brien, Jean-Luc,
// a KoL name with an underscore.
//
// Both apostrophes, because KoL's chat sends the curly one.
//
// WHAT IS LEFT OUT MATTERS MORE than what is in. "|" and "=" are the store's
// separators. "<" and ">" are what a reply's own <nickname> token is written
// with. "/" opens a chat command. "&" and "#" start an HTML entity. None of
// them has any business in something somebody wants to be called, and a
// nickname is said out loud in a channel, which a pick never is.
string NWI_NICK_OK =
	"abcdefghijklmnopqrstuvwxyz"
	+ "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	+ "0123456789"
	+ " '’-_.";

// WHAT A NICKNAME IS ALLOWED TO BE, apart from the store that holds it.
//
// Pulled out of nwiSetNickname() so that what a player typed can be checked
// without a preference to write it to -- which is the same split
// nwiShelfListOf/nwiShelfList and nwiPrizeCountOf/nwiPrizeCount keep, and for
// the same reason: a test needs a logged-in session to write a preference and
// needs nothing at all to check a rule.
//
// "|" AND "=" ARE THE STORE'S OWN SEPARATORS and are dropped rather than
// escaped. A tab, a newline and a return go the same way for a sharper reason:
// a KoLmafia preference is ONE LINE of a file, so a newline in a value does not
// make a strange nickname, it makes a settings file that no longer parses. A
// chat message cannot carry one today, which is a fact about KoL's chat and not
// a property of this function.
string nwiCleanNick(string nick) {
	// EVERYTHING ELSE BECOMES A SPACE and the spaces are collapsed after, so a
	// newline, a tab and the store's own separators all go the same way as
	// anything else nobody thought of. The newline is still the sharp one: a
	// KoLmafia preference is ONE LINE of a file, so one in a value does not
	// make a strange nickname, it makes a settings file that no longer parses.
	string clean = nwiOnly(nick, NWI_NICK_OK, " ");
	while (clean.contains_text("  ")) clean = clean.replace_string("  ", " ");
	clean = nwiTrim(clean);
	// CUT, NOT REFUSED. A player who gets a shorter nickname than they asked
	// for can see that in the answer, which quotes what they actually got; a
	// player who is refused is left wondering what the rule was.
	if (clean.length() > NWI_NICK_MAX) {
		clean = clean.substring(0, NWI_NICK_MAX);
		while (clean.ends_with(" ")) clean = clean.substring(0, clean.length() - 1);
	}
	return clean;
}

// An empty nickname forgets one, which is how a host undoes a typo rather than
// being stuck with it.
//
// LAST ONE WINS, AND NOTHING OUTRANKS ANYTHING. The host sets a nickname from
// the console and a player sets their own with the chat command, and both
// arrive here: the map is rebuilt with the new value and whatever was there
// before is gone. Neither side is privileged, deliberately -- a host who does
// not like what somebody called themselves types over it, and a player who
// does not like what the host called them types over that.
void nwiSetNickname(string player, string nick) {
	if (player == "") return;
	string clean = nwiCleanNick(nick);

	string [string] all = nwiNicknameMap();
	string key = player.to_lower_case();
	// Rebuilt whole rather than appended to: an entry has to be able to change
	// and to go away, and a list that only grows does neither.
	string out = "";
	foreach at, was in all {
		if (at == key) continue;
		if (out != "") out = out + "|";
		out = out + at + "=" + was;
	}
	if (clean != "") {
		if (out != "") out = out + "|";
		out = out + key + "=" + clean;
	}
	set_property("nwiNicknames", out);
}

// --- How the matching behaves ----------------------------------------------

// The most letters a pick may be wrong by and still be taken, before the
// scaling by length in nwi_match.ash narrows it further. The lever a host
// reaches for when matching feels too loose or too tight, and the only one
// they should need.
//
// ZERO TURNS TYPO MATCHING OFF, which is a real setting and not a degenerate
// one: a host who would rather say "I couldn't find that" than risk handing
// out the wrong prize sets this to 0 and keeps the four exact rungs above it.
int nwiTypoMax() {
	return nwiPrefInt("nwiTypoMax", 4);
}

// How many shelf items a rejection names: "The closest I have are X or Y."
// The whole value of matching against a shelf rather than the item database is
// that a list this short can be named at all, so the number is small on
// purpose -- and small enough that naming them is an answer rather than a
// second puzzle.
int nwiNearCount() {
	return nwiPrefInt("nwiNearCount", 2);
}

// How long a player may go without picking before they count as idle --
// measured from when the picks opened, or from when they joined if they were
// backfilled into somebody else's spot.
//
// WITHOUT THIS, EVERYBODY IS A STRAGGLER THE MOMENT PICKS OPEN, which makes
// the nudge and the kick useless in the first minutes of the phase: the list
// they would name is the whole roster. The host does this by eye, after a
// while; this is the "a while".
//
// 0 means at once, which is the old behaviour and is what a host who prefers
// to judge it themselves sets it to.
int nwiNudgeAfterMinutes() {
	return nwiPrefInt("nwiNudgeAfterMinutes", 10);
}

// --- How hard it is allowed to push ----------------------------------------

// Print the line instead of sending it. ON by default: the first thing anyone
// does with a new install is start a game to see what happens, and the cost of
// finding out in public is other people's evening.
boolean nwiDryRun() {
	return nwiPref("nwiDryRun", "true").to_boolean();
}

// Seconds between anything this script says, PM or channel. KoLmafia does not
// pace outgoing chat at all -- KoL's own spam protection is the only limit --
// and a game confirms fifty signups in the few minutes after it opens.
//
// BOUNDED, BECAUSE SOMEBODY ELSE PAYS IT NOW. nwiPace() waits out this gap
// with waitq(), and on the chatbot's side that runs inline on KoLmafia's chat
// poller thread -- in stock KoLmafia, inside whatever chatbot script the host
// has installed. A `set nwiSendGapSeconds = 120` therefore parked that thread
// for two minutes per reply, with the host's other chat handlers not running
// and incoming chat waiting behind it. Ten seconds is past any pacing anybody
// would choose on purpose and short of doing that kind of harm.
int NWI_GAP_MAX = 10;

int nwiSendGapSeconds() {
	int set = nwiPrefInt("nwiSendGapSeconds", 2);
	if (set < 0) return 0;
	return set > NWI_GAP_MAX ? NWI_GAP_MAX : set;
}

// A ceiling on how much it may say in one KoL day. ZERO, which is no ceiling.
//
// It was 600, and the reasoning was sound and the behaviour was not: a game is
// about 150 lines including every confirmation, so a host running a couple of
// games and testing between them could reach it -- and what reaching it does
// is REFUSE, quietly, in the middle of a game. A nudge that says nothing, a
// roster that stops half way, a winner who is never announced. Everything this
// repository has spent a day removing.
//
// The author, 2026-11-28: "this hard limit of 600 messages needs to go. it's
// problematic. a 2 seconds between chat messages is okay to keep."
//
// The pacing in nwiSendGapSeconds() is the guard that was doing the real work
// anyway: a runaway is a burst, and two seconds a line is not a burst whatever
// the total. The counter is still kept and still shown on the page, because
// knowing how much has been said is worth having without a number that stops
// the game.
//
// A host who wants a ceiling sets one: any value above zero is enforced, per
// KoL day, since KoLmafia zeroes an underscore-prefixed preference at rollover
// and nowhere else.
int nwiDailySendCap() {
	return nwiPrefInt("nwiDailySendCap", 0);
}

// HOW FAR APART THE SCRIPTED FINISH SAYS ITS LINES, in seconds.
//
// Its own number rather than nwiSendGapSeconds(), which is the floor under
// everything and is two. The reason to pace the finish is not that KoL might
// mind -- it is that a room is reading it, one prize at a time, and thirty
// seconds is the host's own pace through that.
//
// NOT CAPPED BY NWI_GAP_MAX, because nothing waits on it. That ceiling exists
// because nwiPace() parks a thread for its gap; this one is a moment the page
// compares the clock against, so a large value costs a long finish and
// nothing else. Floored at one second: a gap of nought would have the page
// taking a step on every three-second poll, which is not a pace at all.
int nwiCompleteGapSeconds() {
	int set = nwiPrefInt("nwiCompleteGapSeconds", 30);
	return set < 1 ? 1 : set;
}

// HOW LONG A ROLL HANGS IN THE AIR, in seconds, in Everybody Wins It.
//
// Not pacing. Every other gap in this file is about not flooding a channel;
// this one is the point of the thing -- four names are read out, nothing
// happens for a minute while the room says what it thinks, and then the die
// comes down. COwliCK, 2026-12-13: "the 1-min is for the roll to build
// anticipation".
//
// A setting because a minute is right for a room of fifty and far too long
// for a table of four, and because a dry run wants it at five.
//
// Floored at one for nwiCompleteGapSeconds()'s reason: at nought the page
// would reveal on its next three-second poll, which is not a pause. Not
// capped, for the same reason that one is not -- nothing waits on it, it is
// a moment the page compares the clock against.
int nwiRollPauseSeconds() {
	int set = nwiPrefInt("nwiRollPauseSeconds", 60);
	return set < 1 ? 1 : set;
}

// --- What it says ----------------------------------------------------------
//
// <freq> is replaced with nwiTalkieFrequency(), <channel> with
// nwiChannelSaid() (WHERE THE GAME IS -- "/talkie 42", or "/games"), <when>
// with the warning ("Ten minute"), <names> with a comma-joined list, <shelf>
// with the shelf's name. A line with no placeholder in it is used as it
// stands.
//
// THESE ARE NOBODY WANTS IT'S WORDS. The lines below whose wording is about
// which game it is have a twin under "Everybody Wins It" further down. The
// move that says each one is what chooses between the two, off the game's own
// `mode` row -- see nwiEwi() in nwi_game.ash.

string nwiSayOpen() {
	return nwiPref("nwiSayOpen",
		"Signups for Nobody Wants It are now OPEN. PM to join.");
}

// THE SIGNPOST NAMES WHERE THE GAME IS, through <channel>, and does not say
// "/talkie" itself. This default read "... now OPEN in /talkie <freq>." and
// that was a sentence about the wrong room the moment a host moved their game:
// Ryu Gin ran one in /games on 2026-12-09 and /talkie was told, in /talkie,
// that the game was in /talkie 42. The frequency was right and the channel was
// a guess the wording had no business making -- nwiChannelSaid() knows, and for
// a host playing in /talkie it renders the same words this used to.
//
// <freq> is still filled, because a host who has already reworded this line is
// not having it rewritten under them.
string nwiSayOpenElsewhere() {
	return nwiPref("nwiSayOpenElsewhere",
		"Signups for Nobody Wants It are now OPEN in <channel>.");
}

string nwiSayWarning() {
	return nwiPref("nwiSayWarning",
		"<when> warning. Signups for Nobody Wants It are now OPEN. PM to join.");
}

// The same signpost, for the same reason. See nwiSayOpenElsewhere().
string nwiSayWarningElsewhere() {
	return nwiPref("nwiSayWarningElsewhere",
		"<when> warning. Signups for Nobody Wants It are now OPEN in <channel>.");
}

string nwiSayFinal() {
	return nwiPref("nwiSayFinal",
		"Final warning. Signups for Nobody Wants It are now OPEN. PM to join. Finalizing prizes.");
}

string nwiSayClosed() {
	return nwiPref("nwiSayClosed", "Signups are now CLOSED.");
}

// The same news for a channel that is not where the game is. It names the game,
// because "Signups are now CLOSED." in /games is a sentence about nothing --
// the reader there was never told which signups, only that some were open in
// /talkie <freq>.
string nwiSayClosedElsewhere() {
	return nwiPref("nwiSayClosedElsewhere",
		"Signups for Nobody Wants It are now CLOSED.");
}

// THE PICKS CLOSING, said where the game is played rather than announced
// everywhere -- the same choice nwiSayPicks() makes for the picks opening.
// /clan and /games were told that signups opened and closed; they were never
// told the picks had started, so "picks are closed" there is a sentence about
// something they never saw.
//
// It does not say who won. The winners are read out by a move of their own,
// which the host presses when they are ready, and this line is what stops the
// quiet in between reading as the game having stalled.
string nwiSayPicksClosed() {
	return nwiPref("nwiSayPicksClosed",
		"Picks are now CLOSED. Working out who gets what.");
}

string nwiSayRoster() {
	return nwiPref("nwiSayRoster", "<names>");
}

string nwiSayPicks() {
	return nwiPref("nwiSayPicks",
		"If I called your name please make your way to my Display Case and find the shelf marked <shelf>. PM me the name of an item on that shelf, and if nobody else wants it you'll get to keep it!");
}

// AND THAT THE WHOLE LIST CAN BE MAILED TO THEM, said straight after the
// instruction above. <command> is whatever nwiShelfCommand() is set to.
//
// Its own line rather than a sentence on the end of that one, because it is
// only said when the command is switched on -- a line telling forty people to
// send something nothing answers is worse than no line at all. See
// nwiShelfCommandOn() and nwiPicksOpen().
string nwiSayShelfOffer() {
	return nwiPref("nwiSayShelfOffer",
		"PM me <command> for a kmail with the prize shelf contents.");
}

string nwiSayNudge() {
	return nwiPref("nwiSayNudge", "<names>, we need your selections.");
}

// TWO OF THEM, because one name and several read differently and the host
// writes both, in their own spelling: "<name> is kicked for innactivity. First
// PM gets the open spot." and "<name> and <name> are kicked for innactivity.
// First two PMs not signed up get the open spots!"
string nwiSayKick() {
	return nwiPref("nwiSayKick",
		"<names> is kicked for innactivity. First PM not signed up gets the open spot.");
}

string nwiSayKickMany() {
	return nwiPref("nwiSayKickMany",
		"<names> are kicked for innactivity. First <n> PMs not signed up get the open spots.");
}

// SOMEBODY TAKING A SPOT A KICK LEFT OPEN, said in the channel the game is in.
//
// The kick above already tells the room that a spot is going; this is the other
// half, and without it the room never learned who took it. Modelled on the
// host's own line, which says both halves in one breath when he does it by
// hand -- "<name> is kicked for innactivity. <name> is in." -- and on the
// standalone form he uses the rest of the time, which is just "<name> is in".
//
// AND THAT THEY SHOULD PICK AT ONCE, which the host's line leaves implied
// because he is standing there to chase it. A late joiner arrives after the
// picks announcement has scrolled away, so the ask is made explicit, in his
// vocabulary for it: "PM your pick" and "Still need your picks!".
//
// ONE AT A TIME, so there is no plural form to keep in step: a spot is taken by
// one private message, and two people filling two spots is two of these.
string nwiSayJoinedLate() {
	return nwiPref("nwiSayJoinedLate",
		"<names> is in. PM your pick now please!");
}

string nwiSayWinners() {
	return nwiPref("nwiSayWinners", "WANTED POSTERS (winners): <names>");
}

// ONE WINNER'S PIECE OF THAT LINE, which used to be built in nwi_run.ash as
// `nwiShown(who) + " (" + prize + ")"` and is a setting now for one reason: a
// bonus has to be revealed in BOTH announcements (COwliCK, 2026-12-09, asked
// for both), and the bulk line is the one that had no template to put it in.
//
// <shown> is the name the host calls them, <item> the prize. Joined with ", "
// into <names> above.
string nwiSayWinnersEach() {
	return nwiPref("nwiSayWinnersEach", "<shown> (<item>)");
}

// THE SAME PIECE WHEN THE PRIZE CARRIES A BONUS. <bonus> is the extra items,
// named -- a bonus is meant to be heard about, which is the whole difference
// between it and a mystery.
string nwiSayWinnersEachBonus() {
	return nwiPref("nwiSayWinnersEachBonus", "<shown> (<item> + <bonus>)");
}

// --- What the prize shelf says a prize is ---------------------------------------
//
// THE TWO KINDS OF PRIZE THAT ARE NOT WHAT THEY LOOK LIKE, as the !shelf kmail
// puts them. COwliCK's words, 2026-12-09, deliberate capitals and all -- and
// settings like every other line in this script, so a host who wants to shout
// it differently can.
//
// <item> is the prize's name as the rest of the list has it, count and all.

// A prize whose token is a stand-in for something nobody is told about.
// NOTHING ELSE MAY APPEAR HERE: the whole point of a mystery is that the
// !shelf kmail, the roster and both announcements all name the token and only
// the token. The reveal is in the kmail the winner opens.
string nwiSayShelfMystery() {
	return nwiPref("nwiSayShelfMystery", "<item> -- MyStErY GiFt");
}

// A prize that comes with more. <bonus> is the extra items, named, because
// players are meant to know what they are picking for.
string nwiSayShelfBonus() {
	return nwiPref("nwiSayShelfBonus", "<item> -- BoNuS PrIzE: <bonus>");
}

// --- And what the room is told, when the picks open -----------------------------
//
// THE SAME TWO FACTS, SAID OUT LOUD. The !shelf kmail only reaches whoever
// asks for it, and a mystery or a bonus is a reason to pick a prize -- so it
// has to be in the channel, where everybody about to choose is looking.
// COwliCK, 2026-12-09: "can we have the announce describe the bonus boxes and
// mystery boxes just after the !shelf announce is made?"
//
// ONE LINE FOR ALL THE MYSTERIES AND ONE LINE EACH FOR THE BONUSES, which is
// not an inconsistency: a mystery has nothing to say about itself beyond being
// one, so forty of them would be forty copies of the same sentence, while a
// bonus names different items every time.
//
// <count> is how many there are, <items> their names joined with "&", and
// <item>/<bonus> on the bonus line are the prize and what comes with it.

// Two settings and not one, because "1 MyStErY PrIzEs" and "<item> are mystery
// prizes" are the shape of wrongness nobody notices until it is in a channel.
// The split is the same one nwiSayConfirmed/nwiSayConfirmedNick makes: a
// separate line for a separate case, rather than a token the host has to get
// the grammar of right.
string nwiSayMysteries() {
	return nwiPref("nwiSayMysteries",
		"Tonight we have <count> MyStErY PrIzEs! <items> are mystery prizes."
		+ " If you win you'll be sent a surprise!");
}

string nwiSayMysteryOne() {
	return nwiPref("nwiSayMysteryOne",
		"Tonight we have a MyStErY PrIzE! <items> is a mystery prize."
		+ " If you win you'll be sent a surprise!");
}

// NAMED, unlike a mystery, for the reason nwiSayShelfBonus() names it: this is
// the one of the two that is meant to be picked for.
string nwiSayBonusPrize() {
	return nwiPref("nwiSayBonusPrize",
		"<item> is a BoNuS PrIzE. If you win you'll also receive: <bonus>");
}

// --- The scripted finish --------------------------------------------------------
//
// THE LINES THE RUN SAYS, one every nwiCompleteGapSeconds(): every prize
// nobody got, then every winner, then the thank-you. Preferences like every
// other line here -- the finish is still read in the host's voice, it is only
// the pressing the script takes over.

// A prize nobody gets, and everybody who went for it. <item> is the prize,
// <names> the nicknames as the host says them.
//
// THE COLLISIONS ARE SAID OUT LOUD AT ALL, which nothing did before: they were
// shown to the host as the raw material for the story and never announced by
// the script. The story is still the host's; this is what goes out when they
// have chosen to let the script read the rest.
string nwiSayLoser() {
	return nwiPref("nwiSayLoser", "<item>: <names>");
}

// One winner and what they won. <item> and <name>, both singular, because the
// prize goes out behind this line -- a line naming two people could not have
// one kmail behind it.
//
// SEPARATE FROM nwiSayWinners(), which is the whole tally in one line and is
// the host's own way of reading them out. This is the run's way: one a
// message, each one followed by that player's prize.
string nwiSayWinner() {
	return nwiPref("nwiSayWinner", "<item> <name>");
}

// THE SAME LINE WHEN THE PRIZE CARRIES A BONUS, with the extras named in it.
// A mystery has no form of this on purpose: it announces as its token through
// nwiSayWinner() like anything else, and that is what keeps it a mystery.
string nwiSayWinnerBonus() {
	return nwiPref("nwiSayWinnerBonus", "<item> (with <bonus>) <name>");
}

// The last thing said, and the only line in the game that is addressed to
// everybody rather than about somebody.
string nwiSayThanks() {
	return nwiPref("nwiSayThanks", "Thank you all for playing!");
}

// --- Everybody Wins It ------------------------------------------------------
//
// THE OTHER GAME'S WORDS, all together, because a host switching to it is
// rewording a game and not a line.
//
// WHY THESE ARE SEPARATE SETTINGS and not the same ones with <game> dropped
// into them: the defaults above name Nobody Wants It and describe its rule --
// "PM me the name of an item on that shelf, and if nobody else wants it you'll
// get to keep it" is not a sentence an Everybody Wins It player should ever
// read -- and hosts have already reworded their own copies. A token would
// rewrite what they wrote; a second set leaves it alone.
//
// Only the lines whose words are about WHICH GAME IT IS have a twin here.
// Everything else it says -- the confirmations, the nudges, the shelf offer,
// the nickname answers, "Signups are now CLOSED." -- is true in both games and
// is not duplicated.

string nwiSayEwiOpen() {
	return nwiPref("nwiSayEwiOpen",
		"Signups for Everybody Wins It are now OPEN. PM to join.");
}

// The signpost, naming where the game is through <channel>. See
// nwiSayOpenElsewhere(), whose reasoning this inherits whole.
string nwiSayEwiOpenElsewhere() {
	return nwiPref("nwiSayEwiOpenElsewhere",
		"Signups for Everybody Wins It are now OPEN in <channel>.");
}

string nwiSayEwiWarning() {
	return nwiPref("nwiSayEwiWarning",
		"<when> warning. Signups for Everybody Wins It are now OPEN. PM to join.");
}

string nwiSayEwiWarningElsewhere() {
	return nwiPref("nwiSayEwiWarningElsewhere",
		"<when> warning. Signups for Everybody Wins It are now OPEN in <channel>.");
}

// nwiSayEwiFinalWarning AND NOT nwiSayEwiFinal, which would read as the final
// ROUND -- a thing this game has and that has its own line below. The signup
// ladder's last rung is what this is.
string nwiSayEwiFinalWarning() {
	return nwiPref("nwiSayEwiFinalWarning",
		"Final warning. Signups for Everybody Wins It are now OPEN. PM to join. Finalizing prizes.");
}

string nwiSayEwiClosedElsewhere() {
	return nwiPref("nwiSayEwiClosedElsewhere",
		"Signups for Everybody Wins It are now CLOSED.");
}

// THE INSTRUCTION, which is the one line of the two games that cannot be
// shared: this one asks for several items in an order and says what the order
// is for. <shelf> is the shelf's name.
string nwiSayEwiPicks() {
	return nwiPref("nwiSayEwiPicks",
		"If I called your name please make your way to my Display Case and find the shelf marked <shelf>. PM me a list of the prizes you want, best first, separated by commas -- everybody wins something, and the higher a prize is on your list the earlier you have a shot at it!");
}

// WHAT THE SCRIPT READ, said back in the order it will use. The pick path says
// one item back for the reason this says several -- a fuzzy matcher is only
// safe if the player can see what it made of them -- and here the ORDER is
// half of what they sent, so it is half of what has to be read back.
// <items> is the list, comma-joined, as the matcher resolved it.
string nwiSayEwiTakenList() {
	return nwiPref("nwiSayEwiTakenList", "Got it, in this order: <items>");
}

// SAID AFTER A REFUSAL, TO SOMEBODY WHO ALREADY HAD A LIST, and the whole of
// why it exists is that every refusal above opens "so I haven't taken any of
// it" -- true of the list just refused, and read by the player as true of the
// one they sent an hour ago. The damaging shape is a player changing their
// mind: they send a new ranking, one entry is past the typo budget, they read
// "I haven't taken any of it", and the rounds then resolve against the
// ranking they believe they replaced. So the refusal has to say what is
// actually standing, by name.
string nwiSayEwiListStands() {
	return nwiPref("nwiSayEwiListStands",
		"Your list is still the one you sent before: <items>.");
}

// THE ROUND, announced. <round> is the number.
//
// SAID ONLY WHEN THE ROUND HAS A SOLE WINNER IN IT. COwliCK, 2026-12-13: "if
// nobody won a round via being the sole picker, then don't announce winners,
// move to rolls." The sentence is about winners, so a round with none of them
// has nothing to put this in front of.
string nwiSayEwiRound() {
	return nwiPref("nwiSayEwiRound", "Beginning winners for round <round>");
}

// ONE PLAYER, NOBODY ELSE WANTED IT AT THIS RANK. <name> is the nickname where
// they have one, <item> the prize.
string nwiSayEwiWinner() {
	return nwiPref("nwiSayEwiWinner", "We have a winner! <name> wins <item>!");
}

// THE SAME LINE WHEN THE PRIZE CARRIES A BONUS, with the extras named in it --
// nwiWinnerPiece()'s rule, which exists because a bonus revealed in only one
// of the ways a winner is read out is a bonus half the games never mention.
// A mystery has no form of its own here either, for the same reason it has
// none there: announcing as its token is what keeps it a mystery.
string nwiSayEwiWinnerBonus() {
	return nwiPref("nwiSayEwiWinnerBonus",
		"We have a winner! <name> wins <item> (with <bonus>)!");
}

// SEVERAL PLAYERS ON ONE PRIZE, which in this game is a roll and not a loss.
//
// <names> IS NUMBERED -- "Spile (1), Tenon (2) & Dowel (3)" -- because the
// next line says which number came up, and a room that cannot see whose number
// was whose is a room that has to be told the answer twice. nwiJoinNumbered()
// builds it. <item> is the prize, <n> how many are on it.
string nwiSayEwiTie() {
	return nwiPref("nwiSayEwiTie", "<names> all want <item>.");
}

// AND THE DIE COMING DOWN, nwiRollPauseSeconds() later. <n> is how many were
// in it, <roll> what came up, <name> whose number that was, <item> the prize.
string nwiSayEwiRoll() {
	return nwiPref("nwiSayEwiRoll",
		"Rolling 1d<n> gives <roll>. <name> wins <item>.");
}

// The same, for a prize with a bonus on it. See nwiSayEwiWinnerBonus().
string nwiSayEwiRollBonus() {
	return nwiPref("nwiSayEwiRollBonus",
		"Rolling 1d<n> gives <roll>. <name> wins <item> (with <bonus>).");
}

// WHEN ONE ENTRY OF A LIST CANNOT BE READ, which refuses the whole list --
// COwliCK, 2026-12-13, choosing that over keeping the entries that did read.
// Nothing is recorded, so the sentence has to say so and has to say which
// words it was: "I couldn't find that on the shelf" is the pick path's line
// and its "that" is unanswerable when five things were sent in one message.
//
// THREE OF THEM, the same split the pick path makes for the same reason --
// "The closest I have are X" with one suggestion in it is the kind of thing
// nobody notices until a player is reading it. <words> is the entry as they
// typed it, <items> the prizes it could have been, joined `A`, `A or B`,
// `A, B or C`.
//
// NONE OF THEM ASKS A QUESTION, which is the rule the whole pick path was
// reworded for on 2026-12-11: players answer a question with "Yes", and a
// matcher that reads item names can only refuse that.
string nwiSayEwiListRefused() {
	return nwiPref("nwiSayEwiListRefused",
		"I couldn't read \"<words>\" in your list, so I haven't taken any of"
		+ " it. The closest I have are <items>. Send the whole list again with"
		+ " that one fixed.");
}

string nwiSayEwiListRefusedOne() {
	return nwiPref("nwiSayEwiListRefusedOne",
		"I couldn't read \"<words>\" in your list, so I haven't taken any of"
		+ " it. The closest I have is <items>. Send the whole list again with"
		+ " that one fixed.");
}

string nwiSayEwiListRefusedNone() {
	return nwiPref("nwiSayEwiListRefusedNone",
		"I couldn't read \"<words>\" in your list, so I haven't taken any of"
		+ " it. Nothing on the shelf is close to that -- send <command> and"
		+ " I'll mail you all <n>, then send your list again.");
}

// WHEN MORE THAN ONE ENTRY FAILED. No <items>: with several unreadable
// entries, near misses would be about one of them and silent about the rest,
// which reads as the script having noticed only one. The words it names are
// every entry that failed, quoted, so a player fixes them all in one go
// instead of learning about them a round trip at a time.
string nwiSayEwiListRefusedMany() {
	return nwiPref("nwiSayEwiListRefusedMany",
		"I couldn't read <words> in your list, so I haven't taken any of it."
		+ " Send the whole list again with those fixed.");
}

// With the shelf command switched off -- see nwiSayPickNoneCloseOff().
string nwiSayEwiListRefusedNoneOff() {
	return nwiPref("nwiSayEwiListRefusedNoneOff",
		"I couldn't read \"<words>\" in your list, so I haven't taken any of"
		+ " it. Nothing on the shelf is close to that -- there are <n> prizes"
		+ " on it, so check that one and send the whole list again.");
}

// AN EXACT MULTI-HIT IS NOT A NEAR MISS, and until this it was told it was
// one. The pick path has nwiSayPickSeveral() for exactly this -- "There are
// <n> of those on the shelf" -- and the list path sent the same case through
// the near-miss sentence, so a player who typed "burrito" against three
// burritos read "The closest I have are ...". They are not close; they all
// contain what was typed, and the remedy is a longer name rather than a
// better guess. A host rewording one situation was rewording two.
string nwiSayEwiListSeveral() {
	return nwiPref("nwiSayEwiListSeveral",
		"I couldn't read \"<words>\" in your list, so I haven't taken any of"
		+ " it. There are <n> of those on the shelf: <items>. Send the whole"
		+ " list again with that one written out in full.");
}

// THE LAST ROUND, where what is left is rolled for by whoever is left. Nobody
// is choosing any more -- every list has been used up -- so this line is the
// warning that the game has changed shape.
string nwiSayEwiFinalRound() {
	return nwiPref("nwiSayEwiFinalRound",
		"Everybody still empty-handed is in the hat for what's left!");
}

// --- What it says in a PM --------------------------------------------------

// NAMED, because by the time this line is the right one the script knows what
// to call them -- either they set a nickname or !nick is off and their KoL name
// is all there is. COwliCK, 2026-12-09: "when confirming a new player who has a
// saved nickname, please say: Confirmed, <nickname> instead of just
// Confirmed". A one-word answer to a stranger reads like a receipt; the same
// word with their name on it reads like somebody saw them.
//
// <shown> is nwiShown(): the nickname where there is one, the KoL name where
// there is not -- the same token every other line uses for the same thing, so
// a host who rewords this one does not have to know which of the two they are
// going to get.
string nwiSayConfirmed() {
	return nwiPref("nwiSayConfirmed", "Confirmed, <shown>");
}

// AND THE SAME THING WITH AN OFFER ON IT, for somebody who has no nickname yet.
//
// "Confirmed" is the whole of the plain line, which is right for a player who
// already has one and nothing to decide. For everybody else the signup is the
// one moment they are certain to read something from the host, so it is where
// the offer belongs -- and it names them, because the line is a sentence now
// rather than a word.
//
// <name> is the name they PM'd from; <command> is whatever nwiNickCommand() is
// set to. Used only while that command is on -- see nwiConfirmLine() in
// nwi_bot.ash, which is where the choice between the two lines is made.
string nwiSayConfirmedNick() {
	return nwiPref("nwiSayConfirmedNick",
		"Confirmed, <name>. If you'd like me to call you by a nickname reply"
		+ " <command> YourNickName");
}

// AND THE SAME THING TO SOMEBODY WHO JOINED LATE, who needs more than
// "Confirmed".
//
// They were not in the game when picks opened, so the message that explains
// where the shelf is went out before they were on the roster -- answering them
// with one word leaves them confirmed and with nothing to do. So this carries
// what nwiSayPicks() carries, in the same words, and asks for the pick at once:
// everybody else has been choosing for a while and the tally is waiting on this
// one player.
//
// <shelf> is the shelf's name, filled the way nwiSayPicks() fills it.
string nwiSayConfirmedLate() {
	return nwiPref("nwiSayConfirmedLate",
		"You're in -- you've got a spot somebody left open, so please be quick! Make your way to my Display Case, find the shelf marked <shelf>, and PM me the name of an item on that shelf right away.");
}

// --- A player the host put in by hand ---------------------------------------------
//
// They sent nothing, so there is nothing to answer -- and they have to be told
// anyway, because somebody who did not PM in has no way of knowing a game has
// them in it. That is the one thing this differs from a REMOVAL on: taking a
// name off says nothing, since the player never knew they were on. Putting one
// on is the opposite.
//
// TWO LINES, because the two moments need different things. Before the picks
// open there is nothing for them to do yet and what helps is knowing where the
// game is; once the picks are open what helps is the shelf and a pick at once,
// since everybody else has been choosing for a while and the tally is waiting.
//
// <channel> is nwiChannelSaid(), the play-in channel and its frequency.
string nwiSayAdded() {
	return nwiPref("nwiSayAdded", "You're a confirmed NWI player in <channel>.");
}

// The same with the nickname offer on it, on the same rule the signup
// confirmation uses: no nickname yet, and the command is on. See
// nwiSayConfirmedNick().
string nwiSayAddedNick() {
	return nwiPref("nwiSayAddedNick",
		"You're a confirmed NWI player in <channel>. If you'd like me to call"
		+ " you by a nickname reply <command> YourNickName");
}

// PUT IN WITH THE PICKS ALREADY OPEN, in the host's own words for it.
//
// NOT nwiSayConfirmedLate(), which says "you've got a spot somebody left open"
// -- true of a late joiner taking a kicked player's place, and not true of
// somebody the host typed in. No nickname offer either: what this player needs
// is the shelf and a pick.
string nwiSayAddedLate() {
	return nwiPref("nwiSayAddedLate",
		"You're in - make your way to my Display Case, find the shelf marked"
		+ " <shelf>, and PM me the name of an item right away");
}

// THE SAME TWO, FOR THE OTHER GAME, and they matter more than the wording
// usually does. A late joiner told to "PM me the name of an item" sends one
// item -- which nwiReadList() reads as a perfectly good ranked list of one,
// so nothing refuses it and nothing warns the host. The player then has no
// rank two: their one choice goes in round one, and if somebody else takes it
// or they lose the roll they sit out every remaining round and get nothing
// unless a final round happens. A player the host typed in by hand is in
// exactly the same position.
string nwiSayEwiConfirmedLate() {
	return nwiPref("nwiSayEwiConfirmedLate",
		"You're in -- you've got a spot somebody left open, so please be"
		+ " quick! Make your way to my Display Case, find the shelf marked"
		+ " <shelf>, and PM me your prizes in order of preference, separated"
		+ " by commas, right away.");
}
string nwiSayEwiAddedLate() {
	return nwiPref("nwiSayEwiAddedLate",
		"You're in - make your way to my Display Case, find the shelf marked"
		+ " <shelf>, and PM me your prizes in order of preference, separated"
		+ " by commas, right away");
}

// <item> is how the script read the pick. Said back every time, so a wrong
// match is caught by the player rather than by the tally.
string nwiSayPickTaken() {
	return nwiPref("nwiSayPickTaken", "Got it: <item>");
}

// <near> is the closest one or two shelf items, or -- when nothing is close --
// nwiSayPickNoneClose() below, so the sentence never ends on a dangling space.
string nwiSayPickUnmatched() {
	return nwiPref("nwiSayPickUnmatched",
		"I couldn't find that on the shelf. <near>");
}

// WHEN IT FOUND SEVERAL, which is not the same as finding none and must not
// read like it. "bean burrito" on a shelf holding three of them was told the
// script couldn't find it. <items> is the list, <n> how many.
//
// NOT A QUESTION, which this ended on ("... Which one?") until 2026-12-11.
// Every reply a player sends is read as a pick, and a question invites one
// that is not a pick: hosts watched players answer "Yes" and "No" to these
// lines and get a refusal back, because a confirmation is not an item name and
// there is nothing here that could take one. A sentence saying WHAT TO SEND
// cannot be answered wrongly. See nwiSayPickNear() below.
string nwiSayPickSeveral() {
	return nwiPref("nwiSayPickSeveral",
		"There are <n> of those on the shelf: <items>. Send the name of the"
		+ " one you want.");
}

// THE NEAREST FEW, named rather than asked about. <items> is the list.
//
// A SETTING AT LAST: this was the one line in the game whose wording lived in
// code, hard-coded in nwi_match.ash as "Did you mean X or Y?" -- so the host
// whose players were answering it could not reword it, which is the whole
// reason every other line here is a preference.
//
// AND NOT A QUESTION. "Did you mean X?" is a yes-or-no question asked by
// something that can only read item names, and players answered it the way
// anybody would. Naming the closest and saying what to send with it gives them
// the same information and nothing to say Yes to.
//
// ONE IS ITS OWN LINE, the same split nwiSayMysteryOne() and
// nwiSayConfirmedNick() make: with a single suggestion "send the name of the
// one you want" is a choice between one thing, and the shorter sentence is the
// one a player reads.
string nwiSayPickNear() {
	return nwiPref("nwiSayPickNear",
		"The closest I have are <items>. Send the name of the one you want.");
}

string nwiSayPickNearOne() {
	return nwiPref("nwiSayPickNearOne",
		"The closest I have is <items>. Send that name if it is the one you want.");
}

// WHEN NOTHING IS CLOSE, and the old answer was nothing at all. <command> is
// whatever nwiShelfCommand() is set to and <n> is how many prizes there are,
// so the one thing that always helps is a message away.
string nwiSayPickNoneClose() {
	return nwiPref("nwiSayPickNoneClose",
		"Nothing on it is close to that -- send <command> and I'll mail you the list of all <n>.");
}

// THE SAME, WITH THE SHELF COMMAND SWITCHED OFF. Both sentences above offer
// <command> unconditionally, and with the tick clear that command is not a
// command: nwiChat() lets the message fall through to be read as a pick or a
// list entry. So a player who sent something unmatched was told to send
// "!shelf", sent it, and had THAT refused as an item name -- told again to
// send !shelf. A closed loop, in the host's own words, and the only way out
// was for the player to guess. These say what is true when nobody can ask.
string nwiSayPickNoneCloseOff() {
	return nwiPref("nwiSayPickNoneCloseOff",
		"Nothing on it is close to that -- there are <n> prizes on the shelf,"
		+ " so have another look and send the name as it is written there.");
}

// --- Asking what the prizes are -----------------------------------------------

// What a player types to be sent the shelf. A command rather than a keyword,
// because every other PM in this game is read as a signup or a pick and a
// question must not be either.
string nwiShelfCommand() {
	return nwiPref("nwiShelfCommand", "!shelf");
}

// WHETHER IT IS A COMMAND AT ALL, as a tick on the console -- the same shape
// nwiNickCommandOn() has, and off means the same thing: not a command that
// refuses, but a message that falls through and is read as a signup or a pick
// like any other.
//
// On by default, because it is what players asked for and because a host who
// would rather not have their Display Case mailed out can see the tick. It
// also decides whether the picks announcement offers it at all -- see
// nwiSayShelfOffer().
boolean nwiShelfCommandOn() {
	return nwiPref("nwiShelfCommandOn", "true").to_boolean();
}

// --- The host's name in chat ----------------------------------------------------

// ROTATING THE HOST'S PROCLAMATION as they speak, so an evening's worth of
// lines is not all said wearing the same one. The mechanism is in
// relay/nwi_proclaim.ash; these two are the whole of its configuration.
//
// OFF UNTIL THE HOST TURNS IT ON, for the reason the dry run is on: the first
// thing anybody does with a new install is see what it does, and the cost of
// finding that out is their own name looking wrong in front of a room.
boolean nwiProclaimOn() {
	return nwiPref("nwiProclaimRotate", "false").to_boolean();
}

// WHETHER THE PLAIN NAME IS ONE OF THE TURNS. COwliCK asked for this as a
// setting, 2026-12-18, and it defaults to on for a reason that will date: with
// one proclamation owned, excluding None leaves a cycle of one and nothing
// ever changes. Once there are two, turning it off is what stops the name
// going plain every other line.
boolean nwiProclaimIncludesNone() {
	return nwiPref("nwiProclaimNone", "true").to_boolean();
}

// --- Calling yourself something ------------------------------------------------

// What a player types to name themselves: "!nick Birdy". Read before a signup
// and before a pick, for the reason the shelf command is -- every other
// private message in a game is one or the other, so a command that was not
// taken out first would enter somebody on the strength of it during signups
// and be tried as an item name during the picks.
string nwiNickCommand() {
	return nwiPref("nwiNickCommand", "!nick");
}

// WHETHER PLAYERS MAY NAME THEMSELVES AT ALL, as a tick on the console.
//
// On by default, because it was asked for and because a host who does not want
// it can see the tick. Off, the command is not a command: the message falls
// through and is read as a signup or a pick like any other, which is what it
// was before this existed.
boolean nwiNickCommandOn() {
	return nwiPref("nwiNickCommandOn", "true").to_boolean();
}

// <nickname> is what they will be called -- as it was STORED, not as it was
// typed, so somebody who asked for something too long or full of separators
// reads back what they actually got.
string nwiSayNickSet() {
	return nwiPref("nwiSayNickSet",
		"Thanks, <nickname>, I'll call you <nickname>. And if <nickname> is"
		+ " abusive or against ToS, I'm gonna abuse report ya, <nickname>");
}

// A BARE "!nick" IS NOT A MISTAKE TO IGNORE. It reads as "stop calling me
// that", and forgetting is what an empty nickname has always meant on the
// console side. It needs its own line because the one above says the nickname
// four times and there is no nickname left to say.
string nwiSayNickCleared() {
	return nwiPref("nwiSayNickCleared",
		"Righto -- I'll call you by your own name from now on.");
}

// SOMEBODY ELSE'S NAME IS NOT A NICKNAME. <nickname> is what they asked for.
//
// REFUSED RATHER THAN CUT, which is the opposite of what nwiCleanNick() does to
// one that is too long -- there, a shorter version is still the thing they
// asked for, and here there is no version of it that would be right. A
// nickname is said out loud in the channel all evening, and one player
// answering to another player's name is a prize read out to the wrong person.
//
// Their own name is theirs, and the host's box is not checked at all: see
// nwiNickTaken() in nwi_bot.ash.
string nwiSayNickTaken() {
	return nwiPref("nwiSayNickTaken",
		"Sorry, <nickname> is already somebody's name in this game -- pick"
		+ " another and I'll use that one.");
}

// <shelf> is the shelf's name, as everywhere else; <items> is the list, with a
// count only on the ones there is more than one of.
string nwiSayShelfList() {
	return nwiPref("nwiSayShelfList",
		"On the shelf marked <shelf>: <items>");
}

string nwiSayShelfNotUp() {
	return nwiPref("nwiSayShelfNotUp",
		"The prize shelf isn't up yet -- I'll put it out shortly.");
}

string nwiSayPickHeld() {
	return nwiPref("nwiSayPickHeld",
		"Noted -- the prize shelf isn't up yet, I'll check your pick against it when it is.");
}

// --- Filling a line in ------------------------------------------------------

// LITERAL, not a regex. create_matcher().replace_all() reads $ and \ in the
// replacement as references, and what goes in here is an item name somebody
// else chose -- so replace_string, which means what it says.
string nwiFill(string line, string what, string with) {
	return line.replace_string("<" + what + ">", with);
}
