-- Options under Esc > Options > AddOns > Skill Issue, built from Blizzard's
-- native settings controls so it is searchable and has a Defaults button.
local _, ns = ...

local category, layout
local settings = {}

local function register(key, varType, name, onChange)
	local variable = "SkillIssue_" .. key
	local setting = Settings.RegisterAddOnSetting(category, variable, key, ns.db, varType, name, ns.DEFAULTS[key])
	if onChange then
		Settings.SetOnValueChangedCallback(variable, onChange)
	end
	settings[key] = setting
	return setting
end

-- Changes an option through its registered setting, so the panel stays in sync.
function ns.SetOption(key, value)
	local setting = settings[key]
	if setting and setting.SetValue then
		setting:SetValue(value)
	else
		ns.db[key] = value
	end
end

-- Grays a control out while its parent checkbox is off.
local function dependsOn(initializer, parent, parentKey)
	if parent and initializer and initializer.SetParentInitializer then
		initializer:SetParentInitializer(parent, function() return ns.db[parentKey] end)
	end
	return initializer
end

local function checkbox(key, name, tooltip, parent, parentKey)
	local setting = register(key, Settings.VarType.Boolean, name)
	return dependsOn(Settings.CreateCheckbox(category, setting, tooltip), parent, parentKey)
end

local function slider(key, name, min, max, step, formatter, tooltip, parent, parentKey)
	local setting = register(key, Settings.VarType.Number, name)
	local options = Settings.CreateSliderOptions(min, max, step)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter)
	return dependsOn(Settings.CreateSlider(category, setting, options, tooltip), parent, parentKey)
end

local function header(text)
	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
end

local function button(name, text, onClick, tooltip)
	layout:AddInitializer(CreateSettingsButtonInitializer(name, text, onClick, tooltip, true))
end

function ns.FormatGap(value)
	if value >= 10 then return "10+ (skull)" end
	return ("%d+"):format(value)
end

ns.OnLoad(function()
	category, layout = Settings.RegisterVerticalLayoutCategory("Skill Issue")
	layout = layout or SettingsPanel:GetLayout(category)

	header("Applause")

	local enabled = checkbox("enabled", "Applaud skulls who attack you",
		"When an enemy player who shows as a skull to you (10 or more levels above you) attacks you, emote at them until they stop or you die.")
	slider("levelGap", "Levels above you", 1, 10, 1, ns.FormatGap,
		"How much higher than you an attacker has to be. WoW shows a skull at 10 or more, which is the default. Lower it to also applaud smaller gaps.",
		enabled, "enabled")
	slider("interval", "Seconds between emotes", 0.25, 10, 0.25, function(value) return ("%gs"):format(value) end,
		"How fast the applause goes. 0.25s, the default, is as fast as it gets: spam. Each emote also waits for the last one to show in chat.",
		enabled, "enabled")
	slider("grace", "Stop after no hits for", 2, 15, 1, function(value) return ("%ds"):format(value) end,
		"An attacker who still has you targeted but hasn't swung at you for this long has stopped attacking. Switching targets or leaving combat stops it right away.",
		enabled, "enabled")
	checkbox("aim", "Aim the emotes at the attacker",
		"\"Aldric claps excitedly for Gorgrom.\" Off: untargeted emotes, like \"Aldric claps excitedly.\"",
		enabled, "enabled")
	checkbox("announce", "Tell me when it starts and stops",
		"Print a line in your chat window when a skull starts attacking you and when it ends, with the emote count. Only you see it.",
		enabled, "enabled")

	header("Emotes")

	for _, e in ipairs(ns.EMOTES) do
		checkbox(e.key, e.command, e.tooltip .. " Never played twice in a row while another emote is on.",
			enabled, "enabled")
	end

	header("Where")

	checkbox("world", "World PvP", "Applaud outside instances.", enabled, "enabled")
	checkbox("battlegrounds", "Battlegrounds", "Applaud in battlegrounds.", enabled, "enabled")
	checkbox("arenas", "Arenas", "Applaud in arenas.", enabled, "enabled")

	header("Try it")

	button("Preview", "Preview", function() ns.Preview() end,
		"Print the emotes a skull would get, in your chat window. Only you see it.")
	button("One emote at your target", "Test", function() ns.Test() end,
		"Play one real emote at your target. Everyone nearby sees it.")
	button("Simulate a gank", "Simulate", function() ns.Simulate() end,
		"Run the real thing at your target for 8 seconds, as if they were a skull attacking you. Everyone nearby sees it. /skill stop ends it early.")

	header("Hall of fame")

	button("Your gankers", "Show", function() ns.PrintStats() end,
		"Print the skulls who've attacked you most on this character.")
	button("Forget gankers", "Reset", function()
		ns.db.gankers = {}
		ns.Print("Gankers forgotten for this character.")
	end, "Clear the hall of fame.")

	Settings.RegisterAddOnCategory(category)
end)

function ns.OpenOptions()
	if category then
		Settings.OpenToCategory(category:GetID())
	end
end
