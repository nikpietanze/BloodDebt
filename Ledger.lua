-- The ledger: every skull who has killed one of your characters, account-wide.
--
-- A kill is the skull you were fighting when you died (Gank.lua works that
-- out; the combat log is closed to addons on Forever). From the kills:
--
--   Ganker   killed one of your characters.
--   Camper   killed one character 3 times, each within 10 minutes of the
--            last. That's a camp, and it opens a bounty.
--   Griefer  killed your characters 7 or more times within 24 hours.
--   Nemesis  camped your characters on 3 different days.
--
-- The numbers come from WoW Forever and Classic forum threads: anti-camping
-- proposals count 2-3 deaths in 10 minutes as a kill loop, the Outlaw
-- proposal flags the third kill of a lowbie, and a WoW Forever bounty-hunter
-- guild's own rules stop at three consecutive resurrection kills and seven
-- kills on one target per rolling 24 hours. Players camped for hours, or
-- ganked by the same rogue for months, are the Nemesis case.
--
-- A bounty stays open until one of your characters takes revenge: they die
-- while you're fighting them. A new kill after that reopens it.
local _, ns = ...

local CAMP_GAP = 10 * 60 -- Seconds between kills that keep a camp going.
local CAMP_KILLS = 3 -- Kills in a row that make a camp.
local GRIEF_WINDOW = 24 * 60 * 60
local GRIEF_KILLS = 7
local NEMESIS_DAYS = 3
local MAX_KILLS = 200 -- Kills kept per ganker; the count keeps going.
local SIGHT_COOLDOWN = 10 * 60 -- Seconds before the same ganker is announced again.
local REVENGE_WINDOW = 10 -- Seconds after you last fought them that their death is your revenge.

ns.RANKS = { "Ganker", "Camper", "Griefer", "Nemesis" }
ns.CAMP_GAP, ns.CAMP_KILLS, ns.GRIEF_KILLS, ns.NEMESIS_DAYS = CAMP_GAP, CAMP_KILLS, GRIEF_KILLS, NEMESIS_DAYS

local known = function(value) return ns.Known(value) end
local lastSighted = {} -- [id] = GetTime() of the last alert
local engaged = {} -- [id] = GetTime() you last fought them, for revenge
local lastRevenge = "none yet"
local FIGHTING = { target = true, softenemy = true, focus = true } -- You picked them.

local function clock()
	return time()
end

----------------------------------------------------------------------
-- Words
----------------------------------------------------------------------

local function plural(n, word)
	return n .. " " .. word .. (n == 1 and "" or "s")
end
ns.Plural = plural

local function bounties(n)
	return n == 1 and "1 open bounty" or n .. " open bounties"
end

-- "Sat, Dec 6"
function ns.Day(t)
	return date("%a, %b ", t) .. tonumber(date("%d", t))
end

-- "under a minute", "18 minutes", "1 hour 12 minutes"
function ns.Duration(seconds)
	if seconds < 60 then return "under a minute" end
	local minutes = math.floor(seconds / 60 + 0.5)
	if minutes < 60 then return plural(minutes, "minute") end
	local hours = math.floor(minutes / 60)
	minutes = minutes % 60
	if minutes == 0 then return plural(hours, "hour") end
	return plural(hours, "hour") .. " " .. plural(minutes, "minute")
end

-- How their level stacks up against yours, for the record.
function ns.LevelLine(theirs, mine)
	if type(theirs) ~= "number" or type(mine) ~= "number" or theirs == 0 then return nil end
	if theirs < 0 then return "Still a skull to you. Not yet." end
	local diff = theirs - mine
	if diff >= 3 then return ("Level %d, %d above you."):format(theirs, diff) end
	if diff <= -3 then return ("Level %d, %d below you. Collect."):format(theirs, -diff) end
	return ("Level %d vs your %d. Fair fight."):format(theirs, mine)
end

----------------------------------------------------------------------
-- Records
----------------------------------------------------------------------

local function me()
	local name = UnitName("player")
	local realm = GetRealmName and GetRealmName() or nil
	return name, realm
end

local function zone()
	local text = GetRealZoneText and GetRealZoneText() or (GetZoneText and GetZoneText())
	if text == "" then return nil end
	return text
end

-- The ledger entry for a player, by GUID, or by name and realm when the
-- GUID isn't readable.
function ns.FindEntry(info)
	if not info then return nil end
	local ledger = ns.db.ledger
	if info.guid and ledger[info.guid] then return ledger[info.guid], info.guid end
	if info.id and ledger[info.id] then return ledger[info.id], info.id end
	if info.name then
		for id, entry in pairs(ledger) do
			if entry.name == info.name and (info.realm == nil or entry.realm == nil or entry.realm == info.realm) then
				return entry, id
			end
		end
	end
end

local function remember(entry, info)
	entry.name = info.name or entry.name
	entry.realm = info.realm or entry.realm
	entry.class = info.class or entry.class
	entry.race = info.race or entry.race
	if type(info.level) == "number" and info.level ~= 0 then entry.level = info.level end
	entry.seen = clock()
end

-- Kills on one character in a row, each within CAMP_GAP of the last:
-- { victim, vlevel, zone, start, last, count }. All of them, oldest first.
local function streaks(entry)
	local byVictim, order = {}, {}
	for _, kill in ipairs(entry.kills) do
		local key = kill.victim .. "-" .. tostring(kill.vrealm)
		if not byVictim[key] then
			byVictim[key] = {}
			order[#order + 1] = key
		end
		table.insert(byVictim[key], kill)
	end
	local out = {}
	for _, key in ipairs(order) do
		local current
		for _, kill in ipairs(byVictim[key]) do
			if current and kill.t - current.last <= CAMP_GAP then
				current.last = kill.t
				current.count = current.count + 1
			else
				current = { victim = kill.victim, vlevel = kill.vlevel, zone = kill.zone, start = kill.t, last = kill.t,
					count = 1 }
				out[#out + 1] = current
			end
		end
	end
	table.sort(out, function(a, b) return a.start < b.start end)
	return out
end

-- The camps: streaks of CAMP_KILLS or more.
function ns.Camps(entry)
	local camps = {}
	for _, s in ipairs(streaks(entry)) do
		if s.count >= CAMP_KILLS then camps[#camps + 1] = s end
	end
	return camps
end

local function mostIn24h(entry)
	local times = {}
	for _, kill in ipairs(entry.kills) do times[#times + 1] = kill.t end
	table.sort(times)
	local best, first = 0, 1
	for last = 1, #times do
		while times[last] - times[first] >= GRIEF_WINDOW do first = first + 1 end
		best = math.max(best, last - first + 1)
	end
	return best
end

-- 1 Ganker, 2 Camper, 3 Griefer, 4 Nemesis; and the rank's name.
function ns.Rank(entry)
	local camps = ns.Camps(entry)
	local days, nDays = {}, 0
	for _, camp in ipairs(camps) do
		local day = date("%Y-%m-%d", camp.start)
		if not days[day] then
			days[day] = true
			nDays = nDays + 1
		end
	end
	local rank = 1
	if #camps > 0 then rank = 2 end
	if mostIn24h(entry) >= GRIEF_KILLS then rank = 3 end
	if nDays >= NEMESIS_DAYS then rank = 4 end
	return rank, ns.RANKS[rank]
end

local function lastKill(entry)
	local kill = entry.kills[#entry.kills]
	return kill and kill.t or 0
end

local function lastAvenged(entry)
	local a = entry.avenged[#entry.avenged]
	return a and a.t or -1
end

-- Camper or worse, and no revenge since their last kill.
function ns.BountyOpen(entry)
	return ns.Rank(entry) >= 2 and lastAvenged(entry) < lastKill(entry)
end

local function victims(entry)
	local seen, list = {}, {}
	for _, kill in ipairs(entry.kills) do
		if not seen[kill.victim] then
			seen[kill.victim] = true
			list[#list + 1] = kill.victim
		end
	end
	return list
end

-- The headline: "Gorgrom — Camper. Bounty open."
function ns.Headline(entry)
	local _, rank = ns.Rank(entry)
	local status = ""
	if ns.BountyOpen(entry) then
		status = " Bounty open."
	elseif #entry.avenged > 0 and lastAvenged(entry) >= lastKill(entry) then
		status = " Avenged."
	end
	return ("%s — %s.%s"):format(entry.name or "Unknown", rank, status)
end

-- Everything you need to know when you meet them again, line by line.
-- theirLevel: what UnitLevel says now (-1 for a skull), if you can see them.
function ns.RecordLines(entry, theirLevel)
	local lines = { ns.Headline(entry) }
	local camps = ns.Camps(entry)
	for i = #camps, math.max(1, #camps - 2), -1 do
		local c = camps[i]
		lines[#lines + 1] = ("Camped %s (level %s) on %s%s: killed you %s in %s."):format(c.victim,
			tostring(c.vlevel or "?"), ns.Day(c.start), c.zone and (" in " .. c.zone) or "", plural(c.count, "time"),
			ns.Duration(c.last - c.start))
	end
	if #camps > 3 then
		lines[#lines + 1] = ("...and %s before that."):format(plural(#camps - 3, "more camp"))
	end
	if #camps == 0 then
		for i = #entry.kills, math.max(1, #entry.kills - 2), -1 do
			local k = entry.kills[i]
			lines[#lines + 1] = ("Killed %s (level %s) on %s%s."):format(k.victim, tostring(k.vlevel or "?"),
				ns.Day(k.t), k.zone and (" in " .. k.zone) or "")
		end
	end
	local chars = victims(entry)
	if entry.total > 1 then
		lines[#lines + 1] = ("%s in all, on %s: %s."):format(plural(entry.total, "kill"),
			plural(#chars, "character"), table.concat(chars, ", "))
	end
	local a = entry.avenged[#entry.avenged]
	if a then
		lines[#lines + 1] = ("Avenged by %s on %s."):format(a.by, ns.Day(a.t))
	end
	local mine = known(UnitLevel("player"))
	local levelLine = ns.LevelLine(theirLevel or entry.level, mine)
	if levelLine then lines[#lines + 1] = levelLine end
	return lines
end

----------------------------------------------------------------------
-- Saying it
----------------------------------------------------------------------

-- Mid-screen, raid-warning style, with the raid warning sound.
function ns.Flash(text)
	if ns.db.flash and RaidNotice_AddMessage and RaidWarningFrame then
		pcall(RaidNotice_AddMessage, RaidWarningFrame, ns.NAME .. ": " .. text, { r = 1, g = 0.13, b = 0.13 })
	end
	if ns.db.sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
		pcall(PlaySound, SOUNDKIT.RAID_WARNING)
	end
end

local function printRecord(entry, theirLevel)
	for i, line in ipairs(ns.RecordLines(entry, theirLevel)) do
		if i == 1 then ns.Print(line) else print("  " .. ns.Red(line)) end
	end
end

----------------------------------------------------------------------
-- Kills
----------------------------------------------------------------------

-- You died to info's player (from Gank.lua).
function ns.RecordKill(info)
	if not info or not info.name then return end
	local ledger = ns.db.ledger
	local entry, id = ns.FindEntry(info)
	local wasRank, wasOpen = 0, false
	if entry then
		wasRank, wasOpen = ns.Rank(entry), ns.BountyOpen(entry)
	else
		id = info.guid or info.id or info.name
		entry = { kills = {}, avenged = {}, total = 0, first = clock() }
		ledger[id] = entry
	end
	remember(entry, info)
	local name, realm = me()
	local kill = { t = clock(), victim = name or "?", vrealm = realm, vlevel = known(UnitLevel("player")), zone = zone() }
	table.insert(entry.kills, kill)
	if #entry.kills > MAX_KILLS then table.remove(entry.kills, 1) end
	entry.total = entry.total + 1
	ns.Debug(("Kill recorded: %s killed %s."):format(entry.name, kill.victim))

	local streak
	for _, s in ipairs(streaks(entry)) do
		if s.victim == kill.victim and s.last == kill.t then streak = s end
	end
	local rank, rankName = ns.Rank(entry)
	if streak and streak.count >= CAMP_KILLS then
		ns.Print(("%s is camping you: %s in %s."):format(entry.name, plural(streak.count, "kill"),
			ns.Duration(streak.last - streak.start)))
	elseif streak and streak.count > 1 then
		ns.Print(("%s killed you again: %s in %s."):format(entry.name, plural(streak.count, "time"),
			ns.Duration(streak.last - streak.start)))
	elseif entry.total == 1 then
		ns.Print(("%s killed you. They're on your ledger as a Ganker."):format(entry.name))
	else
		ns.Print(("%s killed you. That's %s on your characters."):format(entry.name, plural(entry.total, "kill")))
	end
	if rank > wasRank and rank >= 2 then
		local headline = ("%s is now a %s. Bounty open."):format(entry.name, rankName)
		ns.Print(headline)
		ns.Flash(headline)
	elseif ns.BountyOpen(entry) and not wasOpen and rank >= 2 then
		local headline = ("Bounty reopened on %s."):format(entry.name)
		ns.Print(headline)
		ns.Flash(headline)
	end
	-- Don't announce them on sight while they're still standing over you.
	lastSighted[id] = GetTime()
	if ns.RefreshMarks then ns.RefreshMarks() end
	return entry
end

-- Revenge: one of your characters saw them die.
function ns.Avenge(entry, manual)
	local name = me()
	local wasOpen = ns.BountyOpen(entry)
	table.insert(entry.avenged, { t = clock(), by = name or "?", byLevel = known(UnitLevel("player")), manual = manual })
	local headline
	if wasOpen then
		headline = ("Blood debt paid: %s is dead. Bounty closed."):format(entry.name)
	else
		headline = ("%s is dead. Avenged."):format(entry.name)
	end
	ns.Print(headline)
	ns.Flash(headline)
	lastRevenge = ("%s by %s at %s"):format(tostring(entry.name), tostring(name), date("%H:%M"))
	if ns.RefreshMarks then ns.RefreshMarks() end
end

-- Every scan while you're in combat: note who you're fighting, and catch
-- them dying.
function ns.LedgerTick(t)
	if next(ns.db.ledger) == nil or not ns.ZoneAllowed() then return end
	local seen = {}
	for _, unit in ipairs(ns.CandidateUnits()) do
		if known(UnitExists(unit)) and known(UnitIsPlayer(unit)) then
			local id = ns.Identity(unit)
			if not seen[id] then
				seen[id] = true
				local entry, entryId = ns.FindEntry(ns.UnitInfo(unit))
				if entry then
					if known(UnitIsDeadOrGhost(unit)) then
						if engaged[entryId] and t - engaged[entryId] <= REVENGE_WINDOW then
							engaged[entryId] = nil
							ns.Avenge(entry)
						end
					elseif known(UnitAffectingCombat("player")) and (FIGHTING[unit] or ns.TargetsYou(unit)) then
						engaged[entryId] = t
					end
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Seeing them again
----------------------------------------------------------------------

-- Someone on the ledger showed up (nameplate, target or attacking you):
-- print their record, at most once every ten minutes each.
function ns.Sighted(info, theirLevel)
	if not ns.db.enabled or not ns.db.alerts or not ns.ZoneAllowed() then return end
	local entry, id = ns.FindEntry(info)
	if not entry then return end
	remember(entry, info)
	local t = GetTime()
	if lastSighted[id] and t - lastSighted[id] < SIGHT_COOLDOWN then return end
	lastSighted[id] = t
	printRecord(entry, theirLevel)
	if ns.Rank(entry) >= 2 or ns.BountyOpen(entry) then ns.Flash(ns.Headline(entry)) end
	return entry
end

-- A skull started attacking you: if they're on the ledger, say who.
function ns.OnAttacked(info)
	ns.Sighted(info, info and info.level)
end

----------------------------------------------------------------------
-- Commands
----------------------------------------------------------------------

function ns.LedgerCount()
	local n, open = 0, 0
	for _, entry in pairs(ns.db.ledger) do
		n = n + 1
		if ns.BountyOpen(entry) then open = open + 1 end
	end
	return n, open
end

local function sorted()
	local list = {}
	for id, entry in pairs(ns.db.ledger) do
		list[#list + 1] = { id = id, entry = entry, rank = ns.Rank(entry), open = ns.BountyOpen(entry) }
	end
	table.sort(list, function(a, b)
		if a.open ~= b.open then return a.open end
		if a.rank ~= b.rank then return a.rank > b.rank end
		if a.entry.total ~= b.entry.total then return a.entry.total > b.entry.total end
		return tostring(a.entry.name) < tostring(b.entry.name)
	end)
	return list
end

function ns.PrintLedger()
	local list = sorted()
	if #list == 0 then
		ns.Print("Your ledger is empty. No skull has killed any of your characters yet.")
		return
	end
	local n, open = ns.LedgerCount()
	ns.Print(("Hall of Lame: %s, %s."):format(plural(n, "ganker"), bounties(open)))
	for i = 1, math.min(15, #list) do
		local e = list[i].entry
		print(("  %s"):format(ns.Red(("%d. %s — %s, %s on %s.%s"):format(i, e.name or "?", ns.RANKS[list[i].rank],
			plural(e.total, "kill"), plural(#victims(e), "character"), list[i].open and " Bounty open." or ""))))
	end
	if #list > 15 then print("  " .. ns.Red(("...and %d more. /debt show <name> for anyone."):format(#list - 15))) end
end

local function byName(text)
	text = (text or ""):lower()
	if text == "" then return nil end
	for id, entry in pairs(ns.db.ledger) do
		if (entry.name or ""):lower() == text then return entry, id end
	end
end

local function needName(args, verb)
	local entry, id = byName(args)
	if not entry then
		if (args or "") == "" then
			ns.Print(("Who? /debt %s <name>"):format(verb))
		else
			ns.Print(("%s isn't on your ledger."):format(args))
		end
	end
	return entry, id
end

function ns.ShowCommand(args)
	local entry = needName(args, "show")
	if entry then printRecord(entry) end
end

function ns.AvengedCommand(args)
	local entry = needName(args, "avenged")
	if entry then ns.Avenge(entry, true) end
end

function ns.ForgiveCommand(args)
	local entry, id = needName(args, "forgive")
	if not entry then return end
	ns.db.ledger[id] = nil
	ns.Print(("%s is off your ledger. Their debts are forgiven."):format(entry.name))
	if ns.RefreshMarks then ns.RefreshMarks() end
end

local confirmWipe = 0
-- From the options panel: wipes the whole ledger on a second click.
function ns.WipeLedger()
	local t = GetTime()
	if t - confirmWipe > 5 then
		confirmWipe = t
		ns.Print("Click Forget everyone again within 5 seconds to wipe your ledger on every character.")
		return false
	end
	confirmWipe = 0
	ns.db.ledger = {}
	ns.Print("Ledger wiped. Every debt is forgiven.")
	if ns.RefreshMarks then ns.RefreshMarks() end
	return true
end

function ns.LedgerStatusLines()
	local n, open = ns.LedgerCount()
	return {
		("ledger: %s, %s (account-wide)"):format(plural(n, "ganker"), bounties(open)),
		"last revenge: " .. lastRevenge,
	}
end
