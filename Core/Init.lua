------------------------------------------------------------------------
-- Zore's Scrolling Battle Text - Initialization
-- Creates the addon object, registers chat commands, initializes DB.
------------------------------------------------------------------------
local ADDON_NAME, ZSBT = ...

local L = ZSBT.L

------------------------------------------------------------------------
-- Create the Ace3 addon object
------------------------------------------------------------------------
ZSBT.Addon = LibStub("AceAddon-3.0"):NewAddon("ZSBT", "AceConsole-3.0")

local Addon = ZSBT.Addon

------------------------------------------------------------------------
-- Combat lockdown defer state
------------------------------------------------------------------------
local pendingParserEnable = false
local pendingParserDisable = false

------------------------------------------------------------------------
-- Enable/Disable parsers (with combat lockdown protection)
------------------------------------------------------------------------
local function EnableParsers()
    if InCombatLockdown() then
        pendingParserEnable = true
        pendingParserDisable = false
        return false -- Deferred
    end

    if ZSBT.Parser then
        -- Enable data processors (sets _enabled flag, no event registration)
        if ZSBT.Parser.Incoming and ZSBT.Parser.Incoming.Enable then
            ZSBT.Parser.Incoming:Enable()
        end
        if ZSBT.Parser.Outgoing and ZSBT.Parser.Outgoing.Enable then
            ZSBT.Parser.Outgoing:Enable()
        end
        if ZSBT.Parser.Cooldowns and ZSBT.Parser.Cooldowns.Enable then
            ZSBT.Parser.Cooldowns:Enable()
        end
 
        -- Enable master event coordinator (wires EventCollector -> PulseEngine)
        -- NOTE: Does NOT use COMBAT_LOG_EVENT_UNFILTERED; uses whitelisted
        -- events only (UNIT_COMBAT, UNIT_HEALTH, COMBAT_TEXT_UPDATE, etc.)
        -- This MUST be last so data processors are ready before events fire
        if ZSBT.Parser.CombatLog and ZSBT.Parser.CombatLog.Enable then
            ZSBT.Parser.CombatLog:Enable()
        end
    end
 
    pendingParserEnable = false
    return true -- Success
end
 
local function DisableParsers()
    if InCombatLockdown() then
        pendingParserDisable = true
        pendingParserEnable = false
        return false -- Deferred
    end
 
    if ZSBT.Parser then
        -- Disable master listener FIRST (stops event flow)
        if ZSBT.Parser.CombatLog and ZSBT.Parser.CombatLog.Disable then
            ZSBT.Parser.CombatLog:Disable()
        end
 
        -- Then disable data processors (clears _enabled flag)
        if ZSBT.Parser.Incoming and ZSBT.Parser.Incoming.Disable then
            ZSBT.Parser.Incoming:Disable()
        end
        if ZSBT.Parser.Outgoing and ZSBT.Parser.Outgoing.Disable then
            ZSBT.Parser.Outgoing:Disable()
        end
        if ZSBT.Parser.Cooldowns and ZSBT.Parser.Cooldowns.Disable then
            ZSBT.Parser.Cooldowns:Disable()
        end
    end
 
    pendingParserDisable = false
    return true -- Success
end

------------------------------------------------------------------------
-- Combat lockdown watcher frame
------------------------------------------------------------------------
local combatFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("INIT.combat")
combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
combatFrame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        -- Combat ended, retry any pending operations
        if pendingParserEnable then
            EnableParsers()
        elseif pendingParserDisable then
            DisableParsers()
        end
    end
end)

------------------------------------------------------------------------
-- UT Announcer preset triggers (shipped)
-- Stored per-character in db.char.triggers.items.
-- If the user deletes them, we keep a tombstone list so they won't be
-- re-seeded by migrations or initialization.
------------------------------------------------------------------------
local function GetUTAnnouncerPresetTriggers()
	return {
		{
			id = "ut_kill_1",
			enabled = true,
			eventType = "UT_KILL_1",
			throttleSec = 0,
			action = {
				text = L["First Blood!"],
				scrollArea = "Notifications",
				sound = "ZSBT: First Blood",
				color = { r = 1.0, g = 0.0, b = 0.11764705882353 },
				sticky = true,
				stickyScale = 2,
				stickyDurationMult = 1.5,
				fontOverride = true,
				fontFace = "ZSBT: PermanentMarker",
				fontOutline = "Thin",
			},
		},
		{
			id = "ut_kill_2",
			enabled = true,
			eventType = "UT_KILL_2",
			throttleSec = 0,
			action = {
				text = L["Double Kill!"],
				scrollArea = "Notifications",
				sound = "ZSBT: Double Kill",
				color = { r = 1.0, g = 0.0, b = 0.11764705882353 },
				sticky = true,
				stickyScale = 2,
				stickyDurationMult = 1.5,
				fontOverride = true,
				fontFace = "ZSBT: PermanentMarker",
				fontOutline = "Thin",
			},
		},
		{
			id = "ut_kill_3",
			enabled = true,
			eventType = "UT_KILL_3",
			throttleSec = 0,
			action = {
				text = L["Killing Spree!"],
				scrollArea = "Notifications",
				sound = "ZSBT: Killing Spree",
				color = { r = 1.0, g = 0.0, b = 0.11764705882353 },
				sticky = true,
				stickyScale = 2,
				stickyDurationMult = 1.5,
				fontOverride = true,
				fontFace = "ZSBT: PermanentMarker",
				fontOutline = "Thin",
			},
		},
		{
			id = "ut_kill_4",
			enabled = true,
			eventType = "UT_KILL_4",
			throttleSec = 0,
			action = {
				text = L["Mega Kill!"],
				scrollArea = "Notifications",
				sound = "ZSBT: Mega Kill",
				color = { r = 1.0, g = 0.0, b = 0.11764705882353 },
				sticky = true,
				stickyScale = 2,
				stickyDurationMult = 1.5,
				fontOverride = true,
				fontFace = "ZSBT: PermanentMarker",
				fontOutline = "Thin",
			},
		},
		{
			id = "ut_kill_5",
			enabled = true,
			eventType = "UT_KILL_5",
			throttleSec = 0,
			action = {
				text = L["Rampage!"],
				scrollArea = "Notifications",
				sound = "ZSBT: Rampage",
				color = { r = 1.0, g = 0.0, b = 0.11764705882353 },
				sticky = true,
				stickyScale = 2,
				stickyDurationMult = 1.5,
				fontOverride = true,
				fontFace = "ZSBT: PermanentMarker",
				fontOutline = "Thin",
			},
		},
		{
			id = "ut_kill_6",
			enabled = true,
			eventType = "UT_KILL_6",
			throttleSec = 0,
			action = {
				text = L["Unstoppable!"],
				scrollArea = "Notifications",
				sound = "ZSBT: Unstoppable",
				color = { r = 1.0, g = 0.0, b = 0.11764705882353 },
				sticky = true,
				stickyScale = 2,
				stickyDurationMult = 1.5,
				fontOverride = true,
				fontFace = "ZSBT: PermanentMarker",
				fontOutline = "Thin",
			},
		},
		{
			id = "ut_kill_7",
			enabled = true,
			eventType = "UT_KILL_7",
			throttleSec = 0,
			action = {
				text = L["God Like!"],
				scrollArea = "Notifications",
				sound = "ZSBT: Godlike",
				color = { r = 1.0, g = 0.81176470588235, b = 0.0 },
				sticky = true,
				stickyScale = 2,
				stickyDurationMult = 1.5,
				fontOverride = true,
				fontFace = "ZSBT: PermanentMarker",
				fontOutline = "Thin",
			},
		},
	}
end

function ZSBT.RestoreUTAnnouncerPresets()
	if not (ZSBT and ZSBT.db and ZSBT.db.char) then return end
	ZSBT.db.char.triggers = ZSBT.db.char.triggers or { enabled = true, items = {} }
	ZSBT.db.char.triggers.items = ZSBT.db.char.triggers.items or {}
	ZSBT.db.char.triggers.utDeletedPresets = {}

	local items = ZSBT.db.char.triggers.items
	local existing = {}
	for _, trig in ipairs(items) do
		if type(trig) == "table" and type(trig.eventType) == "string" and trig.eventType ~= "" then
			existing[trig.eventType] = true
		end
	end

	local presets = GetUTAnnouncerPresetTriggers()
	for _, trig in ipairs(presets) do
		if type(trig) == "table" and type(trig.eventType) == "string" and existing[trig.eventType] ~= true then
			items[#items + 1] = trig
			existing[trig.eventType] = true
		end
	end

	ZSBT.db.char.migrations = ZSBT.db.char.migrations or {}
	ZSBT.db.char.migrations.utPresets_v1 = true
end

------------------------------------------------------------------------
-- OnInitialize: Fires once when addon loads (before PLAYER_LOGIN)
------------------------------------------------------------------------
-- Attach the AceDBOptions profiles table (built once in OnInitialize) to a
-- freshly built options tree. Rebuilds (OpenConfig, the config shell) would
-- otherwise drop it and leave the DB Profiles page blank.
function Addon:InjectDBProfilesOptions(options)
	local profilesTable = ZSBT._profilesTable
	if not (profilesTable and type(options) == "table" and options.args) then return end
	if options.args.profiles and options.args.profiles.args then
		options.args.profiles.args.acedbProfiles = profilesTable
	else
		options.args.acedbProfiles = profilesTable
	end
end

function Addon:OnInitialize()
    -- Initialize AceDB with our defaults and enable profiles
    self.db = LibStub("AceDB-3.0"):New("ZSBTDB", ZSBT.DEFAULTS, true)

    -- Store reference in shared namespace for cross-file access
    ZSBT.db = self.db

	-- Selective migration: apply shipped General defaults to existing profiles
	-- only when those keys are unset (nil). Do not overwrite user choices.
	local function migrateGeneralDefaultsOnce()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.generalDefaults_v1 == true then return end

		local keys = {
			"autoRelaxOutgoingWhenSolo",
			"instanceAwareOutgoing",
			"damageMeterOutgoingFallback",
			"damageMeterIncomingFallback",
			"autoAttackRestrictFallback",
			"quietOutgoingWhenIdle",
			"quietOutgoingAutoAttacks",
			"strictOutgoingCombatLogOnly",
			"pvpStrictEnabled",
			"pvpStrictDisableAutoAttackFallback",
		}
		local defaults = ZSBT.DEFAULTS and ZSBT.DEFAULTS.profile and ZSBT.DEFAULTS.profile.general or nil
		if type(defaults) ~= "table" then
			self.db.global.migrations.generalDefaults_v1 = true
			return
		end

		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				if type(prof) == "table" then
					prof.general = prof.general or {}
					for _, k in ipairs(keys) do
						if prof.general[k] == nil and defaults[k] ~= nil then
							prof.general[k] = defaults[k]
						end
					end
				end
			end
		end

		self.db.global.migrations.generalDefaults_v1 = true
	end

	-- Follow-up selective migration: some keys were introduced after v1 shipped.
	-- Apply them only if missing, without changing existing user choices.
	local function migrateGeneralDefaults_v2()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.generalDefaults_v2 == true then return end

		local keys = {
			"pvpStrictEnabled",
			"pvpStrictDisableAutoAttackFallback",
		}
		local defaults = ZSBT.DEFAULTS and ZSBT.DEFAULTS.profile and ZSBT.DEFAULTS.profile.general or nil
		if type(defaults) ~= "table" then
			self.db.global.migrations.generalDefaults_v2 = true
			return
		end

		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				if type(prof) == "table" then
					prof.general = prof.general or {}
					for _, k in ipairs(keys) do
						if prof.general[k] == nil and defaults[k] ~= nil then
							prof.general[k] = defaults[k]
						end
					end
				end
			end
		end

		self.db.global.migrations.generalDefaults_v2 = true
	end

	-- Context-tiered ownership migration: map the retired pre-veto
	-- strictness keys onto the three surviving toggles. Only fires once.
	local function migrateOutgoingTiers_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.outgoingTiers_v1 == true then return end

		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				if type(prof) == "table" then
					local g = prof.general
					if type(g) == "table" then
						if g.autoAttackRestrictFallback == true then
							g.showUnprovenInGroups = true
						end
						-- pvpStrictEnabled's default was already the
						-- strict behavior the new model makes automatic;
						-- users who explicitly disabled it cannot be
						-- distinguished from never-touched, so
						-- pvpRelaxed is left to them to opt into.
					end
				end
			end
		end

		self.db.global.migrations.outgoingTiers_v1 = true
	end

	-- Dead-feed mode migration: the four per-context fallback toggles
	-- collapsed into one exclusive choice. Any relaxed opt-in wins over
	-- meter (meter never fires while relaxed anyway); meter opt-ins map
	-- to "meter"; untouched profiles keep the shipped default.
	local function migrateDeadFeedMode_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.deadFeedMode_v1 == true then return end

		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				if type(prof) == "table" then
					local g = prof.general
					if type(g) == "table" then
						-- AceDB has already merged the new "meter"
						-- default, so derive unconditionally from the
						-- retired keys — true only where the user chose.
						if g.showUnprovenInGroups == true or g.pvpRelaxed == true then
							g.deadFeedMode = "relaxed"
						elseif g.damageMeterOutgoingFallback == true
							or g.damageMeterIncomingFallback == true then
							g.deadFeedMode = "meter"
						else
							g.deadFeedMode = "strict"
						end
					end
				end
			end
		end

		self.db.global.migrations.deadFeedMode_v1 = true
	end

	-- Aura category split: the single "auras" notification category became
	-- "buffs" + "debuffs" so each has its own enable/route/style. Copy the
	-- old auras settings to both new keys where unset (once per profile).
	local function migrateAuraCategories_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.auraCategories_v1 == true then return end

		local function deepCopy(src, seen)
			if type(src) ~= "table" then return src end
			seen = seen or {}
			if seen[src] then return seen[src] end
			local dst = {}
			seen[src] = dst
			for k, v in pairs(src) do dst[deepCopy(k, seen)] = deepCopy(v, seen) end
			return dst
		end

		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				if type(prof) == "table" then
					for _, newKey in ipairs({ "buffs", "debuffs" }) do
						local n = prof.notifications
						if type(n) == "table" and n[newKey] == nil and n.auras ~= nil then
							n[newKey] = n.auras
						end
						local t = prof.notificationsTemplates
						if type(t) == "table" and t[newKey] == nil and t.auras ~= nil then
							t[newKey] = t.auras
						end
						local r = prof.notificationsRouting
						if type(r) == "table" and r[newKey] == nil and r.auras ~= nil then
							r[newKey] = r.auras
						end
						local pt = prof.notificationsPerType
						if type(pt) == "table" and pt[newKey] == nil and type(pt.auras) == "table" then
							pt[newKey] = deepCopy(pt.auras)
						end
					end
				end
			end
		end

		self.db.global.migrations.auraCategories_v1 = true
	end

	migrateGeneralDefaultsOnce()
	migrateGeneralDefaults_v2()
	migrateOutgoingTiers_v1()
	migrateDeadFeedMode_v1()
	migrateAuraCategories_v1()

	-- Legacy combat-log filters: ZSBT 3.4-3.6 and 4.x installed a "ZSBT"
	-- filter into Blizzard_CombatLog_Filters and made it the active one,
	-- which silently restricts the whole combat log to self+pet lines.
	-- "ZCT"/"ZCombatText" filters left behind by the retired embedded
	-- combat framework are dead too — nothing writes them now, so strip
	-- them all for users coming back from an older build.
	-- Idempotent and cheap, so it runs on every login.
	function ZSBT.RemoveLegacyCombatLogFilters()
		local saved = _G.Blizzard_CombatLog_Filters
		if type(saved) ~= "table" or type(saved.filters) ~= "table" then return 0 end
		local filters = saved.filters
		local cur = tonumber(saved.currentFilter) or 1
		local removed = 0
		for i = #filters, 1, -1 do
			local f = filters[i]
			local name = type(f) == "table" and f.name or nil
			if name == "ZSBT" or name == "ZCT" or name == "ZCombatText" then
				table.remove(filters, i)
				removed = removed + 1
				if cur == i then
					cur = 1
				elseif cur > i then
					cur = cur - 1
				end
			end
		end
		if removed > 0 then
			saved.currentFilter = math.max(1, math.min(cur, #filters))
		end
		return removed
	end

	pcall(ZSBT.RemoveLegacyCombatLogFilters)
	do
		local cleanupFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("INIT.clean")
		cleanupFrame:RegisterEvent("PLAYER_LOGIN")
		cleanupFrame:SetScript("OnEvent", function(frame)
			frame:UnregisterEvent("PLAYER_LOGIN")
			pcall(ZSBT.RemoveLegacyCombatLogFilters)
		end)
	end

	-- Diagnostics migration: seed new channel-based debug settings from legacy fields.
	local function migrateDiagnosticsDebugChannels_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.diagnosticsDebugChannels_v1 == true then return end

		local defaults = ZSBT.DEFAULTS and ZSBT.DEFAULTS.profile and ZSBT.DEFAULTS.profile.diagnostics or nil
		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				if type(prof) == "table" then
					prof.diagnostics = prof.diagnostics or {}
					local d = prof.diagnostics

					-- Seed default level from legacy debugLevel if new field is missing.
					if d.debugDefaultLevel == nil then
						local legacy = tonumber(d.debugLevel) or 0
						d.debugDefaultLevel = legacy
					end

					-- Ensure channel table exists.
					if type(d.debugChannels) ~= "table" then
						d.debugChannels = {}
					end
					local ch = d.debugChannels

					-- Fill any missing channels from defaults.
					if type(defaults) == "table" and type(defaults.debugChannels) == "table" then
						for k, v in pairs(defaults.debugChannels) do
							if ch[k] == nil then
								ch[k] = v
							end
						end
					end

					-- Seed cooldowns channel override from legacy cooldownsDebugLevel if unset.
					if ch.cooldowns == nil then
						ch.cooldowns = 0
					end
					if (tonumber(ch.cooldowns) or 0) == 0 then
						local legacyCd = tonumber(d.cooldownsDebugLevel) or 0
						if legacyCd > 0 then
							ch.cooldowns = legacyCd
						end
					end
				end
			end
		end

		self.db.global.migrations.diagnosticsDebugChannels_v1 = true
	end

	-- Migration: split legacy Notifications "progress" category into
	-- playerXP / honor / reputation (and remove legacy keys afterwards).
	local function migrateNotificationsProgressSplit_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.notificationsProgressSplit_v1 == true then return end

		local function copyIfMissing(tbl, srcKey, dstKey)
			if type(tbl) ~= "table" then return end
			if tbl[dstKey] ~= nil then return end
			if tbl[srcKey] == nil then return end
			tbl[dstKey] = tbl[srcKey]
		end

		local function moveCategory(prof)
			if type(prof) ~= "table" then return end
			if type(prof.notifications) == "table" and prof.notifications.progress ~= nil then
				copyIfMissing(prof.notifications, "progress", "playerXP")
				copyIfMissing(prof.notifications, "progress", "honor")
				copyIfMissing(prof.notifications, "progress", "reputation")
			end
			if type(prof.notificationsRouting) == "table" and prof.notificationsRouting.progress ~= nil then
				copyIfMissing(prof.notificationsRouting, "progress", "playerXP")
				copyIfMissing(prof.notificationsRouting, "progress", "honor")
				copyIfMissing(prof.notificationsRouting, "progress", "reputation")
			end
			if type(prof.notificationsTemplates) == "table" and prof.notificationsTemplates.progress ~= nil then
				copyIfMissing(prof.notificationsTemplates, "progress", "playerXP")
				copyIfMissing(prof.notificationsTemplates, "progress", "honor")
				copyIfMissing(prof.notificationsTemplates, "progress", "reputation")
			end
			if type(prof.notificationsPerType) == "table" and type(prof.notificationsPerType.progress) == "table" then
				copyIfMissing(prof.notificationsPerType, "progress", "playerXP")
				copyIfMissing(prof.notificationsPerType, "progress", "honor")
				copyIfMissing(prof.notificationsPerType, "progress", "reputation")
			end

			-- Cleanup legacy keys (avoid leaving dead settings behind).
			if type(prof.notifications) == "table" then prof.notifications.progress = nil end
			if type(prof.notificationsRouting) == "table" then prof.notificationsRouting.progress = nil end
			if type(prof.notificationsTemplates) == "table" then prof.notificationsTemplates.progress = nil end
			if type(prof.notificationsPerType) == "table" then prof.notificationsPerType.progress = nil end
		end

		-- Apply to all profiles.
		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				moveCategory(prof)
			end
		end

		-- Also apply to currently active profile (safety).
		moveCategory(self.db.profile)

		self.db.global.migrations.notificationsProgressSplit_v1 = true
	end

	-- Migration: the level-up display uses a dedicated movable frame instead
	-- of a scroll area. Seed profile.levelUpFrame and remove the scroll-area
	-- seed an earlier version of this migration may have written.
	local function migrateLevelUpFrame_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.levelUpFrame_v1 == true then return end

		local LEVEL_UP_FRAME = {
			xOffset = 10,
			yOffset = 289,
			width = 340,
			height = 110,
		}

		local function applyToProfile(prof)
			if type(prof) ~= "table" then return end
			if type(prof.scrollAreas) == "table" then
				prof.scrollAreas["Level Up"] = nil
			end
			if type(prof.notificationsRouting) == "table"
				and prof.notificationsRouting.levelUp == "Level Up" then
				prof.notificationsRouting.levelUp = nil
			end
			prof.levelUpFrame = prof.levelUpFrame or {}
			for k, v in pairs(LEVEL_UP_FRAME) do
				if prof.levelUpFrame[k] == nil then prof.levelUpFrame[k] = v end
			end
		end

		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				applyToProfile(prof)
			end
		end
		applyToProfile(self.db.profile)

		self.db.global.migrations.levelUpFrame_v1 = true
	end

	migrateDiagnosticsDebugChannels_v1()
	migrateNotificationsProgressSplit_v1()
	migrateLevelUpFrame_v1()

	ZSBT.Presets = ZSBT.Presets or {}
	local Presets = ZSBT.Presets

	local function listProfiles(db)
		if not db or type(db.ListProfiles) ~= "function" then return nil end
		local ok, t = pcall(db.ListProfiles, db)
		if ok and type(t) == "table" then return t end
		return nil
	end

	local function profileExists(db, name)
		if type(name) ~= "string" or name == "" then return false end
		local profiles = listProfiles(db)
		if type(profiles) ~= "table" then return false end
		return profiles[name] ~= nil
	end

	local function ensureScrollArea(profile, name, data)
		if type(profile) ~= "table" then return end
		profile.scrollAreas = profile.scrollAreas or {}
		profile.scrollAreas[name] = profile.scrollAreas[name] or {}
		local area = profile.scrollAreas[name]
		for k, v in pairs(data or {}) do
			area[k] = v
		end
	end

	local function applyCritDefaults(profile)
		if type(profile) ~= "table" then return end
		ensureScrollArea(profile, "Crits", {
			xOffset = 420,
			yOffset = 120,
			width = 120,
			height = 220,
			alignment = "Center",
			direction = "Up",
			animation = "Straight",
			animSpeed = 1.0,
		})

		profile.outgoing = profile.outgoing or {}
		profile.outgoing.crits = profile.outgoing.crits or {}
		profile.outgoing.crits.enabled = true
		profile.outgoing.crits.scrollArea = "Crits"
		profile.outgoing.crits.sticky = true
		if profile.outgoing.crits.instanceSoundMode == nil then
			profile.outgoing.crits.instanceSoundMode = "Only when amount is known"
		end

		profile.general = profile.general or {}
		profile.general.critFont = profile.general.critFont or {}
		profile.general.critFont.face = "ZSBT: PORKY"
		profile.general.critFont.useScale = true
		profile.general.critFont.scale = 1.5
		profile.general.critFont.anim = "Pow"
	end

	local SHIPPED = {
		Melee = {
			profileName = "ZSBT - Preset: Melee",
			scrollAreas = {
				Incoming = { xOffset = -220, yOffset = -40, width = 120, height = 280 },
				Outgoing = { xOffset = 220, yOffset = -40, width = 120, height = 280 },
				Notifications = { xOffset = 0, yOffset = 220, width = 320, height = 120 },
			},
		},
		Ranged = {
			profileName = "ZSBT - Preset: Ranged",
			scrollAreas = {
				Incoming = { xOffset = -240, yOffset = 10, width = 120, height = 280 },
				Outgoing = { xOffset = 240, yOffset = 10, width = 120, height = 280 },
				Notifications = { xOffset = 0, yOffset = 240, width = 320, height = 120 },
			},
		},
		Tank = {
			profileName = "ZSBT - Preset: Tank",
			scrollAreas = {
				Incoming = { xOffset = -200, yOffset = -20, width = 140, height = 320 },
				Outgoing = { xOffset = 260, yOffset = -40, width = 110, height = 260 },
				Notifications = { xOffset = 0, yOffset = 240, width = 340, height = 120 },
			},
		},
		Healer = {
			profileName = "ZSBT - Preset: Healer",
			scrollAreas = {
				Incoming = { xOffset = -260, yOffset = -30, width = 110, height = 260 },
				Outgoing = { xOffset = 220, yOffset = -10, width = 140, height = 320 },
				Notifications = { xOffset = 0, yOffset = 240, width = 340, height = 120 },
			},
		},
		PetClass = {
			profileName = "ZSBT - Preset: Pet Class",
			scrollAreas = {
				PetIncoming = { xOffset = -520, yOffset = 260, width = 140, height = 220 },
				PetOutgoing = { xOffset = -520, yOffset = 10, width = 140, height = 220 },
				Incoming = { xOffset = -240, yOffset = -40, width = 120, height = 280 },
				Outgoing = { xOffset = 240, yOffset = -40, width = 120, height = 280 },
				Notifications = { xOffset = 0, yOffset = 230, width = 320, height = 120 },
			},
			pets = {
				enabled = true,
				scrollArea = "Pet Outgoing",
				showHealing = true,
				healScrollArea = "Pet Incoming",
			},
		},
	}

	local function applyPresetToProfile(profile, presetId)
		local def = SHIPPED[presetId]
		if type(profile) ~= "table" or type(def) ~= "table" then return false end

		local sa = def.scrollAreas or {}
		if type(sa.Incoming) == "table" then
			ensureScrollArea(profile, "Incoming", sa.Incoming)
		end
		if type(sa.Outgoing) == "table" then
			ensureScrollArea(profile, "Outgoing", sa.Outgoing)
		end
		if type(sa.Notifications) == "table" then
			ensureScrollArea(profile, "Notifications", sa.Notifications)
		end
		if type(sa.PetIncoming) == "table" then
			ensureScrollArea(profile, "Pet Incoming", sa.PetIncoming)
		end
		if type(sa.PetOutgoing) == "table" then
			ensureScrollArea(profile, "Pet Outgoing", sa.PetOutgoing)
		end

		profile.incoming = profile.incoming or {}
		profile.incoming.damage = profile.incoming.damage or {}
		profile.incoming.healing = profile.incoming.healing or {}
		profile.incoming.damage.scrollArea = "Incoming"
		profile.incoming.healing.scrollArea = "Incoming"

		profile.outgoing = profile.outgoing or {}
		profile.outgoing.damage = profile.outgoing.damage or {}
		profile.outgoing.healing = profile.outgoing.healing or {}
		profile.outgoing.damage.scrollArea = "Outgoing"
		profile.outgoing.healing.scrollArea = "Outgoing"

		if type(def.pets) == "table" then
			profile.pets = profile.pets or {}
			for k, v in pairs(def.pets) do
				profile.pets[k] = v
			end
		end

		applyCritDefaults(profile)
		return true
	end

	local function resetPresetProfile(presetId)
		local def = SHIPPED[presetId]
		if not def or type(def.profileName) ~= "string" then return false end
		local db = ZSBT.db
		if not db or type(db.SetProfile) ~= "function" then return false end

		local active = nil
		if type(db.GetCurrentProfile) == "function" then
			local ok, cur = pcall(db.GetCurrentProfile, db)
			if ok and type(cur) == "string" then active = cur end
		end

		pcall(db.SetProfile, db, def.profileName)
		if type(db.CopyProfile) == "function" then
			pcall(db.CopyProfile, db, "Default", true)
		end
		applyPresetToProfile(db.profile, presetId)

		if active and active ~= def.profileName then
			pcall(db.SetProfile, db, active)
		end
		return true
	end

	function Presets.ResetPreset(presetId)
		return resetPresetProfile(presetId)
	end

	function Presets.SeedOnce()
		local db = ZSBT.db
		if not db or not db.profile then return end

		local active = nil
		if type(db.GetCurrentProfile) == "function" then
			local ok, cur = pcall(db.GetCurrentProfile, db)
			if ok and type(cur) == "string" then active = cur end
		end

		for presetId, def in pairs(SHIPPED) do
			if type(def) == "table" and type(def.profileName) == "string" then
				if not profileExists(db, def.profileName) then
					pcall(db.SetProfile, db, def.profileName)
					if type(db.CopyProfile) == "function" then
						pcall(db.CopyProfile, db, "Default", true)
					end
					applyPresetToProfile(db.profile, presetId)
				end
			end
		end

		if active and type(active) == "string" then
			pcall(db.SetProfile, db, active)
		end

	end

	Presets.SeedOnce()

    	-- Refresh any live "Unlock Scroll Areas" overlay frames when the active
	-- AceDB profile changes (otherwise the old profile's frames remain visible).
	local function HandleProfileSwap()
        if ZSBT and ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() then
            if ZSBT.RefreshScrollAreaFrames then
                ZSBT.RefreshScrollAreaFrames()
            elseif ZSBT.UpdateScrollAreaFrames then
                ZSBT.UpdateScrollAreaFrames()
            end
        end

        local ACR = LibStub("AceConfigRegistry-3.0", true)
        if ACR and ACR.NotifyChange then
            ACR:NotifyChange("ZSBT")
        end
    end

    if self.db and self.db.RegisterCallback then
        self.db:RegisterCallback("OnProfileChanged", HandleProfileSwap)
        self.db:RegisterCallback("OnProfileCopied", HandleProfileSwap)
        self.db:RegisterCallback("OnProfileReset", HandleProfileSwap)
    end

	-- One-time migration: move per-character rule data out of profiles.
	-- Layout remains in profiles; rules/triggers live in db.char.
	local function migrateRulesToCharOnce()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.rulesToChar_v1 == true then return end

		self.db.char = self.db.char or {}
		self.db.char.spamControl = self.db.char.spamControl or {}
		self.db.char.spamControl.spellRules = self.db.char.spamControl.spellRules or {}
		self.db.char.spamControl.auraRules = self.db.char.spamControl.auraRules or {}
		self.db.char.triggers = self.db.char.triggers or { enabled = true, items = {} }
		self.db.char.triggers.items = self.db.char.triggers.items or {}

		local prof = self.db.profile
		local psc = prof and prof.spamControl
		local function normalizeNumericKey(k)
			if type(k) == "number" then return k end
			if type(k) ~= "string" then return k end
			local nk = tonumber(k)
			if nk and tostring(nk) == k then
				return nk
			end
			return k
		end
		if psc and type(psc.spellRules) == "table" then
			for sid, rule in pairs(psc.spellRules) do
				sid = normalizeNumericKey(sid)
				if self.db.char.spamControl.spellRules[sid] == nil and type(rule) == "table" then
					local copy = {}
					for k, v in pairs(rule) do copy[k] = v end
					self.db.char.spamControl.spellRules[sid] = copy
				end
			end
			psc.spellRules = nil
		end
		if psc and type(psc.auraRules) == "table" then
			for sid, rule in pairs(psc.auraRules) do
				sid = normalizeNumericKey(sid)
				if self.db.char.spamControl.auraRules[sid] == nil and type(rule) == "table" then
					local copy = {}
					for k, v in pairs(rule) do copy[k] = v end
					self.db.char.spamControl.auraRules[sid] = copy
				end
			end
			psc.auraRules = nil
		end

		local ptr = prof and prof.triggers
		if ptr and type(ptr) == "table" then
			local ok = true
			if type(ptr.enabled) == "boolean" then
				self.db.char.triggers.enabled = ptr.enabled
			end
			if type(ptr.items) == "table" then
				ok = pcall(function()
					self.db.char.triggers.utDeletedPresets = self.db.char.triggers.utDeletedPresets or {}
					local utDeleted = self.db.char.triggers.utDeletedPresets
					local items = self.db.char.triggers.items
					items = type(items) == "table" and items or {}
					self.db.char.triggers.items = items

					local function trigKey(trig)
						if type(trig) ~= "table" then return nil end
						if type(trig.id) == "string" and trig.id ~= "" then
							return "id:" .. trig.id
						end
						local et = (type(trig.eventType) == "string") and trig.eventType or ""
						local sid = trig.spellId
						if type(sid) == "string" then
							sid = normalizeNumericKey(sid)
						end
						sid = (type(sid) == "number") and sid or 0
						return "et:" .. et .. ":sid:" .. tostring(sid)
					end

					local existing = {}
					for _, trig in ipairs(items) do
						local k = trigKey(trig)
						if k then existing[k] = true end
					end

					for _, trig in ipairs(ptr.items) do
						if type(trig) == "table" then
							if type(trig.eventType) == "string" and utDeleted[trig.eventType] == true then
								-- User deleted this shipped UT preset; keep deleted.
							else
								local copy = {}
								for k, v in pairs(trig) do
									if k == "spellId" then
										copy[k] = normalizeNumericKey(v)
									elseif type(v) == "table" then
										local sub = {}
										for k2, v2 in pairs(v) do sub[k2] = v2 end
										copy[k] = sub
									else
										copy[k] = v
									end
								end
								local k = trigKey(copy)
								if k == nil or existing[k] ~= true then
									items[#items + 1] = copy
									if k then existing[k] = true end
								end
							end
						end
					end
				end)
			end
			if ok then
				prof.triggers = nil
			end
		end

		self.db.global.migrations.rulesToChar_v1 = true
	end

	local function migrateWhirlwindAggregateToSpellRuleOnce()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.wwAggToSpellRule_v1 == true then return end

		self.db.char = self.db.char or {}
		self.db.char.spamControl = self.db.char.spamControl or {}
		self.db.char.spamControl.spellRules = self.db.char.spamControl.spellRules or {}

		local prof = self.db.profile
		local psc = prof and prof.spamControl
		local ww = psc and psc.whirlwindAggregate
		if type(ww) == "table" then
			local rules = self.db.char.spamControl.spellRules
			for _, sid in ipairs({1680, 190411}) do
				rules[sid] = rules[sid] or { enabled = true }
				local r = rules[sid]
				r.aggregate = r.aggregate or {}
				if type(ww.enabled) == "boolean" then
					r.aggregate.enabled = ww.enabled
				end
				if ww.window ~= nil then
					r.aggregate.windowSec = tonumber(ww.window) or r.aggregate.windowSec
				end
				if type(ww.showCount) == "boolean" then
					r.aggregate.showCount = ww.showCount
				end
			end
		end

		self.db.global.migrations.wwAggToSpellRule_v1 = true
	end

	local function seedUTPresetsOnce()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		-- Note: triggers are per-character (db.char). Do NOT block this behind a
		-- global one-time migration flag, otherwise alts won't get the presets.

		self.db.char = self.db.char or {}
		self.db.char.migrations = self.db.char.migrations or {}
		self.db.char.triggers = self.db.char.triggers or { enabled = true, items = {} }
		self.db.char.triggers.items = self.db.char.triggers.items or {}
		self.db.char.triggers.utDeletedPresets = self.db.char.triggers.utDeletedPresets or {}
		local utDeleted = self.db.char.triggers.utDeletedPresets

		local items = self.db.char.triggers.items

		-- Always enforce tombstones / cleanup on load so deleted shipped UT presets
		-- stay deleted, even if the original seeding migration already ran.
		-- Also de-dupe UT presets by eventType (can happen via prior migrations/copies).
		local seenUT = {}
		for i = #items, 1, -1 do
			local trig = items[i]
			local et = (type(trig) == "table" and type(trig.eventType) == "string") and trig.eventType or nil
			if et and et:match("^UT_KILL_%d+") then
				if utDeleted[et] == true then
					table.remove(items, i)
				elseif seenUT[et] == true then
					table.remove(items, i)
				else
					seenUT[et] = true
				end
			end
		end

		-- If we've already seeded UT presets for this character, stop after cleanup.
		if self.db.char.migrations.utPresets_v1 == true then return end

		local existing = {}
		for _, trig in ipairs(items) do
			if type(trig) == "table" and type(trig.eventType) == "string" and trig.eventType ~= "" then
				existing[trig.eventType] = true
			end
		end

		local presets = GetUTAnnouncerPresetTriggers()

		for _, trig in ipairs(presets) do
			if type(trig) == "table" and type(trig.eventType) == "string" and existing[trig.eventType] ~= true and utDeleted[trig.eventType] ~= true then
				items[#items + 1] = trig
				existing[trig.eventType] = true
			end
		end

		self.db.char.migrations.utPresets_v1 = true
		self.db.global.migrations.utPresets_v1 = true
	end

	migrateRulesToCharOnce()
	migrateWhirlwindAggregateToSpellRuleOnce()
	seedUTPresetsOnce()

	-- One-time migration: move cooldown tracked list to db.char (per-character).
	local function migrateCooldownsTrackedToCharOnce()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.cooldownsTrackedToChar_v1 == true then return end

		self.db.char = self.db.char or {}
		self.db.char.cooldowns = self.db.char.cooldowns or {}
		self.db.char.cooldowns.tracked = self.db.char.cooldowns.tracked or {}

		local prof = self.db.profile
		local pc = prof and prof.cooldowns
		local tracked = pc and pc.tracked
		if type(tracked) == "table" then
			for idKey, v in pairs(tracked) do
				local nk = idKey
				if type(nk) == "string" then
					local n2 = tonumber(nk)
					if n2 and tostring(n2) == nk then nk = n2 end
				end
				if self.db.char.cooldowns.tracked[nk] == nil then
					self.db.char.cooldowns.tracked[nk] = v
				end
			end
			-- Keep profile.cooldowns.tracked for backward compatibility with older code,
			-- but new code should read/write db.char.cooldowns.tracked.
		end

		self.db.global.migrations.cooldownsTrackedToChar_v1 = true
	end

	migrateCooldownsTrackedToCharOnce()

	-- One-time migration: update Notifications scroll area defaults for existing profiles.
	-- We only update profiles that still look like the old shipped default (Static + Up + stock geometry)
	-- to avoid overwriting users that customized the Notifications animation.
	local function migrateNotificationsScrollAreaAnim_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.notificationsScrollAnim_v1 == true then return end

		local function shouldMigrateArea(area)
			if type(area) ~= "table" then return false end
			local anim = area.animation
			local dir = area.direction
			if anim ~= "Static" then return false end
			if dir ~= "Up" then return false end
			if area.xOffset ~= 0 then return false end
			if area.yOffset ~= 200 then return false end
			if area.width ~= 300 then return false end
			if area.height ~= 100 then return false end
			if area.alignment ~= "Center" then return false end
			return true
		end

		local function applyToProfile(prof)
			if type(prof) ~= "table" then return end
			local sa = prof.scrollAreas
			if type(sa) ~= "table" then return end
			local n = sa["Notifications"]
			if shouldMigrateArea(n) then
				n.animation = "Straight"
				n.direction = "Up"
			end
		end

		applyToProfile(self.db.profile)
		local profiles = self.db.profiles
		if type(profiles) == "table" then
			for _, prof in pairs(profiles) do
				applyToProfile(prof)
			end
		end

		self.db.global.migrations.notificationsScrollAnim_v1 = true
	end

	migrateNotificationsScrollAreaAnim_v1()

	-- One-time migration: ensure all Notifications categories have template defaults
	-- and initialize per-category style/sound settings for Notifications.
	local function migrateNotificationsPerType_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.notificationsPerType_v1 == true then return end

		local defaults = ZSBT.DEFAULTS and ZSBT.DEFAULTS.profile or nil
		local defTpl = defaults and defaults.notificationsTemplates or {}
		local defPer = defaults and defaults.notificationsPerType or {}

		for _, prof in pairs(self.db.profiles or {}) do
			if type(prof) == "table" then
				prof.notificationsTemplates = prof.notificationsTemplates or {}
				for k, v in pairs(defTpl) do
					if prof.notificationsTemplates[k] == nil and v ~= nil then
						prof.notificationsTemplates[k] = v
					end
				end

				prof.notificationsPerType = prof.notificationsPerType or {}
				for k, v in pairs(defPer) do
					if type(prof.notificationsPerType[k]) ~= "table" and type(v) == "table" then
						prof.notificationsPerType[k] = v
					else
						local cur = prof.notificationsPerType[k]
						if type(cur) == "table" and type(v) == "table" then
							cur.style = type(cur.style) == "table" and cur.style or (type(v.style) == "table" and v.style or {})
							cur.sound = type(cur.sound) == "table" and cur.sound or (type(v.sound) == "table" and v.sound or {})
							if cur.style.fontOverride == nil and v.style and v.style.fontOverride ~= nil then
								cur.style.fontOverride = v.style.fontOverride
							end
							if cur.sound.enabled == nil and v.sound and v.sound.enabled ~= nil then
								cur.sound.enabled = v.sound.enabled
							end
							if cur.sound.soundKey == nil and v.sound and v.sound.soundKey ~= nil then
								cur.sound.soundKey = v.sound.soundKey
							end
						end
					end
				end
			end
		end

		self.db.global.migrations.notificationsPerType_v1 = true
	end

	migrateNotificationsPerType_v1()

	-- One-time migration: split legacy combatState category into enterCombat/leaveCombat.
	local function migrateCombatStateSplit_v1()
		if not self.db then return end
		self.db.global = self.db.global or {}
		self.db.global.migrations = self.db.global.migrations or {}
		if self.db.global.migrations.combatStateSplit_v1 == true then return end

		local function applyToProfile(prof)
			if type(prof) ~= "table" then return end
			local n = prof.notifications
			local r = prof.notificationsRouting
			local t = prof.notificationsTemplates
			local per = prof.notificationsPerType
			local function copyTable(src)
				if type(src) ~= "table" then return nil end
				local out = {}
				for k, v in pairs(src) do
					out[k] = v
				end
				return out
			end

			if type(n) == "table" and n.enterCombat == nil then n.enterCombat = n.combatState end
			if type(n) == "table" and n.leaveCombat == nil then n.leaveCombat = n.combatState end

			if type(r) == "table" and r.enterCombat == nil then r.enterCombat = r.combatState end
			if type(r) == "table" and r.leaveCombat == nil then r.leaveCombat = r.combatState end

			if type(t) == "table" and t.enterCombat == nil then t.enterCombat = t.combatState end
			if type(t) == "table" and t.leaveCombat == nil then t.leaveCombat = t.combatState end

			if type(per) == "table" and type(per.combatState) == "table" then
				local cs = per.combatState
				if type(per.enterCombat) ~= "table" then
					per.enterCombat = { style = copyTable(cs.style), sound = copyTable(cs.sound) }
				end
				if type(per.leaveCombat) ~= "table" then
					per.leaveCombat = { style = copyTable(cs.style), sound = copyTable(cs.sound) }
				end
			end
		end

		applyToProfile(self.db.profile)
		for _, prof in pairs(self.db.profiles or {}) do
			applyToProfile(prof)
		end

		self.db.global.migrations.combatStateSplit_v1 = true
	end

	migrateCombatStateSplit_v1()

	-- Default to per-character profiles so different characters don't share
	-- spell/buff rules unless explicitly configured via AceDB profiles.
	local function getCharKey()
		local name = UnitName and UnitName("player")
		local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName())
		if type(name) ~= "string" or name == "" then return nil end
		if type(realm) ~= "string" or realm == "" then realm = "UnknownRealm" end
		return name .. "-" .. realm
	end

	local function ensurePerCharacterProfile()
		if not self.db or not self.db.profile or not self.db.profile.general then return end
		if self.db.profile.general.perCharacterProfile ~= true then return end

		local charKey = getCharKey()
		if not charKey then return end

		-- If this character has never selected a profile, assign a dedicated one.
		local pk = self.db.keys and self.db.keys.profile
		if type(pk) == "table" and pk[charKey] == nil then
			pk[charKey] = charKey
			pcall(function() self.db:SetProfile(charKey) end)
		end
	end

	ensurePerCharacterProfile()

    if ZSBT.Core and ZSBT.Core.Minimap and ZSBT.Core.Minimap.Init then
        ZSBT.Core.Minimap:Init()
    end

	    -- Register LibSharedMedia-3.0 defaults (ensure base WoW font is listed)
	local LSM = LibStub("LibSharedMedia-3.0", true)
	if LSM and not ZSBT.PlayLSMSound then
		function ZSBT.PlayLSMSound(soundKey)
			if not soundKey or soundKey == "None" then return end
			local path = LSM:Fetch("sound", soundKey)
			if path then
				local p = ZSBT.db and ZSBT.db.profile
				local media = p and p.media
				local channel = media and media.soundChannel
				if type(channel) ~= "string" or channel == "" then
					channel = "SFX"
				end
				local _, handle = PlaySoundFile(path, channel)
				return handle
			end
		end
	end
	if LSM then
		pcall(function()
			LSM:Register("font", "ZSBT: Audiowide", [[Interface\AddOns\ZSBT\Media\Fonts\Audiowide.ttf]])
			LSM:Register("font", "ZSBT: JotiOne", [[Interface\AddOns\ZSBT\Media\Fonts\JotiOne.ttf]])
			LSM:Register("font", "ZSBT: Nosifer", [[Interface\AddOns\ZSBT\Media\Fonts\Nosifer.ttf]])
			LSM:Register("font", "ZSBT: PORKY", [[Interface\AddOns\ZSBT\Media\Fonts\PORKY.TTF]])
			LSM:Register("font", "ZSBT: PORKY Heavy", [[Interface\AddOns\ZSBT\Media\Fonts\PORKY_Heavy.TTF]])
			LSM:Register("font", "ZSBT: PermanentMarker", [[Interface\AddOns\ZSBT\Media\Fonts\PermanentMarker-Regular.ttf]])
			LSM:Register("font", "ZSBT: Metamorphous", [[Interface\AddOns\ZSBT\Media\Fonts\Metamorphous-Regular.ttf]])
			LSM:Register("font", "ZSBT: Bungee", [[Interface\AddOns\ZSBT\Media\Fonts\Bungee-Regular.ttf]])
			LSM:Register("font", "ZSBT: Blood Hunter", [[Interface\AddOns\ZSBT\Media\Fonts\Blood Hunter TTF Demo.ttf]])
			LSM:Register("font", "ZSBT: Blood Regular", [[Interface\AddOns\ZSBT\Media\Fonts\Blood-Regular.ttf]])
			LSM:Register("font", "ZSBT: Blooddrip", [[Interface\AddOns\ZSBT\Media\Fonts\Blooddrip.ttf]])
			LSM:Register("font", "ZSBT: Bloody Terror", [[Interface\AddOns\ZSBT\Media\Fonts\Bloody Terror TTF Personal.ttf]])
			LSM:Register("font", "ZSBT: Brushed", [[Interface\AddOns\ZSBT\Media\Fonts\Brushed.ttf]])
			LSM:Register("font", "ZSBT: DarkWaters", [[Interface\AddOns\ZSBT\Media\Fonts\DarkWaters-Regular.ttf]])
			LSM:Register("font", "ZSBT: Dracutaz", [[Interface\AddOns\ZSBT\Media\Fonts\Dracutaz.ttf]])
			LSM:Register("font", "ZSBT: Edo", [[Interface\AddOns\ZSBT\Media\Fonts\edo.ttf]])
			LSM:Register("font", "ZSBT: Sketch", [[Interface\AddOns\ZSBT\Media\Fonts\Sketch.ttf]])
			LSM:Register("font", "ZSBT: AgentOrange", [[Interface\AddOns\ZSBT\Media\Fonts\AgentOrange.ttf]])
			LSM:Register("font", "ZSBT: Wedgie Regular", [[Interface\AddOns\ZSBT\Media\Fonts\Wedgie Regular.ttf]])
			LSM:Register("font", "ZSBT: ALBAS", [[Interface\AddOns\ZSBT\Media\Fonts\ALBAS___.TTF]])
			LSM:Register("font", "ZSBT: airstrike", [[Interface\AddOns\ZSBT\Media\Fonts\airstrike.ttf]])
			LSM:Register("font", "ZSBT: airstrike3d", [[Interface\AddOns\ZSBT\Media\Fonts\airstrike3d.ttf]])
			LSM:Register("font", "ZSBT: airstrikeacad", [[Interface\AddOns\ZSBT\Media\Fonts\airstrikeacad.ttf]])
			LSM:Register("font", "ZSBT: From Cartoon Blocks", [[Interface\AddOns\ZSBT\Media\Fonts\From Cartoon Blocks.ttf]])
			LSM:Register("font", "ZSBT: orange juice 2.0", [[Interface\AddOns\ZSBT\Media\Fonts\orange juice 2.0.ttf]])
			LSM:Register("font", "ZSBT: Sin City", [[Interface\AddOns\ZSBT\Media\Fonts\Sin City.ttf]])
			LSM:Register("font", "ZSBT: Zombies Brainless", [[Interface\AddOns\ZSBT\Media\Fonts\Zombies Brainless.ttf]])
			LSM:Register("font", "ZSBT: SuperAdorable", [[Interface\AddOns\ZSBT\Media\Fonts\SuperAdorable.ttf]])
			LSM:Register("font", "ZSBT: SuperShiny", [[Interface\AddOns\ZSBT\Media\Fonts\SuperShiny.ttf]])
			LSM:Register("font", "ZSBT: StoryScript Regular", [[Interface\AddOns\ZSBT\Media\Fonts\StoryScript-Regular.ttf]])
			LSM:Register("font", "ZSBT: 28 Days Later", [[Interface\AddOns\ZSBT\Media\Fonts\28 Days Later.ttf]])
			LSM:Register("font", "ZSBT: 3x5", [[Interface\AddOns\ZSBT\Media\Fonts\3x5.otf]])
			LSM:Register("font", "ZSBT: 8bitOperatorPlus8 Bold", [[Interface\AddOns\ZSBT\Media\Fonts\8bitOperatorPlus8-Bold.ttf]])
			LSM:Register("font", "ZSBT: 8bitOperatorPlus8", [[Interface\AddOns\ZSBT\Media\Fonts\8bitOperatorPlus8-Regular.ttf]])
			LSM:Register("font", "ZSBT: Create Future", [[Interface\AddOns\ZSBT\Media\Fonts\Create Future.otf]])
			LSM:Register("font", "ZSBT: KOMIKAGL", [[Interface\AddOns\ZSBT\Media\Fonts\KOMIKAGL.ttf]])
			LSM:Register("font", "ZSBT: KOMIKAX", [[Interface\AddOns\ZSBT\Media\Fonts\KOMIKAX_.ttf]])
			LSM:Register("font", "ZSBT: Pixel NES", [[Interface\AddOns\ZSBT\Media\Fonts\Pixel NES.otf]])
			LSM:Register("font", "ZSBT: Transformers Movie", [[Interface\AddOns\ZSBT\Media\Fonts\Transformers Movie.ttf]])
			LSM:Register("font", "ZSBT: air_mitalic", [[Interface\AddOns\ZSBT\Media\Fonts\air_mitalic.ttf]])
			LSM:Register("font", "ZSBT: airmill_o", [[Interface\AddOns\ZSBT\Media\Fonts\airmill_o.ttf]])
			LSM:Register("font", "ZSBT: kartoons", [[Interface\AddOns\ZSBT\Media\Fonts\kartoons.ttf]])
			LSM:Register("font", "ZSBT: kartoonsi", [[Interface\AddOns\ZSBT\Media\Fonts\kartoonsi.ttf]])
			LSM:Register("font", "ZSBT: who asks satan", [[Interface\AddOns\ZSBT\Media\Fonts\who asks satan.ttf]])
			LSM:Register("font", "ZSBT: Af Pepsi", [[Interface\AddOns\ZSBT\Media\Fonts\AfPepsi-zX0.ttf]])

			LSM:Register("font", "ZSBT: Soda Shake", [[Interface\AddOns\ZSBT\Media\Fonts\SodaShake-9MGB5.ttf]])
			LSM:Register("font", "ZSBT: Wicked Mouse", [[Interface\AddOns\ZSBT\Media\Fonts\WickedMouse-aGoK.ttf]])
			LSM:Register("sound", "ZSBT: Enter Combat", [[Interface\AddOns\ZSBT\Media\Sounds\EnterCombat.ogg]])
			LSM:Register("sound", "ZSBT: Leave Combat", [[Interface\AddOns\ZSBT\Media\Sounds\LeaveCombat.ogg]])
			LSM:Register("sound", "ZSBT: Horn", [[Interface\AddOns\ZSBT\Media\Sounds\Horn.ogg]])
			LSM:Register("sound", "ZSBT: Growl", [[Interface\AddOns\ZSBT\Media\Sounds\Growl.ogg]])
			LSM:Register("sound", "ZSBT: Finish Him", [[Interface\AddOns\ZSBT\Media\Sounds\Finish Him.ogg]])
			LSM:Register("sound", "ZSBT: First Blood", [[Interface\AddOns\ZSBT\Media\Sounds\first-blood.ogg]])
			LSM:Register("sound", "ZSBT: Double Kill", [[Interface\AddOns\ZSBT\Media\Sounds\double-kill.ogg]])
			LSM:Register("sound", "ZSBT: Killing Spree", [[Interface\AddOns\ZSBT\Media\Sounds\killing-spree.ogg]])
			LSM:Register("sound", "ZSBT: Mega Kill", [[Interface\AddOns\ZSBT\Media\Sounds\mega-kill.ogg]])
			LSM:Register("sound", "ZSBT: Godlike", [[Interface\AddOns\ZSBT\Media\Sounds\godlike.ogg]])
			LSM:Register("sound", "ZSBT: Flawless Victory", [[Interface\AddOns\ZSBT\Media\Sounds\flawless-victory.ogg]])
			LSM:Register("sound", "ZSBT: Air Horn", [[Interface\AddOns\ZSBT\Media\Sounds\air-horn.ogg]])
			LSM:Register("sound", "ZSBT: Brass Shot", [[Interface\AddOns\ZSBT\Media\Sounds\brass-shot.ogg]])
			LSM:Register("sound", "ZSBT: Dragon Roar", [[Interface\AddOns\ZSBT\Media\Sounds\dragon-roar-364481.ogg]])
			LSM:Register("sound", "ZSBT: Fatality", [[Interface\AddOns\ZSBT\Media\Sounds\fatality.ogg]])
			LSM:Register("sound", "ZSBT: Losing Horn", [[Interface\AddOns\ZSBT\Media\Sounds\losing-horn.ogg]])
			LSM:Register("sound", "ZSBT: Rampage", [[Interface\AddOns\ZSBT\Media\Sounds\rampage.ogg]])
			LSM:Register("sound", "ZSBT: Ship Horn", [[Interface\AddOns\ZSBT\Media\Sounds\ship-horn.ogg]])
			LSM:Register("sound", "ZSBT: Unstoppable", [[Interface\AddOns\ZSBT\Media\Sounds\unstoppable.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Chime 1", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-Chime1.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Chime 2", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-Chime2.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Chime 3", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-Chime3.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Chime 4", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-Chime4.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Riff 1", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-RIFF1.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Riff 2", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-RIFF2.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Riff 3", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-RIFF3.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Riff 4", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-RIFF4.ogg]])
			LSM:Register("sound", "ZSBT: Level Up Riff 5", [[Interface\AddOns\ZSBT\Media\Sounds\LevelUp\LEVEL_UP-RIFF5.ogg]])
			LSM:Register("sound", "ZSBT: Ding 1", [[Interface\AddOns\ZSBT\Media\Sounds\Ding_1.ogg]])
			LSM:Register("sound", "ZSBT: Ding 2", [[Interface\AddOns\ZSBT\Media\Sounds\Ding_2.ogg]])
			LSM:Register("sound", "ZSBT: Absorb 1", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Absorb_1.ogg]])
			LSM:Register("sound", "ZSBT: Block 1", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Block_1.ogg]])
			LSM:Register("sound", "ZSBT: Block 2", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Block_2.ogg]])
			LSM:Register("sound", "ZSBT: Block 3", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Block_3.ogg]])
			LSM:Register("sound", "ZSBT: Dodge 1", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Dodge_1.ogg]])
			LSM:Register("sound", "ZSBT: Dodge 2", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Dodge_2.ogg]])
			LSM:Register("sound", "ZSBT: Dodge 3", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Dodge_3.ogg]])
			LSM:Register("sound", "ZSBT: Parry 1", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Parry_1.ogg]])
			LSM:Register("sound", "ZSBT: Parry 2", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Parry_2.ogg]])
			LSM:Register("sound", "ZSBT: Parry 3", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Parry_3.ogg]])
			LSM:Register("sound", "ZSBT: Parry 4", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Parry_4.ogg]])
			LSM:Register("sound", "ZSBT: Parry 5", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Parry_5.ogg]])
			LSM:Register("sound", "ZSBT: Parry 6", [[Interface\AddOns\ZSBT\Media\Sounds\avoids\Parry_6.ogg]])
		end)
		local custom = self.db and self.db.profile and self.db.profile.media and self.db.profile.media.custom
		local oldPrefix = "interface\\addons\\zsbt\\media\\"
		local newPrefix = "Interface\\CustomMedia\\"
		local migratedPaths = false
		local movedFiles = {}    -- entries whose stored path was rewritten to CustomMedia
		local missingFiles = {}  -- entries whose file could not be loaded/registered
		-- LSM:Register reports missing files through the error handler even
		-- inside pcall (BugSack sees it), so check existence silently first —
		-- same API LSM itself uses, and never hand Register a dead path.
		local IsKnownFile = C_UIFileAsset and C_UIFileAsset.IsKnownFile
		local function migrateCustomPath(path)
			if type(path) ~= "string" then return path end
			local lower = path:lower()
			if lower:sub(1, #oldPrefix) == oldPrefix then
				migratedPaths = true
				return newPrefix .. path:sub(#oldPrefix + 1), true
			end
			return path
		end
		local function tryRegister(kind, name, path)
			if IsKnownFile and not IsKnownFile(path) then
				missingFiles[#missingFiles + 1] = { kind = kind, name = name, path = path }
				return
			end
			local ok = pcall(LSM.Register, LSM, kind, name, path)
			if not ok then
				missingFiles[#missingFiles + 1] = { kind = kind, name = name, path = path }
			end
		end
		local fonts = custom and custom.fonts
		if type(fonts) == "table" then
			for name, path in pairs(fonts) do
				if type(name) == "string" and name ~= "" and type(path) == "string" and path ~= "" then
					local newPath, moved = migrateCustomPath(path)
					fonts[name] = newPath
					if moved then
						movedFiles[#movedFiles + 1] = { kind = "font", name = name, path = newPath }
					end
					tryRegister("font", name, newPath)
				end
			end
		end
		local sounds = custom and custom.sounds
		if type(sounds) == "table" then
			for name, path in pairs(sounds) do
				if type(name) == "string" and name ~= "" and type(path) == "string" and path ~= "" then
					local newPath, moved = migrateCustomPath(path)
					sounds[name] = newPath
					if moved then
						movedFiles[#movedFiles + 1] = { kind = "sound", name = name, path = newPath }
					end
					tryRegister("sound", name, newPath)
				end
			end
		end
		if migratedPaths then
			print("|cff33ff99ZSBT:|r Custom media paths moved to |cffffff00Interface\\CustomMedia\\|r — move your files there once and addon updates will never delete them.")
		end
		-- These entries would have produced the LibSharedMedia "invalid
		-- font" error — own the explanation in a ZSBT popup instead.
		-- Show once per unique missing set; it resurfaces if the set
		-- changes (partial fix, newly added entries, etc.).
		local showMediaNotice = #missingFiles > 0
		if showMediaNotice and type(self.db.global) == "table" then
			local g = self.db.global
			local sig = {}
			for _, m in ipairs(missingFiles) do sig[#sig + 1] = m.path end
			table.sort(sig)
			sig = table.concat(sig, "|")
			if g.customMediaNoticeSig == sig then
				showMediaNotice = false
			else
				g.customMediaNoticeSig = sig
			end
		end
		if showMediaNotice then
			local out = {
				"Your saved custom media points at files that no longer exist where",
				"ZSBT expects them. Custom media now lives under",
				"",
				"    Interface\\CustomMedia\\",
				"",
				"so addon updates can never delete it again.",
				"",
				"Move or copy each file below to the path listed under it",
				"(keep the same subfolders — Fonts\\, Sounds\\), then /reload:",
				"",
				"MISSING FILES:",
			}
			for _, m in ipairs(missingFiles) do
				out[#out + 1] = ("  %s: %s\n      %s"):format(m.kind, m.name, m.path)
			end
			-- Sounds land in missingFiles when IsKnownFile exists; only on
			-- clients without it do moved sounds stay unverifiable.
			if not IsKnownFile then
				local missingByPath = {}
				for _, m in ipairs(missingFiles) do missingByPath[m.path] = true end
				local unverified = {}
				for _, m in ipairs(movedFiles) do
					if m.kind == "sound" and not missingByPath[m.path] then
						unverified[#unverified + 1] = m
					end
				end
				if #unverified > 0 then
					out[#out + 1] = ""
					out[#out + 1] = "SOUNDS (existence can't be verified — check these too):"
					for _, m in ipairs(unverified) do
						out[#out + 1] = ("  %s\n      %s"):format(m.name, m.path)
					end
				end
			end
			if type(ZSBT.OpenTextPopup) == "function" then
				ZSBT.OpenTextPopup(L["ZSBT — Custom Media Moved"], table.concat(out, "\n"))
			else
				print("|cff33ff99ZSBT:|r Missing custom media files — move them into |cffffff00Interface\\CustomMedia\\|r:")
				for _, m in ipairs(missingFiles) do
					print("   " .. m.kind .. ": " .. m.name .. " -> " .. m.path)
				end
			end
		end
	end

	-- Keep quick control bar profile-specific on profile switches.
	if self.db and type(self.db.RegisterCallback) == "function" then
		local function refreshQuickBar()
			if ZSBT.UI and ZSBT.UI.QuickControlBar and ZSBT.UI.QuickControlBar.Init then
				ZSBT.UI.QuickControlBar:Init()
			end
		end
		pcall(self.db.RegisterCallback, self.db, "OnProfileChanged", refreshQuickBar)
		pcall(self.db.RegisterCallback, self.db, "OnProfileCopied", refreshQuickBar)
		pcall(self.db.RegisterCallback, self.db, "OnProfileReset", refreshQuickBar)
	end

    -- Register slash commands
    self:RegisterChatCommand("zsbt", "HandleSlashCommand")

	    -- Build and register Ace3 options table (assembled in Config.lua)
	    if ZSBT.BuildOptionsTable then
	        local options = ZSBT.BuildOptionsTable()

	        		-- Inject the AceDBOptions-3.0 profiles tab into the options tree
			local AceDBOptions = LibStub("AceDBOptions-3.0", true)
			if AceDBOptions then
				local mainDb = self.db
				local function deepCopyTable(src, seen)
					if type(src) ~= "table" then return src end
					-- IMPORTANT: Never deep-copy the AceDB database object.
					-- If we clone it, the Profiles UI would operate on a detached copy and
					-- newly created profiles would not persist to SavedVariables.
					if src == mainDb then return src end
					seen = seen or {}
					if seen[src] then return seen[src] end
					local dst = {}
					seen[src] = dst
					for k, v in pairs(src) do
						dst[deepCopyTable(k, seen)] = deepCopyTable(v, seen)
					end
					local mt = getmetatable(src)
					if mt ~= nil then
						setmetatable(dst, mt)
					end
					return dst
				end
				local function wrapHandler(handler)
					if type(handler) ~= "table" then return handler end
					local h = {}
					setmetatable(h, { __index = handler })
					h.DeleteProfile = function(selfH, info, value)
						if value == "Default" then
							return
						end
						if type(handler.DeleteProfile) == "function" then
							return handler.DeleteProfile(handler, info, value)
						end
					end
					return h
				end
				local function cloneProfilesTable(t)
					local copy = deepCopyTable(t)
					if copy and copy.handler then
						copy.handler = wrapHandler(copy.handler)
					end
					return copy
				end
				local function safeGetProfilesTable(db)
					local ok, t = pcall(AceDBOptions.GetOptionsTable, AceDBOptions, db, true)
					if not ok then return nil end
					return cloneProfilesTable(t)
				end
				local function safeListProfiles(handler, info)
					if not handler or type(handler.ListProfiles) ~= "function" then return nil end
					local ok, t = pcall(handler.ListProfiles, handler, info)
					if ok and type(t) == "table" then return t end
					return nil
				end
				local function safeSetChooseArg(tbl)
					local chooseOpt = tbl and tbl.args and tbl.args.choose
					if chooseOpt then
						chooseOpt.arg = "nocurrent"
					end
				end
				local function safeRestrictDeleteDefault(tbl)
					local deleteOpt = tbl and tbl.args and tbl.args.delete
					if deleteOpt then
						deleteOpt.values = function(info)
							local profiles = safeListProfiles(info and info.handler, info)
							if type(profiles) == "table" then
								profiles["Default"] = nil
							end
							return profiles
						end
						deleteOpt.disabled = function(info)
							local profiles = info and info.option and info.option.values and info.option.values(info)
							return (type(profiles) ~= "table") or (not next(profiles))
						end
					end
				end
				-- Request the profiles options table without AceDBOptions' built-in
				-- "common" suggestions (realm/class/char/Default). We only want to show
				-- real saved profiles the user has actually created.
				local profilesTable = safeGetProfilesTable(self.db)
				if profilesTable and profilesTable.handler and profilesTable.args then
					local addon = self
					local function getCharKey()
						local name = UnitName and UnitName("player")
						local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName())
						if type(name) ~= "string" or name == "" then return nil end
						if type(realm) ~= "string" or realm == "" then realm = "UnknownRealm" end
						return name .. "-" .. realm
					end
					addon._copyFromCharKey = addon._copyFromCharKey or ""
					addon._copyCharMode = addon._copyCharMode or "merge"
					local function getSvCharTable()
						local sv = mainDb and mainDb.sv
						local ch = sv and sv.char
						if type(ch) == "table" then return ch end
						return nil
					end
					local function listCharKeys()
						local out = {}
						local ch = getSvCharTable()
						local cur = getCharKey()
						if type(ch) ~= "table" then
							return out
						end
						for k in pairs(ch) do
							if type(k) == "string" and k ~= "" and k ~= cur then
								out[k] = k
							end
						end
						return out
					end
					local function mergeMissing(dst, src)
						if type(dst) ~= "table" or type(src) ~= "table" then return end
						for k, v in pairs(src) do
							if dst[k] == nil then
								dst[k] = deepCopyTable(v)
							end
						end
					end
					local function replaceTable(dst, src)
						if type(dst) ~= "table" or type(src) ~= "table" then return end
						for k in pairs(dst) do
							dst[k] = nil
						end
						for k, v in pairs(src) do
							dst[k] = deepCopyTable(v)
						end
					end
					local function copyFromSelectedChar(copySpellRules, copyAuraRules, copyTriggers)
						local fromKey = addon._copyFromCharKey
						if type(fromKey) ~= "string" or fromKey == "" then
							if addon and addon.Print then addon:Print(L["Select a source character first."]) end
							return
						end
						local ch = getSvCharTable()
						local src = ch and ch[fromKey]
						local dst = mainDb and mainDb.char
						if type(src) ~= "table" or type(dst) ~= "table" then
							if addon and addon.Print then addon:Print(L["Source/target character data not available."]) end
							return
						end
						local mode = addon._copyCharMode
						if mode ~= "merge" and mode ~= "replace" then mode = "merge" end
						local changed = false
						if copySpellRules then
							dst.spamControl = dst.spamControl or {}
							dst.spamControl.spellRules = dst.spamControl.spellRules or {}
							local srcRules = src.spamControl and src.spamControl.spellRules
							if type(srcRules) == "table" then
								if mode == "replace" then
									replaceTable(dst.spamControl.spellRules, srcRules)
								else
									mergeMissing(dst.spamControl.spellRules, srcRules)
								end
								changed = true
							end
						end
						if copyAuraRules then
							dst.spamControl = dst.spamControl or {}
							dst.spamControl.auraRules = dst.spamControl.auraRules or {}
							local srcRules = src.spamControl and src.spamControl.auraRules
							if type(srcRules) == "table" then
								if mode == "replace" then
									replaceTable(dst.spamControl.auraRules, srcRules)
								else
									mergeMissing(dst.spamControl.auraRules, srcRules)
								end
								changed = true
							end
							dst.spamControl.debuffRules = dst.spamControl.debuffRules or {}
							local srcDRules = src.spamControl and src.spamControl.debuffRules
							if type(srcDRules) == "table" then
								if mode == "replace" then
									replaceTable(dst.spamControl.debuffRules, srcDRules)
								else
									mergeMissing(dst.spamControl.debuffRules, srcDRules)
								end
								changed = true
							end
						end
						if copyTriggers then
							dst.triggers = dst.triggers or { enabled = true, items = {} }
							dst.triggers.items = dst.triggers.items or {}
							local srcTrig = src.triggers
							local srcItems = srcTrig and srcTrig.items
							if type(srcItems) == "table" then
								if mode == "replace" then
									dst.triggers.enabled = (srcTrig and srcTrig.enabled ~= false) and true or false
									dst.triggers.items = deepCopyTable(srcItems)
								changed = true
								else
									local existing = {}
									for _, t in ipairs(dst.triggers.items) do
										if type(t) == "table" then
											local id = t.id or t._key
											if id ~= nil then existing[tostring(id)] = true end
										end
									end
									for _, t in ipairs(srcItems) do
										if type(t) == "table" then
											local id = t.id or t._key
											if id == nil or existing[tostring(id)] ~= true then
												dst.triggers.items[#dst.triggers.items + 1] = deepCopyTable(t)
												changed = true
											end
										end
									end
								end
							end
						end
						if changed then
							if copyTriggers and ZSBT and type(ZSBT.RefreshTriggersTab) == "function" then
								pcall(ZSBT.RefreshTriggersTab)
							end
							local ACR2 = LibStub("AceConfigRegistry-3.0", true)
							if ACR2 then
								pcall(function() ACR2:NotifyChange("ZSBT_SpellRules") end)
								pcall(function() ACR2:NotifyChange("ZSBT_BuffRules") end)
								pcall(function() ACR2:NotifyChange("ZSBT_DebuffRules") end)
								pcall(function() ACR2:NotifyChange("ZSBT") end)
							end
							if addon and addon.Print then addon:Print(L["Copied rules/triggers from "] .. tostring(fromKey) .. " (" .. tostring(mode) .. ").") end
						end
					end

					profilesTable.args.zsbtPresetProfiles = {
						type = "group",
						name = L["Preset Profiles"],
						order = 999,
						inline = true,
						args = {
						desc = {
							type = "description",
							name = L["Restore shipped preset profiles (layouts) to their defaults. This only modifies the preset profile itself and does not change which profile you currently have selected."],
							order = 1,
							width = "full",
						},
						resetMelee = {
							type = "execute",
							name = L["Reset Preset: Melee"],
							order = 2,
							width = "full",
							func = function()
								if ZSBT and ZSBT.Presets and ZSBT.Presets.ResetPreset then
									ZSBT.Presets.ResetPreset("Melee")
									if addon and addon.Print then addon:Print(L["Reset preset: Melee"]) end
								end
							end,
						},
						resetRanged = {
							type = "execute",
							name = L["Reset Preset: Ranged"],
							order = 3,
							width = "full",
							func = function()
								if ZSBT and ZSBT.Presets and ZSBT.Presets.ResetPreset then
									ZSBT.Presets.ResetPreset("Ranged")
									if addon and addon.Print then addon:Print(L["Reset preset: Ranged"]) end
								end
							end,
						},
						resetTank = {
							type = "execute",
							name = L["Reset Preset: Tank"],
							order = 4,
							width = "full",
							func = function()
								if ZSBT and ZSBT.Presets and ZSBT.Presets.ResetPreset then
									ZSBT.Presets.ResetPreset("Tank")
									if addon and addon.Print then addon:Print(L["Reset preset: Tank"]) end
								end
							end,
						},
						resetHealer = {
							type = "execute",
							name = L["Reset Preset: Healer"],
							order = 5,
							width = "full",
							func = function()
								if ZSBT and ZSBT.Presets and ZSBT.Presets.ResetPreset then
									ZSBT.Presets.ResetPreset("Healer")
									if addon and addon.Print then addon:Print(L["Reset preset: Healer"]) end
								end
							end,
						},
						resetPetClass = {
							type = "execute",
							name = L["Reset Preset: Pet Class"],
							order = 6,
							width = "full",
							func = function()
								if ZSBT and ZSBT.Presets and ZSBT.Presets.ResetPreset then
									ZSBT.Presets.ResetPreset("PetClass")
									if addon and addon.Print then addon:Print(L["Reset preset: Pet Class"]) end
								end
							end,
						},
					},
				}

				profilesTable.args.zsbtCopyCharData = {
					type = "group",
					name = L["Copy Rules / Triggers"],
					order = 998,
					inline = true,
					args = {
						desc = {
							type = "description",
							name = L["Copy per-character Spell Rules, Buff Rules, and Triggers into your current character. Profiles do not include these items."],
							order = 1,
							width = "full",
						},
						fromChar = {
							type = "select",
							name = L["Copy From Character"],
							order = 2,
							width = "full",
							values = function() return listCharKeys() end,
							get = function() return addon._copyFromCharKey end,
							set = function(_, v) addon._copyFromCharKey = tostring(v or "") end,
						},
						mode = {
							type = "select",
							name = L["Copy Mode"],
							order = 3,
							width = "full",
							values = { merge = L["Merge (add missing)"], replace = "Replace" },
							get = function() return addon._copyCharMode end,
							set = function(_, v) addon._copyCharMode = tostring(v or "merge") end,
						},
						copySpellRules = {
							type = "execute",
							name = L["Copy Spell Rules"],
							order = 10,
							width = "full",
							func = function() copyFromSelectedChar(true, false, false) end,
						},
						copyAuraRules = {
							type = "execute",
							name = L["Copy Buff Rules"],
							order = 11,
							width = "full",
							func = function() copyFromSelectedChar(false, true, false) end,
						},
						copyTriggers = {
							type = "execute",
							name = L["Copy Triggers"],
							order = 12,
							width = "full",
							func = function() copyFromSelectedChar(false, false, true) end,
						},
						copyAll = {
							type = "execute",
							name = L["Copy All (Rules + Triggers)"],
							order = 13,
							width = "full",
							func = function() copyFromSelectedChar(true, true, true) end,
						},
					},
				}

				safeSetChooseArg(profilesTable)
				safeRestrictDeleteDefault(profilesTable)
				profilesTable.order = 100
				profilesTable.name = L["|cFFFFD100DB Profiles|r"]
				ZSBT._profilesTable = profilesTable
				Addon:InjectDBProfilesOptions(options)
			end
		end
		local ACR = LibStub("AceConfig-3.0", true)
		local ACD = LibStub("AceConfigDialog-3.0", true)
		if not ACR or not ACD then
			self:Print(L["|cFFFF4444ZSBT config libraries are missing.|r"])
			self:Print(L["This usually means you installed a no-lib build or the addon was installed incompletely."])
			self:Print(L["Fix: reinstall ZSBT with embedded libraries, or install the standalone 'Ace3' addon."])
			return
		end
		ACR:RegisterOptionsTable("ZSBT", options)
		self.configDialog = ACD

        -- Set the default size for the config dialog
        self.configDialog:SetDefaultSize("ZSBT", ZSBT.CONFIG_WIDTH,
                                         ZSBT.CONFIG_HEIGHT)

		-- Apply Strike Silver color scheme to config frame
		if ZSBT.ApplyStrikeSilverStyling then
			ZSBT.ApplyStrikeSilverStyling()
		end

		-- Register Spell Rules Manager as a separate config window
		if ZSBT.BuildSpellRulesOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_SpellRules", function()
				return ZSBT.BuildSpellRulesOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_SpellRules", 760, 620)
		end

		if ZSBT.BuildBuffRulesOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_BuffRules", function()
				return ZSBT.BuildBuffRulesOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_BuffRules", 760, 620)
		end

		if ZSBT.BuildDebuffRulesOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_DebuffRules", function()
				return ZSBT.BuildDebuffRulesOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_DebuffRules", 760, 620)
		end

		if ZSBT.BuildSpellRuleEditorOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_SpellRuleEditor", function()
				return ZSBT.BuildSpellRuleEditorOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_SpellRuleEditor", 520, 420)
		end

		if ZSBT.BuildBuffRuleEditorOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_BuffRuleEditor", function()
				return ZSBT.BuildBuffRuleEditorOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_BuffRuleEditor", 520, 470)
		end

		if ZSBT.BuildDebuffRuleEditorOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_DebuffRuleEditor", function()
				return ZSBT.BuildDebuffRuleEditorOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_DebuffRuleEditor", 520, 470)
		end

		if ZSBT.BuildTriggerEditorOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_TriggerEditor", function()
				return ZSBT.BuildTriggerEditorOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_TriggerEditor", 560, 520)
		end

		if ZSBT.BuildResourceCounterOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_ResourceCounter", function()
				return ZSBT.BuildResourceCounterOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_ResourceCounter", 560, 620)
		end

		if ZSBT.BuildDebugOptionsTable then
			ACR:RegisterOptionsTable("ZSBT_Debug", function()
				return ZSBT.BuildDebugOptionsTable()
			end)
			self.configDialog:SetDefaultSize("ZSBT_Debug", 620, 520)
		end
	end

    self:Print("|cFF00CC66" .. ZSBT.ADDON_TITLE .. L["|r |cFF808C9Ev"] .. ZSBT.VERSION ..
                   L["|r loaded. Type |cFF00CC66/zsbt|r to configure."] ..
                   " |cFF888888[" .. GetLocale() .. "]|r")
end

------------------------------------------------------------------------
-- OnEnable: Fires when addon is enabled (after PLAYER_LOGIN)
------------------------------------------------------------------------
function Addon:OnEnable()
    local masterEnabled = self.db and self.db.profile and
                              self.db.profile.general and
                              self.db.profile.general.enabled == true

	pcall(function()
		local existingHandle = ZSBT._lcpConsumerHandle
		local LibStub = _G.LibStub
		if not LibStub then return end
		local LCP = LibStub("LibCombatPulse-1.0", true)
		if not (LCP and LCP.NewConsumer) then return end
		if existingHandle and type(LCP._consumers) == "table" and LCP._consumers["ZSBT"] then
			return
		end
		-- Enable cutover: ZSBT consumes parser events via LibCombatPulse forwarder.
		if not ZSBT._lcpForwarderHandle then
			-- One reusable dispatch closure: the forwarder runs per combat
			-- event, so no per-call allocation.
			local fwdParser, fwdEv
			local function fwdCall() return fwdParser:ProcessEvent(fwdEv) end
			ZSBT._lcpForwarderHandle = LCP:NewConsumer("ZSBT_FORWARDER", {
				OnEvent = function(ev)
					if type(ev) ~= "table" then return end
					local dir = ev.direction
					local parser = (dir == "incoming" and ZSBT.Parser and ZSBT.Parser.Incoming)
						or (dir == "outgoing" and ZSBT.Parser and ZSBT.Parser.Outgoing) or nil
					if not (parser and parser.ProcessEvent) then return end
					-- The library dispatches under pcall: without xpcall here a
					-- throw anywhere in the display path vanishes silently.
					fwdParser, fwdEv = parser, ev
					local ok, err = xpcall(fwdCall, ZSBT.SilentErrorHandler)
					if not ok and ZSBT.ReportSilentError then
						ZSBT.ReportSilentError(tostring(dir) .. ":" .. tostring(ev.eventType), err)
					end
				end,
			}, {
				enableCombat = true,
				enableProgress = true,
				enableInterrupts = true,
				enableCooldowns = true,
				minConfidence = "LOW",
			})
			ZSBT._lcpCutoverEnabled = true
		end
		ZSBT._lcpSampleLastAt = ZSBT._lcpSampleLastAt or 0
		local channelDbg = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("lcp")) or 0
		local legacyDbg = (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and ZSBT.db.profile.diagnostics.debugLevel) or 0
		if (tonumber(channelDbg) or 0) >= 5 or (tonumber(legacyDbg) or 0) >= 5 then
			if Addon and Addon.Print and not ZSBT._lcpDbgRegisteredPrintDone then
				ZSBT._lcpDbgRegisteredPrintDone = true
				Addon:Print(L["LibCombatPulse consumers active (cutover enabled)."])
			end
		end
		ZSBT._lcpConsumerHandle = LCP:NewConsumer("ZSBT", {
			OnEvent = function(ev)
				local channelDbg = (Addon and Addon.GetDebugLevel and Addon:GetDebugLevel("lcp")) or 0
				local legacyDbg = (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics and ZSBT.db.profile.diagnostics.debugLevel) or 0
				if (tonumber(channelDbg) or 0) < 5 and (tonumber(legacyDbg) or 0) < 5 then return end
				local tNow = (GetTime and GetTime()) or 0
				if (tNow - (ZSBT._lcpSampleLastAt or 0)) < 0.75 then return end
				ZSBT._lcpSampleLastAt = tNow
				if Addon and Addon.Print then
					local function safeStr(v)
						if v == nil then return "nil" end
						if type(v) ~= "string" then return tostring(v) end
						if ZSBT.IsSafeString and ZSBT.IsSafeString(v) then return v end
						return "<secret>"
					end
					local function safeNum(v)
						if v == nil then return "nil" end
						if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(v) then return tostring(v) end
						local n = tonumber(v)
						if ZSBT.IsSafeNumber and ZSBT.IsSafeNumber(n) then return tostring(n) end
						return safeStr(v)
					end
					local kind = ev and ev.kind
					local et = ev and ev.eventType
					local dir = ev and ev.direction
					local parts = {}
					parts[#parts + 1] = "LCP"
					parts[#parts + 1] = "kind=" .. safeStr(kind)
					parts[#parts + 1] = "type=" .. safeStr(et)
					parts[#parts + 1] = "dir=" .. safeStr(dir)
					if kind == "damage" or kind == "heal" then
						parts[#parts + 1] = "amt=" .. safeNum(ev.amount)
						parts[#parts + 1] = "amtText=" .. safeStr(ev.amountText)
						parts[#parts + 1] = "spellId=" .. safeNum(ev.spellId)
						parts[#parts + 1] = "tgt=" .. safeStr(ev.targetName)
						parts[#parts + 1] = "crit=" .. safeStr(ev.isCrit)
						parts[#parts + 1] = "per=" .. safeStr(ev.isPeriodic)
						parts[#parts + 1] = "src=" .. safeStr(ev.amountSource)
						parts[#parts + 1] = "conf=" .. safeStr(ev.confidence)
					elseif kind == "miss" then
						parts[#parts + 1] = "spellId=" .. safeNum(ev.spellId)
						parts[#parts + 1] = "tgt=" .. safeStr(ev.targetName)
						parts[#parts + 1] = "missType=" .. safeStr(ev.missType)
						parts[#parts + 1] = "miss=" .. safeStr(ev.amountText)
						parts[#parts + 1] = "src=" .. safeStr(ev.amountSource)
						parts[#parts + 1] = "conf=" .. safeStr(ev.confidence)
					elseif kind == "cooldown_ready" then
						parts[#parts + 1] = "spellId=" .. safeNum(ev.spellId)
						parts[#parts + 1] = "spell=" .. safeStr(ev.spellName)
						parts[#parts + 1] = "method=" .. safeStr(ev.method)
						parts[#parts + 1] = "conf=" .. safeStr(ev.confidence)
					elseif kind == "aura_gain" or kind == "aura_fade" then
						parts[#parts + 1] = "spellId=" .. safeNum(ev.spellId)
						parts[#parts + 1] = "spell=" .. safeStr(ev.spellName)
						parts[#parts + 1] = "src=" .. safeStr(ev.source)
						parts[#parts + 1] = "conf=" .. safeStr(ev.confidence)
					elseif kind == "interrupt" or kind == "cast_stop" then
						parts[#parts + 1] = "spellId=" .. safeNum(ev.spellId)
						parts[#parts + 1] = "spell=" .. safeStr(ev.spellName)
						parts[#parts + 1] = "tgt=" .. safeStr(ev.targetName)
						parts[#parts + 1] = "conf=" .. safeStr(ev.confidence)
					else
						parts[#parts + 1] = "spellId=" .. safeNum(ev and ev.spellId)
						parts[#parts + 1] = "tgt=" .. safeStr(ev and ev.targetName)
						parts[#parts + 1] = "conf=" .. safeStr(ev and ev.confidence)
					end
					Addon:Print(table.concat(parts, " "))
				end
			end,
		}, {
			enableCombat = true,
			enableProgress = true,
			enableInterrupts = true,
			enableCooldowns = true,
			minConfidence = "LOW",
		})
	end)

    -- Always init core once (safe, no-op skeleton)
    if ZSBT.Core and ZSBT.Core.Init then ZSBT.Core:Init() end

    -- CRITICAL: Use PLAYER_ENTERING_WORLD to defer parser enable
    -- This event ALWAYS fires outside combat and after all protected loading is complete
    local enableFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("INIT.en")
    enableFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    enableFrame:SetScript("OnEvent", function(self, event)
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")

        -- UI: initialize quick control bar after UIParent is ready.
        if ZSBT.UI and ZSBT.UI.QuickControlBar and ZSBT.UI.QuickControlBar.Init then
            ZSBT.UI.QuickControlBar:Init()
        end

        if masterEnabled then
            if ZSBT.Core and ZSBT.Core.Enable then ZSBT.Core:Enable() end

            -- Enable parsers with combat lockdown protection
            local success = EnableParsers()
            if not success then
                Addon:Print(L["In combat - ZSBT will fully enable after combat ends."])
            end
        else
            -- Respect saved disabled state
            DisableParsers()
            if ZSBT.Core and ZSBT.Core.Disable then ZSBT.Core:Disable() end
        end
    end)

	-- Apply merge-only class/spec templates on spec change (optional)
	local specFrame = (ZSBT.Perf and ZSBT.Perf.frame or CreateFrame)("INIT.spec")
	specFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
	specFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
	specFrame:SetScript("OnEvent", function(_, evt, unit)
		if unit and unit ~= "player" then return end
		local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
		local tpl = sc and sc.templates
		if tpl and tpl.applyAllSpecs == true then return end
		if tpl and tpl.autoApplyOnSpecChange == true then
			if ZSBT.ApplyCurrentClassSpecTemplates_Merge then
				ZSBT.ApplyCurrentClassSpecTemplates_Merge()
			end
			local ACR = LibStub("AceConfigRegistry-3.0", true)
			if ACR then
				ACR:NotifyChange("ZSBT_SpellRules")
				ACR:NotifyChange("ZSBT_BuffRules")
				ACR:NotifyChange("ZSBT")
			end
		end
	end)
end

------------------------------------------------------------------------
-- OnDisable: Fires when addon is disabled
------------------------------------------------------------------------
function Addon:OnDisable()
    DisableParsers()
    if ZSBT.Core and ZSBT.Core.Disable then ZSBT.Core:Disable() end
end
-- Walks the audit ring and correlates emit decisions ("AUD ... pid=N")
-- with what actually rendered ("AUDRNDR tid=N") and merge flushes
-- ("AUDMRG tids=..."). Confidence is a count, not a vibe: every emit
-- should become exactly one screen line, and the rendered spellId/icon
-- should match the sid the wound was attributed to.
function Addon:HandleAuditReport()
	local diag = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
	local log = type(diag) == "table" and diag.auditLog or nil
	if type(log) ~= "table" or #log == 0 then
		self:Print("Audit ring is empty — '/zsbt audit' on, fight, then '/zsbt arep'.")
		return
	end

	local emits, renders, merges = {}, {}, {}
	local rejects = {}
	local secretSkipped = 0
	for i = 1, #log do
		local line = log[i]
		-- Secret strings can land in the ring (e.g. an audit field carrying
		-- a secret amount); type() still says "string" but match() under
		-- taint hard-errors. Skip and count them.
		if type(line) == "string" and ZSBT.IsSafeString and not ZSBT.IsSafeString(line) then
			secretSkipped = secretSkipped + 1
			line = nil
		end
		if type(line) == "string" then
			local lts, rest = line:match("^(%S+)%s+(.*)$")
			lts = tonumber(lts) or 0
			if rest then
				if rest:match("^AUD ht=") then
					-- Prefer tid (monotonic, unique) over pid (recycled
					-- rawPipe registry id); old lines only have pid.
					local pid = rest:match(" tid=(%S+)$") or rest:match(" pid=(%S+)$")
					local sid = rest:match(" sid=(%S+)")
					if pid and pid ~= "nil" then
						emits[#emits + 1] = {
							ts = lts, pid = pid, sid = sid,
							bind = rest:match(" bind=(%S+)"),
							school = rest:match(" school=(%S+)"),
						}
					end
				elseif rest:match("^AUDRNDR") then
					renders[#renders + 1] = {
						ts = lts,
						tid = rest:match("tid=(%S+)"),
						sid = rest:match(" sid=(%S+)"),
						stream = rest:match("stream=(%S+)"),
						icon = rest:match("icon=(%S+)"),
						text = rest:match(" text=(.+)$"),
					}
				elseif rest:match("^AUDMRG") then
					merges[#merges + 1] = {
						ts = lts,
						tids = rest:match("tids=(%S+)"),
						sid = rest:match(" sid=(%S+)"),
						cnt = tonumber(rest:match("cnt=(%d+)")) or 0,
						text = rest:match(" text=(.+)$"),
					}
				elseif rest:match("^AUDD reason=") then
					-- Gate refusals: a binding that keeps trying to claim and
					-- keeps getting rejected is the dishonesty pressure signal —
					-- counted per reason + sid so it persists like evidence.
					rejects[#rejects + 1] = {
						ts = lts,
						reason = rest:match("reason=(%S+)"),
						sid = rest:match("spellId=(%S+)") or rest:match(" sid=(%S+)"),
						ret = rest:match("ret=(%S+)"),
					}
				end
			end
		end
	end

	-- Pair a render tid to the nearest emit with the same pid within a
	-- short window (pipeIds recycle, so proximity disambiguates).
	local function pairEmit(pid, rts)
		local best, bestDt = nil, 3.0
		for _, e in ipairs(emits) do
			if e.pid == pid then
				local dt = math.abs(e.ts - rts)
				if dt <= bestDt then best, bestDt = e, dt end
			end
		end
		return best
	end

	local paired, sidMatch, sidLost, sidChanged, sidResolved = 0, 0, 0, 0, 0
	local unverifiable = 0
	local incoming, noncombat, orphanOut = 0, 0, 0
	local anomalies = {}
	local pairedEmit = {}

	local function classify(render, tid, label)
		local e = pairEmit(tid, render.ts)
		if not e then
			if render.stream == "incoming" then
				incoming = incoming + 1
			else
				orphanOut = orphanOut + 1
				anomalies[#anomalies + 1] = ("  %.3f %s tid=%s sid=%s — no emit near pid (rendered without a matching decision)")
					:format(render.ts, label, tostring(tid), tostring(render.sid))
			end
			return
		end
		paired = paired + 1
		pairedEmit[e] = true
		local esid, rsid = e.sid or "nil", render.sid or "nil"
		if esid == rsid then
			sidMatch = sidMatch + 1
			e.outcome = "ok"
		elseif rsid == "nil" then
			-- Pet renders carry no spell identity by design ("Pet 1234"
			-- text, no icon) — sid=nil isn't lost, it's unverifiable.
			if type(e.bind) == "string" and e.bind:sub(1, 4) == "pet:" then
				unverifiable = unverifiable + 1
				e.outcome = "unverifiable"
			else
				sidLost = sidLost + 1
				e.outcome = "lost"
				anomalies[#anomalies + 1] = ("  %.3f %s emit pid=%s sid=%s -> render sid=nil (identity lost en route)")
					:format(render.ts, label, tostring(tid), tostring(esid))
			end
		elseif esid == "nil" then
			sidResolved = sidResolved + 1
			e.outcome = "late"
		else
			sidChanged = sidChanged + 1
			e.outcome = "changed"
			anomalies[#anomalies + 1] = ("  %.3f %s emit pid=%s sid=%s -> render sid=%s (WRONG ICON)")
				:format(render.ts, label, tostring(tid), tostring(esid), tostring(rsid))
		end
	end

	for _, r in ipairs(renders) do
		if not r.tid or r.tid == "nil" then
			if r.stream == "incoming" then
				incoming = incoming + 1
			else
				noncombat = noncombat + 1
			end
		else
			classify(r, r.tid, "render")
		end
	end
	local mergeContrib = 0
	for _, m in ipairs(merges) do
		if type(m.tids) == "string" then
			for tid in m.tids:gmatch("[^,]+") do
				mergeContrib = mergeContrib + 1
				classify({ ts = m.ts, sid = m.sid, stream = "outgoing" }, tid, "merge")
			end
		end
	end

	local unrendered = 0
	for _, e in ipairs(emits) do
		if not pairedEmit[e] then unrendered = unrendered + 1 end
	end

	-- Learner evidence: fold this session's emit outcomes into persisted
	-- per-binding counters (same ratchet pattern as learnedSpellSchools —
	-- accumulates across fights and /reload). "ok" means the rendered line
	-- carried the binding's identity; lost/changed/late count the ways a
	-- claim can fail downstream; unrendered = claimed but never displayed.
	-- Generics also aggregate by school for discovery — a recurring
	-- generic:<school> burst is a binding the learner should have made.
	local prof = ZSBT.db and ZSBT.db.profile
	local evd = nil
	if type(prof) == "table" then
		prof.learnerEvidence = prof.learnerEvidence or {}
		evd = prof.learnerEvidence
	end
	if evd then
		for _, e in ipairs(emits) do
			local keys = {}
			local k = e.bind
			if type(k) == "string" and k ~= "" and k ~= "nil" then
				keys[#keys + 1] = k
			else
				keys[1] = "generic"
			end
			if keys[1] == "generic" and type(e.school) == "string"
				and e.school ~= "nil" then
				keys[#keys + 1] = "generic:" .. e.school
			end
			for _, key in ipairs(keys) do
				local rec = evd[key]
				if type(rec) ~= "table" then
					rec = { n = 0, ok = 0, lost = 0, changed = 0, late = 0, unrendered = 0, unverifiable = 0 }
					evd[key] = rec
				end
				-- Legacy records predate the unverifiable field.
				rec.unverifiable = rec.unverifiable or 0
				rec.n = rec.n + 1
				if e.outcome == "ok" then rec.ok = rec.ok + 1
				elseif e.outcome == "lost" then rec.lost = rec.lost + 1
				elseif e.outcome == "changed" then rec.changed = rec.changed + 1
				elseif e.outcome == "late" then rec.late = rec.late + 1
				elseif e.outcome == "unverifiable" then rec.unverifiable = rec.unverifiable + 1
				else rec.unrendered = rec.unrendered + 1 end
			end
		end
		-- Honesty pressure: gate refusals keyed by reason+sid live in the
		-- same table as plain counters (number values, not records) so the
		-- print layer can distinguish them from binding records.
		for _, r in ipairs(rejects) do
			local key
			if r.reason == "DOTDISAMBIG" then
				if r.ret == "nil" or r.ret == nil then
					key = "disambig_forfeit"
				else
					key = "disambig_win:" .. tostring(r.ret)
				end
			else
				key = "rej:" .. tostring(r.reason) .. ":" .. tostring(r.sid)
			end
			evd[key] = (type(evd[key]) == "number" and evd[key]) or 0
			evd[key] = evd[key] + 1
		end
	end

	-- Persist alongside the ring so the report survives /reload for
	-- post-fight review (same pattern as auditLog itself).
	local out = {}
	local function say(s)
		out[#out + 1] = s
		self:Print(s)
	end
	say(("auditreport: ring=%d emits=%d renders=%d merges=%d")
		:format(#log, #emits, #renders, #merges))
	say(("  paired=%d: sid match=%d  lost=%d  changed=%d  resolved-late=%d  unverifiable=%d")
		:format(paired, sidMatch, sidLost, sidChanged, sidResolved, unverifiable))
	say(("  unpaired: incoming=%d (no emit records)  orphan=%d  noncombat=%d")
		:format(incoming, orphanOut, noncombat))
	say(("  merge contributors=%d  unrendered emits=%d (vetoed/suppressed/approx)")
		:format(mergeContrib, unrendered))
	if secretSkipped > 0 then
		say(("  skipped %d secret ring entries (unmatchable under taint)"):format(secretSkipped))
	end
	if evd then
		local ranked = {}
		for key, rec in pairs(evd) do
			if type(rec) == "table" and type(rec.n) == "number" and rec.n > 0 then
				ranked[#ranked + 1] = { key = key, rec = rec }
			end
		end
		table.sort(ranked, function(a, b) return a.rec.n > b.rec.n end)
		if #ranked > 0 then
			say("  learner evidence (lifetime):")
			for i = 1, math.min(#ranked, 10) do
				local r = ranked[i]
				say(("    %s claims=%d ok=%d lost=%d changed=%d late=%d unrendered=%d unverifiable=%d")
					:format(r.key, r.rec.n, r.rec.ok, r.rec.lost, r.rec.changed, r.rec.late, r.rec.unrendered, r.rec.unverifiable or 0))
			end
		end
		-- Honesty pressure: plain counters (gate refusals, disambig
		-- forfeits/wins) — a binding's rejection rate over time.
		local pr = {}
		for key, v in pairs(evd) do
			if type(v) == "number" and v > 0 then pr[#pr + 1] = { key = key, n = v } end
		end
		table.sort(pr, function(a, b) return a.n > b.n end)
		if #pr > 0 then
			say("  honesty pressure (gate refusals + disambig, lifetime):")
			for i = 1, math.min(#pr, 10) do
				say(("    %s = %d"):format(pr[i].key, pr[i].n))
			end
		end
	end
	if #anomalies > 0 then
		say("  anomalies:")
		for i = 1, math.min(#anomalies, 10) do
			say(anomalies[i])
		end
		if #anomalies > 10 then
			say(("  ...and %d more"):format(#anomalies - 10))
		end
	end
	diag.auditReport = out
end

-- Slash Command Router
------------------------------------------------------------------------
function Addon:HandleSlashCommand(input)
	local cmd, nextPos = self:GetArgs(input, 1)
	local rest = ""
	if type(input) == "string" and type(nextPos) == "number" and nextPos ~= 1e9 then
		rest = input:sub(nextPos)
		rest = rest:gsub("^%s+", "")
	end

	if not cmd or cmd == "" then
		-- /zsbt opens the config shell. Period. The classic AceConfig UI
		-- is DISABLED (see OpenConfig below) — do not re-add a route to it.
		if ZSBT.ConfigShell then
			ZSBT.ConfigShell:Toggle()
		else
			self:Print(L["Config shell not loaded."])
		end
		return
	end

    cmd = cmd:lower()

    if cmd == "minimap" then
		local mm = ZSBT.Core and ZSBT.Core.Minimap
		if not (mm and (mm.SetHidden or mm.UpdateVisibility)) then
			self:Print(L["Minimap button module not available."])
			return
		end
		if mm.Init then
			mm:Init()
		end
		local g = ZSBT.db.profile.general
		g.minimap.hide = not g.minimap.hide
		if mm.SetHidden then
			mm:SetHidden(g.minimap.hide)
		else
			mm:UpdateVisibility()
		end
		self:Print((L["Minimap button %s."]):format(g.minimap.hide and "hidden" or "shown"))
		return
	end

    if cmd == "debug" then
        self:HandleDebugCommand(rest)
        return
    elseif cmd == "cddebug" then
        self:HandleCooldownDebugCommand(rest)
        return
    elseif cmd == "reset" then
        self:HandleResetCommand()
        return
    elseif cmd == "version" then
        self:Print(ZSBT.ADDON_TITLE .. L[" v"] .. ZSBT.VERSION)
        return
    elseif cmd == "auratest" then
        if ZSBT.Core and ZSBT.Core.RunAuraTest then
            ZSBT.Core:RunAuraTest()
        end
        return
    elseif cmd == "utprobe" then
        if ZSBT.Core and ZSBT.Core.RunUTProbe then
            ZSBT.Core:RunUTProbe()
        end
        return
    elseif cmd == "uttrace" then
        if ZSBT.Core then
            ZSBT.Core._utTrace = not ZSBT.Core._utTrace
            self:Print("UT trace " .. (ZSBT.Core._utTrace and "ON" or "OFF")
                .. " — prints every announcer decision to chat.")
        end
        return
    elseif cmd == "restorefct" then
        if ZSBT.Core and ZSBT.Core.RestoreBlizzardFCT then
            local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
            if g then g.hideBlizzardFCT = false end
            ZSBT.Core:RestoreBlizzardFCT(true)
            self:Print(L["Restored Blizzard Floating Combat Text settings."])
        end
        return
    elseif cmd == "ctprobe" then
        self:HandleCTProbeCommand(rest)
        return
    elseif cmd == "ctwatch" then
        if ZSBT.Core and ZSBT.Core.FCTWatchCommand then
            ZSBT.Core:FCTWatchCommand(rest, function(s) self:Print(s) end)
        else
            self:Print("FCT watch not loaded.")
        end
        return
    elseif cmd == "perf" then
        local perf = ZSBT.Perf
        if not perf then self:Print("perf: harness not loaded") return end
        local arg = (type(rest) == "string" and rest:lower():match("^%s*(.-)%s*$")) or ""
        if arg == "on" or arg == "1" or arg == "start" then
            perf.on = true
            -- Also enable the diagnostics "perf" channel so the existing
            -- UI.*/PE.* PerfBegin/End spans light up — one flag, all surfaces.
            if self.HandleDebugCommand then self:HandleDebugCommand("perf 3") end
            self:Print("perf tracing ON — reproduce the issue, then /zsbt perf report")
        elseif arg == "off" or arg == "0" or arg == "stop" then
            perf.on = false
            if self.HandleDebugCommand then self:HandleDebugCommand("perf 0") end
            self:Print("perf tracing OFF")
        elseif arg == "reset" then
            perf:reset()
            self:Print("perf stats cleared")
        else
            perf:report(function(s) self:Print(s) end)
            self:Print("perf tracing is " .. (perf.on and "ON" or "OFF") .. " — /zsbt perf on/off/reset/report")
        end
        return
    elseif cmd == "filter" then
        self:HandleFilterCommand(rest)
        return
    elseif cmd == "errors" then
        local diag = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
        if (rest or ""):lower() == "clear" then
            if type(diag) == "table" then diag.errorLog = {} end
            ZSBT._silentErrNotified = nil
            self:Print("Error log cleared.")
            return
        end
        local log = diag and diag.errorLog
        if type(log) ~= "table" or #log == 0 then
            self:Print("No caught errors recorded.")
            return
        end
        for i, e in ipairs(log) do
            if type(e) == "table" then
                local ts = (date and e.at and e.at > 0) and date("%m-%d %H:%M:%S", e.at) or "?"
                self:Print(("%d) [%s] %s x%d"):format(i, ts, tostring(e.where), e.count or 1))
                for line in tostring(e.msg):gmatch("[^\n]+") do self:Print("    " .. line) end
            end
        end
        self:Print("/zsbt errors clear — wipe the log")
        return
    elseif cmd == "ucdrop" then
        local r = rest and rest:lower() or ""
        if r == "rep" or r == "report" then
            local diag = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
            local log = diag and diag.ucdropLog
            if type(log) ~= "table" or #log == 0 then
                self:Print("UC_DROP log empty — /zsbt ucdrop, reproduce, then /zsbt ucdrop rep")
            else
                local first = math.max(1, #log - 79)
                for i = first, #log do self:Print(tostring(log[i])) end
                if first > 1 then self:Print(("(%d earlier lines trimmed)"):format(first - 1)) end
            end
            return
        end
        ZSBT._ucDropTrace = not (ZSBT._ucDropTrace == true)
        if ZSBT._ucDropTrace == true then
            local diag = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
            if type(diag) == "table" then diag.ucdropLog = {} end
        end
        self:Print("UC_DROP trace " .. (ZSBT._ucDropTrace and "ON" or "OFF"))
        return
    elseif cmd == "sb" then
        if rest:lower():find("win") and ZSBT.Spellbook
            and ZSBT.Spellbook.DumpWindow then
            ZSBT.Spellbook:DumpWindow()
        elseif ZSBT.Spellbook and ZSBT.Spellbook.Dump then
            ZSBT.Spellbook:Dump(function(s) self:Print(s) end,
                rest:lower():find("all") ~= nil)
        else
            self:Print("Spellbook layer unavailable.")
        end
        return
    elseif cmd == "clearlearned" then
        -- Wipe learned attribution so the book-derived values carry the
        -- load: persisted school/tick tables plus the collector's runtime
        -- EMA/vote state. Taught spells and module tables are untouched.
        local prof = ZSBT.db and ZSBT.db.profile
        if type(prof) == "table" then
            prof.learnedSpellSchools = nil
            prof.learnedTickAmounts = nil
            prof.learnedDotPeriods = nil
            prof.learnerEvidence = nil
            prof.learnedProcDots = nil
        end
        local col = ZSBT.Parser and ZSBT.Parser.EventCollector
        if type(col) == "table" then
            col._learnedSpellSchool = {}
            col._schoolVotes = {}
            col._dotTickState = {}
            col._dotTickAmounts = {}
            col._flightBySid = {}
            col._wandFlight = nil
            col._wandSchool = nil
            col._wandVotes = nil
        end
        self:Print("Learned attribution cleared (schools, tick amounts, dot periods).")
        return
    elseif cmd == "audit" then
        -- "/zsbt audit max <n>" is the natural spelling of auditmax —
        -- honor it instead of silently toggling the trace.
        local mn = rest and rest:match("^%s*max%s+(%d+)%s*$")
        if mn then cmd = "auditmax"; rest = mn else
        ZSBT._auditTrace = not (ZSBT._auditTrace == true)
        local diag = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
        if ZSBT._auditTrace == true then
            if type(diag) == "table" then diag.auditLog = {} end
        end
        self:Print("AUDIT trace " .. (ZSBT._auditTrace and "ON" or "OFF"))
        return
        end
    end
    if cmd == "auditmax" then
        local diag = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
        if type(diag) ~= "table" then
            self:Print("No diagnostics profile available.")
            return
        end
        local n = tonumber(rest)
        if n then
            n = math.floor(n)
            if n < 1000 then n = 1000 elseif n > 200000 then n = 200000 end
            diag.auditLogMax = n
        end
        self:Print(("Audit ring max lines: %s"):format(tostring(diag.auditLogMax or 8000)))
        return
    elseif cmd == "auditreport" or cmd == "arep" then
        self:HandleAuditReport()
        return
    elseif cmd == "avrep" or cmd == "auravis" then
        -- Dump the aura-visibility/blacklist debug ring plus the configured
        -- rule set — shows what each aura emit saw (sid/name safety, rule
        -- match, trust) and whether the secret gate computed a visibility.
        local core = ZSBT.Core
        local ring = core and core._auraVisLog
        if type(ring) ~= "table" or #ring == 0 then
            self:Print("avrep: ring empty — gain/fade an aura first.")
        else
            self:Print("--- aura-visibility log (last " .. #ring .. ") ---")
            local start = math.max(1, #ring - 39)
            for i = start, #ring do self:Print(ring[i]) end
        end
        local sc = ZSBT.db and ZSBT.db.char and ZSBT.db.char.spamControl
        local nBuffNum, nBuffName, nDebuffNum, nDebuffName = 0, 0, 0, 0
        local function dumpRulesTable(rules, tag, onNum, onName)
            if type(rules) ~= "table" then return end
            for k, r in pairs(rules) do
                if type(k) == "number" then
                    onNum()
                    if type(r) == "table" and (r.enabled == false or r.suppressGain == true or r.suppressFade == true) then
                        local nm = (ZSBT.CleanSpellName and ZSBT.CleanSpellName(k)) or (GetSpellInfo and GetSpellInfo(k)) or "?"
                        self:Print(("rule [%s] #%s '%s' enabled=%s hideGain=%s hideFade=%s"):format(
                            tag, tostring(k), tostring(nm), tostring(r.enabled ~= false),
                            tostring(r.suppressGain == true), tostring(r.suppressFade == true)))
                    end
                elseif type(k) == "string" and k:sub(1, 5) == "name:" then
                    onName()
                    if type(r) == "table" then
                        self:Print(("rule [%s] %s enabled=%s hideGain=%s hideFade=%s"):format(
                            tag, k, tostring(r.enabled ~= false), tostring(r.suppressGain == true),
                            tostring(r.suppressFade == true)))
                    else
                        self:Print(("rule [%s] %s = %s"):format(tag, k, tostring(r)))
                    end
                end
            end
        end
        dumpRulesTable(sc and sc.auraRules, "buff", function() nBuffNum = nBuffNum + 1 end, function() nBuffName = nBuffName + 1 end)
        dumpRulesTable(sc and sc.debuffRules, "debuff", function() nDebuffNum = nDebuffNum + 1 end, function() nDebuffName = nDebuffName + 1 end)
        self:Print(("avrep: buffRules=%d/%d debuffRules=%d/%d intlAPIs=%s"):format(
            nBuffNum, nBuffName, nDebuffNum, nDebuffName,
            tostring(C_Intl and C_StringUtil and C_CurveUtil and Enum
                and Enum.CollationStrength and Enum.NormalizationForm ~= nil)))
        return
    elseif cmd == "dumpcvars" then
		local function safeGet(name)
			if type(GetCVar) ~= "function" then return nil end
			local ok, val = pcall(GetCVar, name)
			if not ok then return nil end
			return val
		end
		local function safeDefault(name)
			if type(GetCVarDefault) ~= "function" then return nil end
			local ok, val = pcall(GetCVarDefault, name)
			if not ok then return nil end
			return val
		end
		local function dump(name)
			local v = safeGet(name)
			local d = safeDefault(name)
			if v == nil and d == nil then
				self:Print(name .. "=<nil>")
				return
			end
			if d ~= nil then
				self:Print(name .. "=" .. tostring(v) .. L[" (def "] .. tostring(d) .. ")")
			else
				self:Print(name .. "=" .. tostring(v))
			end
		end
		self:Print(L["Blizzard Combat Text CVars:"])
		dump("enableFloatingCombatText")
		dump("enableCombatText")
		dump("floatingCombatTextCombatDamage")
		dump("floatingCombatTextCombatDamage_v2")
		dump("floatingCombatTextCombatDamageAllAutos")
		dump("floatingCombatTextCombatDamageAllAutos_v2")
		dump("floatingCombatTextCombatHealing")
		dump("floatingCombatTextCombatHealing_v2")
		dump("floatingCombatTextCombatXP")
		dump("floatingCombatTextCombatXP_v2")
		dump("fctCombatXP")
		dump("fctCombatXP_v2")
		dump("floatingCombatTextReactives")
		dump("floatingCombatTextReactives_v2")
		dump("CombatDamage")
		dump("CombatHealing")
		self:Print(L["World / XP text scale CVars:"])
		dump("WorldTextScale")
		dump("WorldTextSize")
		dump("worldTextScale")
		dump("worldTextSize")
		dump("chatBubblesTextSize")
		dump("floatingCombatTextFloatMode")
		dump("floatingCombatTextFloatMode_v2")
		return
	end

    self:Print(L["|cFF808C9EUnknown command:|r "] .. cmd)
	self:Print(L["|cFF00CC66Usage:|r /zsbt [minimap | debug [show | <0-5> | <channel> <0-5>] | cddebug [0-5] | reset | version | auratest | restorefct | dumpcvars | ctprobe | ctwatch | ucdrop | auditmax <n>]"])
end

------------------------------------------------------------------------
-- Open Configuration Window
------------------------------------------------------------------------
-- DISABLED: the classic AceConfig "ZSBT" window is retired. /zsbt opens
-- the ConfigShell (UI/ConfigShell.lua) and nothing else. This shim
-- forwards any stale callers to the shell. DO NOT EDIT the classic UI
-- path below — it is kept only so legacy call sites cannot error; the
-- old options-tree rebuild/AceConfigDialog:Open("ZSBT") code has been
-- removed on purpose.
function Addon:OpenConfig()
	if ZSBT.ConfigShell then
		ZSBT.ConfigShell:Open()
	end
end

function Addon:OpenSpellRulesManager()
	if self.configDialog then
		self.configDialog:Open("ZSBT_SpellRules")
	end
end

function Addon:OpenBuffRulesManager()
    if self.configDialog then
        self.configDialog:Open("ZSBT_BuffRules")
    end
end

function Addon:OpenDebuffRulesManager()
    if self.configDialog then
        self.configDialog:Open("ZSBT_DebuffRules")
    end
end

function Addon:OpenResourceCounterConfig(powerType)
	powerType = tonumber(powerType)
	if not powerType then return end
	ZSBT._editingResourcePowerType = powerType
	if self.configDialog then
		self.configDialog:Open("ZSBT_ResourceCounter")
	end
end

function Addon:OpenDebugConfig()
	if self.configDialog then
		self.configDialog:Open("ZSBT_Debug")
	end
end

function Addon:OpenSpellRuleEditor(spellID)
	if type(spellID) ~= "number" then return end
	ZSBT._editingSpellRuleSpellID = spellID
	if self.configDialog then
		self.configDialog:Open("ZSBT_SpellRuleEditor")
	end
end

function Addon:OpenBuffRuleEditor(spellID)
	if type(spellID) ~= "number"
		and not (type(spellID) == "string" and spellID:sub(1, 5) == "name:") then return end
	ZSBT._editingBuffRuleSpellID = spellID
	if self.configDialog then
		self.configDialog:Open("ZSBT_BuffRuleEditor")
	end
end

function Addon:OpenDebuffRuleEditor(spellID)
	if type(spellID) ~= "number"
		and not (type(spellID) == "string" and spellID:sub(1, 5) == "name:") then return end
	ZSBT._editingDebuffRuleSpellID = spellID
	if self.configDialog then
		self.configDialog:Open("ZSBT_DebuffRuleEditor")
	end
end

function Addon:OpenTriggerEditor(index)
	index = tonumber(index)
	if not index or index <= 0 then return end
	ZSBT._editingTriggerIndex = index
	if self.configDialog then
		self.configDialog:Open("ZSBT_TriggerEditor")
	end
end

------------------------------------------------------------------------
-- Debug Level Command
------------------------------------------------------------------------
------------------------------------------------------------------------
-- CombatText AddMessage Probe Dump
------------------------------------------------------------------------
function Addon:HandleCTProbeCommand(argStr)
	local input = (type(argStr) == "string") and argStr or ""
	input = input:gsub("^%s+", ""):gsub("%s+$", "")
	local col = ZSBT.Parser and ZSBT.Parser.EventCollector
	-- Lazy install: the probe's ~140 hooksecurefunc hooks are permanent
	-- once set — install on first use, not at addon load, so normal
	-- users never pay the per-frame hook overhead.
	if col and col._combatTextAddHooked ~= true and type(col._installCTProbe) == "function" then
		col._installCTProbe()
		if col._combatTextAddHooked == true then
			self:Print("CT probe installed — gather data, then run /zsbt ctprobe again. /reload removes the hooks.")
			return
		end
	end
	local probe = col and col._ctAddProbe
	local discovered = col and col._ctAddDiscovered
	if input == "counts" or input == "count" then
		local counts = col and col._ctAddCounts
		if type(counts) ~= "table" then
			self:Print(L["CT probe: not installed."])
			return
		end
		local rows = {}
		for fn, c in pairs(counts) do rows[#rows + 1] = { fn = fn, c = c } end
		table.sort(rows, function(a, b) return a.c > b.c end)
		self:Print(L["CT probe call counts:"])
		for i = 1, math.min(20, #rows) do
			self:Print(("  %6d  %s"):format(rows[i].c, tostring(rows[i].fn)))
		end
		return
	end	if input == "clear" then
		if type(probe) == "table" then
			wipe(probe)
			self:Print(L["CT probe buffer cleared."])
		else
			self:Print(L["CT probe not installed."])
		end
		return
	end
	if type(probe) ~= "table" or #probe == 0 then
		if type(discovered) == "table" and #discovered > 0 then
			self:Print(L["CT probe: hooks installed, zero calls recorded."])
			self:Print(L["CT probe globals: "] .. table.concat(discovered, ", "))
		else
			self:Print(L["CT probe: not installed (collector not enabled yet)."])
		end
		return
	end
	local total = #probe
	local startIdx = 1
	local n = tonumber(input)
	if n and n > 0 and n < total then
		startIdx = total - n + 1
	end
	local base = probe[1] and probe[1].at or 0
	self:Print(("CT probe: %d entries (showing %d-%d)"):format(total, startIdx, total))
	for i = startIdx, total do
		local e = probe[i]
		if e then
			self:Print(("  +%.2fs %s n=%d %s"):format((e.at or 0) - base, tostring(e.fn), tonumber(e.n) or 0, tostring(e.sig)))
		end
	end
end

------------------------------------------------------------------------
-- ZBattleText combat-log filter status / rebuild
------------------------------------------------------------------------
function Addon:HandleFilterCommand(argStr)
	local input = (type(argStr) == "string") and argStr or ""
	input = input:gsub("^%s+", ""):gsub("%s+$", "")
	local zb = ZSBT.ZBattleText
	if input == "rebuild" then
		if not zb then
			self:Print(L["ZBattleText module not loaded."])
			return
		end
		local ok, removed = zb:RebuildNow()
		if ok then
			self:Print(("ZBattleText filter rebuilt (%d stale removed). Reload UI to apply."):format(removed or 0))
			if ReloadUI then ReloadUI() end
		else
			self:Print(L["ZBattleText rebuild failed: no combat-log filter data."])
		end
		return
	end
	if not zb then
		self:Print(L["ZBattleText module not loaded."])
		return
	end
	if input == "clear" or input == "reset" then
		zb._userChoseAway = nil
		zb._awayReminded = nil
		zb._healAttempts = 0
		zb._healRebuilds = 0
		zb._popupShown = nil
		zb._popupDismissed = nil
		self:Print("ZBattleText session flags cleared (away/heal/popup).")
		return
	end
	if input == "away" then
		zb._userChoseAway = true
		self:Print("Simulated manual switch-away — heal and dialog suppressed until flag clears.")
		return
	end
	local n = tonumber(input:match("^attempts%s+(%d+)$"))
	if n then
		zb._healAttempts = n
		self:Print(("Heal attempt counter set to %d (>=3 escalates to the dialog)."):format(n))
		return
	end
	local st = zb:Status()
	self:Print(("ZBattleText filter: trusted=%s verified=%s vetoDisabled=%s"):format(
		tostring(st.trusted), tostring(st.verified), tostring(st.vetoDisabled)))
	self:Print(("  away=%s healAttempts=%s healRebuilds=%s popupShown=%s dismissed=%s"):format(
		tostring(zb._userChoseAway), tostring(zb._healAttempts or 0),
		tostring(zb._healRebuilds or 0), tostring(zb._popupShown),
		tostring(zb._popupDismissed)))
	if st.reason then
		self:Print("  reason: " .. tostring(st.reason))
	end
	self:Print(("  lines buffered=%d pending=%d allows=%d drops=%d"):format(
		tonumber(st.bufferedLines) or 0, tonumber(st.pending) or 0,
		tonumber(st.allows) or 0, tonumber(st.drops) or 0))
end

function Addon:HandleDebugCommand(levelStr)
	local function usage()
		self:Print(L["Usage:"])
		self:Print(L["  /zsbt debug show"])
		self:Print(L["  /zsbt debug frame <1-10>          (route debug output to ChatFrameN)"])
		self:Print(L["  /zsbt debug <0-5>                 (set global default)"])
		self:Print(L["  /zsbt debug <channel> <0-5>       (set per-channel override)"])
		self:Print(L["Levels: 0=Off, 1=Error, 2=Warn, 3=Info, 4=Debug, 5=Trace"])
		self:Print(L["Channels: core, cooldowns, incoming, outgoing, triggers, notifications, ui, diagnostics, lcp, safety, perf"])
	end

	local function show()
		local d = self.db and self.db.profile and self.db.profile.diagnostics
		if type(d) ~= "table" then
			self:Print(L["Diagnostics not initialized."])
			return
		end
		local def = tonumber(d.debugDefaultLevel)
		if type(def) ~= "number" then def = tonumber(d.debugLevel) or 0 end
		self:Print(L["Debug default level: "] .. tostring(def))
		self:Print(L["Debug chat frame: "] .. tostring(d.debugChatFrame or 1))
		local ch = d.debugChannels
		if type(ch) ~= "table" then
			self:Print(L["Debug channels: <none>"])
			return
		end
		local keys = {}
		for k in pairs(ch) do keys[#keys + 1] = k end
		table.sort(keys)
		for i = 1, #keys do
			local k = keys[i]
			self:Print("  " .. tostring(k) .. "=" .. tostring(ch[k]))
		end
	end

	local input = (type(levelStr) == "string") and levelStr or ""
	input = input:gsub("^%s+", ""):gsub("%s+$", "")
	if input == "" then
		if self.OpenDebugConfig then
			self:OpenDebugConfig()
		else
			show()
		end
		return
	end

	local a, b = self:GetArgs(input, 2)
	a = a and a:lower() or nil

	if a == "show" then
		show()
		return
	end

	if a == "frame" or a == "chatframe" then
		local n = tonumber(b)
		if type(n) ~= "number" or n < 1 or n > 10 then
			usage()
			return
		end
		self.db.profile.diagnostics.debugChatFrame = n
		self:Print(L["Debug output routed to ChatFrame"] .. tostring(n))
		return
	end

	-- /zsbt debug <0-5>
	local nA = tonumber(a)
	if nA ~= nil and b == nil then
		local level = nA
		if level < 0 or level > 5 then
			usage()
			return
		end
		self.db.profile.diagnostics.debugDefaultLevel = level
		self:Print(L["Debug default level set to "] .. tostring(level))
		return
	end

	-- /zsbt debug <channel> <0-5>
	local channel = a
	local level = tonumber(b)
	if type(channel) ~= "string" or channel == "" or level == nil or level < 0 or level > 5 then
		usage()
		return
	end
	self.db.profile.diagnostics.debugChannels = self.db.profile.diagnostics.debugChannels or {}
	self.db.profile.diagnostics.debugChannels[channel] = level
	self:Print(L["Debug channel '"] .. tostring(channel) .. L["' set to "] .. tostring(level))
end

------------------------------------------------------------------------
-- Cooldown Debug Level Command
------------------------------------------------------------------------
function Addon:HandleCooldownDebugCommand(levelStr)
	local level = tonumber(levelStr)
	if not level or level < 0 or level > 5 then
		self:Print(L["Usage: /zsbt cddebug [0-5]"])
		self:Print(L["  Alias for: /zsbt debug cooldowns <0-5>"])
		return
	end

	self.db.profile.diagnostics.cooldownsDebugLevel = level
	self.db.profile.diagnostics.debugChannels = self.db.profile.diagnostics.debugChannels or {}
	self.db.profile.diagnostics.debugChannels.cooldowns = level
	self:Print(L["Cooldown debug channel set to "] .. tostring(level))
end

------------------------------------------------------------------------
-- Reset to Defaults (with confirmation gate)
------------------------------------------------------------------------
function Addon:HandleResetCommand()
    self.db:ResetProfile()
    self:Print(L["Profile reset to defaults."])
end

