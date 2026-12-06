Got ganked and corpse camped by someone 20 levels above you? Blood Debt remembers. Every skull who kills one of your characters goes on a ledger shared by your whole account, ranked by how badly they camped you. When your 60 runs into them, you'll know exactly what they're owed.

```
Blood Debt: Gorgrom — Camper. Bounty open.
  Camped Aldric (level 23) on Sat, Dec 6 in Hillsbrad Foothills: killed you 6 times in 18 minutes.
  Level 58 vs your 60. Fair fight.
```

## Features

- **A ledger for your whole account.** Every skull (an opposite-faction player 10+ levels above you) who kills one of your characters in the open world, with the day, the zone, and the level you were.
- **Ranks built from real camping stories.** **Ganker:** killed you. **Camper:** 3 kills on one character, each within 10 minutes of the last. **Griefer:** 7+ kills in 24 hours. **Nemesis:** camped you on 3 different days. The thresholds come from WoW Forever forum threads, including a ganking guild's own limits.
- **Bounties.** Campers and worse carry a bounty until one of your characters kills them. "Blood debt paid." Kill you again and it reopens.
- **Know them on sight.** Their record prints in red when they show up on your nameplates or target, the headline flashes mid-screen with the raid warning sound, a skull and their rank float over their head, and their record shows in the tooltip and on the target frame.
- **Applause while they're at it.** `/clap`, `/congratulate`, `/question`, `/golfclap` and `/pity` at them every quarter second while they're ganking you, never the same one twice in a row. It pauses a second after they stop, so you don't taunt them into coming back. Turn it off if you'd rather just keep the ledger.
- **Configurable.** Esc → Options → AddOns → Blood Debt.

## Commands

| Command | What it does |
|---|---|
| `/debt` | Settings |
| `/debt list` | Your ledger, open bounties first |
| `/debt show <name>` | One ganker's full record |
| `/debt avenged <name>` | Close a bounty yourself |
| `/debt forgive <name>` | Take someone off the ledger |
| `/debt status` | Info for bug reports |

## Good to know

- World PvP only. It never runs in battlegrounds, arenas or dungeons.
- WoW Forever hides the combat log from addons, so a kill counts against the skull Blood Debt saw attacking you when you died. Turn on enemy nameplates (Ctrl+V) so it sees them even when they aren't your target.
- Nothing is sent to other players except the built-in emotes.

## Bugs and ideas

[GitHub Issues](https://github.com/nikpietanze/BloodDebt/issues). Include `/debt status` and any Lua errors.
