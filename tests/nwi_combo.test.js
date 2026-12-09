#!/usr/bin/env node
// tests/nwi_combo.test.js -- what the item box offers, and what it refuses to.
//
// Run: node tests/nwi_combo.test.js
//
// WHAT IT IS FOR. nwi_combo.js is mostly drawing, which a test can only
// restate. The decision in it is narrow(): which of the host's items a typed
// string may be turned into, and how many it matched that KoL will not mail.
//
// Both halves have been bugs in the control this was ported from. Hiding
// ungiftable items made the page answer "nothing you hold matches" to the name
// of something the host could see in their own inventory, which reads as the
// page being broken; listing them as pickable rows let one be chosen, which
// buys a refusal from the server a moment later and, before that refusal
// existed, a kmail that went out empty.
//
// This control does neither: they are left out of the offer and counted, so
// the list can say what it knows without offering a refusal.

const assert = require('assert');
const combo = require('../relay/nwi_combo.js');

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

const HELD = [
	{ id: 1111, name: "hell's bells pants", have: 1, gift: true },
	{ id: 2222, name: "hell's bells shoes", have: 4, gift: true },
	{ id: 99, name: 'turtle pheromones', have: 3, gift: false },
	{ id: 100, name: 'Epic Weapon', have: 1, gift: false },
	{ id: 42, name: 'Ouija Board, Ouija Board', have: 1, gift: true }
];

const names = (r) => r.shown.map((o) => o.name);

// --- What is offered -------------------------------------------------------

check('an empty box offers everything that can be mailed',
	names(combo.narrow(HELD, '')),
	["hell's bells pants", "hell's bells shoes", 'Ouija Board, Ouija Board']);

check('and never anything that cannot',
	combo.narrow(HELD, '').shown.every((o) => o.gift !== false), true);

check('typing narrows it', names(combo.narrow(HELD, 'bells')),
	["hell's bells pants", "hell's bells shoes"]);

// Case and surrounding space are the host's typing, not their meaning.
check('case does not matter', names(combo.narrow(HELD, 'BELLS')),
	["hell's bells pants", "hell's bells shoes"]);
check('nor does space either side', names(combo.narrow(HELD, '  bells  ')),
	["hell's bells pants", "hell's bells shoes"]);

// SUBSTRING AND NOT PREFIX. "pants" is how somebody looks for a thing whose
// name begins with a word they have forgotten.
check('it matches anywhere in the name', names(combo.narrow(HELD, 'pants')),
	["hell's bells pants"]);

// AN ITEM NAME CAN HOLD A COMMA, which is why what the box sends back is an
// id. Listed here so that the one item that proves it stays in the fixture.
check('a name with a comma in it is still offered',
	names(combo.narrow(HELD, 'ouija')), ['Ouija Board, Ouija Board']);

// --- What is counted rather than offered ------------------------------------

check('an unmailable match is not offered', names(combo.narrow(HELD, 'turtle')),
	[]);
check('it is counted instead', combo.narrow(HELD, 'turtle').blocked, 1);

// THE WHOLE POINT OF THE COUNT. "Nothing you hold matches" over the name of
// something sitting in the inventory is the bug; this is the number the page
// turns into the sentence that replaces it.
check('two of them count as two', combo.narrow(HELD, 'e').blocked, 2);

check('nothing at all matches nothing', names(combo.narrow(HELD, 'zzz')), []);
check('and counts nothing', combo.narrow(HELD, 'zzz').blocked, 0);

// --- A list that says nothing about gifting ----------------------------------
//
// pickable() is false only when the flag is there and says so, so a caller
// that sends no flags has every row pickable rather than none.
const PLAIN = [{ id: 1, name: 'thing' }, { id: 2, name: 'other thing' }];
check('no flag means pickable', names(combo.narrow(PLAIN, 'thing')),
	['thing', 'other thing']);
check('and nothing is blocked', combo.narrow(PLAIN, '').blocked, 0);

check('an empty list is not an error', names(combo.narrow([], 'anything')), []);

// --- The cap -----------------------------------------------------------------
//
// narrow() does NOT cap: the page slices to SHOWN and says how many were left
// out, and it can only say that if it was told the real number. A cap in here
// would make "and 40 more" unwriteable.
const many = [];
for (let i = 0; i < 200; i++) many.push({ id: i + 1, name: 'thing ' + i, gift: true });
check('every match comes back, cap or no cap',
	combo.narrow(many, 'thing').shown.length, 200);
check('the page is the one that caps', combo.SHOWN, 40);

if (bad === 0) console.log('nwi combo: all checks passed');
else {
	console.log(`${bad} failure(s)`);
	process.exit(1);
}
