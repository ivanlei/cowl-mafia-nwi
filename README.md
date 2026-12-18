# nwi

Hosting **Nobody Wants It** in the Kingdom of Loathing, from KoLmafia.

[NWI](https://wiki.kingdomofloathing.com/Games_Rules#Nobody_Wants_It_(NWI)) is a
game you host. You put a shelf of prizes in your Display Case, open signups in
chat, and everyone who joins PMs you the name of one item from the shelf.
**Anything exactly one person asked for, that person gets. Anything two or more
asked for, nobody gets.** Then you tell everyone what happened, usually as a
story, and send the prizes.

The story is the reason people turn up, and nothing here writes it. What this
does is the bookkeeping either side of it: announcing, taking the signups,
reading the picks, working out who won what, and sending it.

## What it does

**Announces**, on your ladder. `Signups for Nobody Wants It are now OPEN. PM to
join.` in `/talkie`, and a signpost pointing at it in `/games` and `/clan`, then
the same again at 25, 20, 15, 10 and 5 minutes and a final warning. Every line
is a setting, so they are your words and not this script's.

**Takes the signups.** Any PM while signups are open is somebody joining —
there is no keyword to get wrong — and each one gets a `Confirmed, <their
name>` back, by the nickname where they have one.

**Shows you what everybody wrote,** beside their name, with a tick that takes
them off. That is the other half of having no keyword: a PM about a mall price
enters somebody too, and you are the one who can tell. Taking somebody off says
nothing to them and sticks — nothing they send afterwards puts them back, only
you can. There is an **Add player** box under the roster for the other
direction, for somebody who asked in the channel rather than by PM; it checks
with KoL that the name is real, because a misspelt one is a nudge sent to
nobody and a prize that cannot be mailed, found at the end of the evening.

**Reads the picks**, against your Display Case shelf and nothing else, and says
each one back as it understood it. It copes with how people actually type:
`earthenwaer muffin tin`, `hodgmans blanket`, `apriling band helmet`,
`fudge sporks`. When it cannot tell, it says so and names the nearest one or two
rather than guessing — a guess between two prizes costs somebody theirs. What
it could not read is kept and shown to you in their own words, because you read
them better than it does.

**Works out the game.** Who won what, and — the half you need for the story —
who collided with whom on which item.

**Lets a prize be something other than what it looks like.** Once the shelf is
read, every prize on it has a three-way beside it — **Normal**, **Mystery**,
**Bonus** — and the last two open a box where you name items out of your
inventory, with a `+` for another:

- a **mystery** sends those items *instead of* the prize. The white elephant,
  the plain box, the thing on the shelf that is a stand-in: it stays in your
  Display Case, and nothing said in any channel ever names what was really in
  it. `!shelf` marks it `MyStErY GiFt` and the winner finds out when the kmail
  arrives.
- a **bonus** sends those items *as well as* the prize — the other nine pieces
  of the outfit behind the hat. This one is meant to be picked for, so `!shelf`
  marks it `BoNuS PrIzE` and names what comes with it, and both winner
  announcements say it out loud.

When the picks open, the channel is told what is on the shelf — one line for
all the mysteries, then one for each bonus, straight after the `!shelf` offer:

```
Tonight we have 2 MyStErY PrIzEs! white elephant & plain brown wrapper are
mystery prizes. If you win you'll be sent a surprise!
hell's bells hat is a BoNuS PrIzE. If you win you'll also receive: hell's
bells pants, hell's bells shoes
```

Either can be set from the shelf stage until the game ends, and either goes
back to an ordinary prize by picking **Normal**. **Losers are told nothing**:
a prize nobody won stays a mystery for good.

Two things the box will not let you save, because the record should never hold
either: a mystery or a bonus with nothing named in it, and an item KoL will not
attach to a kmail — which is also why the suggestions leave those out rather
than offering one that can only fail.

**Sends the prizes.** Reading the winners out sends every prize with it, so the
announcement and the handing-out are one press — the list it sends to is the
tally it just read aloud. It takes each item out of the Display Case first, and
falls back to a gift box when the winner is in Hardcore or Ronin, which is most
of them. A winner it could not send to keeps a button of their own, and pressing
the announcement again picks up whatever is left: nothing is ever sent twice.
A prize with a mystery or a bonus on it goes in **one kmail** with everything
else it owes — except that KoL takes eleven attachments at a time, so a
ten-piece outfit bonus arrives as two messages. Nothing is wrong when that
happens, and it is better heard here than from a winner who thinks half of it
went missing.

**And a send that fails says why, on the row.** Every refusal is written into
the winner's own record, so the reason is still there after the next repaint,
after the next move, and after the console has been closed and reopened —
which is the difference between a prize that will not send and a prize nobody
has got round to. The row keeps its Send button either way.

Two of those reasons are worth knowing before they happen:

- **a prize newer than your KoLmafia.** Item data ships with the build, so a
  brand-new item is one KoLmafia has never heard of. It will still appear on
  the shelf and still be picked — KoLmafia learns an item it meets on a page —
  but it cannot be mailed by id, and the row says so by number: *this KoLmafia
  does not know item 12404*. Update KoLmafia, or hand that one over yourself.
- **a prize KoLmafia cannot see in your Display Case.** It looks in the case
  once a session and nothing in a script can make it look again, so a prize
  put out after that first look reads as absent all evening. The send asks KoL
  for the item anyway rather than believing the stale answer, and reading the
  shelf now counts how many are in that state and tells you while you are
  still standing at the case.

**And finishes the game.** Reading the winners out is the end of the evening:
once every prize that can go out has gone out, it says the thank-you and closes
the game. There is nothing left to press afterwards and nothing is lost by it —
a winner it could not send to keeps the game open, with their row and their
button, so the one case where you still have work to do is the one case where it
does not close.

That is true of **both** winner buttons, which is worth knowing if your habit is
to read the winners out first and tell the story afterwards: read the losers
first. See [Letting it finish](#letting-it-finish) below.

## What it does not do

It does not write the reveal. **Every step from one stage to the next is
yours**, because you are the one who knows whether the shelf is stocked,
whether the stragglers have had long enough, and whether the story is ready.

Two things are not, and both are things you press. The warning ladder runs on a
clock inside signups, and closes them when their time is up unless `nwiAutoClose`
is off. And the end of a game is a sequence rather than a decision, so the three
reading buttons will read it out for you — once you have pressed one, and each
says in its label exactly what it is about to say to the room.

## The other game: Everybody Wins It

Same evening, same machinery, opposite rule. In **Nobody Wants It** about seven
players in ten go home with nothing, which is the joke and the reason for the
story. **Everybody Wins It** is the other way round: players send a
**ranked list** of the prizes they want, and the game is resolved round by
round until everybody has one.

```
set nwiMode = ewi
```

One setting, and it is read **once, when signups open** — a game is the game it
opened as, so switching this mid-game changes nothing and the console says so
with the radio greyed out. Everything up to the picks is the game you already
know: the same signups with no keyword, the same warning ladder, the same
Display Case shelf, the same nicknames, `!nick` and `!shelf`.

What changes is the picks and the reveal.

**A list instead of a name.** `spice melange, pottery hat, foul line` in one
PM, best first, commas between. You are told what it made of them, in order.
A name twice is dropped without comment — a rank that cannot be reached is
nothing to decide — and **one entry it cannot read refuses the whole list**,
naming the words that failed, because a list where four of five were taken is
not the ranking anybody sent. A refusal never costs them a list that already
read: they are told which words failed *and* what is still standing, since the
dangerous version of this is a player who thinks they have replaced a ranking
and has not.

**Somebody who never sends a readable list sits the game out.** The rounds run
without them, they are in nobody's roll, and they are not counted against the
shelf — so a room of fifty with three people who never answered still plays.
The host is told their names every time a round opens, which is as loud as
this gets: the alternative was refusing to start a round while anybody was
missing, and in the stage where the rounds run there is no way to empty that
list — the player cannot send one, cannot be removed, cannot be kicked — so
one quiet player ended the game with a full Display Case.

**A round at a time, and you drive it.** In round one, every prize that is
somebody's first choice is given out. One name on a prize and it is theirs:
*We have a winner! Spile wins the pottery hat!* Several names and it is a die
roll, read out as

```
Spile (1), Tenon (2) & Dowel (3) all want the pottery hat.
    [a minute later]
Rolling 1d3 gives 2. Tenon wins the pottery hat.
```

A winner leaves the game. The losers of a roll stay in, and their second
choice is considered in round two along with everybody else's. A choice that
was already given out in an earlier round simply isn't in play, so that player
sits the round out and their next choice comes up next round.

Every step is a button — one to open a round, one for each prize in it — so
there is room for as much banter between reveals as you like. The one thing on
a clock is the minute between a roll being called and the die landing, which
is there for the anticipation and is `nwiRollPauseSeconds` if a minute is not
your pace.

**A win can be taken back** while the prize has not gone out — the Undo on the
winner's row, or `nwi unwin <item id>`. It puts the player back in the game and
the prize back on the shelf, and says nothing in the channel: the room heard a
name, and what to tell them is yours to put. Once the kmail has gone it is
refused, because a kmail cannot be unsent and the alternative is offering the
same prize to somebody else.

**Then the final round.** Once every list is used up, whatever is left on the
shelf is rolled for among whoever is still empty-handed — which is also where
a prize nobody ranked at all ends up. **With at least as many prizes as
players, everybody wins something**, and the console says so while you are
still stocking the case if that is not true yet.

Nothing is pressed for you and nothing is announced that you did not press, as
in the other game. **The three reading buttons are the one thing missing**: all
of them read a Nobody Wants It tally out, and this game has no such moment — its
reveal *is* the giving out, a press at a time. **Finish the game** closes it as
usual, and **Abort Game** drops it.

A whole game of it, played against itself with five players and five prizes,
is `tests/nwi_ewigame.test.ash` — worth running after any change to the rounds,
and worth reading as the shortest description of what the host actually does.

## Installing

In KoLmafia's gCLI:

```
git checkout https://github.com/ivanlei/cowl-mafia-nwi
set chatbotScript = nwi_chatbot.ash
```

That is all it needs: no other script, no library, no build step. KoLmafia has
exactly one chatbot slot, so if you already run a chatbot script, add one line
to that one instead — see `docs/chatbot.md`.

Then **Scripts → Nobody Wants It** in the relay browser, or `nwi` in the gCLI.

## Before your first game

It starts in **dry run**: every line it would say is printed instead of sent.
Play a game through against yourself that way and read what comes out. When you
are happy:

```
set nwiDryRun = false
```

## Settings

All of them are KoLmafia preferences, all prefixed `nwi`, so `get nwi` in the
gCLI lists them and the console page edits the ones you change often.

| | |
|---|---|
| `nwiMode` | which game: `nwi` (default) or `ewi` for [Everybody Wins It](#the-other-game-everybody-wins-it). Read once, when signups open, and written into that game's record — so a game is the game it opened as and changing this mid-game is the next game's setting. |
| `nwiRollPauseSeconds` | Everybody Wins It: how long between a roll being called and the die landing (default `60`, least `1` — `0` is not "no pause"). The pause is for the anticipation, so it is the one thing here on a clock. A roll is due a pause after the moment its tie was announced, so **changing this while a roll is waiting moves that roll** — set it shorter and the die may land on the console's next poll. |
| `nwiShelfName` | the Display Case shelf the prizes are on (default `NWI`) |
| `nwiPlayerCap` | `0` for unlimited, or a fixed number |
| `nwiNicknames` | what the host calls people, `name=nick` separated by `\|`, set from the box beside each name on the roster **or by the player with `!nick`**. The last one written wins and neither outranks the other: a host types over a nickname they do not like, and a player types over one the host gave them. At most 20 characters. Every line the script says uses the nickname; it still PMs the real name. They outlive the game. |
| `nwiPlayIn` | where the game is played: `talkie`, `clan` or `games` (default `talkie`). That channel hears everything — the roster, the pick instruction, nudges, kicks and the winners — and it is announced to whether or not its own tick is on. |
| `nwiSayInTalkie`, `nwiSayInClan`, `nwiSayInGames` | whether each of the others hears the game **open, warn and close**, all on by default. They never hear the rest, which is no use to somebody reading a signpost. To run a game saying nothing in public, use `nwiDryRun` — there is always a channel the game is in. |
| `nwiTalkieFrequency` | the number the other channels point people at when the game is in /talkie (default `42`) |
| `nwiSayOpenElsewhere`, `nwiSayWarningElsewhere` | the signpost the other channels get. `<channel>` is **where the game is played** — `/games`, or `/talkie 42` with its frequency. These used to write `/talkie <freq>` out by hand, which named the wrong room for any host playing somewhere else: a game in /games was announced in /talkie as being in /talkie. `<freq>` is still filled, so a host who has already reworded them keeps what they wrote. |
| `nwiAnnounceEvery` | how often to say it again while signups run, in minutes (default `5`). The rungs are worked out from the signup window: 30 and 5 gives 25, 20, 15, 10, 5, and 3 and 1 gives 2, 1. `0` leaves only the final warning. |
| `nwiAutoClose` | whether the page closes signups itself when the time is up (default on). The warnings are not optional and always go. |
| `nwiDryRun` | print instead of sending |
| `nwiSendGapSeconds` | how far apart anything it says goes out |
| `nwiDailySendCap` | a ceiling on how much it may say in a KoL day. **`0`, no ceiling**, which is the default: reaching one mid-game means a nudge that says nothing or a roster that stops half way. The pacing below is the guard that does the real work. |
| `nwiShelfCommand` | what a player types to be sent the prize list (default `!shelf`) |
| `nwiShelfCommandOn` | whether that command is a command at all (default on, with a tick on the console). Off, the message falls through and is read as a signup or a pick like any other — and the picks announcement stops offering it, since telling a room to send something nothing answers is worse than saying nothing. |
| `nwiNickCommand` | what a player types to name themselves (default `!nick`) |
| `nwiNickCommandOn` | whether that command is a command at all (default on, with a tick on the console). Off, the message falls through and is read as a signup or a pick like any other. |
| `nwiSayNickSet` | the answer to `!nick <name>`. `<nickname>` is what was **stored**, not what was typed, so somebody who asked for something too long reads back what they actually got. |
| `nwiSayNickCleared` | the answer to a bare `!nick`, which forgets the nickname — the same thing an empty box on the console does. |
| `nwiSayNickTaken` | the answer to a nickname that is somebody's real name. A player may not take another player's KoL name or yours — a nickname is what you say out loud all evening, and one player answering to another's name is a prize read out to the wrong person. Their own name is theirs, and your own box on the console is not checked: you are the one reading the names out. |
| `nwiSayConfirmed` | the answer to a signup from somebody the script already knows what to call: `Confirmed, <shown>`. `<shown>` is the nickname where they have one and their KoL name where they do not. |
| `nwiSayConfirmedNick` | the answer to a signup from somebody who has no nickname yet, while `!nick` is on: `Confirmed, <name>. If you'd like me to call you by a nickname reply !nick YourNickName`. Somebody who already has one gets `nwiSayConfirmed` — there is nothing in it for them to decide. |
| `nwiSayAdded`, `nwiSayAddedNick` | what a player you typed in is told before the picks open, with and without the nickname offer. `<channel>` is where the game is played, and its frequency when that is /talkie. |
| `nwiSayAddedLate` | and what they are told once the picks are open, which is the shelf and a pick rather than where to listen. |
| `nwiSayShelfOffer` | said straight after the pick instruction, when `!shelf` is on: `PM me !shelf for a kmail with the prize shelf contents.` |
| `nwiCompleteGapSeconds` | how far apart the scripted finish says its lines (default `30`). Its own number rather than `nwiSendGapSeconds`, which is the floor under everything: the reason to pace the finish is that a room is reading it. |
| `nwiSayLoser`, `nwiSayWinner`, `nwiSayThanks` | the three lines that finish says — `<item>: <names>` for a prize nobody got, `<item> <name>` for a winner, and the thank-you. |
| `nwiSayWinnerBonus` | the same per-winner line for a prize with a bonus on it, with `<bonus>` for what comes with it. A mystery uses `nwiSayWinner` like any other prize — that is the point of it. |
| `nwiSayWinnersEach`, `nwiSayWinnersEachBonus` | one winner's piece of the bulk **Announce winners** line, without and with a bonus. `<shown>` is the nickname, `<item>` the prize, `<bonus>` what comes with it. |
| `nwiSayShelfMystery`, `nwiSayShelfBonus` | how `!shelf` marks the two kinds — `MyStErY GiFt` and `BoNuS PrIzE: <bonus>` — in your words and your capitals. |
| `nwiSayMysteries`, `nwiSayMysteryOne` | the line that tells the channel how many mysteries are on the shelf, for several and for one. Two settings rather than a `<count>` you have to get the grammar of: `1 MyStErY PrIzEs` is the sort of thing nobody notices until it is in a channel. `<items>` is their names, joined `A`, `A & B`, `A, B, & C`. |
| `nwiSayBonusPrize` | the line that tells the channel about one bonus prize, said once for each. `<item>` is the prize, `<bonus>` what comes with it. |
| `nwiPrizeNoteMystery` | the note in a mystery winner's kmail, which is where the reveal lives: `Surprise! There was <items> inside your <prize>.` A bonus keeps `nwiPrizeNote`, since the announcement already said what was coming. |
| `nwiSayPickSeveral`, `nwiSayPickNear`, `nwiSayPickNearOne`, `nwiSayPickNoneClose` | the three ways a pick is refused: several prizes matched, nothing matched but something is close (one, or more than one), nothing close at all. **None of them asks a question.** The near lines used to read `Did you mean X or Y?`, and players answered `Yes` — which a matcher that reads item names can only refuse. Each one names what it found and says what to send. |
| `nwiSayEwiOpen`, `nwiSayEwiOpenElsewhere`, `nwiSayEwiWarning`, `nwiSayEwiWarningElsewhere`, `nwiSayEwiFinalWarning`, `nwiSayEwiClosedElsewhere`, `nwiSayEwiPicks` | Everybody Wins It's twins of the lines that name the game or ask for a pick. Separate settings rather than a `<game>` token in the originals, for the reason the near lines above are separate: the defaults name Nobody Wants It or ask for one item, and a host who has reworded theirs keeps what they wrote. Everything else it says — the confirmations, the nudges, the shelf offer, the nickname answers, `Signups are now CLOSED` — names neither game and is shared. |
| `nwiSayEwiTakenList` | what a player is told their list reads as: `Got it, in this order: <items>`. **In order**, because a fuzzy matcher is only safe if they can see what it made of them, and here the ranking is theirs too. |
| `nwiSayEwiListSeveral`, `nwiSayEwiListRefused`, `nwiSayEwiListRefusedOne`, `nwiSayEwiListRefusedNone` | the four ways a list is refused, the same split as the pick refusals above: several prizes matched exactly, nothing matched but something is close (more than one, or one), nothing close at all. All four **name the words that failed** and say that nothing was taken — `I couldn't find that on the shelf` is answerable when one name was sent and unanswerable when five were. Several exact hits get their own sentence, for the pick path's reason: three burritos are not *near* "burrito", they all contain it, and the remedy is a longer name rather than a better guess. |
| `nwiSayEwiListStands` | said after a refusal **to somebody who already had a list**: `Your list is still the one you sent before: <items>.` Every refusal above opens "so I haven't taken any of it", which is true of the list just refused and read as true of the one they sent an hour ago. The shape that matters is a player changing their mind, having one entry refused, and the rounds then resolving against a ranking they believe they replaced. |
| `nwiSayEwiConfirmedLate`, `nwiSayEwiAddedLate` | the two lines a player gets when they fill a kicked player's spot or the host types them in. They exist because the other game's versions ask for **the name of an item** — which this game reads as a perfectly good ranked list of one, so nothing refuses it and nothing warns the host, and that player sits out every round after their one choice is gone. |
| `nwiSayPickNoneCloseOff`, `nwiSayEwiListRefusedNoneOff` | the same two "nothing close at all" lines, for a host who has cleared `nwiShelfCommandOn`. With the tick clear, `!shelf` is not a command — the message falls through and is read as a pick or a list entry — so the usual lines sent a player to send `!shelf`, had that refused as an item name, and told them to send `!shelf` again. |
| `nwiSayEwiRound` | `Beginning winners for round <round>` — said only when the round has somebody winning outright in it. A round that opens straight onto a roll has no winners to put it in front of. |
| `nwiSayEwiWinner`, `nwiSayEwiWinnerBonus` | `We have a winner! <name> wins <item>!`, and the same with `<bonus>` for a prize with something attached. A mystery uses the plain line, which is the point of a mystery. |
| `nwiSayEwiTie` | `<names> all want <item>.` — `<names>` numbered, `A (1), B (2) & C (3)`, because the next sentence out is a number. `<n>` is how many. |
| `nwiSayEwiRoll`, `nwiSayEwiRollBonus` | `Rolling 1d<n> gives <roll>. <name> wins <item>.` |
| `nwiSayEwiFinalRound` | the line that opens the final round, where what is left is rolled for among whoever is left. |
| `nwiSay…` | every line it says, in your words |

## Letting it finish

By the time the picks are closed you have a tally in front of you: the prizes
nobody got, and the winners. Telling that story is yours and always will be —
but once it is told, what is left is a sequence. Every collision read out,
every winner read out, a prize sent behind each of them, a thank-you, and the
game closed.

**The tick marked "announced"** is on every row of both boxes from the tally
onwards. It means *I have already said this one myself* — the story names
people as it goes, and by the time the winners are read out some of them have
been named twice. A ticked row is struck through and never announced again,
by the winners button or by the finish, and **the prize still goes out**:
being announced is a fact about the announcement, not about what anybody is
owed.

**Three buttons read it out**, in the tally and in sending prizes, and each one
says in its own label what it will say to the room and how many lines of it are
left:

- **Read Losers (N)** — every prize nobody got that you have not ticked,
  `<item>: <names>`, one line every `nwiCompleteGapSeconds` (default thirty).
  It says no thank-you and **does not close the game**: the winners are still
  yours to read out, by hand or by one of the next two.
- **Winners & Send (SLOW) (N)** — every winner you have not ticked,
  `<item> <name>`, at the same pace, each player's prize sent once their line
  has gone out. Then `Thank you all for playing!`, and the game closes.
- **Winners & Send (FAST)** — the same winners as one or two bulk lines instead
  of one line each, sent as fast as chat allows (`nwiSendGapSeconds`, default
  two). Every prize goes out with it. Then the thank-you, and the game closes.

**The two that say Send are the two that hand the prizes over.** Read Losers
sends nothing, because a prize nobody won has nobody to send it to.

**Both winner buttons end the game**, so if you want the collisions read out,
press Read Losers first. The two together are the whole evening in two presses:
the story, then the winners. There is nothing to press afterwards — and nothing
else to press instead, since those two are the only way a game closes.

The one thing that keeps a finished game open is **a prize that would not
send**. Then the game stays in sending prizes with the failed rows and their own
Send buttons, because that is the only stage those buttons are drawn in, and
closing would thank the room and take the one way of paying the stragglers with
it. Press the same button again, or the row's own, and the close comes with the
press that settles it.

**And if nobody won anything at all** — every prize contested, which the game's
own premise makes ordinary — then there are no winners to read out, no winners
button is drawn, and **Read Losers ends the evening itself**: the collisions
were the whole result, so it says the thank-you and closes when it runs out.

A button with nothing left to say is not drawn, so what is in front of you is
what there is still to do. **Winners & Send (FAST)** is the exception and stays
whatever the counts say, because it is also how a prize that failed to send gets
another go.

**A host who told the whole story themselves** has nothing extra to press
either: tick every winner, then press one of the two. It announces nobody,
sends anything still unsent, thanks the room and closes.

While a read is running the host's buttons for that stage are not drawn — you
handed it over — and in their place is which read it is, how many lines are left,
and **Stop**, which leaves everything where it is: announced stays announced,
sent stays sent, and you carry on by hand or press the same button again.

It stops itself if a line cannot be said — the daily cap — rather than marking
a row as announced that nobody heard.

**It needs the console open**, for the reason everything else said in a channel
does: a script cannot post in one at all, so the page is what says these lines
and the page is what holds the clock (see
[A note on what it does to chat](#a-note-on-what-it-does-to-chat)). Close the
console mid-finish and the run pauses; open it again and it picks up where it
was. Two consoles open at once is safe — a step is refused unless it really is
due, and both are reading the same timestamp.

**Try it in a dry run first.** `nwiDryRun` prints every line instead of saying
it, and the prizes go the same way, so a whole finish can be watched end to end
without a word in public.

## Checking without a game

Two commands read the Display Case as it is right now, record nothing, and need
no game open — so they can be used the hour before one, or in the middle of one
without touching it.

```
nwi shelfmail nwiPlayerTrowel  kmail that player the prize list
nwi testpick turtle pheromone  what a player typing that would be told
```

`shelfmail` sends exactly what `!shelf` sends during a game: the same sentence,
the same splitting across kmails if the list is long. `testpick` is the pick
path with the writing taken out — it runs the real matcher against the real
shelf and prints the reply, including which way it matched (exact, alias,
substring or typo) and, when it refuses, the list of the closest prizes the
player would get. That is the cheap way to find out that two prizes on the shelf are
indistinguishable before forty people are typing.

## Looking back

```
nwi results                 the last ten games, newest first
nwi results spile           only games that match
nwi results all spile       every one of them
```

The filter is one box over four things — the date, a player's KoL name, what
you call them now, and any item anybody picked — so you can type whichever of
those you happen to remember. Both spellings of a date work, `20261128` and
`2026-11-28`.

```
2026-11-28 09:43  --  6 players, 3 won, 1 contested, 2 unwanted
    won      Spile           Hodgman's imaginary hamster
    won      Tenon           peace turkey outline
    nobody   Dowel, Gudgeon  plover's egg
    unwanted                 earthenware muffin tin
    unwanted                 Tales from the Fireside
    no pick  Coping
```

`nobody` and `unwanted` are different things, and in a game called Nobody
Wants It both are worth keeping: `nobody` is a prize two people asked for, so
neither gets it, and `unwanted` is one nobody asked for at all. Searching by
item finds either — especially the second, which is the one that sat there all
evening.

Nothing new is recorded to make this work: a game has always been one
append-only file holding every pick, and nothing deletes it. What was missing
was a way to find them, because **ASH cannot list a directory** — so
`data/nwi_games.txt` is an index of ids, appended as each game opens, and a
game is read back by folding its own record with the same functions the live
game uses. The winners are `nwiTally()`'s, not a second opinion.

Nicknames are read as they are *now*, so renaming somebody finds their old
games under the new name.

An **Everybody Wins It** game says so on its first line and lists its winners
the same way, with `a roll` instead of `won` where a die decided it and
`nothing` for anybody the game left empty-handed — which in a game named for
everybody winning is the line worth being able to find again.

```
2026-12-13 21:10  --  Everybody Wins It, 4 players, 4 won, 1 not given out
    won      Spile           Hodgman's imaginary hamster
    a roll   Tenon           peace turkey outline
    a roll   Dowel           plover's egg
    won      Gudgeon         earthenware muffin tin
```

Games before 2026-12-13 have no mode recorded and are all Nobody Wants It
games, which is what a missing mode means.

### The same thing as a page

**Nobody Wants It History**, in the relay browser's Scripts menu beside the
console, is the above with the searching done for you. Three views over the
same records:

| | |
| --- | --- |
| **Games** | every game, newest first; opening one shows its shelf, who picked each prize, and how many of it went. A won row is faintly green, a contested one faintly red, and one nobody wanted is grey — the commonest of the three, which is why it is not red. |
| **By Item** | an item that has ever been on a shelf: how often it appeared, how often it was won, and a histogram of how many people wanted it each time. |
| **By Player** | by KoL name or by what you call them now, either box completing the other: every prize they ever picked, and whether they got it. |

**Games** marks an Everybody Wins It game on its row — without it a night of
one reads as a freakishly good night of the other, forty won and nothing
contested — and drops the `nobody` tag, which is the thing that game cannot
have. **By Item** and **By Player** leave those games out and say how many they
left out. The reason is the "who wanted it" column: in Nobody Wants It it is
everybody who asked, and in Everybody Wins It a roll's losers are not in the
record once the die has landed, so folding the two together would give both
views a column that quietly means one thing on some rows and another on
others.

The losers of a contested prize are a button: pressing it copies the names
ready to drop into a sentence — `Al & Dove`, or `Al, Dove & Skent` — which is
what you want when you are about to say something about them in chat. The same
button is in the console's own "Nobody Gets These" box, and copies the same
way.

**It is a page and not a section of the console**, which it was at first. The
console asks the endpoint for the whole game every three seconds, and reading
the history means opening every game's file on the server — so on the console
it had to be folded shut, asked for once, and kept out of the repaint by a
flag. On its own page none of that is true: it loads when you open it and sits
still until you press *Read them again*. The console is 17 KB lighter for it.

## A note on what it does to chat

**A script cannot talk in a channel at all, and this one does not try.**
KoLmafia refuses the URL outright: `RuntimeLibrary.visit_url()` asks
`GenericRequest.shouldIgnore()` first, and that ends

```java
// Disallow anything to do with chat
|| request.isChatRequest;
```

which is true for `submitnewchat.php`. The call returns an empty buffer and
never reaches KoL — measured on a vanilla r29485 install, where five
announcements were counted as sent, came back length 0 every time, and nothing
appeared in the channel. There is no flag to turn that off. (`chat_clan()` and
`chat_macro()` do reach KoL, but a channel message through them trips
`ChatSender`'s one-way latch and silences the script for the rest of the
session after a single line.)

**So the page says them, not the script.** The NWI page runs in the relay
browser, and mafia sees a request from there as a request from a browser rather
than from a script — the same path the chat window itself uses. `nwi_chat.ash`
builds the lines, hands them over in the move's `say` list, and
`nwi_relay.js` posts them one at a time with your gap between them, then
reports back how many actually went out so the day's tally counts what
happened rather than what was attempted.

Two consequences worth knowing:

- **A game is run from the page.** `nwi` in the gCLI can still move a game
  along, but nothing it does will be said in a channel, because there is no
  browser in a gCLI command. It prints those lines instead so you can see what
  went unsaid.
- **Private messages are unaffected.** `chat_private()` was never restricted,
  so signups, confirmations, nudges and rejections are all sent by the script
  itself, including from the chatbot handler where no page is involved.

The guard the latch provided is still this script's job, and it is **the
minimum gap between lines** -- a runaway is a burst, and two seconds a line is
not a burst whatever the total -- together with a dry-run mode that is on until
you turn it off. There is a daily ceiling available too, `nwiDailySendCap`, but
it is off by default: one that fires mid-game stops a nudge or cuts a roster in
half, which is worse than what it prevents.

## Rotating your name proclamation

A **proclamation** is an item that decorates your name in chat and on your
character sheet. You can own several and switch between them from the cog
beside your name on your character sheet. This will do the switching for you,
so an evening of hosting is not spent wearing the same one.

Turn it on in **Settings** on the console — *"Move my name proclamation on each
time I say anything"* — or with `nwi proclaim on` in the gCLI. It is off until
you do.

**It covers everything you say**, not just this script's announcements. The
chat you type in the relay browser, mafia's own chat window, the gCLI and the
game's own channel lines all end up in the same place inside KoLmafia, so the
one hook catches the lot. You do not have to be running a game.

**`nwi proclaim`** lists what you own, which one is active, and how many turns
the cycle has:

```
  0  (the plain name)
  1  Fiery -- This name is on fire.   <-- active
nwi: rotation is ON, the plain name is in the cycle, so there are 2 turns in it
```

It reads your character sheet fresh each time, so a proclamation you have just
bought shows up without anything else being done. `nwi proclaim next` moves it
on once by hand.

### Two things to know

**The switch happens after a line, not before it.** There is no hook on a chat
send — KoLmafia answers a chat request and returns before anything could get in
front of it — so what this does is move the setting on *once a line has gone*,
leaving the next one different. In a room that looks like what you asked for:
no two consecutive lines alike. But the first line after you turn it on wears
whatever was already set, and if you want a particular one for a particular
line, set it yourself and leave this off.

**With one proclamation, the cycle is that one and the plain name.** Which is
why *"...and let the plain name be one of the turns"* starts ticked: with it
off and only one owned there is nothing to rotate between, and the console says
so under the ticks rather than leaving you to wonder. Once you own two, turning
it off is what stops your name going plain every other line.

Nothing here is said in chat and nothing here sends anything. Switching a
proclamation is one request to your own character sheet, and every line this
script says is already paced — two seconds apart for a private message, thirty
for a slow read — so the rotation goes at whatever rate you were already
talking.

## Development

```
tools/dev-install.sh [<root>]   # copy this repo into a KoLmafia install
python3 .github/check.py        # before every commit
call tests/<name>.test.ash      # inside KoLmafia
node tests/<name>.test.js
```

`tools/dev-install.sh` is for the machine this is written on, where there is no
`git checkout` to update. It **copies**, and the reason is worth knowing before
reaching for a symlink: `RelayRequest.sendLocalFile()` canonicalises the file
and the relay directory and 404s anything whose real path falls outside, which
a symlink always does. That hits `.css` and `.js`, which are fetched over HTTP,
and spares `.ash`, which the script runner loads another way — so the console
comes up unstyled with a dead panel and nothing in any log saying why. Copies
go stale instead, which is why the script is one command: run it after every
edit, before testing.

Two pages and three scripts: `relay_Nobody_Wants_It.ash` with `nwi_relay.js`,
`relay_Nobody_Wants_It_History.ash` with `nwi_history.js`, and `nwi_common.js`
under both. Each page script is an IIFE, so neither can see the other's
helpers — which is why the shared ones are a third file rather than left in
whichever page happened to have them first, and why **a page must load
`nwi_common.js` before its own script** or it throws at load.

`.github/check.py` is the gate. The failure it exists for is that **a relay
script which will not compile is served as a one-byte 404** — no error, no
stack trace, just a page that stopped — so it resolves every function call in
every ASH file against that file's imports, as well as parsing the JavaScript
and running the node tests.

It is not the whole of that check, and the gap is worth knowing: it asks
whether a name exists *somewhere* in the file's imports, and **ASH resolves a
call against what it has already read**. A helper defined below its own caller
passes the gate and breaks the build — which happened on 2026-12-13, to a key
builder written at the bottom of the file and called four hundred lines above
it. The thing that catches it is running the tests, which compiles everything:

```
printf '\n\n%s\nexit\n' 'call tests/nwi_ewi.test.ash' | ./nwi-mafia.sh --CLI
```

The two blank lines are the login prompt. A run like that is **logged out**, so
`set_property` is a no-op and `get_property` answers `""` — which is why
`tests/nwi_ewi.test.ash` and `tests/nwi_ewilist.test.ash` hand hand-built rows
and a hand-built shelf straight to the resolver and the matcher and touch no
preference at all, and why `relay/nwi_ewi.ash` reads rows and only rows. The
suites that do set a preference (`nwi_chat`, `nwi_match`, parts of `nwi_game`)
report their settings checks as failures there and have to be run from a
logged-in gCLI.

Two rules for a test that must be run that way, both of them written after
being broken on 2026-12-13, against a real install mid-session:

- **Pin every setting it reads, `nwiMode` included.** `tests/nwi_game.test.ash`
  already pinned the player cap, the channel ticks and the rest; the mode was
  new and nobody added it, so on a host who had set `nwiMode = ewi` that file
  opened its own game as Everybody Wins It and read all five picks as ranked
  lists. Fourteen checks failed and not one of them was about anything wrong.
- **Bound every loop, however obviously it must terminate.** These tests move
  `nwiPhase`, and they put it back only if they reach their own last line. A
  loop whose condition the loop body is supposed to change does not terminate
  when an earlier check has failed and every move inside it is refused:
  `tests/nwi_ewigame.test.ash`'s round loop span at eight thousand refusals a
  second against a live KoLmafia, with a host's `nwiPhase` held where the test
  had put it, until it was stopped by hand with
  `curl 'http://127.0.0.1:60080/KoLmafia/sideCommand?cmd=abort&pwd=...'`.
  A guard counter costs one line, and it is the difference between a failed
  check and a failed check that also leaves somebody's game broken.

Conventions are lifted from
[cowl-mafia-ar](https://github.com/ivanlei/cowl-mafia-ar), which is
self-contained and depends on nothing but stock KoLmafia. So is this: it is
written for somebody else's machine and must not assume anything of it.
