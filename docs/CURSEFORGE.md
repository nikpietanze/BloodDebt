Getting ganked by someone 20 levels above you? Give them a round of applause. Skill Issue claps, congratulates, questions, golf claps and pities any skull-level enemy player who attacks you, until they stop or you die.

```
Aldric claps excitedly for Gorgrom.
Aldric looks down upon Gorgrom with pity.
Aldric congratulates Gorgrom on a job well done.
Aldric claps half-heartedly for Gorgrom, clearly unimpressed.
```

## Features

- **Only for skulls.** Kicks in when an opposite-faction player who shows as a skull to you (10+ levels above) attacks you. Fair fights get nothing.
- **For as long as it lasts.** An emote every quarter second. It pauses a second after they stop hitting you (no taunting them into finishing the job), picks up on their next hit, and stops when they switch targets or you die.
- **Never the same one twice in a row.** `/clap`, `/congratulate`, `/question`, `/golfclap` and `/pity`, picked at random, each one on or off.
- **They see it.** Built-in emotes cross factions, aimed right at your ganker.
- **Emote only.** No `/say`, no `/yell`, no chat spam beyond the emotes themselves.
- **Works on the run.** Emotes WoW refuses while you move are swapped for ones it allows.
- **Hall of Lame.** Counts the skulls who've ganked you, by name.
- **Configurable.** Level gap, emote speed, aiming and each emote. All in Esc → Options → AddOns.

## Commands

| Command | What it does |
|---|---|
| `/skill` | Settings |
| `/skill preview` | The emotes a skull would get, only you see it |
| `/skill sim` | The real thing at your target for 8 seconds |
| `/skill stats` | Your Hall of Lame |
| `/skill status` | Info for bug reports |

## Good to know

- World PvP only. It never runs in battlegrounds, arenas or dungeons.
- Turn on enemy nameplates (Ctrl+V) so Skill Issue can see a skull even when they aren't your target.
- If WoW has chat locked for addons, the applause waits and resumes if they're still at it.

## Bugs and ideas

[GitHub Issues](https://github.com/nikpietanze/SkillIssue/issues). Include `/skill status` and any Lua errors.
