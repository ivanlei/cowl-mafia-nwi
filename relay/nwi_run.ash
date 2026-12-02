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
	string list = "";
	foreach i, who in got.winners {
		item what = got.won[who.to_lower_case()].to_item();
		if (list != "") list = list + ", ";
		list = list + nwiShown(who) + " (" + nwiItemName(what) + ")";
	}
	// PARKED, NOT HANDED BACK: the sends below can take this response with
	// them and the announcement with it. See nwiMoveParked().
	nwiMoveParked(out, nwiSayIn(nwiHomeChannel(),
		nwiFill(nwiSayWinners(), "names", list)));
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
		nwi_sent sent = nwiSendPrize(who, got.won[who.to_lower_case()].to_item());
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
	nwi_sent sent = nwiSendPrize(player, got.won[key].to_item());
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
