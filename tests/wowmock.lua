-- A fake WoW Forever client: just enough API to load Hall of Lame from its TOC
-- and drive it with events. Run the tests from the repo root.
local M = {}

-- A stand-in for the client's secret values.
M.SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
M.ME = "Player-1-PLAYER"

local function tocFiles(root)
	local files = {}
	for line in io.lines(root .. "/HallOfLame.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:find("^#") then files[#files + 1] = (line:gsub("\\", "/")) end
	end
	return files
end

function M.install(root, savedDB)
	local W = {
		time = 1000,
		emotes = {}, -- { token, target, moveError }
		printed = {},
		timers = {},
		level = 30,
		faction = "Alliance",
		instance = { false, "none" },
		dead = false,
		moving = false,
		inCombat = false,
		lockdown = false,
		units = {}, -- [token] = { guid, name, level, faction, player, combat, target, dead }
		nameplates = {}, -- unit tokens
		noMoveEmotes = {}, -- [token] = true: refused while moving
		frames = {},
		settings = {},
		buttons = {},
		openedCategory = nil,
		epoch = os.time({ year = 2026, month = 12, day = 6, hour = 12 }),
		zone = "Hillsbrad Foothills",
		realm = "Skyborne",
		flashes = {},
		sounds = 0,
		tooltipLines = {},
	}
	W.me = { guid = M.ME, name = "Aldric", player = true }

	-- Resolves a unit token, including compound ones like nameplate3target.
	local function resolve(token)
		if token == nil then return nil end
		if token == "player" then
			W.me.level, W.me.faction, W.me.combat, W.me.dead = W.level, W.faction, W.inCombat, W.dead
			return W.me
		end
		if W.units[token] then return W.units[token] end
		local base = token:match("^(.+)target$")
		if base then
			local u = resolve(base)
			if u and u.target then return resolve(u.target) end
		end
	end
	W.resolve = resolve
	local function field(token, key)
		local u = resolve(token)
		return u and u[key]
	end

	_G.issecretvalue = function(v) return v == M.SECRET end
	_G.GetTime = function() return W.time end
	_G.GetBuildInfo = function() return "1.60.1", "99999", "Nov 1 2026", 16001 end
	_G.C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
	_G.UnitGUID = function(unit) return field(unit, "guid") end
	_G.UnitName = function(unit)
		local u = resolve(unit)
		if u then return u.name, u.realm end
	end
	_G.UnitRace = function(unit) return field(unit, "race") end
	_G.GetRealmName = function() return W.realm end
	_G.GetRealZoneText = function() return W.zone end
	_G.time = function() return W.epoch + math.floor(W.time - 1000) end
	_G.date = os.date
	_G.UnitExists = function(unit) return resolve(unit) ~= nil end
	_G.UnitIsPlayer = function(unit) return field(unit, "player") == true end
	_G.UnitIsDeadOrGhost = function(unit) return field(unit, "dead") == true end
	_G.UnitLevel = function(unit) return field(unit, "level") end
	_G.UnitClass = function(unit)
		local class = field(unit, "class")
		if class then return class, class end
	end
	_G.UnitCastingInfo = function(unit)
		if field(unit, "casting") then return "Frostbolt" end
	end
	_G.UnitChannelInfo = function() end
	_G.UnitFactionGroup = function(unit) return field(unit, "faction") end
	_G.UnitAffectingCombat = function(unit)
		local u = resolve(unit)
		if not u then return false end
		return u.combat
	end
	_G.UnitIsUnit = function(a, b)
		if W.secretUnitIsUnit then return M.SECRET end
		local ua, ub = resolve(a), resolve(b)
		return ua ~= nil and ua == ub
	end
	W.plateFrames = {}
	local function plate(token)
		W.plateFrames[token] = W.plateFrames[token] or { namePlateUnitToken = token }
		return W.plateFrames[token]
	end
	_G.C_NamePlate = {
		GetNamePlates = function()
			local plates = {}
			for i, token in ipairs(W.nameplates) do plates[i] = plate(token) end
			return plates
		end,
		GetNamePlateForUnit = function(token)
			for _, t in ipairs(W.nameplates) do
				if t == token then return plate(token) end
			end
		end,
	}
	_G.RaidWarningFrame = {}
	_G.RaidNotice_AddMessage = function(_, text) W.flashes[#W.flashes + 1] = text end
	_G.SOUNDKIT = { RAID_WARNING = 8959 }
	_G.PlaySound = function() W.sounds = W.sounds + 1 end
	_G.Enum = { TooltipDataType = { Unit = 2 } }
	_G.TooltipDataProcessor = {
		AddTooltipPostCall = function(_, fn) W.tooltipHook = fn end,
	}
	_G.IsInInstance = function() return W.instance[1], W.instance[2] end
	_G.C_ChatInfo = {
		PerformEmote = function(token, target, suppressMoveError)
			local refused = W.moving and W.noMoveEmotes[token]
			W.emotes[#W.emotes + 1] = { token, target, suppressMoveError, shown = not refused }
			if not refused and not W.silentEmotes then
				W.fire("CHAT_MSG_TEXT_EMOTE", "You emote.", "Aldric", "", "", "", "", 0, 0, "", 0, 0, M.ME)
			end
			return false -- like the real client: not to be trusted
		end,
		InChatMessagingLockdown = function() return W.lockdown end,
	}
	_G.IsPlayerMoving = function() return W.moving end
	_G.C_Timer = { After = function(delay, fn) W.timers[#W.timers + 1] = { at = W.time + delay, fn = fn } end }
	_G.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
		W.printed[#W.printed + 1] = table.concat(parts, " ")
	end
	_G.GameTooltip = setmetatable({
		GetUnit = function() return W.tooltipUnit and W.resolve(W.tooltipUnit) and W.resolve(W.tooltipUnit).name, W.tooltipUnit end,
		AddLine = function(_, text) W.tooltipLines[#W.tooltipLines + 1] = text end,
	}, { __index = function() return function() end end })
	_G.SlashCmdList = {}
	_G.UIParent = {}
	local function region()
		return setmetatable({}, { __index = function(t, k)
			if k == "SetText" then return function(self, text) self.text = text end end
			return function() end
		end })
	end
	_G.TargetFrame = { name = "TargetFrame" }
	_G.CreateFrame = function(_, _, parent)
		local f = { events = {}, scripts = {}, shown = true, parent = parent }
		function f:SetSize() end
		function f:SetPoint() end
		function f:CreateTexture() return region() end
		function f:CreateFontString() return region() end
		function f:RegisterEvent(e) self.events[e] = true end
		function f:RegisterUnitEvent(e) self.events[e] = true end
		function f:UnregisterEvent(e) self.events[e] = nil end
		function f:SetScript(name, fn)
			self.scripts[name] = fn
			if name == "OnEvent" then self.onEvent = fn end
		end
		function f:Show() self.shown = true end
		function f:Hide() self.shown = false end
		function f:IsShown() return self.shown end
		W.frames[#W.frames + 1] = f
		return f
	end

	-- Native settings panel stubs.
	local currentCategory
	local function initializer() return { SetParentInitializer = function(self, parent) self.parent = parent end } end
	_G.Settings = {
		VarType = { Boolean = "boolean", String = "string", Number = "number" },
		RegisterVerticalLayoutCategory = function(name)
			currentCategory = { name = name, GetID = function() return name end }
			return currentCategory, { AddInitializer = function(_, init) W.buttons[#W.buttons + 1] = init end }
		end,
		RegisterAddOnSetting = function(_, variable, key, tbl, varType, name, default)
			local setting = { key = key, variable = variable }
			function setting:SetValue(v) tbl[key] = v end
			W.settings[key] = { setting = setting, kind = varType, name = name, default = default }
			return setting
		end,
		SetOnValueChangedCallback = function() end,
		CreateCheckbox = initializer,
		CreateSlider = function(_, setting, options)
			W.sliders = W.sliders or {}
			W.sliders[#W.sliders + 1] = { key = setting.key, min = options.min, step = options.step, format = options.format }
			return initializer()
		end,
		CreateSliderOptions = function(min, max, step)
			return { min = min, max = max, step = step, SetLabelFormatter = function(self, _, fn) self.format = fn end }
		end,
		RegisterAddOnCategory = function(category) W.registeredCategory = category end,
		OpenToCategory = function(id) W.openedCategory = id end,
	}
	_G.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
	_G.CreateSettingsListSectionHeaderInitializer = function(text) return { header = text } end
	_G.CreateSettingsButtonInitializer = function(name, text, onClick) return { button = name, onClick = onClick } end

	function W.fire(event, ...)
		for _, f in ipairs(W.frames) do
			if f.events[event] and f.onEvent then f.onEvent(f, event, ...) end
		end
	end
	-- Moves time forward in 0.05s frames, running timers and OnUpdate.
	function W.advance(seconds)
		local target = W.time + seconds
		while W.time < target - 1e-9 do
			local dt = math.min(0.05, target - W.time)
			W.time = W.time + dt
			local due = {}
			for i = #W.timers, 1, -1 do
				if W.timers[i].at <= W.time then table.insert(due, 1, table.remove(W.timers, i)) end
			end
			for _, t in ipairs(due) do t.fn() end
			for _, f in ipairs(W.frames) do
				if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end
			end
		end
	end
	-- An enemy hits you.
	function W.hit(action)
		W.inCombat = true
		W.fire("UNIT_COMBAT", "player", action or "WOUND", "", 100, 1)
	end
	function W.enterCombat()
		W.inCombat = true
		W.fire("PLAYER_REGEN_DISABLED")
	end
	function W.leaveCombat()
		W.inCombat = false
		W.fire("PLAYER_REGEN_ENABLED")
	end
	function W.clear() W.emotes, W.printed, W.flashes = {}, {}, {} end
	function W.slash(msg) SlashCmdList.HALLOFLAME(msg) end
	-- You die / come back.
	function W.die()
		W.dead = true
		W.fire("PLAYER_DEAD")
	end
	function W.res()
		W.dead = false
		W.inCombat = false
		W.fire("PLAYER_REGEN_ENABLED")
	end
	function W.watching()
		for _, f in ipairs(W.frames) do
			if f.scripts.OnUpdate then return f.shown end
		end
	end

	_G.HallOfLameDB = savedDB
	local ns = {}
	for _, file in ipairs(tocFiles(root)) do
		assert(loadfile(root .. "/" .. file))("HallOfLame", ns)
	end
	W.ns = ns
	W.fire("ADDON_LOADED", "HallOfLame")
	W.fire("PLAYER_LOGIN")
	return W
end

return M
