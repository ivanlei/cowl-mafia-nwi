// nwi_proclaim.ash -- the host's name decoration, and moving it on.
//
// A PROCLAMATION decorates a player's name in chat and on their character
// sheet. A player can own several and switches between them from a cog beside
// their name on charsheet.php. This rotates them, so a host who says several
// lines in an evening does not say all of them wearing the same one.
//
// EVERYTHING HERE WAS READ OFF A REAL CHARACTER SHEET, not inferred from the
// wiki, which had nothing on the item at all:
//
//   THE SWITCH IS ONE POST. charsheet.php, action=namecgi, whichcgi=<n>, and
//   the session password. Measured: set 0, read back 0, set 1, read back 1.
//
//   THE SAME PAGE IS THE CATALOGUE. A plain GET renders one radio per
//   proclamation owned plus None, as
//   <input type="radio" name="whichcgi" value="N" id="ncgiN" [checked]>, with
//   the name and its blurb in the <label> beside it. So nothing here holds a
//   list of proclamations: one bought tomorrow turns up by itself, and a
//   catalogue written into this file would be wrong the day it was written.
//
//   whichcgi IS THE PROCLAMATION'S OWN ID, not a position in the list. KoL
//   generates its CSS class from the same number -- Fiery is `ncgi1` and
//   whichcgi=1 -- so the ids do not shift when another is added. Even so,
//   nothing below assumes the numbers are contiguous or that 1 is anything in
//   particular; the list says what exists and the list is what is walked.
//
// AND charsheet.php IS NOT A CHAT REQUEST, which is the only reason any of
// this can be done from a script at all. GenericRequest.shouldIgnore() refuses
// submitnewchat.php and newchatmessages.php and nothing else, so the whole
// apparatus in nwi_chat.ash -- the page saying the lines because the script
// cannot -- has no bearing here. visit_url() posts this happily.

import <nwi_prefs.ash>

// One row of the cog's popup: a proclamation the host owns, or None.
record nwi_proclamation {
	int which;      // the whichcgi value, which is the proclamation's own id
	string name;    // "Fiery", or "" for None
	string blurb;   // "This name is on fire."
	boolean active; // the radio KoL rendered as checked
};

// What a switch did, or did not do. nwi_move lives in nwi_run.ash, which is
// downstream of this file, so this has a small one of its own rather than
// dragging the import graph the wrong way round.
record nwi_proclaimed {
	boolean ok;
	string why;   // why not, when nothing moved
	int which;    // what is active now
	string name;  // and what it is called
};

string NWI_PROCLAIM_LIST_PREF = "_nwiProclaimList";
string NWI_PROCLAIM_LAST_PREF = "_nwiProclaimLast";

// --- Reading the cog's popup -------------------------------------------------

// THE RADIOS, IN THE ORDER THE PAGE PUT THEM IN, which is ascending whichcgi
// and is also the order the cycle walks. KoL writes the list; this does not
// sort it.
//
// A PAGE THAT PARSES TO NOTHING IS A FAILURE, NOT AN EMPTY LIST. charsheet.php
// always has at least the None radio for anybody who owns a proclamation, and
// an empty answer means the fetch failed, the player is logged out, or KoL
// changed the markup. Switching to "the first of nothing" on the strength of
// that is how a script sets something nobody asked for, so every caller below
// checks the count before it acts.
nwi_proclamation [int] nwiProclaimParse(string page) {
	nwi_proclamation [int] out;
	if (page == "") return out;

	// The whole radio, then its label, in one pass. The label is matched
	// separately below rather than in this pattern, because the markup between
	// the two carries a <style> block and a nest of spans for the decoration
	// itself -- a single pattern spanning both would have to be greedy across
	// all of it and would match the NEXT row's label on the last iteration.
	matcher rows = create_matcher(
		"name=\"whichcgi\" value=\"(\\d+)\" id=\"ncgi(\\d+)\"([^>]*)>", page);
	while (rows.find()) {
		nwi_proclamation row;
		row.which = rows.group(1).to_int();
		row.active = rows.group(3).contains_text("checked");

		// The name and the blurb, from the <label> that follows this radio.
		// KoL writes None as a grey <small> with no bold name, and a real one
		// as "<b>Fiery</b>: This name is on fire." -- so an absent name is how
		// None is told apart, and not by its number being zero.
		//
		// CUT TO THE NEXT RADIO FIRST, so the pattern below cannot reach past
		// this row into the following one's label. A matcher over the
		// remainder rather than an offset into the page, because ASH's find()
		// takes a matcher and nothing else -- Java's find(int) is not exposed.
		string rest = page.substring(rows.end());
		matcher next = create_matcher("name=\"whichcgi\" value=\"\\d+\"", rest);
		string label = next.find() ? rest.substring(0, next.start()) : rest;

		matcher named = create_matcher("<small[^>]*><b>([^<]*)</b>:\\s*([^<]*)</small>", label);
		if (named.find()) {
			row.name = named.group(1);
			row.blurb = named.group(2);
		}
		out[count(out)] = row;
	}
	return out;
}

// What the host owns, from KoL.
//
// A FETCH, SO NOT ON THE PATH OF A SPOKEN LINE. nwiProclaimOwned() below is
// what the hook uses; this is what fills it.
nwi_proclamation [int] nwiProclaimFetch() {
	return nwiProclaimParse(visit_url("charsheet.php"));
}

// --- Keeping the list between lines -------------------------------------------

// THE LIST IS CACHED, because the alternative is a page fetch every time the
// host says anything. A proclamation is bought once and then owned forever, so
// the list is as close to constant as anything in this script -- and the
// underscore prefix means KoLmafia drops it at rollover, which is a cheap
// enough refresh for something that changes at the rate of a purchase.
//
// Stored as "which:name|which:name", not JSON: nwi_json.ash is for what the
// console reads, and this is read only by the line below it.
string nwiProclaimPack(nwi_proclamation [int] rows) {
	buffer out;
	foreach i, row in rows {
		if (out.length() > 0) out.append("|");
		// The blurb is not kept. It is shown by the gCLI row and the console
		// from a fresh fetch; caching it would mean carrying KoL's prose in a
		// preference for no reader.
		out.append(row.which + ":" + row.name);
	}
	return out.to_string();
}

nwi_proclamation [int] nwiProclaimUnpack(string packed) {
	nwi_proclamation [int] out;
	if (packed == "") return out;
	foreach i, part in packed.split_string("\\|") {
		if (part == "") continue;
		int at = part.index_of(":");
		if (at < 0) continue;
		nwi_proclamation row;
		string which = part.substring(0, at);
		// A packed list that does not parse is treated as no list at all, so
		// the next caller refetches. Half a list is worse than none: the cycle
		// would walk the half it could read and never reach the rest.
		//
		// CLEARED, NOT JUST RETURNED. The first version of this returned `out`
		// as it stood, which is the rows read BEFORE the bad one -- so a field
		// whose second entry was broken handed back a confident list of one
		// and the cache was never refetched. tests/nwi_proclaim.test.ash
		// caught it.
		if (!which.is_integer()) {
			clear(out);
			return out;
		}
		row.which = which.to_int();
		row.name = part.substring(at + 1);
		out[count(out)] = row;
	}
	return out;
}

// The list, from the cache when it has one and from KoL when it does not.
nwi_proclamation [int] nwiProclaimOwned() {
	nwi_proclamation [int] cached = nwiProclaimUnpack(get_property(NWI_PROCLAIM_LIST_PREF));
	if (count(cached) > 0) return cached;
	nwi_proclamation [int] fresh = nwiProclaimFetch();
	// ONLY A LIST WORTH HAVING IS STORED. Caching an empty answer would turn
	// one failed fetch into a feature that stays broken until rollover.
	if (count(fresh) > 0) set_property(NWI_PROCLAIM_LIST_PREF, nwiProclaimPack(fresh));
	return fresh;
}

void nwiProclaimForget() {
	set_property(NWI_PROCLAIM_LIST_PREF, "");
}

// --- Which ones the cycle is allowed to use -----------------------------------

// Both settings are read from nwi_prefs.ash, where every other one in this
// script lives: nwiProclaimOn() and nwiProclaimIncludesNone().
//
// THE LIST AND THE POSITION COME IN AS ARGUMENTS, and the preference-reading
// wrappers are the two one-liners below them. The same split nwiNextStep() in
// nwi_game.ash is built on, and for the same reason: a KoLmafia with nobody
// logged in has no preferences at all -- set_property does nothing and
// get_property answers "" -- so a cycle that read them itself could not be
// tested anywhere but in a live client, in front of the room.
nwi_proclamation [int] nwiProclaimEligible(nwi_proclamation [int] owned, boolean none) {
	nwi_proclamation [int] out;
	foreach i, row in owned {
		// None is the row with no name, not the row numbered zero -- see
		// nwiProclaimParse(). A future None at some other number still reads
		// as None, and a future proclamation numbered 0 would not.
		if (!none && row.name == "") continue;
		out[count(out)] = row;
	}
	return out;
}

nwi_proclamation [int] nwiProclaimCycle() {
	return nwiProclaimEligible(nwiProclaimOwned(), nwiProclaimIncludesNone());
}

// HOW MANY TURNS THE CYCLE HAS, FROM THE CACHE ALONE AND NEVER FROM KoL.
//
// nwiProclaimCycle() above will fetch charsheet.php when the cache is empty,
// which is right for the gCLI and for a rotation about to happen, and quite
// wrong for the console -- which asks for the whole of the game's state every
// three seconds. A page poll must never become a page fetch.
//
// SO AN EMPTY CACHE ANSWERS -1, "not known", rather than 0, "nothing to
// rotate between". The console draws a warning off this and a warning about
// something unknown is worse than none.
int nwiProclaimTurnsCached() {
	nwi_proclamation [int] cached = nwiProclaimUnpack(get_property(NWI_PROCLAIM_LIST_PREF));
	if (count(cached) == 0) return -1;
	return count(nwiProclaimEligible(cached, nwiProclaimIncludesNone()));
}

// --- Moving it on --------------------------------------------------------------

// THE SWITCH, AND THEN THE PROOF. KoL answers the POST with the character
// sheet, so the radio it renders as checked is the switch's own receipt --
// which is why this reads it rather than taking a 200 for an answer. The same
// standard nwi_relay.js's postGraf() holds KoL to, for the same reason: a page
// that answers "fine" and did nothing is the failure that looks like success.
nwi_proclaimed nwiProclaimSet(int which) {
	nwi_proclaimed out;
	out.which = -1;

	string page = visit_url("charsheet.php?action=namecgi&whichcgi=" + which
		+ "&pwd=" + my_hash(), true);
	if (page == "") {
		out.why = "KoL said nothing back";
		return out;
	}

	nwi_proclamation [int] now = nwiProclaimParse(page);
	if (count(now) == 0) {
		out.why = "could not read the proclamation list back";
		return out;
	}

	foreach i, row in now {
		if (!row.active) continue;
		out.which = row.which;
		out.name = row.name;
	}
	if (out.which != which) {
		out.why = "asked for " + which + ", KoL kept "
			+ (out.which < 0 ? "nothing" : out.which.to_string());
		return out;
	}

	// THE ANSWER IS ALSO A FRESH CATALOGUE, so the cache is refreshed from it
	// rather than left to drift. A proclamation bought since the cache was
	// filled turns up here without anybody asking for a refresh.
	set_property(NWI_PROCLAIM_LIST_PREF, nwiProclaimPack(now));
	set_property(NWI_PROCLAIM_LAST_PREF, which.to_string());
	out.ok = true;
	return out;
}

// WHERE THE CYCLE STANDS, and what comes after it.
//
// OFF THE RECORDED LAST RATHER THAN OFF WHAT IS ACTIVE NOW. Reading the active
// one would mean a page fetch before every line, and would also hand the cycle
// to anything else that changes the setting -- the cog itself, another script
// -- so a host who picked one by hand would find the rotation starting over
// from wherever they landed. The recorded position is this feature's own.
int nwiProclaimStep(nwi_proclamation [int] cycle, string last) {
	// FEWER THAN TWO IS NOT A CYCLE. One proclamation owned with None left
	// out, or a list that could not be read at all, both land here, and in
	// neither case is there a next one to move to.
	if (count(cycle) < 2) return -1;

	int at = -1;
	if (last.is_integer()) {
		foreach i, row in cycle {
			if (row.which == last.to_int()) at = i;
		}
	}
	// AN UNKNOWN POSITION STARTS AT THE TOP rather than erroring: a cleared
	// preference, a first run, a value KoLmafia never stored because nobody
	// was logged in, or a proclamation dropped from the cycle by the None
	// setting changing -- all land here, and in every one of them the right
	// thing is to carry on from the beginning.
	return cycle[(at + 1) % count(cycle)].which;
}

int nwiProclaimNextWhich() {
	return nwiProclaimStep(nwiProclaimCycle(), get_property(NWI_PROCLAIM_LAST_PREF));
}

nwi_proclaimed nwiProclaimNext() {
	nwi_proclaimed out;
	out.which = -1;
	int next = nwiProclaimNextWhich();
	if (next < 0) {
		// NOT AN ERROR. One proclamation owned with None excluded is a cycle of
		// one, which is a setting the host chose and not a fault to report at
		// them every time they speak.
		out.why = count(nwiProclaimOwned()) == 0
			? "could not read the proclamation list"
			: "nothing to rotate between";
		return out;
	}
	return nwiProclaimSet(next);
}

// --- Who said it -----------------------------------------------------------------

// THE SENDER ARRIVES AS MARKUP WHEN THE NAME IS DECORATED, which is this
// feature's own doing and very nearly shipped as a bug in it.
//
// KoLmafia hands a chatbot script the sender as KoL wrote it, and KoL writes a
// decorated name as markup -- `<span data-pname="X"><span class="ncgi1c">X
// </span></span>` -- so the moment the rotation puts a proclamation ON, the
// host's own name stops comparing equal to my_name(), nwiProclaimTurn()
// returns, and the rotation moves exactly once and then never again. A plain
// name arrives plain, so the first switch works and the second does not, which
// is the worst shape a bug of this kind can have.
//
// data-pname FIRST, because KoL puts the name there in full and it is the one
// place that cannot have been broken up by the decoration. The fallback strips
// tags without putting anything in their place: the colouring falls BETWEEN
// letters -- `<span class="ncgi1c">C<i></i></span>OWLick` is one name, not two
// -- so replacing a tag with a space would make "C OWLick" of it.
string nwiProclaimPlain(string sender) {
	if (!sender.contains_text("<")) return sender;
	matcher named = create_matcher("data-pname=\"([^\"]*)\"", sender);
	if (named.find()) return named.group(1);
	return create_matcher("<[^>]*>", sender).replace_all("");
}

// --- The turn taken after each line the host says -------------------------------

// WHAT THE CHATBOT HOOK CALLS, and the only thing it calls. See nwiChat() in
// nwi_bot.ash for why the hook is there and how the host's lines reach it.
//
// AFTER THE LINE, NOT BEFORE IT, which is the one compromise in this feature
// and is worth stating where someone will read it. There is no hook on a chat
// send: RelayRequest.run() answers a chat request and returns before it would
// consider a relay override, so nothing can choose a proclamation and then
// speak. What this does instead is move the setting on once a line has gone,
// so the NEXT one differs -- which looks the same in a room (no two
// consecutive lines alike) and is not the same thing (the first line after
// switching the feature on wears whatever was already set).
//
// THE POST RATE IS ALREADY BOUNDED, by the senders rather than by anything
// here. Every line this script says passes nwiPace() -- nwiSendGapSeconds,
// two by default -- and the console's reads are thirty seconds apart, so the
// busiest case, a game confirming fifty signups, is one charsheet.php post
// every couple of seconds and not fifty at once. A host typing by hand is
// slower than that. So this has no gap of its own to get wrong.
//
// AND IT NEVER REPORTS A FAILURE AT THE HOST. A proclamation that did not move
// is worth nothing to somebody mid-conversation, and this runs on the chat
// script's own queue where a printed line would arrive detached from anything
// they did. The gCLI's `proclaim next` is where a reason is wanted, and it
// gives one.
void nwiProclaimTurn(string sender) {
	// The switch first, so a host who never turns this on pays one preference
	// read and nothing else -- nwiChat()'s comment accounts for it.
	if (!nwiProclaimOn()) return;
	if (sender == "" || my_name() == "") return;
	if (nwiProclaimPlain(sender).to_lower_case() != my_name().to_lower_case()) return;
	nwiProclaimNext();
}
