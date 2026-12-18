// nwi_api.ash -- the one endpoint behind the console.
//
// Every button on the page is a GET to here with `do=<move>`, and every answer
// is the WHOLE state of the game plus what that move just did. One endpoint
// and one shape, so the page has one thing to render and cannot show a roster
// from one request beside a tally from another.
//
// THE PASSWORD HASH IS THE DOOR. KoLmafia serves anything in relay/ to
// anything that can reach the relay port, so a move that sends somebody's
// prize away has to prove it came from the page KoLmafia itself rendered.
// my_hash() is the same check every one of KoL's own forms makes.
//
// A STALE PAGE IS THE COMMON CASE, not an attack: the hash changes when the
// character logs in again, and a console left open over a login is a console
// whose buttons would otherwise fail silently. It is refused with a reason the
// page can show.

import <nwi_run.ash>
import <nwi_json.ash>
import <nwi_history.ash>

// --- Writing it out ----------------------------------------------------------

// --- The state ------------------------------------------------------------------

void nwiStateJson(buffer out) {
	string stage = nwiPhase();
	// READ ONCE AND HANDED DOWN, and this time all the way down.
	//
	// The tally, the shelf and the picks were taken from one read. Everything
	// else in this function was not: nwiPlayerCount(), nwiOpenSpots(),
	// nwiCloseAt(), nwiShelfReadAt(), nwiMissing(), nwiIdle(), nwiPrizeState()
	// and nwiWarningDue() each folded the game file again, and nwiWarningDue()
	// did it once per ladder rung on top -- about twenty folds for one answer,
	// from about twenty separate reads.
	//
	// Cheap on I/O, which is why nobody noticed: DataFileCache keys on path
	// plus mtime and printBytes updates the cache on append, so none of them
	// touched the disk. But the guarantee this comment claimed was not
	// delivered. The chatbot writes from KoLmafia's chat poller thread, which
	// is not under the monitor a relay script holds, so a PM really can land
	// between two of those reads -- and then the roster came from one moment
	// and the missing list from the next, which is exactly the thing the
	// sentence above promised could not happen.
	//
	// So the row-taking overloads the sentence appealed to have been written,
	// since for most of these they did not exist.
	string [string] rows = nwiRead();
	nwi_tally got = nwiTally(rows);
	nwi_prize [item] shelf = nwiShelf(rows);
	nwi_pick [string] picks = nwiPicks(rows);
	// The other game's picks, read from the same moment as everything else for
	// the reason above: one answer should describe one moment.
	nwi_list [string] lists = nwiLists(rows);
	// Which rows the host has already read out themselves, from the same read
	// as everything else for the reason above: the tick and the row it is on
	// have to come from one moment.
	boolean [string] told = nwiAnnounced(rows);

	out.append("\"phase\":" + nwiQuote(stage));
	out.append(",\"game\":" + nwiQuote(nwiGameId()));
	out.append(",\"dryRun\":" + (nwiDryRun() ? "true" : "false"));
	out.append(",\"shelfName\":" + nwiQuote(nwiShelfName()));
	out.append(",\"talkieFrequency\":" + nwiQuote(nwiTalkieFrequency()));
	out.append(",\"playIn\":" + nwiQuote(nwiPlayIn()));
	out.append(",\"autoClose\":" + (nwiAutoClose() ? "true" : "false"));
	out.append(",\"nickCommandOn\":" + (nwiNickCommandOn() ? "true" : "false"));
	out.append(",\"nickCommand\":" + nwiQuote(nwiNickCommand()));
	out.append(",\"shelfCommandOn\":" + (nwiShelfCommandOn() ? "true" : "false"));
	// THE ROTATION'S TWO SETTINGS, and how many turns the cycle has -- off the
	// cache only, because this runs on the console's three-second poll and
	// nwiProclaimTurnsCached() is the reader that cannot become a page fetch.
	// -1 means the cache is empty and the count is not known.
	out.append(",\"proclaimOn\":" + (nwiProclaimOn() ? "true" : "false"));
	out.append(",\"proclaimNone\":" + (nwiProclaimIncludesNone() ? "true" : "false"));
	out.append(",\"proclaimTurns\":" + nwiProclaimTurnsCached());
	out.append(",\"shelfCommand\":" + nwiQuote(nwiShelfCommand()));
	out.append(",\"announceEvery\":" + nwiAnnounceEvery());
	// A FIELD A CHANNEL rather than a list, so the page can draw a tick for
	// each one against a name it already knows, and an unticked channel is
	// `false` rather than an absence -- a missing key and a channel turned off
	// would otherwise draw the same and only one of them is a setting.
	//
	// `firstChannel`, not `first`: the roster below declares a `first` of its
	// own in this same function, and ASH treats a second declaration of a name
	// as an error rather than a shadow.
	out.append(",\"channels\":{");
	boolean firstChannel = true;
	foreach i, channel in nwiChannelOrder() {
		nwiComma(out, firstChannel);
		firstChannel = false;
		out.append(nwiQuote(channel) + ":" + (nwiChannelOn(channel) ? "true" : "false"));
	}
	out.append("}");
	out.append(",\"cap\":" + nwiPlayerCap());
	out.append(",\"signupMinutes\":" + nwiSignupMinutes());
	out.append(",\"typoMax\":" + nwiTypoMax());
	out.append(",\"nearCount\":" + nwiNearCount());
	// THE SETTING, NOT THE GAME. `mode` further down is the mode the running
	// game OPENED as, read off its record; this is what the next one would
	// open as, which is the only thing the settings radio can honestly show.
	// A host who switches it mid-game must see the running game unchanged and
	// the radio moved -- see nwiMode() in nwi_prefs.ash.
	out.append(",\"modePref\":" + nwiQuote(nwiMode()));
	out.append(",\"rollPause\":" + nwiRollPauseSeconds());
	out.append(",\"nudgeAfter\":" + nwiNudgeAfterMinutes());
	out.append(",\"players\":" + nwiPlayerCount(rows));
	out.append(",\"openSpots\":" + nwiOpenSpots(rows));
	out.append(",\"closeAt\":" + nwiCloseAt(rows));
	out.append(",\"now\":" + (now_to_int() / 1000));
	out.append(",\"warningDue\":" + nwiWarningDue(rows));
	out.append(",\"shelfRead\":" + nwiShelfReadAt(rows));
	// THE SCRIPTED FINISH, for the page's clock and its status line.
	//
	// `completeDue` IS A MOMENT AND NOT A COUNTDOWN, which is the same shape
	// `closeAt` above has and for the same reason: a number of seconds computed
	// here is already wrong by the time the page draws it, and a console in a
	// backgrounded tab polls about once a minute. Nought means the run has just
	// started and the first line goes at once.
	out.append(",\"completing\":" + (nwiCompleting(rows) ? "true" : "false"));
	out.append(",\"completeState\":" + nwiQuote(nwiCompleteState(rows)));
	out.append(",\"completeDue\":" + (nwiCompleteAt(rows) == 0
		? 0 : nwiCompleteAt(rows) + nwiCompleteGapSeconds()));
	// WHICH READ IS GOING, so the status line can name it rather than saying
	// "the script is finishing the game" over a run that is reading out four
	// collisions and will then hand the game back. Empty for a run started by
	// the Complete game button that no longer exists -- see NWI_SCOPE_ALL.
	out.append(",\"completeScope\":" + nwiQuote(nwiCompleteScope(rows)));
	// COUNTED IN THE SCOPE THAT IS RUNNING, for the same reason: a losers run
	// does not owe the room its winners.
	out.append(",\"completeLeft\":"
		+ nwiCompleteLeft(rows, nwiCompleteScope(rows)));
	out.append(",\"completeGap\":" + nwiCompleteGapSeconds());
	out.append(",\"sentToday\":" + nwiSentToday());
	// The page paces its own sending now, so it needs the gap.
	out.append(",\"sendGap\":" + nwiSendGapSeconds());
	out.append(",\"sendCap\":" + nwiDailySendCap());

	// CHANNEL LINES THE CHATBOT COULD NOT SAY, for the page to say now. They
	// travel on every answer, not just a move's, because the move that built
	// them was made by the chatbot and no answer belongs to it -- see
	// nwiParked() in nwi_game.ash. Each carries its id, because the page
	// reports back which ones it took and that is how they get cleared.
	//
	// Separate from "did.say" on purpose. That list is what THIS move wants
	// said; this one is a backlog that outlived whatever made it.
	out.append(",\"parked\":[");
	boolean firstPark = true;
	foreach n, graf in nwiParked(rows) {
		nwiComma(out, firstPark);
		firstPark = false;
		out.append("{\"n\":" + n + ",\"graf\":" + nwiQuote(graf) + "}");
	}
	out.append("]");

	// THE ROSTER, with each player's pick beside them, which is the thing the
	// host is actually watching: who is still to choose.
	//
	// AND WHAT EACH OF THEM WROTE. There is no keyword for a signup or for a
	// pick, so the script enters whoever PMs and tries to read whatever they
	// say -- and the host is the one who decides whether a message was either
	// of those things. They can only decide it if they can see it, so every
	// player's own words go out here, the signup in `said` and anything the
	// matcher could not read in `pick` with `held` set.
	// WHO WAS TURNED AWAY. nwi_bot.ash writes one of these when the cap is
	// full, and says nothing to the player because how that is put is the
	// host's to decide -- which they can only do if they are told it happened.
	// The row was written and read by nothing at all until now.
	out.append(",\"turnedAway\":[");
	boolean firstAway = true;
	foreach key, value in rows {
		if (!key.starts_with("turnedaway:")) continue;
		nwiComma(out, firstAway);
		firstAway = false;
		out.append(nwiQuote(value));
	}
	out.append("]");

	// EVERYBODY WINS IT, which is the whole of what its stage draws from.
	//
	// ONE BLOCK RATHER THAN FIELDS SCATTERED THROUGH THE STATE, and absent
	// from a Nobody Wants It answer altogether: the console asks for this
	// every three seconds, and walking a ranked round's choices for a game
	// that has none would be work for nothing on every poll of every game
	// this script has ever run.
	out.append(",\"mode\":" + nwiQuote(nwiEwi(rows) ? "ewi" : "nwi"));
	if (nwiEwi(rows)) {
		nwi_roll pending = nwiEwiPending(rows);
		boolean [string] playing = nwiEwiPlaying(rows);
		// READ ONCE, HERE. Everything below used to rebuild these per prize
		// and per name -- see "The same answers, from pieces already in hand"
		// in nwi_ewi.ash for what that cost on a forty-prize shelf.
		nwi_player [string] roster = nwiPlayers(rows);
		int [int] leftovers = nwiEwiLeftovers(rows);
		string [string] choices = nwiEwiChoices(rows, nwiEwiRound(rows));
		out.append(",\"ewi\":{");
		out.append("\"round\":" + nwiEwiRound(rows));
		out.append(",\"nextRound\":" + nwiEwiNextRound(rows));
		// WHETHER THIS ROUND IS STILL BEING GIVEN OUT, which the page cannot
		// work out from nextRound: that is the first round AFTER this one
		// with anything in it, and it says nothing about whether this one is
		// finished. Without this the console drew "Begin round N+1" for the
		// whole of round N, directly above the per-prize rows that were the
		// actual next step, and every press of it answered "round N still has
		// prizes to give out" -- the one failure this file's own header
		// promises not to ship.
		out.append(",\"roundLive\":"
			+ (count(choices) > 0 ? "true" : "false"));
		out.append(",\"final\":" + (nwiEwiFinal(rows) ? "true" : "false"));
		out.append(",\"playing\":" + count(playing));
		out.append(",\"leftovers\":" + count(leftovers));
		out.append(",\"enough\":"
			+ (count(leftovers) >= count(playing) ? "true" : "false"));
		// THE ROLL ON THE TABLE. `due` is a moment and not a countdown, which
		// is the shape `closeAt` and `completeDue` already have and for their
		// reason: seconds computed here are wrong by the time the page draws
		// them, and a backgrounded tab polls about once a minute.
		out.append(",\"rollItem\":" + (pending.what == 0
			? "\"\"" : nwiQuote(nwiPrizeNameOf(pending.what))));
		out.append(",\"rollDue\":" + (pending.what == 0
			? 0 : pending.at + nwiRollPauseSeconds()));
		out.append(",\"rollNames\":[");
		boolean firstRoll = true;
		foreach i, key in nwiRollPlayers(pending) {
			nwiComma(out, firstRoll);
			firstRoll = false;
			out.append(nwiQuote(nwiShown(nwiEwiNameIn(roster, key))));
		}
		out.append("]");
		// WHAT IS IN PLAY RIGHT NOW, each prize with who is on it -- which is
		// the row the host presses. A ranked round offers that round's
		// choices; the final round offers everything left, because by then
		// every list is used up and the contenders are everybody.
		out.append(",\"inPlay\":[");
		boolean firstPlay = true;
		int [int] offering;
		// if/else where a ternary would do, and only because these two lines
		// read better apart than joined. A ternary over two identical map
		// types does compile -- measured 2026-12-13, after three comments in
		// this branch claimed otherwise.
		if (nwiEwiFinal(rows)) offering = leftovers;
		else offering = nwiEwiItemsIn(choices);
		// ORDER UNCHANGED. `offering` is still walked rather than `choices`
		// directly, because a map keyed by item id as a STRING iterates
		// lexicographically -- "10" before "9" -- and the host should not
		// watch the prize rows reshuffle for no reason.
		boolean ewiFinal = nwiEwiFinal(rows);
		foreach i, id in offering {
			string [int] contenders;
			// THE FINAL ROUND'S CONTENDERS ARE EVERYBODY STILL PLAYING, and
			// `leftovers` is already shelf-minus-won, so every id here is
			// unwon by construction. A ranked round's come straight out of
			// the hoisted choices.
			if (ewiFinal) {
				int n = 0;
				foreach key in playing {
					contenders[n] = key;
					n = n + 1;
				}
			} else {
				contenders = nwiEwiClaimantsIn(choices, id);
			}
			if (count(contenders) == 0) continue;
			nwiComma(out, firstPlay);
			firstPlay = false;
			out.append("{\"id\":" + id);
			out.append(",\"item\":" + nwiQuote(nwiPrizeNameOf(id)));
			out.append(",\"who\":[");
			boolean firstWho = true;
			foreach j, key in contenders {
				nwiComma(out, firstWho);
				firstWho = false;
				out.append(nwiQuote(nwiShown(nwiEwiNameIn(roster, key))));
			}
			out.append("]}");
		}
		out.append("]");
		// AND WHO HAS WON WHAT SO FAR, which is the tally this game has
		// instead of nwiTally() -- read back off the record, since a die roll
		// cannot be recomputed. `sent` so the row can keep its own Send
		// button when a kmail was refused.
		out.append(",\"won\":[");
		boolean firstWon = true;
		foreach id, won in nwiEwiWon(rows) {
			nwiComma(out, firstWon);
			firstWon = false;
			string name = nwiEwiNameIn(roster, won.player);
			out.append("{\"id\":" + id);
			out.append(",\"item\":" + nwiQuote(nwiPrizeNameOf(id)));
			out.append(",\"name\":" + nwiQuote(name));
			out.append(",\"shown\":" + nwiQuote(nwiShown(name)));
			out.append(",\"round\":" + won.round);
			out.append(",\"how\":" + nwiQuote(won.how));
			// THE WHOLE ROW, as the other game's winners carry it, and for
			// the reason given beside those: the row's first field is the
			// state and the last is the reason a kmail was refused. A
			// boolean here threw all of that away -- a send refused because
			// the host had taken the item back out of the Display Case, which
			// is the commonest failure of a prize night, showed as a bare
			// Send button and a red line in the Results box that the next
			// three-second poll ate. A dry run read "not sent" for every
			// winner, and a stack of thirty read "sent".
			out.append(",\"sent\":" + nwiQuote(nwiPrizeStateIn(rows, name)));
			out.append("}");
		}
		out.append("]");
		out.append("}");
	}

	out.append(",\"roster\":[");
	boolean first = true;
	foreach key, who in nwiPlayers(rows) {
		nwiComma(out, first);
		first = false;
		out.append("{\"name\":" + nwiQuote(who.name));
		out.append(",\"state\":" + nwiQuote(who.state));
		// What the host calls them, which is what every line says. Empty when
		// there is none, so the page draws an empty box rather than the name
		// again -- a box already holding the name reads as a nickname somebody
		// set, and clearing it would then look like an edit.
		out.append(",\"nick\":" + nwiQuote(nwiNickname(who.name)));
		out.append(",\"said\":" + nwiQuote(who.said));
		// THE SAME COLUMN CARRIES EITHER GAME'S CHOICE. In Nobody Wants It it
		// is one prize; in Everybody Wins It it is their ranking, in order,
		// comma-joined -- which is what the host is watching for in both, and
		// which is why the page needed no second column for it. `held` means
		// the same thing in both: these are their own words, unread.
		if (nwiEwi(rows)) {
			if (lists contains key) {
				nwi_list list = lists[key];
				int [int] ids = nwiListItems(list);
				// THE SHARED RENDERER, so the column, the echo and the
				// sentence that says an old list still stands cannot read
				// a ranking back in three different ways -- and so this
				// one says "item #12404" rather than "none" for a prize
				// newer than the KoLmafia reading it.
				string named = nwiEwiListNames(list);
				out.append(",\"held\":" + (count(ids) == 0 ? "true" : "false"));
				out.append(",\"pick\":" + nwiQuote(count(ids) == 0
					? list.said : named));
			} else {
				out.append(",\"held\":false,\"pick\":\"\"");
			}
		} else if (picks contains key) {
			nwi_pick pick = picks[key];
			out.append(",\"held\":" + (pick.item < 1 ? "true" : "false"));
			out.append(",\"pick\":" + nwiQuote(pick.item < 1
				? pick.said : nwiItemName(pick.item.to_item())));
		} else {
			out.append(",\"held\":false,\"pick\":\"\"");
		}
		out.append("}");
	}
	out.append("]");

	// The shelf, each prize with whoever is on it, so a host can see at a
	// glance which ones are going to be fought over.
	// THE PRIZES NOBODY COULD BE SENT, named on the page rather than only in
	// the refusal nwiPicksOpen() gives. A host who has to go and take an item
	// out of their Display Case should learn that while they are still
	// stocking it, not from a button that will not work.
	out.append(",\"unmailable\":[");
	boolean firstBad = true;
	foreach i, name in nwiUnmailable(rows) {
		nwiComma(out, firstBad);
		firstBad = false;
		out.append(nwiQuote(name));
	}
	out.append("]");

	// WHAT THE HOST HAS SET EACH PRIZE UP AS, so the shelf row can draw its
	// control already holding the answer. Read once for the whole list.
	nwi_extra [int] extras = nwiExtras(rows);

	out.append(",\"shelf\":[");
	first = true;
	foreach what, prize in shelf {
		nwiComma(out, first);
		first = false;
		string id = what.to_int().to_string();
		out.append("{\"name\":" + nwiQuote(nwiItemName(what)));
		// THE ID AS WELL AS THE NAME. The row's control hands it straight back
		// as `do=extra&arg=`, and a prize addressed by name would have to be
		// matched again at the other end -- the same reason a winner's row
		// carries KoL's name beside the one the host reads.
		out.append(",\"id\":" + what.to_int());
		out.append(",\"count\":" + prize.count);
		out.append(",\"who\":" + nwiQuote(got.pickedBy contains id ? got.pickedBy[id] : ""));
		int prizeId = what.to_int();
		string kind = (extras contains prizeId) ? extras[prizeId].kind : "normal";
		out.append(",\"kind\":" + nwiQuote(kind));
		out.append(",\"extras\":[");
		boolean firstExtra = true;
		if (extras contains prizeId) {
			foreach n, part in extras[prizeId].items {
				nwiComma(out, firstExtra);
				firstExtra = false;
				out.append("{\"id\":" + part.id);
				out.append(",\"name\":" + nwiQuote(nwiPrizeNameOf(part.id)));
				out.append(",\"many\":" + part.many + "}");
			}
		}
		out.append("]}");
	}
	out.append("]");

	// PROMISED ACROSS THE WHOLE SHELF AGAINST WHAT IS HELD, which is the one
	// thing about mystery and bonus prizes that cannot be refused one row at a
	// time: the same bonus item on three prizes is three winners expecting it.
	// See nwiExtraPromised() in nwi_shelf.ash.
	out.append(",\"owing\":[");
	boolean firstOwed = true;
	foreach owedId, promised in nwiExtraPromised(shelf, extras) {
		item owedWhat = owedId.to_item();
		int held = owedWhat == $item[none] ? 0 : item_amount(owedWhat);
		if (held >= promised) continue;
		nwiComma(out, firstOwed);
		firstOwed = false;
		out.append("{\"name\":" + nwiQuote(nwiPrizeNameOf(owedId)));
		out.append(",\"promised\":" + promised);
		out.append(",\"have\":" + held + "}");
	}
	out.append("]");

	// THE COLLISIONS, grouped. This is the one thing here that is not
	// bookkeeping: it is what the host's story is made of, one paragraph per
	// group who went for the same thing.
	out.append(",\"contested\":[");
	first = true;
	foreach i, id in got.contested {
		nwiComma(out, first);
		first = false;
		out.append("{\"item\":" + nwiQuote(nwiPrizeNameOf(id.to_int())));
		// BOTH NAMES. `who` is KoL's, which is what anything acting on a
		// player needs; `shown` is what the host calls them, which is what the
		// page prints and what the copy button puts on the clipboard.
		out.append(",\"who\":" + nwiQuote(got.pickedBy[id]));
		out.append(",\"shown\":" + nwiQuote(nwiShownJoined(got.pickedBy[id])));
		// ITS OWN KEY, AND THE PAGE HANDS THIS BACK UNTOUCHED. A key built at
		// both ends is two spellings of one thing, and this one decides whether
		// somebody gets announced. See nwiAnnouncedKey() in nwi_game.ash.
		string cKey = nwiAnnouncedKey("c", id);
		out.append(",\"key\":" + nwiQuote(cKey));
		out.append(",\"announced\":" + (told contains cKey ? "true" : "false") + "}");
	}
	out.append("]");

	out.append(",\"winners\":[");
	first = true;
	foreach i, who in got.winners {
		nwiComma(out, first);
		first = false;
		// `name` IS KoL'S AND MUST STAY SO: the row's Send button hands it
		// straight back as `do=send&arg=`, and a prize addressed to a nickname
		// would go to nobody. `shown` is for reading.
		out.append("{\"name\":" + nwiQuote(who));
		out.append(",\"shown\":" + nwiQuote(nwiShown(who)));
		out.append(",\"item\":"
			+ nwiQuote(nwiPrizeNameOf(got.won[who.to_lower_case()])));
		// THE WHOLE ROW, as it always was -- the page reads the state off the
		// front of it. It carries the reason a send failed now, which is the
		// thing the host could not see: see nwiSentRow() and sentWhy() in
		// nwi_common.js.
		out.append(",\"sent\":" + nwiQuote(nwiPrizeStateIn(rows, who)));
		// `wKey` and `cKey` rather than `key` twice. Whether ASH scopes a
		// declaration to a foreach body is not something this file has
		// measured, and it is not worth finding out here: the note on
		// `firstChannel` at the top records that a second declaration of a name
		// in this function is an error rather than a shadow, so the two loops
		// are named apart and the question does not arise.
		string wKey = nwiAnnouncedKey("w", who);
		out.append(",\"key\":" + nwiQuote(wKey));
		out.append(",\"announced\":" + (told contains wKey ? "true" : "false") + "}");
	}
	out.append("]");

	out.append(",\"missing\":[");
	first = true;
	foreach i, name in nwiMissing(rows) {
		nwiComma(out, first);
		first = false;
		out.append(nwiQuote(name));
	}
	out.append("]");

	// THE SHORTER LIST, and the one the nudge and the kick actually act on:
	// whoever has also been quiet for nwiNudgeAfterMinutes(). The page draws
	// both, because "6 still to pick, 2 quiet for 10 minutes" is the sentence
	// a host decides on and either number alone is not.
	out.append(",\"idle\":[");
	first = true;
	foreach i, name in nwiIdle(rows) {
		nwiComma(out, first);
		first = false;
		out.append(nwiQuote(name));
	}
	out.append("]");
}

void nwiMoveJson(buffer out, nwi_move move) {
	out.append(",\"did\":{\"ok\":" + (move.ok ? "true" : "false"));
	out.append(",\"why\":" + nwiQuote(move.why));
	out.append(",\"note\":" + nwiQuote(move.note));
	out.append(",\"said\":[");
	boolean first = true;
	foreach i, line in move.said {
		nwiComma(out, first);
		first = false;
		out.append(nwiQuote(line));
	}
	// The channel lines the page has to say itself. Separate from `said`
	// because one list is a record of what happened and the other is work to
	// do, and drawing them the same would tell a host something went out when
	// it has not yet.
	out.append("],\"say\":[");
	boolean firstSay = true;
	foreach i, line in move.say {
		nwiComma(out, firstSay);
		firstSay = false;
		out.append(nwiQuote(line));
	}
	out.append("]}");
}

// WHAT THE HOST HOLDS, for the box that names a mystery's replacement or a
// bonus's extras.
//
// THE INVENTORY AND NOWHERE ELSE. COwliCK, 2026-12-09, asked for exactly that
// -- not the closet, not the Display Case -- and it is also what keeps the
// send simple: an extra is in the inventory when the prize goes out or it is
// not, with nothing to take out of anywhere first.
//
// UNGIFTABLE ITEMS ARE LISTED AND FLAGGED RATHER THAN DROPPED HERE, which
// looks like the wrong way round. The page does not offer them -- "can we
// filter this out of the drop downs since it will just cause problems to
// suggest it" (COwliCK, 2026-12-09) -- but it has to know they exist, so that
// typing the name of something the host can see in their own inventory is
// answered with "KoL will not mail that" instead of "nothing you hold
// matches". ar_care_items.ash learned that distinction the expensive way, on
// a Display Case where 262 of 879 things could not be gifted.
//
// NOT PART OF THE STATE. The state goes out every three seconds and this is a
// thousand-odd items; it is asked for once, when the shelf first draws.
string nwiItemsJSON() {
	buffer out;
	out.append("{\"ok\":true,\"held\":[");
	boolean first = true;
	foreach it, n in get_inventory() {
		if (n < 1) continue;
		nwiComma(out, first);
		first = false;
		out.append("{\"id\":" + it.to_int());
		out.append(",\"name\":" + nwiQuote(nwiItemName(it)));
		out.append(",\"have\":" + n);
		out.append(",\"gift\":" + (it.is_giftable() ? "true" : "false") + "}");
	}
	out.append("]}");
	return out.to_string();
}

void nwiRefuse(string why) {
	buffer out;
	out.append("{\"ok\":false,\"error\":" + nwiQuote(why) + "}");
	write(out.to_string());
}

void main() {
	if (form_field("pwd") != my_hash()) {
		// Not an attack, usually: the hash changes when the character logs in
		// again, so this is a console left open across a login. The page says
		// to reload rather than failing silently.
		nwiRefuse("This page is out of date -- reload it.");
		return;
	}

	string what = form_field("do");

	// HISTORY IS ITS OWN ANSWER AND NOT PART OF THE STATE. Everything below
	// returns the whole game plus what a move just did, and the page asks for
	// that every three seconds. This opens every game file on disk, so it
	// rides with nothing: it is asked for when the host opens the section and
	// not again until they ask. Written before the hash check? No -- after it,
	// with everything else. It is the host's own history.
	if (what == "history") {
		write(nwiHistoryJSON());
		return;
	}

	// THE SUGGESTION LIST FOR A MYSTERY OR A BONUS, and it rides with nothing
	// for the reason history does: the state goes out every three seconds and
	// this is a thousand-odd items. Asked for once, when the shelf first
	// draws, and not again.
	if (what == "items") {
		write(nwiItemsJSON());
		return;
	}
	boolean moved = false;
	nwi_move move;

	switch (what) {
	case "": break;                       // a plain poll
	case "open":
		string mins = form_field("arg");
		move = nwiOpen(mins.is_integer() ? mins.to_int() : nwiSignupMinutes());
		moved = true;
		break;
	case "warn":
		int due = nwiWarningDue();
		if (due == 0) {
			move.why = "no warning is due yet";
		} else {
			move = nwiWarn(due);
		}
		moved = true;
		break;
	case "close": move = nwiClose(); moved = true; break;
	case "roster": move = nwiRoster(); moved = true; break;
	case "shelf": move = nwiShelfRead(); moved = true; break;
	case "picks": move = nwiPicksOpen(); moved = true; break;
	case "nudge": move = nwiNudge(); moved = true; break;
	// One name, from the roster row's own button. `arg` rather than a list:
	// there is no "remove these four", for the same reason there is no "send
	// them all" -- a loop acting on the wrong list is not a thing an apology
	// fixes.
	case "remove": move = nwiRemovePlayer(form_field("arg")); moved = true; break;
	// The roster row's "in game" tick, both ways. `value` rather than two move
	// names so the page sends what the box now reads instead of working out
	// which way it went.
	case "ingame":
		move = nwiSetInGame(form_field("arg"), form_field("value") == "true");
		moved = true;
		break;
	// `nickFor` and `nickTo` rather than `name` and `value`: an ASH switch is
	// ONE scope, `case "set"` below already declares both, and a second
	// declaration of a name is an error rather than a shadow.
	case "nick":
		string nickFor = form_field("arg");
		string nickTo = form_field("value");
		nwiSetNickname(nickFor, nickTo);
		move.ok = true;
		move.note = nickTo == ""
			? nickFor + " goes back to their own name"
			: nickFor + " is \"" + nickTo + "\" from now on";
		moved = true;
		break;
	case "kick": move = nwiKickIdle(); moved = true; break;
	// A NAME THE HOST TYPED, which is the only name in a game that did not
	// arrive from KoL on a message -- so nwiAddPlayer() is the one move that
	// has to ask KoL whether the player exists.
	case "add": move = nwiAddPlayer(form_field("arg")); moved = true; break;
	// The tick on a winner's row and on a contested prize's row: `arg` is the
	// key that row was handed in the state, `value` what the box now reads.
	case "announced":
		move = nwiMarkAnnounced(form_field("arg"), form_field("value") == "true");
		moved = true;
		break;
	// What a prize really is: `arg` the shelf item's id, `value` the row.
	// Refused rather than saved when it is a mystery or a bonus with nothing
	// in it -- see nwiSetExtra() and nwiExtraRefusal().
	case "extra":
		move = nwiSetExtra(form_field("arg"), form_field("value"));
		moved = true;
		break;
	case "tally": move = nwiTallyUp(); moved = true; break;
	case "winners": move = nwiWinners(); moved = true; break;
	case "send": move = nwiSendOne(form_field("arg")); moved = true; break;
	case "finish": move = nwiFinish(); moved = true; break;
	// EVERYBODY WINS IT. One press a round and one a prize -- see the header
	// of the section these live in, in nwi_run.ash -- plus `ewireveal`, which
	// is the page asking for the die now the pause is up. The reveal is
	// refused unless it really is due, exactly as `completestep` is, so two
	// consoles open on one game cannot roll the same prize twice.
	case "ewiround": move = nwiEwiBeginRound(); moved = true; break;
	case "ewiaward": move = nwiEwiAward(form_field("arg")); moved = true; break;
	case "ewiroll": move = nwiEwiRollFor(form_field("arg")); moved = true; break;
	case "ewireveal": move = nwiEwiReveal(); moved = true; break;
	case "ewifinal": move = nwiEwiFinalRound(); moved = true; break;
	case "ewiunwin": move = nwiEwiUnwin(form_field("arg")); moved = true; break;
	// THE SCRIPTED READS. `complete` is gone with the button that sent it: one
	// press that read the losers out, then the winners, then thanked the room
	// was the thing a host could not tell apart from the bulk read beside it.
	// These two start a read and say which half it is reading; see the scope
	// constants in nwi_game.ash.
	//
	// `completestep` is the page asking for the next line now one is due, and
	// `completestop` takes it back. Both are scope-blind on purpose -- they
	// drive whichever read is going, off the record -- which is why Stop works
	// for either without knowing there are two. The step is refused unless a
	// line really is due, off the record's own timestamp (see
	// nwiCompleteStep()), so two consoles open on one game cannot say two lines
	// at once.
	case "readlosers": move = nwiReadLosers(); moved = true; break;
	case "readwinners": move = nwiReadWinners(); moved = true; break;
	case "completestep": move = nwiCompleteStep(); moved = true; break;
	case "completestop": move = nwiCompleteStop(); moved = true; break;
	// What the console says it managed to say, so the day's tally counts what
	// happened rather than what was attempted. See nwiCounted().
	case "sent":
		string howMany = form_field("arg");
		int lines = howMany.is_integer() ? howMany.to_int() : 0;
		nwiCounted(lines);
		// AND WHICH PARKED LINES IT TOOK, as the highest id it pulled off its
		// queue. Cleared whether or not KoL accepted them: the page shows a
		// refusal, and a line KoL is refusing must not go back at it on every
		// poll for the rest of the game. See nwiUnparkUpto().
		//
		// -1, not 0, for "none": 0 is a real parked id.
		string took = form_field("value");
		int highest = took.is_integer() ? took.to_int() : -1;
		if (highest >= 0) nwiUnparkUpto(highest);
		move.ok = true;
		move.note = lines + (lines == 1 ? " line said" : " lines said");
		moved = true;
		break;
	case "abort":
		nwiAbandon();
		move.ok = true;
		move.note = "game abandoned";
		moved = true;
		break;
	case "set":
		// The settings the host changes often, from the page rather than the
		// gCLI. Only these: anything else is `set` in the gCLI, where a
		// mistake is visible.
		string name = form_field("arg");
		string value = form_field("value");
		if (name == "nwiMode" || name == "nwiRollPauseSeconds"
			|| name == "nwiCompleteGapSeconds"
			|| name == "nwiDryRun" || name == "nwiShelfName" || name == "nwiPlayerCap"
			|| name == "nwiSayInTalkie" || name == "nwiSayInGames"
			|| name == "nwiSayInClan" || name == "nwiTalkieFrequency"
			|| name == "nwiPlayIn" || name == "nwiAutoClose"
			|| name == "nwiAnnounceEvery" || name == "nwiSignupMinutes"
			|| name == "nwiNudgeAfterMinutes" || name == "nwiTypoMax"
			|| name == "nwiNearCount" || name == "nwiNickCommandOn"
			|| name == "nwiShelfCommandOn"
			|| name == "nwiProclaimRotate" || name == "nwiProclaimNone") {
			set_property(name, value);
			move.ok = true;
			move.note = name + " = " + value;
		} else {
			move.why = "not a setting this page may change";
		}
		moved = true;
		break;
	default:
		nwiRefuse("don't know how to \"" + what + "\"");
		return;
	}

	buffer out;
	out.append("{\"ok\":true,");
	nwiStateJson(out);
	if (moved) nwiMoveJson(out, move);
	out.append("}");
	write(out.to_string());
}
