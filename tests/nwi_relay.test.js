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

ORDER.forEach((stage, i) => {
	const s = nwi.STAGES[stage];
	check(`${stage} has a way out`, !!s.out, true);
	if (!s.out) return;
	const next = ORDER[i + 1];
	if (stage === 'done' || stage === 'idle') {
		// The two ends of the machine both lead to a new game, which is the
		// one transition that is not a step along the line.
		check(`${stage} leads to a new game`, s.out.to, 'open');
		check(`${stage} asks how long signups run for`, s.out.arg, 'minutes');
		return;
	}
	// The move's name is the stage it reaches, except for the two the server
	// spells differently: closing the picks is `tally`, and reading the
	// winners out is what moves a game on to sending prizes.
	const expect = { closed: 'shelf', shelf: 'picks', picks: 'tally',
		tally: 'winners', prizes: 'finish', signups: 'close' };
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
	['signups', 'shelf', 'picks', 'prizes']);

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

const BARS = Object.keys(nwi.TITLES).map((k) => nwi.TITLES[k]);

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

// --- Counts in words --------------------------------------------------------
//
// Every count moved off the bars and into the notes, and the note is a
// sentence, so "1 players" and "2 spot(s)" both have to be impossible.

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
// button case below is the one that catches it: pressing "Open signups"
// leaves focus on that button, and freezing the moves row then would stop the
// page ever showing the stage it just moved to.

var box = {contains: function (n) { return n && n.inside; }};
var outside = {inside: false, tagName: 'INPUT', type: 'text'};

check('a text field being typed in stops the repaint',
	nwi.typingIn(box, {inside: true, tagName: 'INPUT', type: 'text'}), true);

check('a number field too -- the minutes box is one',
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

check('one is singular', nwi.countWord(1, 'player'), '1 player');
check('two is plural', nwi.countWord(2, 'player'), '2 players');
check('none is plural', nwi.countWord(0, 'prize'), '0 prizes');

// --- How many of a prize went ------------------------------------------------
//
// THE ROW IS THE ONLY RECORD OF IT. A prize that went short on 2026-11-29 --
// one of a stack of thirty -- left `ok|11107` behind, which is byte for byte
// what a correct send leaves, so the page could not show the host the one
// number that was wrong. The row now ends in the count and this is what the
// winners list reads off it.

check('a stack says how many went', nwi.sentMany('ok|11107|30'), ' \u00d730');
check('a dry run says it too', nwi.sentMany('dry|3046|4'), ' \u00d74');

// A SINGLE PRIZE SAYS NOTHING. Most prizes are one of a thing, and "sent x1"
// on every row is how the one saying x30 stops being noticed.
check('one of a thing is just sent', nwi.sentMany('ok|11107|1'), '');

// A GAME FROM BEFORE THE COUNT EXISTED has a two-field row, and the honest
// answer there is to say nothing rather than to guess -- guessing 1 would have
// invented the exact wrong number for the stacks this change is about.
check('a row from before says nothing', nwi.sentMany('ok|11107'), '');
check('and neither does a missing one', nwi.sentMany(''), '');
check('nor a null', nwi.sentMany(null), '');
check('nor a count that is not a number', nwi.sentMany('ok|11107|lots'), '');
check('nor nought', nwi.sentMany('failed|11107|0'), '');

// --- Copying the losers ------------------------------------------------------
//
// The host writes the story out of the "Nobody Gets These" box, so the names
// are a button that puts the comma list on the clipboard.

// WHAT IS COPIED IS WHAT IS ON SCREEN -- the nicknames, not the KoL names. A
// copy that quietly differs from the thing that was clicked is a trap.
check('the shown names are what gets copied',
	nwi.copyList({ who: 'Alder, Dovetail', shown: 'Al, Dove' }), 'Al, Dove');
// The page is cached by the relay browser and can be a version ahead of the
// scripts answering it, so a row without `shown` still copies something.
check('a row from an older server still copies',
	nwi.copyList({ who: 'Alder, Dovetail' }), 'Alder, Dovetail');
check('and nothing at all copies nothing', nwi.copyList(null), '');
check('nor does an empty row', nwi.copyList({}), '');

// THE MARK HAS TO SURVIVE A REPAINT. The page redraws every three seconds, so
// a flash written onto a node is wiped by the next poll -- which meant the
// host saw "Copied" for whatever was left of the tick, sometimes nothing. The
// draw reads this instead.
const NOW = 1000000;
const JUST = { key: 'whet stone', when: NOW - 100, ok: true };

check('the row that was clicked says it copied',
	nwi.copiedMark(JUST, 'whet stone', NOW), 'ok');
// ONLY that row. Two groups can want the same names and the mark belongs to
// the one that was pressed.
check('and no other row does', nwi.copiedMark(JUST, 'pie crust', NOW), '');

// A FAILURE SAYS SO. "Copied" over a clipboard that did not take it is worse
// than no button at all -- the host pastes an hour-old list into the channel
// and never finds out why.
check('a copy that failed says that instead',
	nwi.copiedMark({ key: 'whet stone', when: NOW - 100, ok: false }, 'whet stone', NOW),
	'no');

// IT GOES AWAY ON ITS OWN. A finished game stops changing, so nothing would
// repaint the mark away; the age is what clears it, not a poll.
check('an old mark has gone',
	nwi.copiedMark({ key: 'whet stone', when: NOW - 9000, ok: true }, 'whet stone', NOW), '');
check('right up to the edge it is still there',
	nwi.copiedMark({ key: 'x', when: NOW - (nwi.COPIED_FOR - 1), ok: true }, 'x', NOW), 'ok');
check('and just past it, gone',
	nwi.copiedMark({ key: 'x', when: NOW - (nwi.COPIED_FOR + 1), ok: true }, 'x', NOW), '');

check('nothing marked, nothing said', nwi.copiedMark(null, 'x', NOW), '');
check('and a row with no name never matches', nwi.copiedMark(JUST, '', NOW), '');

// --- Finding a player by either name -----------------------------------------
//
// A player is listed under what the host calls them, so a host typing the name
// they just read in chat was finding nothing at all. `alt` carries KoL's own
// name and is matched the same way.

check('a prize row copies the shown names',
	nwi.copyList({ who: 'Dr Ragon, Skent', shown: 'DocR, Master Skent' }),
	'DocR, Master Skent');

// The ranking is what makes a cross-name match usable rather than merely
// possible: a prefix on EITHER name beats a substring on either.
check('a prefix on the nickname sorts first',
	nwi.rankNames([{ name: 'DocR', alt: 'Dr Ragon', n: 1 },
		{ name: 'Birdy', alt: 'amoebalady', n: 9 }], 'd')[0].name, 'DocR');
check('a prefix on the KoL name counts the same',
	nwi.rankNames([{ name: 'Birdy', alt: 'amoebalady', n: 9 },
		{ name: 'DocR', alt: 'Dr Ragon', n: 1 }], 'amoeb')[0].name, 'Birdy');
check('and the KoL name finds them with no letters in common',
	nwi.rankNames([{ name: 'DocR', alt: 'Dr Ragon', n: 1 }], 'ragon').length, 1);
check('somebody matching neither is not offered',
	nwi.rankNames([{ name: 'DocR', alt: 'Dr Ragon', n: 1 }], 'zzz').length, 0);
// With no alt at all -- an item, which has only the one name.
check('one name still works', nwi.rankNames([{ name: 'pie crust', n: 3 }], 'pie').length, 1);

if (bad === 0) console.log('nwi relay: all checks passed');
else { console.log(`${bad} check(s) failed`); process.exit(1); }
