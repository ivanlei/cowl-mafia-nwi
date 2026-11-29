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
	// idle AND done KEEP THEIR PLAIN ENGLISH. Those two stage names are
	// internal words rather than anything a host would say, and "Idle" and
	// "Done" as headings would be a worse page, not a better-matching one.
	// Every other stage's name is a real word about the game, and says it.
	var STAGES = {
		idle: {
			title: 'No game running',
			moves: [],
			out: { to: 'open', label: 'Open signups', arg: 'minutes' }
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
		tally: {
			// WAS "Picks closed", which named the stage that had just ENDED.
			// Worse, `closed` above is already "Signups closed", so two
			// different stages both read as "<something> closed" and the one
			// the game was actually in was the one not named.
			title: 'The tally',
			moves: [],
			out: { to: 'winners', label: 'Read the winners out and send the prizes' }
		},
		prizes: {
			title: 'Sending prizes',
			// Pressing it again re-reads the list and sends whatever is still
			// owed -- nwiSendPrize() refuses a second send to the same winner,
			// so this is the way back from a request that stopped halfway.
			moves: [{ to: 'winners', label: 'Read them out again and send any left' }],
			out: { to: 'finish', label: 'Finish the game' }
		},
		done: {
			title: 'Game finished',
			moves: [],
			out: { to: 'open', label: 'Open another', arg: 'minutes' }
		}
	};

	function stageOf(phase) {
		return STAGES[phase] || STAGES.idle;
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
		settings: 'Settings',
		history: 'Every Game So Far'
	};

	// "1 player", "2 players" -- so that no bar or note ever reads "spot(s)".
	function countWord(n, word) {
		return n + ' ' + word + (n === 1 ? '' : 's');
	}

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

	// HOW MANY WENT, off the record's own row, as " \u00d730".
	//
	// The row is "ok|11107|30": state, item id, and how big the send was. A
	// row from before 2026-11-29 has only two fields and a single prize has
	// nothing worth saying, so both come back empty rather than as "\u00d71"
	// -- a host scanning the winners list wants the surprising number to be
	// the only one on it.
	function sentMany(row) {
		var bits = String(row || '').split('|');
		if (bits.length < 3) return '';
		var many = parseInt(bits[2], 10);
		if (!(many > 1)) return '';
		return ' \u00d7' + many;
	}

	// --- Copying a list of names ---------------------------------------------
	//
	// WHAT GOES ON THE CLIPBOARD for one contested prize: the names as the
	// host says them, which is what the row prints. `shown` is the server's
	// nicknamed list and `who` its KoL one; the fallback is there because a
	// page is cached by the relay browser and may be a version ahead of the
	// scripts answering it.
	function copyList(row) {
		if (!row) return '';
		return String(row.shown || row.who || '');
	}

	// A NON-SECURE CONTEXT IS NOT THE ONLY WAY THIS FAILS. The relay browser
	// serves from http://127.0.0.1, which IS a secure context, so
	// navigator.clipboard is usually there -- but it is absent in some
	// WKWebViews and refuses without a user gesture in others, and this page
	// is read in a WKWebView as often as not. So the old execCommand route is
	// kept as a fallback and the caller is told WHICH happened, because a
	// button that says "Copied" when nothing was copied is worse than one that
	// admits it.
	function copyFallback(text) {
		try {
			var ta = document.createElement('textarea');
			ta.value = text;
			ta.setAttribute('readonly', '');
			// Off-screen rather than hidden: a display:none textarea cannot be
			// selected, and an unselected one copies nothing.
			ta.style.position = 'fixed';
			ta.style.top = '0';
			ta.style.opacity = '0';
			document.body.appendChild(ta);
			ta.select();
			ta.setSelectionRange(0, text.length);
			var ok = document.execCommand('copy');
			document.body.removeChild(ta);
			return ok;
		} catch (e) {
			return false;
		}
	}

	function copyText(text, then) {
		if (!text) { then(false); return; }
		if (navigator.clipboard && navigator.clipboard.writeText) {
			navigator.clipboard.writeText(text).then(
				function () { then(true); },
				function () { then(copyFallback(text)); });
			return;
		}
		then(copyFallback(text));
	}

	// WHICH ROW SAYS IT COPIED, AND FOR HOW LONG.
	//
	// Kept out here rather than on the element, because the page repaints
	// every three seconds and a flash written onto a node is wiped by the next
	// poll -- which in practice meant the host saw "Copied" for whatever was
	// left of the current tick, sometimes nothing at all. The draw reads this,
	// so a repaint puts the flash back instead of taking it away. Same reason
	// `folded` lives out here.
	// THE NAMES STAY PUT and the word goes beside them. A button whose label
	// is replaced by "Copied" throws away the thing the host was reading,
	// which is the names they clicked for; and a row that changes width makes
	// the whole list jump.
	//
	// A FAILURE SAYS SO. "Copied" over a clipboard that did not take it is
	// worse than no button at all -- the host pastes an hour-old list into the
	// channel and never finds out why.
	function copyMark(cell, btn, state) {
		var old = cell.querySelector('.nwi-copy-said');
		if (old) cell.removeChild(old);
		btn.className = state ? 'nwi-copy nwi-copy-' + state : 'nwi-copy';
		if (!state) return;
		var span = el('span', 'nwi-copy-said '
			+ (state === 'ok' ? 'nwi-copied' : 'nwi-warnline'),
			state === 'ok' ? ' Copied' : ' Not copied \u2014 select it by hand');
		cell.appendChild(span);
	}

	var copied = { key: '', when: 0, ok: false };
	var COPIED_FOR = 2200;

	// THE MARK IS WORKED OUT FROM WHAT IT IS GIVEN, not from the variable
	// above. The variable is state the page owns and a test cannot reach, so a
	// check against it could only assert that nothing has happened yet -- see
	// the hollow version of this that was written first. Passed in, the rule
	// itself is checkable: which key, how long ago, and which answer.
	function copiedMark(mark, key, now) {
		if (!mark || !key || key !== mark.key) return '';
		if ((now - mark.when) > COPIED_FOR) return '';
		return mark.ok ? 'ok' : 'no';
	}

	function copiedState(key, now) {
		return copiedMark(copied, key, now);
	}

	// EITHER NAME FINDS THEM. A player is listed under what the host calls
	// them, and a host typing the name they just read in chat was finding
	// nothing at all -- so `alt` carries KoL's own name and is matched the
	// same way. An item has no alt: it has only the one name.
	//
	// WHICHEVER NAME MATCHED is what the prefix ranking is about, so typing
	// "ragon" ranks "DocR" by where it hit in "Dr Ragon" and not by the word
	// on the button. A prefix match ranks above a substring one, which is not
	// a nicety: two items on record are named "1" and "0", so typing "1"
	// otherwise buries every item whose name merely contains a 1.
	//
	// Out here rather than inside the finder because a rule buried in a
	// closure can only be checked by driving a browser, and this one has four
	// cases that a test should be able to state in a line each.
	function nameHit(o, q) {
		var i = o.name.toLowerCase().indexOf(q);
		if (i >= 0) return i;
		if (!o.alt) return -1;
		var j = o.alt.toLowerCase().indexOf(q);
		return j < 0 ? -1 : j;
	}

	function rankNames(options, typed) {
		var q = String(typed || '').toLowerCase();
		return options.filter(function (o) {
			return nameHit(o, q) >= 0;
		}).sort(function (a, b) {
			var ap = nameHit(a, q) === 0 ? 0 : 1;
			var bp = nameHit(b, q) === 0 ? 0 : 1;
			if (ap !== bp) return ap - bp;
			// Then whoever has more of them: a player with nine games is more
			// likely the one being looked for than one with a single game.
			if (a.n !== b.n) return b.n - a.n;
			return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1;
		}).slice(0, 40);
	}

	if (typeof module !== 'undefined' && module.exports) {
		module.exports = { STAGES: STAGES, stageOf: stageOf, TITLES: TITLES,
			countWord: countWord, REMOVABLE: REMOVABLE, canRemove: canRemove,
			countdown: countdown, warningLabel: warningLabel,
			sentMany: sentMany,
			copyList: copyList, copiedMark: copiedMark,
			rankNames: rankNames,
			COPIED_FOR: COPIED_FOR,
			CHANNELS: CHANNELS, typingIn: typingIn,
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
	var polling = false;
	var timer = null;

	function ask(what, arg, value, then) {
		var url = '/nwi_api.ash?pwd=' + encodeURIComponent(root.nwiPwd);
		if (what) url += '&do=' + encodeURIComponent(what);
		if (arg !== undefined && arg !== null && arg !== '') {
			url += '&arg=' + encodeURIComponent(arg);
		}
		if (value !== undefined && value !== null) {
			url += '&value=' + encodeURIComponent(value);
		}
		var req = new XMLHttpRequest();
		req.open('GET', url, true);
		req.onreadystatechange = function () {
			if (req.readyState !== 4) return;
			var answer;
			try {
				answer = JSON.parse(req.responseText);
			} catch (e) {
				// KoLmafia serves a relay script that will not compile as an
				// empty response, so this is the shape a broken install takes.
				answer = { ok: false, error: 'The script did not answer. Is it installed?' };
			}
			then(answer);
		};
		req.send();
	}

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
		kick: 'kicking, and opening their spots…'
	};

	function move(what, arg) {
		if (moving) return;
		moving = true;
		setStatus(BUSY[what] || 'working…');
		ask(what, arg, null, function (answer) {
			moving = false;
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
	function rowMove(what, arg, value, tries) {
		var left = tries === undefined ? 40 : tries;
		if (moving) {
			if (left <= 0) { setStatus('busy -- that change was not saved'); return; }
			setTimeout(function () { rowMove(what, arg, value, left - 1); }, 250);
			return;
		}
		moving = true;
		ask(what, arg, value, function (answer) {
			moving = false;
			draw(answer);
		});
	}

	// A setting is a move too -- it carries a name and a value rather than one
	// move name, which is the only reason it does not go through move().
	function setPref(name, value) {
		rowMove('set', name, value);
	}

	// --- Drawing ----------------------------------------------------------------

	function el(tag, cls, text) {
		var node = document.createElement(tag);
		if (cls) node.className = cls;
		if (text !== undefined) node.textContent = text;
		return node;
	}

	function setStatus(text) {
		var at = document.getElementById('nwi-stage');
		if (at) at.textContent = text;
	}

	// --- A section box -------------------------------------------------------
	//
	// KoL's blue bar over a blue-bordered body, as a <details> so that tapping
	// the bar folds the section -- see nwi_relay.css for the markup it is
	// imitating and why it is not a table.
	//
	// WHICH SECTIONS ARE FOLDED IS REMEMBERED HERE, and it has to be: this
	// page redraws its whole body every three seconds, so a section the host
	// folded would unfold itself on the next poll and the folding would be
	// useless. Kept by title, in memory only -- reopening the page opens
	// everything again, which is the right default for a console whose point
	// is to show the state of a game.
	var folded = {};

	function box(into, title, cls) {
		var outer = el('details', 'nwi-box' + (cls ? ' ' + cls : ''));
		outer.open = !folded[title];
		outer.appendChild(el('summary', null, title));
		outer.addEventListener('toggle', function () {
			folded[title] = !outer.open;
		});
		var body = el('div', 'nwi-box-body');
		outer.appendChild(body);
		into.appendChild(outer);
		return body;
	}

	// The line a section says about itself, first thing in its body.
	function note(into, text, cls) {
		into.appendChild(el('p', cls || 'nwi-box-note', text));
	}

	function button(label, onClick, cls) {
		var b = el('button', 'nwi-btn' + (cls ? ' ' + cls : ''), label);
		b.onclick = onClick;
		return b;
	}

	function drawMoves(into, s) {
		var stage = stageOf(s.phase);

		stage.moves.forEach(function (m) {
			var label = m.label;
			// The warning's own label says which one, since "send the warning
			// that is due" is not an answer to "which warning".
			if (m.to === 'warn') {
				var which = warningLabel(s.warningDue);
				if (!which) return;          // none due: no button at all
				label = which;
			}
			into.appendChild(button(label, function () { move(m.to); },
				m.warn ? 'nwi-careful' : ''));
		});

		var out = stage.out;
		if (out) {
			var arg = null;
			if (out.arg === 'minutes') {
				// Prefilled from nwiSignupMinutes, the host's usual. Typing
				// over it changes THIS game only -- the setting is in the
				// Settings box, where changing it changes every game after.
				// `mins`, not `box`: a var named box here shadows the
				// box() section builder for the whole of drawMoves, since
				// declarations hoist. Harmless only until somebody calls it.
				var mins = el('input', 'nwi-minutes');
				mins.type = 'number';
				mins.value = String(s.signupMinutes || 30);
				mins.min = '1';
				mins.id = 'nwi-open-minutes';
				into.appendChild(el('span', 'nwi-label', 'signups open for'));
				into.appendChild(mins);
				into.appendChild(el('span', 'nwi-label', 'minutes'));
			}
			into.appendChild(button(out.label, function () {
				var mins = document.getElementById('nwi-open-minutes');
				move(out.to, mins ? mins.value : arg);
			}, 'nwi-next'));
		}

		if (s.phase !== 'idle' && s.phase !== 'done') {
			into.appendChild(button('Abandon', function () {
				if (window.confirm('Abandon this game? Nothing is sent and nothing is undone.')) {
					move('abort');
				}
			}, 'nwi-careful nwi-quiet'));
		}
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

		if (!s.roster.length) {
			note(body, 'Nobody yet.', 'nwi-quiet');
			return;
		}
		var removable = canRemove(s.phase);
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

		// THE COUNT AGAINST THE PLAYERS, said out loud. A shelf shorter than
		// the roster is the host's decision to make and not a mistake, but it
		// should be one they made rather than one they discover.
		if (s.players > s.shelf.length) {
			note(body, countWord(s.players, 'player') + ', '
				+ countWord(s.shelf.length, 'prize') + '.', 'nwi-warnline');
		}
		var table = el('table', 'nwi-table');
		s.shelf.forEach(function (p) {
			var tr = el('tr', p.who ? 'nwi-taken' : '');
			tr.appendChild(el('td', 'nwi-name',
				p.name + (p.count > 1 ? ' ×' + p.count : '')));
			tr.appendChild(el('td', 'nwi-pick nwi-quiet', p.who || ''));
			table.appendChild(tr);
		});
		body.appendChild(table);
	}

	function drawContested(into, s) {
		if (!s.contested.length) return;
		var body = box(into, TITLES.contested, 'nwi-story');
		note(body, countWord(s.contested.length, 'item')
			+ ' nobody gets — the raw material for the story.');
		var table = el('table', 'nwi-table');
		s.contested.forEach(function (c) {
			var tr = el('tr');
			tr.appendChild(el('td', 'nwi-name', c.item));

			// THE NAMES ARE A BUTTON. The host writes the story out of this
			// box and the first thing they do with a group is retype it, so
			// the row hands over the comma list it is already showing.
			//
			// WHAT IS COPIED IS WHAT IS ON SCREEN -- the nicknames, not the
			// KoL names. A copy that quietly differs from the thing that was
			// clicked is a trap, and the host is pasting this into a sentence
			// about people they have been calling by those names all game.
			var names = copyList(c);
			var cell = el('td', 'nwi-pick');
			var btn = el('button', 'nwi-copy', names);
			btn.type = 'button';
			btn.title = 'Copy these names';
			// A `title` BECOMES THE ACCESSIBLE NAME and hides the label, so a
			// screen reader heard "Copy these names" and never the names --
			// which are the thing on the button and the reason to press it.
			// Spelt out here so both survive.
			btn.setAttribute('aria-label', names + ' — copy these names');
			cell.appendChild(btn);
			// The mark is set here as well as on the click, so a repaint that
			// lands inside the two seconds puts it back rather than taking it
			// away. See copiedState().
			copyMark(cell, btn, copiedState(c.item, Date.now()));

			// THE CELL IS UPDATED IN PLACE, and draw() is NOT called again.
			// draw() hands answer.did.say to sayThem(), which posts those
			// lines to the channel -- so redrawing the page to flash a word on
			// a button would say the last announcement a second time.
			btn.onclick = function () {
				copyText(names, function (ok) {
					copied = { key: c.item, when: Date.now(), ok: ok };
					copyMark(cell, btn, ok ? 'ok' : 'no');
					// Cleared on a timer as well, because a finished game stops
					// changing and no poll would clear it.
					setTimeout(function () {
						copyMark(cell, btn, copiedState(c.item, Date.now()));
					}, COPIED_FOR + 60);
				});
			};
			tr.appendChild(cell);
			table.appendChild(tr);
		});
		body.appendChild(table);
	}

	function drawWinners(into, s) {
		if (!s.winners.length) return;
		var body = box(into, TITLES.winners);
		note(body, countWord(s.winners.length, 'winner') + '.');
		var table = el('table', 'nwi-table');
		s.winners.forEach(function (w) {
			var tr = el('tr');
			// SHOWN, NOT `name`. The Send button below still hands `w.name`
			// back to the server -- a prize addressed to a nickname goes to
			// nobody -- but the row reads as the host talks.
			tr.appendChild(el('td', 'nwi-name', w.shown || w.name));
			tr.appendChild(el('td', 'nwi-pick', w.item));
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
		if (saidCount <= 0) return;
		var n = saidCount;
		saidCount = 0;
		ask('sent', String(n), null, function () {});
	}

	function sayNext() {
		if (!pending.length) {
			saying = false;
			reportSaid();
			return;
		}
		var graf = pending.shift();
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
		if (!answer || !answer.did) return;
		var lines = answer.did.say || [];
		if (!lines.length) return;

		pendingGap = Math.max(0, Number(answer.sendGap) || 0) * 1000;
		for (var i = 0; i < lines.length; i++) pending.push(lines[i]);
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

		[['nwiShelfName', 'Display Case shelf', s.shelfName],
		 ['nwiPlayerCap', 'Player cap (0 = unlimited)', String(s.cap)],
		 ['nwiSignupMinutes', 'Signups run for (minutes)', String(s.signupMinutes)],
		 ['nwiAnnounceEvery', 'Say it again every (minutes, 0 = only the final)',
			String(s.announceEvery)],
		 ['nwiNudgeAfterMinutes', 'Quiet before a nudge (minutes, 0 = at once)',
			String(s.nudgeAfter)],
		 ['nwiTypoMax', 'Letters a pick may be wrong (0 = exact only)', String(s.typoMax)],
		 ['nwiNearCount', 'Suggestions on a rejection', String(s.nearCount)]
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

	// --- Every game so far ---------------------------------------------------
	//
	// NOT PART OF THE POLL, and this is the whole reason it is written the way
	// it is. draw() runs every three seconds and rebuilds what it touches; the
	// history is 37 games today and opens every one of their files on the
	// server, so it must not ride along. It has its own request, its own
	// container that draw() never touches, and it is asked for ONCE -- when
	// the host first opens the section.
	//
	// That also fixes a second thing for free: a box rebuilt every three
	// seconds cannot hold a text field, because the repaint eats what is being
	// typed into it. The settings box needs typingIn() to survive that. This
	// one has a search field in it and needs nothing, because nothing repaints
	// it.
	var history = null;        // the answer, once it has been asked for
	var historyAsking = false;
	var historyWhy = '';
	var hView = 'games';       // games | item | player
	var hGame = null;          // which game is open, by id
	var hItem = null;
	var hPlayer = null;

	function drawHistory() {
		var at = document.getElementById('nwi-history');
		if (!at) return;
		at.innerHTML = '';
		if (!(TITLES.history in folded)) folded[TITLES.history] = true;
		var body = box(at, TITLES.history);
		// The bar's own toggle is what asks for the data: opening the section
		// is the host saying they want it, and until then this costs nothing.
		at.querySelector('.nwi-box').addEventListener('toggle', function () {
			if (!folded[TITLES.history]) askHistory();
		});

		if (historyAsking) { note(body, 'Reading every game\u2026'); return; }
		if (historyWhy) { note(body, historyWhy, 'nwi-warnline'); return; }
		if (!history) { note(body, 'Open this to read the games on record.'); return; }
		if (!history.games.length) { note(body, 'No games on record yet.'); return; }

		var tabs = el('div', 'nwi-tabs');
		[['games', 'Games'], ['item', 'By Item'], ['player', 'By Player']]
			.forEach(function (t) {
				var b = button(t[1], function () { hView = t[0]; drawHistory(); });
				b.setAttribute('aria-pressed', hView === t[0] ? 'true' : 'false');
				tabs.appendChild(b);
			});
		body.appendChild(tabs);

		var again = button('Read them again', function () {
			history = null;
			askHistory();
		}, 'nwi-quiet-btn');
		tabs.appendChild(again);

		if (hView === 'games') hGames(body);
		else if (hView === 'item') hByItem(body);
		else hByPlayer(body);
	}

	function askHistory() {
		if (history || historyAsking) return;
		historyAsking = true;
		historyWhy = '';
		drawHistory();
		ask('history', null, null, function (answer) {
			historyAsking = false;
			if (!answer || !answer.ok) {
				historyWhy = (answer && answer.error) || 'The games could not be read.';
			} else {
				history = answer;
			}
			drawHistory();
		});
	}

	// THREE OUTCOMES AND NOT TWO. Won, contested so nobody gets it, and
	// nobody picked it at all -- and the third is the commonest by a long way.
	// Colouring it as a loss would read as half the history having gone wrong,
	// when nobody lost those at all.
	var H_OUT = {
		won: 'won',
		nobody: 'nobody',
		unwanted: 'unwanted'
	};

	function hCount(g, which) {
		var n = 0;
		g.prizes.forEach(function (p) { if (p.outcome === which) n++; });
		return n;
	}

	// A prize row, in whichever view. The quantity is said only when it is not
	// one: most prizes are one of a thing and "x1" on every row is how the one
	// saying x30 stops being noticed.
	// `when` puts a date in front, for the views that list one prize from each
	// of many games. `mine` is the player being looked at, if any: their own
	// name comes out of the pickers, because a row on their own page that
	// reads "Skent" when you searched for Skent says nothing -- what is worth
	// the column is who ELSE wanted it.
	// `how` is {when, mine, noItem}:
	//   when   -- a date in front, for the views that list one prize out of
	//             each of many games;
	//   mine   -- the player being looked at. Their own name comes out of the
	//             pickers, because a row on their own page that reads "Skent"
	//             when you searched for Skent says nothing: what is worth the
	//             column is who ELSE wanted it;
	//   noItem -- the item is the thing that was searched for, so printing it
	//             on all eighteen of its own rows is a column of one repeated
	//             word.
	function hPrizeRow(table, p, how) {
		how = how || {};
		var tr = el('tr', p.outcome);
		// HOW MANY GOES WITH THE NAME, "spice melange x5", because that is
		// what it is about -- in its own column at the far left it sat two
		// cells away from the thing it counted, with a date in between.
		//
		// It keeps that column only where there is no name for it to follow:
		// By Item hides the item, since it is the thing that was searched for.
		if (how.noItem) {
			tr.appendChild(el('td', 'nwi-qty', p.qty > 1 ? '\u00d7' + p.qty : ''));
		}
		if (how.when !== undefined) tr.appendChild(el('td', 'nwi-hwhen', how.when));

		// WHAT THEY WON, and not only that they won. This cell used to be
		// replaced by the date in both of the searching views, so a player's
		// page listed ten games and never once said what was in them.
		if (!how.noItem) {
			var what = el('td', 'nwi-hitem');
			what.appendChild(document.createTextNode(p.item));
			// Said only when it is not one: most prizes are one of a thing and
			// "x1" on every row is how the row saying x30 stops being noticed.
			if (p.qty > 1) {
				what.appendChild(el('span', 'nwi-qty-in', ' \u00d7' + p.qty));
			}
			if (p.qty === 0) {
				what.appendChild(el('span', 'nwi-quiet', ' (not on the final shelf)'));
			}
			tr.appendChild(what);
		}

		var who = el('td', 'nwi-hwho');
		var mine = how.mine;
		if (mine) {
			var others = (p.shown || '').split(', ').filter(function (n) {
				return n && n !== mine;
			});
			if (others.length) {
				who.appendChild(el('span', 'nwi-quiet', 'also ' + others.join(', ')));
			} else {
				who.appendChild(el('span', 'nwi-quiet', 'nobody else wanted it'));
			}
			tr.appendChild(who);
			hPrizeOutcome(tr, p);
			table.appendChild(tr);
			return;
		}
		if (p.shown) {
			// The names are a button here too, for the same reason they are in
			// the live losers box: the host is writing about these people.
			var names = copyList(p);
			var btn = el('button', 'nwi-copy', names);
			btn.type = 'button';
			btn.title = 'Copy these names';
			btn.setAttribute('aria-label', names + ' \u2014 copy these names');
			var cell = who;
			btn.onclick = function () {
				copyText(names, function (ok) {
					copied = { key: names, when: Date.now(), ok: ok };
					copyMark(cell, btn, ok ? 'ok' : 'no');
					setTimeout(function () {
						copyMark(cell, btn, copiedMark(copied, names, Date.now()));
					}, COPIED_FOR + 60);
				});
			};
			who.appendChild(btn);
		} else {
			who.appendChild(el('span', 'nwi-quiet', 'nobody picked it'));
		}
		tr.appendChild(who);
		hPrizeOutcome(tr, p);
		table.appendChild(tr);
	}

	function hPrizeOutcome(tr, p) {
		var out = el('td', 'nwi-hout');
		out.appendChild(el('span', 'nwi-out-' + p.outcome, H_OUT[p.outcome]));
		if (p.outcome === 'won' && p.sent && p.sent.indexOf('ok') === 0) {
			var many = sentMany(p.sent);
			out.appendChild(document.createElement('br'));
			// A game from before the count was written down says so rather
			// than inventing a number. See nwiSentCountOf().
			out.appendChild(many
				? el('span', 'nwi-quiet', 'sent' + many)
				: el('span', 'nwi-quiet', p.qty > 1 ? 'sent, count not recorded' : 'sent'));
		}
		tr.appendChild(out);
	}

	function hGames(body) {
		note(body, countWord(history.games.length, 'game') + ' on record, newest first.');
		var table = el('table', 'nwi-table nwi-hgames');
		history.games.forEach(function (g) {
			var tr = el('tr');
			tr.appendChild(el('td', 'nwi-hwhen', g.when));
			var td = el('td');
			td.appendChild(button(countWord(g.playing.length, 'player'), function () {
				hGame = (hGame === g.id ? null : g.id);
				drawHistory();
			}, 'nwi-link'));
			if (g.phase !== 'done') td.appendChild(el('span', 'nwi-quiet', ' \u00b7 ' + g.phase));
			tr.appendChild(td);
			var tags = el('td', 'nwi-htags');
			tags.appendChild(el('span', 'nwi-out-won', hCount(g, 'won') + ' won'));
			tags.appendChild(document.createTextNode(' \u00b7 '));
			tags.appendChild(el('span', 'nwi-out-nobody', hCount(g, 'nobody') + ' nobody'));
			tags.appendChild(document.createTextNode(' \u00b7 '));
			tags.appendChild(el('span', 'nwi-out-unwanted', hCount(g, 'unwanted') + ' unwanted'));
			tr.appendChild(tags);
			table.appendChild(tr);

			if (g.id === hGame) {
				var hold = el('tr');
				var cell = el('td');
				cell.colSpan = 3;
				if (!g.prizes.length) {
					note(cell, 'No shelf was read, so there is nothing it offered.');
				} else {
					var inner = el('table', 'nwi-prizes');
					g.prizes.forEach(function (p) { hPrizeRow(inner, p); });
					cell.appendChild(inner);
				}
				if (g.nopick.length) note(cell, 'In and never picked: ' + g.nopick.join(', '));
				// `gone` is {who, shown} now, not a bare name -- joining it
				// straight would print [object Object] on the row of a game
				// somebody was kicked from.
				if (g.gone.length) {
					note(cell, 'Kicked or removed: ' + g.gone.map(function (w) {
						return w.shown;
					}).join(', '));
				}
				hold.appendChild(cell);
				table.appendChild(hold);
			}
		});
		body.appendChild(table);
	}

	// --- Finding one of anything ----------------------------------------------
	//
	// ONE BOX THAT SUGGESTS AS YOU TYPE. The host has a name in mind and does
	// not want to pick a field first.
	//
	// A PREFIX MATCH RANKS ABOVE A SUBSTRING ONE, which is not a nicety here:
	// two items on record are named "1" and "0", so typing "1" otherwise
	// buries every item whose name merely contains a 1.
	function hFinder(into, placeholder, options, chosen, onpick) {
		var wrap = el('div', 'nwi-find');
		var input = el('input');
		input.type = 'text';
		input.placeholder = placeholder;
		input.value = chosen || '';
		input.autocomplete = 'off';
		wrap.appendChild(input);
		var list = el('ul', 'nwi-sug');
		list.style.display = 'none';
		wrap.appendChild(list);
		into.appendChild(wrap);

		var at = -1, shown = [];
		function paint() {
			list.innerHTML = '';
			shown.forEach(function (o, i) {
				var li = el('li', i === at ? 'on' : null);
				var who = el('span', 'nwi-sug-name', o.name);
				// Said once when they are the same word: a nickname that is
				// just their name is not a second thing to read.
				if (o.alt && o.alt !== o.name) {
					who.appendChild(el('span', 'nwi-quiet', ' \u2014 ' + o.alt));
				}
				li.appendChild(who);
				li.appendChild(el('span', 'nwi-sug-n', o.note));
				li.onmousedown = function (e) { e.preventDefault(); onpick(o.name); };
				list.appendChild(li);
			});
			list.style.display = shown.length ? '' : 'none';
		}
		function rank() {
			shown = rankNames(options, input.value);
			paint();
		}
		input.oninput = function () { at = -1; rank(); };
		input.onfocus = rank;
		input.onblur = function () {
			setTimeout(function () { list.style.display = 'none'; }, 120);
		};
		input.onkeydown = function (e) {
			if (e.key === 'ArrowDown') { at = Math.min(at + 1, shown.length - 1); paint(); e.preventDefault(); }
			else if (e.key === 'ArrowUp') { at = Math.max(at - 1, 0); paint(); e.preventDefault(); }
			else if (e.key === 'Enter') {
				if (at >= 0 && shown[at]) onpick(shown[at].name);
				else if (shown.length === 1) onpick(shown[0].name);
				e.preventDefault();
			} else if (e.key === 'Escape') { list.style.display = 'none'; }
		};
	}

	function hStats(into, pairs) {
		var row = el('div', 'nwi-stats');
		pairs.forEach(function (p) {
			var one = el('div', 'nwi-stat');
			one.appendChild(el('b', null, String(p[0])));
			one.appendChild(el('span', null, p[1]));
			row.appendChild(one);
		});
		into.appendChild(row);
	}

	// How many players went for it, as a shape. The bar at one is the win and
	// is green; two or more is the collision the game is named after.
	function hHistogram(into, counts) {
		var keys = Object.keys(counts).map(Number).sort(function (a, b) { return a - b; });
		var top = 0;
		keys.forEach(function (k) { if (counts[k] > top) top = counts[k]; });
		var h = el('div', 'nwi-hist');
		keys.forEach(function (k) {
			var bar = el('div', 'nwi-hbar');
			bar.appendChild(el('div', 'nwi-hlab', k === 0 ? 'nobody picked it'
				: k === 1 ? '1 player \u2014 won' : countWord(k, 'player')));
			var run = el('div', 'nwi-hrun');
			var fill = el('div', 'nwi-hfill ' + (k === 0 ? 'none' : k === 1 ? 'one' : 'many'));
			fill.style.width = top ? Math.round(counts[k] / top * 100) + '%' : '0';
			run.appendChild(fill);
			bar.appendChild(run);
			bar.appendChild(el('div', 'nwi-hn', String(counts[k])));
			h.appendChild(bar);
		});
		into.appendChild(h);
	}

	// item name -> every shelf it has been on
	function hItemIndex() {
		var by = {};
		history.games.forEach(function (g) {
			g.prizes.forEach(function (p) {
				if (p.qty === 0) return;          // picked, but not off this shelf
				(by[p.item] || (by[p.item] = [])).push({ game: g, p: p });
			});
		});
		return by;
	}

	function hByItem(body) {
		var by = hItemIndex();
		var names = Object.keys(by);
		note(body, countWord(names.length, 'item') + ' have been on a shelf.');
		hFinder(body, 'An item that has been a prize\u2026',
			names.map(function (n) {
				return { name: n, n: by[n].length, note: by[n].length + ' shelves' };
			}), hItem, function (n) { hItem = n; drawHistory(); });

		if (!hItem || !by[hItem]) { note(body, 'Pick an item to see how it has gone.'); return; }
		var on = by[hItem];
		var won = 0, nobody = 0, unwanted = 0, hist = { 0: 0, 1: 0 };
		var sizes = {};
		on.forEach(function (a) {
			if (a.p.outcome === 'won') won++;
			else if (a.p.outcome === 'nobody') nobody++;
			else unwanted++;
			var n = a.p.shown ? a.p.shown.split(', ').length : 0;
			hist[n] = (hist[n] || 0) + 1;
			sizes[a.p.qty] = (sizes[a.p.qty] || 0) + 1;
		});

		// APPEARANCES, NOT UNITS. A shelf row is one prize however many are in
		// the stack -- 30 whet stones is one thing one player wins -- so every
		// count here counts times on a shelf. Summing units would put "90 whet
		// stones" beside "3 blankets" and invite comparing them.
		hStats(body, [[on.length, 'times on a shelf'], [won, 'won'],
			[nobody, 'nobody won it'], [unwanted, 'never picked']]);
		note(body, 'How many players went for it:');
		hHistogram(body, hist);

		// A stack is indivisible: one prize, one winner, however many are in
		// it. So quantity is something to slice by and never a multiplier on
		// the counts above.
		var keys = Object.keys(sizes).map(Number).sort(function (a, b) { return a - b; });
		if (keys.length < 2) {
			note(body, 'Only ever put up ' + (keys[0] > 1 ? 'in stacks of ' + keys[0]
				: 'one at a time') + ', so there is nothing to compare.');
		} else {
			note(body, 'Put up as ' + keys.map(function (k) {
				return (k > 1 ? '\u00d7' + k : 'single') + ' (' + sizes[k] + ')';
			}).join(', ') + '.');
		}

		var table = el('table', 'nwi-prizes');
		on.slice().sort(function (a, b) { return a.game.id < b.game.id ? 1 : -1; })
			.forEach(function (a) { hPrizeRow(table, a.p, { when: a.game.when, noItem: true }); });
		body.appendChild(table);
	}

	// player -> every game they were in
	// KEYED ON WHAT THE HOST CALLS THEM, because that is what a prize row's
	// `shown` holds and the two have to meet. KoL's own name rides along so
	// the search can find them under either -- see where() in hFinder.
	function hPlayerIndex() {
		var by = {};
		function seat(w, g, p, gone) {
			var o = by[w.shown] || (by[w.shown] = { who: w.who, games: [] });
			o.games.push({ game: g, p: p, gone: gone });
		}
		history.games.forEach(function (g) {
			g.playing.forEach(function (w) {
				var mine = null;
				g.prizes.forEach(function (p) {
					if (p.shown && p.shown.split(', ').indexOf(w.shown) >= 0) mine = p;
				});
				seat(w, g, mine, false);
			});
			g.gone.forEach(function (w) { seat(w, g, null, true); });
		});
		return by;
	}

	function hByPlayer(body) {
		var by = hPlayerIndex();
		var names = Object.keys(by);
		note(body, countWord(names.length, 'player') + ' have been in a game.');
		hFinder(body, 'A player, by either name\u2026',
			names.map(function (n) {
				return { name: n, alt: by[n].who, n: by[n].games.length,
					note: countWord(by[n].games.length, 'game') };
			}), hPlayer, function (n) { hPlayer = n; drawHistory(); });

		if (!hPlayer || !by[hPlayer]) { note(body, 'Pick a player to see how they have done.'); return; }
		var mine = by[hPlayer].games;
		var won = 0, lost = 0, quiet = 0, gone = 0;
		mine.forEach(function (a) {
			if (a.gone) gone++;
			else if (!a.p) quiet++;
			else if (a.p.outcome === 'won') won++;
			else lost++;
		});
		hStats(body, [[mine.length, 'games'], [won, 'won'],
			[lost, 'clashed, nobody won'], [quiet, 'never picked'],
			[(won + lost) ? Math.round(won / (won + lost) * 100) + '%' : '\u2014',
				'of their picks won']]);
		// Said under the numbers, since "10 games" above already counts them.
		if (by[hPlayer].who !== hPlayer) {
			note(body, 'KoL knows them as ' + by[hPlayer].who + '.');
		}
		if (gone) note(body, 'Kicked or removed from ' + countWord(gone, 'game') + '.');

		var table = el('table', 'nwi-prizes');
		mine.slice().sort(function (a, b) { return a.game.id < b.game.id ? 1 : -1; })
			.forEach(function (a) {
				if (a.p) { hPrizeRow(table, a.p, { when: a.game.when, mine: hPlayer }); return; }
				// No prize, so no quantity cell either -- the columns have
				// to line up with the rows that do have one.
				var tr = el('tr', 'unwanted');
				tr.appendChild(el('td', 'nwi-hwhen', a.game.when));
				tr.appendChild(el('td', 'nwi-hitem', ''));
				var who = el('td', 'nwi-hwho');
				who.appendChild(el('span', 'nwi-quiet',
					a.gone ? 'kicked or removed' : 'never picked'));
				tr.appendChild(who);
				var out = el('td', 'nwi-hout');
				out.appendChild(el('span', 'nwi-out-unwanted', a.gone ? 'out' : 'no pick'));
				tr.appendChild(out);
				table.appendChild(tr);
			});
		body.appendChild(table);
	}

	// Drawn ONCE, not on every answer: the section has to exist for the host
	// to open, and after that it owns itself. drawHistory() repaints it when
	// the host does something in it, and nothing else does.
	var historyDrawn = false;

	function draw(answer) {
		if (!answer || !answer.ok) {
			setStatus(answer && answer.error ? answer.error : 'no answer');
			return;
		}
		var stage = stageOf(answer.phase);
		var head = stage.title;
		if (answer.phase === 'signups') {
			var left = countdown(answer.closeAt, answer.now);
			if (left) head += ' — ' + left;
		}
		setStatus(head);

		var dry = document.getElementById('nwi-dry');
		dry.textContent = answer.dryRun ? 'DRY RUN' : '';
		dry.className = answer.dryRun ? 'nwi-dry-on' : '';

		// The minutes box lives in here, and it is the field a host types in
		// immediately before pressing the button beside it. See typingIn().
		var moves = document.getElementById('nwi-moves');
		if (!typingIn(moves, document.activeElement)) {
			moves.innerHTML = '';
			drawMoves(moves, answer);
		}

		drawSaid(answer);
		// After the Results box exists, so the lines land inside it as they go.
		sayThem(answer);
		onTheClock(answer);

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
				drawContested(body, answer);
				drawWinners(body, answer);
			}
		}
		drawSettings(answer);
		// ONCE. Everything above is rebuilt from this answer every three
		// seconds; the history is not in this answer at all and must not be
		// rebuilt, or the host's open game and search box would be thrown away
		// on every poll.
		if (!historyDrawn) {
			historyDrawn = true;
			drawHistory();
		}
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
