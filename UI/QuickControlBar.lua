local ADDON_NAME, ZSBT = ...
local L = ZSBT.L

ZSBT.UI = ZSBT.UI or {}
ZSBT.UI.QuickControlBar = ZSBT.UI.QuickControlBar or {}
local QuickBar = ZSBT.UI.QuickControlBar

-- Shell chrome palette — mirrors ConfigShell's COL table so the bar
-- reads as part of the same UI.
local COL = {
	bg      = { 0.055, 0.065, 0.085, 0.97 },
	sidebar = { 0.075, 0.09, 0.115, 1.0 },
	track   = { 0.16, 0.19, 0.24, 1.0 },
	accent  = { 1.00, 0.82, 0.00, 1.0 },
	text    = { 0.92, 0.93, 0.95, 1.0 },
	border  = { 0.35, 0.55, 0.35, 0.9 },
}

local function setFlat(f, color, border)
	f:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		tile = true, tileSize = 8, edgeSize = 1,
		insets = { left = 1, right = 1, top = 1, bottom = 1 },
	})
	f:SetBackdropColor(color[1], color[2], color[3], color[4] or 1)
	if border then
		f:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
	end
end

local BTN_GAP = 4

-- Bar width hugs its content — class names vary too much for a fixed
-- size. Pure arithmetic over recorded button widths: font metrics and
-- GetLeft/GetRight can return secret numbers under addon taint, so no
-- layout reads happen here at all.
local function fitBarWidth()
	local f = QuickBar._frame
	if not f then return end
	local w = 8 + (QuickBar._labelW or 30) + 8
	for i, b in ipairs(QuickBar._buttons or {}) do
		if i > 1 then w = w + BTN_GAP end
		w = w + (b._w or 80)
	end
	f:SetWidth(w + 8)
end

-- Shell-styled push button: flat bg + 1px border, gold hover edge.
-- Width fits the label (class names vary too much for a fixed size).
local function makeShellButton(parent, h)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	setFlat(b, COL.sidebar, COL.track)
	b:SetHeight(h)
	local t = b:CreateFontString(nil, "OVERLAY")
	t:SetFont(GameFontNormal:GetFont())
	t:SetTextColor(COL.text[1], COL.text[2], COL.text[3], COL.text[4])
	t:SetPoint("CENTER", 0, 0)
	b:SetFontString(t)
	local rawSetText = b.SetText
	function b:SetText(s)
		rawSetText(self, s)
		local okW, tw = pcall(t.GetStringWidth, t)
		if not okW or type(tw) ~= "number"
			or (ZSBT.IsSafeNumber ~= nil and not ZSBT.IsSafeNumber(tw)) then
			tw = 48 -- metric unreadable (secret): plain fallback width
		end
		b._w = math.max(44, math.ceil(tw) + 18)
		self:SetWidth(b._w)
		fitBarWidth()
	end
	b:HookScript("OnEnter", function(self) setFlat(self, COL.track, COL.accent) end)
	b:HookScript("OnLeave", function(self) setFlat(self, COL.sidebar, COL.track) end)
	return b
end

-- Some clients report all-caps class names (DEMON HUNTER): title-case
-- each uppercase run. Mixed-case names pass through untouched.
local function classDisplayName(name)
	if type(name) ~= "string" or name:find("%l") then return name end
	return (name:gsub("%u+", function(run)
		return run:sub(1, 1) .. run:sub(2):lower()
	end))
end

local function notifyConfig()
	local reg = LibStub and LibStub("AceConfigRegistry-3.0", true)
	if reg and reg.NotifyChange then
		reg:NotifyChange("ZSBT")
	end
end

local function getGeneral()
	return ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general or nil
end

local function isEnabled()
	local g = getGeneral()
	return g and g.quickControlBarEnabled == true
end

local function ensurePositionDefaults(g)
	g.quickControlBarPos = g.quickControlBarPos or {}
	if type(g.quickControlBarPos.x) ~= "number" then g.quickControlBarPos.x = 0 end
	if type(g.quickControlBarPos.y) ~= "number" then g.quickControlBarPos.y = 220 end
end

local function applyPosition(frame)
	local g = getGeneral()
	if not g or not frame then return end
	ensurePositionDefaults(g)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER", g.quickControlBarPos.x, g.quickControlBarPos.y)
end

local function savePosition(frame)
	local g = getGeneral()
	if not g or not frame then return end
	ensurePositionDefaults(g)

	local centerX = UIParent:GetWidth() / 2
	local centerY = UIParent:GetHeight() / 2
	local frameX = frame:GetLeft() + (frame:GetWidth() / 2)
	local frameY = frame:GetBottom() + (frame:GetHeight() / 2)
	local x = math.floor(frameX - centerX + 0.5)
	local y = math.floor(frameY - centerY + 0.5)
	g.quickControlBarPos.x = x
	g.quickControlBarPos.y = y
end

local function refreshActiveDropDown()
	if not QuickBar or not QuickBar._dropDown then return end
	if UIDropDownMenu_Refresh then
		pcall(UIDropDownMenu_Refresh, QuickBar._dropDown, nil, 1)
	end
	if UIDropDownMenu_RefreshAll then
		pcall(UIDropDownMenu_RefreshAll, QuickBar._dropDown)
	end
end

local function getDeadFeedMode()
	local g = getGeneral()
	return (g and g.deadFeedMode) or "strict"
end

local function setDeadFeedMode(mode)
	local g = getGeneral()
	if not g then return end
	g.deadFeedMode = mode
	notifyConfig()
	refreshActiveDropDown()
end

-- Outgoing accuracy menu: one exclusive dead-feed mode plus the
-- surviving display toggles, sectioned by what each layer controls.
local function buildOutgoingMenu()
	local items = {
		{ text = L["Outgoing Accuracy"], isTitle = true },
		{ text = L["FALLBACK — ONLY IF FEED STOPS"], isTitle = true, notCheckable = true },
		{
			text = L["Strict — proven hits only"],
			checked = function() return getDeadFeedMode() == "strict" end,
			func = function() setDeadFeedMode("strict") end,
			tooltipTitle = L["Strict"],
			tooltipText = L["If the combat-log feed stops or starves, only hits that can still be proven yours display. Safest, but your numbers may go quiet."],
			tooltipOnButton = true,
			keepShownOnClick = true,
		},
		{
			text = L["Relaxed — unproven hits too"],
			checked = function() return getDeadFeedMode() == "relaxed" end,
			func = function() setDeadFeedMode("relaxed") end,
			tooltipTitle = L["Relaxed"],
			tooltipText = L["Unproven hits keep flowing when the feed is dead. A group member's damage on your target may rarely appear as yours."],
			tooltipOnButton = true,
			keepShownOnClick = true,
		},
		{
			text = L["Damage Meter — aggregate totals (default)"],
			checked = function() return getDeadFeedMode() == "meter" end,
			func = function() setDeadFeedMode("meter") end,
			tooltipTitle = L["Damage Meter"],
			tooltipText = L["Substitutes Blizzard's running damage totals while the feed is dead. Fewer per-hit details, no crit flags, but your numbers never go silent."],
			tooltipOnButton = true,
			keepShownOnClick = true,
		},
	}
	-- Way back: shown only while the fallback is off its default.
	if getDeadFeedMode() ~= ZSBT._defaultDeadFeedMode() then
		items[#items + 1] = {
			text = L["Reset to Default"],
			notCheckable = true,
			func = function() setDeadFeedMode(ZSBT._defaultDeadFeedMode()) end,
			tooltipTitle = L["Reset to Default"],
			tooltipText = L["Restore the Damage Meter fallback. Normal proven mode is automatic either way — this only matters while the feed is dead."],
			tooltipOnButton = true,
			keepShownOnClick = true,
		}
	end
	items[#items + 1] = { text = L["VISIBILITY"], isTitle = true, notCheckable = true }
	items[#items + 1] = {
			text = L["Proven hits without proof line"],
			isNotRadio = true,
			checked = function()
				local d = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.outgoing and ZSBT.db.profile.outgoing.damage
				return d ~= nil and d.provenNoLine == true
			end,
			func = function()
				local dmg = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.outgoing and ZSBT.db.profile.outgoing.damage
				if dmg then
					dmg.provenNoLine = not (dmg.provenNoLine == true)
					notifyConfig()
					refreshActiveDropDown()
				end
			end,
			tooltipTitle = L["Show Proven Hits Without Lines (Experimental)"],
			tooltipText = L["Hits proven by your own casts or swings display even when their proof line never arrives. Restores outgoing visibility in raids where the feed starves; a co-attacker's hit that steals a cast record can also display."],
			tooltipOnButton = true,
			keepShownOnClick = true,
	}
	-- Class-module pet naming: only for pet classes whose module
	-- declares the toggle.
	if ZSBT.ClassDB and ZSBT.ClassDB.SupportsToggle
		and ZSBT.ClassDB.SupportsToggle("namePetMelee") then
		items[#items + 1] = {
			text = L["Pet melee shows as \"Auto Attack\""],
			isNotRadio = true,
			checked = function()
				return ZSBT.ClassDB and ZSBT.ClassDB.ToggleEffective
					and ZSBT.ClassDB.ToggleEffective("namePetMelee") == true
			end,
			func = function()
				local prof = ZSBT.db and ZSBT.db.profile
				if prof then
					prof.classModule = prof.classModule or {}
					prof.classModule.namePetMelee = not ZSBT.ClassDB.ToggleEffective("namePetMelee")
					notifyConfig()
					refreshActiveDropDown()
				end
			end,
			tooltipTitle = L["Show Pet Melee Hits as \"Auto Attack\""],
			tooltipText = L["Your pet's physical hits display as \"Auto Attack\" instead of a generic number. Only applies when the combat log already proved the hit came from your pet."],
			tooltipOnButton = true,
			keepShownOnClick = true,
		}
	end
	return items
end

-- Module-declared toggles only (mod.toggles): a class never sees an
-- option its module doesn't support.
local CLASS_MENU_TOGGLES = {
	{ key = "resolveGuardians", text = L["Name Guardian Spells"],
		get = function(cm) return cm.resolveGuardians ~= false end,
		flip = function(cm) return not (cm.resolveGuardians ~= false) end },
}

local function buildClassMenu()
	local prof = ZSBT.db and ZSBT.db.profile or {}
	local items = {}
	for _, def in ipairs(CLASS_MENU_TOGGLES) do
		if ZSBT.ClassDB and ZSBT.ClassDB.SupportsToggle
			and ZSBT.ClassDB.SupportsToggle(def.key) then
			items[#items + 1] = {
				text = def.text,
				isNotRadio = true,
				checked = function()
					local c = prof.classModule or {}
					return def.get(c)
				end,
				func = function()
					prof.classModule = prof.classModule or {}
					prof.classModule[def.key] = def.flip(prof.classModule)
					notifyConfig()
					refreshActiveDropDown()
				end,
				keepShownOnClick = true,
			}
		end
	end
	-- Always offer a way into the class page: modules with no toggles
	-- (warrior) still have knowledge + spell teaching there.
	items[#items + 1] = {
		text = L["Open Class Module"],
		isNotRadio = true,
		func = function()
			local shell = ZSBT.ConfigShell
			if shell and shell.Open then
				shell:Open()
				if shell.ShowPage then shell:ShowPage("class") end
			end
		end,
	}
	return items
end

local function showMenu(anchor, which)
	if not anchor or not which then return end
	if not QuickBar._dropDown then return end
	QuickBar._activeMenu = which
	if ToggleDropDownMenu then
		ToggleDropDownMenu(1, nil, QuickBar._dropDown, anchor, 0, 0)
	end
end

local function updateUnlockButtonText()
	if not QuickBar._btnUnlock then return end
	if ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() then
		QuickBar._btnUnlock:SetText(L["Lock"])
	else
		QuickBar._btnUnlock:SetText(L["Unlock"])
	end
	fitBarWidth()
end

function QuickBar:ResetPosition()
	local g = getGeneral()
	if not g then return end
	ensurePositionDefaults(g)
	g.quickControlBarPos.x = 0
	g.quickControlBarPos.y = 220
	if self._frame then
		applyPosition(self._frame)
	end
end

function QuickBar:RefreshVisibility()
	if not self._frame then return end
	if isEnabled() then
		self._frame:Show()
	else
		self._frame:Hide()
	end
end

function QuickBar:Init()
	if self._frame then
		self:RefreshVisibility()
		updateUnlockButtonText()
		return
	end

	self._dropDown = CreateFrame("Frame", "ZSBT_QuickControlBarMenu", UIParent, "UIDropDownMenuTemplate")
	UIDropDownMenu_Initialize(self._dropDown, function(_, level)
		if level ~= 1 then return end
		local which = QuickBar._activeMenu
		local menu = nil
		if which == "outgoing" then
			menu = buildOutgoingMenu()
		elseif which == "class" then
			menu = buildClassMenu()
		end
		if type(menu) ~= "table" then return end
		for _, item in ipairs(menu) do
			UIDropDownMenu_AddButton(item, level)
		end
	end, "MENU")

	local f = CreateFrame("Frame", "ZSBT_QuickControlBar", UIParent, "BackdropTemplate")
	f:SetSize(280, 28) -- fitBarWidth() refines this to actual content
	f:SetFrameStrata("DIALOG")
	f:SetFrameLevel(50)
	setFlat(f, COL.bg, COL.border)

	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")

	local _pendingSavePos = false
	f:SetScript("OnDragStart", function(self)
		if InCombatLockdown() then return end
		self:StartMoving()
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if InCombatLockdown() then
			-- Defer position save until combat ends so ClearAllPoints is not
			-- called during lockdown on a child of a potentially protected ancestor.
			_pendingSavePos = true
			return
		end
		savePosition(self)
		notifyConfig()
	end)
	-- Flush any deferred position save once combat unlocks.
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:SetScript("OnEvent", function(self, event)
		if event == "PLAYER_REGEN_ENABLED" and _pendingSavePos then
			_pendingSavePos = false
			savePosition(self)
			notifyConfig()
		end
	end)

	local label = f:CreateFontString(nil, "OVERLAY")
	label:SetFont(GameFontNormal:GetFont())
	label:SetTextColor(COL.accent[1], COL.accent[2], COL.accent[3], COL.accent[4])
	label:SetPoint("LEFT", f, "LEFT", 8, 0)
	label:SetText("ZSBT")
	local okLW, lw = pcall(label.GetStringWidth, label)
	self._labelW = (okLW and type(lw) == "number"
		and (ZSBT.IsSafeNumber == nil or ZSBT.IsSafeNumber(lw)))
		and math.ceil(lw) or 30
	local buttons = {}
	f:SetScript("OnEnter", function()
		GameTooltip:SetOwner(f, "ANCHOR_TOP")
		GameTooltip:SetText(L["ZSBT - Quick Control Bar"])
		GameTooltip:AddLine(L["Drag to move."], 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	local btnOutgoing = makeShellButton(f, 22)
	btnOutgoing:SetPoint("LEFT", label, "RIGHT", 8, 0)
	btnOutgoing:SetText(L["Outgoing"])
	buttons[#buttons + 1] = btnOutgoing
	btnOutgoing:SetScript("OnClick", function()
		showMenu(btnOutgoing, "outgoing")
	end)
	btnOutgoing:SetScript("OnEnter", function()
		GameTooltip:SetOwner(btnOutgoing, "ANCHOR_TOP")
		GameTooltip:SetText(L["ZSBT - Outgoing Ownership"])
		GameTooltip:AddLine(L["Quick toggle outgoing ownership options."], 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	btnOutgoing:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	-- Class-module button: labeled with the player's class, visible when
	-- a class module is loaded. The menu holds the module's toggles plus
	-- an "Open Class Module" shortcut, so even a module with no toggles
	-- (warrior) gets a button — its knowledge/teaching page still exists.
	local cdb = ZSBT.ClassDB
	local classMod = cdb and cdb.ActiveModule and cdb.ActiveModule()
	-- Stub modules (registered placeholders with no data) don't get a
	-- button — there's nothing to toggle and the page is covered anyway.
	local classModActive = classMod ~= nil and classMod._stub ~= true
	local btnAnchor = btnOutgoing
	if classModActive then
		local _, className = UnitClass("player")
		local btnClass = makeShellButton(f, 22)
		btnClass:SetPoint("LEFT", btnOutgoing, "RIGHT", 4, 0)
		btnClass:SetText(classDisplayName(className) or L["Class"])
		buttons[#buttons + 1] = btnClass
		btnClass:SetScript("OnClick", function()
			showMenu(btnClass, "class")
		end)
		btnClass:SetScript("OnEnter", function()
			GameTooltip:SetOwner(btnClass, "ANCHOR_TOP")
			GameTooltip:SetText(L["ZSBT - Class Module"])
			GameTooltip:AddLine(L["Quick toggle class-module attribution tweaks."], 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		btnClass:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		btnAnchor = btnClass
	end

	local btnUnlock = makeShellButton(f, 22)
	btnUnlock:SetPoint("LEFT", btnAnchor, "RIGHT", BTN_GAP, 0)
	btnUnlock:SetText(L["Unlock"])
	buttons[#buttons + 1] = btnUnlock
	self._buttons = buttons
	btnUnlock:SetScript("OnClick", function()
		if ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() then
			if ZSBT.HideScrollAreaFrames then
				ZSBT.HideScrollAreaFrames()
			end
		else
			if ZSBT.ShowScrollAreaFrames then
				ZSBT.ShowScrollAreaFrames()
			end
		end
		updateUnlockButtonText()
		notifyConfig()
	end)
	btnUnlock:SetScript("OnEnter", function()
		GameTooltip:SetOwner(btnUnlock, "ANCHOR_TOP")
		GameTooltip:SetText(L["ZSBT - Scroll Areas"])
		GameTooltip:AddLine(L["Unlock/lock scroll areas for dragging."], 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	btnUnlock:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	self._frame = f
	self._btnUnlock = btnUnlock
	self._label = label

	local g = getGeneral()
	if g then
		ensurePositionDefaults(g)
	end
	applyPosition(f)
	fitBarWidth()
	updateUnlockButtonText()
	self:RefreshVisibility()
end
