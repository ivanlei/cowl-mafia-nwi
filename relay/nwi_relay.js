// nwi_relay.js -- the console's own behaviour.
//
// It polls nwi_api.ash, draws what came back, and turns a button into a move.
// It holds no state of its own beyond what it last drew: every answer from the
// endpoint is the whole game, so there is nothing to merge and nothing to go
// stale.
//
// THE BUTTONS ARE THE STAGE MACHINE. Which ones exist is decided by the stage
// the server reported, not by what the page thinks happened -- so a console
// left open through a game run from the gCLI catches up on its next poll, and
// a button cannot offer a move the server would refuse.
//
// Written so node can require it: the pure parts -- what moves a stage offers,
// how a countdown reads -- are exported and tested, and the parts that touch
// the document are not.

(function (root) {
	'use strict';

	// FROM nwi_common.js, which the page loads first. Aliased rather than
	// reached through `ui.` at every call site: el() appears 68 times below
	// and `ui.el(...)` would be 68 pieces of noise about where a function
	// lives. See nwi_common.js for why these are not simply in this file.
	// node has no window to have loaded it onto, so it asks for the file
	// directly; a browser has it on root already and never reaches require.
	var ui = root.nwiUI;
	if (!ui && typeof require !== 'undefined') ui = require('./nwi_common.js');
	if (!ui) throw new Error('nwi_relay.js: load nwi_common.js first');
	var el = ui.el, box = ui.box, note = ui.note, button = ui.button;
	var countWord = ui.countWord, sentMany = ui.sentMany, folded = ui.folded;
	var sentWhy = ui.sentWhy;
	var copyText = ui.copyText, copyMark = ui.copyMark, copyList = ui.copyList;
	var copiedState = ui.copiedState, markCopied = ui.markCopied;
	var COPIED_FOR = ui.COPIED_FOR;
	var ask = ui.ask;

	// --- What a stage offers ------------------------------------------------
	//
	// One row per stage: the moves, in the order a host makes them, and which
	// one is the way out of this stage. The way out is drawn apart from the
	// rest, because "Close signups" and "Nudge" are not the same kind of thing
	// and a row of identical buttons is how the wrong one gets pressed.

	// A TITLE NAMES ITS OWN STAGE, in the stage's own word. The title is the
	// box's heading and the status line both, and `nwi` in the gCLI prints the
	// raw stage name -- so a host reading "nwi: tally" and looking at a box
	// headed "Picks closed" had to work out for themselves that those were the
	// same thing. Two of them did not match and both are below.
	//
	// --- The three ways of reading the result out ---------------------------
	//
	// WHAT WAS WRONG WITH THE OLD ROW. `prizes` offered four presses, TWO of
	// which read the winners out -- the bulk line, and a button called "Complete
	// game" that read every loser, then every winner, then thanked the room --
	// and the only way to read the losers was the one whose label mentioned
	// neither reading nor losers. Three of the four were endings. COwliCK,
	// 2026-12-18: "the host sometimes wants to just let automation read out the
	// results and end the game. it's confusing what to push."
	//
	// SO EVERY LABEL NAMES WHAT IT SAYS TO THE ROOM, and no two of them say the
	// same thing. SLOW and FAST both read the winners, which is why the
	// difference is the first thing in the name rather than a nuance in it.
	//
	// `counts` IS WHICH LIST THE BUTTON IS ABOUT, and drawMoves() puts the
	// number still to say into the label -- which is also the host's answer to
	// "have I done this one already".
	//
	// `needs` IS WHETHER IT IS DRAWN AT ALL. The rule is drawEwiRound()'s: a
	// button that cannot work is worse than no button. The two scripted reads
	// need something left to say, because the server refuses them otherwise.
	// FAST does not -- it is also the way leftover prizes go out and the way a
	// game closes, so it stays on the row for a host who read every winner out
	// in their own words, and nwiSendPrize() refusing a second send to the same
	// winner is what makes pressing it again safe. That was the old button's
	// whole reason to exist and it has not changed.
	// AND THE TWO THAT SEND SAY SO. COwliCK, 2026-12-18, on three labels that
	// all began "Read": the winners buttons hand the prizes out as well, and a
	// host reading the row has to be able to see which presses move items out
	// of the Display Case. "Read Losers" keeps its verb precisely because
	// nothing is sent by it -- there is nothing to send for a prize nobody won
	// -- so the word "Send" appearing on exactly two of the three is the
	// information, not an inconsistency to tidy away.
	var READS = [
		{ to: 'readlosers', counts: 'losers', needs: 'losers',
			label: 'Read Losers' },
		{ to: 'readwinners', counts: 'winners', needs: 'winners',
			label: 'Winners & Send (SLOW)' },
		{ to: 'winners', counts: 'winners', needs: 'anyWinner',
			label: 'Winners & Send (FAST)' }
	];

	// idle AND done KEEP THEIR PLAIN ENGLISH. Those two stage names are
	// internal words rather than anything a host would say, and "Idle" and
	// "Done" as headings would be a worse page, not a better-matching one.
	// Every other stage's name is a real word about the game, and says it.
	var STAGES = {
		idle: {
			title: 'No game running',
			moves: [],
			out: { to: 'open', label: 'Open signups', shows: 'minutes' }
		},
		signups: {
			title: 'Signups are open',
			moves: [{ to: 'warn', label: 'Send the warning that is due' }],
			out: { to: 'close', label: 'Close signups' }
		},
		closed: {
			title: 'Signups closed',
			moves: [],
			out: { to: 'shelf', label: 'Read the prize shelf' }
		},
		// NO "Read the roster out" BUTTON, in either stage. Opening the picks
		// reads it: the names and "If I called your name..." are one action in
		// a real game, and as two buttons the instruction could go out without
		// the names. A separate button would also let a host read the roster
		// twice, once on its own and once on the way into the picks.
		shelf: {
			// WAS "Prize shelf read", which named the move that got here rather
			// than the stage it got to -- the only title in past tense, where
			// its neighbours say "Signups are open" and "Picks are open". The
			// shelf having been read is still plain from the box: the way out
			// of it is reading the roster and opening the picks.
			title: 'The prize shelf',
			moves: [{ to: 'shelf', label: 'Refresh the shelf' }],
			out: { to: 'picks', label: 'Read the roster and open the picks' }
		},
		picks: {
			title: 'Picks are open',
			moves: [
				{ to: 'shelf', label: 'Refresh the shelf' },
				{ to: 'nudge', label: 'Name whoever has not picked' },
				{ to: 'kick', label: 'Kick them and open their spots', warn: true }
			],
			out: { to: 'tally', label: 'Close the picks' }
		},
		// THE TWO READING STAGES SAY THE SAME THING, because the server takes
		// the same moves from both. `tally` is where the host closes the picks
		// and starts reading; `prizes` is where they are once anything has been
		// read out. A button offered in one and not the other was how a host
		// ended up pressing the wrong one -- and the reads below are drawn off
		// what is left to say, so the stage a game is in decides nothing a
		// count does not.
		tally: {
			// WAS "Picks closed", which named the stage that had just ENDED.
			// Worse, `closed` above is already "Signups closed", so two
			// different stages both read as "<something> closed" and the one
			// the game was actually in was the one not named.
			title: 'The tally',
			moves: READS,
			// NO WAY OUT, AND THAT IS THE POINT. These two stages used to end
			// in "Finish the game", a press that said nothing, sent nothing
			// and asked nothing -- and once both winner reads began closing
			// the game themselves it was a button claiming the job three
			// others now do, sitting unguarded beside an Abort that asks.
			// COwliCK, 2026-12-18: "'Close without announcing' isn't needed.
			// the host can click each winner's checkbox in the winner area and
			// reading skips announcing those who are already checked."
			//
			// So a host who told the whole story themselves ticks the rows and
			// presses a winners read: it announces nobody, sends whatever is
			// unsent, and closes. The reads ARE the way out, and a read
			// pressed in the tally moves the game to `prizes` itself (see
			// nwiCompleteScoped) -- so there is nothing left for an `out` to
			// do. Abort Game, drawn below in every stage, is still the way to
			// drop a game.
			out: null
		},
		prizes: {
			title: 'Sending prizes',
			moves: READS,
			out: null
		},
		done: {
			title: 'Game finished',
			moves: [],
			out: { to: 'open', label: 'Open another', shows: 'minutes' }
		}
	};

	// --- The other game's stages --------------------------------------------
	//
	// AN OVERLAY AND NOT A SECOND TABLE. Everybody Wins It is the same game up
	// to the moment the picks close -- the same signups, the same ladder, the
	// same shelf -- so only the stages that differ are named here, and they
	// differ in three ways: the picks are lists, `tally` is a stage this game
	// passes straight through (see nwiTallyUp()), and `prizes` is where every
	// round happens.
	//
	// WHAT IS NOT HERE IS THE POINT AS MUCH AS WHAT IS. None of the three reads
	// -- `winners`, `readlosers`, `readwinners` -- is here, in either stage,
	// because the server refuses all of them in this game: nwiWinners() and
	// nwiCompleteScoped() each answer "Everybody Wins It is finished a round at
	// a time". A button offering a move the server refuses is a button that
	// does nothing and says nothing. The round's own buttons are not here
	// either: which prize is in play is a fact about the record, not about the
	// stage, so they are drawn from the state in drawEwiMoves().
	//
	// AN EMPTY `moves` RATHER THAN NO KEY, in both stages, for that reason --
	// stageOf() falls back to the base stage's moves when an overlay leaves
	// them out, and the base stages are where the reads live.
	var EWI_STAGES = {
		picks: {
			title: 'Lists are open',
			moves: [
				{ to: 'shelf', label: 'Refresh the shelf' },
				{ to: 'nudge', label: 'Name whoever has not sent a list' },
				{ to: 'kick', label: 'Kick them and open their spots', warn: true }
			],
			out: { to: 'tally', label: 'Close the lists' }
		},
		// AND IT ASKS, in both, which the other game's `prizes` does not need
		// to. There the winners have been read out and mailed before this
		// stage is reached, so Finish is genuinely the last step; here
		// `prizes` IS the game -- every round, every roll, every reveal --
		// and for most of it this is the only button in the moves row. There
		// is no way back: nwiCanAdvance permits the next stage or `idle`, the
		// round buttons and prize rows are drawn in `prizes` alone, and
		// nwiSendOne refuses outside it. One stray press over somebody's
		// shoulder ends a stocked giveaway with nothing given out.
		tally: {
			title: 'The rounds',
			moves: [],
			out: {
				to: 'finish',
				label: 'Finish the game',
				confirm: 'End the game now? The rounds have not started, and'
					+ ' nothing can be given out afterwards.'
			}
		},
		prizes: {
			title: 'The rounds',
			moves: [],
			out: {
				to: 'finish',
				label: 'Finish the game',
				confirm: 'End the game now? Anybody still empty-handed stays'
					+ ' that way, and no more prizes can be sent.'
			}
		}
	};

	// EVERY MOVE NAME THIS GAME'S BUTTONS CAN SEND, pinned in
	// tests/nwi_relay.test.js against nwi_api.ash's own switch for the reason
	// REMOVABLE and ANNOUNCEABLE are pinned: a typo here is a button that
	// answers "unknown move" and nothing else.
	var EWI_MOVES = ['ewiround', 'ewiaward', 'ewiroll', 'ewireveal', 'ewifinal',
		'ewiunwin'];

	function stageOf(phase, mode) {
		var base = STAGES[phase] || STAGES.idle;
		if (mode !== 'ewi') return base;
		var over = EWI_STAGES[phase];
		if (!over) return base;
		return {
			title: over.title || base.title,
			moves: over.moves || base.moves,
			// hasOwnProperty, so an overlay may say `out: null` and mean it.
			out: Object.prototype.hasOwnProperty.call(over, 'out')
				? over.out : base.out
		};
	}

	// --- Where a name can be taken off --------------------------------------
	//
	// Not a move in the table above, because it is not a move on the game: it
	// is one button per roster row, and which rows have one depends on the
	// stage rather than on the row.
	//
	// IT EXISTS BECAUSE THERE IS NO KEYWORD. Every PM while signups are open
	// enters somebody, which is how the host does it by hand -- "we who are
	// about to rob the museum salute you!" is a signup and no test would find
	// it -- so a PM about anything else enters them too, and this is the undo.
	//
	// UP TO THE PICKS CLOSING, not just during signups: the host reads the
	// roster out after signups close, which is exactly when a name they did
	// not expect is noticed. This list must agree with nwiRemovePlayer in
	// nwi_run.ash, and is pinned against it in tests/nwi_relay.test.js -- a
	// button offering a move the server refuses is a button that does nothing
	// and says nothing.
	var REMOVABLE = ['signups', 'closed', 'shelf', 'picks'];

	function canRemove(phase) {
		return REMOVABLE.indexOf(phase) !== -1;
	}

	// --- Where a row can be marked as announced -----------------------------
	//
	// The tick on a winner's row and on a contested prize's row: the host
	// announced that one themselves, in the story, in their own words, so
	// nothing should say it again. It changes nothing about the prize.
	//
	// FROM THE TALLY ONWARDS, which is when the server will take it. Both
	// boxes are drawn earlier than that -- a collision is visible while the
	// picks are still open -- but the tally is still moving then, so a row
	// ticked during the picks might not be a row at the end. This list must
	// agree with nwiMarkAnnounced in nwi_run.ash and is pinned against it in
	// tests/nwi_relay.test.js, for the reason REMOVABLE above is: a tick that
	// the server refuses is a tick that does nothing and says nothing.
	var ANNOUNCEABLE = ['tally', 'prizes'];

	function canAnnounce(phase) {
		return ANNOUNCEABLE.indexOf(phase) !== -1;
	}

	// WHAT A PRIZE CAN BE SET UP AS, and the order the shelf offers them in.
	// Normal first and first in the list, because it is what every prize is
	// until the host says otherwise. The words must be the ones nwi_extra.ash
	// reads -- NWI_NORMAL, NWI_MYSTERY, NWI_BONUS -- and tests/nwi_relay.test.js
	// pins them, for the reason ANNOUNCEABLE above is pinned: a control that
	// sends a word the server does not know is a control that does nothing and
	// says nothing.
	//
	// Up here with the other row constants rather than beside drawShelf(),
	// because the export hatch below runs before the drawing half of this file
	// and a `var` -- unlike a function -- is not hoisted with a value.
	var KINDS = [
		['normal', 'Normal'],
		['mystery', 'Mystery'],
		['bonus', 'Bonus']
	];

	// --- What the section bars say ------------------------------------------
	//
	// A BAR CARRIES A NAME AND NOTHING ELSE. KoL never puts subtext in a
	// section header, and these boxes exist to look like the game's own -- so
	// the count, the shelf's name and anything else the section says about
	// itself goes in the first line of the body (.nwi-box-note), not up here.
	//
	// IN TITLE CASE, by the rules a book title uses: every important word
	// capitalised, the small joining ones left lower unless they open or close
	// it. Sentence case is what anybody reaches for while writing the string,
	// which is why it is worth stating -- nobody arrives at title case by
	// accident. Pinned in tests/nwi_relay.test.js.
	//
	// "Results" is KoL's own name for the box it prints an action's outcome
	// in, which is exactly what that box is here.

	var TITLES = {
		results: 'Results',
		roster: 'Players',
		shelf: 'The Prize Shelf',
		contested: 'Nobody Gets These',
		winners: 'Winners',
		// TITLE CASE LIKE ITS NEIGHBOURS, and named for what the host is
		// looking at rather than for the stage: `prizes` holds all of this.
		round: 'This Round',
		settings: 'Settings'
	};


	// --- The channels a host may announce in -------------------------------------
	//
	// WHICH PREFERENCE EACH TICK WRITES. The names are the server's:
	// nwiChannelOn() in nwi_prefs.ash reads exactly these three, and the `set`
	// endpoint in nwi_api.ash will store no others. So the two have to agree,
	// and a name drifting here does not store something harmless somewhere --
	// the endpoint refuses it, the tick does nothing, and nothing says why.
	// Pinned in tests/nwi_relay.test.js for that reason.
	//
	// AN ARRAY, IN nwiChannelOrder()'S ORDER, not an object: the order is a
	// decision rather than a layout. The first channel ticked on is where the
	// game is played and gets the "PM to join" wording while the rest point
	// back at it, so the order the host reads the ticks in is the order that
	// chooses it.
	// --- A repaint must not eat what is being typed ------------------------------
	//
	// The page repaints every three seconds, and a repaint REPLACES the
	// element the host is typing into: the half-typed text goes back to the
	// server's value and the focus goes with it. A shelf name longer than the
	// gap between two polls therefore could not be typed at all.
	//
	// The ticks never showed this and could not: a click's `change` fires
	// before the next poll, so the value is saved and the repaint draws it
	// back. A text field's `change` fires on BLUR, which never arrives,
	// because the field it would have blurred is already gone. Measured in
	// the relay browser -- focus a field, set it half-way, wait five seconds,
	// and it is back to the old value with nothing focused.
	//
	// SO A REGION HOLDING A FOCUSED TEXT FIELD IS LEFT ALONE until the host
	// is done with it. The stale values in it are the ones they are editing,
	// which is the point.
	//
	// NOT ANY FOCUS, which would be the easy over-correction and a worse bug:
	// pressing "Open signups" leaves the focus on that button, and freezing
	// the moves row on a focused BUTTON would stop the page ever showing the
	// stage it just moved to. A checkbox is excluded for the same reason it
	// never had the problem.
	//
	// `at` is a parameter rather than document.activeElement read inside, so
	// the rule is a function of its arguments and tests/nwi_relay.test.js can
	// put a fake either side of it.
	function typingIn(node, at) {
		if (!node || !at || !node.contains(at)) return false;
		var tag = (at.tagName || '').toUpperCase();
		if (tag !== 'INPUT' && tag !== 'TEXTAREA') return false;
		var type = (at.type || 'text').toLowerCase();
		return type !== 'checkbox' && type !== 'radio'
			&& type !== 'button' && type !== 'submit';
	}

	// WHAT A BUTTON PRESS MAY DO while something else is already in flight.
	// Three answers, and the middle one is the whole reason this exists.
	//
	// One flag used to mean both "a stage move is running" and "anything at
	// all is running", and a settings field saving itself set it. A text
	// field's change fires on BLUR, so pressing a button straight after
	// typing in one sends the save first and the press lands a millisecond
	// later, into a page that was busy -- and move() dropped it, silently.
	// The host pressed Open signups, nothing happened, and pressing it again
	// worked, which is what "it needed pressing twice" was. Measured in a
	// browser, not reasoned about: the gesture sent `do=set` and no `do=open`.
	//
	// So a press WAITS for a save -- the save takes one round trip and the
	// press is still what the host meant -- and is REFUSED only while another
	// stage move is running, which is the double-press this guard was for:
	// pressing Close twice must not close twice.
	function pressNow(moving, stageMove) {
		if (stageMove) return 'refuse';
		return moving ? 'wait' : 'go';
	}

	var CHANNELS = [
		{channel: 'talkie', pref: 'nwiSayInTalkie'},
		{channel: 'clan', pref: 'nwiSayInClan'},
		{channel: 'games', pref: 'nwiSayInGames'}
	];

	// WHERE THE GAME IS PLAYED is one preference holding a channel's name, not
	// a tick a channel. There is exactly one of them, which is what a radio
	// means and what the old "first channel ticked on" rule could only imply.
	var PLAY_IN_PREF = 'nwiPlayIn';

	// --- How long is left ----------------------------------------------------
	//
	// Signups count down to a time the host chose when they opened. It is not
	// a deadline -- nothing closes itself -- so once it passes this says so
	// rather than going negative.

	function countdown(closeAt, now) {
		if (!closeAt) return '';
		var left = closeAt - now;
		if (left <= 0) return 'past time';
		var mins = Math.floor(left / 60);
		var secs = left % 60;
		if (mins >= 60) {
			return Math.floor(mins / 60) + 'h ' + (mins % 60) + 'm left';
		}
		return mins + 'm ' + (secs < 10 ? '0' : '') + secs + 's left';
	}

	// Which warning the server says is due, in words. -1 is the final one,
	// which is the ladder's floor rather than a number of minutes.
	function warningLabel(due) {
		if (!due) return '';
		if (due < 0) return 'Final warning is due';
		return due + ' minute warning is due';
	}

	// WHEN THE SCRIPTED FINISH SAYS ITS NEXT LINE, as a tail on the status
	// line. Nought is a run that has just been started and has not said
	// anything yet -- see nwiCompleteScoped(), which writes the timestamp as nought
	// so the first line goes at once rather than thirty seconds later.
	//
	// IT NEVER COUNTS BACKWARDS. The page polls every three seconds and about
	// once a minute in a backgrounded tab, so a due time that has passed is
	// ordinary rather than an error, and "next in -47s" is the kind of thing
	// that only ever shows up in front of somebody. The same rule countdown()
	// keeps for signups.
	// FOR A QUEUE OF LINES, which is what completeDue is: "next in 12s" is
	// about the next of several. A die is one thing and lands once, so it
	// takes its own words -- the roll rows read "rolling 1d3, next in 45s",
	// which sounds like a second roll is queued behind it.
	function nextIn(due, now) {
		if (!due) return ', next one now';
		var left = due - now;
		return left > 0 ? ', next in ' + left + 's' : ', next one now';
	}

	function landsIn(due, now) {
		if (!due) return ', landing now';
		var left = due - now;
		return left > 0 ? ', landing in ' + left + 's' : ', landing now';
	}









	// EVERYTHING THERE IS TO SAY IN ONE ANSWER, from the two places it can
	// come from. Pure, and exported, because what it does is a rule rather
	// than a repaint and the rule is the part worth pinning.
	//
	// `did.say` is what the move the host just pressed wants said. `parked` is
	// a backlog: channel lines the CHATBOT built, which it could not say and
	// had nowhere to hand back, so they sit in the game record until a console
	// polls. A plain poll carries no `did` at all, and the late-join
	// announcement was lost for exactly that reason -- this used to return
	// early on a missing `did` and a parked line would never have been seen.
	//
	// A parked line keeps its id so it can be cleared once taken; a move's
	// line has no id and gets -1, since there is nothing to clear.
	function toSay(answer) {
		var out = [];
		if (!answer) return out;
		var mine = (answer.did && answer.did.say) || [];
		for (var i = 0; i < mine.length; i++) {
			out.push({ graf: mine[i], parked: -1 });
		}
		var back = answer.parked || [];
		for (var j = 0; j < back.length; j++) {
			out.push({ graf: back[j].graf, parked: Number(back[j].n) });
		}
		return out;
	}

	// WHICH OF THEM HAVE NOT BEEN TAKEN ALREADY, and this one is not
	// theoretical. A parked line stays in the record until the page reports
	// taking it, and that report goes out only when the queue empties -- while
	// poll() is guarded against a move in flight and against another poll, but
	// NOT against lines still going out. So the 3-second poll lands in the
	// middle of a drain, the record still has the line, and without this it
	// would be queued and said a second time.
	//
	// By id, because that is the only thing that identifies a parked line; two
	// players could genuinely be announced with the same words. A move's line
	// has no id and is always new -- nothing re-delivers it.
	function notYetHeld(lines, held) {
		var out = [];
		for (var i = 0; i < lines.length; i++) {
			if (lines[i].parked >= 0 && held[lines[i].parked]) continue;
			out.push(lines[i]);
		}
		return out;
	}

	if (typeof module !== 'undefined' && module.exports) {
		// The generic helpers are nwi_common.js's to export, not this file's:
		// re-exporting them here would give the suite two names for one
		// function, and a test that passed against the copy it happened to
		// import.
		module.exports = { STAGES: STAGES, stageOf: stageOf, TITLES: TITLES,
			EWI_STAGES: EWI_STAGES, EWI_MOVES: EWI_MOVES,
			REMOVABLE: REMOVABLE, canRemove: canRemove,
			ANNOUNCEABLE: ANNOUNCEABLE, canAnnounce: canAnnounce,
			READS: READS, stillToRead: stillToRead, prizesOwed: prizesOwed,
			countdown: countdown, warningLabel: warningLabel, nextIn: nextIn,
			CHANNELS: CHANNELS, typingIn: typingIn, pressNow: pressNow,
			toSay: toSay, notYetHeld: notYetHeld,
			KINDS: KINDS, extraRow: extraRow,
			PLAY_IN_PREF: PLAY_IN_PREF };
	}
	if (typeof document === 'undefined') return;

	// --- Talking to the endpoint ----------------------------------------------

	// A MOVE IS NOT A POLL, and conflating them lost button presses. The first
	// version had one `busy` flag for both, so a press that landed while the
	// three-second poll was in flight was silently dropped -- the host pressed
	// Kick, nothing happened, and nothing said why. Measured in the relay
	// browser, not reasoned about.
	//
	// So: a poll stands aside for a move, a move never stands aside for a
	// poll, and a poll answer that arrives after a move has started is thrown
	// away rather than painted over the move's own result.
	var moving = false;
	// ...and whether what is in flight is a stage move rather than a settings
	// or roster save. A poll must stand aside for either; a button press only
	// for the first. See pressNow().
	var movingStage = false;
	var polling = false;
	var timer = null;


	function poll() {
		if (moving || polling) return;
		polling = true;
		ask('', null, null, function (answer) {
			polling = false;
			// A move started while this was in the air: its answer is the
			// newer one, and this would paint over it.
			if (moving) return;
			draw(answer);
		});
	}

	// WHAT IT IS WAITING FOR. Some moves are slow for honest reasons and a
	// relay script holds the page while it runs: reading the shelf answers
	// every pick that arrived early, one paced PM each, and reading the
	// winners out takes an item out of the Display Case and mails it per
	// winner. A dozen held picks is half a minute of "working…", during which
	// no poll runs, no button works and the console looks dead.
	var BUSY = {
		shelf: 'reading the shelf and answering early picks…',
		picks: 'reading the roster and opening the picks…',
		winners: 'reading the winners out and sending the prizes…',
		send: 'sending the prize…',
		kick: 'kicking, and opening their spots…',
		// THE TWO SLOW ONES IN THE OTHER GAME, and they are slow for the same
		// reason `winners` is: each says a line in the channel AND mails a
		// prize. They are also the two the room is watching, so a bare
		// "working…" is at its least helpful exactly here.
		ewiaward: 'announcing the winner and sending the prize…',
		ewireveal: 'rolling, announcing the winner and sending the prize…',
		ewiunwin: 'taking that win back…'
	};

	// `quiet` IS FOR A MOVE THE PAGE ASKED FOR ITSELF, not one a host pressed.
	// There is exactly one of those -- the reveal, which goes when the pause
	// is up whether or not anybody is looking -- and a refusal of it is not
	// news: with two consoles open, one of them loses that race every time and
	// read "no roll is waiting" as a red banner, at the loudest moment of the
	// evening, for something that worked. What the other console did is in the
	// state that comes back with it, so the host loses nothing by not being
	// told. A refusal of a move a host actually pressed is still shown.
	function move(what, arg, tries, quiet) {
		var left = tries === undefined ? 40 : tries;
		var may = pressNow(moving, movingStage);
		if (may === 'refuse') return;
		if (may === 'wait') {
			// The same ten seconds rowMove() gives up after, and for the same
			// reason: a page that keeps a press for ever is worse than one
			// that says it lost it.
			if (left <= 0) { setStatus('busy -- that press did not go through'); return; }
			setTimeout(function () { move(what, arg, left - 1, quiet); }, 250);
			return;
		}
		moving = true;
		movingStage = true;
		setStatus(BUSY[what] || 'working…');
		ask(what, arg, null, function (answer) {
			moving = false;
			movingStage = false;
			if (quiet && answer && answer.did && !answer.did.ok) answer.did = null;
			draw(answer);
		});
	}

	// A move carrying a value as well as a name: the roster's "in game" tick
	// and its nickname box. move() takes one move name and setPref() takes a
	// preference; a row needs to say which player AND what it now reads.
	// IT WAITS RATHER THAN DROPPING IT. move() refuses a press while something
	// is in flight and that is right for a stage move: pressing Close twice
	// must not close twice. A row edit and a setting are not like that. The
	// value is already typed, the host has looked away, and onTheClock() can
	// start a `warn` on any three-second poll -- so a nickname that blurred at
	// the wrong moment used to go nowhere, with the next repaint putting the
	// old one back and nothing anywhere saying why. The same shape as the
	// announcement queue, for the same reason.
	//
	// It gives up after ten seconds rather than retrying for ever, and says so.
	//
	// `then` RUNS BEFORE THE REPAINT, which is the whole reason it is here
	// rather than after it: the only caller uses it to drop a working copy the
	// server has now accepted, and dropping it after draw() would leave the
	// page showing the copy for one more frame.
	function rowMove(what, arg, value, tries, then) {
		var left = tries === undefined ? 40 : tries;
		if (moving) {
			if (left <= 0) { setStatus('busy -- that change was not saved'); return; }
			setTimeout(function () { rowMove(what, arg, value, left - 1, then); }, 250);
			return;
		}
		moving = true;
		ask(what, arg, value, function (answer) {
			moving = false;
			if (then) then(answer);
			draw(answer);
		});
	}

	// A setting is a move too -- it carries a name and a value rather than one
	// move name, which is the only reason it does not go through move().
	function setPref(name, value) {
		rowMove('set', name, value);
	}


	function setStatus(text) {
		var at = document.getElementById('nwi-stage');
		if (at) at.textContent = text;
	}





	// WHAT THE SCRIPT IS DOING WITH THE GAME, in the row where this stage's
	// buttons were.
	//
	// THE HOST'S BUTTONS ARE NOT DRAWN while the run has the game -- they
	// handed it over, and a page offering both would be two things reading the
	// winners out. Abandon stays, and Stop is here: see nwiCompleteStop() for
	// why a run that cannot be stopped was not worth shipping.
	//
	// Both numbers come off the server. `completeLeft` is counted from the same
	// two things that decide what gets said next, so the status cannot disagree
	// with what actually happens.
	function drawRunning(into, s) {
		// WHICH READ IS GOING, in the words of the button that started it. It
		// said "The script is finishing the game" for both, which over a losers
		// run was wrong twice: it is not finishing, and the game stays open
		// afterwards. An empty scope is a run started by the Complete game
		// button that no longer exists -- see NWI_SCOPE_ALL in nwi_game.ash.
		var what = s.completeScope === 'losers' ? 'Reading the losers out'
			: (s.completeScope === 'winners' ? 'Reading the winners out'
				: 'The script is finishing the game');
		into.appendChild(el('span', 'nwi-label',
			what + ' — '
				+ countWord(s.completeLeft || 0, 'line') + ' to say'
				+ nextIn(s.completeDue, s.now)));
		into.appendChild(button('Stop', function () {
			move('completestop');
		}, 'nwi-careful'));
	}

	// EVERYBODY WINS IT'S ROUND BUTTONS, which are not in the stage table
	// because which one is offered is a fact about the record: whether a round
	// is still being given out, whether the lists are used up, whether a roll
	// is waiting on its minute.
	//
	// ONE BUTTON AT A TIME, ON PURPOSE. The host drives this game, and the
	// thing they are driving is a room's attention -- a row of four buttons
	// where one of them is the next step is how the wrong one gets pressed in
	// front of fifty people.
	function drawEwiMoves(into, s) {
		var e = s.ewi;
		if (!e) return;
		if (e.rollDue) {
			// NOTHING ELSE WHILE A DIE IS IN THE AIR. The server refuses every
			// other round move until the reveal, and the page says why rather
			// than offering a button that would answer with it.
			into.appendChild(el('span', 'nwi-label',
				'rolling for ' + e.rollItem + landsIn(e.rollDue, s.now)));
			return;
		}
		if (e.final) return;              // the final round has only its prizes
		// THIS ROUND FIRST. `nextRound` is the first round after this one with
		// anything in it, which is true from the moment this one opens -- so
		// keying the button on it alone drew "Begin round N+1" all the way
		// through round N, over the prize rows that were the real next step,
		// and the server refused every press of it. `roundLive` is the thing
		// this choice is actually about, and the server now says it.
		if (e.roundLive) return;
		if (e.nextRound) {
			into.appendChild(button('Begin round ' + e.nextRound, function () {
				move('ewiround');
			}, 'nwi-next'));
			return;
		}
		// THE LISTS ARE USED UP. Offered even when nothing is left to give
		// out, because the move's own refusal is the honest answer to a game
		// where everybody already won -- and because a host pressing it is
		// how they find that out.
		if (e.playing) {
			into.appendChild(button('Open the final round', function () {
				move('ewifinal');
			}, 'nwi-next'));
		}
	}

	// HOW MANY LINES A READ STILL OWES THE ROOM, counted on the page off the two
	// boxes that are already drawn on it.
	//
	// NOT A FIELD FROM THE SERVER, deliberately. `completeLeft` is counted in
	// the scope of the run that is GOING, which is nought when nothing is, and
	// these numbers are needed before anything has started. The server counts
	// the same two lists the same way (nwiCompleteLeft, through nwiScopeSays),
	// and the rows carrying `announced` are the same rows both are reading --
	// so a disagreement would mean the page and the record disagree about the
	// tally, which is a bigger problem than a label.
	function stillToRead(s, which) {
		var rows = which === 'losers' ? (s.contested || []) : (s.winners || []);
		var n = 0;
		rows.forEach(function (r) { if (!r.announced) n = n + 1; });
		return n;
	}

	function drawMoves(into, s) {
		var stage = stageOf(s.phase, s.mode);
		// `prizes` ONLY, and not `tally`. Closing the lists advances straight
		// through it (see nwiTallyUp), so this game never rests there -- and
		// every round move is refused from anywhere else, so a round button
		// drawn in `tally` would be a button that does nothing and says
		// nothing. A record somehow stuck in that stage gets its title and
		// Finish, which is the honest answer.
		if (s.mode === 'ewi' && s.phase === 'prizes') drawEwiMoves(into, s);

		if (s.completing) {
			drawRunning(into, s);
			// Abandon is still drawn below, which is the one press that works
			// whatever else is happening.
			stage = { moves: [], out: null };
		}

		stage.moves.forEach(function (m) {
			var label = m.label;
			// The warning's own label says which one, since "send the warning
			// that is due" is not an answer to "which warning".
			if (m.to === 'warn') {
				var which = warningLabel(s.warningDue);
				if (!which) return;          // none due: no button at all
				label = which;
			}
			// A READ SAYS HOW MUCH IT HAS TO SAY, and is not drawn when it has
			// nothing. See READS for which of the three needs what.
			if (m.counts) {
				var leftToSay = stillToRead(s, m.counts);
				if (m.needs === 'anyWinner') {
					if (!s.winners.length) return;
				} else if (!leftToSay) {
					return;
				}
				if (leftToSay) label = label + ' (' + leftToSay + ')';
			}
			into.appendChild(button(label, function () {
				// THE QUESTION IS A PROPERTY OF THE MOVE, not another branch
				// here. Two presses on this page ask before they run -- this
				// and Abandon below -- and keeping the words with the move is
				// what stops a second stage offering the same move without
				// them. Pinned in tests/nwi_relay.test.js.
				if (m.confirm && !window.confirm(m.confirm)) return;
				move(m.to);
			}, m.warn ? 'nwi-careful' : ''));
		});

		// HOW FAR APART A SLOW READ SAYS ITS LINES, where the host can see it
		// before they press anything.
		//
		// "A SLOW READ" AND NOT "SLOW", which named the wrong thing: Read
		// Losers is paced by the very same setting, and the only read this
		// number does not govern is the fast one. So the label is drawn
		// whenever either slow read is, and says which kind of press it is
		// about rather than naming one button.
		//
		// A LABEL AND NOT A FIELD, for the reason written on the signups row
		// below: a field here is wiped by the three-second repaint, which has
		// already happened once on this page. The number is a setting, so this
		// reads it and the Settings box edits it.
		if (stage.moves === READS && !s.completing
				&& (stillToRead(s, 'losers') || stillToRead(s, 'winners'))) {
			into.appendChild(el('span', 'nwi-label', 'A slow read says one line'
				+ ' every ' + countWord(s.completeGap || 30, 'second')));
		}

		var out = stage.out;
		if (out) {
			// A LABEL, NOT A FIELD, and it was a field until it turned out not
			// to be one. A host typed a length here and pressed the button
			// beside it, and what they typed was gone: this row is rebuilt
			// from the server's answer every three seconds, so an edit
			// survived only until the next poll. What it stood in for is a
			// setting, so what it says now is what the Settings box says --
			// read from the same nwiSignupMinutes the button will use, and
			// back in step within one poll of that setting changing.
			//
			// Nothing is passed to the move either. The server falls back to
			// nwiSignupMinutes() when `open` arrives without a number (see
			// nwi_api.ash), which is now the only way this page sends it; the
			// gCLI's `nwi open [minutes]` still takes one, for a game that
			// wants its own length just this once.
			if (out.shows === 'minutes') {
				into.appendChild(el('span', 'nwi-label', 'signups open for '
					+ countWord(s.signupMinutes || 30, 'minute')));
			}
			into.appendChild(button(out.label, function () {
				// A WAY OUT CAN ASK TOO, and until this line it could not:
				// `confirm` was honoured for stage.moves only, so a confirm
				// written on an `out` was read by nobody and the button went
				// straight through. That was survivable while every way out
				// was the next step in a game that was nearly over, and
				// stopped being survivable when Everybody Wins It made
				// `prizes` the whole game -- see EWI_STAGES.
				if (out.confirm && !window.confirm(out.confirm)) return;
				move(out.to);
			}, 'nwi-next'));
		}

		if (s.phase !== 'idle' && s.phase !== 'done') {
			// IT ASKS ABOUT THE PEOPLE, not about the game. "Nothing is sent and
			// nothing is undone" is true of every stage and tells a host at the
			// end of one nothing they need: what they are about to decide is
			// whether somebody who has been told in front of a room that they
			// won something goes home without it. So the question names them
			// and is only asked when there are any -- COwliCK, 2026-12-18:
			// "this button should ask to confirm if there are players who
			// haven't received their prize."
			var owed = prizesOwed(s);
			into.appendChild(button('Abort Game', function () {
				if (owed && !window.confirm(countWord(owed, 'winner')
						+ ' ' + (owed === 1 ? 'has' : 'have') + ' not had'
						+ ' their prize. Abort the game anyway? Nothing more is'
						+ ' announced and nothing more is sent.')) return;
				move('abort');
			}, 'nwi-careful nwi-quiet'));
		}
	}

	// WHO IS STILL OWED A PRIZE, off the same four-way read of `sent` that the
	// Winners box draws its own state from: anything that is not an `ok` or a
	// `dry` is a prize that has not gone out. A winner with no `sent` row at all
	// is owed one too, which is the commonest case of all -- it is what every
	// winner looks like before the host presses anything.
	//
	// BOTH GAMES, off whichever list holds this one's winners. Everybody Wins
	// It keeps its own (`ewi.won`, a prize at a time as the rounds run) and
	// Abort is drawn in every stage of both, so reading only the Nobody Wants
	// It tally would ask nothing at all on the game where the host has just
	// announced eleven winners by hand.
	function prizesOwed(s) {
		var won = s.mode === 'ewi' ? ((s.ewi && s.ewi.won) || []) : (s.winners || []);
		var n = 0;
		won.forEach(function (w) {
			if (w.sent && (w.sent.indexOf('ok') === 0
				|| w.sent.indexOf('dry') === 0)) return;
			n = n + 1;
		});
		return n;
	}

	// --- A name the host types -----------------------------------------------
	//
	// THE OTHER DIRECTION OF HAVING NO KEYWORD. Every other name in a game
	// arrived on a private message, and the in-game tick is how one of those
	// gets taken off; this is somebody who should be playing and never PM'd --
	// they asked in the channel, or the host said they could.
	//
	// IT SURVIVES THE REPAINT. The field is a text box inside #nwi-body, which
	// draw() leaves alone while one of them has the focus, so a name longer
	// than three seconds can be typed. See typingIn().
	//
	// AND IT IS EMPTIED BY THAT REPAINT rather than by hand, which is worth
	// knowing: a name the server refuses -- a misspelling, somebody already on
	// the list -- is gone from the box by the next poll, and the reason is in
	// the Results box with the name in it.
	function addRow() {
		var wrap = el('div', 'nwi-add');
		var field = el('input', 'nwi-text');
		field.placeholder = 'KoL name';

		function add() {
			var name = (field.value || '').replace(/^\s+|\s+$/g, '');
			if (!name) return;
			rowMove('add', name, null);
		}

		// ENTER ADDS THEM. A field with a button beside it is a form, and
		// typing a name and then reaching for the mouse is not how anybody
		// fills one in.
		field.onkeydown = function (e) {
			if (e.key !== 'Enter' && e.keyCode !== 13) return;
			e.preventDefault();
			add();
		};
		wrap.appendChild(field);
		wrap.appendChild(button('Add player', add, 'nwi-row-btn'));
		return wrap;
	}

	function drawRoster(into, s) {
		var body = box(into, TITLES.roster);
		note(body, countWord(s.players, 'player')
			+ (s.openSpots ? ', ' + countWord(s.openSpots, 'spot') + ' open' : '')
			+ (s.cap ? ' of ' + s.cap : ''));
		// BOTH NUMBERS, during the picks. "6 still to pick" is not a reason to
		// nudge anybody and "2 quiet" does not say how much of the game is
		// waiting -- the host decides on the sentence, not on either half.
		if (s.phase === 'picks') {
			var waiting = (s.missing || []).length;
			var quiet = (s.idle || []).length;
			note(body, waiting === 0
				? 'Everybody has picked.'
				: waiting + ' still to pick, ' + quiet + ' quiet for '
					+ countWord(s.nudgeAfter, 'minute') + '.',
				quiet ? 'nwi-warnline' : 'nwi-box-note');
		}
		// TURNED AWAY BY THE CAP, and said to nobody. The script deliberately
		// sends them nothing, because how a "sorry, we are full" is put is the
		// host's to write -- so the host has to be told it happened. Drawn
		// above the roster because it is about people who are not in it.
		if ((s.turnedAway || []).length) {
			note(body, countWord(s.turnedAway.length, 'player')
				+ ' turned away by the cap, and told nothing: '
				+ s.turnedAway.join(', '), 'nwi-warnline');
		}

		var removable = canRemove(s.phase);
		if (!s.roster.length) {
			note(body, 'Nobody yet.', 'nwi-quiet');
			// BEFORE THE RETURN TOO. An empty roster is exactly when a host
			// types a name in -- the first game of an evening, or a signup
			// window nobody found -- and the button was below the table that
			// does not exist yet.
			if (removable) body.appendChild(addRow());
			return;
		}
		var table = el('table', 'nwi-table');
		s.roster.forEach(function (p) {
			var gone = p.state === 'kicked' || p.state === 'removed';
			var tr = el('tr', gone ? 'nwi-out' : '');
			// THEIR NAME, AND WHAT THE HOST CALLS THEM. The host reads nicknames
			// out, never KoL names -- forty full names do not fit in two
			// messages and nobody recognises themselves in one anyway -- so
			// the box here is what every line will say. It outlives the game.
			var who = el('td', 'nwi-name');
			who.appendChild(el('span', null, p.name));
			var nick = el('input', 'nwi-nick');
			nick.value = p.nick || '';
			nick.placeholder = 'nickname';
			nick.onchange = function () {
				rowMove('nick', p.name, nick.value);
			};
			who.appendChild(nick);
			tr.appendChild(who);

			// THE MIDDLE COLUMN IS THEIR OWN WORDS until there is a pick to
			// put there, and that is the whole reason this column is wide.
			// Nothing a player writes is thrown away -- there is no keyword
			// for a signup and none for a pick -- so what the host reads here
			// is, in order: the message that entered them, then anything the
			// matcher could not read, then the pick it could.
			var what = el('td', 'nwi-pick');
			if (gone) {
				what.textContent = p.state;
				what.className = 'nwi-pick nwi-quiet';
			} else if (p.held) {
				// Unread: sent before the shelf was up, or the shelf could not
				// find it. Shown as they wrote it, because that is the only
				// thing anybody can act on -- and the host reads it better
				// than the matcher does.
				what.textContent = '“' + p.pick + '”';
				what.className = 'nwi-pick nwi-held';
			} else if (p.pick) {
				what.textContent = p.pick;
			} else if (p.said) {
				// What they PM'd to join. Quiet, because it is not a pick and
				// must not read as one -- but it is the only thing that says
				// whether this name belongs in the game at all.
				what.textContent = '“' + p.said + '”';
				what.className = 'nwi-pick nwi-words';
			} else {
				what.textContent = '—';
				what.className = 'nwi-pick nwi-quiet';
			}
			tr.appendChild(what);

			// IN THE GAME, AS A TICK. This was a Remove button behind a
			// confirm, and the confirm was there because a removal stuck:
			// nothing the player sent afterwards put them back. It still
			// doesn't -- only the host can -- but the host can now, so the
			// question the dialog asked has an answer that is one more tap
			// away, and forty confirms a night is worse than one wrong tick
			// that can be untapped.
			//
			// Drawn for a player who is already off, which is the whole point:
			// an empty cell on their row would leave no way back.
			var act = el('td', 'nwi-send');
			if (removable) {
				var inGame = el('input');
				inGame.type = 'checkbox';
				inGame.checked = !gone;
				inGame.title = 'In the game. Unticked, nothing they send puts '
					+ 'them back -- only you can.';
				inGame.onchange = function () {
					rowMove('ingame', p.name, inGame.checked ? 'true' : 'false');
				};
				act.appendChild(inGame);
			}
			tr.appendChild(act);
			table.appendChild(tr);
		});
		body.appendChild(table);
		// AFTER THE ROSTER rather than above it. The question it answers --
		// "who is missing?" -- is one the host asks of the list they have just
		// read down.
		if (removable) body.appendChild(addRow());
	}

	// --- A cell that copies what it says -------------------------------------
	//
	// WHAT IS COPIED IS WHAT IS ON SCREEN: the nicknames and the item name as
	// the row prints them. A copy that quietly differs from the thing that was
	// clicked is a trap, and the host is pasting this into a sentence about
	// people they have been calling by those names all game.
	//
	// ONE FUNCTION FOR FOUR CELLS. It was twenty lines inline in the losers
	// box, and both result boxes have two of these now -- the names and the
	// prize -- so a copy of those twenty lines is how four buttons stop
	// behaving the same way.
	//
	// `key` IS PER CELL AND NOT PER ROW. The word that says "Copied" is kept by
	// key (copiedState in nwi_common.js), so two buttons on one row sharing a
	// key would both light up and the host would not know which one took.
	function copyCell(key, text, cls) {
		var cell = el('td', cls);
		var btn = el('button', 'nwi-copy', text);
		btn.type = 'button';
		// A `title` BECOMES THE ACCESSIBLE NAME and hides the label, so a
		// screen reader heard "Copy these names" and never the names -- which
		// are the thing on the button and the reason to press it. Spelt out so
		// both survive.
		btn.title = 'Copy this';
		btn.setAttribute('aria-label', text + ' — copy this');
		cell.appendChild(btn);
		// The mark is set here as well as on the click, so a repaint that lands
		// inside the two seconds puts it back rather than taking it away. See
		// copiedState().
		copyMark(cell, btn, copiedState(key, Date.now()));

		// THE CELL IS UPDATED IN PLACE, and draw() is NOT called again. draw()
		// hands answer.did.say to sayThem(), which posts those lines to the
		// channel -- so redrawing the page to flash a word on a button would
		// say the last announcement a second time.
		btn.onclick = function () {
			copyText(text, function (ok) {
				markCopied(key, ok);
				copyMark(cell, btn, ok ? 'ok' : 'no');
				// Cleared on a timer as well, because a finished game stops
				// changing and no poll would clear it.
				setTimeout(function () {
					copyMark(cell, btn, copiedState(key, Date.now()));
				}, COPIED_FOR + 60);
			});
		};
		return cell;
	}

	// --- The tick that says the host said it themselves ----------------------
	function announcedCell(row) {
		var cell = el('td', 'nwi-tick');
		var tick = el('input');
		tick.type = 'checkbox';
		tick.checked = !!row.announced;
		tick.title = 'You have announced this one yourself. Nothing will '
			+ 'announce it again; the prize still goes out.';
		// THE KEY THE SERVER GAVE THIS ROW, handed straight back. The page does
		// not build one: a key spelt at both ends is two spellings of one
		// thing, and this one decides whether somebody is announced. See
		// nwiAnnouncedKey() in nwi_game.ash.
		tick.onchange = function () {
			rowMove('announced', row.key, tick.checked ? 'true' : 'false');
		};
		cell.appendChild(tick);
		return cell;
	}

	// A HEADING ROW, because the tick column needs a name and a tick cannot
	// say one for itself. The other columns are named with it: one heading over
	// four columns reads as a label for the whole table rather than for its
	// column.
	//
	// LOWERCASE, like the channel table's headings in the settings box and
	// unlike the section bars. A bar is a name, in title case; these are the
	// question each column answers.
	function headRow(table, names) {
		var tr = el('tr', 'nwi-head');
		names.forEach(function (name) {
			tr.appendChild(el('th', null, name));
		});
		table.appendChild(tr);
	}

	// --- What a prize really is -------------------------------------------------
	//
	// A prize on the shelf is one of three things, and the host says which:
	//
	//   normal   what it looks like.
	//   mystery  a stand-in. Something else is sent, and nothing said in a
	//            channel ever names it -- the reveal is in the kmail.
	//   bonus    itself and more besides, named everywhere.
	//
	// See nwi_extra.ash for the record these write into.

	// EVERY ITEM THE HOST HOLDS, fetched once rather than with the state.
	// The state goes out every three seconds and this is a thousand-odd items;
	// nothing needs it until a box is opened.
	var heldItems = [];
	var askedItems = false;

	// THE HOST'S WORKING COPY of a row they are part-way through, by shelf
	// item id.
	//
	// A mystery with nothing in it is refused by the server and has to be --
	// "we shouldn't let a mystery without a replacement item be set/saved" --
	// so the moment between picking Mystery and naming the first item is a
	// state the record cannot hold. It lives here instead. Without it the
	// three-second poll would redraw the row back to Normal while the host was
	// still reaching for the box.
	//
	// An entry is dropped as soon as the server has accepted the row, so what
	// is drawn afterwards is the record itself rather than a copy that could
	// drift from it.
	var editing = {};

	function loadItems() {
		if (askedItems) return;
		askedItems = true;
		ask('items', null, null, function (answer) {
			if (!answer || !answer.ok || !answer.held) return;
			heldItems = answer.held.sort(function (a, b) {
				return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
			});
		});
	}

	// The row as nwiExtraRow() spells it: the kind word, then one `id,count`
	// an item. IDS AND NOT NAMES -- an item name can hold the comma that
	// separates an entry's two halves. See nwi_combo.js.
	function extraRow(kind, items) {
		var parts = [kind];
		items.forEach(function (it) {
			parts.push(it.id + ',' + (it.many > 0 ? it.many : 1));
		});
		return parts.join('|');
	}

	function saveExtra(id, state) {
		var named = [];
		var unpicked = 0;
		state.items.forEach(function (e) {
			if (e.id) named.push(e);
			else if (String(e.name || '').replace(/^\s+|\s+$/g, '')) unpicked++;
		});
		// A BOX HOLDING A NAME NOBODY PICKED IS NOT AN ENTRY YET. The combo
		// stamps the id of whatever was taken off the list onto the box and
		// typing clears it, so this is how a half-typed name is told from a
		// chosen item -- and saving the rest of the row without it would
		// quietly drop the one the host was in the middle of.
		if (unpicked) return;
		// Refused by the server anyway; not asking is how the host avoids
		// reading a refusal every time they open a row.
		if (state.kind !== 'normal' && !named.length) return;
		rowMove('extra', String(id), extraRow(state.kind, named), undefined,
			function (answer) {
				if (answer && answer.did && answer.did.ok) delete editing[id];
			});
	}

	// The boxes under a mystery or a bonus: one row an item, a quantity, and a
	// + that adds another.
	//
	// BUILT HERE RATHER THAN CLONED, which is where this parts company with
	// the Care Packages box it is modelled on. There the rows are written by
	// ASH and the + clones the last one, so that there is one description of a
	// row; here the whole shelf is drawn in JavaScript, so this function
	// already IS the one description.
	function extraEditor(id, state) {
		var wrap = el('div', 'nwi-extra');
		var rows = el('div', 'nwi-extra-rows');
		var says = el('p', 'nwi-quiet nwi-extra-note');
		wrap.appendChild(rows);
		wrap.appendChild(says);

		function itemRow(entry, i) {
			var row = el('div', 'nwi-extra-row');

			var qty = el('input', 'nwi-extra-qty');
			qty.type = 'text';
			qty.value = String(entry.many || 1);
			qty.setAttribute('aria-label', 'how many');
			// A QUANTITY ALONE SAVES NOTHING. Typing 3 into an empty row is
			// halfway through naming an item, not a change to the prize.
			qty.onchange = function () {
				var n = parseInt(qty.value, 10);
				entry.many = n > 0 ? n : 1;
				qty.value = String(entry.many);
				if (entry.id) saveExtra(id, state);
			};
			row.appendChild(qty);

			var combo = el('div', 'nwi-combo');
			var field = el('input', 'nwi-text');
			field.placeholder = 'item you hold';
			field.value = entry.name || '';
			if (entry.id) field.setAttribute('data-id', String(entry.id));
			combo.appendChild(field);
			row.appendChild(combo);
			if (root.nwiCombo) {
				root.nwiCombo.attach(field, function () { return heldItems; });
			}
			field.onchange = function () {
				var picked = field.getAttribute('data-id');
				entry.name = field.value;
				entry.id = picked ? parseInt(picked, 10) : 0;
				// AN EMPTIED BOX TAKES THE ROW OUT, which is how one is
				// deleted -- the same rule the Care Packages box keeps, and
				// the only one that needs no second button per row.
				if (!String(field.value).replace(/^\s+|\s+$/g, '')) {
					state.items.splice(i, 1);
					render();
				}
				saveExtra(id, state);
			};
			return row;
		}

		function plusRow() {
			var row = el('div', 'nwi-extra-plus');
			var plus = el('button', 'nwi-btn nwi-plus', '+');
			plus.type = 'button';
			plus.title = 'Add another item';
			plus.setAttribute('aria-label', 'add another item');
			plus.onclick = function (event) {
				event.preventDefault();
				state.items.push({ id: 0, name: '', many: 1 });
				render();
				var boxes = rows.querySelectorAll('.nwi-text');
				if (boxes.length) boxes[boxes.length - 1].focus();
			};
			row.appendChild(plus);
			return row;
		}

		// WHAT IS STOPPING IT SAVING, said where the host is looking. An
		// editor that silently writes nothing is the shape of bug this whole
		// feature's refusal rule exists to avoid, so the one case the page can
		// explain by itself is explained here.
		function sayState() {
			var unpicked = state.items.filter(function (e) {
				return !e.id && String(e.name || '').replace(/^\s+|\s+$/g, '');
			});
			if (unpicked.length) {
				says.textContent = 'Pick each item off the list — only'
					+ ' something you hold can be sent.';
				return;
			}
			// NOTHING NAMED YET, which is not the same as no rows: there
			// is always a row to type in now, so counting rows would have
			// this say the editor was full the moment it opened.
			var named = state.items.filter(function (e) { return e.id; });
			if (!named.length) {
				says.textContent = state.kind === 'mystery'
					? 'Name what gets sent instead. Nothing is saved until you do.'
					: 'Name what comes with it. Nothing is saved until you do.';
				return;
			}
			says.textContent = state.kind === 'mystery'
				? 'The winner is sent this instead, and nothing said in the'
					+ ' channel names it.'
				: 'The winner is sent this as well, and it is named when they'
					+ ' are announced.';
		}

		function render() {
			// ONE BOX IS ALWAYS OPEN once the prize is not an ordinary one.
			// COwliCK, 2026-12-09: "when a player makes a prize a mystery or
			// bonus prize, please immediately have the first drop down of
			// inventory stuff visible without having to hit the + button."
			// The + is for the SECOND item; making the host press it for the
			// first is asking them to press a button to be allowed to do the
			// only thing the editor is for.
			//
			// A blank row costs nothing downstream: saveExtra() sends only
			// rows with an id on them, so an untouched one is neither an
			// entry nor a reason to refuse. It is also what keeps the editor
			// on screen when the last item is cleared out of it.
			if (state.kind !== 'normal' && !state.items.length) {
				state.items.push({ id: 0, name: '', many: 1 });
			}
			rows.textContent = '';
			state.items.forEach(function (entry, i) {
				rows.appendChild(itemRow(entry, i));
			});
			rows.appendChild(plusRow());
			sayState();
		}

		render();
		return { node: wrap, render: render };
	}

	function drawShelf(into, s) {
		var body = box(into, TITLES.shelf);
		// The shelf's name is KoL's own, not ours, so it is not ours to put in
		// title case either -- which is the other reason it belongs in the
		// note rather than on the bar.
		note(body, '“' + s.shelfName + '” — ' + (s.shelfRead
			? countWord(s.shelf.length, 'item')
			: 'not read yet'));
		if (!s.shelf.length) {
			note(body, 'Stock the Display Case, then press Read the prize shelf.',
				'nwi-quiet');
			return;
		}
		// A PRIZE THAT CANNOT BE SENT STOPS THE PICKS, so say which one and
		// say it here, where the host is looking at the shelf. KoL will not
		// attach an ungiftable item to a kmail -- it sends the message empty
		// and KoLmafia calls that success -- so a player could win it and
		// receive nothing.
		if ((s.unmailable || []).length) {
			note(body, 'Take ' + (s.unmailable.length === 1 ? 'this' : 'these')
				+ ' out of the Display Case before opening the picks — '
				+ 'KoL will not mail ' + (s.unmailable.length === 1 ? 'it' : 'them')
				+ ': ' + s.unmailable.join(', '), 'nwi-warnline');
		}

		// PROMISED MORE THAN IS HELD, counted across the whole shelf. The same
		// bonus item on three prizes is three winners expecting it, and no one
		// row is wrong -- so this is the one thing about mystery and bonus
		// prizes that cannot be refused at the moment it is set, and has to be
		// said out loud instead. See nwiExtraPromised().
		(s.owing || []).forEach(function (o) {
			// NOT countWord(): "3 promiseds" is what pluralising the wrong
			// word in that sentence gets you, and it was on the page.
			note(body, o.name + ': ' + o.promised + ' promised across the'
				+ ' shelf, ' + o.have + ' in your inventory.', 'nwi-warnline');
		});

		// THE COUNT AGAINST THE PLAYERS, said out loud. A shelf shorter than
		// the roster is the host's decision to make and not a mistake, but it
		// should be one they made rather than one they discover.
		if (s.players > s.shelf.length) {
			note(body, countWord(s.players, 'player') + ', '
				+ countWord(s.shelf.length, 'prize') + '.', 'nwi-warnline');
		}

		// A FINISHED GAME IS NOT SET UP ANY MORE. Everything has been sent, so
		// a control offering to change what gets sent would do nothing -- and
		// the one button this page will not draw is one that does nothing.
		var mayEdit = s.phase !== 'done';
		if (mayEdit) loadItems();

		var table = el('table', 'nwi-table');
		s.shelf.forEach(function (p) {
			var tr = el('tr', p.who ? 'nwi-taken' : '');
			tr.appendChild(el('td', 'nwi-name',
				p.name + (p.count > 1 ? ' ×' + p.count : '')));
			tr.appendChild(el('td', 'nwi-pick nwi-quiet', p.who || ''));

			// WHAT THE HOST HAS SET IT UP AS: their working copy if one is
			// open, otherwise what the record says.
			var state = editing[p.id] || {
				kind: p.kind || 'normal',
				items: (p.extras || []).map(function (e) {
					return { id: e.id, name: e.name, many: e.many };
				})
			};

			if (!mayEdit) {
				tr.appendChild(el('td', 'nwi-kind nwi-quiet',
					state.kind === 'normal' ? '' : state.kind));
				table.appendChild(tr);
				return;
			}

			var cell = el('td', 'nwi-kind');
			var pick = el('select', 'nwi-kind-pick');
			pick.setAttribute('aria-label', p.name + ' — what kind of prize');
			KINDS.forEach(function (pair) {
				var opt = el('option', null, pair[1]);
				opt.value = pair[0];
				if (pair[0] === state.kind) opt.selected = true;
				pick.appendChild(opt);
			});
			cell.appendChild(pick);
			tr.appendChild(cell);
			table.appendChild(tr);

			// THE EDITOR IS BUILT EVEN WHEN IT IS HIDDEN, and shown rather
			// than drawn. Opening it by repainting the page would mean calling
			// draw() a second time on an answer it has already been given --
			// and draw() hands that answer's lines to sayThem(), which posts
			// them to the channel. Nothing on this page may be announced twice
			// for the sake of showing a box.
			var under = el('tr', 'nwi-extra-under');
			var wide = el('td');
			wide.colSpan = 3;
			var editor = extraEditor(p.id, state);
			wide.appendChild(editor.node);
			under.appendChild(wide);
			under.hidden = state.kind === 'normal';
			table.appendChild(under);

			pick.onchange = function () {
				state.kind = pick.value;
				if (state.kind === 'normal') {
					// ALWAYS SAVABLE, so it goes at once. This is how a
					// mystery is taken back off, and the record is append-only
					// -- the undo is a later line saying `normal`.
					delete editing[p.id];
					under.hidden = true;
					rowMove('extra', String(p.id), 'normal');
					return;
				}
				// NOTHING IS WRITTEN YET. A mystery or a bonus with nothing in
				// it is refused, so picking one opens the boxes and waits for
				// the first item.
				editing[p.id] = state;
				loadItems();
				editor.render();
				under.hidden = false;
				// AND THE CURSOR IS IN IT, so the list of what the host holds
				// is on screen the moment they pick a kind -- the box opens
				// its list on focus, so this is the whole of "visible without
				// having to hit the +". Safe against the three-second poll:
				// typingIn() already holds the repaint while anything inside
				// #nwi-body has the focus.
				var first = under.querySelector('.nwi-text');
				if (first) first.focus();
			};
		});
		body.appendChild(table);
	}

	function drawContested(into, s) {
		if (!s.contested.length) return;
		var body = box(into, TITLES.contested, 'nwi-story');
		note(body, countWord(s.contested.length, 'item')
			+ ' nobody gets — the raw material for the story.');
		var table = el('table', 'nwi-table');
		var tick = canAnnounce(s.phase);
		if (tick) headRow(table, ['announced', 'prize', 'who wanted it']);
		s.contested.forEach(function (c) {
			// STRUCK THROUGH ONCE THE HOST HAS SAID IT, which is the only thing
			// the tick does to the row it is on -- what it changes is what gets
			// announced, and that is not something a row can show.
			var tr = el('tr', c.announced ? 'nwi-struck' : '');
			if (tick) tr.appendChild(announcedCell(c));
			// BOTH CELLS COPY. The host writes the story out of this box and
			// the first thing they do with a group is retype it; the prize's
			// name is the other half of the sentence they are writing.
			tr.appendChild(copyCell('ci:' + c.key, c.item, 'nwi-name'));
			tr.appendChild(copyCell('cn:' + c.key, copyList(c), 'nwi-pick'));
			table.appendChild(tr);
		});
		body.appendChild(table);
	}

	// --- Everybody Wins It: the round on the table ---------------------------
	//
	// WHAT IS IN PLAY, A ROW A PRIZE, each with the one button that fits it:
	// one name on a prize is an announcement, several are a roll. The server
	// decides that from the record and refuses the other (see
	// nwiEwiContenders()); the page draws the same decision so the host is
	// never offered the wrong one.
	function drawEwiRound(into, s) {
		if (s.mode !== 'ewi' || !s.ewi) return;
		if (s.phase !== 'prizes' && s.phase !== 'tally') return;
		var e = s.ewi;
		var body = box(into, TITLES.round);

		// HOW THE GAME STANDS, in one line, because this is the box the host
		// reads between presses.
		note(body, (e.final ? 'The final round' : (e.round
			? 'Round ' + e.round : 'No round open yet'))
			+ ' — ' + countWord(e.playing, 'player') + ' still empty-handed, '
			+ countWord(e.leftovers, 'prize') + ' not given out.');

		// SAID AND NOT REFUSED. "Everybody wins" cannot hold with fewer
		// prizes than players, and whether to trim the roster or stock the
		// case is the host's to decide -- a script that refused here would be
		// deciding it for them, in the middle of a game.
		if (!e.enough) {
			note(body, 'Fewer prizes than players: somebody will go home with'
				+ ' nothing unless the shelf grows.', 'nwi-warnline');
		}

		if (e.rollDue) {
			// THE ONE THING ON A CLOCK. Drawn as its own line rather than as a
			// row with a button, because there is nothing to press: the page
			// asks for the die itself the moment it is due (see onEwiRoll).
			note(body, 'In the hat for ' + e.rollItem + ': '
				+ (e.rollNames || []).join(', ')
				+ ' — rolling 1d' + (e.rollNames || []).length
				+ landsIn(e.rollDue, s.now), 'nwi-warnline');
		}

		var inPlay = e.inPlay || [];
		if (!inPlay.length) {
			// WHAT TO DO NEXT, AND ONLY WHEN THERE IS SOMETHING TO DO. Two of
			// these used to name a press that was nowhere on the page:
			//
			//   - a record stuck in `tally` (nwiTallyUp's advance failed, and
			//     it says so in its own note) read "open round 1", and the
			//     round buttons are drawn in `prizes` alone;
			//   - a final round with an empty shelf -- which happens with
			//     fewer prizes than players, the case warned about above and
			//     deliberately not refused -- read the same thing.
			//
			// A host reading an instruction and finding no button to carry it
			// out has to work out which of them is wrong.
			var next = '';
			if (s.phase === 'tally') {
				next = 'the game is stuck in the tally — see the note above'
					+ ' the roster; the rounds run from the prizes stage.';
			} else if (e.rollDue) {
				next = '';
			} else if (!e.playing) {
				next = 'everybody still in the game has won something.';
			} else if (e.leftovers === 0) {
				next = countWord(e.playing, 'player') + ' still empty-handed'
					+ ' and nothing left on the shelf: stock the case and read'
					+ ' it again, or finish the game.';
			} else if (e.final) {
				next = 'the final round is open — press a prize below.';
			} else if (e.nextRound) {
				next = 'open round ' + e.nextRound + '.';
			} else {
				next = 'the final round is what is left.';
			}
			if (next) note(body, 'Nothing in play — ' + next);
			return;
		}
		var table = el('table', 'nwi-table');
		headRow(table, ['prize', 'who wants it', '']);
		inPlay.forEach(function (p) {
			var tr = el('tr', '');
			tr.appendChild(copyCell('ei:' + p.id, p.item, 'nwi-name'));
			tr.appendChild(copyCell('ew:' + p.id, p.who.join(', '), 'nwi-pick'));
			var act = el('td', 'nwi-send');
			// NO BUTTON AT ALL WHILE A ROLL IS PENDING, for the reason
			// drawEwiMoves() says nothing else then: the room is waiting on
			// one line.
			if (e.rollDue) {
				act.appendChild(el('span', 'nwi-quiet', 'waiting'));
			} else if (p.who.length === 1) {
				act.appendChild(button('Announce', function () {
					move('ewiaward', String(p.id));
				}, 'nwi-next'));
			} else {
				act.appendChild(button('Roll 1d' + p.who.length, function () {
					move('ewiroll', String(p.id));
				}, 'nwi-next'));
			}
			tr.appendChild(act);
			table.appendChild(tr);
		});
		body.appendChild(table);
	}

	// WHO HAS WON WHAT, which is this game's Winners box.
	//
	// ITS OWN FUNCTION RATHER THAN A BRANCH IN drawWinners(). That one reads
	// `announced` and offers the tick that decides what the scripted finish
	// says, and this game has neither: every winner here was announced as
	// they were drawn, by the host, a press at a time. What the two do share
	// is the Send button, and for its reason -- a kmail refused because the
	// item had been taken out of the case by hand is the commonest thing that
	// goes wrong on a prize night.
	function drawEwiWon(into, s) {
		if (s.mode !== 'ewi' || !s.ewi) return;
		var won = s.ewi.won || [];
		if (!won.length) return;
		var body = box(into, TITLES.winners);
		note(body, countWord(won.length, 'winner') + ' so far.');
		var table = el('table', 'nwi-table');
		headRow(table, ['winner', 'prize', 'how', 'sent']);
		won.forEach(function (w) {
			var tr = el('tr', '');
			// SHOWN, NOT `name`, for drawWinners()' reason: the row reads as
			// the host talks, and the Send button below still hands the real
			// KoL name back, because a prize addressed to a nickname goes to
			// nobody.
			tr.appendChild(copyCell('en:' + w.id, w.shown || w.name, 'nwi-name'));
			tr.appendChild(copyCell('ep:' + w.id, w.item, 'nwi-pick'));
			tr.appendChild(el('td', 'nwi-quiet', w.how === 'roll'
				? 'won a roll' + (w.round ? ' in round ' + w.round : '')
				: (w.round ? 'only one in round ' + w.round : 'the last one left')));
			// THE SAME FOUR-WAY READ AS drawWinners(), off the same row.
			// `sent` is the winner's whole `sent:` row, not a tick: its first
			// field is the state and sentWhy() pulls the reason a kmail was
			// refused out of the last one. A host whose send failed gets that
			// reason under the row, where it stays, rather than only in the
			// Results box that the next poll replaces.
			var act = el('td', 'nwi-send');
			if (w.sent && w.sent.indexOf('ok') === 0) {
				act.appendChild(el('span', 'nwi-quiet', 'sent' + sentMany(w.sent)));
			} else if (w.sent && w.sent.indexOf('dry') === 0) {
				act.appendChild(el('span', 'nwi-quiet', 'dry run' + sentMany(w.sent)));
			} else if (s.phase === 'prizes') {
				act.appendChild(button('Send', function () {
					move('send', w.name);
				}));
			} else {
				act.appendChild(el('span', 'nwi-quiet', w.sent ? 'not sent' : '—'));
			}
			// AND A WAY BACK, while the prize has not gone out. Drawn only in
			// `prizes` and only on an unsent row, because nwiEwiUnwin()
			// refuses it anywhere else and a button that cannot work is
			// worse than no button. It asks first: this is the one press
			// here that changes who is in the rest of the game.
			if (s.phase === 'prizes' && !(w.sent && (w.sent.indexOf('ok') === 0
					|| w.sent.indexOf('dry') === 0))) {
				act.appendChild(button('Undo', function () {
					if (!window.confirm('Take ' + w.item + ' back off '
							+ (w.shown || w.name) + '? They go back into the'
							+ ' game and it goes back on the shelf. The room'
							+ ' has already heard the announcement.')) return;
					move('ewiunwin', String(w.id));
				}, 'nwi-undo'));
			}
			tr.appendChild(act);
			table.appendChild(tr);
			var why = sentWhy(w.sent);
			if (why) {
				var wr = el('tr', '');
				var wc = el('td', 'nwi-why', why);
				wc.colSpan = 4;
				wr.appendChild(wc);
				table.appendChild(wr);
			}
		});
		body.appendChild(table);
	}

	function drawWinners(into, s) {
		if (!s.winners.length) return;
		var body = box(into, TITLES.winners);
		note(body, countWord(s.winners.length, 'winner') + '.');
		var table = el('table', 'nwi-table');
		var tick = canAnnounce(s.phase);
		if (tick) headRow(table, ['announced', 'winner', 'prize', 'sent']);
		s.winners.forEach(function (w) {
			var tr = el('tr', w.announced ? 'nwi-struck' : '');
			if (tick) tr.appendChild(announcedCell(w));
			// SHOWN, NOT `name`. The Send button below still hands `w.name`
			// back to the server -- a prize addressed to a nickname goes to
			// nobody -- but the row reads as the host talks, and so does what
			// the cell copies.
			tr.appendChild(copyCell('wn:' + w.key, w.shown || w.name, 'nwi-name'));
			tr.appendChild(copyCell('wi:' + w.key, w.item, 'nwi-pick'));
			var act = el('td', 'nwi-send');
			// "sending" MEANS A TRY THAT DID NOT FINISH, and it has to keep
			// its button. nwiSendPrize() writes it before calling the send and
			// only turns it into "ok" afterwards, because a failed send can
			// stop the script dead -- so this state is what a host is left
			// with when that happens, and it is the one that most needs a way
			// to try again.
			if (w.sent && w.sent.indexOf('ok') === 0) {
				act.appendChild(el('span', 'nwi-quiet', 'sent' + sentMany(w.sent)));
			} else if (w.sent && w.sent.indexOf('dry') === 0) {
				act.appendChild(el('span', 'nwi-quiet', 'dry run' + sentMany(w.sent)));
			} else if (s.phase === 'prizes') {
				if (w.sent && w.sent.indexOf('failed') === 0) {
					act.appendChild(el('span', 'nwi-warnline', 'failed '));
				} else if (w.sent && w.sent.indexOf('sending') === 0) {
					act.appendChild(el('span', 'nwi-warnline', 'did not finish '));
				}
				// THE LEFTOVERS. Reading the winners out sends every prize
				// with it, so this is normally never pressed -- it is for the
				// one whose item somebody had already taken out of the case,
				// and for a request that stopped halfway through a long list.
				act.appendChild(button('Send', function () {
					move('send', w.name);
				}));
			} else {
				// Past the prizes stage there is no button, so the state is
				// all the host gets -- and "not sent" is worth more than a
				// dash on the row of somebody who is still owed a prize.
				act.appendChild(el('span', 'nwi-quiet', w.sent ? 'not sent' : '—'));
			}
			tr.appendChild(act);
			table.appendChild(tr);

			// AND WHY IT DID NOT GO, under the row it is about.
			//
			// A ROW OF ITS OWN, because the reason is a sentence and the state
			// cell is a right-aligned sliver -- "could not take X out of your
			// Display Case for Y -- asked for 1 of the 1 on the shelf..." in
			// there would push the names off the table.
			//
			// FROM THE RECORD, NOT FROM THE MOVE. A failure used to live only
			// in the Results box, which the next three-second poll replaces --
			// so a host who pressed Send and looked away had no way back to
			// what it said. This is drawn from the winner's own `sent:` row,
			// so it survives the repaint, the next move, and closing the
			// console. That is the whole of what went wrong on 2026-12-06.
			var why = sentWhy(w.sent);
			if (!why) return;
			var note = el('tr', 'nwi-why');
			var cell = el('td', 'nwi-warnline', why);
			cell.colSpan = tick ? 4 : 3;
			note.appendChild(cell);
			table.appendChild(note);
		});
		body.appendChild(table);
	}

	// WHAT JUST HAPPENED STAYS UNTIL SOMETHING ELSE DOES. A plain poll carries
	// no `did`, and the page polls every three seconds -- so clearing this on
	// every answer meant the host pressed a button, saw the exact lines that
	// went out, and watched them disappear a moment later. In a dry run those
	// lines are the entire output.
	// --- Saying the channel lines ------------------------------------------------
	//
	// THE PAGE SAYS THEM, BECAUSE THE SCRIPT CANNOT. KoLmafia refuses
	// submitnewchat.php from a script: RuntimeLibrary.visit_url() asks
	// GenericRequest.shouldIgnore() first, and that ends "|| request
	// .isChatRequest", which is true for that URL. The call returns an empty
	// buffer and never reaches KoL -- measured on a vanilla r29485 install,
	// five announcements counted as sent, length 0 every time, nothing in the
	// channel, and a game played in front of people before anyone noticed.
	//
	// The relay browser's own chat window posts to exactly the same URL and
	// works, because mafia sees that as a request from a browser rather than
	// from a script. This page is in the relay browser. So nwi_chat.ash builds
	// the grafs and hands them over in `did.say`, and this says them.
	//
	// ONE AT A TIME, with the host's own gap between them. KoLmafia paces
	// outgoing chat not at all, KoL's own spam protection is the only other
	// limit, and opening a game says a line in every channel at once.
	//
	// IT STOPS AT THE FIRST REFUSAL rather than working through the rest. If
	// KoL would not take one line it will not take the next, and the useful
	// thing to do with that is tell the host once, not five times.
	// QUEUED, NEVER DROPPED. The first version of this returned early while a
	// send was still running, and a send is still running for the whole of the
	// gap AFTER its last line -- so a host pressing the next button within two
	// seconds lost that move's announcement entirely, with nothing said in the
	// channel and nothing on the page to say so. Measured in a real game: the
	// roster went out, the picks line pressed straight after it did not, and
	// the nudge a minute later did.
	//
	// So a new move's lines join the queue and the pump keeps going.
	var saying = false;
	var pending = [];
	var pendingGap = 0;
	var saidCount = 0;
	// The highest parked id taken off the queue, or -1 for none. Reported with
	// the count so the ASH side can clear them; 0 is a real id, which is why
	// "none" is -1 rather than 0. See toSay().
	var drainedUpto = -1;
	// Parked ids taken since this page loaded. Object.create(null) rather than
	// {}, so an id can never collide with something off Object.prototype --
	// the same trap that broke the history page's player index.
	var parkedHeld = Object.create(null);

	function postGraf(graf, then) {
		var url = '/submitnewchat.php?j=1&pwd=' + encodeURIComponent(root.nwiPwd)
			+ '&graf=' + encodeURIComponent(graf);
		var req = new XMLHttpRequest();
		req.open('GET', url, true);
		req.onreadystatechange = function () {
			if (req.readyState !== 4) return;
			if (req.status !== 200) { then(false, 'HTTP ' + req.status); return; }

			// A 200 IS NOT EVIDENCE THAT ANYTHING WAS SAID.
			// RelayRequest.handleChat() answers "HTTP/1.1 200 OK" whatever
			// happened -- including when ChatSender.sendMessage() returned ""
			// and sent nothing, which is what it does before KoLmafia's chat
			// has become literate. Treating that as said, counting it against
			// the daily cap and printing it as "exactly what went out" is the
			// same fault the whole page-says-it path exists to fix.
			var body = (req.responseText || '').replace(/^\s+|\s+$/g, '');
			if (!body) {
				then(false, 'KoLmafia said nothing back -- is its chat running?');
				return;
			}

			// With j=1 the body is KoL's own JSON. A CHANNEL LINE that went out
			// answers with an empty `output`, so words in there are KoL saying
			// why it did not -- but A COMMAND ANSWERS WITH WORDS WHEN IT
			// WORKS. "/kenneth 737" comes back "You understand the frequency to
			// be 737.0.", and reading that as a refusal stopped the queue and
			// dropped the three announcements queued behind it. Measured in a
			// real game: the radio tuned, and nothing was ever said in it.
			//
			// So the test applies only to a line addressed to a channel. KoL's
			// words are shown either way -- they are the host's to read.
			var answer = null;
			try { answer = JSON.parse(body); } catch (e) { answer = null; }
			var output = answer && answer.output
				? String(answer.output).replace(/<[^>]*>/g, '') : '';
			var toChannel = /^\/(talkie|clan|games|haiku|trade|newbie)\s/i.test(graf);
			then(!(output && toChannel), output);
		};
		req.send(null);
	}

	// Counted on the way back, never on the way out: the reason this whole
	// path exists is that the old one counted first and was wrong.
	function reportSaid() {
		// A drain is worth reporting even when nothing was said: a parked line
		// KoL refused still has to stop coming back, or it returns on every
		// poll for the rest of the game.
		if (saidCount <= 0 && drainedUpto < 0) return;
		var n = saidCount;
		var upto = drainedUpto;
		saidCount = 0;
		drainedUpto = -1;
		ask('sent', String(n), upto >= 0 ? String(upto) : null, function () {});
	}

	function sayNext() {
		if (!pending.length) {
			saying = false;
			reportSaid();
			return;
		}
		var item = pending.shift();
		var graf = item.graf;
		// TAKEN IS TAKEN, recorded before the attempt rather than after it.
		// Whether KoL accepts this or not, it must not be offered again; the
		// refusal goes on the page the same way a move's refused line does.
		if (item.parked >= 0 && item.parked > drainedUpto) {
			drainedUpto = item.parked;
		}
		postGraf(graf, function (ok, why) {
			// Looked up per line rather than held: every move rebuilds the
			// Results box, so a handle taken when the queue started would be
			// pointing at a box that is no longer on the page.
			var into = document.querySelector('#nwi-said .nwi-box-body');
			if (into) {
				if (ok) into.appendChild(el('pre', 'nwi-line', graf));
				else into.appendChild(el('p', 'nwi-warnline',
					'not said: ' + graf + (why ? ' — ' + why : '')));
			}
			if (!ok) {
				// Stops, and drops what is queued behind it: if KoL would not
				// take this line it will not take the next, and five copies of
				// one refusal are no more use than one.
				pending = [];
				saying = false;
				reportSaid();
				return;
			}
			saidCount = saidCount + 1;
			setTimeout(sayNext, pendingGap);
		});
	}

	function sayThem(answer) {
		var lines = notYetHeld(toSay(answer), parkedHeld);
		if (!lines.length) return;

		pendingGap = Math.max(0, Number(answer.sendGap) || 0) * 1000;
		for (var i = 0; i < lines.length; i++) {
			if (lines[i].parked >= 0) parkedHeld[lines[i].parked] = true;
			pending.push(lines[i]);
		}
		if (saying) return;
		saying = true;
		sayNext();
	}

	// --- The clock ----------------------------------------------------------------
	//
	// NOTHING USED TO ADVANCE ON ITS OWN. That was deliberate and it is gone:
	// a thirty minute signup was five button presses, none of which asked the
	// host to decide anything.
	//
	// IT LIVES ON THE PAGE BECAUSE THE PAGE IS THE ONLY THING THAT CAN SPEAK.
	// mafia refuses submitnewchat.php from a script, so a warning sent by the
	// ASH side would advance the game and say nothing -- see sayThem(). The
	// cost is real and worth writing down: with no page open, a game does not
	// advance at all. It sits in signups until somebody opens one.
	//
	// WHICH IS WHY THIS ASKS WHETHER A THING IS DUE, never whether three
	// seconds have passed. A page opened ten minutes late fires at once; a
	// backgrounded tab, which browsers throttle to about a poll a minute, fires
	// late rather than never. nwiWarningDue() answers the smallest rung still
	// true and sending it marks the larger ones as said, so catching up is one
	// line and not five.
	//
	// Two consoles open at once are safe without anything here: a second
	// warning is refused by nwiWarned() and a second close by the phase.
	function onTheClock(answer) {
		if (answer.phase !== 'signups') return;
		// Something of ours is already in flight, or lines are still going out.
		// Not a guard against duplicates -- the server has those -- but against
		// a move and its own announcement overlapping.
		if (moving || saying) return;

		// A warning first, always: it says the game is open, which is true
		// whether or not anyone pressed anything, and it is not behind a tick.
		if (answer.warningDue) { move('warn'); return; }

		if (!answer.autoClose) return;
		if (answer.closeAt && answer.now >= answer.closeAt) move('close');
	}

	// THE SCRIPTED FINISH'S CLOCK, beside the signup ladder's and for the same
	// reason: the page is the only thing that can speak, so the page is the
	// only thing that can decide a line goes out now.
	//
	// IT ASKS WHETHER A STEP IS DUE and nothing else -- the server holds the
	// timestamp and refuses a step that is not due, so a console opened in the
	// middle of a run picks it up on its first poll and two consoles cannot
	// each say the next line. A backgrounded tab polls about once a minute,
	// which makes the finish slow rather than wrong.
	//
	// `saying` MATTERS HERE. A step hands back one line for the queue to say,
	// and asking for the next while that one is still going out would put two
	// in the queue with the page's own send gap between them instead of the
	// host's thirty seconds.
	function onComplete(answer) {
		if (!answer.completing) return;
		if (moving || saying) return;
		if (answer.completeDue && answer.now < answer.completeDue) return;
		move('completestep');
	}

	// THE ROLL'S CLOCK, beside the signup ladder's and the scripted finish's,
	// and for their reason: the page is the only thing that can speak, so the
	// page is the only thing that can decide a line goes out now.
	//
	// THE SERVER STILL DECIDES WHETHER IT IS DUE. nwiEwiReveal() refuses a
	// reveal that is early, so a console opened mid-pause picks the roll up on
	// its first poll and two consoles cannot both roll it. A backgrounded tab
	// polls about once a minute, which makes the pause longer than a minute
	// rather than wrong -- and the pause is for anticipation, so longer is the
	// harmless direction.
	//
	// `saying` MATTERS HERE for nwiEwiReveal()'s own reason: the reveal hands
	// back a line and sends a prize, and asking for it while the tie
	// announcement is still going out would put the answer in the queue behind
	// its own question.
	function onEwiRoll(answer) {
		if (answer.mode !== 'ewi' || !answer.ewi) return;
		if (answer.phase !== 'prizes') return;
		if (moving || saying) return;
		if (!answer.ewi.rollDue) return;
		if (answer.now < answer.ewi.rollDue) return;
		move('ewireveal', null, undefined, true);
	}

	function drawSaid(s) {
		if (!s.did) return;
		var at = document.getElementById('nwi-said');
		at.innerHTML = '';
		// KoL's own "Results:" box, which is what this is: the outcome of the
		// thing just pressed.
		var body = box(at, TITLES.results);
		// BOTH, WHEN THERE ARE BOTH. A move can half-succeed now -- the
		// winners went out and one prize would not send -- and an `else if`
		// showed whichever half came first and hid the other. The note says
		// what happened and the warning says what did not.
		if (s.did.note) body.appendChild(el('p', 'nwi-note', s.did.note));
		if (s.did.why) body.appendChild(el('p', 'nwi-warnline', s.did.why));
		// EXACTLY WHAT WENT OUT, not a tick. The host is the one whose name is
		// on these lines, and in a dry run it is the only way to read them.
		(s.did.said || []).forEach(function (line) {
			body.appendChild(el('pre', 'nwi-line', line));
		});
	}

	function drawSettings(s) {
		var at = document.getElementById('nwi-settings');
		// Every setting here that is not a tick is a text field, so this is
		// the box the three-second repaint used to make unusable. See
		// typingIn().
		if (typingIn(at, document.activeElement)) return;
		at.innerHTML = '';
		// Folded by default: it is the one section a host opens on purpose
		// rather than reads, and it is at the bottom of a long page.
		if (!(TITLES.settings in folded)) folded[TITLES.settings] = true;
		var body = box(at, TITLES.settings);

		// WHICH GAME THE NEXT ONE IS, first in the box because it is the one
		// setting that decides what every other line in it will say.
		//
		// RADIOS AND NOT A TICK. "Everybody Wins It [ ]" would make one game
		// the absence of the other; they are two games.
		//
		// AND LOCKED WHILE ONE IS RUNNING. COwliCK, 2026-12-13, asked whether
		// the mode is fixed before signups: "yes before signup". The server
		// already behaves that way -- nwiOpen() writes the mode into the
		// record and nothing reads the preference again -- so a host switching
		// this mid-game would change nothing and be told nothing. Disabled,
		// with the running game's own mode named under it.
		var modes = el('div', 'nwi-setting');
		modes.appendChild(el('span', 'nwi-label', 'The game'));
		var running = s.phase !== 'idle' && s.phase !== 'done';
		[['nwi', 'Nobody Wants It'], ['ewi', 'Everybody Wins It']].forEach(
			function (row) {
				var pick = el('label', 'nwi-mode');
				var radio = el('input');
				radio.type = 'radio';
				radio.name = 'nwi-mode';
				radio.checked = (s.modePref || 'nwi') === row[0];
				radio.disabled = running;
				radio.onchange = function () {
					if (radio.checked) setPref('nwiMode', row[0]);
				};
				pick.appendChild(radio);
				pick.appendChild(el('span', null, ' ' + row[1]));
				modes.appendChild(pick);
			});
		body.appendChild(modes);
		if (running) {
			note(body, 'A game is running as '
				+ (s.mode === 'ewi' ? 'Everybody Wins It' : 'Nobody Wants It')
				+ ' — the next one is chosen once this one is finished.',
				'nwi-quiet');
		}

		var dry = el('label', 'nwi-setting');
		var tick = el('input');
		tick.type = 'checkbox';
		tick.checked = !!s.dryRun;
		// Not move(), which takes one move name: `set` carries a setting and a
		// value, so this calls the endpoint directly.
		tick.onchange = function () {
			setPref('nwiDryRun', tick.checked ? 'true' : 'false');
		};
		dry.appendChild(tick);
		dry.appendChild(el('span', null, ' Dry run — print every line instead of saying it'));
		body.appendChild(dry);

		// WHERE IT IS SAID. A TABLE, because there are two different questions
		// about each channel and a tick can only answer one of them:
		//
		//   announce -- does this channel hear the game open, the warnings and
		//               the close;
		//   play in  -- is this where the game actually IS, which is the roster,
		//               the pick instruction, the nudges, the kicks and the
		//               winners, and there is exactly one of them.
		//
		// That second one used to be "whichever channel is ticked first", which
		// decided where a host's game happened with nothing on the page saying
		// so. A radio says it.
		//
		// The play-in row's tick is drawn on and disabled: that channel is
		// announced to whether or not it is ticked, because the game is there.
		// See nwiAnnounce() in nwi_chat.ash, which has the same rule.
		var on = s.channels || {};
		var channels = el('table', 'nwi-channels');
		var head = el('tr');
		head.appendChild(el('th', null, 'channel'));
		head.appendChild(el('th', null, 'announce'));
		head.appendChild(el('th', null, 'play in'));
		channels.appendChild(head);

		CHANNELS.forEach(function (row) {
			var home = s.playIn === row.channel;
			var tr = el('tr');

			var name = el('td', 'nwi-channel-name');
			name.appendChild(el('span', null, '/' + row.channel));
			// The frequency is /talkie's and nowhere else's, so it sits on that
			// row rather than as a setting of its own further down the box.
			// KoL's /talkie is a radio and this is which station.
			if (row.channel === 'talkie') {
				var freq = el('input', 'nwi-freq');
				freq.value = s.talkieFrequency || '';
				freq.onchange = function () {
					setPref('nwiTalkieFrequency', freq.value);
				};
				name.appendChild(freq);
			}
			tr.appendChild(name);

			var says = el('td');
			var mark = el('input');
			mark.type = 'checkbox';
			mark.checked = home || !!on[row.channel];
			mark.disabled = home;
			if (home) {
				mark.title = 'The game is played here, so it is always announced here.';
			}
			mark.onchange = function () {
				setPref(row.pref, mark.checked ? 'true' : 'false');
			};
			says.appendChild(mark);
			tr.appendChild(says);

			var plays = el('td');
			var radio = el('input');
			radio.type = 'radio';
			radio.name = 'nwi-play-in';
			radio.checked = home;
			radio.onchange = function () {
				if (radio.checked) setPref(PLAY_IN_PREF, row.channel);
			};
			plays.appendChild(radio);
			tr.appendChild(plays);

			channels.appendChild(tr);
		});
		body.appendChild(channels);

		var auto = el('label', 'nwi-setting');
		var autoTick = el('input');
		autoTick.type = 'checkbox';
		autoTick.checked = !!s.autoClose;
		autoTick.onchange = function () {
			setPref('nwiAutoClose', autoTick.checked ? 'true' : 'false');
		};
		auto.appendChild(autoTick);
		auto.appendChild(el('span', null, ' Close signups on their own when the time is up'));
		body.appendChild(auto);

		// LETTING PLAYERS NAME THEMSELVES. Off, the command is not a command:
		// the message falls through and is read as a signup or a pick, which
		// is what it did before the command existed.
		var nick = el('label', 'nwi-setting');
		var nickTick = el('input');
		nickTick.type = 'checkbox';
		nickTick.checked = !!s.nickCommandOn;
		nickTick.onchange = function () {
			setPref('nwiNickCommandOn', nickTick.checked ? 'true' : 'false');
		};
		nick.appendChild(nickTick);
		nick.appendChild(el('span', null,
			' Let players set their own nickname with '
			+ (s.nickCommand || '!nick') + ' <name>'));
		body.appendChild(nick);

		// LETTING PLAYERS ASK FOR THE PRIZE LIST, the same shape as the tick
		// above and off in the same way: the message falls through and is read
		// as a signup or a pick rather than being refused. It also decides
		// whether the picks announcement offers the command at all --
		// nwiPicksOpen() reads the same setting.
		var shelfAsk = el('label', 'nwi-setting');
		var shelfTick = el('input');
		shelfTick.type = 'checkbox';
		shelfTick.checked = !!s.shelfCommandOn;
		shelfTick.onchange = function () {
			setPref('nwiShelfCommandOn', shelfTick.checked ? 'true' : 'false');
		};
		shelfAsk.appendChild(shelfTick);
		shelfAsk.appendChild(el('span', null,
			' Let players ask for the prize list by kmail with '
			+ (s.shelfCommand || '!shelf')));
		body.appendChild(shelfAsk);

		// --- The host's own name -------------------------------------------
		//
		// TICKS AND NOT A FIELD, for the reason the whole box exists: these
		// are settings, not moves, and a move belongs in a stage row where a
		// host is looking for one. Rotation changes nothing about a game.
		var nameRotate = el('label', 'nwi-setting');
		var rotateTick = el('input');
		rotateTick.type = 'checkbox';
		rotateTick.checked = !!s.proclaimOn;
		rotateTick.onchange = function () {
			setPref('nwiProclaimRotate', rotateTick.checked ? 'true' : 'false');
		};
		nameRotate.appendChild(rotateTick);
		nameRotate.appendChild(el('span', null,
			' Move my name proclamation on each time I say anything'));
		body.appendChild(nameRotate);

		var nameNone = el('label', 'nwi-setting');
		var noneTick = el('input');
		noneTick.type = 'checkbox';
		noneTick.checked = !!s.proclaimNone;
		noneTick.onchange = function () {
			setPref('nwiProclaimNone', noneTick.checked ? 'true' : 'false');
		};
		nameNone.appendChild(noneTick);
		nameNone.appendChild(el('span', null,
			' ...and let the plain name be one of the turns'));
		body.appendChild(nameNone);

		// A ROTATION WITH NOTHING TO ROTATE BETWEEN says so, because it does
		// nothing and otherwise says nothing: the hook is deliberately silent
		// (it runs on the chat script's queue, where a line would arrive
		// detached from anything the host did), so this box is where a host
		// finds out.
		//
		// ONLY WHEN THE COUNT IS KNOWN. proclaimTurns is -1 when the server's
		// cache is empty, which is not the same as "nothing to rotate
		// between" -- warning about something unknown is worse than not
		// warning at all. `nwi proclaim` in the gCLI fills the cache.
		if (s.proclaimOn && s.proclaimTurns >= 0 && s.proclaimTurns < 2) {
			body.appendChild(el('div', 'nwi-careful',
				'Nothing to rotate between: own another proclamation, or let'
				+ ' the plain name be one of the turns.'));
		}

		[['nwiShelfName', 'Display Case shelf', s.shelfName],
		 ['nwiPlayerCap', 'Player cap (0 = unlimited)', String(s.cap)],
		 ['nwiSignupMinutes', 'Signups run for (minutes)', String(s.signupMinutes)],
		 ['nwiAnnounceEvery', 'Say it again every (minutes, 0 = only the final)',
			String(s.announceEvery)],
		 ['nwiNudgeAfterMinutes', 'Quiet before a nudge for picks (minutes, 0 = at once)',
			String(s.nudgeAfter)],
		 ['nwiTypoMax', 'Letters a pick may be wrong (0 = exact only)', String(s.typoMax)],
		 ['nwiNearCount', 'Suggestions on a rejection', String(s.nearCount)],
		 ['nwiCompleteGapSeconds',
			// THE N IN THE BUTTONS. The row beside Read Losers and Read
			// Winners (SLOW) shows this number but cannot edit it -- a field
			// there is wiped by the three-second repaint -- so this is where
			// it is changed, and the label says which presses it governs. The
			// floor is stated for nwiRollPauseSeconds()' reason below: 0 does
			// not mean "no pause".
			'Pause between the lines of a slow read (seconds, least 1)',
			String(s.completeGap)],
		 ['nwiRollPauseSeconds',
			// THE FLOOR AND THE MID-PAUSE RULE, both in the label, because
			// the field is the one a host reaches for mid-game: 0 does not
			// mean "no pause" (nwiRollPauseSeconds() floors it at 1), and the
			// due moment is this value added to the moment the tie was
			// announced, so changing it while a roll is waiting moves that
			// roll -- forward, and possibly into the past, which lands the
			// die on the console's next poll.
			'Everybody Wins It: pause before a roll (seconds, least 1;'
				+ ' changing it moves a roll already waiting)',
			String(s.rollPause)]
		].forEach(function (row) {
			var wrap = el('label', 'nwi-setting');
			wrap.appendChild(el('span', 'nwi-label', row[1]));
			var field = el('input', 'nwi-text');
			field.value = row[2];
			field.onchange = function () {
				setPref(row[0], field.value);
			};
			wrap.appendChild(field);
			body.appendChild(wrap);
		});

		// WITHOUT A CEILING WHEN THERE IS NO CEILING. "0 of 0" reads as a cap
		// of none rather than as no cap at all, and the count on its own is
		// still worth showing -- knowing how much has been said is useful
		// without a number that stops the game.
		body.appendChild(el('p', 'nwi-quiet', s.sendCap > 0
			? 'Said today: ' + s.sentToday + ' of ' + s.sendCap
			: 'Said today: ' + s.sentToday));
	}

	function draw(answer) {
		if (!answer || !answer.ok) {
			setStatus(answer && answer.error ? answer.error : 'no answer');
			return;
		}
		var stage = stageOf(answer.phase, answer.mode);
		var head = stage.title;
		if (answer.phase === 'signups') {
			var left = countdown(answer.closeAt, answer.now);
			if (left) head += ' — ' + left;
		}
		setStatus(head);

		var dry = document.getElementById('nwi-dry');
		dry.textContent = answer.dryRun ? 'DRY RUN' : '';
		dry.className = answer.dryRun ? 'nwi-dry-on' : '';

		// NO GUARD, because there is nothing in here to type in: this row is
		// buttons and a label since the minutes box became the label. The two
		// regions below hold fields and still need one. See typingIn().
		var moves = document.getElementById('nwi-moves');
		moves.innerHTML = '';
		drawMoves(moves, answer);

		drawSaid(answer);
		// After the Results box exists, so the lines land inside it as they go.
		sayThem(answer);
		onTheClock(answer);
		onComplete(answer);
		onEwiRoll(answer);

		// THE THIRD REGION THAT HOLDS A TEXT BOX, since the roster grew a
		// nickname a row. Without this, typing one would be thrown away by the
		// next three-second repaint along with the focus -- which is exactly
		// the bug that made the settings box unusable. See typingIn().
		var body = document.getElementById('nwi-body');
		if (!typingIn(body, document.activeElement)) {
			body.innerHTML = '';
			if (answer.phase !== 'idle') {
				drawRoster(body, answer);
				drawShelf(body, answer);
				// THE ROUND ABOVE THE SHELF WOULD BE BETTER and is not worth
				// the churn: the shelf is where the host looks while they are
				// stocking it, and by the time the rounds run they are reading
				// the box the buttons are in. Both are foldable, and the page
				// remembers which (see box()).
				drawEwiRound(body, answer);
				drawEwiWon(body, answer);
				drawContested(body, answer);
				drawWinners(body, answer);
			}
		}
		drawSettings(answer);
	}

	function start() {
		poll();
		// Every three seconds. A game moves at the speed people type, and the
		// endpoint reads one small file.
		timer = setInterval(poll, 3000);
	}

	if (document.readyState === 'loading') {
		document.addEventListener('DOMContentLoaded', start);
	} else {
		start();
	}
}(typeof window !== 'undefined' ? window : this));
