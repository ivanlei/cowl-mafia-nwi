// nwi_common.js -- what both of this script's pages are built out of.
//
// There are two: the console (relay_Nobody_Wants_It.ash, drawn by
// nwi_relay.js) and the history (relay_Nobody_Wants_It_History.ash, drawn by
// nwi_history.js). This file is everything they would otherwise each need a
// copy of -- the element helper, the KoL section box, the endpoint call, the
// copy-to-clipboard button, the name autocomplete.
//
// IT EXISTS BECAUSE EACH PAGE IS A CLOSURE. Both page scripts are IIFEs, so
// loading nwi_relay.js beside nwi_history.js would not let one see the other's
// helpers -- they are private by construction, which is why the history could
// not simply be lifted into its own file and left to borrow them. The choice
// was a third file or a second copy of 150 lines, and a second copy of el()
// and box() is how two pages that are meant to look identical stop looking
// identical.
//
// WHAT BELONGS HERE: anything with no opinion about a game. A stage, a move, a
// prize, a pick and a nickname are all absent below, and should stay absent --
// the moment this file knows what a stage is, both pages are coupled through
// it and the split has bought nothing. typingIn() is the near miss that stayed
// out: it is generic glue, but only the console's repainted settings box needs
// it, so it lives there.
//
// It hangs itself on `root.nwiUI`, and each page script aliases what it uses
// at the top. node can require it: the pure parts are exported and tested.

(function (root) {
	'use strict';

	// "1 player", "2 players" -- so that no bar or note ever reads "spot(s)".
	function countWord(n, word) {
		return n + ' ' + word + (n === 1 ? '' : 's');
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

	// WHY A SEND DID NOT GO, off the record's own row.
	//
	// The row is "state|id|count|why". Everything before the reason was there
	// already -- the reason is new, and it is new because of the evening a
	// prize would not send and the console had nothing to say about it: the
	// only account of the failure was a line in the Results box that the next
	// three-second poll replaced.
	//
	// A row from before today has three fields and answers "", which is the
	// same as a row that went fine.
	function sentWhy(row) {
		var bits = String(row || '').split('|');
		if (bits.length < 4) return '';
		// Rejoined rather than cut at the first separator: nwiSentRow() takes
		// "|" out of a reason, and a row that somehow held one should read as
		// a sentence rather than as its first clause.
		return bits.slice(3).join('|');
	}

	// --- Copying a list of names ---------------------------------------------	// --- Copying a list of names ---------------------------------------------
	//
	// WHAT GOES ON THE CLIPBOARD for one contested prize: the names as the
	// host says them, which is what the row prints. `shown` is the server's
	// nicknamed list and `who` its KoL one; the fallback is there because a
	// page is cached by the relay browser and may be a version ahead of the
	// scripts answering it.
	//
	// AN AMPERSAND BEFORE THE LAST ONE, because of what this is FOR. The host
	// presses it while writing a sentence about these people -- "Al & Dove
	// both wanted the plover's egg" -- and a trailing comma list is the one
	// part of that sentence they would have to fix by hand every time.
	//
	// "&" AND NOT "and", unlike nwiJoinAnd() in nwi_run.ash, which writes the
	// word because it is building a line the script says out loud. This is
	// pasted into a line the host is writing, and they can type the word if
	// they want it.
	//
	// SPLITTING ON ", " IS SAFE HERE, which it would not be for an item list:
	// a KoL name cannot contain a comma, and neither can a nickname -- see
	// NWI_NICK_OK in nwi_prefs.ash, which is an allow list with no comma in
	// it. That is the same reasoning nwiShownJoined() writes down for taking
	// the server's own list apart.
	function ampersandLast(joined) {
		var names = joined.split(', ').filter(function (n) { return n !== ''; });
		if (names.length < 2) return names.join('');
		return names.slice(0, -1).join(', ') + ' & ' + names[names.length - 1];
	}

	function copyList(row) {
		if (!row) return '';
		return ampersandLast(String(row.shown || row.who || ''));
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
	// Kept out here rather than on the element, because the console repaints
	// every three seconds and a flash written onto a node is wiped by the next
	// poll -- which in practice meant the host saw "Copied" for whatever was
	// left of the current tick, sometimes nothing at all. The draw reads this,
	// so a repaint puts the flash back instead of taking it away. Same reason
	// `folded` lives out here.
	//
	// AND IT IS SET THROUGH markCopied(), not assigned. Both pages have a
	// losers button and both have to record the same thing, and this file is
	// the only one either of them can see -- a page assigning `copied` itself
	// would be assigning a variable of its own, leaving this one at when: 0
	// and copiedState() answering about a copy that never happened. That is
	// exactly what the first version of the split did, in both pages at once.
	var copied = { key: '', when: 0, ok: false };

	function markCopied(key, ok) {
		copied = { key: key, when: Date.now(), ok: ok };
	}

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

	// --- Drawing ----------------------------------------------------------------

	function el(tag, cls, text) {
		var node = document.createElement(tag);
		if (cls) node.className = cls;
		if (text !== undefined) node.textContent = text;
		return node;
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

	// --- What the pages and the tests get -------------------------------------
	//
	// Two audiences and one object. node gets the pure functions to test; a
	// page gets all of it, including the parts that touch the document, and
	// aliases them. Exported BEFORE the document check below, because node has
	// no document and would otherwise return before reaching this.
	var API = {
		countWord: countWord,
		sentMany: sentMany, sentWhy: sentWhy,
		copyList: copyList, ampersandLast: ampersandLast,
		copyText: copyText, copyMark: copyMark,
		copiedMark: copiedMark, copiedState: copiedState, markCopied: markCopied,
		COPIED_FOR: COPIED_FOR,
		nameHit: nameHit, rankNames: rankNames,
		ask: ask,
		el: el, box: box, note: note, button: button,
		folded: folded
	};

	if (typeof module !== 'undefined' && module.exports) module.exports = API;
	root.nwiUI = API;
}(typeof window !== 'undefined' ? window : this));
