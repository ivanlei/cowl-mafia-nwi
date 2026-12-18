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

## If you rotate your name proclamation, the call goes above your own-name test

Most chatbots start by throwing away anything you said yourself, which is
right for everything a chatbot does *except* this one — rotating your
proclamation is the one handler that wants your own lines and nothing else.
See `relay/nwi_proclaim.ash`.

```ash
void main(string sender, string message, string channel) {
	// Your proclamation moves on when YOU speak, so this goes above the test
	// below rather than under it.
	nwiProclaimTurn(sender);

	if (sender.to_lower_case() == my_name().to_lower_case()) return;

	nwiChat(sender, message, channel);
	// ... whatever your chatbot already does
}
```

`nwiChat()` calls `nwiProclaimTurn()` itself, so a chatbot that does **not**
filter you out needs neither change — `scripts/nwi_chatbot.ash` is already
right. The separate call is only for one that returns early on your own name,
which is where the rotation would otherwise never fire.

It costs one preference read when the rotation is off, which is its default.

### KoLmafia does hand a chatbot what you say

Worth stating, because it is easy to assume otherwise and the assumption is
load-bearing here. `ChatPoller.parseNewChat()` drops one of your own public
messages only when it is a duplicate of one already shown locally —

```java
if (pub && mine && ChatPoller.messageAlreadySeen(recipient, content, localLastSeen)) {
	continue;
}
```

— and that is de-duplication, not a filter. `ChatManager.processMessage()` has
no own-name test for a public channel at all, so what survives is handed to the
chatbot script like anybody else's line.

Confirmed on a real install on 2026-12-18, in two ways: a chatbot's own log of
what it was handed contains plenty of the host's own public lines, and a line
said with one proclamation active came out decorated while the next, said
after a switch, came out plain.
