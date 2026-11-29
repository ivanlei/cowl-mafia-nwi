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

	if (failures == 0) print("nwi_nick: all cases passed", "green");
	else print(failures + " failure(s)", "red");
}
