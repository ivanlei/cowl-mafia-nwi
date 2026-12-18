#!/usr/bin/env node
// tests/nwi_relay.test.js -- the console's own rules, the ones that are
// decisions rather than drawing.
//
// Run: node tests/nwi_relay.test.js
//
// WHAT IT IS FOR. Most of nwi_relay.js puts text into elements, which a test
// can only restate. What it is worth pinning is the part that is a decision:
// WHICH MOVES A STAGE OFFERS. The buttons are the stage machine as the host
// meets it, and getting the table wrong does not look wrong -- it looks like a
// page with a button missing, or with one that the server will refuse.
//
// Two rules the table has to keep, and both of them failed in a hand-written
// version of this before it was a table:
//
//   every stage has exactly one way out, drawn apart from the moves inside it,
//   because "Close signups" and "Nudge" are not the same kind of thing and a
//   row of identical buttons is how the wrong one gets pressed;
//
//   the way out of every stage is the stage that comes next, in the server's
//   own order -- a button that offers a move nwiCanAdvance() will refuse is a
//   button that does nothing and says nothing.

const assert = require('assert');
const nwi = require('../relay/nwi_relay.js');
// For its heading only. The headings rule below is a house rule about every
// bar and heading a host reads, not about this file's own strings, so it has
// to reach the history page's one too -- it was TITLES.history until that
// section became its own page.
const hist = require('../relay/nwi_history.js');

let bad = 0;
const check = (label, got, want) => {
	try {
		assert.deepStrictEqual(got, want);
		console.log(`ok    ${label}`);
	} catch (e) {
		bad++;
		console.log(`FAIL  ${label}: want ${JSON.stringify(want)}, got ${JSON.stringify(got)}`);
	}
};

// The server's order, from NWI_STAGES in relay/nwi_game.ash. Written out here
// rather than read, so that the two having drifted apart is what fails.
const ORDER = ['idle', 'signups', 'closed', 'shelf', 'picks', 'tally', 'prizes', 'done'];

check('every stage the server has is drawable',
	ORDER.every((s) => Object.prototype.hasOwnProperty.call(nwi.STAGES, s)), true);
check('and nothing else is', Object.keys(nwi.STAGES).sort(), ORDER.slice().sort());

// --- One way out, and it is the next stage ---------------------------------

// THE TWO STAGES WITH NO WAY OUT, named before the loop so that an `out`
// growing back on one of them fails here. Reading the winners out closes the
// game itself, so the row of reads IS the way out of both -- and a read
// pressed in the tally moves the game on to `prizes` without a button. What
// used to sit here was "Finish the game", a silent close that claimed the job
// the reads now do; see the note on STAGES.tally.
const NO_WAY_OUT = ['tally', 'prizes'];
NO_WAY_OUT.forEach((stage) => {
	check(`${stage} has no way out of its own`, nwi.STAGES[stage].out, null);
});

ORDER.forEach((stage, i) => {
	const s = nwi.STAGES[stage];
	check(`${stage} has a way out`, !!s.out, NO_WAY_OUT.indexOf(stage) === -1);
	if (!s.out) return;
	const next = ORDER[i + 1];
	if (stage === 'done' || stage === 'idle') {
		// The two ends of the machine both lead to a new game, which is the
		// one transition that is not a step along the line.
		check(`${stage} leads to a new game`, s.out.to, 'open');
		check(`${stage} says how long signups will run for`, s.out.shows, 'minutes');
		return;
	}
	// The move's name is the stage it reaches, except where the server spells
	// it differently: closing the picks is `tally`. The two reading stages are
	// not in here at all -- see NO_WAY_OUT above.
	const expect = { closed: 'shelf', shelf: 'picks', picks: 'tally',
		signups: 'close' };
	check(`${stage} leads on to ${next}`, s.out.to, expect[stage]);
});

// --- A move inside a stage is never the way out -----------------------------
//
// Refreshing the shelf and reading the roster again are things done WITHIN a
// stage; if one of them ever became the stage's `out` the game would advance
// on a press that was meant to repeat something.

// WHICH STAGES HAVE MOVES INSIDE THEM, pinned first -- because the loop below
// is vacuous for the ones that do not, and four of the eight do not. Without
// this, emptying a moves array would turn its check into a check of nothing
// and the suite would stay green.
check('the stages with moves inside them',
	ORDER.filter((s) => nwi.STAGES[s].moves.length > 0),
	['signups', 'shelf', 'picks', 'tally', 'prizes']);

ORDER.forEach((stage) => {
	const s = nwi.STAGES[stage];
	const inside = s.moves.map((m) => m.to);
	check(`${stage}'s way out is not also one of its moves`,
		inside.indexOf(s.out ? s.out.to : null), -1);
});

// The one move that is dangerous enough to be drawn differently.
check('kicking is marked careful',
	nwi.STAGES.picks.moves.find((m) => m.to === 'kick').warn, true);
check('and nothing else is',
	nwi.STAGES.picks.moves.filter((m) => m.warn).length, 1);

// An unknown stage does not blank the page: a console open across an update
// may see a stage this copy has never heard of.
check('an unknown stage falls back', nwi.stageOf('nonsense'), nwi.STAGES.idle);

// --- Where a name can be taken off ------------------------------------------
//
// The roster's Remove button, and the same rule as the stage table above: it
// must not offer a move the server would refuse, because a button that does
// nothing and says nothing is worse than no button. nwiRemovePlayer in
// nwi_run.ash allows signups, closed, shelf and picks, and this is the copy of
// that list the page draws from.

check('every stage a name can be taken off in is a real stage',
	nwi.REMOVABLE.every((s) => ORDER.indexOf(s) !== -1), true);

// REMOVAL STOPS WHERE THE PRIZES START. Past the tally the game is worked out,
// and taking a player off then would move somebody else's result -- an item
// two people wanted becomes an item one person wanted, and a player who lost
// has quietly won.
['tally', 'prizes', 'done'].forEach((stage) => {
	check(`nobody is removed in ${stage}`, nwi.canRemove(stage), false);
});

// And not before a game: there is nobody to remove, and the roster is not
// drawn at all.
check('nor with no game running', nwi.canRemove('idle'), false);

check('but during signups, which is the point', nwi.canRemove('signups'), true);
// The one that is easy to leave out, and the one that matters nearly as much:
// the host reads the roster aloud after signups close, which is exactly when a
// name they did not expect is noticed.
check('and while the roster is being read out', nwi.canRemove('closed'), true);

check('an unknown stage offers nothing', nwi.canRemove('nonsense'), false);

// --- The three ways of reading the result out --------------------------------
//
// WHAT THIS REPLACED. `prizes` offered four presses, two of which read the
// winners out, and the only way to read the losers was a button called
// "Complete game" -- so the thing a host could not do was tell them apart.
// COwliCK, 2026-12-18: "it's confusing what to push."
//
// SO WHAT IS PINNED IS THAT THEY ARE DISTINGUISHABLE. Three reads, the same
// three in both stages the server takes them from, each naming what it says to
// the room, and no two labels alike. A label is the whole of what a host has to
// go on, and a wrong one does not look wrong -- it looks like a button.

check('three ways to read the result out', nwi.READS.length, 3);
check('and they are the moves the server takes',
	nwi.READS.map((m) => m.to), ['readlosers', 'readwinners', 'winners']);

check('the tally offers all three', nwi.STAGES.tally.moves, nwi.READS);
check('and so does sending prizes', nwi.STAGES.prizes.moves, nwi.READS);
check('and nowhere else does',
	ORDER.filter((s) => nwi.STAGES[s].moves === nwi.READS), ['tally', 'prizes']);

// NO TWO OF THEM SAY THE SAME THING, which is the entire point of the change.
check('every label is different',
	new Set(nwi.READS.map((m) => m.label)).size, 3);
check('and each says what it reads out', nwi.READS.map((m) => m.label),
	['Read Losers', 'Winners & Send (SLOW)', 'Winners & Send (FAST)']);

// AND THE TWO THAT HAND PRIZES OVER SAY SO. COwliCK, 2026-12-18: the winners
// reads send the prizes as well, and a host has to be able to see which presses
// move items out of the Display Case. Read Losers says no such thing because
// it sends no such thing.
check('the sending reads say Send',
	nwi.READS.filter((m) => /Send/.test(m.label)).map((m) => m.to),
	['readwinners', 'winners']);

// WHICH LIST EACH IS ABOUT, since the label carries that count and drawMoves()
// hides a read with nothing to say. Both winner reads count the winners; only
// FAST is drawn with none left, because it is also how leftover prizes go out.
check('the losers read counts the collisions', nwi.READS[0].counts, 'losers');
check('both winner reads count the winners',
	[nwi.READS[1].counts, nwi.READS[2].counts], ['winners', 'winners']);
check('only FAST survives an empty list',
	nwi.READS.filter((m) => m.needs === 'anyWinner').map((m) => m.to),
	['winners']);

// AND NONE OF THEM ASKS. The question used to be on Complete game, which was
// one press that read everything out and closed the game; each of these says
// one thing and the host can see which. What asks now is Abort Game, and it
// asks about the people rather than the game -- see prizesOwed().
check('no read asks before it runs',
	ORDER.reduce((n, s) => n + nwi.STAGES[s].moves.filter((m) => m.confirm).length, 0),
	0);

// --- The counts the labels carry ---------------------------------------------
//
// A READ'S LABEL IS ITS COUNT, and the count is the host's answer to "have I
// done this already". It is counted on the page off the rows in the two result
// boxes, and the server counts the same two lists the same way
// (nwiCompleteLeft, through nwiScopeSays) -- so what is pinned here is the
// page's half of a number that exists twice.

const counted = { contested: [{ announced: false }, { announced: true }],
	winners: [{ announced: false }, { announced: false }, { announced: true }] };

check('unread collisions are counted', nwi.stillToRead(counted, 'losers'), 1);
check('and unread winners', nwi.stillToRead(counted, 'winners'), 2);
// A TICKED ROW IS A ROW ALREADY SAID. The host named them in the story, so the
// read does not owe the room that line -- which is what the tick is for.
check('everything ticked leaves nothing to read',
	nwi.stillToRead({ winners: [{ announced: true }] }, 'winners'), 0);
// An empty game must answer nought rather than throwing: `prizes` is drawn
// before anything is in either box.
check('an empty game reads out nothing', nwi.stillToRead({}, 'losers'), 0);

// --- Who is still owed a prize -----------------------------------------------
//
// What Abort Game asks about. The four-way read of `sent` is drawWinners()':
// `ok` and `dry` are gone, anything else -- failed, half-finished, or no row at
// all -- is a prize that has not reached somebody who was told in front of a
// room that they had won it.

check('a winner with no sent row is owed',
	nwi.prizesOwed({ winners: [{}] }), 1);
check('a sent prize is not',
	nwi.prizesOwed({ winners: [{ sent: 'ok|1764700000' }] }), 0);
check('nor is a dry run',
	nwi.prizesOwed({ winners: [{ sent: 'dry|1764700000' }] }), 0);
check('a failed send is owed',
	nwi.prizesOwed({ winners: [{ sent: 'failed|could not take it out' }] }), 1);
// "sending" IS A TRY THAT DID NOT FINISH, and the commonest thing a host is
// looking at when a send kills the script. Abort must ask about it.
check('and so is one that never finished',
	nwi.prizesOwed({ winners: [{ sent: 'sending|1764700000' }] }), 1);

// BOTH GAMES, off whichever list holds this one's winners. Everybody Wins It
// keeps its own, and Abort is drawn in every stage of both -- reading only the
// Nobody Wants It tally would ask nothing at all on the game where the host has
// just announced eleven winners by hand.
check('Everybody Wins It is counted off its own winners',
	nwi.prizesOwed({ mode: 'ewi', winners: [],
		ewi: { won: [{}, { sent: 'ok|1' }] } }), 1);
check('and a game with nobody owed asks nothing',
	nwi.prizesOwed({ mode: 'ewi', winners: [], ewi: { won: [] } }), 0);

// --- Where a row can be marked as announced ----------------------------------
//
// The tick in the winners and losers boxes: the host announced that row
// themselves, so nothing should announce it again. Same rule as REMOVABLE
// above -- nwiMarkAnnounced in nwi_run.ash takes it in the tally and in
// sending prizes and refuses it everywhere else, and this is the copy of that
// window the page draws from.

check('every stage a row can be announced in is a real stage',
	nwi.ANNOUNCEABLE.every((s) => ORDER.indexOf(s) !== -1), true);

check('from the tally', nwi.canAnnounce('tally'), true);
check('and while the prizes go out', nwi.canAnnounce('prizes'), true);

// NOT BEFORE THE PICKS CLOSE, and this is the one worth saying out loud: both
// boxes are DRAWN earlier than that -- a collision is visible while people are
// still picking -- so the natural thing is to draw the tick with them. The
// tally is still moving then, and a row ticked during the picks might not be a
// row at the end: somebody changes their pick, a straggler is kicked, and the
// prize that nobody was getting is suddenly one person's.
['idle', 'signups', 'closed', 'shelf', 'picks'].forEach((stage) => {
	check(`nothing is announced in ${stage}`, nwi.canAnnounce(stage), false);
});
check('an unknown stage announces nothing', nwi.canAnnounce('nonsense'), false);

// WHERE REMOVAL STOPS IS WHERE THIS STARTS, which is not a coincidence: both
// are the moment the tally stops moving. A stage in both lists would mean a
// row could be announced and then have one of its names taken off it.
check('no stage is both', ORDER.filter(
	(s) => nwi.canRemove(s) && nwi.canAnnounce(s)), []);

// --- When the run says its next line -----------------------------------------
//
// The same rule countdown() keeps and for the same reason: a page that polls
// every three seconds, and about once a minute in a backgrounded tab, is
// routinely looking at a due time that has passed. "next in -47s" is the kind
// of thing that only ever shows up in front of somebody.

check('a wait is said in seconds', nwi.nextIn(1000, 982), ', next in 18s');
check('due now says so', nwi.nextIn(1000, 1000), ', next one now');
check('and overdue says the same', nwi.nextIn(1000, 1047), ', next one now');
// Nought is a run that has just been handed the game: nwiComplete() writes the
// timestamp as nought exactly so the first line goes at once.
check('a run that has said nothing yet goes now', nwi.nextIn(0, 1000),
	', next one now');

// --- One flash, one button ----------------------------------------------------
//
// The word that says "Copied" is kept by key (copiedState in nwi_common.js),
// and there are eight copy buttons now -- the names and the prize in each of
// the two result boxes, and again in each of Everybody Wins It's two, with two
// of them on every such row. Two buttons sharing a key would both light up and
// the host would not know which one took, which is the exact failure the "Not
// copied" state exists to prevent -- and a game whose rounds and winners are
// drawn at the same time as a tally's would hit it on the same page.
//
// READ OUT OF THE SOURCE, because the keys are built at four call sites and
// there is nothing to export. It is the prefixes that have to differ; the row's
// own key does the rest.
const source = require('fs').readFileSync(
	require('path').join(__dirname, '..', 'relay', 'nwi_relay.js'), 'utf8');
const prefixes = (source.match(/copyCell\('([a-z]+):'/g) || [])
	.map((m) => m.replace(/^copyCell\('|:'$/g, ''));

check('eight cells copy', prefixes.length, 8);
check('and no two of them share a key',
	new Set(prefixes).size, prefixes.length);

// --- The countdown ----------------------------------------------------------
//
// It counts down to a time the host chose, and past that time it says so
// rather than running negative. A host coming back to "-14m 22s left" would
// reasonably think something had gone wrong.
//
// THE PAGE CLOSES SIGNUPS ITSELF NOW, which did not delete this state: closing
// is behind nwiAutoClose, a tick a host can turn off, and with it off a game
// sits past its time exactly as it always did. So "past time" is still a thing
// the page has to be able to say.

check('minutes and seconds', nwi.countdown(1000, 400), '10m 00s left');
check('seconds are padded', nwi.countdown(1000, 995), '0m 05s left');
check('an hour reads as an hour', nwi.countdown(7200, 0), '2h 0m left');
check('past the time says so', nwi.countdown(100, 200), 'past time');
check('and exactly on it', nwi.countdown(100, 100), 'past time');
check('no close time, nothing to say', nwi.countdown(0, 100), '');

// --- Which warning is due ----------------------------------------------------

check('a numbered warning', nwi.warningLabel(10), '10 minute warning is due');
// -1 is the ladder's floor rather than a number of minutes, which is why the
// server sends a negative rather than a zero.
check('the final one', nwi.warningLabel(-1), 'Final warning is due');
check('none due, no label', nwi.warningLabel(0), '');

// --- The section bars -------------------------------------------------------
//
// Two rules, and both of them are rules because the natural thing to write
// breaks them.
//
// A BAR CARRIES A NAME AND NOTHING ELSE. KoL never puts subtext in a section
// header, and these boxes exist to look like the game's own -- so a count, a
// shelf's name or a dash and a status does not go on the bar. It all started
// out there ("Players (6) - 2 spot(s) open", "Shelf \u201cNWI\u201d (6)"), which
// is exactly what this is here to stop coming back. A folded section showing
// only its name is the cost, and it is what the game does too.
//
// AND IT IS IN TITLE CASE. Sentence case is what anybody reaches for while
// writing the string; nobody arrives at title case by accident.

const BARS = Object.keys(nwi.TITLES).map((k) => nwi.TITLES[k])
	.concat([hist.HEADING]);

check('there are bars to check', BARS.length > 0, true);

BARS.forEach((title) => {
	// A name: letters and single spaces. No digit, no bracket, no quote mark,
	// no dash introducing a second clause.
	check(`"${title}" is a name and nothing else`, /^[A-Za-z]+( [A-Za-z]+)*$/.test(title), true);
});

// The small joining words stay lower unless they open or close the title.
const SMALL = ['a', 'an', 'the', 'and', 'but', 'or', 'nor', 'of', 'in', 'on',
	'at', 'to', 'by', 'for', 'with', 'from'];

function titleCased(title) {
	const words = title.split(' ');
	return words.every((w, i) => {
		const lower = w.toLowerCase();
		const first = i === 0 || i === words.length - 1;
		if (!first && SMALL.indexOf(lower) !== -1) return w === lower;
		return w[0] === w[0].toUpperCase();
	});
}

BARS.forEach((title) => {
	check(`"${title}" is in title case`, titleCased(title), true);
});

// The check itself, against cases it has to tell apart -- a test that passes
// everything pins nothing.
check('sentence case is caught', titleCased('Nobody gets these'), false);
check('a capitalised joining word is caught', titleCased('The Prize Of The Shelf'), false);
check('a lower joining word in the middle is fine', titleCased('The Prize of the Shelf'), true);
check('a joining word that opens a title is fine', titleCased('The Prize Shelf'), true);

// --- The history page's indexes, and the keys they are built on ---------------
//
// A game as nwiHistoryJSON() writes it, cut down to what the index reads.
const game = (id, playing, gone) => ({ id: id, when: id, playing: playing,
	gone: gone || [], prizes: [] });

// THE ONE THAT BROKE THE PAGE. `by` was a bare {}, so it inherited
// Object.prototype: for a key of "constructor", "toString", "valueOf" or
// "__proto__" the lookup was truthy, the `||` short-circuited, and `o.games`
// was undefined -- a TypeError out of the index. One "!nick constructor" from
// any player therefore broke By Player for every game until the host edited
// it out, and drawHistory() has already emptied the page by then, so it
// rendered as tabs over nothing. All four names survive nwiCleanNick():
// NWI_NICK_OK carries the letters and the underscore.
// Caught rather than allowed to propagate: the fault is a TypeError out of the
// index, and letting it fly would end this suite where it stands instead of
// reporting it -- which is what happened when this was first written against
// the old code, and it took the checks below down with it.
['constructor', 'toString', 'valueOf', '__proto__', 'hasOwnProperty'].forEach(nick => {
	let by = null, threw = null;
	try { by = hist.playerIndexOf([game('1', [{ who: 'Birdy', shown: nick }])]); }
	catch (e) { threw = String(e && e.message || e); }
	check(`a nickname of "${nick}" does not throw out of the index`, threw, null);
	if (!by) return;
	check(`and "${nick}" is keyed by KoL's name`, Object.keys(by), ['Birdy']);
	check(`and still has their game`, by.Birdy.games.length, 1);
	check(`and is still shown as "${nick}"`, by.Birdy.shown, nick);
});

// TWO PLAYERS, ONE NICKNAME. A nickname is whatever a player last asked to be
// called and nothing outranks anything, so one player can take another's --
// or another's bare KoL name. Keyed on the nickname they became one row, whose
// "KoL knows them as" line named whichever of them was seen first.
const shared = hist.playerIndexOf([
	game('1', [{ who: 'Birdy', shown: 'Ace' }, { who: 'Trowel', shown: 'Ace' }])]);
check('two players sharing a nickname stay two players',
	Object.keys(shared).sort(), ['Birdy', 'Trowel']);
check('and each keeps their own games', shared.Birdy.games.length, 1);
check('and their own nickname', shared.Trowel.shown, 'Ace');

// A player taking another's KoL NAME as their nickname, which is the nastier
// half of the same thing.
const stolen = hist.playerIndexOf([
	game('1', [{ who: 'Birdy', shown: 'Birdy' }, { who: 'Trowel', shown: 'Birdy' }])]);
check('nor does taking somebody else\'s KoL name merge them',
	Object.keys(stolen).sort(), ['Birdy', 'Trowel']);

// THE NICKNAME SHOWN IS THE LATEST ONE, by game id rather than by whichever
// order the games arrive in, so the row reads the same every time it is drawn.
const renamed = hist.playerIndexOf([
	game('20261130', [{ who: 'Birdy', shown: 'Old' }]),
	game('20261101', [{ who: 'Birdy', shown: 'Older' }])]);
check('the latest nickname is the one shown', renamed.Birdy.shown, 'Old');
check('and both games are counted', renamed.Birdy.games.length, 2);

// The item index is built the same way, for the same reason.
const items = hist.itemIndexOf([{ id: '1', when: '1', playing: [], gone: [],
	prizes: [{ item: 'constructor', qty: 1 }] }]);
check('an item index is prototype-proof too', Object.keys(items), ['constructor']);

// --- The channels a host may announce in -------------------------------------
//
// The ticks themselves are drawing. What is a decision is WHICH PREFERENCE
// EACH ONE WRITES and WHAT ORDER THEY ARE IN, and neither is visible from the
// page: a tick wired to a name the `set` endpoint does not allow is refused
// server-side, so it does nothing and says nothing.
//
// These three names are the copy of nwi_prefs.ash's nwiChannelOn() and
// nwi_api.ash's `set` whitelist that a test can see. If one drifts, this fails
// rather than the console going quietly inert.

check('three channels', nwi.CHANNELS.length, 3);

check('in the order the server announces in',
	nwi.CHANNELS.map(function (c) { return c.channel; }),
	['talkie', 'clan', 'games']);

check('each writes the preference the server reads',
	nwi.CHANNELS.map(function (c) { return c.pref; }),
	['nwiSayInTalkie', 'nwiSayInClan', 'nwiSayInGames']);

// THE ORDER IS NO LONGER LOAD-BEARING, and that is the point of the change it
// records. It used to decide where the game was played -- nwiHomeChannel()
// took the first channel ticked on -- so a host reordering their ticks moved
// their game without being told. Where the game is played is its own
// preference now, written by a radio, and this array is only the order the
// rows are read in.
check('where the game is played is one preference, not a rule about order',
	nwi.PLAY_IN_PREF, 'nwiPlayIn');

// It holds a channel's NAME, so every row has to be nameable by it.
check('and every row can be its value',
	nwi.CHANNELS.every(function (c) { return typeof c.channel === 'string' && !!c.channel; }),
	true);

// A tick with no preference behind it is a control that cannot store anything.
check('every channel has a preference',
	nwi.CHANNELS.every(function (c) { return !!c.channel && !!c.pref; }), true);

check('and no two share one',
	new Set(nwi.CHANNELS.map(function (c) { return c.pref; })).size, 3);

// --- What a button press may do ----------------------------------------------
//
// A press used to be dropped whenever anything at all was in flight, and a
// settings field saving itself counts: a text field's change fires on BLUR, so
// pressing a button straight after typing in one puts a save on the wire a
// millisecond before the press. That is "it needed pressing twice".

check('a press with nothing in flight goes', nwi.pressNow(false, false), 'go');

check('a press during a settings save waits rather than vanishing',
	nwi.pressNow(true, false), 'wait');

// The guard this was always for, and it stays: pressing Close twice must not
// close twice.
check('a press during another stage move is refused',
	nwi.pressNow(true, true), 'refuse');

// --- What a repaint may not throw away ---------------------------------------
//
// The console repaints every three seconds and a repaint replaces the element
// the host is typing into, taking the half-typed value and the focus with it.
// A text field's `change` fires on blur, and the blur never comes, so the
// setting could not be changed at all. A tick never showed it: a click's
// change fires before the next poll.
//
// So a region holding a focused TEXT field is left alone. The over-correction
// -- leaving a region alone for any focus at all -- is the worse bug, and the
// button case below is the one that catches it: the roster's buttons sit in a
// region that IS guarded, and pressing one leaves the focus on it, so a guard
// that answered to a button would freeze that region for as long as the host
// did not click elsewhere.

var box = {contains: function (n) { return n && n.inside; }};
var outside = {inside: false, tagName: 'INPUT', type: 'text'};

check('a text field being typed in stops the repaint',
	nwi.typingIn(box, {inside: true, tagName: 'INPUT', type: 'text'}), true);

// Several of the Settings box's rows are number fields -- the player cap, the
// signup length, the typo allowance -- and they blur like any other.
check('a number field too',
	nwi.typingIn(box, {inside: true, tagName: 'INPUT', type: 'number'}), true);

check('and a textarea',
	nwi.typingIn(box, {inside: true, tagName: 'TEXTAREA'}), true);

// An input with no type attribute is a text input.
check('a typeless input is a text input',
	nwi.typingIn(box, {inside: true, tagName: 'INPUT'}), true);

check('a focused button does NOT stop it',
	nwi.typingIn(box, {inside: true, tagName: 'BUTTON'}), false);

check('nor a focused tick',
	nwi.typingIn(box, {inside: true, tagName: 'INPUT', type: 'checkbox'}), false);

check('nor a field somewhere else on the page',
	nwi.typingIn(box, outside), false);

check('nothing focused, nothing to protect', nwi.typingIn(box, null), false);
check('and no region is not a region', nwi.typingIn(null, outside), false);

// --- What there is to say, and where it came from ----------------------------
//
// THE BUG THIS PINS. A channel line can only be posted by this page. A move
// the host pressed carries its lines back in `did`, and that worked. A move
// the CHATBOT made -- a stranger taking the spot a kick left open -- has no
// answer to carry anything, so its lines are parked in the game record and
// arrive on a plain poll instead, in `parked`. This function used to return
// early whenever `did` was missing, which every poll is, so a parked line
// could never have been seen and the late-join announcement had never once
// been said outside a dry run.

check('a move\'s own lines are said', nwi.toSay({ did: { say: ['/talkie hello'] } }),
	[{ graf: '/talkie hello', parked: -1 }]);

// THE ONE THAT WAS BROKEN: no `did` at all, which is what a poll answers with.
check('a parked line on a plain poll is said too',
	nwi.toSay({ parked: [{ n: 0, graf: '/talkie Birdy is in.' }] }),
	[{ graf: '/talkie Birdy is in.', parked: 0 }]);

// id 0 IS A REAL ID, which is why "nothing to clear" is -1 and not 0. Reading
// it as falsy would leave the first parked line of every game uncleared, so it
// would be said again on every poll for the rest of the game.
// Mapped rather than indexed: [0].parked on an empty list throws, which ends
// the whole suite instead of failing one check -- and an empty list is exactly
// what this is here to catch.
check('parked id 0 is kept as 0, not lost as falsy',
	nwi.toSay({ parked: [{ n: 0, graf: '/talkie x' }] }).map(l => l.parked), [0]);

check('both at once, the move\'s first',
	nwi.toSay({ did: { say: ['/talkie mine'] },
		parked: [{ n: 4, graf: '/talkie parked' }] }),
	[{ graf: '/talkie mine', parked: -1 },
	 { graf: '/talkie parked', parked: 4 }]);

check('a poll with nothing to say says nothing', nwi.toSay({ phase: 'signups' }), []);
check('and neither does no answer at all', nwi.toSay(null), []);
// A move that said nothing still answers with an empty list rather than none.
check('an empty say list is not a line', nwi.toSay({ did: { say: [] } }), []);

// --- And not twice ------------------------------------------------------------
//
// A parked line stays in the record until the page reports taking it, and that
// report goes out only when the queue empties. poll() stands aside for a move
// and for another poll, but NOT for lines still going out -- so the 3-second
// poll lands mid-drain, the record still holds the line, and without this the
// room hears it twice.

const held = { 4: true };
check('a parked line already in hand is not taken again',
	nwi.notYetHeld([{ graf: '/talkie x', parked: 4 }], held), []);
check('a different parked line still is',
	nwi.notYetHeld([{ graf: '/talkie y', parked: 5 }], held),
	[{ graf: '/talkie y', parked: 5 }]);
// A move's line carries no id and nothing re-delivers it, so it is always new
// -- two of them with the same words are two things to say, not one.
check('a move\'s own line is always new, even word for word',
	nwi.notYetHeld([{ graf: '/talkie x', parked: -1 },
		{ graf: '/talkie x', parked: -1 }], held),
	[{ graf: '/talkie x', parked: -1 }, { graf: '/talkie x', parked: -1 }]);
// id 0 again: `held[0]` must be consulted, and 0 must not read as "no id".
check('and id 0 is held like any other',
	nwi.notYetHeld([{ graf: '/talkie z', parked: 0 }], { 0: true }), []);
check('nothing held, nothing dropped',
	nwi.notYetHeld([{ graf: '/talkie z', parked: 0 }], Object.create(null)),
	[{ graf: '/talkie z', parked: 0 }]);

// --- What a prize can be set up as ------------------------------------------
//
// The shelf's three-way, and the row it builds. Both halves are words the
// SERVER has to recognise, which is the whole reason they are pinned: a
// control sending a kind nwi_extra.ash does not know reads back as `normal`
// -- quietly, because an unknown kind has to read as normal, since normal is
// the only reading where the shelf item still goes out. So the failure would
// be a mystery that silently stopped being one.

// The words, from NWI_NORMAL, NWI_MYSTERY and NWI_BONUS in nwi_extra.ash.
// Written out here rather than read, so that the two having drifted apart is
// what fails.
check('the control offers exactly the kinds the record has',
	nwi.KINDS.map((k) => k[0]), ['normal', 'mystery', 'bonus']);
// Normal first, because it is what every prize is until the host says
// otherwise -- a <select> opens on its first option.
check('and normal is the one it opens on', nwi.KINDS[0][0], 'normal');
check('each one has something to read on it',
	nwi.KINDS.every((k) => k[1] && k[1] !== k[0]), true);

// The row, as nwiExtraRow() spells it: the kind word, then one `id,count` an
// item, separated by "|".
check('a bonus row is the kind and its items',
	nwi.extraRow('bonus', [{ id: 1111, many: 1 }, { id: 2222, many: 3 }]),
	'bonus|1111,1|2222,3');
check('a mystery row is the same shape',
	nwi.extraRow('mystery', [{ id: 3628, many: 2 }]), 'mystery|3628,2');
// NORMAL CARRIES NOTHING, and this is the row that takes a mystery back off.
// The record is append-only, so the undo is a later line saying `normal` --
// there is nothing to delete.
check('normal is the word on its own', nwi.extraRow('normal', []), 'normal');

// A COUNT OF NOUGHT IS READ AS ONE, at both ends. The server does the same in
// nwiPartsOf(), and this is the half that stops it ever being asked: a row
// claiming nought would mail nothing and KoLmafia would report success.
check('nought is written as one',
	nwi.extraRow('bonus', [{ id: 7, many: 0 }]), 'bonus|7,1');
check('and so is a missing count',
	nwi.extraRow('bonus', [{ id: 7 }]), 'bonus|7,1');
check('and a negative one',
	nwi.extraRow('bonus', [{ id: 7, many: -3 }]), 'bonus|7,1');

// IDS AND NOT NAMES. An item name can hold the comma that separates an
// entry's two halves -- "Ouija Board, Ouija Board" -- so nothing a player or a
// host typed ever reaches this string.
check('nothing but digits and separators comes out',
	/^[a-z]+(\|\d+,\d+)*$/.test(
		nwi.extraRow('mystery', [{ id: 42, many: 11 }])), true);


// --- Everybody Wins It's own stages ------------------------------------------
//
// THE OVERLAY, NOT A SECOND TABLE. stageOf() takes the mode now, and what it
// must do is leave Nobody Wants It alone: the two games share their signups,
// their ladder and their shelf, and only the three stages after the picks
// differ. A regression here is silent -- the console simply draws the other
// game's buttons -- so the shared stages are pinned as hard as the changed
// ones.

ORDER.forEach((stage) => {
	if (['picks', 'tally', 'prizes'].indexOf(stage) !== -1) return;
	check(`${stage} is the same game either way`,
		nwi.stageOf(stage, 'ewi'), nwi.STAGES[stage]);
});

check('with no mode at all it is Nobody Wants It',
	nwi.stageOf('prizes'), nwi.STAGES.prizes);
check('and an unknown mode is too',
	nwi.stageOf('prizes', 'nonsense'), nwi.STAGES.prizes);

// WHAT THE PICKS STAGE IS CALLED, because a host reading "Picks are open" in a
// game whose players send five names each is reading about the other game.
check('the picks are lists', nwi.stageOf('picks', 'ewi').title, 'Lists are open');
check('and closing them is still the way out',
	nwi.stageOf('picks', 'ewi').out.to, 'tally');

// ALL THREE READS ARE GONE, which is the load-bearing half of the overlay:
// nwiWinners() and nwiCompleteScoped() both refuse an Everybody Wins It game
// (they are built out of nwiTally(), which this game never writes), so a button
// offering any of them is a button that does nothing and says nothing. Pinned
// against READS itself rather than against a list written out here, so a fourth
// read added to the row cannot slip into this game unnoticed.
['tally', 'prizes'].forEach((stage) => {
	const moves = nwi.stageOf(stage, 'ewi').moves.map((m) => m.to);
	const reads = nwi.READS.map((m) => m.to);
	check(`${stage} offers no tally moves`,
		moves.filter((m) => reads.indexOf(m) !== -1), []);
	check(`${stage} offers nothing at all`, moves, []);
});
check('and the rounds end in Finish like any other game',
	nwi.stageOf('prizes', 'ewi').out.to, 'finish');

// EVERY ROUND MOVE THE PAGE CAN SEND IS ONE THE SERVER ANSWERS, read out of
// nwi_api.ash's own switch. Same reason the channel rows above are pinned
// against its `set` whitelist: a move name the dispatch does not hold is
// refused server-side, so the button is inert and says nothing about why.
const api = require('fs').readFileSync(
	require('path').join(__dirname, '..', 'relay', 'nwi_api.ash'), 'utf8');
const dispatched = (api.match(/case "([a-z]+)":/g) || [])
	.map((m) => m.replace(/^case "|":$/g, ''));

check('six round moves', nwi.EWI_MOVES.length, 6);
check('and the server answers every one',
	nwi.EWI_MOVES.filter((m) => dispatched.indexOf(m) === -1), []);

// AND THE NAMES THE BUTTONS ACTUALLY SEND, read out of the source the way the
// copy prefixes above are.
//
// WITHOUT THIS THE CHECK ABOVE PINS NOTHING. EWI_MOVES is referenced by its
// own declaration, the exports line and this file -- nowhere else. What the
// buttons send is five string literals at five call sites, so a typo in any
// of them is a button that answers "unknown move" and nothing else, which is
// exactly the failure the list was written to prevent, and the list would
// still have agreed with the server perfectly. REMOVABLE and ANNOUNCEABLE are
// different in kind: canRemove() and canAnnounce() read those, so pinning
// them pins behaviour.
const sent = (source.match(/move\('(ewi[a-z]+)'/g) || [])
	.map((m) => m.replace(/^move\('|'$/g, ''));
check('every move name the page sends is one of them',
	sent.filter((m) => nwi.EWI_MOVES.indexOf(m) === -1), []);
check('and the server answers each of those too',
	sent.filter((m) => dispatched.indexOf(m) === -1), []);
check('and every one of them is sent from somewhere',
	nwi.EWI_MOVES.filter((m) => sent.indexOf(m) === -1), []);

// AND NOTHING THE STAGE TABLE OFFERS IS UNANSWERED EITHER, in either game --
// the same check, one level up, now that there are two tables to get wrong.
['nwi', 'ewi'].forEach((mode) => {
	ORDER.forEach((stage) => {
		const st = nwi.stageOf(stage, mode);
		const names = st.moves.map((m) => m.to).concat(st.out ? [st.out.to] : []);
		check(`${mode}/${stage}'s buttons all reach the server`,
			names.filter((m) => dispatched.indexOf(m) === -1), []);
	});
});

// --- Which games the folded views may read -----------------------------------
//
// By Item and By Player fold every game's prize rows into one index, and an
// Everybody Wins It game's rows name the winner alone -- a roll's losers are
// not in the record once the die has landed. Folding the two together would
// give both views a "wanted by" column that means one thing on some rows and
// another on others, so those games are left out and the count says so.

const mixed = [
	{ id: '1', mode: 'nwi', prizes: [] },
	{ id: '2', mode: 'ewi', prizes: [] },
	{ id: '3', prizes: [] },
	{ id: '4', mode: 'ewi', prizes: [] }
];

check('the folded views read the other game only',
	hist.foldable(mixed).map((g) => g.id), ['1', '3']);
check('and say how many they left out', hist.skipped(mixed), 2);

// A GAME WITH NO MODE AT ALL IS FOLDED IN, which is the load-bearing half:
// every game played before 2026-12-13 has no mode row, and dropping those
// would empty both views of their whole history.
check('a game from before the modes is read',
	hist.foldable([{ id: '9', prizes: [] }]).length, 1);

// --- Every setting the page writes is one the server will store ----------------
//
// A TICK OR A FIELD WIRED TO A NAME THE `set` ENDPOINT DOES NOT ALLOW IS
// REFUSED SERVER-SIDE: the control looks fine, moves, and stores nothing, and
// the only sign is "not a setting this page may change" in a reply nobody
// reads. The channel rows above pin three of these by hand; this pins all of
// them, including every one added later.
//
// TWO SHAPES, because the box writes settings two ways: setPref('name', ...)
// for a tick, and a ['name', label, value] row for the table-driven fields.
// Both are string literals at the call site, which is what makes them
// readable from here at all.
const written = []
	.concat((source.match(/setPref\('(nwi[A-Za-z]+)'/g) || [])
		.map((m) => m.replace(/^setPref\('|'$/g, '')))
	.concat((source.match(/\['(nwi[A-Za-z]+)',/g) || [])
		.map((m) => m.replace(/^\['|',$/g, '')))
	.filter((n, i, all) => all.indexOf(n) === i);

const allowed = (api.match(/name == "(nwi[A-Za-z]+)"/g) || [])
	.map((m) => m.replace(/^name == "|"$/g, ''));

check('the page writes some settings', written.length > 0, true);
check('and the server allows every one it writes',
	written.filter((n) => allowed.indexOf(n) === -1), []);

// AND THE TWO THE ROTATION ADDED, named here so that dropping either tick from
// the box fails rather than quietly leaving a setting with no way to change it
// but the gCLI. COwliCK asked for the second of these specifically,
// 2026-12-18: whether the plain name is one of the turns.
check('the rotation is switchable from the page',
	written.indexOf('nwiProclaimRotate') !== -1, true);
check('and so is whether the plain name is a turn',
	written.indexOf('nwiProclaimNone') !== -1, true);

// THE SUMMARY IS THE LAST THING IN THE FILE, and it has to be: `check()` only
// counts, and nothing reads the count again. Written in the middle, every
// check below it prints its own FAIL and then exits 0 -- which is exactly what
// happened when this game's checks were appended on 2026-12-13, to a file
// whose summary had always been its own last line. Eighty-eight checks ran
// outside the result for as long as it took somebody to read the file.
// Anything added from here on goes ABOVE this.
if (bad === 0) console.log('nwi relay: all checks passed');
else { console.log(`${bad} check(s) failed`); process.exit(1); }
