<p align="center">
  <img src="docs/logo/logo.png" alt="Hall of Lame logo" width="160">
</p>

<h1 align="center">Hall of Lame</h1>

<p align="center">
  A World of Warcraft: Forever addon for everyone who's been ganked and camped by someone twenty levels above them. Hall of Lame remembers every skull who kills one of your characters, ranks them by how badly they camped you, and puts a bounty on the worst. Every character on your account shares the ledger, so when your 60 runs into the rogue who camped your 23 in Hillsbrad, you know exactly what they're owed.
</p>

<p align="center">
  <a href="https://github.com/nikpietanze/HallOfLame/releases/latest"><img src="https://img.shields.io/github/v/release/nikpietanze/HallOfLame?color=c41e1e" alt="Latest release"></a>
  <a href="https://github.com/nikpietanze/HallOfLame/actions/workflows/tests.yml"><img src="https://img.shields.io/github/actions/workflow/status/nikpietanze/HallOfLame/tests.yml?label=tests" alt="Tests"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/nikpietanze/HallOfLame?color=b48352" alt="MIT license"></a>
</p>

When they show up again, in red:

```
Hall of Lame: Gorgrom — Camper. Bounty open.
  Camped Aldric (level 23) on Sat, Dec 6 in Hillsbrad Foothills: killed you 6 times in 18 minutes.
  6 kills in all, on 1 character: Aldric.
  Level 58 vs your 60. Fair fight.
```

## Ranks

A kill is a skull (an opposite-faction player 10 or more levels above you) killing one of your characters in the open world. From the kills, every ganker gets a rank:

| Rank | What it takes |
|---|---|
| **Ganker** | Killed one of your characters. |
| **Camper** | Killed the same character 3 times, each within 10 minutes of the last. That's a camp, and it opens a bounty. |
| **Griefer** | Killed your characters 7 or more times within 24 hours. |
| **Nemesis** | Camped your characters on 3 different days. |

The thresholds come from what players on the WoW Forever and Classic forums describe and propose:
- Anti-camping proposals count **2–3 deaths in 10 minutes** to the same player as a kill loop.
- The Outlaw proposal flags a ganker **on the third kill** of a lowbie.
- A WoW Forever bounty-hunting guild's own rules stop at **three resurrection kills in a row** and **seven kills on one target per 24 hours**. Past that, even the gankers call it too far.
- Players describe being camped for hours, and ganked by the same rogue for months. That's the Nemesis.

A camp is counted as one camp however long it goes on, as long as each kill comes within 10 minutes of the last, so the record can say "6 times in 52 minutes."

## Bounties and revenge

Campers, Griefers and Nemeses carry an open bounty until one of your characters gets revenge. Revenge means they die while you're fighting them: your target, or targeting you. Hall of Lame flashes **Avenged** and records who avenged it and when. If they kill one of your characters again, the bounty reopens.

## Seeing them again

When someone on your ledger shows up on your nameplates or target, or attacks you:

- **Their record prints in chat, in red.** It shows:
  - their rank and whether a bounty is open
  - each camp: the day, which character and what level you were, the zone, and how many kills over how long
  - how many kills on how many characters
  - their level now against yours: "Fair fight," "Collect," or "Still a skull to you. Not yet."
- **The headline flashes mid-screen** with the raid warning sound, for Campers and worse. WoW's chat can't do bold, so the mid-screen warning is how it stands out.
- **A skull icon and their rank float over their head.** It's paler for Gankers and deeper red for Nemeses. Turn on enemy nameplates with **Ctrl+V**.
- **The same icon sits on the target frame**, and **their record is in the tooltip**.

Each ganker is announced at most once every 10 minutes.

## Applause

While a skull is attacking you, your character plays `/clap`, `/congratulate`, `/question`, `/golfclap` and `/pity` at them, every quarter second, never the same one twice in a row. It pauses a second after they stop hitting you, so you don't taunt someone who's decided to leave you alone. Their next hit picks it up again. You can turn the applause off and keep the ledger.

## Settings

Everything is under **Esc → Options → AddOns → Hall of Lame**. Type `/hol` or click Hall of Lame in the minimap's addons menu to get there.

| Section | Settings |
|---|---|
| Hall of Lame | Keep a ledger (master switch), levels above you (10+ is the skull, the default) |
| When they show up again | Record in chat, flash mid-screen, raid warning sound, mark over their heads, mark on the target frame, tooltip |
| Applause | On or off, seconds between emotes (0.25 to 10), aim at the attacker, start and stop messages |
| Emotes | `/clap`, `/congratulate`, `/question`, `/golfclap` and `/pity`, each on or off |
| Try it | **Test** (one emote at your target), **Simulate** (the applause at your target for 8 seconds) |
| Ledger | **Your ledger** and **Forget everyone** (click twice) |

It only runs in the open world. It never runs in battlegrounds, arenas or dungeons. Settings and the ledger are shared by every character on your account.

## Commands

| Command | What it does |
|---|---|
| `/hol` | Open the options (`/halloflame` works too) |
| `/hol list` | Everyone on your ledger, open bounties first |
| `/hol show <name>` | One player's full record |
| `/hol avenged <name>` | Close a bounty by hand, when you got them and Hall of Lame didn't see it |
| `/hol forgive <name>` | Take someone off your ledger |
| `/hol on` / `/hol off` | Turn it all on or off |
| `/hol test` | Play one emote at your target |
| `/hol sim [seconds]` | Run the applause at your target for 8 seconds (or 2 to 60). Nothing goes on the ledger |
| `/hol stop` | Stop whatever's running |
| `/hol status` | Client, settings, detection and ledger details for bug reports |
| `/hol debug` | Print every attack, kill and emote Hall of Lame sees |

## How it works

WoW Forever's client restricts the combat log for addons, so Hall of Lame can't read who hit or killed you directly. While you're in combat, it checks every enemy it can see (your target, soft target, focus, mouseover, nameplates and your party's targets) for a player who:

1. is on the other faction,
2. shows as a skull to you (`UnitLevel` returns -1 for hostile players 10 or more levels above you; with a smaller gap set, their level is compared with yours),
3. has you targeted, is in combat, and is hitting you or casting.

If you die while one is on you, or within 15 seconds of them stopping, that's their kill. Deaths to someone Hall of Lame never saw (no nameplate, not targeted) aren't counted, and a skull standing next to the mob that actually killed you gets the blame. Enemy nameplates on makes detection much better.

Revenge works the same way in reverse. A ledger player who dies within 10 seconds of you fighting them (your target, or targeting you) counts as avenged. If you got them some other way, `/hol avenged <name>` closes it.

WoW Forever also locks chat for addons at certain times. The applause holds during a lockdown. The ledger, marks and alerts aren't affected. Hall of Lame never makes protected calls and never sends anything to other players but built-in emotes.

## Install

Download the latest release and extract it into your AddOns folder:

```
World of Warcraft/_forever_/Interface/AddOns/HallOfLame/HallOfLame.toc
```

You can also clone this repo into that folder as `HallOfLame`. Target client: WoW Forever, Interface `16001`.

## Tests

The logic runs against a mocked client outside the game:

```
lua5.1 tests/test_core.lua .
```

The suite covers:
- **Ledger:** kill attribution, camps, every rank threshold, the record's wording, account-wide records, sighting alerts and their cooldown, nameplate and target marks, tooltips, revenge and reopened bounties, and the slash commands.
- **Applause:** the skull and faction checks, pausing and resuming, the no-repeat rule, emotes refused while moving, chat lockdown and world-only.

[docs/TESTING.md](docs/TESTING.md) is the in-game checklist.

## Bugs and ideas

Open an [issue](https://github.com/nikpietanze/HallOfLame/issues). For bugs, include the output of `/hol status` and any Lua error text (BugSack makes this easy). Pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE).
