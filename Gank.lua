-- Spotting a skull that's attacking you: applauding them while they're at
-- it, and telling the ledger who it was if you die.
--
-- Forever's client is Midnight-derived: the combat log is restricted for
-- addons, so it can't say who hit you. Instead, while you're in combat,
-- Hall of Lame looks at every enemy it can see (target, soft target, focus,
-- mouseover, nameplates and party targets) for an opposite-faction
-- player who shows as a skull, has you targeted and is in combat. The scan
-- runs every 0.05s: the moment they retarget, leave combat or die, or you
-- die, the emotes stop.
--
-- They also have to be attacking: hitting you (UNIT_COMBAT on the player;
-- it can't say who, only that something did) or casting. 1s without either
-- and the applause pauses, so a skull who's decided to leave you alone isn't
-- taunted into coming back. Their next hit picks it up again, quietly: one
-- fight gets one start and one end message.
--
-- The emotes are built-in ones (/clap and friends), which both factions see.
-- Some emotes animate your character and WoW refuses those while you move.
-- Hall of Lame watches its own emotes show in chat; one that doesn't show
-- while you're moving is skipped while moving from then on.
local _, ns = ...

local TICK = 0.05 -- Seconds between scans while in combat. Well under the fastest emote rate.
local SETTLE = 0.5 -- Seconds an emote gets to show in chat.
local MOVE_FAILS = 2 -- Refusals while moving before an emote sits out movement.
local SIM_SECONDS = 8

local isSecret = issecretvalue or function() return false end

local function known(value)
	if isSecret(value) then return nil end
	return value
end
ns.Known = known

local function now()
	return GetTime()
end

local playerGUID
local session -- { id, name, level, unit, info, started, shown, sim, untilTime }
local lastHit = -math.huge -- Last UNIT_COMBAT on you.
local lastActivity = -math.huge -- Last hit on you, or the attacker seen casting.
local hitsSeen = false -- UNIT_COMBAT has fired for you this session.

local LEAVE_ALONE = 1 -- Seconds without a hit or a cast before the applause pauses.
local paused -- { id, name, shown, info, at }: the fight that paused, until it resumes or ends.
local KILL_WINDOW = 15 -- Seconds after a fight pauses that dying still counts as their kill.
local STOPPED = "%s stopped attacking you. They got %s."
local nextEmote = 0
local lastToken
local pending -- { token, at, moving }
local moveFails = {} -- [token] = refusals while moving
local lastScan = "not scanned yet"
local watcher

----------------------------------------------------------------------
-- Where it runs
----------------------------------------------------------------------

function ns.ZoneType()
	local inInstance, instanceType = IsInInstance()
	if instanceType == "pvp" then return "battleground" end
	if instanceType == "arena" then return "arena" end
	if not inInstance or instanceType == "none" then return "world" end
	return instanceType
end

-- World PvP only: never in battlegrounds, arenas or dungeons.
function ns.ZoneAllowed()
	return ns.ZoneType() == "world"
end

function ns.InChatLockdown()
	return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() or false
end

local function isMoving()
	return IsPlayerMoving and IsPlayerMoving() and true or false
end

----------------------------------------------------------------------
-- Who counts
----------------------------------------------------------------------

-- WoW shows a skull, and UnitLevel returns -1, for hostile players 10 or
-- more levels above you. Being drunk lowers the level you see by up to 5.
function ns.IsSkull(unit)
	local level = known(UnitLevel(unit))
	if type(level) ~= "number" then return false end
	if level < 0 then return true, level end
	local mine = known(UnitLevel("player"))
	if type(mine) ~= "number" or level == 0 then return false, level end
	return level - mine >= ns.db.levelGap, level
end

local function oppositeFaction(unit)
	local mine = UnitFactionGroup("player")
	local theirs = known(UnitFactionGroup(unit))
	return mine ~= nil and theirs ~= nil and theirs ~= "Neutral" and theirs ~= mine
end

-- Whether unit has you targeted. UnitIsUnit can be secret on this client;
-- comparing GUIDs is the fallback.
-- Both are guarded: UnitIsUnit "requires comparable unit tokens" here, and a
-- refusal should cost one unit, not the whole scan.
local function targetsYou(unit)
	local target = unit .. "target"
	local ok, same = pcall(UnitIsUnit, target, "player")
	if not ok then same = nil end
	same = known(same)
	if same == nil then
		local gotGUID, guid = pcall(UnitGUID, target)
		if gotGUID and known(guid) ~= nil then
			same = guid == (playerGUID or UnitGUID("player"))
		end
	end
	return same == true
end
ns.TargetsYou = targetsYou

local function inCombat(unit)
	local value = UnitAffectingCombat(unit)
	if isSecret(value) then return true end
	return value and true or false
end

local function identity(unit)
	local guid = known(UnitGUID(unit))
	local name = known(UnitName(unit))
	return guid or name or unit, name
end
ns.Identity = identity

-- What the ledger keeps about a player: { id, guid, name, realm, class, race, level }.
-- level is -1 for a skull.
function ns.UnitInfo(unit)
	local id, name = identity(unit)
	local _, realm = UnitName(unit)
	local _, class = UnitClass(unit)
	local race = UnitRace and UnitRace(unit)
	return {
		id = id, guid = known(UnitGUID(unit)), name = name, realm = known(realm),
		class = known(class), race = known(race), level = known(UnitLevel(unit)),
	}
end

local BASE_UNITS = {
	"target", "softenemy", "focus", "mouseover",
	"party1target", "party2target", "party3target", "party4target",
}

function ns.CandidateUnits()
	local units = {}
	for _, unit in ipairs(BASE_UNITS) do units[#units + 1] = unit end
	if C_NamePlate and C_NamePlate.GetNamePlates then
		for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
			local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
			if unit then units[#units + 1] = unit end
		end
	end
	return units
end

-- Why a unit doesn't count, or nil if it does.
function ns.Disqualify(unit)
	if not known(UnitExists(unit)) then return "gone" end
	if not known(UnitIsPlayer(unit)) then return "not a player" end
	if known(UnitIsDeadOrGhost(unit)) then return "dead" end
	if not oppositeFaction(unit) then return "same faction" end
	local skull, level = ns.IsSkull(unit)
	if not skull then return ("level %s, not a skull to you"):format(tostring(level)) end
	if not targetsYou(unit) then return "not targeting you" end
	if not inCombat(unit) then return "not in combat" end
end

-- The skull attacking you, if there is one: { id, name, level, unit }.
-- The current attacker wins ties, so the emotes don't hop between two.
function ns.FindAttacker()
	local found, seen, notes = nil, {}, {}
	for _, unit in ipairs(ns.CandidateUnits()) do
		local exists = known(UnitExists(unit))
		if exists then
			local id, name = identity(unit)
			if not seen[id] then
				seen[id] = true
				local why = ns.Disqualify(unit)
				if why then
					if known(UnitIsPlayer(unit)) then
						notes[#notes + 1] = ("%s (%s)"):format(name or unit, why)
					end
				else
					local entry = { id = id, name = name, level = select(2, ns.IsSkull(unit)), unit = unit }
					if session and session.id == id then
						found = entry
						break
					end
					found = found or entry
				end
			end
		end
	end
	if found then
		lastScan = ("%s is attacking you (via %s)"):format(found.name or "a skull", found.unit)
	elseif #notes > 0 then
		lastScan = "no skull attacking you; saw " .. table.concat(notes, ", ")
	else
		lastScan = "no enemy players in sight"
	end
	return found
end

----------------------------------------------------------------------
-- Still attacking?
----------------------------------------------------------------------

function ns.IsCasting(unit)
	for _, info in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
		if info then
			local ok, name = pcall(info, unit)
			if ok and name ~= nil then return true end
		end
	end
	return false
end

-- Why the attacker counts as having left you alone, or nil if they haven't.
-- idle: seconds since you were last hit or saw them casting.
function ns.LeftYouAlone(idle)
	if idle > LEAVE_ALONE then
		return ("hasn't attacked in %.1fs"):format(idle)
	end
end

----------------------------------------------------------------------
-- Emotes
----------------------------------------------------------------------

-- A random enabled emote that isn't `last`. While moving, emotes WoW keeps
-- refusing on the move sit out, unless that leaves nothing.
function ns.Pick(last, moving)
	local enabled = {}
	for _, e in ipairs(ns.EMOTES) do
		if ns.db[e.key] then enabled[#enabled + 1] = e.token end
	end
	if #enabled == 0 then return nil end
	local function filter(skipBlocked)
		local pool = {}
		for _, token in ipairs(enabled) do
			if token ~= last and not (skipBlocked and (moveFails[token] or 0) >= MOVE_FAILS) then
				pool[#pool + 1] = token
			end
		end
		return pool
	end
	local pool = filter(moving)
	if #pool == 0 then pool = filter(false) end
	if #pool == 0 then pool = enabled end -- Only one emote is on.
	return pool[math.random(#pool)]
end

-- "/question" for TALKQ and so on, for messages.
function ns.CommandFor(token)
	for _, e in ipairs(ns.EMOTES) do
		if e.token == token then return e.command end
	end
	return "/" .. tostring(token):lower()
end

local function performEmote(token, target)
	if C_ChatInfo and C_ChatInfo.PerformEmote then
		-- suppressMoveError: no red "can't do that while moving" spam.
		return C_ChatInfo.PerformEmote(token, target, true)
	elseif DoEmote then
		return DoEmote(token, target)
	end
end

local function emoteAt(unit)
	local token = ns.Pick(lastToken, isMoving())
	if not token then
		ns.Debug("Every emote is turned off.")
		return
	end
	local target = (ns.db.aim and unit) or "none"
	local moving = isMoving()
	lastToken = token
	-- Set before the call: the emote can show in chat before it returns.
	pending = { token = token, at = now(), moving = moving }
	ns.Debug(("%s at %s%s."):format(ns.CommandFor(token), target, moving and ", while moving" or ""))
	performEmote(token, target)
	return token
end

-- An emote that never showed: if you were moving, count it against that
-- emote and try another one right away.
local function checkPending()
	if not pending or now() - pending.at < SETTLE then return end
	local entry = pending
	pending = nil
	if entry.moving then
		moveFails[entry.token] = (moveFails[entry.token] or 0) + 1
		ns.Debug(("%s didn't show while moving (%d)."):format(ns.CommandFor(entry.token), moveFails[entry.token]))
		nextEmote = now()
	else
		ns.Debug(("%s didn't show."):format(ns.CommandFor(entry.token)))
	end
end

-- CHAT_MSG_TEXT_EMOTE: our own emote showing in chat means it worked.
function ns.OnTextEmote(guid)
	if not pending then return end
	if guid ~= nil and (isSecret(guid) or guid ~= (playerGUID or UnitGUID("player"))) then return end
	if pending.moving then moveFails[pending.token] = nil end
	pending = nil
	if session then session.shown = session.shown + 1 end
end

----------------------------------------------------------------------
-- Sessions
----------------------------------------------------------------------

local function plural(n, word)
	return n .. " " .. word .. (n == 1 and "" or "s")
end

local function finish(message)
	local done = session
	session, pending = nil, nil
	if not done then return end
	ns.Debug("Fight over: " .. tostring(message))
	if done.sim then
		ns.Print(("Simulation over: %s."):format(plural(done.shown, "emote")))
	elseif done.applauded and ns.db.announce and message then
		ns.Print(message:format(done.name or "The skull", plural(done.shown, "emote")))
	end
end

-- The applause paused because they left you alone. Not over yet: their next
-- hit resumes the same fight without new messages.
local function pause()
	local done = session
	session, pending = nil, nil
	paused = { id = done.id, name = done.name, shown = done.shown, info = done.info, at = now(),
		applauded = done.applauded }
	ns.Debug(("%s left you alone; pausing until their next hit."):format(tostring(done.name)))
end

-- A paused fight that's over for good: print its end message.
local function endPaused(message)
	local done = paused
	paused = nil
	if done and done.applauded and ns.db.announce and message then
		ns.Print(message:format(done.name or "The skull", plural(done.shown, "emote")))
	end
end

local function begin(attacker)
	local resumed = paused and paused.id == attacker.id and paused
	if paused and not resumed then endPaused(STOPPED) end
	paused = nil
	session = {
		id = attacker.id, name = attacker.name, level = attacker.level, unit = attacker.unit,
		info = ns.UnitInfo(attacker.unit), started = now(), shown = resumed and resumed.shown or 0,
		applauded = resumed and resumed.applauded,
	}
	nextEmote = now()
	local name = attacker.name or "A skull"
	if resumed then
		ns.Debug(("%s is back at it; resuming."):format(name))
		return
	end
	ns.Debug(("Skull attacking you: %s via %s."):format(name, attacker.unit))
	if ns.OnAttacked then ns.OnAttacked(session.info) end
end

-- The first emote of a fight announces it.
local function announce()
	if session.applauded or session.sim then return end
	session.applauded = true
	if ns.db.announce then
		ns.Print(("%s is a skull to you and is attacking you. Applause commencing."):format(session.name or "A skull"))
	end
end

-- Stops whatever is running. message (optional) is printed with the
-- attacker's name and the emote count.
function ns.Stop(message)
	finish(message)
	paused = nil
end

function ns.Session()
	return session
end

local function wantsWatching()
	if session then return true end
	if not ns.db.enabled then return false end
	return known(UnitAffectingCombat("player")) and true or false
end

local function stopWatchingIfIdle()
	if watcher and not wantsWatching() then watcher:Hide() end
end

local function watch()
	if watcher then watcher:Show() end
end

-- One scan: start, keep going or stop, and emote when it's time.
function ns.Tick()
	local t = now()
	checkPending()
	if ns.LedgerTick and ns.db.enabled then ns.LedgerTick(t) end

	if session and session.sim then
		if t >= session.untilTime or not known(UnitExists(session.unit)) then
			finish()
			stopWatchingIfIdle()
			return
		end
	else
		local reason
		if not ns.db.enabled then
			reason = "%s is off the hook. You turned Hall of Lame off."
		elseif known(UnitIsDeadOrGhost("player")) then
			reason = "You died. %s got %s for their trouble."
		elseif not ns.ZoneAllowed() then
			reason = "%s is safe here: Hall of Lame is for world PvP only."
		end
		if reason then
			finish(reason)
			stopWatchingIfIdle()
			return
		end
		local attacker = known(UnitAffectingCombat("player")) and ns.FindAttacker()
		if attacker then
			if ns.IsCasting(attacker.unit) then lastActivity = t end
			-- No UNIT_COMBAT yet this session (it may not fire on this
			-- client): being in combat stands in for being hit.
			local idle = hitsSeen and ns.LeftYouAlone(t - lastActivity)
			if idle then
				lastScan = ("%s is targeting you but %s"):format(attacker.name or "a skull", idle)
				if session and session.id == attacker.id then
					pause()
				elseif session then
					finish(STOPPED)
				end
				return
			end
		end
		if not attacker then
			finish(STOPPED)
			endPaused(STOPPED)
			stopWatchingIfIdle()
			return
		end
		if session and session.id ~= attacker.id then
			finish(STOPPED)
		end
		if not session then begin(attacker) end
		session.unit = attacker.unit
		local level = known(UnitLevel(attacker.unit))
		if level then session.info.level = level end
		if not ns.db.applause then return end
	end

	if t < nextEmote or pending then return end
	if ns.InChatLockdown() then
		ns.Debug("Chat is locked down for addons; holding the applause.")
		nextEmote = t + 1
		return
	end
	announce()
	emoteAt(session.unit)
	-- Keep the beat: a tick that runs a little late doesn't push the rest back.
	if nextEmote > t - TICK * 2 then
		nextEmote = nextEmote + ns.db.interval
	else
		nextEmote = t + ns.db.interval
	end
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------

local IGNORED_COMBAT = { HEAL = true, ENERGIZE = true }

-- UNIT_COMBAT: something swung at, hit or missed you.
function ns.OnUnitCombat(unit, action)
	if unit ~= "player" or isSecret(action) or IGNORED_COMBAT[action] then return end
	hitsSeen = true
	lastHit = now()
	lastActivity = lastHit
	if ns.db.enabled then
		watch()
		if not session then ns.Tick() end
	end
end

-- Who killed you: the skull you were fighting, or one who paused a moment
-- ago (a DoT, or a last hit before they turned away). nil if nobody.
local function killer()
	if session and not session.sim then return session.info end
	if paused and now() - paused.at <= KILL_WINDOW then return paused.info end
end

function ns.OnDeath()
	lastActivity = -math.huge
	local info = ns.db.enabled and ns.ZoneAllowed() and killer()
	if session and not session.sim then
		finish("You died. %s got %s for their trouble.")
	end
	endPaused("You died. %s got %s for their trouble.")
	if info and ns.RecordKill then ns.RecordKill(info) end
	stopWatchingIfIdle()
end

----------------------------------------------------------------------
-- Test and simulate
----------------------------------------------------------------------

local function targetName()
	return known(UnitExists("target")) and not known(UnitIsUnit("target", "player")) and known(UnitName("target"))
end

-- One real emote at your target.
function ns.Test()
	if ns.InChatLockdown() then
		ns.Print("WoW has chat locked for addons right now. Try again in a moment.")
		return
	end
	if not targetName() then
		ns.Print("Target someone first. Everyone nearby will see it.")
		return
	end
	local token = emoteAt("target")
	if not token then ns.Print("Every emote is turned off in the options.") end
	return token
end

-- The real loop against your target for a few seconds, ignoring level,
-- faction, zone and whether they're attacking you.
function ns.Simulate(seconds)
	local name = targetName()
	if not name then
		ns.Print("Target someone to simulate a gank on. Everyone nearby will see the emotes.")
		return
	end
	seconds = math.max(2, math.min(60, seconds or SIM_SECONDS))
	finish()
	session = {
		id = "sim", name = name, unit = "target", started = now(), shown = 0,
		sim = true, untilTime = now() + seconds,
	}
	nextEmote = now()
	ns.Print(("Simulating: %s ganks you for %ds. /hol stop to end it."):format(name, seconds))
	watch()
	ns.Tick()
end

----------------------------------------------------------------------
-- Status
----------------------------------------------------------------------

function ns.StatusLines()
	local t = now()
	local blocked = {}
	for token, fails in pairs(moveFails) do
		if fails >= MOVE_FAILS then blocked[#blocked + 1] = ns.CommandFor(token) end
	end
	table.sort(blocked)
	local skull = ns.db.levelGap >= 10 and "skull (10+)" or ns.db.levelGap .. "+"
	return {
		("zone=%s allowed=%s chatLockdown=%s inCombat=%s moving=%s"):format(ns.ZoneType(),
			tostring(ns.ZoneAllowed()), tostring(ns.InChatLockdown()),
			tostring(known(UnitAffectingCombat("player")) and true or false), tostring(isMoving())),
		("counts as a gank: opposite faction, %s levels above you, targeting you, in combat"):format(skull),
		("hits seen=%s last hit=%s"):format(tostring(hitsSeen),
			lastHit > -math.huge and ("%.1fs ago"):format(t - lastHit) or "never"),
		"last scan: " .. lastScan,
		"now: " .. (session and ((session.sim and "simulating on " or "applauding ") .. tostring(session.name)
			.. (" (%s so far)"):format(plural(session.shown, "emote"))) or "idle"),
		"skipped while moving: " .. (#blocked > 0 and table.concat(blocked, " ") or "none"),
	}
end

ns.OnLogin(function()
	playerGUID = UnitGUID("player")

	-- Scans while you're in combat or a session runs; hidden otherwise, so
	-- it costs nothing out of combat.
	watcher = CreateFrame("Frame")
	watcher:Hide()
	local elapsed = 0
	watcher:SetScript("OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed < TICK - 0.001 then return end
		elapsed = 0
		ns.Tick()
	end)

	local frame = CreateFrame("Frame")
	frame:RegisterUnitEvent("UNIT_COMBAT", "player")
	frame:RegisterEvent("PLAYER_REGEN_DISABLED")
	frame:RegisterEvent("PLAYER_REGEN_ENABLED")
	frame:RegisterEvent("PLAYER_DEAD")
	frame:RegisterEvent("CHAT_MSG_TEXT_EMOTE")
	frame:SetScript("OnEvent", function(_, event, ...)
		if event == "UNIT_COMBAT" then
			ns.OnUnitCombat(...)
		elseif event == "PLAYER_REGEN_DISABLED" then
			if ns.db.enabled then watch() end
		elseif event == "PLAYER_REGEN_ENABLED" then
			-- Out of combat: nobody is attacking you any more.
			lastActivity = -math.huge
			if session and not session.sim then
				finish(STOPPED)
			end
			endPaused(STOPPED)
			stopWatchingIfIdle()
		elseif event == "PLAYER_DEAD" then
			ns.OnDeath()
		elseif event == "CHAT_MSG_TEXT_EMOTE" then
			ns.OnTextEmote((select(12, ...)))
		end
	end)
end)
