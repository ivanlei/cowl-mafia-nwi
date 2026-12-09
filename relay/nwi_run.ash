// nwi_run.ash -- the moves a host makes, each one its own call.
//
// The console draws a button for each of these and the gCLI has a word for
// each. Neither of them holds any of the logic: there is one answer to "what
// does opening signups do", and it is here, so the page and the command cannot
// drift apart.
//
// NOTHING IN THIS FILE RUNS ON A CLOCK except the warning ladder, and the
// ladder only warns -- it never closes anything. Every move from one stage to
// the next is a host pressing something, because the host is the one who knows
// whether the Display Case is stocked, whether the stragglers have had long
// enough, and whether the story is written.
//
// Each move answers with what it did and what it said, so the console can show
// the host the exact line that went out rather than a tick.

import <nwi_bot.ash>
import <nwi_prizes.ash>

record nwi_move {
	boolean ok;
	string why;         // why not, when it did not happen
	string [int] said;  // the lines that went out, or would have in a dry run
	// The channel lines the console still has to say. A private message is
	// sent from here and lands in `said`; a channel line cannot be, and lands
	// here instead. See nwi_said.toPage in nwi_chat.ash for why.
	string [int] say;
	string note;        // anything else worth putting on the page
};

void nwiMoveSaid(nwi_move move, nwi_said said) {
	foreach i, line in said.text {
		if (said.toPage) move.say[count(move.say)] = line;
		else move.said[count(move.said)] = line;
	}
	if (said.why != "" && move.why == "") move.why = said.why;
}

// THE SAME THING, FOR A MOVE THAT MIGHT NOT LIVE TO ANSWER.
//
// nwiMoveSaid() hands a channel line back in the answer and the page says it.
// That is right for every move whose last act is to answer -- but nwiWinners()
// reads the winners out and THEN sends twenty-eight prizes, and a send can end
// the script where it stands: cli_execute("send ...") can leave KoLmafia's
// error state set, and BasicScope.execute() then exits, so nwi_api.ash never
// writes the response at all. The page gets an empty body, says "The script
// did not answer. Is it installed?", and the winners line -- which only ever
// existed in that response -- is gone. The room is told nothing, by a move
// that did send the prizes.
//
// Parked instead, so the line outlives the response. It is written to the
// record before the sends start, and nwiStateJson() reads the record after the
// move, so an answer that DOES arrive still carries it and nothing is delayed.
// An answer that never arrives leaves it parked for the next poll.
//
// NOT INTO move.say AS WELL. The page would then say it twice from one answer,
// once out of `did` and once out of `parked`. The parked copy is the one that
// survives, so it is the only one.
void nwiMoveParked(nwi_move move, nwi_said said) {
	if (said.toPage) {
		nwiParkSaid(said);
		return;
	}
	// A dry run, or a refusal with nothing said: there is nothing to park, and
	// the page's record of the move should still show it either way. Exactly
	// the split nwiMoveSaid() already makes.
	nwiMoveSaid(move, said);
}

// Names, comma-joined, the way a host reads a list out.
string nwiJoinNames(string [int] names) {
	string out = "";
	foreach i, name in names {
		if (out != "") out = out + ", ";
		out = out + name;
	}
	return out;
}

// The same, but with "and" before the last, which is how a sentence names
// people rather than how a list does. "Tenon and Dowel are kicked", not
// "Tenon, Dowel are kicked".
string nwiJoinAnd(string [int] names) {
	int n = count(names);
	if (n == 0) return "";
	if (n == 1) return names[0];
	string out = "";
	int i = 0;
	foreach j, name in names {
		if (i == 0) out = name;
		else if (i == n - 1) out = out + " and " + name;
		else out = out + ", " + name;
		i = i + 1;
	}
	return out;
}

// Small numbers in words, because that is how they are said out loud: "First
// two PMs", not "First 2 PMs". Past a handful the numeral is what a host would
// write anyway.
string nwiCountWord(int n) {
	switch (n) {
	case 1: return "one";
	case 2: return "two";
	case 3: return "three";
	case 4: return "four";
	case 5: return "five";
	case 6: return "six";
	}
	return n.to_string();
}

string nwiPlural(int n, string one, string many) {
	return n == 1 ? one : many;
}

// --- Opening ------------------------------------------------------------------

// `minutes` is how long signups will be open for, which is what the warning
// ladder counts down to. It does not close anything when it runs out: the
// final warning goes out and the host closes when they are ready, which is
// what every game in the logs does.
nwi_move nwiOpen(int minutes) {
	nwi_move out;
	if (nwiPhase() != "idle" && nwiPhase() != "done") {
		out.why = "a game is already running (" + nwiPhase() + ")";
		return out;
	}
	// A WINDOW OF NOUGHT IS NOT A WINDOW. Nothing bounded this: the page's own
	// field carried min='1' and nothing enforced it, and neither the API nor
	// the gCLI looked at the number at all. `nwi open 0` set closeAt to now,
	// so nwiWarningDue() answered at once, the page fired the final warning on
	// its first poll, and with nwiAutoClose on it closed straight after --
	// signups opened and closed inside one tick, in front of a channel that
	// had just been told there was a game. A negative number did the same.
	//
	// Corrected to the setting rather than refused, because the host has just
	// told a room a game is starting and the useful answer to a fumbled number
	// is the window they normally use. Both callers come through here, which is
	// why it is here and not in either of them.
	if (minutes < 1) minutes = nwiSignupMinutes();
	string id = nwiStart();
	int closeAt = (now_to_int() / 1000) + (minutes * 60);
	nwiWrite("closeAt", closeAt.to_string());
	// The window itself, not just when it ends. The ladder is worked out from
	// it, and a host who opens a ten minute game and then edits the setting to
	// thirty must not have the rungs move under a game already running. See
	// nwiWindowMinutes().
	nwiWrite("minutes", minutes.to_string());
	// AND THE INTERVAL, for the same reason and in the same breath. Pinning
	// only the window was half a fix: nwiLadderRungs() took `every` live from
	// the preference, so a host editing "Say it again every" from 5 to 1 with
	// twenty minutes left turned the rungs into 29..1, made the smallest due
	// rung 1, and announced "One minute warning" twenty minutes early --
	// after which nwiWarn() marks every larger rung as said and no warning
	// ever goes out again.
	nwiWrite("every", nwiAnnounceEvery().to_string());
	// TUNE THE RADIO BEFORE SPEAKING INTO IT. KoL's /talkie is a walkie-talkie
	// with a frequency, and `/kenneth <n>` is how you set it -- the host, in
	// /clan on 2026-11-28: "/kenneth 737 if you wanna come check out the new
	// nwi script". A line said while tuned somewhere else goes to whoever
	// is on THAT frequency, which is not the game and may be nobody.
	//
	// Once a game and first, which is why it is here rather than in
	// nwiAnnounce(): opening is the first thing said and this is the line
	// before it. nwiMoveSaid() appends, so calling it first puts it first in
	// the list the console posts.
	//
	// Only when /talkie is actually in use. A host playing in /clan with
	// /talkie unticked has no radio to tune.
	if (nwiTalkieInUse()) {
		nwiMoveSaid(out, nwiSayRaw("/kenneth " + nwiTalkieFrequency()));
	}
	nwiMoveSaid(out, nwiAnnounce(nwiSayOpen(), nwiSayOpenElsewhere()));
	out.ok = true;
	out.note = "game " + id;
	return out;
}

// --- The ladder ----------------------------------------------------------------

int nwiCloseAt(string [string] rows) {
	foreach key, value in rows {
		if (key == "closeAt" && value.is_integer()) return value.to_int();
	}
	return 0;
}

int nwiCloseAt() {
	return nwiCloseAt(nwiRead());
}

// The warning this many minutes out, in the words a host says it in: KoL chat
// has no numerals in the host's ladder, it is "Twenty-five minute warning".
string nwiWarningWord(int minutes) {
	switch (minutes) {
	// One to four exist because the interval can be one minute, which is how
	// the ladder gets exercised without waiting half an hour for it.
	case 1: return "One minute";
	case 2: return "Two minute";
	case 3: return "Three minute";
	case 4: return "Four minute";
	case 5: return "Five minute";
	case 10: return "Ten minute";
	case 15: return "Fifteen minute";
	case 20: return "Twenty minute";
	case 25: return "Twenty-five minute";
	case 30: return "Thirty minute";
	case 45: return "Forty-five minute";
	case 60: return "One hour";
	}
	return minutes + " minute";
}

boolean nwiWarned(int minutes, string [string] rows) {
	string want = "warned:" + minutes;
	foreach key, value in rows {
		if (key == want) return true;
	}
	return false;
}

boolean nwiWarned(int minutes) {
	return nwiWarned(minutes, nwiRead());
}

// Which warning is due, or 0 for none. The LARGEST due one that has not gone
// out, so a console that was closed for a while catches up with one line
// rather than five -- a host coming back to five warnings at once is worse
// than the one they missed.
// The rungs of the ladder, worked out from the signup window and the interval:
// signup - every, down to every. Largest first, the order the literal list used
// to be written in.
//
// GUARDED BOTH ENDS. A zero or negative interval would loop forever, and one at
// least as long as the window would offer a rung that was already in the past
// when signups opened. Either yields no rungs, which leaves the final warning
// and nothing else -- a real setting for a host who wants one line, not a
// degenerate case to defend against.
// How long THIS game's signups were opened for.
//
// Recorded by nwiOpen() rather than read from the preference, because the
// preference is only what the page fills the box in with: a host can type a
// different number, and changing the setting halfway through must not move the
// rungs of a ladder that is already being climbed.
//
// Falls back to the preference when no game is running, so the page can show a
// sensible ladder before anything has opened.
int nwiWindowMinutes() {
	foreach key, value in nwiRead() {
		if (key == "minutes" && value.is_integer()) return value.to_int();
	}
	return nwiSignupMinutes();
}

// This game's interval, pinned when it opened. See nwiWindowMinutes().
int nwiWindowEvery() {
	foreach key, value in nwiRead() {
		if (key == "every" && value.is_integer()) return value.to_int();
	}
	return nwiAnnounceEvery();
}

int [int] nwiLadderRungs() {
	int [int] out;
	int every = nwiWindowEvery();
	int window = nwiWindowMinutes();
	if (every <= 0 || every >= window) return out;
	int at = window - every;
	while (at >= every) {
		out[count(out)] = at;
		at = at - every;
	}
	return out;
}

// THE EXPENSIVE ONE, and the reason the rest of these grew a rows-taking half
// at the same time: it reads closeAt, then the rungs, then asks nwiWarned()
// once PER RUNG. Every one of those folded the game file again, so a five-rung
// ladder cost seven reads of its own inside a poll that had already read it.
int nwiWarningDue(string [string] rows) {
	int closeAt = nwiCloseAt(rows);
	if (closeAt == 0 || nwiPhase() != "signups") return 0;
	int left = closeAt - (now_to_int() / 1000);

	// PAST THE TIME, the only thing still true is the final warning. Checked
	// before the rungs rather than after them: at zero seconds left every rung
	// is "due", so a page opened late would otherwise walk down the whole
	// ladder saying things that stopped being true minutes ago.
	if (left <= 0) return nwiWarned(0, rows) ? 0 : -1;

	int best = 0;
	foreach i, minutes in nwiLadderRungs() {
		if (minutes <= 0) continue;
		if (nwiWarned(minutes, rows)) continue;
		// Due once the time left has fallen to it -- and THE SMALLEST such
		// rung, not the largest. They are both right while a host is watching
		// the clock, because the rungs come due one at a time. They differ the
		// moment nobody is: a page reopened ten minutes late would announce the
		// twenty-five minute warning with two minutes to go. The smallest due
		// rung is the one that is actually true now.
		if (left <= minutes * 60 && (best == 0 || minutes < best)) best = minutes;
	}
	return best;
}

int nwiWarningDue() {
	return nwiWarningDue(nwiRead());
}

nwi_move nwiWarn(int minutes) {
	nwi_move out;
	if (nwiPhase() != "signups") {
		out.why = "signups are not open";
		return out;
	}
	if (minutes < 0) {
		nwiWrite("warned:0", "yes");
		// And every rung with it: the time is up, so none of them will ever be
		// true again, and leaving one unmarked would offer it after the final
		// warning had already gone out.
		foreach i, rung in nwiLadderRungs() nwiWrite("warned:" + rung, "yes");
		nwiMoveSaid(out, nwiAnnounce(nwiSayFinal(),
			nwiFill(nwiSayWarningElsewhere(), "when", "Final")));
		out.ok = true;
		out.note = "final warning";
		return out;
	}
	if (nwiWarned(minutes)) {
		out.why = "the " + minutes + " minute warning has already gone out";
		return out;
	}
	nwiWrite("warned:" + minutes, "yes");
	// EVERY LARGER RUNG IS MARKED TOO, and no clock is needed to know it: if the
	// N minute warning is due then under N minutes are left, so under every
	// larger rung as well. They are all in the past. Without this a page opened
	// late would say the twenty-five minute warning, then the twenty, then the
	// fifteen, a few seconds apart, none of them true.
	foreach i, rung in nwiLadderRungs() {
		if (rung > minutes) nwiWrite("warned:" + rung, "yes");
	}
	string word = nwiWarningWord(minutes);
	nwiMoveSaid(out, nwiAnnounce(
		nwiFill(nwiSayWarning(), "when", word),
		nwiFill(nwiSayWarningElsewhere(), "when", word)));
	out.ok = true;
	out.note = word + " warning";
	return out;
}

// --- Closing signups --------------------------------------------------------------

nwi_move nwiClose() {
	nwi_move out;
	if (!nwiAdvance("closed")) {
		out.why = "cannot close signups from " + nwiPhase();
		return out;
	}
	// EVERY TICKED CHANNEL, like opening. The signpost channels were told the
	// game had started and then never told it had stopped, so anybody arriving
	// in /games after this was reading an invitation that had expired.
	nwiMoveSaid(out, nwiAnnounce(nwiSayClosed(), nwiSayClosedElsewhere()));
	out.ok = true;
	out.note = nwiPlayerCount() + " players";
	return out;
}

// The roster, read back. Split by the sender, which breaks on a space -- a
// name cut in half is a name nobody recognises as theirs.
// Who is still in, in the order the record holds them.
//
// Above its callers on purpose: ASH resolves a call against what it has
// already read, and a helper written below the function that uses it is a
// compile error that .github/check.py does not catch -- it resolves names, not
// the order they appear in.
string [int] nwiRosterNames() {
	string [int] names;
	int n = 0;
	foreach key, who in nwiPlayers() {
		if (who.state != "in") continue;
		names[n] = who.name;
		n = n + 1;
	}
	return names;
}

// The roster as a line to say, split by nwiSayIn() if it is long -- forty-odd
// nicknames always is. nwiSplit() breaks on a space so a name is never cut in
// half; it does not add an ellipsis, whatever the comments on it used to say.
nwi_said nwiRosterLine() {
	nwi_said out;
	string [int] names = nwiRosterNames();
	if (count(names) == 0) {
		out.why = "nobody signed up";
		return out;
	}
	return nwiSayIn(nwiHomeChannel(),
		nwiFill(nwiSayRoster(), "names", nwiJoinNames(nwiShownAll(names))));
}

nwi_move nwiRoster() {
	nwi_move out;
	if (nwiPhase() != "closed" && nwiPhase() != "shelf") {
		out.why = "the roster is read out after signups close";
		return out;
	}
	string [int] names = nwiRosterNames();
	if (count(names) == 0) {
		out.why = "nobody signed up";
		return out;
	}
	nwiMoveSaid(out, nwiRosterLine());
	out.ok = true;
	out.note = count(names) + " names";
	return out;
}

// --- The shelf ---------------------------------------------------------------------

// READ WHEN THE HOST SAYS SO, which is the ordering that matters. The host
// counts the signups first and stocks the case to that number, so a shelf read
// when the game opened would be a shelf that does not exist yet. Pressed again
// it re-reads, because adding prizes late is normal.
nwi_move nwiShelfRead() {
	nwi_move out;
	string was = nwiPhase();
	if (was != "closed" && was != "shelf" && was != "picks") {
		out.why = "the shelf is read after signups close";
		return out;
	}

	// THE FETCH FIRST, THE STAGE AFTER. The first version advanced and then
	// read, so a shelf name that does not match any shelf -- which is the
	// ordinary first-time mistake -- left the game sitting in a stage called
	// "shelf" with no shelf in it. Nothing downstream would have opened the
	// picks, but the console said a step had been taken that had not.
	nwi_shelf_read got = nwiShelfFetch();
	if (!got.ok) {
		out.why = got.why;
		return out;
	}
	if (was == "closed" && !nwiAdvance("shelf")) {
		out.why = "cannot read the shelf from " + was;
		return out;
	}
	out.ok = true;
	out.note = got.items + " prizes on shelf " + got.shelf;
	// SAID NOW, NOT BY A SEND BUTTON AT THE END OF THE EVENING. A prize
	// KoLmafia cannot see in its own copy of the Display Case is the one that
	// will not send, and the host is standing at the case right now. It is a
	// warning rather than a refusal: nwiSendPrize() asks KoL for the item
	// anyway, and KoL is the one that knows. See nwiShelfUnseen().
	if (got.unseen > 0) {
		out.why = got.unseen + " of them " + nwiPlural(got.unseen, "is", "are")
			+ " not in KoLmafia's copy of your Display Case -- it only looks"
			+ " once a session. They will still be asked for when they are"
			+ " won, but if a prize will not send, this is why.";
	}

	// Anybody who sent a pick before the shelf was up gets it read now.
	nwi_rematch caught = nwiRematch();
	if (caught.matched > 0 || caught.stillHeld > 0) {
		out.note = out.note + "; " + caught.matched + " held pick(s) matched, "
			+ caught.stillHeld + " still unread";
	}
	return out;
}

// --- Opening the picks ---------------------------------------------------------------

nwi_move nwiPicksOpen() {
	nwi_move out;
	if (nwiPhase() != "shelf") {
		out.why = "read the shelf first";
		return out;
	}
	// AND NOT TO AN EMPTY ROOM. The shelf is checked below and the prizes
	// after it; whether anybody is actually playing was not. A game nobody
	// joined advanced to picks and said "PM me the name of an item you want"
	// to a channel with no players in it.
	//
	// What looked like the guard for this was nwiRosterLine(), which answers
	// `why` = "nobody signed up" -- but it does not stop anything. nwiMoveSaid()
	// copies that `why` onto a move which then goes on to set ok, so the
	// refusal was written down and ignored. Checked here, with the other
	// preconditions, where returning actually refuses.
	if (nwiPlayerCount() == 0) {
		out.why = "nobody signed up";
		return out;
	}
	if (count(nwiShelf()) == 0) {
		// Refusing here rather than announcing is the point: the line about to
		// go out tells forty people to go and pick from a shelf that is empty.
		out.why = "the shelf has nothing on it";
		return out;
	}
	// AND NOT WITH A PRIZE NOBODY COULD BE SENT. KoL will not attach an
	// ungiftable item to a kmail -- it sends the message empty and KoLmafia
	// reports success -- so a player choosing one would win nothing and be
	// told they had won. Stopped here, before anybody is invited to pick,
	// because afterwards the only remedies are a host handing it over by hand
	// or a winner who is never paid.
	string [int] cannot = nwiUnmailable();
	if (count(cannot) > 0) {
		out.why = "cannot be mailed, so take " + (count(cannot) == 1 ? "it" : "them")
			+ " off the shelf first: " + nwiJoinNames(cannot);
		return out;
	}
	if (!nwiAdvance("picks")) {
		out.why = "cannot open picks from " + nwiPhase();
		return out;
	}
	// When the clock for nwiIdle() starts. Written before the line goes out,
	// so that a send that fails still leaves a game whose stragglers can be
	// counted from somewhere.
	nwiWrite("picksAt", (now_to_int() / 1000).to_string());
	// THE ROSTER AND THE INSTRUCTION ARE ONE MOVE, because that is how the
	// game is really run. The host reads the names out and says "If I called
	// your name..." in the same breath -- 2026-11-28, the roster's second
	// message at 23:07 and the instruction seconds behind it. As two buttons
	// the instruction could go out without the names, which is a room full of
	// people being told to pick when none of them was called.
	//
	// The roster first, and its own line: it is a list of nicknames and splits
	// across several messages, and the instruction has to be the last thing
	// said rather than something buried above the names.
	nwiMoveSaid(out, nwiRosterLine());
	nwiMoveSaid(out, nwiSayIn(nwiHomeChannel(),
		nwiFill(nwiSayPicks(), "shelf", nwiShelfName())));
	// AND THE WHOLE LIST IS ONE MESSAGE AWAY, said straight behind the
	// instruction.
	//
	// LAST, deliberately. The instruction is the thing forty people have to act
	// on, and the roster above it already splits across several messages -- a
	// line about how to get the list is help with the instruction and must not
	// come before it.
	//
	// ONLY WHEN THE COMMAND IS ON. Telling a room to send something nothing
	// answers is worse than saying nothing: with the tick clear the message
	// falls through and is read as a pick, so everybody who took the offer
	// would be told their pick could not be found. See nwiShelfCommandOn().
	if (nwiShelfCommandOn()) {
		nwiMoveSaid(out, nwiSayIn(nwiHomeChannel(),
			nwiFill(nwiSayShelfOffer(), "command", nwiShelfCommand())));
	}
	// AND WHICH PRIZES ARE NOT WHAT THEY LOOK LIKE, last of all. COwliCK,
	// 2026-12-09: "can we have the announce describe the bonus boxes and
	// mystery boxes just after the !shelf announce is made?"
	//
	// OUTSIDE THE nwiShelfCommandOn() TEST ABOVE, deliberately. The offer is
	// conditional because it asks the room to send something that nothing
	// would answer with the tick clear; these lines ask for nothing. A host
	// who has turned !shelf off still wants the room to know there are
	// surprises on the shelf -- that is the half of it the kmail cannot do.
	//
	// EACH ITS OWN MESSAGE, because a chat line has a length and a shelf can
	// carry several bonuses; joining them would be one line that KoL truncates
	// rather than several it delivers.
	foreach i, line in nwiKindLines() {
		nwiMoveSaid(out, nwiSayIn(nwiHomeChannel(), line));
	}
	out.ok = true;
	return out;
}

// --- Chasing the stragglers -------------------------------------------------------

nwi_move nwiNudge() {
	nwi_move out;
	if (nwiPhase() != "picks") {
		out.why = "picks are not open";
		return out;
	}
	string [int] idle = nwiIdle();
	if (count(idle) == 0) {
		// Two different answers, because they call for two different things:
		// everybody has picked and the phase is over, or nobody has been quiet
		// long enough yet and the answer is to wait.
		int waiting = count(nwiMissing());
		out.why = waiting == 0
			? "everybody has picked"
			: waiting + " still to pick, none quiet for "
				+ nwiNudgeAfterMinutes() + " minutes yet";
		return out;
	}
	nwiMoveSaid(out, nwiSayIn(nwiHomeChannel(),
		nwiFill(nwiSayNudge(), "names", nwiJoinNames(nwiShownAll(idle)))));
	out.ok = true;
	out.note = count(idle) + " named, " + count(nwiMissing()) + " still to pick";
	return out;
}

// Kicks everybody who has gone quiet -- nwiIdle(), not nwiMissing(). Named
// individually in the line that goes out, because the people being kicked should hear their own names and the
// people who might take their spots should know how many there are.
nwi_move nwiKickIdle() {
	nwi_move out;
	if (nwiPhase() != "picks") {
		out.why = "picks are not open";
		return out;
	}
	// THE IDLE, NOT THE MISSING -- the same list the nudge named, and for a
	// stronger reason: a kick built on nwiMissing() in the first minute of the
	// phase would throw out every player in the game.
	string [int] idle = nwiIdle();
	if (count(idle) == 0) {
		int waiting = count(nwiMissing());
		out.why = waiting == 0
			? "everybody has picked"
			: waiting + " still to pick, none quiet for "
				+ nwiNudgeAfterMinutes() + " minutes yet";
		return out;
	}
	int many = count(idle);
	string line = many == 1 ? nwiSayKick() : nwiSayKickMany();
	line = nwiFill(line, "names", nwiJoinAnd(nwiShownAll(idle)));
	line = nwiFill(line, "n", nwiCountWord(many));

	// SAID FIRST, KICKED SECOND. A kick that nobody is told about is the one
	// shape of this move that cannot be undone from the channel: the players
	// are out, their picks are withdrawn, spots open, and the room believes
	// everybody is still choosing. nwiSayIn() refuses once the daily cap is
	// reached, and this used to kick anyway and report ok.
	nwi_said told = nwiSayIn(nwiHomeChannel(), line);
	nwiMoveSaid(out, told);
	if (count(told.text) == 0) {
		out.why = told.why == "" ? "nothing could be said, so nobody was kicked" : told.why;
		return out;
	}

	foreach i, name in idle nwiKick(name);
	out.ok = true;
	int open = nwiOpenSpots();
	out.note = many + " kicked, " + open + " " + nwiPlural(open, "spot", "spots") + " open";
	return out;
}

// --- Taking a name back off -----------------------------------------------------
//
// THE ONE MOVE THAT EXISTS BECAUSE THERE IS NO KEYWORD. Every PM while signups
// are open is a signup, which is how the host does it by hand -- "we who are
// about to rob the museum salute you!" is a signup and no test would find it --
// and the cost of that is that a PM about anything else enters somebody too.
// So the console shows what each player wrote and this takes the name off.
//
// IT SAYS NOTHING ANYWHERE. A kick is announced because the people being
// kicked should hear their own names and because the spot is being offered to
// somebody; a removal is between the host and one person, and how it is put --
// if it is put at all -- is theirs.
//
// Allowed up to the tally, not just during signups: the host reads the roster
// out after signups close, which is exactly when a name they did not expect is
// noticed. Past the tally the prizes are worked out and taking a player out
// would move somebody else's result.
// The "in game" tick on a roster row, both ways.
//
// A TICK RATHER THAN A BUTTON because the host changes their mind. A signup is
// whatever somebody PM'd -- there is no keyword, so "we who are about to rob
// the museum salute you!" enters them and so does a question about a mall
// price -- and the host is the one who decides which of those was a player.
// That decision is worth making twice, and a Remove button could only be
// pressed once.
//
// Unticking is exactly what Remove did, including that nothing is said to them
// and nothing they send afterwards puts them back. Only the host can.
nwi_move nwiSetInGame(string player, boolean wanted) {
	nwi_move out;
	string stage = nwiPhase();
	if (stage != "signups" && stage != "closed" && stage != "shelf" && stage != "picks") {
		out.why = "the list is settled once the picks close";
		return out;
	}
	if (player == "") {
		out.why = "no player named";
		return out;
	}
	nwi_player [string] all = nwiPlayers();
	string key = player.to_lower_case();
	if (!(all contains key)) {
		out.why = player + " is not in this game";
		return out;
	}
	string name = all[key].name;
	boolean already = all[key].state == "in";
	if (already == wanted) {
		out.why = name + " is already " + (wanted ? "in" : "off") + " the list";
		return out;
	}
	if (wanted) nwiRestore(name);
	else nwiRemove(name);
	out.ok = true;
	out.note = name + (wanted ? " is in" : " is off") + " -- " + nwiPlayerCount()
		+ " " + nwiPlural(nwiPlayerCount(), "player", "players");
	return out;
}

nwi_move nwiRemovePlayer(string player) {
	nwi_move out;
	string stage = nwiPhase();
	if (stage != "signups" && stage != "closed" && stage != "shelf" && stage != "picks") {
		out.why = "players can be removed up until the picks close";
		return out;
	}
	if (player == "") {
		out.why = "no player named";
		return out;
	}
	nwi_player [string] all = nwiPlayers();
	string key = player.to_lower_case();
	if (!(all contains key)) {
		out.why = player + " is not in this game";
		return out;
	}
	if (all[key].state == "removed") {
		out.why = all[key].name + " is already off the list";
		return out;
	}
	string name = all[key].name;
	nwiRemove(name);
	out.ok = true;
	out.note = name + " removed -- " + nwiPlayerCount() + " "
		+ nwiPlural(nwiPlayerCount(), "player", "players") + " left";
	return out;
}

// --- A player the host puts in by hand ------------------------------------------
//
// THE OTHER DIRECTION OF HAVING NO KEYWORD. A PM enters whoever sent it, and
// the in-game tick is the undo for that. This is the opposite case: somebody
// who should be playing and is not on the roster, because they asked in the
// channel rather than by PM, or because the host said they could.
//
// IT CHECKS THE NAME IS REAL, which nothing else in this file has to -- every
// other name in a game arrived from KoL on a message, and this one was typed.
// A misspelt name on the roster is a nudge sent to nobody and a prize that
// cannot be mailed, found at the end of the evening while the winners are
// being read out.
nwi_move nwiAddPlayer(string typed) {
	nwi_move out;
	string stage = nwiPhase();
	// THE SAME WINDOW THE IN-GAME TICK HAS, and for its reason: past the picks
	// closing the prizes are worked out, and a name added then moves somebody
	// else's result.
	if (stage != "signups" && stage != "closed" && stage != "shelf" && stage != "picks") {
		out.why = "the list is settled once the picks close";
		return out;
	}
	string name = typed;
	while (name.starts_with(" ")) name = name.substring(1);
	while (name.ends_with(" ")) name = name.substring(0, name.length() - 1);
	if (name == "") {
		out.why = "no name typed";
		return out;
	}

	// ALREADY IN THE GAME, in any state at all. A removed or kicked player goes
	// back with the tick on their own row, which is the move that exists for it
	// and which says what it does; adding them again would write a second
	// player row over the host's decision and reset the words that entered them.
	nwi_player [string] all = nwiPlayers();
	string key = name.to_lower_case();
	if (all contains key) {
		out.why = all[key].name + " is already on the list"
			+ (all[key].state == "in" ? ""
				: " (" + all[key].state + ") -- use the tick on their row");
		return out;
	}

	// DOES KoL KNOW THEM?
	//
	// AND THE TEST IS NOT THE OBVIOUS ONE. get_player_id() asks /whois for a
	// name it has not seen, and ContactManager.getPlayerId(name, true) hands
	// back THE NAME ITSELF when the lookup finds nothing -- not an empty
	// string, not a nought. So the test is whether the answer is a player id,
	// which a KoL name cannot be.
	//
	// (nwiKmail() tests `id == "" || id == "0"`, which is therefore not an
	// existence check. It does not have to be one: every name reaching it came
	// from KoL on a message that player sent.)
	string id = get_player_id(name);
	if (!id.is_integer() || id.to_int() < 1) {
		out.why = "KoL has no player called \"" + name + "\"";
		return out;
	}
	// KoL'S OWN SPELLING FOR THE ROSTER ROW, since every other row has it --
	// those names came off a message. A host typing "spile" should not leave
	// one lower-case name among forty that the host then reads out.
	string real = get_player_name(id.to_int());
	if (real != "" && real != id) name = real;

	// PAST THE CAP IS ALLOWED. A cap turns a PM away because the host cannot
	// answer forty at once; a name the host typed IS the host answering. The
	// note says the new count, so what they did is in front of them.
	if (!nwiJoin(name, "added by the host")) {
		out.why = name + " could not be added";
		return out;
	}

	// AND THEY ARE TOLD, which is the one thing this does that the in-game tick
	// does not. Taking a name off says nothing because the player never knew
	// they were on; putting one on is the opposite -- somebody who sent nothing
	// has no way of knowing a game has them in it.
	//
	// TWO LINES FOR TWO MOMENTS. Before the picks open there is nothing for
	// them to do yet and what helps is knowing where the game is; with the
	// picks already open what helps is the shelf and a pick at once, because
	// everybody else has been choosing for a while. Neither is
	// nwiSayConfirmedLate(), which says "you have got a spot somebody left
	// open" -- true of a late joiner and not of this.
	string line = "";
	if (stage == "picks") {
		line = nwiFill(nwiSayAddedLate(), "shelf", nwiShelfName());
	} else {
		line = nwiFill(nwiNickOffer(name) ? nwiSayAddedNick() : nwiSayAdded(),
			"channel", nwiChannelSaid());
		line = nwiFill(line, "command", nwiNickCommand());
	}
	nwiMoveSaid(out, nwiSayTo(name, line));

	out.ok = true;
	int many = nwiPlayerCount();
	out.note = name + " is in -- " + many + " " + nwiPlural(many, "player", "players")
		+ (nwiPlayerCap() > 0 && many > nwiPlayerCap()
			? ", past the cap of " + nwiPlayerCap() : "");
	return out;
}

// --- The tally ---------------------------------------------------------------------

nwi_move nwiTallyUp() {
	nwi_move out;
	if (!nwiAdvance("tally")) {
		out.why = "cannot close picks from " + nwiPhase();
		return out;
	}
	nwi_tally got = nwiTally();
	// AFTER the advance, so a line only goes out if the picks really closed:
	// nwiAdvance() refuses from the wrong phase and this returns above it.
	// Said rather than announced, and said before the winners -- see
	// nwiSayPicksClosed().
	nwiMoveSaid(out, nwiSayIn(nwiHomeChannel(), nwiSayPicksClosed()));
	out.ok = true;
	out.note = count(got.winners) + " winners, " + count(got.contested)
		+ " item(s) nobody gets";
	return out;
}

// ONE WINNER AS AN ANNOUNCEMENT NAMES THEM, and the one place in the whole of
// chat where a bonus is revealed.
//
// Built here rather than inline in nwiWinners() because a bonus has to appear
// in BOTH announcements -- the bulk line and the one-a-message line the
// scripted finish says (COwliCK, 2026-12-09, asked for both) -- and a rule
// written twice is a rule that will be true in one place.
//
// A MYSTERY GETS NO FORM OF ITS OWN. It announces as its token like anything
// else, which is exactly what keeps it a mystery: the reveal lives in the
// kmail the winner opens and nowhere a channel can see it.
string nwiWinnerPiece(nwi_extra [int] extras, string who, int prizeId) {
	string named = nwiPrizeNameOf(prizeId);
	string shown = nwiShown(who);
	if ((extras contains prizeId) && extras[prizeId].kind == NWI_BONUS) {
		return nwiFill(nwiFill(nwiFill(nwiSayWinnersEachBonus(),
			"shown", shown), "item", named),
			"bonus", nwiExtraList(extras[prizeId]));
	}
	return nwiFill(nwiFill(nwiSayWinnersEach(), "shown", shown),
		"item", named);
}

// The winner list, as the host reads it: "WANTED POSTERS (winners): Tenon
// (Extortion), Spile (Pair of Plants)..." -- the name and what they won, so
// everybody can see the whole result at once.
nwi_move nwiWinners() {
	nwi_move out;
	if (nwiPhase() != "tally" && nwiPhase() != "prizes") {
		out.why = "the winners are read out after the picks close";
		return out;
	}
	nwi_tally got = nwiTally();
	if (count(got.winners) == 0) {
		out.why = "nobody won anything";
		return out;
	}
	// WHOEVER THE HOST HAS NOT ALREADY NAMED. The story names people as it goes,
	// so by the time this is pressed some of these winners have been read out in
	// the host's own words -- the tick on their row says so, and not saying it
	// twice is the whole of what that tick is for.
	//
	// THE PRIZES STILL GO TO ALL OF THEM. Having been announced is a fact about
	// the announcement and not about what anybody is owed; the loop below is
	// untouched and runs over the whole tally.
	boolean [string] said = nwiAnnounced();
	nwi_extra [int] bulkExtras = nwiExtras();
	string list = "";
	foreach i, who in got.winners {
		if (said contains nwiAnnouncedKey("w", who)) continue;
		if (list != "") list = list + ", ";
		list = list + nwiWinnerPiece(bulkExtras, who,
			got.won[who.to_lower_case()]);
	}
	// NOTHING LEFT TO READ OUT IS NOT A REFUSAL. Every winner ticked means the
	// host has already said all of it, and what remains of this move is the
	// prizes -- which is the half that was being forgotten when this button
	// only read names out.
	if (list != "") {
		// PARKED, NOT HANDED BACK: the sends below can take this response with
		// them and the announcement with it. See nwiMoveParked().
		nwiMoveParked(out, nwiSayIn(nwiHomeChannel(),
			nwiFill(nwiSayWinners(), "names", list)));
	}
	if (nwiPhase() == "tally") nwiAdvance("prizes");

	// AND THE PRIZES GO WITH IT.
	//
	// This file used to refuse a loop that sends: "a loop that sends the wrong
	// list is not a thing an apology fixes". The rule was right about the
	// danger and wrong about where it was. The list here is got.winners --
	// the same tally that was read out loud a line ago, computed once and used
	// twice -- so a send that went to the wrong person would mean the
	// announcement named the wrong person too, and the host would have read it
	// out themselves.
	//
	// What the old rule was really protecting against was a game ENDING with
	// the prizes still in the Display Case, which is what happened on
	// 2026-11-28: three winners read out, nothing sent, the record shows
	// tally -> prizes -> done and not one `sent:` row. Four presses, and the
	// one that moved the items looked optional.
	//
	// SAFE TO PRESS AGAIN. nwiSendPrize() writes its record before it sends
	// and refuses a second send to the same winner, so a request that times
	// out halfway through twenty-eight winners is resumed by pressing the
	// button again rather than doubling anybody's prize. The per-winner Send
	// buttons stay for whatever is left over.
	int gone = 0;
	int already = 0;
	string stuck = "";
	foreach i, who in got.winners {
		if (nwiPrizeSent(who)) {
			already = already + 1;
			continue;
		}
		nwi_sent sent = nwiSendPrize(who, got.won[who.to_lower_case()]);
		if (sent.ok) {
			gone = gone + 1;
			continue;
		}
		// ONE FAILURE DOES NOT STOP THE REST. A prize somebody already took
		// out of the case by hand must not cost everybody else theirs.
		if (stuck != "") stuck = stuck + "; ";
		stuck = stuck + nwiShown(who) + " -- " + sent.why;
	}

	out.ok = true;
	out.note = count(got.winners) + " winners, " + gone + " sent"
		+ (already > 0 ? ", " + already + " already gone" : "");
	if (stuck != "") out.why = stuck;
	return out;
}

// --- One prize ------------------------------------------------------------------------

nwi_move nwiSendOne(string player) {
	nwi_move out;
	if (nwiPhase() != "prizes") {
		out.why = "prizes go out after the winners are read";
		return out;
	}
	nwi_tally got = nwiTally();
	string key = player.to_lower_case();
	if (!(got.won contains key)) {
		out.why = player + " did not win anything";
		return out;
	}
	nwi_sent sent = nwiSendPrize(player, got.won[key]);
	out.ok = sent.ok;
	out.why = sent.why;
	out.note = sent.ok ? ("sent " + sent.what + " to " + player) : "";
	return out;
}

nwi_move nwiFinish() {
	nwi_move out;
	if (!nwiAdvance("done")) {
		out.why = "cannot finish from " + nwiPhase();
		return out;
	}
	out.ok = true;
	out.note = "game " + nwiGameId() + " closed";
	return out;
}

// --- Marking a row as said ----------------------------------------------------------
//
// The tick on a winner's row and on a contested prize's row. Not a move on the
// game -- nothing advances -- but a move in the sense the roster's in-game tick
// is one: a single row, both ways, from the console.
//
// WHAT IT IS FOR. The host tells the story in their own words, and the story
// names people: by the time the winners are read out, some of them have
// already been named. This records that, so neither nwiWinners() nor the
// scripted finish says it a second time -- and the prize goes out either way,
// since being announced is a fact about the announcement and not about what
// anybody is owed.
//
// SETTING WHAT A PRIZE REALLY IS -- normal, a mystery, or a bonus.
//
// `arg` is the shelf item's own id and `value` is the row as nwiExtraRow()
// spells it, built by the console out of the boxes the host filled in. The
// page sends what the control now reads rather than which way it went, the
// same shape nwiSetInGame() and nwiMarkAnnounced() take.
//
// EVERYTHING IS CHECKED HERE AND NOT ONLY IN THE PAGE. A relay page is a
// browser the host can have two of, left open across a reload, and holding a
// stale list of what is on the shelf -- so the thing that writes the record is
// where "is that prize still up?" and "can KoL mail that?" have to be asked.
//
// AN EMPTY MYSTERY IS REFUSED RATHER THAN SAVED AND WARNED ABOUT. COwliCK,
// 2026-12-09: "we shouldn't let a mystery without a replacement item be
// set/saved." A refusal means the state does not exist; a warning means every
// reader downstream has to cope with it and the host has to notice a line.
// nwiExtraRefusal() is the whole of that rule, and it is in nwi_extra.ash so
// that it can be checked without a game.
nwi_move nwiSetExtra(string id, string row) {
	nwi_move out;
	if (nwiPhase() == "idle" || nwiPhase() == "done") {
		out.why = "there is no game to set a prize up in";
		return out;
	}
	if (!id.is_integer()) {
		out.why = "not a prize on the shelf";
		return out;
	}
	int prizeId = id.to_int();

	// IT HAS TO BE ON THE SHELF THIS GAME READ. A row for a prize nobody can
	// win does nothing, and the one button this repository will not draw is
	// one that does nothing -- so the move refuses rather than writing it.
	nwi_prize [item] shelf = nwiShelf();
	if (count(shelf) == 0) {
		out.why = "read the prize shelf first";
		return out;
	}
	item token = prizeId.to_item();
	if (token == $item[none] || !(shelf contains token)) {
		out.why = "that prize is not on the shelf this game read";
		return out;
	}

	nwi_extra want = nwiExtraOf(row);
	string no = nwiExtraRefusal(want);
	if (no != "") {
		out.why = no;
		return out;
	}

	nwiWrite(nwiExtraKey(prizeId), nwiExtraRow(want));
	out.ok = true;
	string named = nwiItemName(token);
	if (want.kind == NWI_MYSTERY) {
		out.note = named + " is a mystery: " + nwiExtraList(want)
			+ " goes instead";
	} else if (want.kind == NWI_BONUS) {
		out.note = named + " comes with " + nwiExtraList(want);
	} else {
		out.note = named + " is an ordinary prize again";
	}
	return out;
}

// THE KEY COMES FROM THE STATE, so this checks its prefix rather than its
// content: the console is handed each row's key and hands that string straight
// back. Everything is written under "announced:" whatever arrives, so a strange
// key could never reach another row of the record -- the prefix test is about
// refusing a move that would do nothing, which is the one kind of button this
// repository will not draw.
nwi_move nwiMarkAnnounced(string key, boolean said) {
	nwi_move out;
	string stage = nwiPhase();
	// FROM THE TALLY ONWARDS. Before the picks close the tally is still moving,
	// so a row ticked then might not be a row at the end; the console does not
	// draw the column before this stage for the same reason.
	if (stage != "tally" && stage != "prizes") {
		out.why = "rows are announced once the picks are closed";
		return out;
	}
	if (!key.starts_with("w:") && !key.starts_with("c:")) {
		out.why = "not a row that can be announced";
		return out;
	}
	nwiSetAnnounced(key, said);

	// NAMED THE WAY THE ROW IS. The key is lower-cased and an item is an id, so
	// a note built out of it would say "spile" and "10215" at a host who is
	// looking at "Spile" and "plover's egg".
	string what = key.substring(2);
	if (key.starts_with("c:")) {
		if (what.is_integer()) what = nwiItemName(what.to_int().to_item());
	} else {
		nwi_player [string] all = nwiPlayers();
		if (all contains what) what = nwiShown(all[what].name);
	}
	out.ok = true;
	out.note = what + (said ? " is announced" : " is back on the list to announce");
	return out;
}

// --- Letting the script finish the game ---------------------------------------------
//
// EVERY OTHER MOVE IN THIS FILE IS A HOST PRESS, and the note at the top of the
// file says why: the host is the one who knows whether the case is stocked,
// whether the stragglers have had long enough, and whether the story is ready.
// The end of the game is the one stretch where none of that is true. Once the
// story has been told what is left is a sequence -- every prize nobody got,
// then every winner with their prize behind them, then a thank-you, then the
// game closes -- and there is nothing in it to decide.
//
// IT IS STILL NOT A LOOP, and could not be. A script cannot post in a channel
// at all (nwi_chat.ash has the measurement), and the page that can has to say
// one line at a time with a gap people can read in. So the run is a STEP the
// page asks for when one is due, and this file decides what each step is.
//
// THE TICKS ARE OBEYED. A row the host announced themselves is skipped, which
// is the whole point of the tick, and skipping it costs nobody their prize.

nwi_move nwiComplete() {
	nwi_move out;
	string stage = nwiPhase();
	if (stage != "tally" && stage != "prizes") {
		out.why = "the script can finish the game once the picks are closed";
		return out;
	}
	if (nwiCompleting(nwiRead())) {
		out.why = "the script is already finishing this game";
		return out;
	}
	// STRAIGHT TO `prizes`, because the first thing a step does after an
	// announcement is send a prize, and `prizes` is the stage that means. From
	// `prizes` there is nothing to advance: the host read the winners out
	// themselves and this is being pressed to do the rest.
	if (stage == "tally" && !nwiAdvance("prizes")) {
		out.why = "cannot start from " + stage;
		return out;
	}
	nwiWrite("complete", NWI_COMPLETE_RUNNING);
	// DUE AT ONCE rather than in thirty seconds. The host pressed the button,
	// so the first line goes out on the console's next poll; the gap belongs
	// between the lines and not in front of them.
	nwiWrite("completeat", "0");
	out.ok = true;
	out.note = "the script has the rest of the game -- "
		+ nwiCompleteLeft(nwiRead()) + " line(s) to say";
	return out;
}

// STOPPING IT. Not in the asking, and it is one move: everything about the way
// this repository talks is built on an automated sender being stoppable, and
// the alternative was Abandon, which takes the game to idle with the prizes
// half sent.
//
// It leaves everything where it is -- announced stays announced, sent stays
// sent -- so the host carries on by hand from the stage's own buttons, or
// presses Complete game again.
nwi_move nwiCompleteStop() {
	nwi_move out;
	if (!nwiCompleting(nwiRead())) {
		out.why = "the script is not finishing this game";
		return out;
	}
	nwiWrite("complete", NWI_COMPLETE_STOPPED);
	out.ok = true;
	out.note = "stopped -- the rest is yours";
	return out;
}

nwi_move nwiCompleteStep() {
	nwi_move out;
	string [string] rows = nwiRead();
	if (!nwiCompleting(rows)) {
		out.why = "the script is not finishing this game";
		return out;
	}
	// The run only exists inside `prizes`: nwiComplete() advances into it and
	// the last step advances out. Anything else is a console that was sitting
	// open while the game moved -- Abandon, or a host finishing by hand.
	if (nwiPhase() != "prizes") {
		out.why = "the game has moved on";
		return out;
	}
	// DUE, CHECKED HERE AS WELL AS ON THE PAGE. The page holds the clock
	// because the page is the only thing that can speak -- but two consoles
	// open on one game would each ask the moment it came due, and the second
	// would say the next line straight after the first. The record's own
	// timestamp is what both of them are reading, so the second ask is simply
	// not due yet. Nought means the run has just started and the first line
	// goes now.
	int now = now_to_int() / 1000;
	int due = nwiCompleteAt(rows) + nwiCompleteGapSeconds();
	if (nwiCompleteAt(rows) > 0 && now < due) {
		out.why = "not due for another " + (due - now) + "s";
		return out;
	}

	// THE PRIZE THE LAST ANNOUNCEMENT PROMISED, before anything else.
	//
	// This is what makes "the prize goes out after the announce" true with
	// nothing written down to remember it by: a winner is announced in one step
	// and paid in the next, and there only IS a next step because the page said
	// their line and came back to ask for one. Derived rather than recorded --
	// announced, and no `sent:` row -- so a step that half-finished is picked
	// up by the one after it instead of leaving a note nobody reads.
	nwi_tally got = nwiTally(rows);
	boolean [string] said = nwiAnnounced(rows);
	int paid = 0;
	string stuck = "";
	foreach i, who in got.winners {
		if (!(said contains nwiAnnouncedKey("w", who))) continue;
		if (nwiPrizeSent(who)) continue;
		nwi_sent sent = nwiSendPrize(who, got.won[who.to_lower_case()]);
		if (sent.ok) {
			paid = paid + 1;
			continue;
		}
		// ONE FAILURE DOES NOT STOP THE RUN, which is nwiWinners()'s rule and
		// is right for the same reason: a prize somebody took out of the case
		// by hand must not cost everybody else theirs. The row keeps its own
		// Send button.
		if (stuck != "") stuck = stuck + "; ";
		stuck = stuck + nwiShown(who) + " -- " + sent.why;
	}
	if (stuck != "") out.why = stuck;

	// AND THE NEXT THING TO SAY. Chosen off the rows read at the top of this
	// function, which the sends above did not touch -- they write `sent:` rows
	// and nwiNextStep() reads `announced:` ones.
	nwi_step step = nwiNextStep(rows);
	string graf = "";
	if (step.kind == "loser") {
		graf = nwiFill(nwiFill(nwiSayLoser(),
			"item", nwiPrizeNameOf(step.what.to_int())),
			"names", nwiShownJoined(got.pickedBy[step.what]));
	} else if (step.kind == "winner") {
		// THE BONUS IS NAMED HERE TOO. This line and the bulk one above are
		// the two ways a winner is read out, and a host who uses one never
		// sees the other -- so a bonus revealed in only one of them would be
		// a bonus half the games never mention. See nwiWinnerPiece().
		int wonId = got.won[step.what.to_lower_case()];
		nwi_extra [int] stepExtras = nwiExtras(rows);
		string template = (stepExtras contains wonId)
			&& stepExtras[wonId].kind == NWI_BONUS
			? nwiFill(nwiSayWinnerBonus(), "bonus",
				nwiExtraList(stepExtras[wonId]))
			: nwiSayWinner();
		graf = nwiFill(nwiFill(template, "item", nwiPrizeNameOf(wonId)),
			"name", nwiShown(step.what));
	} else if (step.kind == "thanks") {
		graf = nwiSayThanks();
	}

	// NOTHING LEFT. Everything has been announced and the thank-you has been
	// said, so the prizes above were the last of the work and the game closes.
	// Reached only by a run whose thank-you step could not close it -- see
	// below -- which is a game somebody finished by hand in between.
	if (graf == "") {
		nwiWrite("complete", NWI_COMPLETE_DONE);
		nwiAdvance("done");
		out.ok = true;
		out.note = "finished" + (paid > 0 ? ", " + paid + " prize(s) sent" : "");
		return out;
	}

	nwi_said line = nwiSayIn(nwiHomeChannel(), graf);
	// IT STOPS RATHER THAN SKIPPING. Nothing to say and a reason why means the
	// daily cap: marking the row announced would be recording that a room heard
	// something it did not, and coming back at it every thirty seconds would
	// spend the evening on a line KoL is refusing. A dry run fills the text and
	// prints it, so a rehearsal is not this case.
	if (count(line.text) == 0) {
		nwiWrite("complete", NWI_COMPLETE_STOPPED);
		out.why = (line.why == "" ? "nothing could be said" : line.why)
			+ " -- the run has stopped";
		return out;
	}

	// ONLY A ROW HAS A KEY. The thank-you is not a row and nwiNextStep() gives
	// it none, so without this the record grew an "announced:" line with an
	// empty key -- harmless, and exactly the kind of thing that is harmless
	// until something iterates the map expecting every key to name a winner or
	// a prize. What marks the thank-you as said is `thanked`, below.
	if (step.key != "") nwiSetAnnounced(step.key, true);
	if (step.kind == "thanks") {
		nwiWrite("thanked", "true");
		// THE GAME CLOSES WITH ITS LAST LINE rather than thirty seconds behind
		// it. Nothing about finishing waits on the thank-you being SAID -- the
		// page has the graf either way -- and a step whose only work was `done`
		// would be half a minute of a console sitting there doing nothing.
		nwiWrite("complete", NWI_COMPLETE_DONE);
		nwiAdvance("done");
	}
	nwiWrite("completeat", now.to_string());
	// PARKED, NOT HANDED BACK, for the reason nwiWinners() parks its line: a
	// send can take the response with it. See nwiMoveParked().
	nwiMoveParked(out, line);
	out.ok = true;
	int left = nwiCompleteLeft(nwiRead());
	out.note = (paid > 0 ? paid + " prize(s) sent, " : "")
		+ (step.kind == "thanks"
			? "thanked everybody -- game " + nwiGameId() + " closed"
			: left + " line(s) still to say");
	return out;
}
