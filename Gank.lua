-- Spotting a skull that's attacking you, and applauding them.
--
-- Forever's client is Midnight-derived: the combat log is restricted for
-- addons, so it can't say who hit you. Instead, while you're in combat,
-- Skill Issue looks at every enemy it can see (target, soft target, focus,
-- mouseover, nameplates, arena and party targets) for an opposite-faction
-- player who shows as a skull, has you targeted and is in combat. It's on
-- or off: the scan runs every 0.05s, and the moment they retarget, leave
-- combat or die, or you die, the emotes stop. To start, something has to
-- have hit you (UNIT_COMBAT on the player) since you entered combat, so a
-- skull who merely looks at you mid-fight doesn't set it off.
--
-- The emotes are built-in ones (/clap and friends), which both factions see.
-- Some emotes animate your character and WoW refuses those while you move.
-- Skill Issue watches its own emotes show in chat; one that doesn't show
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

local function now()
	return GetTime()
end

local playerGUID
local session -- { id, name, level, unit, started, shown, sim, untilTime }
local lastHit = -math.huge
local hitsSeen = false -- UNIT_COMBAT has fired for you this session.
local hitThisCombat = false -- Something has hit you since you entered combat.
local nextEmote = 0
local lastToken
local pending -- { token, at, moving }
local moveFails = {} -- [token] = refusals while moving
local lastScan = "not scanned yet"
local lastFought = {} -- [id] = when their last session ended, so one fight counts once
local REFIGHT = 60 -- Seconds apart two attacks by the same player count as two fights.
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

function ns.ZoneAllowed()
	local zone = ns.ZoneType()
	if zone == "battleground" then return ns.db.battlegrounds end
	if zone == "arena" then return ns.db.arenas end
	if zone == "world" then return ns.db.world end
	return false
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

local BASE_UNITS = {
	"target", "softenemy", "focus", "mouseover",
	"arena1", "arena2", "arena3", "arena4", "arena5",
	"party1target", "party2target", "party3target", "party4target",
}

local function candidateUnits()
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
	for _, unit in ipairs(candidateUnits()) do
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
	if not done.sim then lastFought[done.id] = now() end
	ns.Debug("Session over: " .. tostring(message))
	if done.sim then
		ns.Print(("Simulation over: %s."):format(plural(done.shown, "emote")))
	elseif ns.db.announce and message then
		ns.Print(message:format(done.name or "The skull", plural(done.shown, "emote")))
	end
end

local function begin(attacker)
	session = {
		id = attacker.id, name = attacker.name, level = attacker.level, unit = attacker.unit,
		started = now(), shown = 0,
	}
	nextEmote = now()
	local name = attacker.name or "A skull"
	local fought = lastFought[attacker.id]
	if attacker.name and not (fought and now() - fought < REFIGHT) then
		ns.db.gankers[attacker.name] = (ns.db.gankers[attacker.name] or 0) + 1
	end
	ns.Debug(("Skull attacking you: %s via %s."):format(name, attacker.unit))
	if ns.db.announce then
		ns.Print(("|cffff8080%s|r is a skull to you and is attacking you. Applause commencing."):format(name))
	end
end

-- Stops whatever is running. message (optional) is printed with the
-- attacker's name and the emote count.
function ns.Stop(message)
	finish(message)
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

	if session and session.sim then
		if t >= session.untilTime or not known(UnitExists(session.unit)) then
			finish()
			stopWatchingIfIdle()
			return
		end
	else
		local reason
		if not ns.db.enabled then
			reason = "%s is off the hook. You turned Skill Issue off."
		elseif known(UnitIsDeadOrGhost("player")) then
			reason = "You died. %s got %s for their trouble."
		elseif not ns.ZoneAllowed() then
			reason = "%s is safe here: Skill Issue is off for this kind of zone."
		end
		if reason then
			finish(reason)
			stopWatchingIfIdle()
			return
		end
		-- No UNIT_COMBAT yet this session (it may not fire on this client):
		-- being in combat stands in for being hit.
		local hit
		if hitsSeen then
			hit = hitThisCombat
		else
			hit = known(UnitAffectingCombat("player")) and true or false
		end
		local attacker = hit and ns.FindAttacker()
		if not hit then lastScan = "nothing has hit you this fight" end
		if not attacker then
			finish("%s stopped attacking you. They got %s.")
			stopWatchingIfIdle()
			return
		end
		if session and session.id ~= attacker.id then
			finish("%s stopped attacking you. They got %s.")
		end
		if not session then begin(attacker) end
		session.unit = attacker.unit
	end

	if t < nextEmote or pending then return end
	if ns.InChatLockdown() then
		ns.Debug("Chat is locked down for addons; holding the applause.")
		nextEmote = t + 1
		return
	end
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
	hitThisCombat = true
	lastHit = now()
	if ns.db.enabled then
		watch()
		if not session then ns.Tick() end
	end
end

function ns.OnDeath()
	hitThisCombat = false
	if session and not session.sim then
		finish("You died. %s got %s for their trouble.")
	end
	stopWatchingIfIdle()
end

----------------------------------------------------------------------
-- Preview, test and simulate
----------------------------------------------------------------------

function ns.Preview()
	local list, last = {}, lastToken
	for i = 1, 8 do
		local token = ns.Pick(last, false)
		if not token then
			ns.Print("Every emote is turned off, so a skull would get nothing.")
			return
		end
		list[i] = ns.CommandFor(token)
		last = token
	end
	ns.Print(("A skull attacking you would get, every %gs: %s ..."):format(ns.db.interval, table.concat(list, ", ")))
end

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
	ns.Print(("Simulating: %s ganks you for %ds. /skill stop to end it."):format(name, seconds))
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
		("hits seen=%s hit this fight=%s last hit=%s"):format(tostring(hitsSeen), tostring(hitThisCombat),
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
			hitThisCombat = false
			if session and not session.sim then
				finish("%s stopped attacking you. They got %s.")
			end
			stopWatchingIfIdle()
		elseif event == "PLAYER_DEAD" then
			ns.OnDeath()
		elseif event == "CHAT_MSG_TEXT_EMOTE" then
			ns.OnTextEmote((select(12, ...)))
		end
	end)
end)
