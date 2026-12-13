// nwi_history.js -- every game so far, as its own page.
//
// It reads nwi_api.ash?do=history once, on load, and then never asks again
// unless the host presses "Read them again". That is the whole reason this is
// a page and not a section of the console: the console polls the endpoint
// every three seconds and rebuilds what it drew, and a history of 37 games
// opens 37 files on the server. Riding along on that poll would have meant
// either doing it 20 times a minute or carrying a flag to stop it -- which is
// what the console used to do, and it is one of those flags that is correct
// until somebody adds a second caller.
//
// NOTHING HERE REPAINTS ITSELF, which is what lets the page hold a search
// field at all. The console needs typingIn() to keep a half-typed nickname
// alive through a poll; this page needs nothing, because between one press and
// the next it is as still as any other document.
//
// It draws no game in progress and offers no move. A finished game's record is
// the only thing it reads, so there is nothing on it that can go stale while
// the host is looking at it.

(function (root) {
	'use strict';

	// node has no window to have loaded it onto, so it asks for the file
	// directly; a browser has it on root already and never reaches require.
	var ui = root.nwiUI;
	if (!ui && typeof require !== 'undefined') ui = require('./nwi_common.js');
	if (!ui) throw new Error('nwi_history.js: load nwi_common.js first');
	var el = ui.el, note = ui.note, button = ui.button;
	var countWord = ui.countWord, sentMany = ui.sentMany;
	var copyText = ui.copyText, copyMark = ui.copyMark, copyList = ui.copyList;
	var copiedState = ui.copiedState, markCopied = ui.markCopied;
	var COPIED_FOR = ui.COPIED_FOR;
	var rankNames = ui.rankNames, ask = ui.ask;

	// THE PAGE'S OWN HEADING, here rather than in the shell so that there is
	// one copy of it and the house rule about headings -- a name, in title
	// case, and nothing else -- can be checked. It used to be TITLES.history
	// in nwi_relay.js, where that rule is enforced over every section bar;
	// moving it without bringing the rule along is how the two checks that
	// covered it would have quietly stopped running.
	var HEADING = 'Every Game So Far';

	var history = null;        // the answer, once it has been asked for
	var historyAsking = false;
	var historyWhy = '';
	var hView = 'games';       // games | item | player
	var hGame = null;          // which game is open, by id
	var hItem = null;
	var hPlayer = null;

	// THE PAGE IS THE SECTION, so there is no box and no bar to open. In the
	// console this was a folded <details> whose toggle did the asking, because
	// a host who wanted the current game should not pay for 37 file reads. On
	// its own page that reasoning inverts: opening the page IS the asking.
	function drawHistory() {
		var at = document.getElementById('nwi-history');
		if (!at) return;
		at.innerHTML = '';

		if (historyAsking) { note(at, 'Reading every game…'); return; }
		if (historyWhy) { note(at, historyWhy, 'nwi-warnline'); return; }
		if (!history) { note(at, 'Reading every game…'); return; }
		if (!history.games.length) { note(at, 'No games on record yet.'); return; }

		var tabs = el('div', 'nwi-tabs');
		[['games', 'Games'], ['item', 'By Item'], ['player', 'By Player']]
			.forEach(function (t) {
				var b = button(t[1], function () { hView = t[0]; drawHistory(); });
				b.setAttribute('aria-pressed', hView === t[0] ? 'true' : 'false');
				tabs.appendChild(b);
			});
		at.appendChild(tabs);

		var again = button('Read them again', function () {
			history = null;
			askHistory();
		}, 'nwi-quiet-btn');
		tabs.appendChild(again);

		if (hView === 'games') hGames(at);
		else if (hView === 'item') hByItem(at);
		else hByPlayer(at);
	}

	// `history` is cleared by "Read them again" before this is called, which is
	// what lets the same guard serve both the first load and a reread.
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
		unwanted: 'unwanted',
		// EVERYBODY WINS IT'S FOURTH, and a word rather than a relabelling at
		// the one call site that happens to know the mode: hPrizeRow() has no
		// game to switch on, so the token has to carry it. Nobody turned
		// these down -- see nwi_history.ash.
		leftover: 'left over'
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
					markCopied(names, ok);
					copyMark(cell, btn, ok ? 'ok' : 'no');
					// Through copiedState(), which asks nwi_common.js about its
					// own `copied` -- the console's button does the same. The
					// version that passed `copied` in from here was reading a
					// variable this file cannot see, so the mark went up and
					// never came down.
					setTimeout(function () {
						copyMark(cell, btn, copiedState(names, Date.now()));
					}, COPIED_FOR + 60);
				});
			};
			who.appendChild(btn);
		} else {
			// WHAT NOBODY HAVING IT MEANS DEPENDS ON THE GAME. In Nobody
			// Wants It an empty `who` means exactly what it says. In
			// Everybody Wins It it means only that no round reached this
			// prize -- players may well have ranked it -- so the flat
			// statement was false on rows the summary above already called
			// "left over".
			who.appendChild(el('span', 'nwi-quiet',
				p.outcome === 'leftover' ? 'not reached' : 'nobody picked it'));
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
		// nwi-hgames went with the view when it moved to its own page: no rule
		// in nwi_relay.css and nothing selects it.
		var table = el('table', 'nwi-table');
		history.games.forEach(function (g) {
			var tr = el('tr');
			tr.appendChild(el('td', 'nwi-hwhen', g.when));
			var td = el('td');
			td.appendChild(button(countWord(g.playing.length, 'player'), function () {
				hGame = (hGame === g.id ? null : g.id);
				drawHistory();
			}, 'nwi-link'));
			if (g.phase !== 'done') td.appendChild(el('span', 'nwi-quiet', ' \u00b7 ' + g.phase));
			// WHICH GAME IT WAS, on the row rather than only inside it. A
			// night of Everybody Wins It reads as a freakishly good night of
			// Nobody Wants It otherwise -- forty won, nought contested -- and
			// the number that explains it is not a number.
			if (g.mode === 'ewi') {
				td.appendChild(el('span', 'nwi-quiet', ' \u00b7 Everybody Wins It'));
			}
			tr.appendChild(td);
			var tags = el('td', 'nwi-htags');
			tags.appendChild(el('span', 'nwi-out-won', hCount(g, 'won') + ' won'));
			// `nobody` IS NOT A THING THAT HAPPENS IN THE OTHER GAME, so the
			// tag is left off rather than drawn as a nought: "0 nobody" on a
			// game that cannot have any reads as a fact about that night.
			if (g.mode !== 'ewi') {
				tags.appendChild(document.createTextNode(' \u00b7 '));
				tags.appendChild(el('span', 'nwi-out-nobody', hCount(g, 'nobody') + ' nobody'));
			}
			tags.appendChild(document.createTextNode(' \u00b7 '));
			// COUNTED BY THE TOKEN THE GAME ACTUALLY EMITS. This used to be
			// one count and two labels; now a leftover carries its own
			// outcome (so the rows inside agree with this line), and counting
			// `unwanted` in an Everybody Wins It game would always say 0.
			tags.appendChild(el('span', 'nwi-out-unwanted',
				g.mode === 'ewi'
					? hCount(g, 'leftover') + ' left over'
					: hCount(g, 'unwanted') + ' unwanted'));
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
				if (g.nopick.length) {
					note(cell, (g.mode === 'ewi'
						? 'In and never sent a list: '
						: 'In and never picked: ') + g.nopick.join(', '));
				}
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
	// EVERYBODY WINS IT'S GAMES ARE LEFT OUT OF BOTH INDEXES, which is the
	// decision COwliCK's "just mark the mode and show winners" settles: in
	// those games a prize row's `who` is the winner alone, because a roll's
	// losers are not in the record once the die has landed, while in every
	// other game it is everybody who wanted it. Folding the two together
	// would give both views a column that means one thing on some rows and
	// another on others -- "wanted by 1" for a prize eight people rolled for.
	//
	// SAID ON THE PAGE RATHER THAN DONE QUIETLY: hByItem() and hByPlayer()
	// each note how many games they left out. See nwi_history.ash, which does
	// not write a losers list for them.
	// The sentence both views end their count with. Empty when there is
	// nothing to say, so a host who has never run one is never told about it.
	function hLeftOut() {
		var n = skipped(history.games);
		return n ? ' ' + countWord(n, 'Everybody Wins It game')
			+ ' left out: those name a winner and not everybody who wanted it.'
			: '';
	}

	function foldable(games) {
		return games.filter(function (g) { return g.mode !== 'ewi'; });
	}

	function skipped(games) {
		return games.length - foldable(games).length;
	}

	function itemIndexOf(games) {
		// Object.create(null), not {} -- see hPlayerIndex(). Item names come
		// from KoL rather than from a player, so none of them is "constructor"
		// today; the index is built the same way anyway, because the reason the
		// other one broke was that nobody thought about its keys either.
		var by = Object.create(null);
		games.forEach(function (g) {
			g.prizes.forEach(function (p) {
				if (p.qty === 0) return;          // picked, but not off this shelf
				(by[p.item] || (by[p.item] = [])).push({ game: g, p: p });
			});
		});
		return by;
	}

	function hItemIndex() {
		return itemIndexOf(foldable(history.games));
	}

	function hByItem(body) {
		var by = hItemIndex();
		var names = Object.keys(by);
		note(body, countWord(names.length, 'item') + ' have been on a shelf.'
			+ hLeftOut());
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
	//
	// KEYED ON KOL'S OWN NAME, which is the only unique thing a player has.
	// This was keyed on the nickname, and a nickname is whatever the player
	// last asked to be called -- "last one wins, nothing outranks anything",
	// see nwiSetNickname() -- so a player could !nick themselves to another
	// player's nickname, or to another player's bare KoL name, and the two
	// histories became one row whose "KoL knows them as" line named the wrong
	// person.
	//
	// The nickname still rides along, and the finder searches both, so a host
	// types either and finds them -- see nameHit() in nwi_common.js. What
	// changed is only which of the two has to be unique.
	//
	// AND Object.create(null) RATHER THAN {}. A bare object inherits
	// Object.prototype, so `by[w.shown]` was truthy for a key of
	// "constructor", "toString", "valueOf" or "__proto__" -- the inherited
	// member -- the `||` short-circuited, and `o.games` was undefined. One
	// "!nick constructor" therefore threw out of here on every later press of
	// By Player, and drawHistory() has already emptied the page by then, so it
	// rendered as tabs over nothing with no clue why. Every one of those names
	// survives nwiCleanNick(): NWI_NICK_OK carries the letters and the
	// underscore.
	function playerIndexOf(games) {
		var by = Object.create(null);
		function seat(w, g, p, gone) {
			var o = by[w.who] || (by[w.who]
				= { who: w.who, shown: w.shown, when: '', games: [] });
			// The nickname from their LATEST game, chosen by game id rather
			// than by whichever order the games arrive in, so the row reads
			// the same every time it is drawn.
			if (g.id > o.when) { o.shown = w.shown; o.when = g.id; }
			o.games.push({ game: g, p: p, gone: gone });
		}
		games.forEach(function (g) {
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

	// Taking the games rather than reading `history` itself, so the keying
	// above can be checked without a page, a fetch or a game on disk. The
	// prototype trap and the shared-nickname merge are both decisions about
	// keys, which is exactly the kind of thing a test can state in a line.
	function hPlayerIndex() {
		return playerIndexOf(foldable(history.games));
	}

	function hByPlayer(body) {
		var by = hPlayerIndex();
		var names = Object.keys(by);
		note(body, countWord(names.length, 'player') + ' have been in a game.'
			+ hLeftOut());
		// name is KoL's, alt is the nickname -- the other way round to before,
		// because `name` is what hFinder hands back as the key and the key is
		// now KoL's name. nameHit() searches both, so either still finds them.
		hFinder(body, 'A player, by either name\u2026',
			names.map(function (n) {
				return { name: n, alt: by[n].shown, n: by[n].games.length,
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
		// The other way round to before: the heading is KoL's name now, so the
		// thing worth adding is what the host calls them.
		if (by[hPlayer].shown !== hPlayer) {
			note(body, 'The host calls them ' + by[hPlayer].shown + '.');
		}
		if (gone) note(body, 'Kicked or removed from ' + countWord(gone, 'game') + '.');

		var table = el('table', 'nwi-prizes');
		mine.slice().sort(function (a, b) { return a.game.id < b.game.id ? 1 : -1; })
			.forEach(function (a) {
				// mine is matched against the names in a prize row's `shown`
				// (see hPrizeRow), so it is the nickname and not the key.
				if (a.p) {
					hPrizeRow(table, a.p,
						{ when: a.game.when, mine: by[hPlayer].shown });
					return;
				}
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


	if (typeof module !== 'undefined' && module.exports) {
		module.exports = { H_OUT: H_OUT, hCount: hCount, HEADING: HEADING,
			playerIndexOf: playerIndexOf, itemIndexOf: itemIndexOf,
			foldable: foldable, skipped: skipped };
	}
	if (typeof document === 'undefined') return;

	var head = document.getElementById('nwi-stage');
	if (head) head.textContent = HEADING;

	// Asked for at once. Unlike the console there is no stage to find out
	// first: the records on disk are the same whatever the game is doing.
	askHistory();
}(typeof window !== 'undefined' ? window : this));
