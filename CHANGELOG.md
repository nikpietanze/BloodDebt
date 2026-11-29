# Changelog

## 1.0.0

First release.

- When an opposite-faction player who shows as a skull to you (10 or more levels above you) attacks you, your character plays `/clap`, `/congratulate`, `/question`, `/golfclap` or `/pity` at them every 0.25 seconds, never the same one twice in a row.
- Stops when they switch targets, stop hitting you for 5 seconds, leave combat or die, and when you die.
- Finds attackers through your target, soft target, focus, mouseover, nameplates, arena opponents and your party's targets, since the combat log is restricted for addons on WoW Forever.
- Emotes WoW refuses while you move are retried with a different emote and then skipped while moving.
- Holds during chat lockdown and resumes afterwards if the attack is still going.
- Native options panel: master switch, level gap, seconds between emotes, how long without a hit ends it, aim at the attacker, start and stop messages, each emote on or off, and world PvP, battleground and arena toggles. Preview, Test, Simulate, Your gankers and Forget gankers buttons included.
- Hall of fame: `/skill stats` lists the skulls who've attacked you most.
- Addon compartment entry: left-click for options, right-click to turn it on or off.
- `/skill status` and `/skill debug` for bug reports.
