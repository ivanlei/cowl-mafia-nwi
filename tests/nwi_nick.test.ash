// tests/nwi_nick.test.ash -- what a player may call themselves, and what
// they may type at us.
//
// Run from inside KoLmafia:
//   call tests/nwi_nick.test.ash
//
// NO PREFERENCE IS WRITTEN HERE, and that is the point of the file. The
// nickname STORE is a preference, which needs a logged-in session -- so the
// parts that decide things are apart from it and are checked here, and only
// the writing and the reply are left for the game suite. The same split
// nwiShelfListOf/nwiShelfList and nwiPrizeCountOf/nwiPrizeCount keep.
//
// WHAT IS ACTUALLY NEW HERE is that the text is a PLAYER'S. A host typing a
// nickname into the console is one person being careless; a chat command is
// everybody, and a nickname goes into a preference file that is one line per
// setting, into chat lines that are split to fit, and onto the console. So
// every rule about what a nickname may be is pinned, not just the happy one.

import <nwi_bot.ash>

int failures = 0;

void check(string what, string got, string want) {
	if (got == want) print("ok   " + what + ": \"" + got + "\"");
	else {
		print("FAIL " + what + ": got \"" + got + "\", wanted \"" + want + "\"", "red");
		failures = failures + 1;
	}
}

void checkBool(string what, boolean got, boolean want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

void checkInt(string what, int got, int want) {
	if (got == want) print("ok   " + what + ": " + got);
	else {
		print("FAIL " + what + ": got " + got + ", wanted " + want, "red");
		failures = failures + 1;
	}
}

void main() {
	// --- Taking the command word off -------------------------------------------

	check("the ordinary one", nwiNickFrom("!nick Birdy", "!nick"), "Birdy");
	check("space before it is nothing", nwiNickFrom("   !nick Birdy", "!nick"), "Birdy");
	check("and space after it", nwiNickFrom("!nick    Birdy   ", "!nick"), "Birdy");
	// People type one. The command is a word, not a sentence, and the colon is
	// how somebody writes a command they think is a field.
	check("a colon after it is not part of the name",
		nwiNickFrom("!nick: Birdy", "!nick"), "Birdy");

	// A nickname of two words is a nickname. Only the RUN of spaces goes.
	check("two words stay two words",
		nwiNickFrom("!nick Big Bird", "!nick"), "Big Bird");
	check("but not a run of spaces",
		nwiNickFrom("!nick Big     Bird", "!nick"), "Big Bird");

	// BARE MEANS FORGET IT, which is what an empty nickname has always meant
	// on the console side. It has to come back empty rather than as something,
	// because the answer to it is a different sentence.
	check("a bare command is no nickname", nwiNickFrom("!nick", "!nick"), "");
	check("and so is one with only spaces", nwiNickFrom("!nick    ", "!nick"), "");

	// THE COMMAND WORD IS TAKEN OFF BY LENGTH, so a host may set it to
	// anything -- including something with a space in it, which splitting on a
	// space would tear in half.
	check("a command word of two words", nwiNickFrom("!call me Birdy", "!call me"), "Birdy");
	// The caller has already matched the start case-insensitively, so this has
	// to cut the same number of characters whatever case it arrived in.
	check("case in the command does not shift the cut",
		nwiNickFrom("!NICK Birdy", "!nick"), "Birdy");

	// --- What a nickname may be ------------------------------------------------

	// --- An allow list, not a list of things to strip --------------------------
	//
	// THE STORE'S OWN SEPARATORS still have to go: nwiNicknames is
	// "name=nick|name=nick", so a nickname holding either would be read back
	// as a different player, or as two. They are not on the list.
	//
	// A SPACE AND NOT NOTHING. This used to delete them, which quietly joined
	// words that were apart -- "Big|Bird" came out "BigBird", a nickname
	// nobody typed. A space says what happened and the collapse tidies it.
	check("a pipe becomes a space", nwiCleanNick("Bir|dy"), "Bir dy");
	check("an equals too", nwiCleanNick("Bir=dy"), "Bir dy");

	// AND EVERYTHING NOBODY THOUGHT OF, which is the reason for an allow list
	// rather than a longer blocklist. None of these was ever named anywhere:
	check("a slash goes -- it opens a chat command",
		nwiCleanNick("Bir/dy"), "Bir dy");
	check("angle brackets go -- a reply's own <nickname> is written with them",
		nwiCleanNick("<nickname>"), "nickname");
	check("an ampersand goes -- it starts an HTML entity",
		nwiCleanNick("B&dy"), "B dy");
	check("and so does anything else", nwiCleanNick("Bir{}[]dy"), "Bir dy");

	// WHAT IS ON THE LIST, because a filter that eats real names is worse than
	// none. People are called these things.
	check("an apostrophe stays", nwiCleanNick("O'Brien"), "O'Brien");
	check("the curly one too, which is what chat sends",
		nwiCleanNick("O’Brien"), "O’Brien");
	check("a hyphen stays", nwiCleanNick("Jean-Luc"), "Jean-Luc");
	check("an underscore stays, as KoL names have them",
		nwiCleanNick("Big_Bird"), "Big_Bird");
	check("and a full stop", nwiCleanNick("Mr. Bird"), "Mr. Bird");

	// A KoLmafia PREFERENCE IS ONE LINE OF A FILE. A newline in a value does
	// not make a strange nickname, it makes a settings file that no longer
	// parses -- so it cannot be allowed in even though KoL's chat cannot
	// carry one today. That is a fact about chat, not about this function.
	check("a newline becomes a space", nwiCleanNick("Big\nBird"), "Big Bird");
	check("a return too", nwiCleanNick("Big\rBird"), "Big Bird");
	check("and a tab", nwiCleanNick("Big\tBird"), "Big Bird");

	// --- Long ones are cut, not refused ----------------------------------------
	//
	// A nickname is said in chat lines that are split to fit, and forty of
	// them go in two messages. A player who gets a shorter one than they asked
	// for sees that in the answer, which quotes what they actually got.
	string long = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
	checkInt("a long nickname is cut to the limit",
		nwiCleanNick(long).length(), NWI_NICK_MAX);
	checkInt("one that fits is left alone", nwiCleanNick("Birdy").length(), 5);
	// Cut at the limit and then tidied, so a cut landing on a space does not
	// leave one dangling at the end.
	check("and the cut does not leave a trailing space",
		nwiCleanNick("aaaaaaaaaaaaaaaaaaa Bird"), "aaaaaaaaaaaaaaaaaaa");

	// The whole way through, which is how a player would actually hit it.
	checkInt("a long one through the command too",
		nwiNickFrom("!nick " + long, "!nick").length(), NWI_NICK_MAX);

	// --- Nothing is tidied that is theirs --------------------------------------
	//
	// It is their name for themselves. Case especially: "BIRDY" is a choice.
	check("shouting is allowed", nwiCleanNick("BIRDY"), "BIRDY");

	// BUT PUNCTUATION IS NOT, and this check used to assert the opposite --
	// it was written when the rule was a blocklist of two characters and
	// everything else went through. An allow list is a decision about each
	// one, and "!" and "?" are not in names; they are in jokes. The cost is
	// real and worth writing down: THE HOST IS HELD TO THE SAME LIST, since
	// the console box and the chat command go through this same function on
	// purpose -- neither side outranks the other. One constant changes it.
	check("exclamation and question marks are not",
		nwiCleanNick("B!rdy?"), "B rdy");

	// --- What a player may type at us ------------------------------------------
	//
	// THE INVARIANT THAT MAKES THIS SAFE. nwiNormal() is already an allow list
	// and a tighter one; what it is not is a guard on the text that gets
	// stored and shown. So the filter at the door must leave the matcher
	// seeing EXACTLY what it would have seen -- otherwise a filter meant to be
	// careful quietly moves picks onto different prizes.
	//
	// Every one of these is a shape that has been on a real shelf or in a real
	// message.
	string [int] typed;
	typed[0] = "Hodgman's blanket";
	typed[1] = "hodgmans blanket";
	typed[2] = "&quot;Remember the Trees&quot; Shirt";
	typed[3] = "1-ball please!";
	typed[4] = "I'll take that nanite-infested candy cane please";
	typed[5] = "earthenwaer muffin tin";
	typed[6] = "pie man was not meant to eat";
	typed[7] = "whetstones";
	typed[8] = "Doc Clock’s thyme cocktail";
	typed[9] = "gland";
	typed[10] = "mini kiwi aioli <<<";
	typed[11] = "{crutch}";
	typed[12] = "spice melange | lol";
	foreach i, said in typed {
		check("the matcher sees the same thing: \"" + said + "\"",
			nwiNormal(nwiSaidClean(said)), nwiNormal(said));
	}

	// THE TWO THAT LOOK WRONG ON THE LIST AND ARE NOT.
	//
	// An apostrophe is KEPT because nwiNormal deletes it rather than spacing
	// it -- spacing it here would hand the matcher "hodgman s blanket".
	check("an apostrophe survives the door", nwiSaidClean("Hodgman's"), "Hodgman's");
	// "&", "#" and ";" are kept because chat sends an item's quotes as an
	// ENTITY and nwiNormal decodes before anything else. Space the "&" and the
	// matcher reads the word "quot" in the middle of the name.
	check("an entity survives the door whole",
		nwiSaidClean("&quot;Remember the Trees&quot; Shirt"),
		"&quot;Remember the Trees&quot; Shirt");

	// AND WHAT DOES GO. The record is tab separated with "|" between a pick's
	// fields, and the console shows these words to the host.
	check("the record's own separator goes",
		nwiSaidClean("whet stone | lol"), "whet stone   lol");
	check("a newline goes, and a tab",
		nwiSaidClean("whet\nstone\tplease"), "whet stone please");
	check("and a brace, which nothing named",
		nwiSaidClean("{whet stone}"), " whet stone ");

	// NEVER DELETED, ALWAYS SPACED. A deleted character joins two words, and
	// "pie-man" would stop being "pie man" to the matcher.
	checkInt("the length does not change", nwiSaidClean("a{b}c").length(), 5);

	// --- Nothing a player types may become a record row ------------------------
	//
	// THE ONE THAT WAS REAL. The game record is key<tab>value<newline>, and
	// nwiWrite() dropped a tab and a newline from both halves. It did not drop
	// a CARRIAGE RETURN -- and KoLmafia reads the file back through
	// BufferedReader.readLine(), which ends a line on "\r" as readily as on
	// "\n". So a value carrying one did not make an odd row, it made two.
	//
	// Measured: three lines written, one carrying "hi\rphase<tab>done", and
	// file_to_map() handed back FOUR rows, the extra one being [phase] =
	// [done]. That is any key at all written into the record by whoever typed
	// the value, and file_to_map keeps the LAST value for a repeated key.
	//
	// Checked at BOTH locks, because they fail differently: the door is a
	// thing somebody has to remember to use and the writer is not.
	string forge = "whet stone\rphase\tdone";
	check("the door takes the carriage return out",
		nwiSaidClean(forge), "whet stone phase done");
	check("and so does the writer, on its own",
		nwiRecordSafe(forge), "whet stone phase done");
	check("the writer drops a newline too", nwiRecordSafe("a\nb"), "a b");
	check("and a tab, which is the field separator", nwiRecordSafe("a\tb"), "a b");

	// A KEY IS AS DANGEROUS AS A VALUE -- nwiWrite() cleans both, since a key
	// carrying a tab writes a row whose value starts early.
	check("a key cannot carry a separator either",
		nwiRecordSafe("pick:some\tone"), "pick:some one");

	// AND NOTHING IS LEFT THAT WOULD BREAK THE CONSOLE. A raw control
	// character inside a JSON string is not valid JSON, and the page answers a
	// parse failure with "The script did not answer. Is it installed?" -- so
	// one character in a nickname took the console out and blamed the install.
	check("a nickname cannot carry one", nwiCleanNick("Bir\rdy"), "Bir dy");

	// --- A nickname that is somebody's real name --------------------------------
	//
	// WHAT IT COSTS TO GET WRONG. A nickname is what the host says out loud all
	// evening -- the roster, the nudges, the winners -- so a player calling
	// themselves by another player's name makes a line that names the wrong
	// person, and the line that matters most is the one that reads the winners
	// out.
	//
	// Every case below is a way round it that somebody would actually type.
	//
	// NAMED RATHER THAN WRITTEN AT THE CALL: ASH takes an aggregate literal in
	// a declaration and nowhere else, so nwiNickTaken(.., { "Spile" }) is
	// "Expected ), found {".
	string [int] here = { "Spile", "Dr Ragon", "COwliCK" };
	string [int] underscored = { "Mortise_Lock" };
	string [int] twoPlayers = { "Spile", "Dowel" };

	checkBool("another player's name is taken",
		nwiNickTaken("Spile", "Tenon", here), true);
	checkBool("and so is the host's",
		nwiNickTaken("COwliCK", "Tenon", here), true);
	// THEIR OWN NAME IS THEIRS, which is not a special case so much as the
	// absence of one: "!nick Spile" from Spile asks to be called what they are
	// already called.
	checkBool("their own name is theirs",
		nwiNickTaken("Spile", "Spile", here), false);
	checkBool("whatever case they type it in",
		nwiNickTaken("sPiLe", "tenon", here), true);
	// KoL WRITES A NAME BOTH WAYS -- spaces in chat, underscores in a URL --
	// and both spellings reach this. Comparing them literally would let
	// exactly one of them through, and it would be the deliberate one.
	checkBool("an underscore does not get round a space",
		nwiNickTaken("Dr_Ragon", "Tenon", here), true);
	checkBool("nor a space round an underscore",
		nwiNickTaken("mortise lock", "Tenon", underscored), true);
	checkBool("a name nobody in the game has is free",
		nwiNickTaken("Birdy", "Tenon", here), false);
	// A BARE "!nick" clears the nickname and must not be refused on the way --
	// there is nothing in an empty string to collide with.
	checkBool("and an empty nickname is not taken",
		nwiNickTaken("", "Tenon", here), false);
	// A NICKNAME IS NOT CHECKED AGAINST ANOTHER NICKNAME, only against real
	// names. Two players calling themselves the same thing is the host's to
	// sort out in the channel; the list handed in holds KoL names and nothing
	// else, which is what nwiNickTakenNames() builds.
	checkBool("two players may still choose the same nickname",
		nwiNickTaken("Birdy", "Tenon", twoPlayers), false);

	if (failures == 0) print("nwi_nick: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
