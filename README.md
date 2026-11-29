<p align="center">
  <img src="docs/logo/logo.png" alt="Skill Issue logo" width="160">
</p>

<h1 align="center">Skill Issue</h1>

<p align="center">
  A small World of Warcraft: Forever addon for the receiving end of a world PvP gank. When an enemy player who shows as a skull to you starts attacking you, your character gives them the applause they deserve: <code>/clap</code>, <code>/congratulate</code>, <code>/question</code>, <code>/golfclap</code> and <code>/pity</code>, never the same one twice in a row, until they stop or you die.
</p>

<p align="center">
  <a href="https://github.com/nikpietanze/SkillIssue/releases/latest"><img src="https://img.shields.io/github/v/release/nikpietanze/SkillIssue?color=ff4f4f" alt="Latest release"></a>
  <a href="https://github.com/nikpietanze/SkillIssue/actions/workflows/tests.yml"><img src="https://img.shields.io/github/actions/workflow/status/nikpietanze/SkillIssue/tests.yml?label=tests" alt="Tests"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/nikpietanze/SkillIssue?color=b48352" alt="MIT license"></a>
</p>

```
Aldric claps excitedly for Gorgrom.
Aldric looks down upon Gorgrom with pity.
Aldric congratulates Gorgrom on a job well done.
Aldric questions Gorgrom.
Aldric claps half-heartedly for Gorgrom, clearly unimpressed.
```

- **Only for skulls.** It kicks in when an opposite-faction player 10 or more levels above you (the skull on their portrait) attacks you. Same-level fights are fair, so they get nothing. You can lower the gap if you like.
- **As long as it lasts.** An emote every quarter second while they're on you: spam, not a slow clap. It stops the moment they switch targets or die, a second after they stop attacking you, or when you die.
- **Never the same one twice in a row.** A random pick from the emotes you have on, skipping whichever one just played.
- **They see it.** Built-in emotes cross factions, so your ganker reads every clap aimed at them.
- **Emote only.** No `/say`, no `/yell`, no whispers, nothing but built-in emotes.
- **Hall of Lame.** Keeps count of the skulls who've ganked you, by name, so you know exactly who needs to find someone their own level.

## Settings

Everything is under **Esc → Options → AddOns → Skill Issue** (or type `/skill`, or click Skill Issue in the minimap's addons menu):

| Section | Settings |
|---|---|
| Applause | Applaud skulls who attack you (master switch), levels above you (10+ is the skull, the default), seconds between emotes (0.25 by default, up to 10), aim the emotes at the attacker, tell me when it starts and stops |
| Emotes | `/clap`, `/congratulate`, `/question`, `/golfclap` and `/pity`, each on or off |
| Try it | **Preview** (the emotes a skull would get, printed only for you), **Test** (one real emote at your target), **Simulate** (the real loop at your target for 8 seconds) |
| Hall of Lame | **Your gankers** and **Forget gankers** |

It only runs in the open world: never in battlegrounds, arenas or dungeons. Options that depend on the master switch gray out while it's off, and the panel's **Defaults** button restores everything.

## How it works

WoW Forever's client restricts the combat log for addons, so Skill Issue can't read who hit you directly. Instead, while you're in combat, it looks at every enemy it can see (your target, soft target, focus, mouseover, nameplates and your party's targets) for a player who:

1. is on the other faction,
2. shows as a skull to you (`UnitLevel` returns -1 for hostile players 10 or more levels above you; with a smaller gap set, their level is compared with yours),
3. has you targeted and is in combat.

They also have to be attacking you: something hitting you (hit, miss, dodge, parry, absorb) or them casting. WoW Forever won't tell addons who hit you, only that something did, so "1 second without a hit" would cut out between slow weapon swings. Instead, the attack is over 1 second after their next swing was due, going by their own weapon speed. A warrior or rogue who walks more than about 10 yards away is over 1 second after their last hit. Switching targets, leaving combat, dying, or you dying stops it at once (the check runs 20 times a second). If they come back and hit you again, it starts again.

Turn on enemy nameplates (default key: **Ctrl+V**) for the best detection. A skull who's attacking you is usually your target or soft target anyway, but a nameplate means Skill Issue sees them even when you're targeting something else.

Some emotes animate your character, and WoW refuses those while you're moving. Skill Issue watches for its own emotes in chat. If one doesn't show while you're running, it tries a different one straight away, and after two refusals that emote sits out while you're moving. Standing still, everything plays.

WoW Forever also locks chat for addons at certain times. During a lockdown the applause holds, and it picks up again when the lockdown lifts if they're still at it. Skill Issue never makes protected calls and never sends anything but built-in emotes.

## Commands

| Command | What it does |
|---|---|
| `/skill` | Open the options (`/skillissue` works too) |
| `/skill on` / `/skill off` | Turn it on or off |
| `/skill preview` | Print the emotes a skull would get. Only you see it |
| `/skill test` | Play one real emote at your target |
| `/skill sim [seconds]` | Run the real thing at your target for 8 seconds (or 2 to 60), ignoring level, faction and where you are. Handy with a friend |
| `/skill stop` | Stop whatever's running |
| `/skill stats` | Your ten most frequent gankers on this character |
| `/skill status` | Print client, settings, detection and lockdown details for bug reports |
| `/skill debug` | Print every attack and emote Skill Issue sees, to check detection |

## Install

Download the latest release and extract it into your AddOns folder:

```
World of Warcraft/_forever_/Interface/AddOns/SkillIssue/SkillIssue.toc
```

You can also clone this repo into that folder as `SkillIssue`. Target client: WoW Forever, Interface `16001`.

## Tests

The logic runs against a mocked client outside the game:

```
lua5.1 tests/test_core.lua .
```

The suite covers skull and faction checks, targeting, stopping a second after they leave you alone (swing timing, casting, walking away), death, chat lockdown, the no-repeat rule, emotes refused while moving, world-only, the Hall of Lame, slash commands and the options panel. [docs/TESTING.md](docs/TESTING.md) is the in-game checklist.

## Bugs and ideas

Open an [issue](https://github.com/nikpietanze/SkillIssue/issues). For bugs, include the output of `/skill status` (run it while it's happening if you can) and any Lua error text (BugSack makes this easy). Pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE).
