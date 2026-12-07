-- Marking the people on your ledger: an icon over their heads, a badge on
-- the target frame, their record in the tooltip, and an alert when they show
-- up. Everything here is your own frames parented to Blizzard's, which addons
-- are allowed to do; a nameplate the client won't hand over just goes
-- unmarked.
local _, ns = ...

local known = function(value) return ns.Known(value) end

local ICON = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
-- Ganker, Camper, Griefer, Nemesis: paler to deeper red.
local RANK_COLORS = {
	{ 1, 0.65, 0.65 },
	{ 1, 0.35, 0.2 },
	{ 1, 0.13, 0.13 },
	{ 0.75, 0, 0 },
}

-- The ledger entry for a unit, if they're on it.
local function entryFor(unit)
	if not known(UnitExists(unit)) or not known(UnitIsPlayer(unit)) then return nil end
	return ns.FindEntry(ns.UnitInfo(unit))
end

local function markLabel(entry)
	local rank, name = ns.Rank(entry)
	return rank, ns.BountyOpen(entry) and (name .. " · Bounty") or name
end

local function newMark(parent, size)
	local ok, mark = pcall(CreateFrame, "Frame", nil, parent)
	if not ok or not mark then return nil end
	mark:SetSize(size, size)
	mark.icon = mark:CreateTexture(nil, "OVERLAY")
	mark.icon:SetAllPoints()
	mark.icon:SetTexture(ICON)
	mark.label = mark:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	mark.label:SetPoint("BOTTOM", mark, "TOP", 0, 1)
	mark.label:SetTextColor(1, 0.13, 0.13)
	mark:Hide()
	return mark
end

local function paint(mark, entry)
	if not mark then return end
	if not entry then
		mark:Hide()
		return
	end
	local rank, label = markLabel(entry)
	local c = RANK_COLORS[rank]
	mark.icon:SetVertexColor(c[1], c[2], c[3])
	mark.label:SetText(label)
	mark:Show()
end

----------------------------------------------------------------------
-- Nameplates
----------------------------------------------------------------------

local plates = {} -- [unit token] = plate frame

local function plateFor(unit)
	if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then return nil end
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	if ok then return plate end
end

local function markPlate(unit)
	local plate = plateFor(unit)
	if not plate then return end
	plates[unit] = plate
	local on = ns.db.enabled and ns.db.nameplates
	local entry = on and entryFor(unit)
	if entry and not plate.HallOfLameMark then
		plate.HallOfLameMark = newMark(plate, 22)
		if plate.HallOfLameMark then plate.HallOfLameMark:SetPoint("BOTTOM", plate, "TOP", 0, 6) end
	end
	paint(plate.HallOfLameMark, entry)
end

local function unmarkPlate(unit)
	local plate = plates[unit] or plateFor(unit)
	plates[unit] = nil
	if plate and plate.HallOfLameMark then plate.HallOfLameMark:Hide() end
end

----------------------------------------------------------------------
-- Target frame
----------------------------------------------------------------------

local badge

local function markTarget()
	if not TargetFrame then return end
	local on = ns.db.enabled and ns.db.targetFrame
	local entry = on and entryFor("target")
	if entry and not badge then
		badge = newMark(TargetFrame, 26)
		if badge then badge:SetPoint("BOTTOMLEFT", TargetFrame, "TOPLEFT", 12, -14) end
	end
	paint(badge, entry)
end

----------------------------------------------------------------------
-- Tooltip
----------------------------------------------------------------------

local function addTooltipLines(tooltip)
	if not ns.db or not ns.db.enabled or not ns.db.tooltip then return end
	local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
	if not ok or not known(unit) then return end
	local entry = entryFor(unit)
	if not entry then return end
	local _, rank = ns.Rank(entry)
	local camps = #ns.Camps(entry)
	local text = ("Hall of Lame: %s, %s"):format(rank, ns.Plural(entry.total, "kill"))
	if camps > 0 then text = text .. ", " .. ns.Plural(camps, "camp") end
	tooltip:AddLine(text, 1, 0.13, 0.13)
	if ns.BountyOpen(entry) then tooltip:AddLine("Bounty open", 1, 0.13, 0.13) end
	tooltip:Show()
end

local function hookTooltip()
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
			if tooltip == GameTooltip then addTooltipLines(tooltip) end
		end)
	elseif GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipSetUnit", addTooltipLines)
	end
end

----------------------------------------------------------------------
-- Keeping it current
----------------------------------------------------------------------

-- Redraw every mark: after a kill, a revenge, a forgive or an options change.
function ns.RefreshMarks()
	if C_NamePlate and C_NamePlate.GetNamePlates then
		for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
			local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
			if unit then markPlate(unit) end
		end
	end
	for unit in pairs(plates) do
		if not plateFor(unit) then unmarkPlate(unit) end
	end
	markTarget()
end

local function sighted(unit)
	if not known(UnitExists(unit)) or not known(UnitIsPlayer(unit)) then return end
	local info = ns.UnitInfo(unit)
	if ns.FindEntry(info) then ns.Sighted(info, info.level) end
end

ns.OnLogin(function()
	hookTooltip()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	frame:RegisterEvent("PLAYER_TARGET_CHANGED")
	frame:SetScript("OnEvent", function(_, event, unit)
		if event == "NAME_PLATE_UNIT_ADDED" then
			markPlate(unit)
			sighted(unit)
		elseif event == "NAME_PLATE_UNIT_REMOVED" then
			unmarkPlate(unit)
		elseif event == "PLAYER_TARGET_CHANGED" then
			markTarget()
			sighted("target")
		end
	end)
end)
