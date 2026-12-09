// nwi_combo.js -- a box you type in with its list underneath it.
//
// PORTED FROM cowl-mafia-ar's ar_combo.js, which is the same control on the
// Care Packages page. Copied rather than shared: these are two self-contained
// relay scripts with no library between them, and a shared one would be a
// third repository to install for the sake of two hundred lines. The reasoning
// below is that file's, kept because it is all still true here.
//
// WHY NOT <datalist>, which is what it replaced. A native datalist is one
// attribute and does the filtering for free, and in Safari -- which is where
// these pages are actually read -- it draws a small chevron button inside the
// right-hand edge of the field and opens its list from there. COwliCK,
// 2026-11-21: "the combobox for selecting things should have the dropdown
// below the textbox for the combo not beside it." Measured in a WebKit view
// before replacing it, and he is describing exactly what WebKit does.
//
// A native list also cannot be styled, cannot show a second column, and on a
// touch device is a system picker rather than part of the page.
//
// THE LIST SITS OVER THE PAGE, not in it (position: absolute). A list that
// pushed the rows below it down would move the control you were about to
// reach for, every time you typed a letter.
//
// --- AND ONE THING THIS COPY DOES DIFFERENTLY ---
//
// WHAT YOU PICK IS THE ANSWER, where the Care Packages box lets you type a
// name you do not hold. Two reasons, and both are about this page rather than
// taste:
//
//   A mystery's replacement and a bonus's extras come from the INVENTORY and
//   nowhere else, so an item the host does not hold is an item the send cannot
//   attach. There is no "I will go and buy it" case the way there is for a
//   package for two hundred people.
//
//   The record keeps item IDS, and the id is what the page has to send back.
//   Resolving a typed name to one would mean sending the name instead, and an
//   item name can contain a comma -- "Ouija Board, Ouija Board" -- which is
//   the separator inside an entry. ar_care_prefs.ash has a whole note about
//   the awkward ones. Ids cannot contain anything.
//
// So taking a row stamps its id onto the input, typing clears it, and a box
// with no id on it is not an entry.
//
// UNGIFTABLE ITEMS ARE NOT OFFERED AT ALL, which is the other difference and
// is the one COwliCK asked for: "can we filter this out of the drop downs
// since it will just cause problems to suggest it" (2026-12-09). The Care
// Packages box lists them greyed, because it gathers from a Display Case where
// 262 of 879 things cannot be gifted and hiding them made the page answer
// "nothing you hold matches" to the name of something the host owned.
//
// That lesson is kept without the greyed rows: the list is told about them,
// leaves them out, and when they are ALL that matched says so. A host typing
// the name of something sitting in their inventory gets an explanation rather
// than a denial, and still cannot pick it.

(function () {
	'use strict';

	// HOW MANY ROWS TO DRAW AT ONCE. The suggestion list is every item in the
	// inventory -- about fifteen hundred on the character this was written
	// against -- and building that many divs on each keystroke is a list that
	// stutters as you type. Forty is more than fits on screen, so the cap is
	// never the reason you cannot see a match; the line underneath says how
	// many were left out, because silently showing a prefix of the answer is
	// how you conclude an item is missing.
	var SHOWN = 40;

	// Whether an item may be picked. A list built with no `gift` flag at all
	// has every row pickable, which is why this is false only when the flag is
	// there and says so.
	function pickable(option) {
		return option.gift !== false;
	}

	// WHAT MATCHED, AND WHAT MATCHED BUT CANNOT BE SENT.
	//
	// Two numbers rather than one list, because the second is not shown and
	// still has to be said. `shown` is what the host may pick; `blocked` is how
	// many things they hold whose names also match and which KoL will not mail.
	// The caller turns a non-zero `blocked` with an empty `shown` into a
	// sentence -- see draw() -- and that sentence is the whole reason the
	// ungiftable items are sent to the page at all.
	function narrow(options, typed) {
		var want = String(typed || '').trim().toLowerCase();
		var shown = [];
		var blocked = 0;
		for (var i = 0; i < options.length; i++) {
			if (want && options[i].name.toLowerCase().indexOf(want) < 0) continue;
			if (pickable(options[i])) shown.push(options[i]);
			else blocked++;
		}
		return { shown: shown, blocked: blocked };
	}

	function attach(input, getOptions) {
		var wrap = input.parentNode;
		if (!wrap || wrap.className.indexOf('nwi-combo') < 0) return;

		// One list per box, so re-attaching a box that has been drawn again
		// does not leave two.
		var old = wrap.querySelector('.nwi-combo-list');
		if (old) wrap.removeChild(old);

		var list = document.createElement('div');
		list.className = 'nwi-combo-list';
		list.hidden = true;
		wrap.appendChild(list);

		var showing = [];
		var active = -1;

		function close() {
			list.hidden = true;
			active = -1;
		}

		function mark() {
			var rows = list.querySelectorAll('.nwi-combo-item');
			for (var i = 0; i < rows.length; i++) {
				if (i === active) {
					rows[i].className = 'nwi-combo-item nwi-combo-on';
					// Only when it is off screen: scrollIntoView on every
					// keypress fights the mouse if you are hovering the list.
					var r = rows[i].getBoundingClientRect();
					var box = list.getBoundingClientRect();
					if (r.top < box.top) rows[i].scrollIntoView(true);
					else if (r.bottom > box.bottom) rows[i].scrollIntoView(false);
				} else {
					rows[i].className = 'nwi-combo-item';
				}
			}
		}

		function take(option) {
			input.value = option.name;
			// THE ID IS THE ANSWER, the name is what you read. See the top of
			// this file: the record keeps ids, and an item name can hold the
			// separator the row is built out of.
			input.setAttribute('data-id', String(option.id));
			close();
			// The page's own save hangs off change, and setting .value from
			// script does not fire one.
			input.dispatchEvent(new Event('change', { bubbles: true }));
		}

		function draw() {
			var found = narrow(getOptions() || [], input.value);
			showing = found.shown.slice(0, SHOWN);
			active = -1;
			list.textContent = '';

			if (!found.shown.length) {
				var none = document.createElement('div');
				none.className = 'nwi-combo-none';
				// AND IT HAD BETTER BE TRUE. "Nothing you hold matches" over
				// the name of something sitting in the inventory is the bug
				// this branch exists to avoid -- the host can see the item, so
				// being told they do not have it reads as the page being
				// broken. When everything that matched is unmailable, that is
				// what it says.
				none.textContent = found.blocked
					? (found.blocked === 1
						? 'You hold one that matches, but KoL will not mail it.'
						: 'You hold ' + found.blocked
							+ ' that match, but KoL will not mail them.')
					: 'Nothing in your inventory matches.';
				list.appendChild(none);
			}

			showing.forEach(function (option, i) {
				var row = document.createElement('div');
				row.className = 'nwi-combo-item';

				var name = document.createElement('span');
				name.textContent = option.name;
				row.appendChild(name);

				if (option.have !== undefined && option.have !== null) {
					var have = document.createElement('span');
					have.className = 'nwi-combo-have';
					// KoL's own select writes the count after the name the
					// same way: "11-leaf clover (231)".
					have.textContent = '(' + option.have + ')';
					row.appendChild(have);
				}

				// MOUSEDOWN AND NOT CLICK. A click fires after blur, and blur
				// closes the list -- so by the time a click arrived the row it
				// was aimed at no longer existed, and picking with the mouse
				// did nothing at all.
				row.addEventListener('mousedown', function (event) {
					event.preventDefault();
					take(option);
				});
				row.addEventListener('mouseenter', function () {
					active = i;
					mark();
				});
				list.appendChild(row);
			});

			if (found.shown.length > showing.length) {
				var more = document.createElement('div');
				more.className = 'nwi-combo-none';
				more.textContent = 'and ' + (found.shown.length - showing.length)
					+ ' more — keep typing';
				list.appendChild(more);
			}

			list.hidden = false;
			list.scrollTop = 0;
		}

		// THE WHOLE LIST ON FOCUS, not what matches what is already in the
		// box. A row you come back to holds the item you picked last time, so
		// narrowing by it would offer that one entry out of fifteen hundred --
		// which is useless exactly when you are trying to change it.
		input.addEventListener('focus', function () {
			var typed = input.value;
			input.value = '';
			draw();
			input.value = typed;
		});

		// TYPING TAKES THE ID OFF. The box now holds something nobody picked,
		// and a stale id would save the item you had chosen before under a
		// name you are in the middle of changing.
		input.addEventListener('input', function () {
			input.removeAttribute('data-id');
			draw();
		});

		input.addEventListener('blur', function () {
			// No delay needed: the rows take themselves on mousedown, which
			// happens before blur.
			close();
		});

		input.addEventListener('keydown', function (event) {
			if (event.key === 'Escape') {
				close();
				return;
			}
			if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
				if (list.hidden) {
					draw();
					return;
				}
				if (!showing.length) return;
				event.preventDefault();
				active += event.key === 'ArrowDown' ? 1 : -1;
				if (active < 0) active = showing.length - 1;
				if (active >= showing.length) active = 0;
				mark();
				return;
			}
			if (event.key === 'Enter') {
				// ENTER IS THE PAGE'S UNLESS YOU HAVE ARROWED INTO THE LIST.
				// Typing a name in full and pressing Enter should save the
				// row, not silently swap in whichever suggestion happened to
				// be first.
				if (!list.hidden && active >= 0 && showing[active]) {
					event.preventDefault();
					take(showing[active]);
				} else {
					close();
				}
			}
		});
	}

	// THE HATCH COMES FIRST AND RETURNS, the same shape nwi_common.js uses.
	// .github/check.py runs tests/*.test.js with a plain `node <file>`, where
	// there is no `window` at all -- so touching it before this point is a
	// ReferenceError and the test cannot even load the file.
	if (typeof module !== 'undefined' && module.exports) {
		module.exports = { narrow: narrow, pickable: pickable, SHOWN: SHOWN };
		return;
	}

	window.nwiCombo = {
		attach: attach,
		narrow: narrow,
		pickable: pickable,
		SHOWN: SHOWN
	};
}());
