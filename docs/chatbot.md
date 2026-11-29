# Running this alongside a chatbot you already have

KoLmafia has **one** chatbot slot. `chatbotScript` is a single preference, and
`ChatManager.invokeChatScript()` calls whatever it names and nothing else — so
`set chatbotScript = nwi_chatbot.ash` replaces your chatbot rather than joining
it.

You do not need to choose. `scripts/nwi_chatbot.ash` is one line of work:

```ash
import <nwi_bot.ash>

void main(string sender, string message, string channel) {
	nwiChat(sender, message, channel);
}
```

So leave `chatbotScript` pointing at your own script and add those two pieces
to it: the import at the top, and the call inside the `main` it already has.

```ash
import <nwi_bot.ash>        // add this with your other imports

void main(string sender, string message, string channel) {
	nwiChat(sender, message, channel);   // add this line

	// ... whatever your chatbot already does
}
```

## What that call costs when no game is running

Nothing worth measuring, which is why it is safe to leave in permanently.
`nwiChat` reads one preference and returns:

```ash
string stage = nwiPhase();
if (stage == "idle" || stage == "done") return;
```

A game is `idle` or `done` almost all the time, so the common case is a single
preference read per chat line.

## Where to put the call

**Before your own handling, not after.** If your chatbot replies to anything it
does not recognise — a help message, a catch-all — put `nwiChat` first, or a
player's signup private message gets your catch-all reply instead of being
entered into the game.

If your chatbot returns early for messages it does not care about, make sure
`nwiChat` runs before those returns.

## The three parameters

Stock KoLmafia hands a chatbot script `sender`, `message` and `channel`, and
`channel` is the thing worth knowing about:

| channel | what it is |
|---|---|
| `""` | a private message — this is how players join and pick |
| `"/clan"`, `"/talkie"` | a channel the bot is listening to |

A chatbot script never sees `/games`, whatever is said there.

If your own script takes different parameters, it will not compile as a
chatbot script — KoLmafia requires these three.

## Checking it worked

With a game open, send the host account a private message from another
account, and the roster on **Scripts → Nobody Wants It** should gain a row. If
it does not, check the preference is still pointing where you think:

```
get chatbotScript
```

On stock KoLmafia the chatbot is only fed while KoLmafia's own chat is
running, so open the chat window (or a chat tab in the relay browser) and
leave it open. Without it nothing reaches any chatbot script, this one
included.
