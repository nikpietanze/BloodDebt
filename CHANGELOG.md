# Changelog

## 1.0.0

First release.

- When an opposite-faction player who shows as a skull to you (10 or more levels above you) attacks you, your character plays `/clap`, `/congratulate`, `/question`, `/golfclap` or `/pity` at them every 0.25 seconds, never the same one twice in a row.
- Stops the moment they switch targets, leave combat or die, and when you die. If they keep you targeted but leave you alone, it stops 1 second after their next swing was due (their weapon speed), or 1 second after their last hit when a warrior or rogue walks more than ~10 yards away. Casting at you counts as attacking.
- World PvP only: never in battlegrounds, arenas or dungeons.
- Finds attackers through your target, soft target, focus, mouseover, nameplates and your party's targets, since the combat log is restricted for addons on WoW Forever.
- Emotes WoW refuses while you move are retried with a different emote and then skipped while moving.
- Holds during chat lockdown and resumes afterwards if the attack is still going.
- Native options panel: master switch, level gap, seconds between emotes, aim at the attacker, start and stop messages, each emote on or off. Preview, Test, Simulate, Your gankers and Forget gankers buttons included.
- Hall of Lame: `/skill stats` lists the skulls who've attacked you most.
- Addon compartment entry: left-click for options, right-click to turn it on or off.
- `/skill status` and `/skill debug` for bug reports.
