// nwi_chatbot.ash -- the chatbot script, and nothing else.
//
// Install it with:  set chatbotScript = nwi_chatbot.ash
//
// THREE PARAMETERS, which is what stock KoLmafia hands a chatbot script:
// sender, what they said, and the channel -- empty for a private message,
// "/clan" or "/talkie" for those two. Nothing else reaches here: a chatbot
// script never sees /games.
//
// ONE SLOT, ONE SCRIPT. KoLmafia has a single chatbotScript preference, so a
// host who already runs a chatbot cannot also run this one. They do not need
// to: the body is one line, and that line can be added to the chatbot they
// already have. See docs/chatbot.md.
//
// The body is one line on purpose. Everything this decides lives in
// relay/nwi_bot.ash, which is importable from the console and the gCLI as
// well, so there is one answer to "what does a message mean" rather than one
// per caller.

import <nwi_bot.ash>

void main(string sender, string message, string channel) {
	nwiChat(sender, message, channel);
}
