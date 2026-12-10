// nwi_chat.ash -- everything this script says, and the only place it says it.
//
// TWO ROUTES, AND THE DIFFERENCE IS NOT A STYLE CHOICE.
//
// A private message goes through KoLmafia: chat_private() passes
// channelRestricted = false, so it is never weighed against the scripted-chat
// latch and never trips it. KoLmafia logs it, the chat pane shows it, and the
// host's own record of the game is the one KoLmafia keeps. There is no reason
// to do anything else, and every reason not to.
//
// A channel message cannot. KoLmafia keeps a one-way latch: any scripted
// message whose echoed recipient is not null, empty or one of the five clan
// channels sets scriptedMessagesEnabled false, and NOTHING sets it back. A
// script gets exactly one /talkie line per session and is then silent for the
// rest of it, in every channel, with no error -- chat_clan() and chat_macro()
// simply return. So the announcements are posted the way the browser posts
// them, straight to submitnewchat.php, which never reaches ChatSender and
// therefore never reaches the latch.
//
// THAT GUARD EXISTS FOR A REASON AND STEPPING AROUND IT MAKES IT OURS. It is
// what stops a looping script getting an account muted by KoL. So this file
// carries the replacement, and the replacement is three things, all of them
// in one place because a second sender is how one of them gets forgotten:
//
//   a DAILY CAP, not a session one. A counter that resets when KoLmafia
//   restarts is a counter a crash-looping script resets for itself; an
//   underscore preference resets at rollover and nowhere else.
//
//   a MINIMUM GAP between anything said at all. KoLmafia paces outgoing chat
//   not at all -- KoL's own spam protection is the only limit there has ever
//   been -- and a game confirms fifty signups in the few minutes after it
//   opens.
//
//   a DRY RUN, on until the host turns it off, which prints the exact line
//   that would have gone out. The first thing anybody does with a new install
//   is start a game to see what happens, and the cost of finding out in
//   public is other people's evening.
//
// None of the three applies only to the channel route. A PM storm is no more
// welcome than a channel one, and a dry run that still sent fifty private
// messages would not be a dry run.

import <nwi_prefs.ash>

// KoL's own limit on one line of chat, and KoLmafia's: ChatSender.getGrafs()
// splits anything longer. The whole graf is measured here rather than just the
// message, because the graf is what is submitted and the channel prefix is
// part of it.
int NWI_LINE = 256;

string NWI_SENT_PREF = "_nwiSent";
string NWI_LAST_PREF = "_nwiLastSaid";

// --- The two guards everything passes through --------------------------------

int nwiSentToday() {
	string at = get_property(NWI_SENT_PREF);
	return at.is_integer() ? at.to_int() : 0;
}

// Zero is no ceiling, which is the default. See nwiDailySendCap().
boolean nwiMaySend() {
	int cap = nwiDailySendCap();
	return cap <= 0 || nwiSentToday() < cap;
}

// Only as long as is left of the gap, so a game that is already going slowly
// is not slowed further. Measured from the last thing said rather than from a
// timer, so a page render and a chat handler cannot each spend the gap.
void nwiPace() {
	int gap = nwiSendGapSeconds();
	if (gap <= 0) return;
	string at = get_property(NWI_LAST_PREF);
	int last = at.is_integer() ? at.to_int() : 0;
	int now = now_to_int() / 1000;
	int since = now - last;
	if (since >= 0 && since < gap) waitq(gap - since);
	set_property(NWI_LAST_PREF, (now_to_int() / 1000).to_string());
}

void nwiCount() {
	set_property(NWI_SENT_PREF, (nwiSentToday() + 1).to_string());
}

// What the console reports having actually said, after it has said it.
//
// COUNTED ON THE WAY BACK, not on the way out. The old channel path counted
// before it knew, and since the send was being refused by mafia the day's
// tally read five when nothing had been said at all. A number that counts
// what happened is the whole point of having one.
void nwiCounted(int lines) {
	if (lines <= 0) return;
	set_property(NWI_SENT_PREF, (nwiSentToday() + lines).to_string());
}

// --- A kmail ------------------------------------------------------------------
//
// NOT A PRIVATE MESSAGE, and the reason is length. A chat line is 256
// characters, so forty prizes is four or five messages arriving out of a
// machine at two second intervals -- which is spam, counts five against the
// day's cap, and scrolls away. A kmail is one message of any length that the
// player can go back and read while they are standing at the Display Case.
//
// BUILT BY HAND, because ASH has no kmail function. The fields are
// SendMailRequest's: action=send, towho, message -- and towho is a player ID,
// not a name, which is what get_player_id() is for. A POST, like the browser's
// own compose form.
//
// Nothing here goes near submitnewchat.php, so the refusal that stops a script
// posting in a channel does not apply: sendmessage.php is not a chat request
// and GenericRequest.shouldIgnore() lets it through.
// KoL's own ceiling on one kmail, from the wiki's KMail page: "The character
// limit for a single KMail is 2000." Whether it truncates or refuses above
// that is not something this has tested, and neither is a thing to find out
// with a player's prize list -- so nothing is sent over it.
int NWI_KMAIL = 2000;

// A joined list cut into pieces that each fit, broken between entries and
// never inside one.
//
// A SHELF CAN OUTGROW ONE KMAIL. Thirteen prizes is 282 characters and forty
// is about 900, so an ordinary game is nowhere near it -- but a shelf of
// eighty-odd would be, and the failure would be a player reading a list that
// stopped early and believing it was the whole shelf.
//
// THE SEPARATOR IS GIVEN, not assumed to be ", ". The kmail now puts one prize
// a line, and breaking that on a comma would cut inside a name rather than
// between entries. It is worth saying that the comma was never quite safe
// either: KoL item names contain commas -- it is why nwiSendPrize() names a
// prize by id -- so a shelf holding one of those could be cut in the middle of
// it. A newline cannot appear in an item name, so the kmail's own splitting is
// exact for the first time.
string [int] nwiChunk(string list, int room, string sep) {
	string [int] out;
	if (list == "" || sep == "") return out;
	string rest = list;
	while (rest.length() > room) {
		// The last entry boundary that still fits. index_of walks forward, so
		// this walks the breaks rather than the characters.
		int cut = -1;
		int at = rest.index_of(sep);
		while (at >= 0 && at <= room) {
			cut = at;
			at = rest.index_of(sep, at + 1);
		}
		// One entry longer than a whole kmail: nothing to do but let it go
		// long rather than lose it.
		if (cut < 0) break;
		out[count(out)] = rest.substring(0, cut);
		rest = rest.substring(cut + sep.length());
	}
	out[count(out)] = rest;
	return out;
}

// BELOW the version it calls: ASH resolves against what it has already read.
string [int] nwiChunk(string list, int room) {
	return nwiChunk(list, room, ", ");
}

boolean nwiKmail(string who, string text) {
	if (who == "" || text == "") return false;
	if (!nwiMaySend()) return false;

	if (nwiDryRun()) {
		print("[nwi dry run] kmail to " + who + ": " + text, "olive");
		return true;
	}

	string id = get_player_id(who);
	if (id == "" || id == "0") return false;

	nwiPace();
	// THREE ARGUMENTS, and the third is the whole of it: `encoded` tells
	// KoLmafia the query is ALREADY encoded. Without it,
	// GenericRequest.constructURLString() calls addFormFields(query, false),
	// which encodes every value a second time -- and a player's shelf list
	// arrived as "On+the+shelf+marked+NWI%3A+pie+crust%2C...", encoded once by
	// url_encode() and then read literally.
	//
	// Encoding here rather than handing the text over raw, because the message
	// is a query parameter: an item name carrying an & or an = would otherwise
	// end the field and start another one.
	string url = "sendmessage.php?action=send"
		+ "&pwd=" + my_hash()
		+ "&towho=" + id
		+ "&message=" + text.url_encode();
	string page = visit_url(url, true, true);
	// KoL answers the compose form again with its own complaint when a message
	// does not go; "Message sent." is what success says.
	boolean went = page.contains_text("Message sent");
	// COUNTED ON THE WAY BACK, which is what nwiCounted()'s own header asks
	// for and what this did not do. The count ran before the test, so a kmail
	// KoL refused still spent one against the day's cap -- and nwiMailShelf()
	// falls back to nwiSayTo() when a kmail will not go, which counts again,
	// so one refused kmail cost two. "A number that counts what happened is
	// the whole point of having one."
	if (went) nwiCount();
	return went;
}

// --- Splitting a long line ---------------------------------------------------
//
// The roster is the reason this exists: the host reads forty-odd names back
// and it takes two messages every time. Splitting on a space rather than a
// count is the whole of it -- a name cut in half is a name nobody recognises
// as theirs.
//
// NO ELLIPSIS IS ADDED, which this comment used to imply and the code has
// never done. The host types one by hand -- in the real games the first
// message ends in two dots and the second opens with three -- and whether this
// should do the same is a question nobody has asked yet.

string [int] nwiSplit(string text, int room) {
	string [int] out;
	int n = 0;
	string rest = text;
	while (rest.length() > room) {
		// The last space that still fits. A word longer than the whole line is
		// not a thing chat can carry, so it is cut where it falls rather than
		// looping for ever.
		int cut = -1;
		int i = room;
		while (i > 0 && cut < 0) {
			if (rest.substring(i - 1, i) == " ") cut = i - 1;
			i = i - 1;
		}
		if (cut <= 0) cut = room;
		out[n] = rest.substring(0, cut);
		n = n + 1;
		rest = rest.substring(cut);
		while (rest.starts_with(" ")) rest = rest.substring(1);
	}
	if (rest != "") {
		out[n] = rest;
	}
	return out;
}

// --- Saying it ----------------------------------------------------------------

record nwi_said {
	boolean sent;      // it really went out, from here
	// The console has to say these, because this script cannot.
	//
	// RuntimeLibrary.visit_url() asks GenericRequest.shouldIgnore() before it
	// sends anything, and that ends "|| request.isChatRequest", which is true
	// for submitnewchat.php. So the call returns an empty buffer and never
	// reaches KoL. Measured on a vanilla r29485 install: five announcements
	// counted as sent, length 0 every time, and nothing in the channel.
	//
	// The relay browser's own chat window posts to the same URL and works,
	// because mafia sees that as a request from a browser rather than from a
	// script. So the lines are handed to the page and the page says them.
	// See nwi_relay.js's sayThem().
	boolean toPage;
	int lines;
	string why;        // why not, when nothing went out
	string [int] text; // exactly what went out, or is to be said
};

// A channel line, posted the way the browser posts one.
//
// `channel` is bare -- "talkie", not "/talkie" -- because that is how the
// setting reads and because a leading slash in the middle of a graf is how a
// message becomes a command.
nwi_said nwiSayIn(string channel, string text) {
	nwi_said out;
	if (text == "") { out.why = "nothing to say"; return out; }
	// NO CHANNEL IS NOT A CHANNEL NAMED "". The prefix below would come out as
	// "/ ", and KoL reads a graf whose command it does not recognise as an
	// ordinary chat message -- so a line meant for nowhere would be said
	// somewhere, which is the one accident this file exists to prevent.
	// Six callers in nwi_run.ash hand nwiHomeChannel()'s answer straight to
	// this without looking at it.
	if (channel == "") { out.why = "no channel to say it in"; return out; }
	string prefix = "/" + channel + " ";
	string [int] lines = nwiSplit(text, NWI_LINE - prefix.length());

	foreach i, line in lines {
		// The cap is still weighed HERE, before a line is handed over, so a
		// runaway cannot be fixed by the page choosing not to count. What the
		// page reports back is only how far it got.
		if (!nwiMaySend()) {
			out.why = "the daily send cap (" + nwiDailySendCap() + ") is reached";
			return out;
		}
		out.text[count(out.text)] = prefix + line;
		out.lines = out.lines + 1;
	}

	// A dry run is printed here and goes no further: the page must not be
	// handed lines it would really say.
	if (nwiDryRun()) {
		foreach i, graf in out.text print("[nwi dry run] " + graf, "olive");
		return out;
	}

	out.toPage = out.lines > 0;
	return out;
}

// A private message, through KoLmafia, which has never restricted them.
nwi_said nwiSayTo(string who, string text) {
	nwi_said out;
	if (who == "" || text == "") { out.why = "nothing to say"; return out; }
	// Room for the recipient, since KoLmafia turns this into "/msg <who> ..."
	// on the way out and the limit is on the whole thing.
	string [int] lines = nwiSplit(text, NWI_LINE - who.length() - 8);

	foreach i, line in lines {
		if (!nwiMaySend()) {
			out.why = "the daily send cap (" + nwiDailySendCap() + ") is reached";
			return out;
		}
		out.text[count(out.text)] = "/msg " + who + " " + line;
		if (nwiDryRun()) {
			print("[nwi dry run] /msg " + who + " " + line, "olive");
			out.lines = out.lines + 1;
			continue;
		}
		nwiPace();
		// A message beginning with a slash is a command, and chat_private()
		// silently drops one rather than sending it -- so a pick that happens
		// to start with "/" gets a leading space instead of nothing at all.
		chat_private(who, line.starts_with("/") ? " " + line : line);
		nwiCount();
		out.lines = out.lines + 1;
	}
	out.sent = out.lines > 0;
	return out;
}

// A graf said exactly as written, with no channel prefix.
//
// nwiSayIn() puts "/talkie " on the front of everything, which is right for a
// line IN a channel and wrong for a chat COMMAND. /kenneth is the only one of
// these the game needs.
nwi_said nwiSayRaw(string graf) {
	nwi_said out;
	if (graf == "") { out.why = "nothing to say"; return out; }
	if (!nwiMaySend()) {
		out.why = "the daily send cap (" + nwiDailySendCap() + ") is reached";
		return out;
	}
	out.text[0] = graf;
	out.lines = 1;
	if (nwiDryRun()) {
		print("[nwi dry run] " + graf, "olive");
		return out;
	}
	out.toPage = true;
	return out;
}

// Whether anything is going to be said in /talkie at all -- either the game is
// played there or it is one of the channels announced in.
boolean nwiTalkieInUse() {
	return nwiPlayIn() == "talkie" || nwiChannelOn("talkie");
}

// Where the game is played. Everything else is a signpost pointing back at it.
//
// A PREFERENCE, not a rule about the order of the ticks. This used to be "the
// first channel ticked on", which decided where a host's game happened without
// anything on the page saying so -- untick /talkie and the game silently moved
// to /clan. The page draws a radio button now and this reads it. See
// nwiPlayIn().
//
// It always answers one of the three, so the empty-channel guard in nwiSayIn()
// is no longer reachable through here. It stays anyway: six callers in
// nwi_run.ash hand this straight to that function, and a guard against a graf
// of "/ " is worth keeping whether or not today's callers can trip it.
string nwiHomeChannel() {
	return nwiPlayIn();
}

// The same announcement in several channels. Each one gets its own wording,
// because the signpost has to say where to go and the home channel is already
// there.
//
// THE HOME CHANNEL IS WHERE THE HOST SAYS THE GAME IS rather than the one
// called "talkie" -- nwiPlayIn(), which replaced "the first channel ticked on".
// A host who runs their game in /clan or /games has every right to, and
// hard-coding the name is how the signpost itself came to name the wrong room
// on 2026-12-09. See nwiSayOpenElsewhere() in nwi_prefs.ash.
nwi_said nwiAnnounce(string here, string elsewhere) {
	nwi_said out;
	string freq = nwiTalkieFrequency();
	// WHERE THE GAME IS, for the signpost to name. The elsewhere lines used to
	// write "/talkie <freq>" out by hand, which is right for the host this was
	// built from and wrong for every other: see nwiSayOpenElsewhere().
	string where = nwiChannelSaid();
	string home = nwiHomeChannel();
	foreach i, channel in nwiChannelOrder() {
		// THE PLAY-IN CHANNEL IS ALWAYS ANNOUNCED TO, tick or no tick. It is
		// where the game is: a host cannot sensibly ask for a game in /clan
		// that /clan is never told about. The page draws that row's tick on
		// and disabled for the same reason.
		if (channel != home && !nwiChannelOn(channel)) continue;
		string line = channel == home ? here : elsewhere;
		line = nwiFill(nwiFill(line, "freq", freq), "channel", where);
		nwi_said one = nwiSayIn(channel, line);
		out.lines = out.lines + one.lines;
		foreach j, said in one.text out.text[count(out.text)] = said;
		if (one.why != "" && out.why == "") out.why = one.why;
		// CARRIED, not recomputed. Every channel in one announcement is in the
		// same run, so they are all for the page or all a printed dry run --
		// but leaving this out is a silent fault of exactly the shape this
		// rewrite is fixing: the lines would land in `said`, the page would
		// never be asked to say them, and the Results box would show an
		// announcement that went nowhere.
		if (one.toPage) out.toPage = true;
	}
	// `sent` stays false: nothing in a channel goes out from here. Private
	// messages are the only thing this script says itself, in nwiSayTo().
	return out;
}
