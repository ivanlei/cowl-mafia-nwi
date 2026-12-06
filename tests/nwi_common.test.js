#!/usr/bin/env node
// tests/nwi_common.test.js -- the helpers both pages are built out of.
//
// Run: node tests/nwi_common.test.js
//
// WHAT IT IS FOR, and why it is not part of nwi_relay.test.js. These functions
// used to live in nwi_relay.js and were tested there; they are in
// nwi_common.js now because the history became its own page and needed them
// too. The checks came with them, so that the file holding the function is the
// file whose test fails when it breaks -- a suite that imports a helper from
// the page that merely happens to use it passes for the wrong reason the day
// the other page's copy is the broken one.
//
// Everything below is pure. The drawing helpers in nwi_common.js -- el(),
// box(), note(), button() -- are not here, for the same reason they were never
// tested before: a test of el('p', 'x', 'hi') can only restate el().

const assert = require('assert');
const nwi = require('../relay/nwi_common.js');

let bad = 0;
const check = (label, got, want) => {
	try {
		assert.deepStrictEqual(got, want);
		console.log('ok    ' + label);
	} catch (e) {
		console.log('FAIL  ' + label + ': got ' + JSON.stringify(got)
			+ ', wanted ' + JSON.stringify(want));
		bad++;
	}
};

// --- Counts in words --------------------------------------------------------
//
// Every count moved off the bars and into the notes, and the note is a
// sentence, so "1 players" and "2 spot(s)" both have to be impossible.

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

// --- Why a send did not go ----------------------------------------------------
//
// The row is "state|id|count|why", and the reason is the part that was
// missing: a send that failed used to say so only in the Results box, which
// the next three-second poll replaces. The host pressed Send, looked away, and
// had no way back to what it said.

check('a reason reads off the row',
	nwi.sentWhy('failed|12404|1|this KoLmafia does not know it'),
	'this KoLmafia does not know it');
// A row from before today has three fields, and a send that went fine has
// nothing to explain. Both are "".
check('a row that went fine has none', nwi.sentWhy('ok|3628|2'), '');
check('nor does an old two-field row', nwi.sentWhy('ok|3628'), '');
check('nor does nothing at all', nwi.sentWhy(''), '');
check('nor does a missing row', nwi.sentWhy(null), '');
// nwiSentRow takes the separator out on the way in, so this should not
// happen -- but a reason read back as its first clause would be worse than
// one read back with a stray character in it.
check('a separator in the reason does not cut it short',
	nwi.sentWhy('failed|1|1|a|b'), 'a|b');

// --- Copying the losers ------------------------------------------------------
//
// The host writes the story out of the "Nobody Gets These" box, so the names
// are a button that puts them on the clipboard.

// WHAT IS COPIED IS WHAT IS ON SCREEN -- the nicknames, not the KoL names. A
// copy that quietly differs from the thing that was clicked is a trap.
check('the shown names are what gets copied',
	nwi.copyList({ who: 'Alder, Dovetail', shown: 'Al, Dove' }), 'Al & Dove');
// The page is cached by the relay browser and can be a version ahead of the
// scripts answering it, so a row without `shown` still copies something.
check('a row from an older server still copies',
	nwi.copyList({ who: 'Alder, Dovetail' }), 'Alder & Dovetail');
check('and nothing at all copies nothing', nwi.copyList(null), '');
check('nor does an empty row', nwi.copyList({}), '');

// AN AMPERSAND BEFORE THE LAST ONE, because of what the button is for: the
// host presses it in the middle of writing a sentence about these people, and
// a trailing comma list is the one part of that sentence they would otherwise
// fix by hand every single time.
//
// The server sends the list comma-joined, which is right for the row it is
// read off; this is the shape it goes onto the clipboard in. Two names and
// more than two read differently and both are spelt out here, because the
// two-name case is the common one and is the one an "all but the last, then
// the last" rule gets wrong.
check('two names are joined with an ampersand',
	nwi.ampersandLast('Al, Dove'), 'Al & Dove');
check('three keep their commas up to the last',
	nwi.ampersandLast('Al, Dove, Skent'), 'Al, Dove & Skent');
check('and so do four',
	nwi.ampersandLast('Al, Dove, Skent, Tenon'), 'Al, Dove, Skent & Tenon');
// ONE NAME IS NOT A LIST. A contested prize always has two or more on it --
// that is what makes it contested -- but this is handed whatever the server
// sent, and a lone name with an ampersand hanging off it would be the kind of
// thing nobody notices until it is in a chat line.
check('one name is left alone', nwi.ampersandLast('Al'), 'Al');
check('and nothing is nothing', nwi.ampersandLast(''), '');
// SPLITTING ON ", " IS SAFE for these and nowhere near safe for an item list:
// a KoL name cannot contain a comma, and neither can a nickname (NWI_NICK_OK
// is an allow list with no comma in it). A name with a space in it is the case
// that has to keep working, and it is also the one a split on "," would break.
check('a name with a space in it survives',
	nwi.ampersandLast('Dr Ragon, Master Skent'), 'Dr Ragon & Master Skent');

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
	'DocR & Master Skent');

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
// With no alt at all -- an item, which has only the one name.

// --- The copy state has ONE owner -------------------------------------------
//
// THE BUG THIS IS HERE FOR shipped and was caught in a browser, not by a test.
// `copied` used to be a variable in nwi_relay.js that nwi_relay.js assigned
// and copiedState() read -- fine while they were one file. Splitting them left
// copiedState() in here reading a `copied` it could no longer see and both
// pages assigning ones of their own, so EVERY copy button on both pages went
// dead: the mark either never appeared or appeared and never cleared.
//
// Nothing above would have caught it, because copiedMark() is pure and passes
// its state in -- which is exactly what made it testable and exactly what made
// the real state invisible to the suite. So this checks the pair that owns it.

check('there is a way to record a copy', typeof nwi.markCopied, 'function');
check('and a way to ask about one', typeof nwi.copiedState, 'function');

// Nothing copied yet in this process: whatever the state is, no key is marked.
check('an untouched key is unmarked', nwi.copiedState('nanna, Vkk', Date.now()), '');

nwi.markCopied('nanna, Vkk', true);
check('a recorded copy reads back as copied',
	nwi.copiedState('nanna, Vkk', Date.now()), 'ok');
check('but only for the key it was recorded against',
	nwi.copiedState('somebody else', Date.now()), '');
check('and only for as long as the mark lasts',
	nwi.copiedState('nanna, Vkk', Date.now() + nwi.COPIED_FOR + 1), '');

nwi.markCopied('nanna, Vkk', false);
check('a copy that failed says so rather than nothing',
	nwi.copiedState('nanna, Vkk', Date.now()), 'no');

if (bad === 0) console.log('nwi common: all checks passed');
else { console.log(`${bad} check(s) failed`); process.exit(1); }
