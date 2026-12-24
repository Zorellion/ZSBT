------------------------------------------------------------------------
-- Zore's Scrolling Battle Text - Configuration Tab Definitions
-- Each function builds one AceConfig options group (tab).
-- Order values control tab ordering in the UI.
--
-- NOTE: All font/sound dropdowns use standard "select" type with
-- ZSBT.BuildFontDropdown() / ZSBT.BuildSoundDropdown() helpers.
-- No LSM30_Font or LSM30_Sound widget dependencies.
------------------------------------------------------------------------

local ADDON_NAME, ZSBT = ...

local L = ZSBT.L
local Addon = ZSBT.Addon

------------------------------------------------------------------------
-- Compatibility: C_Spell.GetSpellInfo for WoW 12.0+
-- Returns spell name or fallback string. Handles nil gracefully.
------------------------------------------------------------------------
local function SafeGetSpellName(spellID)
    if not spellID then return nil end
    -- WoW 12.0+: use C_Spell.GetSpellInfo which returns a table
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info and info.name then
            return info.name
        end
    end
    -- Fallback for older API (pre-12.0)
    if GetSpellInfo then
        local name = GetSpellInfo(spellID)
        if name then return name end
    end
    return nil
end

------------------------------------------------------------------------
-- Resolved crit animation for UI gating. Mirrors ResolveCritFont's
-- precedence: bucket critFont.anim → stream critFont.anim →
-- general.critFont.anim → "Pow". The bucket pick applies regardless of
-- the bucket's font-override flag (animation is not a font property).
------------------------------------------------------------------------
local VALID_CRIT_ANIMS = {
    Area = true, Pow = true, Slam = true, Shockwave = true, Ignite = true,
    Chromatic = true, Stomp = true, ScreenPunch = true, Shatter = true,
    Afterimage = true, Rumble = true,
}
local function ValidCritAnim(a)
    return (type(a) == "string" and VALID_CRIT_ANIMS[a]) and a or nil
end
local function critBucketAnim(stream, kind)
    local prof = ZSBT.db and ZSBT.db.profile
    if not prof then return "Pow" end
    local a
    if kind == "pet" then
        local cf = prof.pets and prof.pets.critDamage and prof.pets.critDamage.critFont
        a = (type(cf) == "table") and ValidCritAnim(cf.anim) or nil
    elseif kind == "pet_in" then
        local cf = prof.pets and prof.pets.critIncoming and prof.pets.critIncoming.critFont
        a = (type(cf) == "table") and ValidCritAnim(cf.anim) or nil
    else
        local sd = prof[stream]
        local bucket = sd and sd[kind == "heal" and "critHealing" or "critDamage"]
        local cf = bucket and bucket.critFont
        a = (type(cf) == "table") and ValidCritAnim(cf.anim) or nil
        -- Incoming heal crits emit critAnim = bucket.anim or "Area";
        -- the stream/global critFont anim does not cascade to them.
        if stream == "incoming" and kind == "heal" then
            return a or "Area"
        end
        if a == nil then
            local sf = sd and sd.critFont
            a = (type(sf) == "table") and ValidCritAnim(sf.anim) or nil
        end
    end
    if a == nil then
        local gf = prof.general and prof.general.critFont
        a = (type(gf) == "table") and ValidCritAnim(gf.anim) or nil
    end
    return a or "Pow"
end

if StaticPopupDialogs and not StaticPopupDialogs["TRUESTRIKE_REMOVE_SPELL"] then
	StaticPopupDialogs["TRUESTRIKE_REMOVE_SPELL"] = {
		text = L["Remove %s from tracking?"],
		button1 = ACCEPT,
		button2 = CANCEL,
		timeout = 0,
		whileDead = 1,
		hideOnEscape = 1,
		preferredIndex = 3,
		OnAccept = function(self, idKey)
			if not idKey then return end
			if not ZSBT or not ZSBT.db or not ZSBT.db.char then return end
			ZSBT.db.char.cooldowns = ZSBT.db.char.cooldowns or {}
			ZSBT.db.char.cooldowns.tracked = ZSBT.db.char.cooldowns.tracked or {}
			ZSBT.db.char.cooldowns.tracked[idKey] = nil
			LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
		end,
	}
end

if StaticPopupDialogs and not StaticPopupDialogs["TRUESTRIKE_DELETE_SCROLLAREA"] then
	StaticPopupDialogs["TRUESTRIKE_DELETE_SCROLLAREA"] = {
		text = L["Delete scroll area '%s'?"],
		button1 = ACCEPT,
		button2 = CANCEL,
		timeout = 0,
		whileDead = 1,
		hideOnEscape = 1,
		preferredIndex = 3,
		OnAccept = function(self, areaName)
			if ZSBT and ZSBT.DeleteScrollAreaByName then
				ZSBT.DeleteScrollAreaByName(areaName, false)
			end
		end,
	}
end

if StaticPopupDialogs and not StaticPopupDialogs["TRUESTRIKE_DELETE_LAST_SCROLLAREA"] then
	StaticPopupDialogs["TRUESTRIKE_DELETE_LAST_SCROLLAREA"] = {
		text = L["'%s' is your last scroll area. Delete it anyway? A new default scroll area will be created."],
		button1 = ACCEPT,
		button2 = CANCEL,
		timeout = 0,
		whileDead = 1,
		hideOnEscape = 1,
		preferredIndex = 3,
		OnAccept = function(self, areaName)
			if ZSBT and ZSBT.DeleteScrollAreaByName then
				ZSBT.DeleteScrollAreaByName(areaName, true)
			end
		end,
	}
end

------------------------------------------------------------------------
-- TAB 9: TRIGGERS
------------------------------------------------------------------------
function ZSBT.BuildTab_Triggers()
	return {
		type = "group",
		name = L["|cFFFFD100Triggers|r"],
		order = 10,
		args = {
			header = { type = "header", name = L["Custom Triggers"], order = 1 },
			enabled = {
				type = "toggle",
				name = L["Enable Triggers"],
				order = 2,
				width = "full",
				get = function() return ZSBT.db.char.triggers.enabled == true end,
				set = function(_, v) ZSBT.db.char.triggers.enabled = v and true or false end,
			},
			desc = {
				type = "description",
				name = L["Triggers let you fire custom notifications on events like buffs, cooldown ready, and low health/mana."],
				order = 3,
				fontSize = "medium",
			},
			restoreUT = {
				type = "execute",
				name = L["Setup UT Announcer Triggers"],
				desc = L["Adds the shipped UT_KILL_1..UT_KILL_7 triggers (merge-only)."],
				order = 3.5,
				width = "full",
				func = function()
					if ZSBT and ZSBT.LockMainConfigWindowGeometryForRefresh then
						ZSBT.LockMainConfigWindowGeometryForRefresh()
					end
					if ZSBT and ZSBT.ReapplyMainConfigGeometrySoon then
						ZSBT.ReapplyMainConfigGeometrySoon()
					end
					if ZSBT and ZSBT.RestoreUTAnnouncerPresets then
						ZSBT:RestoreUTAnnouncerPresets()
					end
					if ZSBT.RefreshTriggersTab then ZSBT.RefreshTriggersTab() end
					local ACR = LibStub("AceConfigRegistry-3.0", true)
					if ACR then ACR:NotifyChange("ZSBT") end
					if ZSBT and ZSBT.ReapplyMainConfigGeometrySoon then
						ZSBT.ReapplyMainConfigGeometrySoon()
					end
				end,
			},
			add = {
				type = "execute",
				name = L["Add Trigger"],
				order = 4,
				width = "full",
				func = function()
					local tdb = ZSBT.db and ZSBT.db.char and ZSBT.db.char.triggers
					if not tdb then return end
					tdb.items = tdb.items or {}
					local idx = #tdb.items + 1
					tdb.items[idx] = {
						id = tostring(idx),
						enabled = true,
						eventType = "AURA_GAIN",
						spellId = nil,
						throttleSec = 0,
						action = { text = "{spell}!", scrollArea = "Notifications", sound = "None", color = { r = 1, g = 1, b = 1 } },
					}
					if ZSBT.RefreshTriggersTab then ZSBT.RefreshTriggersTab() end
					local ACR = LibStub("AceConfigRegistry-3.0", true)
					if ACR then ACR:NotifyChange("ZSBT") end
				end,
			},
			listHeader = {
				type = "header",
				name = L["Triggers"],
				order = 10,
			},
			list = {
				type = "group",
				name = "",
				inline = true,
				order = 11,
				args = {},
			},
		},
	}
end

do
	local original = ZSBT.BuildTab_Triggers
	ZSBT.BuildTab_Triggers = function()
		local tab = original()
		ZSBT._triggersTabRef = tab
		local container = tab.args.list
		if not container then return tab end
		container.args = {}

		ZSBT.RefreshTriggersTab = function()
			if not ZSBT._triggersTabRef or not ZSBT._triggersTabRef.args or not ZSBT._triggersTabRef.args.list then return end
			local listContainer = ZSBT._triggersTabRef.args.list
			listContainer.args = {}

			local tdb = ZSBT.db and ZSBT.db.char and ZSBT.db.char.triggers
			local items = tdb and tdb.items
			if type(items) ~= "table" then return end

			local order = 1
			for idx = 1, math.min(#items, 60) do
				local t = items[idx]
				if type(t) == "table" then
					listContainer.args["label_" .. idx] = {
						type = "description",
						name = function()
							local tt = ZSBT.db.char.triggers.items[idx]
							if type(tt) ~= "table" then return "" end
							local et = tt.eventType or "?"
							local sid = tt.spellId
							local a = tt.action
							local text = (type(a) == "table" and type(a.text) == "string" and a.text ~= "") and a.text or L["(no text)"]
							local extra = sid and (" (" .. tostring(sid) .. ")") or ""
							return (tt.enabled ~= false and "|cFFFFD100" or "|cFF888888") .. et .. extra .. L["|r: "] .. text
						end,
						order = order,
						width = "double",
					}
					listContainer.args["edit_" .. idx] = {
						type = "execute",
						name = L["Edit"],
						order = order + 0.1,
						width = "half",
						func = function()
							if Addon and Addon.OpenTriggerEditor then
								Addon:OpenTriggerEditor(idx)
							end
						end,
					}
					listContainer.args["remove_" .. idx] = {
						type = "execute",
						name = L["|cFFFF4444Remove|r"],
						order = order + 0.2,
						width = "half",
						func = function()
							if ZSBT and ZSBT.LockMainConfigWindowGeometryForRefresh then
								ZSBT.LockMainConfigWindowGeometryForRefresh()
							end
							if ZSBT and ZSBT.ReapplyMainConfigGeometrySoon then
								ZSBT.ReapplyMainConfigGeometrySoon()
							end
							local tdb2 = ZSBT.db and ZSBT.db.char and ZSBT.db.char.triggers
							if not (tdb2 and type(tdb2.items) == "table") then return end
							local trig = tdb2.items[idx]
							local et = (type(trig) == "table" and type(trig.eventType) == "string") and trig.eventType or nil
							if et and et:match("^UT_KILL_%d+") then
								tdb2.utDeletedPresets = tdb2.utDeletedPresets or {}
								tdb2.utDeletedPresets[et] = true
							end
							table.remove(tdb2.items, idx)
							if ZSBT.RefreshTriggersTab then ZSBT.RefreshTriggersTab() end
							local ACR = LibStub("AceConfigRegistry-3.0", true)
							if ACR then ACR:NotifyChange("ZSBT") end
						end,
					}
					order = order + 1
				end
			end
		end

		if ZSBT.RefreshTriggersTab then ZSBT.RefreshTriggersTab() end

		return tab
	end
end

------------------------------------------------------------------------
-- Buff Rules Manager (separate AceConfig window)
------------------------------------------------------------------------

local buffRuleSpellInput = ""
local buffRuleSpellResolvedID = nil
local debuffRuleSpellInput = ""
local debuffRuleSpellResolvedID = nil

-- Factory: the buff and debuff rules managers share one implementation.
-- cfg selects the rules table, the recent-aura stats bucket, labels, and
-- the input state so the two managers stay fully independent.
local function BuildAuraRulesManagerTab(cfg)
	local rulesKey = cfg.rulesKey
	local function getRulesTable()
		local sc = ZSBT.db and ZSBT.db.char and ZSBT.db.char.spamControl
		return sc and sc[rulesKey] or nil
	end

	local function getSortedRuleKeys()
		local rules = getRulesTable()
		if type(rules) ~= "table" then return {} end
		local nums, names = {}, {}
		for key, rule in pairs(rules) do
			if type(key) == "number" and type(rule) == "table" then
				nums[#nums + 1] = key
			elseif type(key) == "string" and key:sub(1, 5) == "name:" and type(rule) == "table" then
				names[#names + 1] = key
			end
		end
		table.sort(nums)
		table.sort(names)
		for i = 1, #names do nums[#nums + 1] = names[i] end
		return nums
	end

	local function buildRulesListArgs()
		local args = {}
		local MAX_SLOTS = 80
		local baseOrder = 1
		for slot = 1, MAX_SLOTS do
			local slotIndex = slot
			local function getRuleKey()
				local sorted = getSortedRuleKeys()
				return sorted[slotIndex]
			end

			args["ruleLabel_" .. slot] = {
				type   = "description",
				name   = function()
					local spellID = getRuleKey()
					if not spellID then return "" end
					if type(spellID) == "string" then
						return "  \226\128\162 " .. spellID:sub(6) .. L["  |cFF888888(name rule)|r"]
					end
					local name = SafeGetSpellName(spellID) or (L["Spell #"] .. tostring(spellID))
					return "  \226\128\162 " .. name .. L["  |cFF888888(ID: "] .. tostring(spellID) .. ")|r"
				end,
				order  = baseOrder + (slot - 1) * 7,
				width  = "double",
				hidden = function() return getRuleKey() == nil end,
				fontSize = "medium",
			}

			args["ruleEnabled_" .. slot] = {
				type   = "toggle",
				name   = L["Enabled"],
				order  = baseOrder + (slot - 1) * 7 + 1,
				width  = "half",
				hidden = function() return getRuleKey() == nil end,
				get    = function()
					local spellID = getRuleKey(); if not spellID then return false end
					local rules = getRulesTable()
					local rule = rules and rules[spellID]
					return type(rule) == "table" and rule.enabled ~= false
				end,
				set    = function(_, val)
					local spellID = getRuleKey(); if not spellID then return end
					local rules = getRulesTable(); if type(rules) ~= "table" then return end
					rules[spellID] = rules[spellID] or {}
					rules[spellID].enabled = val and true or false
				end,
			}

			args["ruleEdit_" .. slot] = {
				type   = "execute",
				name   = L["Edit"],
				order  = baseOrder + (slot - 1) * 7 + 2,
				width  = "half",
				hidden = function() return getRuleKey() == nil end,
				func   = function()
					local spellID = getRuleKey(); if not spellID then return end
					cfg.openEditor(spellID)
				end,
			}

			args["ruleRemove_" .. slot] = {
				type   = "execute",
				name   = L["|cFFFF4444Remove|r"],
				order  = baseOrder + (slot - 1) * 7 + 3,
				width  = "half",
				hidden = function() return getRuleKey() == nil end,
				func   = function()
					local spellID = getRuleKey(); if not spellID then return end
					local rules = getRulesTable(); if type(rules) ~= "table" then return end
					rules[spellID] = nil
					LibStub("AceConfigRegistry-3.0"):NotifyChange(cfg.appName)
				end,
			}
		end
		return args
	end

	local function buildRecentArgs()
		local args = {}
		local stats = ZSBT.Core and ZSBT.Core[cfg.recentStatsKey]
		local rules = getRulesTable()
		if type(stats) ~= "table" or type(rules) ~= "table" then return args end
		local items = {}
		for spellID, e in pairs(stats) do
			if type(spellID) == "number" and type(e) == "table" then
				items[#items + 1] = { id = spellID, count = tonumber(e.count) or 0, lastSeen = tonumber(e.lastSeen) or 0 }
			end
		end
		table.sort(items, function(a, b)
			if a.count == b.count then return a.lastSeen > b.lastSeen end
			return a.count > b.count
		end)
		local MAX = 12
		local shown = 0
		for i = 1, #items do
			if shown >= MAX then break end
			local spellID = items[i].id
			if rules[spellID] == nil then
				shown = shown + 1
				local row = shown
				local name = SafeGetSpellName(spellID) or (L["Spell #"] .. tostring(spellID))
				local seen = tonumber(items[i].count) or 0
				args["recentLabel_" .. row] = {
					type  = "description",
					name  = (L["%s  |cFF888888(ID: %s, seen: %d)|r"]):format(name, tostring(spellID), seen),
					order = row * 3,
					width = "double",
				}
				args["recentAdd_" .. row] = {
					type  = "execute",
					name  = L["Add Rule"],
					desc  = cfg.recentAddDesc,
					order = row * 3 + 1,
					width = "half",
					disabled = false,
					func  = function()
						if rules[spellID] == nil then
							rules[spellID] = { enabled = true, suppressGain = false, suppressFade = false }
							LibStub("AceConfigRegistry-3.0"):NotifyChange(cfg.appName)
						end
					end,
				}
				args["recentSpacer_" .. row] = {
					type  = "description",
					name  = " ",
					order = row * 3 + 2,
					width = "full",
				}
			end
		end
		return args
	end

	local args = {
		headerRules = {
			type  = "header",
			name  = cfg.rulesHeader,
			order = 1,
		},
		rulesDesc = {
			type     = "description",
			name     = cfg.desc,
			order    = 2,
			fontSize = "medium",
		},
		addHeader = {
			type  = "header",
			name  = cfg.addHeader,
			order = 10,
		},
		spellIdInput = {
			type  = "input",
			name  = cfg.inputLabel,
			desc  = L["Enter a SpellID or exact spell name to add a rule. Names that do not resolve to a SpellID are stored verbatim as name rules — they match every rank and still apply when the aura name is secret in combat."],
			order = 11,
			width = "full",
			get   = cfg.inputGet,
			set   = cfg.inputSet,
		},
		spellIdResolved = {
			type  = "description",
			name  = function()
				return (ZSBT.GetResolvedSpellLabel and ZSBT.GetResolvedSpellLabel(cfg.resolvedGet())) or ""
			end,
			order = 11.05,
			width = "full",
			hidden = function() return not (type(cfg.resolvedGet()) == "number") end,
		},
		nameRuleHint = {
			type  = "description",
			name  = function()
				local s = tostring(cfg.inputGet() or ""):gsub("^%s+", ""):gsub("%s+$", "")
				return L["Unresolved name — will be added as name rule: "] .. "name:" .. s
			end,
			order = 11.06,
			width = "full",
			hidden = function()
				if type(cfg.resolvedGet()) == "number" then return true end
				local s = tostring(cfg.inputGet() or ""):gsub("^%s+", ""):gsub("%s+$", "")
				return s == "" or tonumber(s) ~= nil
			end,
		},
		addSpellId = {
			type  = "execute",
			name  = L["Add"],
			desc  = cfg.addDesc,
			order = 12,
			width = "full",
			func  = function()
				local spellID = nil
				if ZSBT.ResolveSpellInputToID then
					spellID = ZSBT.ResolveSpellInputToID(cfg.inputGet())
				else
					spellID = tonumber(cfg.inputGet())
				end
				local sc = ZSBT.db.char.spamControl
				sc[rulesKey] = sc[rulesKey] or {}
				if spellID then
					local name = SafeGetSpellName(spellID)
					if not name then return end
					if sc[rulesKey][spellID] == nil then
						sc[rulesKey][spellID] = { enabled = true, suppressGain = false, suppressFade = false }
					end
				else
					-- Verbatim name rule: matches every rank and is the only
					-- form that can match secret aura names in combat.
					local nm = tostring(cfg.inputGet() or ""):gsub("^%s+", ""):gsub("%s+$", "")
					if nm == "" or nm:find("%c") or tonumber(nm) then return end
					local nkey = "name:" .. nm
					if sc[rulesKey][nkey] == nil then
						sc[rulesKey][nkey] = { enabled = true, suppressGain = false, suppressFade = false }
					end
				end
				LibStub("AceConfigRegistry-3.0"):NotifyChange(cfg.appName)
			end,
		},
		addRuleSpacer = {
			type  = "description",
			name  = " ",
			order = 13,
		},
	}

	if cfg.showTemplates then
		args.templatesHeader = {
			type  = "header",
			name  = L["Templates"],
			order = 14,
		}
		args.templatesApply = {
			type  = "execute",
			name  = L["Apply Class Templates (Merge Only)"],
			desc  = L["Applies built-in templates for your class. Merge-only (never overwrites existing rules)."],
			order = 15,
			width = "full",
			func  = function()
				ZSBT.ApplyCurrentClassSpecTemplates_Merge()
				LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT_SpellRules")
				LibStub("AceConfigRegistry-3.0"):NotifyChange(cfg.appName)
			end,
		}
		args.templatesAllSpecs = {
			type  = "toggle",
			name  = L["Include All Specs (Recommended)"],
			desc  = L["If enabled, applies templates for ALL specs for your class (more rules, less maintenance)."],
			order = 15.1,
			width = "full",
			get   = function()
				local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
				return sc and sc.templates and sc.templates.applyAllSpecs == true
			end,
			set   = function(_, v)
				local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
				if not sc then return end
				sc.templates = sc.templates or {}
				sc.templates.applyAllSpecs = v and true or false
			end,
		}
		args.templatesNote = {
			type  = "description",
			name  = L["Templates are merge-only: they add missing rules but never overwrite your custom rules."],
			order = 16,
			width = "full",
			fontSize = "medium",
		}
	end

	args.headerRecent = {
		type  = "header",
		name  = cfg.recentHeader,
		order = 20,
	}
	args.recentDesc = {
		type     = "description",
		name     = cfg.recentDesc,
		order    = 21,
		fontSize = "medium",
	}
	args.recentStatus = {
		type     = "description",
		name     = function()
			local stats = ZSBT.Core and ZSBT.Core[cfg.recentStatsKey]
			local n = 0
			if type(stats) == "table" then
				for _ in pairs(stats) do n = n + 1 end
			end
			return cfg.recentStatusLabel .. tostring(n)
		end,
		order    = 21.5,
		fontSize = "medium",
	}
	args.recentRefresh = {
		type  = "execute",
		name  = cfg.recentRefreshName,
		desc  = cfg.recentRefreshDesc,
		order = 22,
		width = "full",
		func  = function()
			local stats = ZSBT.Core and ZSBT.Core[cfg.recentStatsKey]
			local n = 0
			if type(stats) == "table" then
				for _ in pairs(stats) do n = n + 1 end
			end
			if Addon and Addon.Print then
				Addon:Print(cfg.recentStatusPrint .. tostring(n))
			end
			LibStub("AceConfigRegistry-3.0"):NotifyChange(cfg.appName)
		end,
	}
	args.recentContainer = {
		type   = "group",
		name   = cfg.recentContainerName,
		order  = 23,
		inline = true,
		args   = buildRecentArgs(),
	}
	args.rulesListHeader = {
		type     = "description",
		name     = function()
			local rules = getRulesTable() or {}
			local count = 0
			for _ in pairs(rules) do count = count + 1 end
			if count == 0 then
				return cfg.emptyRulesMsg
			end
			return cfg.countPrefix .. "|cFF00CC66" .. tostring(count) .. "|r"
		end,
		order    = 30,
		fontSize = "medium",
	}
	args.rulesListContainer = {
		type   = "group",
		name   = cfg.rulesListName,
		order  = 31,
		inline = true,
		hidden = function()
			local rules = getRulesTable() or {}
			return next(rules) == nil
		end,
		args   = buildRulesListArgs(),
	}

	return {
		type  = "group",
		name  = cfg.title,
		order = 1,
		args  = args,
	}
end

function ZSBT.BuildTab_BuffRulesManager()
	return BuildAuraRulesManagerTab({
		appName            = "ZSBT_BuffRules",
		title              = L["|cFFFFD100Buff Rules|r"],
		rulesKey           = "auraRules",
		recentStatsKey     = "_recentBuffStats",
		rulesHeader        = L["Buff Rules (Notifications)"],
		desc               = L["Control which player buff (aura/proc) gained/faded notifications you see. Useful for taming noisy procs: disable Gain/Fade per buff. Use 'Recently Seen Buffs' below to discover spellIDs."],
		addHeader          = L["Add Buff Rule"],
		inputLabel         = L["Buff SpellID or Name"],
		addDesc            = L["Add a rule for this buff (merge-only). Resolves to a SpellID when possible; otherwise stores the typed name verbatim."],
		showTemplates      = true,
		recentHeader       = L["Recently Seen Buffs"],
		recentDesc         = L["These suggestions are based on buffs ZSBT has recently seen on you. Gain a buff (proc, cooldown, etc.) to populate this list."],
		recentStatusLabel  = L["Recorded recent buffs: "],
		recentStatusPrint  = L["Buff Rules: recorded recent buffs = "],
		recentRefreshName  = L["Refresh Recent Buffs"],
		recentRefreshDesc  = L["Refresh the Recently Seen Buffs list."],
		recentContainerName = L["Recent Buffs"],
		recentAddDesc      = L["Add a buff rule for this SpellID."],
		rulesListName      = L["Buff Rules List"],
		emptyRulesMsg      = L["No buff rules configured."],
		countPrefix        = L["Configured buff rules: "],
		inputGet           = function() return buffRuleSpellInput end,
		inputSet           = function(_, val)
			buffRuleSpellInput = tostring(val or "")
			local sid = nil
			if ZSBT.ResolveSpellInputToID then
				sid = ZSBT.ResolveSpellInputToID(buffRuleSpellInput)
			else
				sid = tonumber(buffRuleSpellInput)
			end
			buffRuleSpellResolvedID = (type(sid) == "number" and sid > 0) and sid or nil
		end,
		resolvedGet        = function() return buffRuleSpellResolvedID end,
		openEditor         = function(spellID)
			if Addon and Addon.OpenBuffRuleEditor then
				Addon:OpenBuffRuleEditor(spellID)
			end
		end,
	})
end

function ZSBT.BuildTab_DebuffRulesManager()
	return BuildAuraRulesManagerTab({
		appName            = "ZSBT_DebuffRules",
		title              = L["|cFFFFD100Debuff Rules|r"],
		rulesKey           = "debuffRules",
		recentStatsKey     = "_recentDebuffStats",
		rulesHeader        = L["Debuff Rules (Notifications)"],
		desc               = L["Control which player debuff gained/faded notifications you see: disable Gain/Fade per debuff. Use 'Recently Seen Debuffs' below to discover spellIDs."],
		addHeader          = L["Add Debuff Rule"],
		inputLabel         = L["Debuff SpellID or Name"],
		addDesc            = L["Add a rule for this debuff (merge-only). Resolves to a SpellID when possible; otherwise stores the typed name verbatim."],
		showTemplates      = false,
		recentHeader       = L["Recently Seen Debuffs"],
		recentDesc         = L["These suggestions are based on debuffs ZSBT has recently seen on you."],
		recentStatusLabel  = L["Recorded recent debuffs: "],
		recentStatusPrint  = L["Debuff Rules: recorded recent debuffs = "],
		recentRefreshName  = L["Refresh Recent Debuffs"],
		recentRefreshDesc  = L["Refresh the Recently Seen Debuffs list."],
		recentContainerName = L["Recent Debuffs"],
		recentAddDesc      = L["Add a debuff rule for this SpellID."],
		rulesListName      = L["Debuff Rules List"],
		emptyRulesMsg      = L["No debuff rules configured."],
		countPrefix        = L["Configured debuff rules: "],
		inputGet           = function() return debuffRuleSpellInput end,
		inputSet           = function(_, val)
			debuffRuleSpellInput = tostring(val or "")
			local sid = nil
			if ZSBT.ResolveSpellInputToID then
				sid = ZSBT.ResolveSpellInputToID(debuffRuleSpellInput)
			else
				sid = tonumber(debuffRuleSpellInput)
			end
			debuffRuleSpellResolvedID = (type(sid) == "number" and sid > 0) and sid or nil
		end,
		resolvedGet        = function() return debuffRuleSpellResolvedID end,
		openEditor         = function(spellID)
			if Addon and Addon.OpenDebuffRuleEditor then
				Addon:OpenDebuffRuleEditor(spellID)
			end
		end,
	})
end


------------------------------------------------------------------------
-- Compatibility: C_Item.GetItemInfo
-- Returns item name or fallback string. Handles nil gracefully.
------------------------------------------------------------------------
local function SafeGetItemName(itemID)
    if not itemID then return nil end
    itemID = tonumber(itemID)
    if not itemID then return nil end
    if C_Item and C_Item.GetItemInfo then
        local name = C_Item.GetItemInfo(itemID)
        if name then return name end
    end
    return nil
end

local function FindSpellIDInSpellbookByName(targetName)
	if not targetName or type(targetName) ~= "string" then return nil end
	if not C_SpellBook or not C_SpellBook.GetSpellBookItemInfo then return nil end

	local banks = {
		Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player,
		Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet,
	}

	for _, bank in ipairs(banks) do
		if bank then
			for slot = 1, 500 do
				local spellInfo = C_SpellBook.GetSpellBookItemInfo(slot, bank)
				if not spellInfo then break end
				if spellInfo.spellID and spellInfo.name == targetName then
					return spellInfo.spellID
				end
			end
		end
	end

	return nil
end

function ZSBT.ApplyWarriorSpellRulePreset_Merge()
	-- Legacy wrapper (backward compatibility)
	if ZSBT.ApplySpellRuleTemplate_Merge then
		ZSBT.ApplySpellRuleTemplate_Merge("WARRIOR", "COMMON")
	end
end

local function ApplyWarriorSpecPreset_Merge(specName)
	if not ZSBT.db or not ZSBT.db.profile or not ZSBT.db.profile.spamControl then return end

	-- Always apply the common preset first (merge-only).
	if ZSBT.ApplyWarriorSpellRulePreset_Merge then
		ZSBT.ApplyWarriorSpellRulePreset_Merge()
	end

	local sc = ZSBT.db.char.spamControl
	sc.spellRules = sc.spellRules or {}

	local function knowsSpell(spellID)
		if not spellID or type(spellID) ~= "number" then return false end
		if type(IsPlayerSpell) == "function" then
			local ok, res = pcall(IsPlayerSpell, spellID)
			if ok and type(res) == "boolean" and res == true then return true end
		end
		if C_SpellBook and C_SpellBook.ContainsSpell then
			local ok, res = pcall(C_SpellBook.ContainsSpell, spellID)
			if ok and type(res) == "boolean" and res == true then return true end
		end
		return false
	end

	local function addRuleAny(spellIDs, throttleSec)
		if type(spellIDs) ~= "table" then return end
		for _, id in ipairs(spellIDs) do
			if type(id) == "number" and knowsSpell(id) then
				if sc.spellRules[id] == nil then
					sc.spellRules[id] = { enabled = true, throttleSec = throttleSec }
				end
				return
			end
		end
	end

	-- Spec-specific candidates
	if specName == "ARMS" then
		addRuleAny({12294}, 0.15)             -- Mortal Strike
		addRuleAny({7384}, 0.15)              -- Overpower
		addRuleAny({262161, 167105}, 0.25)    -- Warbreaker / Colossus Smash
		addRuleAny({227847}, 0.40)            -- Bladestorm
	elseif specName == "FURY" then
		addRuleAny({23881}, 0.15)             -- Bloodthirst
		addRuleAny({85288}, 0.15)             -- Raging Blow
		addRuleAny({184367}, 0.25)            -- Rampage
		addRuleAny({280735}, 0.35)            -- Siegebreaker
	elseif specName == "PROT" then
		addRuleAny({20243}, 0.25)             -- Devastate
		addRuleAny({46968}, 0.35)             -- Shockwave
	end

	local ACR = LibStub("AceConfigRegistry-3.0", true)
	if ACR then ACR:NotifyChange("ZSBT") end
end

function ZSBT.ApplyWarriorSpellRulePreset_Arms_Merge()
	ApplyWarriorSpecPreset_Merge("ARMS")
end

function ZSBT.ApplyWarriorSpellRulePreset_Fury_Merge()
	ApplyWarriorSpecPreset_Merge("FURY")
end

function ZSBT.ApplyWarriorSpellRulePreset_Prot_Merge()
	ApplyWarriorSpecPreset_Merge("PROT")
end


------------------------------------------------------------------------
-- Class / Spec Templates (merge-only)
------------------------------------------------------------------------
if not ZSBT.RuleTemplates then
	ZSBT.RuleTemplates = { spellRules = {}, auraRules = {} }
end

local function ensureTemplateTable(kind, classTag)
	if not ZSBT.RuleTemplates then ZSBT.RuleTemplates = { spellRules = {}, auraRules = {} } end
	ZSBT.RuleTemplates[kind] = ZSBT.RuleTemplates[kind] or {}
	ZSBT.RuleTemplates[kind][classTag] = ZSBT.RuleTemplates[kind][classTag] or {}
	return ZSBT.RuleTemplates[kind][classTag]
end

local DebugPrint

local function knowsSpell(spellID)
	if not spellID or type(spellID) ~= "number" then return false end
	if type(IsPlayerSpell) == "function" then
		local ok, res = pcall(IsPlayerSpell, spellID)
		-- WoW 12.0: res may be a "secret boolean" (tainted) and must not be compared/used.
		if ok and type(res) == "boolean" and res == true then return true end
	end
	if C_SpellBook and C_SpellBook.ContainsSpell then
		local ok, res = pcall(C_SpellBook.ContainsSpell, spellID)
		if ok and type(res) == "boolean" and res == true then return true end
	end
	return false
end

local function getPlayerClassTag()
	if type(UnitClass) ~= "function" then
		DebugPrint("getPlayerClassTag: UnitClass not available")
		return nil
	end
	local ok, _, classTag = pcall(UnitClass, "player")
	if not ok then
		DebugPrint("getPlayerClassTag: UnitClass() failed")
		return nil
	end
	if type(classTag) ~= "string" or classTag == "" then
		DebugPrint("getPlayerClassTag: UnitClass returned no classTag")
		return nil
	end
	if ZSBT and ZSBT.IsSafeString and not ZSBT.IsSafeString(classTag) then
		DebugPrint("getPlayerClassTag: classTag is not safe")
		return nil
	end
	return classTag
end

local function getPlayerSpecNameTag(classTag)
	-- Returns a stable-ish short tag, e.g. "ARMS", "FURY", etc. If we don't know, fall back to specID string.
	local specIndex = GetSpecialization and GetSpecialization()
	if not specIndex then return nil end
	local specID = GetSpecializationInfo and GetSpecializationInfo(specIndex)
	if not specID then return nil end

	-- Known name mappings (can be extended without changing any UI).
	local SPEC_TAGS = {
		WARRIOR = { [71] = "ARMS", [72] = "FURY", [73] = "PROT" },
		PALADIN = { [65] = "HOLY", [66] = "PROT", [70] = "RET" },
		HUNTER  = { [253] = "BM", [254] = "MM", [255] = "SV" },
		ROGUE   = { [259] = "ASSASS", [260] = "OUTLAW", [261] = "SUB" },
		PRIEST  = { [256] = "DISC", [257] = "HOLY", [258] = "SHADOW" },
		DEATHKNIGHT = { [250] = "BLOOD", [251] = "FROST", [252] = "UNHOLY" },
		SHAMAN  = { [262] = "ELE", [263] = "ENH", [264] = "RESTO" },
		MAGE    = { [62] = "ARCANE", [63] = "FIRE", [64] = "FROST" },
		WARLOCK = { [265] = "AFF", [266] = "DEMO", [267] = "DESTRO" },
		MONK    = { [268] = "BREW", [269] = "WW", [270] = "MW" },
		DRUID   = { [102] = "BAL", [103] = "FERAL", [104] = "GUARD", [105] = "RESTO" },
		DEMONHUNTER = { [577] = "HAVOC", [581] = "VENGE" },
		EVOKER  = { [1467] = "DEV", [1468] = "PRES", [1473] = "AUG" },
	}

	local byClass = SPEC_TAGS[classTag]
	if byClass and byClass[specID] then return byClass[specID] end
	return tostring(specID)
end

DebugPrint = function(msg)
	if Addon and Addon.Dbg then
		Addon:Dbg("diagnostics", 3, msg)
	elseif Addon and Addon.Print then
		Addon:Print(tostring(msg))
	elseif DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage("ZSBT: " .. tostring(msg))
	end
end

local function mergeSpellRulesFromTemplateEntries(entries, classTag, specTag)
	if not ZSBT.db or not ZSBT.db.char or not ZSBT.db.char.spamControl then return 0, 0 end
	local sc = ZSBT.db.char.spamControl
	sc.spellRules = sc.spellRules or {}

	local added = 0
	local missing = 0

	local function addRuleAny(spellIDs, throttleSec)
		if type(spellIDs) ~= "table" then return end
		for _, id in ipairs(spellIDs) do
			-- Do not rely on IsPlayerSpell/C_SpellBook.ContainsSpell here.
			-- On WoW 12.0 these can return secret values and prevent merges from applying.
			-- Adding rules for unknown spells is harmless (they will never match events).
			if type(id) == "number" and id > 0 then
				if sc.spellRules[id] == nil then
					sc.spellRules[id] = { enabled = true, throttleSec = throttleSec }
					added = added + 1
				end
				return
			end
		end
		missing = missing + 1
	end

	if type(entries) == "table" then
		for _, e in ipairs(entries) do
			if type(e) == "table" and type(e.throttleSec) == "number" and type(e.spellIDs) == "table" then
				addRuleAny(e.spellIDs, e.throttleSec)
			end
		end
	end

	DebugPrint(("Spell rule template applied (%s/%s): added %d rule(s)."):format(tostring(classTag), tostring(specTag), added))
	return added, missing
end

local function mergeAuraRulesFromTemplateEntries(entries, classTag, specTag)
	if not ZSBT.db or not ZSBT.db.char or not ZSBT.db.char.spamControl then return 0 end
	local sc = ZSBT.db.char.spamControl
	sc.auraRules = sc.auraRules or {}

	local added = 0
	local missing = 0

	local function addRuleAny(spellIDs, suppressGain, suppressFade)
		if type(spellIDs) ~= "table" then return end
		for _, id in ipairs(spellIDs) do
			if type(id) == "number" and id > 0 then
				if sc.auraRules[id] == nil then
					sc.auraRules[id] = {
						enabled = true,
						suppressGain = suppressGain == true,
						suppressFade = suppressFade == true,
					}
					added = added + 1
				end
				return
			end
		end
		missing = missing + 1
	end

	if type(entries) == "table" then
		for _, e in ipairs(entries) do
			if type(e) == "table" and type(e.spellIDs) == "table" then
				addRuleAny(e.spellIDs, e.suppressGain, e.suppressFade)
			end
		end
	end

	DebugPrint(("Buff rule template applied (%s/%s): added %d rule(s)."):format(tostring(classTag), tostring(specTag), added))
	return added, missing
end

function ZSBT.ApplySpellRuleTemplate_Merge(classTag, specTag)
	classTag = classTag or getPlayerClassTag()
	if not classTag then DebugPrint("ApplySpellRuleTemplate_Merge: could not detect class.") return end
	local spec = specTag or getPlayerSpecNameTag(classTag) or "COMMON"
	local byClass = ZSBT.RuleTemplates and ZSBT.RuleTemplates.spellRules and ZSBT.RuleTemplates.spellRules[classTag]
	if not byClass then DebugPrint(("No spell templates registered for %s"):format(tostring(classTag))) return end
	local common = byClass.COMMON or byClass["COMMON"]
	local specEntries = byClass[spec]
	if not common and not specEntries then
		DebugPrint(("No spell template entries for %s/%s"):format(tostring(classTag), tostring(spec)))
		return
	end
	if common then mergeSpellRulesFromTemplateEntries(common, classTag, "COMMON") end
	if specEntries then mergeSpellRulesFromTemplateEntries(specEntries, classTag, spec) end
	local ACR = LibStub("AceConfigRegistry-3.0", true)
	if ACR then ACR:NotifyChange("ZSBT_SpellRules") end
end

function ZSBT.ApplyAuraRuleTemplate_Merge(classTag, specTag)
	classTag = classTag or getPlayerClassTag()
	if not classTag then DebugPrint("ApplyAuraRuleTemplate_Merge: could not detect class.") return end
	local spec = specTag or getPlayerSpecNameTag(classTag) or "COMMON"
	local byClass = ZSBT.RuleTemplates and ZSBT.RuleTemplates.auraRules and ZSBT.RuleTemplates.auraRules[classTag]
	if not byClass then DebugPrint(("No buff templates registered for %s"):format(tostring(classTag))) return end
	local common = byClass.COMMON or byClass["COMMON"]
	local specEntries = byClass[spec]
	if not common and not specEntries then
		DebugPrint(("No buff template entries for %s/%s"):format(tostring(classTag), tostring(spec)))
		return
	end
	if common then mergeAuraRulesFromTemplateEntries(common, classTag, "COMMON") end
	if specEntries then mergeAuraRulesFromTemplateEntries(specEntries, classTag, spec) end
	local ACR = LibStub("AceConfigRegistry-3.0", true)
	if ACR then ACR:NotifyChange("ZSBT_BuffRules") end
end

function ZSBT.ApplyCurrentClassSpecTemplates_Merge()
	local classTag = getPlayerClassTag()
	if not classTag then DebugPrint("ApplyCurrentClassSpecTemplates_Merge: could not detect class.") return end
	local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
	local tpl = sc and sc.templates
	local applyAll = tpl and tpl.applyAllSpecs == true

	if applyAll then
		DebugPrint(("Applying templates for %s (ALL SPECS)..."):format(tostring(classTag)))
		local bySpell = ZSBT.RuleTemplates and ZSBT.RuleTemplates.spellRules and ZSBT.RuleTemplates.spellRules[classTag]
		if bySpell then
			if bySpell.COMMON then mergeSpellRulesFromTemplateEntries(bySpell.COMMON, classTag, "COMMON") end
			for specKey, entries in pairs(bySpell) do
				if specKey ~= "COMMON" and type(entries) == "table" then
					mergeSpellRulesFromTemplateEntries(entries, classTag, specKey)
				end
			end
		end

		local byAura = ZSBT.RuleTemplates and ZSBT.RuleTemplates.auraRules and ZSBT.RuleTemplates.auraRules[classTag]
		if byAura then
			if byAura.COMMON then mergeAuraRulesFromTemplateEntries(byAura.COMMON, classTag, "COMMON") end
			for specKey, entries in pairs(byAura) do
				if specKey ~= "COMMON" and type(entries) == "table" then
					mergeAuraRulesFromTemplateEntries(entries, classTag, specKey)
				end
			end
		end

		local ACR = LibStub("AceConfigRegistry-3.0", true)
		if ACR then
			ACR:NotifyChange("ZSBT_SpellRules")
			ACR:NotifyChange("ZSBT_BuffRules")
		end
		return
	end

	local specTag = getPlayerSpecNameTag(classTag)
	DebugPrint(("Applying templates for %s/%s..."):format(tostring(classTag), tostring(specTag)))
	ZSBT.ApplySpellRuleTemplate_Merge(classTag, specTag)
	ZSBT.ApplyAuraRuleTemplate_Merge(classTag, specTag)
end

-- Seed: migrate the existing Warrior presets into the generic template registry.
do
	local sr = ensureTemplateTable("spellRules", "WARRIOR")
	if type(sr.COMMON) ~= "table" then
		sr.COMMON = {
			{ spellIDs = {115767, 262115}, throttleSec = 0.40 }, -- Deep Wounds
			{ spellIDs = {772}, throttleSec = 0.35 },           -- Rend
			{ spellIDs = {6343}, throttleSec = 0.25 },          -- Thunder Clap
			{ spellIDs = {190411, 1680}, throttleSec = 0.20 },  -- Whirlwind
			{ spellIDs = {1464}, throttleSec = 0.15 },          -- Slam
			{ spellIDs = {163201, 5308}, throttleSec = 0.15 },  -- Execute
			{ spellIDs = {23922}, throttleSec = 0.15 },         -- Shield Slam
			{ spellIDs = {6572}, throttleSec = 0.15 },          -- Revenge
		}
	end
	if type(sr.ARMS) ~= "table" then
		sr.ARMS = {
			{ spellIDs = {12294}, throttleSec = 0.15 },          -- Mortal Strike
			{ spellIDs = {7384}, throttleSec = 0.15 },           -- Overpower
			{ spellIDs = {262161, 167105}, throttleSec = 0.25 }, -- Warbreaker / Colossus Smash
			{ spellIDs = {227847}, throttleSec = 0.40 },         -- Bladestorm
		}
	end
	if type(sr.FURY) ~= "table" then
		sr.FURY = {
			{ spellIDs = {23881}, throttleSec = 0.15 },          -- Bloodthirst
			{ spellIDs = {85288}, throttleSec = 0.15 },          -- Raging Blow
			{ spellIDs = {184367}, throttleSec = 0.25 },         -- Rampage
			{ spellIDs = {280735}, throttleSec = 0.35 },         -- Siegebreaker
		}
	end
	if type(sr.PROT) ~= "table" then
		sr.PROT = {
			{ spellIDs = {20243}, throttleSec = 0.25 },          -- Devastate
			{ spellIDs = {46968}, throttleSec = 0.35 },          -- Shockwave
		}
	end
end

-- Seed: conservative starter spell templates for other classes/specs.
-- NOTE: IDs vary across expansions; we use small candidate lists and only apply what the player actually knows.
do
	local function seedSpell(classTag, specTag, entries)
		local t = ensureTemplateTable("spellRules", classTag)
		if type(t[specTag]) ~= "table" then
			t[specTag] = entries
		end
	end

	-- DEATHKNIGHT
	seedSpell("DEATHKNIGHT", "COMMON", {
		{ spellIDs = {55078}, throttleSec = 0.35 }, -- Blood Plague
		{ spellIDs = {55095}, throttleSec = 0.35 }, -- Frost Fever
		{ spellIDs = {49998}, throttleSec = 0.20 }, -- Death Strike
		{ spellIDs = {47541}, throttleSec = 0.20 }, -- Death Coil
		{ spellIDs = {43265, 52212}, throttleSec = 0.35 }, -- Death and Decay
	})
	seedSpell("DEATHKNIGHT", "BLOOD", {
		{ spellIDs = {50842}, throttleSec = 0.35 }, -- Blood Boil
		{ spellIDs = {206930}, throttleSec = 0.45 }, -- Heart Strike (varies; harmless if missing)
	})
	seedSpell("DEATHKNIGHT", "FROST", {
		{ spellIDs = {49143}, throttleSec = 0.25 }, -- Frost Strike
		{ spellIDs = {49184}, throttleSec = 0.25 }, -- Howling Blast
	})
	seedSpell("DEATHKNIGHT", "UNHOLY", {
		{ spellIDs = {77575}, throttleSec = 0.25 }, -- Outbreak
		{ spellIDs = {85948}, throttleSec = 0.30 }, -- Festering Strike
	})

	-- DEMONHUNTER
	seedSpell("DEMONHUNTER", "COMMON", {
		{ spellIDs = {258920}, throttleSec = 0.35 }, -- Immolation Aura
		{ spellIDs = {162243}, throttleSec = 0.25 }, -- Demon's Bite
		{ spellIDs = {210153}, throttleSec = 0.25 }, -- Death Sweep
		{ spellIDs = {198013}, throttleSec = 0.45 }, -- Eye Beam
	})
	seedSpell("DEMONHUNTER", "HAVOC", {
		{ spellIDs = {258921, 258860}, throttleSec = 0.35 }, -- Fel Barrage / similar
		{ spellIDs = {201427}, throttleSec = 0.30 }, -- Annihilation
	})
	seedSpell("DEMONHUNTER", "VENGE", {
		{ spellIDs = {189112}, throttleSec = 0.35 }, -- Infernal Strike
	})

	-- DRUID
	seedSpell("DRUID", "COMMON", {
		{ spellIDs = {8921}, throttleSec = 0.30 }, -- Moonfire
		{ spellIDs = {93402}, throttleSec = 0.30 }, -- Sunfire
		{ spellIDs = {77758}, throttleSec = 0.35 }, -- Thrash
		{ spellIDs = {1079}, throttleSec = 0.35 }, -- Rip
		{ spellIDs = {1822}, throttleSec = 0.25 }, -- Rake
	})
	seedSpell("DRUID", "BAL", {
		{ spellIDs = {190984}, throttleSec = 0.35 }, -- Solar Wrath
		{ spellIDs = {194153}, throttleSec = 0.35 }, -- Lunar Strike
	})
	seedSpell("DRUID", "FERAL", {
		{ spellIDs = {5221}, throttleSec = 0.25 }, -- Shred
		{ spellIDs = {22568}, throttleSec = 0.25 }, -- Ferocious Bite
	})
	seedSpell("DRUID", "GUARD", {
		{ spellIDs = {6807}, throttleSec = 0.25 }, -- Maul
		{ spellIDs = {192090}, throttleSec = 0.35 }, -- Thrash (Guardian alt)
	})
	seedSpell("DRUID", "RESTO", {
		{ spellIDs = {48438}, throttleSec = 0.45 }, -- Wild Growth
		{ spellIDs = {774}, throttleSec = 0.30 }, -- Rejuvenation
	})

	-- EVOKER
	seedSpell("EVOKER", "COMMON", {
		{ spellIDs = {356995}, throttleSec = 0.30 }, -- Disintegrate
		{ spellIDs = {357208}, throttleSec = 0.45 }, -- Fire Breath
		{ spellIDs = {361469}, throttleSec = 0.35 }, -- Living Flame
	})
	seedSpell("EVOKER", "DEV", {
		{ spellIDs = {359073}, throttleSec = 0.40 }, -- Eternity Surge
	})
	seedSpell("EVOKER", "PRES", {
		{ spellIDs = {367226}, throttleSec = 0.50 }, -- Spiritbloom
		{ spellIDs = {361469}, throttleSec = 0.35 }, -- Living Flame (heals)
	})
	seedSpell("EVOKER", "AUG", {
		{ spellIDs = {395152}, throttleSec = 0.45 }, -- Eruption
	})

	-- HUNTER
	seedSpell("HUNTER", "COMMON", {
		{ spellIDs = {75}, throttleSec = 0.20 }, -- Auto Shot
		{ spellIDs = {2643}, throttleSec = 0.25 }, -- Multi-Shot
		{ spellIDs = {56641}, throttleSec = 0.25 }, -- Steady Shot
		{ spellIDs = {1978, 271788}, throttleSec = 0.35 }, -- Serpent Sting (varies)
	})
	seedSpell("HUNTER", "BM", {
		{ spellIDs = {34026}, throttleSec = 0.25 }, -- Kill Command
		{ spellIDs = {193455}, throttleSec = 0.35 }, -- Cobra Shot
	})
	seedSpell("HUNTER", "MM", {
		{ spellIDs = {19434}, throttleSec = 0.35 }, -- Aimed Shot
		{ spellIDs = {257620}, throttleSec = 0.35 }, -- Multi-Shot / Trick Shots related
	})
	seedSpell("HUNTER", "SV", {
		{ spellIDs = {259387}, throttleSec = 0.30 }, -- Mongoose Bite
		{ spellIDs = {271014}, throttleSec = 0.35 }, -- Wildfire Bomb
	})

	-- MAGE
	seedSpell("MAGE", "COMMON", {
		{ spellIDs = {1449}, throttleSec = 0.30 }, -- Arcane Explosion
		{ spellIDs = {5143}, throttleSec = 0.35 }, -- Arcane Missiles
		{ spellIDs = {116}, throttleSec = 0.25 }, -- Frostbolt
		{ spellIDs = {133}, throttleSec = 0.25 }, -- Fireball
		{ spellIDs = {30455}, throttleSec = 0.25 }, -- Ice Lance
		{ spellIDs = {108853}, throttleSec = 0.25 }, -- Fire Blast
		{ spellIDs = {190356}, throttleSec = 0.45 }, -- Blizzard
	})
	seedSpell("MAGE", "ARCANE", {
		{ spellIDs = {30451}, throttleSec = 0.25 }, -- Arcane Blast
		{ spellIDs = {44425}, throttleSec = 0.35 }, -- Arcane Barrage
	})
	seedSpell("MAGE", "FIRE", {
		{ spellIDs = {11366}, throttleSec = 0.35 }, -- Pyroblast
		{ spellIDs = {2120}, throttleSec = 0.45 }, -- Flamestrike
	})
	seedSpell("MAGE", "FROST", {
		{ spellIDs = {44614}, throttleSec = 0.35 }, -- Flurry
		{ spellIDs = {84714}, throttleSec = 0.40 }, -- Frozen Orb
	})

	-- MONK
	seedSpell("MONK", "COMMON", {
		{ spellIDs = {100780}, throttleSec = 0.25 }, -- Tiger Palm
		{ spellIDs = {100784}, throttleSec = 0.25 }, -- Blackout Kick
		{ spellIDs = {101546}, throttleSec = 0.35 }, -- Spinning Crane Kick
	})
	seedSpell("MONK", "BREW", {
		{ spellIDs = {121253}, throttleSec = 0.35 }, -- Keg Smash
		{ spellIDs = {115181}, throttleSec = 0.35 }, -- Breath of Fire
	})
	seedSpell("MONK", "WW", {
		{ spellIDs = {107428}, throttleSec = 0.30 }, -- Rising Sun Kick
		{ spellIDs = {113656}, throttleSec = 0.30 }, -- Fists of Fury
	})
	seedSpell("MONK", "MW", {
		{ spellIDs = {116670}, throttleSec = 0.40 }, -- Vivify
		{ spellIDs = {115175}, throttleSec = 0.45 }, -- Soothing Mist
	})

	-- PALADIN
	seedSpell("PALADIN", "COMMON", {
		{ spellIDs = {26573}, throttleSec = 0.35 }, -- Consecration
		{ spellIDs = {20271}, throttleSec = 0.25 }, -- Judgment
		{ spellIDs = {35395}, throttleSec = 0.25 }, -- Crusader Strike
		{ spellIDs = {53595}, throttleSec = 0.30 }, -- Hammer of the Righteous
	})
	seedSpell("PALADIN", "HOLY", {
		{ spellIDs = {20473}, throttleSec = 0.40 }, -- Holy Shock
		{ spellIDs = {85222}, throttleSec = 0.45 }, -- Light of Dawn
	})
	seedSpell("PALADIN", "PROT", {
		{ spellIDs = {31935}, throttleSec = 0.35 }, -- Avenger's Shield
		{ spellIDs = {53600}, throttleSec = 0.30 }, -- Shield of the Righteous
	})
	seedSpell("PALADIN", "RET", {
		{ spellIDs = {85256}, throttleSec = 0.25 }, -- Templar's Verdict
		{ spellIDs = {53385}, throttleSec = 0.35 }, -- Divine Storm
	})

	-- PRIEST
	seedSpell("PRIEST", "COMMON", {
		{ spellIDs = {589}, throttleSec = 0.35 }, -- Shadow Word: Pain
		{ spellIDs = {34914}, throttleSec = 0.35 }, -- Vampiric Touch
		{ spellIDs = {15407}, throttleSec = 0.35 }, -- Mind Flay
	})
	seedSpell("PRIEST", "DISC", {
		{ spellIDs = {47540}, throttleSec = 0.35 }, -- Penance
		{ spellIDs = {585}, throttleSec = 0.25 }, -- Smite
	})
	seedSpell("PRIEST", "HOLY", {
		{ spellIDs = {2061}, throttleSec = 0.30 }, -- Flash Heal
		{ spellIDs = {34861}, throttleSec = 0.45 }, -- Sanctify
	})
	seedSpell("PRIEST", "SHADOW", {
		{ spellIDs = {8092}, throttleSec = 0.35 }, -- Mind Blast
		{ spellIDs = {228260}, throttleSec = 0.45 }, -- Void Eruption
	})

	-- ROGUE
	seedSpell("ROGUE", "COMMON", {
		{ spellIDs = {1752}, throttleSec = 0.20 }, -- Sinister Strike
		{ spellIDs = {1943}, throttleSec = 0.35 }, -- Rupture
		{ spellIDs = {196819}, throttleSec = 0.35 }, -- Eviscerate (alt)
	})
	seedSpell("ROGUE", "ASSASS", {
		{ spellIDs = {703}, throttleSec = 0.35 }, -- Garrote
		{ spellIDs = {121411}, throttleSec = 0.35 }, -- Crimson Tempest
	})
	seedSpell("ROGUE", "OUTLAW", {
		{ spellIDs = {193315}, throttleSec = 0.25 }, -- Saber Slash
		{ spellIDs = {185763}, throttleSec = 0.35 }, -- Pistol Shot
	})
	seedSpell("ROGUE", "SUB", {
		{ spellIDs = {53}, throttleSec = 0.25 }, -- Backstab
		{ spellIDs = {196819, 32645}, throttleSec = 0.35 }, -- Eviscerate/Ambush alt
	})

	-- SHAMAN
	seedSpell("SHAMAN", "COMMON", {
		{ spellIDs = {188389}, throttleSec = 0.35 }, -- Flame Shock
		{ spellIDs = {188443, 421}, throttleSec = 0.40 }, -- Chain Lightning
		{ spellIDs = {403}, throttleSec = 0.30 }, -- Lightning Bolt
	})
	seedSpell("SHAMAN", "ELE", {
		{ spellIDs = {51505}, throttleSec = 0.40 }, -- Lava Burst
		{ spellIDs = {61882}, throttleSec = 0.45 }, -- Earthquake
	})
	seedSpell("SHAMAN", "ENH", {
		{ spellIDs = {17364}, throttleSec = 0.25 }, -- Stormstrike
		{ spellIDs = {60103}, throttleSec = 0.35 }, -- Lava Lash
	})
	seedSpell("SHAMAN", "RESTO", {
		{ spellIDs = {1064}, throttleSec = 0.45 }, -- Chain Heal
		{ spellIDs = {61295}, throttleSec = 0.45 }, -- Riptide
	})

	-- WARLOCK
	seedSpell("WARLOCK", "COMMON", {
	})
	seedSpell("WARLOCK", "AFF", {
		{ spellIDs = {172}, throttleSec = 0.35 }, -- Corruption
		{ spellIDs = {980}, throttleSec = 0.35 }, -- Agony
		{ spellIDs = {30108}, throttleSec = 0.45 }, -- Unstable Affliction (legacy)
		{ spellIDs = {198590}, throttleSec = 0.35 }, -- Drain Soul
		{ spellIDs = {205180}, throttleSec = 0.45 }, -- Summon Darkglare
	})
	seedSpell("WARLOCK", "DEMO", {
		{ spellIDs = {686}, throttleSec = 0.25 }, -- Shadow Bolt
		{ spellIDs = {105174}, throttleSec = 0.30 }, -- Hand of Gul'dan
		{ spellIDs = {104316}, throttleSec = 0.35 }, -- Call Dreadstalkers
	})
	seedSpell("WARLOCK", "DESTRO", {
		{ spellIDs = {348}, throttleSec = 0.35 }, -- Immolate
		{ spellIDs = {29722}, throttleSec = 0.35 }, -- Incinerate
		{ spellIDs = {116858}, throttleSec = 0.40 }, -- Chaos Bolt
		{ spellIDs = {5740}, throttleSec = 0.45 }, -- Rain of Fire
	})

	-- Add a minimal aura template baseline (conservative): common long-term buffs that are often noisy.
	local function seedAura(classTag, specTag, entries)
		local t = ensureTemplateTable("auraRules", classTag)
		if type(t[specTag]) ~= "table" then
			t[specTag] = entries
		end
	end
	seedAura("MAGE", "COMMON", {
		{ spellIDs = {1459}, throttleSec = 1.00, suppressGain = true, suppressFade = true }, -- Arcane Intellect
	})
	seedAura("MAGE", "ARCANE", {
		{ spellIDs = {12042}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("MAGE", "FIRE", {
		{ spellIDs = {190319}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("MAGE", "FROST", {
		{ spellIDs = {12472}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("PRIEST", "COMMON", {
		{ spellIDs = {21562}, throttleSec = 1.00, suppressGain = true, suppressFade = true }, -- Power Word: Fortitude
	})
	seedAura("PRIEST", "DISC", {
		{ spellIDs = {10060}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {194384}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("PRIEST", "HOLY", {
		{ spellIDs = {200183}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("PRIEST", "SHADOW", {
		{ spellIDs = {194249, 391109}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("WARRIOR", "COMMON", {
		{ spellIDs = {6673}, throttleSec = 1.00, suppressGain = true, suppressFade = true }, -- Battle Shout
		{ spellIDs = {1719}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {260708}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("WARRIOR", "PROT", {
		{ spellIDs = {871}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {2565}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {1160}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DRUID", "COMMON", {
		{ spellIDs = {1126}, throttleSec = 1.00, suppressGain = true, suppressFade = true }, -- Mark of the Wild
	})
	seedAura("DRUID", "BAL", {
		{ spellIDs = {194223}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {194223, 102560}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DRUID", "FERAL", {
		{ spellIDs = {5217}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {106951}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DRUID", "GUARD", {
		{ spellIDs = {192081}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {22812}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DRUID", "RESTO", {
		{ spellIDs = {33891}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {102342}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("PALADIN", "COMMON", {
		{ spellIDs = {465, 19746}, throttleSec = 1.00, suppressGain = true, suppressFade = true },
	})
	seedAura("PALADIN", "HOLY", {
		{ spellIDs = {31884}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {216331}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("PALADIN", "PROT", {
		{ spellIDs = {31850}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {86659}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("PALADIN", "RET", {
		{ spellIDs = {31884}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {231895}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("HUNTER", "COMMON", {
		{ spellIDs = {19506}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("HUNTER", "BM", {
		{ spellIDs = {19574}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {193530}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("HUNTER", "MM", {
		{ spellIDs = {288613}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {260402}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("HUNTER", "SV", {
		{ spellIDs = {266779}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("ROGUE", "COMMON", {
		{ spellIDs = {1966}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("ROGUE", "ASSASS", {
		{ spellIDs = {121471}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {32645, 360194}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("ROGUE", "OUTLAW", {
		{ spellIDs = {315496}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("ROGUE", "SUB", {
		{ spellIDs = {185422}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("SHAMAN", "COMMON", {
		{ spellIDs = {2825, 32182}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("SHAMAN", "ELE", {
		{ spellIDs = {114050}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("SHAMAN", "ENH", {
		{ spellIDs = {30823}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("SHAMAN", "RESTO", {
		{ spellIDs = {16191}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("WARLOCK", "COMMON", {
		{ spellIDs = {104773}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("WARLOCK", "AFF", {
		{ spellIDs = {113860}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("WARLOCK", "DEMO", {
		{ spellIDs = {196099}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("WARLOCK", "DESTRO", {
	})
	seedAura("DEATHKNIGHT", "COMMON", {
		{ spellIDs = {48792}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DEATHKNIGHT", "BLOOD", {
		{ spellIDs = {55233}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DEATHKNIGHT", "FROST", {
		{ spellIDs = {51271}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DEATHKNIGHT", "UNHOLY", {
	})
	seedAura("DEMONHUNTER", "HAVOC", {
		{ spellIDs = {162264}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("DEMONHUNTER", "VENGE", {
		{ spellIDs = {203720}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {204021}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("MONK", "BREW", {
		{ spellIDs = {115308}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
		{ spellIDs = {215479}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("MONK", "WW", {
		{ spellIDs = {137639}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("MONK", "MW", {
		{ spellIDs = {197908}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("EVOKER", "DEV", {
		{ spellIDs = {375087}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("EVOKER", "PRES", {
		{ spellIDs = {370537}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
	seedAura("EVOKER", "AUG", {
		{ spellIDs = {404977, 406732}, throttleSec = 1.00, suppressGain = false, suppressFade = true },
	})
end


------------------------------------------------------------------------
-- TAB 0: QUICK START
-- Setup-first tab with the most common controls and actions.
------------------------------------------------------------------------
function ZSBT.BuildTab_QuickStart()
	local function general()
		return ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
	end

	local function core()
		return ZSBT and ZSBT.Core or nil
	end

	local function notify()
		local reg = LibStub and LibStub("AceConfigRegistry-3.0", true)
		if reg and reg.NotifyChange then
			reg:NotifyChange("ZSBT")
		end
	end

	local function toggleUnlock()
		if ZSBT and ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() then
			if ZSBT.HideScrollAreaFrames then ZSBT.HideScrollAreaFrames() end
			return
		end
		if ZSBT and ZSBT.ShowScrollAreaFrames then ZSBT.ShowScrollAreaFrames() end
	end

	local function testNotifications()
		if ZSBT and ZSBT.TestScrollArea then
			ZSBT.TestScrollArea("Notifications")
		end
	end

	local function testIncoming()
		if ZSBT and ZSBT.TestIncomingDamageCrit then
			ZSBT.TestIncomingDamageCrit()
		end
		if ZSBT and ZSBT.TestIncomingHealCrit then
			ZSBT.TestIncomingHealCrit()
		end
	end

	local function testOutgoing()
		if not (ZSBT and ZSBT.TestScrollAreaCrit) then return end
		local areaToTest = "Outgoing"
		local oc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.outgoing and ZSBT.db.profile.outgoing.crits
		if oc and oc.enabled == true and type(oc.scrollArea) == "string" and oc.scrollArea ~= "" then
			areaToTest = oc.scrollArea
		end
		ZSBT.TestScrollAreaCrit(areaToTest)
	end

	return {
		type  = "group",
		name  = L["|cFFFFD100Quick Start|r"],
		order = 0.5,
		args  = {
			header = { type = "header", name = L["Quick Start"], order = 1 },
			desc = {
				type = "description",
				name = L["Get ZSBT working quickly: enable output, place scroll areas, and test."],
				order = 2,
				fontSize = "medium",
			},

			masterHeader = { type = "header", name = L["Master Controls"], order = 10 },
			enabled = {
				type = "toggle",
				name = L["Enable ZSBT"],
				desc = L["Master switch to enable or disable all ZSBT output."],
				width = "full",
				order = 11,
				get = function()
					local g = general(); return g and g.enabled == true
				end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.enabled = v and true or false
					local c = core(); if c and c.SetEnabled then c:SetEnabled(g.enabled == true) end
					notify()
				end,
			},
			combatOnly = {
				type = "toggle",
				name = L["Combat Only Mode"],
				desc = L["Only display ZSBT output while you are in combat."],
				width = "full",
				order = 12,
				get = function()
					local g = general(); return g and g.combatOnly == true
				end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.combatOnly = v and true or false
					notify()
				end,
			},

			blizzardHeader = { type = "header", name = L["Blizzard Combat Text"], order = 20 },
			hideBlizzardFCT = {
				type = "toggle",
				name = L["Hide Blizzard Combat Text"],
				desc = L["Controls whether ZSBT hides Blizzard combat text.\n\nThis modifies Blizzard CVars, which persist even if you disable or uninstall ZSBT. Turn this off to restore Blizzard combat text."],
				order = 21,
				width = "full",
				get = function()
					local g = general(); if not g then return false end
					if g.hideBlizzardFCT ~= nil then return g.hideBlizzardFCT == true end
					local mode = g.blizzardFCTSuppressMode
					if mode == nil then
						return g.suppressBlizzardFCT == true
					end
					return mode ~= "none"
				end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCT = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			hideBlizzardFCTOutgoing = {
				type = "toggle",
				name = L["Hide Blizzard Outgoing Damage"],
				order = 21.1,
				width = "full",
				hidden = function() local g = general(); return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = general(); return g and g.hideBlizzardFCTOutgoing ~= false end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCTOutgoing = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			hideBlizzardFCTIncomingDamage = {
				type = "toggle",
				name = L["Hide Blizzard Incoming Damage"],
				order = 21.2,
				width = "full",
				hidden = function() local g = general(); return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = general(); return g and g.hideBlizzardFCTIncomingDamage ~= false end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCTIncomingDamage = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			hideBlizzardFCTIncomingHealing = {
				type = "toggle",
				name = L["Hide Blizzard Incoming Healing"],
				order = 21.3,
				width = "full",
				hidden = function() local g = general(); return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = general(); return g and g.hideBlizzardFCTIncomingHealing ~= false end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCTIncomingHealing = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			hideBlizzardFCTReactives = {
				type = "toggle",
				name = L["Hide Blizzard Reactives / Procs"],
				order = 21.4,
				width = "full",
				hidden = function() local g = general(); return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = general(); return g and g.hideBlizzardFCTReactives ~= false end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCTReactives = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			hideBlizzardFCTXPRepHonor = {
				type = "toggle",
				name = L["Hide Blizzard XP / Rep / Honor"],
				order = 21.5,
				width = "full",
				hidden = function() local g = general(); return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = general(); return g and g.hideBlizzardFCTXPRepHonor ~= false end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCTXPRepHonor = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			hideBlizzardFCTResourceGains = {
				type = "toggle",
				name = L["Hide Blizzard Resource Gains"],
				order = 21.6,
				width = "full",
				hidden = function() local g = general(); return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = general(); return g and g.hideBlizzardFCTResourceGains ~= false end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCTResourceGains = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			hideBlizzardFCTPet = {
				type = "toggle",
				name = L["Hide Blizzard Pet Combat Text"],
				order = 21.7,
				width = "full",
				hidden = function() local g = general(); return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = general(); return g and g.hideBlizzardFCTPet ~= false end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.hideBlizzardFCTPet = v and true or false
					local c = core(); if c and c.ApplyBlizzardFCTCVars then c:ApplyBlizzardFCTCVars() end
					notify()
				end,
			},
			restoreBlizzardFCTNow = {
				type = "execute",
				name = L["Restore Blizzard Combat Text Now"],
				desc = L["Restore Blizzard combat text now (panic button). Also turns off ZSBT's suppression so it is not re-applied."],
				order = 22,
				width = "full",
				disabled = function()
					return general() == nil
				end,
				func = function()
					local g = general()
					if g then g.hideBlizzardFCT = false end
					local c = core(); if c and c.RestoreBlizzardFCT then c:RestoreBlizzardFCT(true) end
					notify()
				end,
			},

			scrollAreaHeader = { type = "header", name = L["Scroll Areas"], order = 30 },
			unlockScrollAreas = {
				type = "execute",
				name = function()
					if ZSBT and ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() then
						return L["Lock Scroll Areas"]
					end
					return L["Unlock Scroll Areas"]
				end,
				desc = L["Show draggable frames on screen for each scroll area. Drag to reposition, then lock to save."],
				order = 31,
				width = "full",
				func = function() toggleUnlock(); notify() end,
			},
			testNotifications = {
				type = "execute",
				name = L["Test Notifications"],
				desc = L["Fire test text into the Notifications scroll area."],
				order = 32,
				width = "full",
				func = function() testNotifications() end,
			},
			testIncoming = {
				type = "execute",
				name = L["Test Incoming"],
				desc = L["Fire test incoming damage/heal text into your configured Incoming areas."],
				order = 33,
				width = "full",
				func = function() testIncoming() end,
			},
			testOutgoing = {
				type = "execute",
				name = L["Test Outgoing"],
				desc = L["Fire test outgoing text into your configured Outgoing areas."],
				order = 34,
				width = "full",
				func = function() testOutgoing() end,
			},

			quickBarHeader = { type = "header", name = L["Quick Control Bar"], order = 40 },
			quickControlBarEnabled = {
				type = "toggle",
				name = L["Enable Quick Control Bar"],
				desc = L["Show a draggable on-screen bar for quickly toggling instance/open-world tuning settings and unlocking scroll areas."],
				order = 41,
				width = "full",
				get = function()
					local g = general(); return g and g.quickControlBarEnabled == true
				end,
				set = function(_, v)
					local g = general(); if not g then return end
					g.quickControlBarEnabled = v and true or false
					local qb = ZSBT and ZSBT.UI and ZSBT.UI.QuickControlBar
					if qb and qb.Init then qb:Init() end
					if qb and qb.RefreshVisibility then qb:RefreshVisibility() end
					notify()
				end,
			},
			quickControlBarResetPos = {
				type = "execute",
				name = L["Reset Quick Control Bar Position"],
				desc = L["Reset the Quick Control Bar position to the default."],
				order = 41.1,
				width = "full",
				disabled = function()
					local g = general(); return not (g and g.quickControlBarEnabled == true)
				end,
				func = function()
					local qb = ZSBT and ZSBT.UI and ZSBT.UI.QuickControlBar
					if qb and qb.ResetPosition then
						qb:ResetPosition()
					elseif qb and qb._frame then
						local g = general()
						if g then
							g.quickControlBarPos = { x = 0, y = 220 }
						end
						if qb.Init then qb:Init() end
					end
					notify()
				end,
			},
		},
	}
end

------------------------------------------------------------------------
-- TAB 0.5: DISPLAY
-- Consolidated entry point for Scroll Areas + Media.
------------------------------------------------------------------------
function ZSBT.BuildTab_Display()
	local sa = ZSBT.BuildTab_ScrollAreas and ZSBT.BuildTab_ScrollAreas() or nil
	local media = ZSBT.BuildTab_Media and ZSBT.BuildTab_Media() or nil
	if type(sa) == "table" then
		sa.order = 1
		sa.name = L["|cFFFFD100Scroll Areas|r"]
	end
	if type(media) == "table" then
		media.order = 2
		media.name = "|cFFFFD100Media|r"
	end

	return {
		type = "group",
		name = L["|cFFFFD100Display|r"],
		order = 5,
		childGroups = "tree",
		args = {
			scrollAreas = sa or { type = "group", name = L["|cFFFFD100Scroll Areas|r"], order = 1, args = {} },
			media = media or { type = "group", name = L["|cFFFFD100Media|r"], order = 2, args = {} },
		},
	}
end

------------------------------------------------------------------------
-- TAB 0.75: ALERTS
-- Consolidated entry point for Notifications + Triggers + Cooldowns.
------------------------------------------------------------------------
function ZSBT.BuildTab_Alerts()
	local notifications = ZSBT.BuildTab_Notifications and ZSBT.BuildTab_Notifications() or nil
	local triggers = ZSBT.BuildTab_Triggers and ZSBT.BuildTab_Triggers() or nil
	local cooldowns = ZSBT.BuildTab_Cooldowns and ZSBT.BuildTab_Cooldowns() or nil
	if type(notifications) == "table" then
		notifications.order = 1
		notifications.name = "|cFFFFD100Notifications|r"
	end
	if type(triggers) == "table" then
		triggers.order = 2
		triggers.name = "|cFFFFD100Triggers|r"
	end
	if type(cooldowns) == "table" then
		cooldowns.order = 3
		cooldowns.name = "|cFFFFD100Cooldowns|r"
	end

	return {
		type = "group",
		name = L["|cFFFFD100Alerts|r"],
		order = 5,
		childGroups = "tree",
		args = {
			alertsIntro = {
				type  = "description",
				name  = L["AlertsPageIntro"],
                fontSize = "large",
				width = "full",
				order = 0.01,
			},
			notifications = notifications or { type = "group", name = L["|cFFFFD100Notifications|r"], order = 1, args = {} },
			triggers = triggers or { type = "group", name = L["|cFFFFD100Triggers|r"], order = 2, args = {} },
			cooldowns = cooldowns or { type = "group", name = L["|cFFFFD100Cooldowns|r"], order = 3, args = {} },
		},
	}
end

------------------------------------------------------------------------
-- TAB 0.9: COMBAT TEXT
-- Consolidated entry point for Incoming + Outgoing + Pets + Spam Control.
------------------------------------------------------------------------
function ZSBT.BuildTab_CombatText()
	local incoming = ZSBT.BuildTab_Incoming and ZSBT.BuildTab_Incoming() or nil
	local outgoing = ZSBT.BuildTab_Outgoing and ZSBT.BuildTab_Outgoing() or nil
	local pets = ZSBT.BuildTab_Pets and ZSBT.BuildTab_Pets() or nil
	local spamControl = ZSBT.BuildTab_SpamControl and ZSBT.BuildTab_SpamControl() or nil

	if ZSBT._shellMode ~= true then
		-- Legacy UI: original Incoming/Outgoing/Pets group structure.
		if type(incoming) == "table" then
			incoming.order = 1
			incoming.name = "|cFFFFD100Incoming|r"
		end
		if type(outgoing) == "table" then
			outgoing.order = 2
			outgoing.name = "|cFFFFD100Outgoing|r"
		end
		if type(pets) == "table" then
			pets.order = 3
			pets.name = "|cFFFFD100Pets|r"
		end
		if type(spamControl) == "table" then
			spamControl.order = 4
			spamControl.name = L["|cFFFFD100Spam Control|r"]
		end
		return {
			type = "group",
			name = L["|cFFFFD100Combat Text|r"],
			order = 3,
			childGroups = "tree",
			args = {
				incoming = incoming or { type = "group", name = L["|cFFFFD100Incoming|r"], order = 1, args = {} },
				outgoing = outgoing or { type = "group", name = L["|cFFFFD100Outgoing|r"], order = 2, args = {} },
				pets = pets or { type = "group", name = L["|cFFFFD100Pets|r"], order = 3, args = {} },
				spamControl = spamControl or { type = "group", name = L["|cFFFFD100Spam Control|r"], order = 4, args = {} },
			},
		}
	end

	-- Shell UI: category buckets harvested from the builders above.
	if type(spamControl) == "table" then
		spamControl.order = 8
		spamControl.name = L["|cFFFFD100Spam Control|r"]
	end

	local cb = ZSBT._combatBuckets or {}
	local inB = cb.incoming or {}
	local outB = cb.outgoing or {}
	local petB = cb.pets or {}

	-- Misses buckets: harvested "Show Misses / Avoids" toggle plus the
	-- dedicated misses.* extras (scroll area, color, hidden types).
	inB.miss = inB.miss or {}
	for k, v in pairs(ZSBT._MissBucketExtras("incoming")) do inB.miss[k] = v end
	outB.miss = outB.miss or {}
	for k, v in pairs(ZSBT._MissBucketExtras("outgoing")) do outB.miss[k] = v end

	-- Normalize every bucket to the canonical option flow.
	ZSBT._orderBucket(inB.damage, ZSBT._BUCKET_ORDER.incomingDamage)
	ZSBT._orderBucket(inB.heal, ZSBT._BUCKET_ORDER.incomingHealing)
	ZSBT._orderBucket(inB.miss, ZSBT._BUCKET_ORDER.incomingMisses)
	ZSBT._orderBucket(outB.damage, ZSBT._BUCKET_ORDER.outgoingDamage)
	ZSBT._orderBucket(outB.heal, ZSBT._BUCKET_ORDER.outgoingHealing)
	ZSBT._orderBucket(outB.miss, ZSBT._BUCKET_ORDER.outgoingMisses)
	ZSBT._orderBucket(petB.incoming, ZSBT._BUCKET_ORDER.petIncomingDamage)
	ZSBT._orderBucket(petB.healing, ZSBT._BUCKET_ORDER.petHealing)
	ZSBT._orderBucket(petB.outgoing, ZSBT._BUCKET_ORDER.petOutgoingDamage)

	return {
		type = "group",
		name = L["|cFFFFD100Combat Text|r"],
		order = 3,
		childGroups = "tree",
		args = {
			combatTextIntro = {
				type  = "description",
				name  = L["CombatTextPageIntro"],
                fontSize = "large",
				width = "full",
				order = 0.01,
			},
			incomingDamage = ZSBT._BucketGroup(L["Incoming Damage"], inB.damage, 1),
			incomingHealing = ZSBT._BucketGroup(L["Incoming Healing"], inB.heal, 2),
			incomingMisses = ZSBT._BucketGroup(L["Incoming Misses"], inB.miss, 3),
			outgoingDamage = ZSBT._BucketGroup(L["Outgoing Damage"], outB.damage, 4),
			outgoingHealing = ZSBT._BucketGroup(L["Outgoing Healing"], outB.heal, 5),
			outgoingMisses = ZSBT._BucketGroup(L["Outgoing Misses"], outB.miss, 6),
			petIncomingDamage = ZSBT._BucketGroup(L["Incoming Pet Damage"], petB.incoming, 7),
			petHealing = ZSBT._BucketGroup(L["Incoming Pet Healing"], petB.healing, 8),
			petOutgoingDamage = ZSBT._BucketGroup(L["Outgoing Pet Damage"], petB.outgoing, 9),
			spamControl = spamControl or { type = "group", name = L["|cFFFFD100Spam Control|r"], order = 10, args = {} },
		},
	}
end
function ZSBT.BuildTab_Crits()
	return {
		type = "group",
		name = L["|cFFFFD100Crits|r"],
		order = 4,
		childGroups = "tree",
		args = {
            critsIntro = {
                type  = "description",
                name  = L["CritsPageIntro"],
                fontSize = "large",
                width = "full",
                order = 0.01,
            },
            incomingCritDamage = ZSBT._shellMode and ZSBT._CritBucketGroup(L["Incoming Crit Damage"], ZSBT._critBuckets.incoming and ZSBT._critBuckets.incoming.damage, 40) or nil,
            incomingCritHealing = ZSBT._shellMode and ZSBT._CritBucketGroup(L["Incoming Crit Heals"], ZSBT._critBuckets.incoming and ZSBT._critBuckets.incoming.heal, 41) or nil,
            outgoingCritDamage = ZSBT._shellMode and ZSBT._CritBucketGroup(L["Outgoing Crit Damage"], ZSBT._critBuckets.outgoing and ZSBT._critBuckets.outgoing.damage, 42) or nil,
            outgoingCritHealing = ZSBT._shellMode and ZSBT._CritBucketGroup(L["Outgoing Crit Heals"], ZSBT._critBuckets.outgoing and ZSBT._critBuckets.outgoing.heal, 43) or nil,
            outgoingPetCritDamage = ZSBT._shellMode and ZSBT._CritBucketGroup(L["Outgoing Pet Crits"], ZSBT._critBuckets.pets and ZSBT._critBuckets.pets.damage, 44) or nil,
            incomingPetCritDamage = ZSBT._shellMode and ZSBT._CritBucketGroup(L["Incoming Pet Crits"], ZSBT._critBuckets.pets and ZSBT._critBuckets.pets.incoming, 45) or nil,
            		},
	}
end

------------------------------------------------------------------------
-- TAB: RESOURCES
-- Resource counters + tracker.
------------------------------------------------------------------------
function ZSBT.BuildTab_Resources()
		-- Throttled registry notify for the Resource Tracker setters: range/color
	-- sliders fire set() every pixel while dragging, and a full NotifyChange
	-- revalidates the whole options tree each tick (visible lag).
	local _rtNotifyAt = 0
	local function notifyRt()
		local now = GetTime()
		if now - _rtNotifyAt < 0.15 then return end
		_rtNotifyAt = now
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
	end

return {
		type = "group",
		name = L["|cFFFFD100Resources|r"],
		order = 6,
		childGroups = "tree",
		args = {
resourceTracker = {
				type = "group",
				name = L["Resource Tracker"],
				desc = L["Persistent on-screen resource counter (combo points, holy power, chi, etc.) with optional max-resource alert."],
				order = 8.5,
				args = (function() local rtArgs = {
					rcHeader = { type = "header", name = L["Resource Counters"], order = 3 },
					rcHint = {
						type = "description",
						name = L["Each button opens a separate config window for that resource's on-screen counter."],
						order = 3.05,
						fontSize = "small",
					},
					rtUnlock = {
						type = "execute",
						name = function()
							if ZSBT and ZSBT.IsResourceCounterUnlocked and ZSBT.IsResourceCounterUnlocked() then
								return L["Lock Resource Counters"]
							end
							return L["Unlock Resource Counters"]
						end,
						desc = L["Show the resource counter frames for dragging and resizing without unlocking scroll areas."],
						order = 3.9,
						width = "full",
						func = function()
							if ZSBT and ZSBT.ToggleResourceCounterUnlock then
								ZSBT.ToggleResourceCounterUnlock()
							end
							notifyRt()
						end,
					},
				}
				-- One configure button per resource this class can use with
				-- a real pool: class-token filtered AND requiring a safe
				-- max > 0. Current value is NOT required — it can be a
				-- secret in combat, but the max is static and still proves
				-- the resource exists (warlock mana max=0 stays hidden).
				for i = 0, 20 do
					if ZSBT.CpPowerTypeAllowed and ZSBT.CpPowerTypeAllowed(i)
						and not (ZSBT.PowerTypeSecret and ZSBT.PowerTypeSecret(i)) then
						local mx = UnitPowerMax("player", i)
						if ZSBT.IsSafeNumber(mx) and mx > 0 then
							local pt = i
							rtArgs["rc_" .. i] = {
							type = "execute",
							name = function()
								local label = (ZSBT.PowerTypeName and ZSBT.PowerTypeName(pt)) or ("Power " .. pt)
								local cfg = ZSBT.ResourceCounterConfig and ZSBT.ResourceCounterConfig(pt)
								if cfg and cfg.enabled == true then
									label = label .. "  |cFF66FF66•|r"
								end
								return label
							end,
							desc = L["Open the config window for this resource's on-screen counter."],
							order = 3.1 + i * 0.01,
							width = "full",
							func = function()
								if Addon and Addon.OpenResourceCounterConfig then
									Addon:OpenResourceCounterConfig(pt)
								end
							end,
						}
						end
					end
				end
				return rtArgs
				end)(),
			},
					},
	}
end

function ZSBT.BuildTab_ProfilesRoot()
	local importExport = ZSBT.BuildTab_Profiles and ZSBT.BuildTab_Profiles() or nil
	if type(importExport) == "table" then
		importExport.order = 1
		importExport.name = L["|cFFFFD100Import / Export|r"]
	end

	return {
		type = "group",
		name = L["|cFFFFD100Profiles|r"],
		order = 2.0,
		childGroups = "tree",
		args = {
			profilesIntro = {
				type  = "description",
				name  = L["ProfilesPageIntro"],
				fontSize = "large",
				width = "full",
				order = 0.01,
			},
			importExport = importExport or { type = "group", name = L["|cFFFFD100Import / Export|r"], order = 1, args = {} },
			acedbProfiles = { type = "group", name = L["|cFFFFD100DB Profiles|r"], order = 2, args = {} },
		},
	}
end

------------------------------------------------------------------------
-- TAB 9: MAINTENANCE
-- Container for Help/Troubleshooting and other operational tools.
------------------------------------------------------------------------
function ZSBT.BuildTab_Maintenance()
	return {
		type = "group",
		name = L["|cFFFFD100Maintenance|r"],
		order = 9,
		childGroups = "tree",
		args = {},
	}
end

-------------------------------------------------------------------------
-- TAB 1: GENERAL
-- Master font, global behavior, quick actions, profile management.
-------------------------------------------------------------------------
function ZSBT.BuildTab_General()
    return {
        type  = "group",
		name  = L["|cFFFFD100General|r"],
        order = 1,
        childGroups = "tree",
        args  = ZSBT._groupGeneralArgs({
            -- Branded header
            generalIntro = {
                type  = "description",
                name  = L["GeneralPageIntro"],
                fontSize = "large",
                width = "full",
                order = 0.01,
            },
            brandHeader = {
                type  = "description",
				name  = L["|cFFFFD100Zore's|r |cFFEBF0F5Scrolling Battle Text|r\n"] ..
						L["|cFF808C9Eby "] .. (ZSBT.ADDON_AUTHOR or "Zorellion") .. L["  |  /zsbt  |  v"] .. (ZSBT.VERSION or "1.0") .. "|r",
				fontSize = "large",
				order = 0,
				width = "full",
			},
            brandSpacer = {
                type = "description",
                name = " ",
                order = 0.5,
                width = "full",
            },
            headerMaster = {
                type  = "header",
				name  = L["|cFFFFD100System|r"],
                order = 1,
            },
            enabled = {
                type  = "toggle",
                name  = L["|cFFEBF0F5Enable ZSBT|r"],
                desc  = L["Master switch to enable or disable all ZSBT output."],
                width = "full",
                order = 2,
                get   = function() return ZSBT.db.profile.general.enabled end,
                set   = function(_, val)
                    ZSBT.db.profile.general.enabled = val

                    -- Drive runtime gating immediately (safe no-ops in skeleton layers).
                    if ZSBT.Core and ZSBT.Core.SetEnabled then
                        ZSBT.Core:SetEnabled(val == true)
                    end

                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            combatOnly = {
                type  = "toggle",
                name  = L["Combat Only Mode"],
                desc  = L["Only display ZSBT output while you are in combat."],
                width = "full",
                order = 3,
                get   = function() return ZSBT.db.profile.general.combatOnly end,
                set   = function(_, val)
                    ZSBT.db.profile.general.combatOnly = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },

			hideBlizzardFCT = {
				type = "toggle",
				name = L["Hide Blizzard Combat Text"],
				desc = L["Controls whether ZSBT hides Blizzard combat text."],
				order = 3.5,
				width = "full",
				get = function()
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					return g and g.hideBlizzardFCT == true
				end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCT = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then
						ZSBT.Core:ApplyBlizzardFCTCVars()
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			hideBlizzardFCTOutgoing = {
				type = "toggle",
				name = L["Hide Blizzard Outgoing Damage"],
				order = 3.51,
				width = "full",
				hidden = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return g and g.hideBlizzardFCTOutgoing ~= false end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCTOutgoing = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then ZSBT.Core:ApplyBlizzardFCTCVars() end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			hideBlizzardFCTIncomingDamage = {
				type = "toggle",
				name = L["Hide Blizzard Incoming Damage"],
				order = 3.52,
				width = "full",
				hidden = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return g and g.hideBlizzardFCTIncomingDamage ~= false end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCTIncomingDamage = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then ZSBT.Core:ApplyBlizzardFCTCVars() end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			hideBlizzardFCTIncomingHealing = {
				type = "toggle",
				name = L["Hide Blizzard Incoming Healing"],
				order = 3.53,
				width = "full",
				hidden = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return g and g.hideBlizzardFCTIncomingHealing ~= false end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCTIncomingHealing = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then ZSBT.Core:ApplyBlizzardFCTCVars() end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			hideBlizzardFCTReactives = {
				type = "toggle",
				name = L["Hide Blizzard Reactives / Procs"],
				order = 3.54,
				width = "full",
				hidden = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return g and g.hideBlizzardFCTReactives ~= false end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCTReactives = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then ZSBT.Core:ApplyBlizzardFCTCVars() end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			hideBlizzardFCTXPRepHonor = {
				type = "toggle",
				name = L["Hide Blizzard XP / Rep / Honor"],
				order = 3.55,
				width = "full",
				hidden = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return g and g.hideBlizzardFCTXPRepHonor ~= false end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCTXPRepHonor = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then ZSBT.Core:ApplyBlizzardFCTCVars() end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			hideBlizzardFCTResourceGains = {
				type = "toggle",
				name = L["Hide Blizzard Resource Gains"],
				order = 3.56,
				width = "full",
				hidden = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return g and g.hideBlizzardFCTResourceGains ~= false end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCTResourceGains = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then ZSBT.Core:ApplyBlizzardFCTCVars() end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			hideBlizzardFCTPet = {
				type = "toggle",
				name = L["Hide Blizzard Pet Combat Text"],
				order = 3.57,
				width = "full",
				hidden = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return not (g and g.hideBlizzardFCT == true) end,
				get = function() local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general; return g and g.hideBlizzardFCTPet ~= false end,
				set = function(_, v)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.hideBlizzardFCTPet = v and true or false
					if ZSBT.Core and ZSBT.Core.ApplyBlizzardFCTCVars then ZSBT.Core:ApplyBlizzardFCTCVars() end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			restoreBlizzardFCTNow = {
				type  = "execute",
				name  = L["Restore Blizzard Combat Text Now"],
				desc  = L["Restore Blizzard combat text now (panic button). Also turns off ZSBT's suppression so it is not re-applied."],
				order = 3.58,
				width = "full",
				disabled = function()
					return not (ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general)
				end,
				func = function()
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if g then g.hideBlizzardFCT = false end
					if ZSBT.Core and ZSBT.Core.RestoreBlizzardFCT then
						ZSBT.Core:RestoreBlizzardFCT(true)
						LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
					end
				end,
			},
			headerUI = {
				type  = "header",
				name  = L["UI"],
				order = 3.56,
			},
			quickControlBarEnabled = {
				type  = "toggle",
				name  = L["Enable Quick Control Bar"],
				desc  = L["Show a draggable on-screen bar for quickly toggling instance/open-world tuning settings and unlocking scroll areas."],
				order = 3.57,
				width = "full",
				get   = function() return ZSBT.db.profile.general.quickControlBarEnabled == true end,
				set   = function(_, val)
					ZSBT.db.profile.general.quickControlBarEnabled = val and true or false
					if ZSBT.UI and ZSBT.UI.QuickControlBar then
						if val and ZSBT.UI.QuickControlBar.Init then
							ZSBT.UI.QuickControlBar:Init()
						end
						if ZSBT.UI.QuickControlBar.RefreshVisibility then
							ZSBT.UI.QuickControlBar:RefreshVisibility()
						end
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			quickControlBarResetPos = {
				type  = "execute",
				name  = L["Reset Quick Control Bar Position"],
				desc  = L["Reset the Quick Control Bar position to the default."],
				order = 3.575,
				width = "full",
				disabled = function() return ZSBT.db.profile.general.quickControlBarEnabled ~= true end,
				func = function()
					if ZSBT.UI and ZSBT.UI.QuickControlBar and ZSBT.UI.QuickControlBar.ResetPosition then
						ZSBT.UI.QuickControlBar:ResetPosition()
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},

			minimapHide = {
				type  = "toggle",
				name  = L["Hide Minimap Button"],
				desc  = L["Hide the ZSBT minimap button. You can also toggle it with /zsbt minimap."],
				order = 3.58,
				width = "full",
				get   = function()
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g or not g.minimap then return false end
					return g.minimap.hide == true
				end,
				set   = function(_, val)
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					if not g then return end
					g.minimap = g.minimap or {}
					g.minimap.hide = val and true or false
					local mm = ZSBT.Core and ZSBT.Core.Minimap
					if mm and mm.Init then
						mm:Init()
					end
					if mm and mm.SetHidden then
						mm:SetHidden(g.minimap.hide)
					elseif mm and mm.UpdateVisibility then
						mm:UpdateVisibility()
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},

			headerFont = {
				type  = "header",
				name  = L["Master Font"],
                order = 10,
            },
            fontFace = {
                type   = "select",
                name   = L["Font Face"],
                desc   = L["Global font used for all ZSBT combat text."],
                order  = 11,
                values = function() return ZSBT.BuildFontDropdown() end,
                get    = function() return ZSBT.db.profile.general.font.face end,
                set    = function(_, val)
                    ZSBT.db.profile.general.font.face = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            fontSize = {
                type  = "range",
                name  = L["Font Size"],
                desc  = L["Base size for ZSBT combat text numbers."],
                order = 12,
                min   = ZSBT.FONT_SIZE_MIN,
                max   = ZSBT.FONT_SIZE_MAX,
                step  = 1,
                get   = function() return ZSBT.db.profile.general.font.size end,
                set   = function(_, val)
                    ZSBT.db.profile.general.font.size = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            fontOutline = {
                type   = "select",
                name   = L["Outline Style"],
                desc   = L["Font outline thickness."],
                order  = 13,
                values = ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES),
                get    = function() return ZSBT.db.profile.general.font.outline end,
                set    = function(_, val)
                    ZSBT.db.profile.general.font.outline = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            fontAlpha = {
                type      = "range",
                name      = L["Text Opacity"],
                desc      = L["Global transparency for ZSBT text."],
                order     = 14,
                min       = ZSBT.ALPHA_MIN,
                max       = ZSBT.ALPHA_MAX,
                step      = 0.05,
                isPercent = true,
                get       = function() return ZSBT.db.profile.general.font.alpha end,
                set       = function(_, val)
                    ZSBT.db.profile.general.font.alpha = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },

			headerNumbers = {
				type  = "header",
				name  = L["Numbers"],
				order = 15,
			},
			numbersHelp = {
				type  = "description",
				name  = L["When running older content, damage/heal values can become very large and hard to read at a glance.\n"] ..
						L["Number Format lets you abbreviate big amounts (K/M/B) while keeping smaller numbers unchanged.\n\n"] ..
						L["This setting only affects incoming/outgoing damage and healing amounts (and overheal text). It does not change Triggers text."],
				order = 15.05,
				width = "full",
			},
			numberFormat = {
				type   = "select",
				name   = L["Number Format"],
				desc   = L["Format large incoming/outgoing damage and healing numbers for readability."],
				order  = 16,
				values = function() return ZSBT.NUMBER_FORMATS end,
				get    = function() return ZSBT.db.profile.general.numberFormat or "none" end,
				set    = function(_, val)
					ZSBT.db.profile.general.numberFormat = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},

			headerQuickActions = {
                type  = "header",
                name  = L["Quick Actions"],
                order = 40,
            },
            resetDefaults = {
                type    = "execute",
                name    = L["Reset to Defaults"],
                desc    = L["Reset settings to defaults (tracked cooldown spells are preserved)."],
                order   = 41,
                confirm = true,
                confirmText = L["Reset all settings to defaults?\n\nTracked cooldown spells will be preserved."],
                func    = function()
                    -- Preserve tracked cooldown spells.
                    local preservedTracked = nil
                    if ZSBT.db
                        and ZSBT.db.char
                        and ZSBT.db.char.cooldowns
                        and ZSBT.db.char.cooldowns.tracked then

                        preservedTracked = {}
                        for k, v in pairs(ZSBT.db.char.cooldowns.tracked) do
                            preservedTracked[k] = v
                        end
                    end

                    ZSBT.db:ResetProfile()

                    if preservedTracked then
                        ZSBT.db.char = ZSBT.db.char or {}
                        ZSBT.db.char.cooldowns = ZSBT.db.char.cooldowns or {}
                        ZSBT.db.char.cooldowns.tracked = preservedTracked
                    end

                    Addon:Print(L["Settings reset to defaults."])
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            reloadUI = {
                type    = "execute",
                name    = L["Reload UI"],
                desc    = L["Reload the World of Warcraft user interface."],
                order   = 42,
                confirm = true,
                confirmText = L["Reload the UI now?"],
                func    = function() ReloadUI() end,
            },
critInlineHeader = {
				type  = "header",
				name  = L["Critical Hits"],
				order = 0.05,
			},
			forceCritsInlineHelp = {
				type  = "description",
				name  = L["Force Crits Inline keeps crits in the same scroll areas and timing lanes as normal hits/heals. This bypasses crit-specific routing and makes crits follow the scroll area's animation and font."],
				order = 0.051,
				width = "full",
			},
			forceCritsInline = {
				type  = "toggle",
				name  = L["Force Crits Inline"],
				desc  = L["Keep crits inline with normal incoming/outgoing damage/healing flow (no crit scroll-area routing)."],
				order = 0.052,
				width = "full",
				get   = function() return ZSBT.db.profile.general.forceCritsInline == true end,
				set   = function(_, v)
					ZSBT.db.profile.general.forceCritsInline = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critsRidePath = {
				type  = "toggle",
				name  = L["Crit Animations Ride Scroll Motion"],
				desc  = L["Crit animations (Stomp, Slam, Shockwave, etc.) play on top of the scroll area's motion — a crit in a Parabola area keeps traveling the curve while the crit effect plays, instead of jumping to the center. Pow stays a centered sticky crit either way. Disable for the classic centered crit behavior."],
				order = 0.0525,
				width = "full",
				get   = function() return ZSBT.db.profile.general.critsRidePath ~= false end,
				set   = function(_, v)
					ZSBT.db.profile.general.critsRidePath = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritHeader = {
				type  = "header",
				name  = L["Inline Crit Style"],
				order = 0.053,
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
			},
			inlineCritHelp = {
				type  = "description",
				name  = L["These options only apply when Force Crits Inline is enabled. They let you add impact (scale/duration + lightweight FX) while keeping crits in the normal scroll flow."],
				order = 0.054,
				width = "full",
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
			},
			inlineCritScale = {
				type  = "range",
				name  = L["Inline Crit Scale"],
				desc  = L["Additional scale multiplier applied to crits while inline."],
				order = 0.055,
				min   = 0.8,
				max   = 3.0,
				step  = 0.05,
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
				get   = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					return (type(ic) == "table" and type(ic.scale) == "number") and ic.scale or 1.12
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					ZSBT.db.profile.general.inlineCrit.scale = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritDurationMult = {
				type  = "range",
				name  = L["Inline Crit Duration"],
				desc  = L["Multiplier for how long inline crits stay on screen."],
				order = 0.056,
				min   = 0.5,
				max   = 3.0,
				step  = 0.05,
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
				get   = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					return (type(ic) == "table" and type(ic.durationMult) == "number") and ic.durationMult or 1.15
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					ZSBT.db.profile.general.inlineCrit.durationMult = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritFx = {
				type   = "select",
				name   = L["Inline Crit FX"],
				desc   = L["Optional lightweight effect applied to inline crits (does not change placement)."],
				order  = 0.057,
				values = { None = "None", Shake = "Shake", Pulse = "Pulse", Chromatic = "Chromatic", Spin = "Spin" },
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
				get    = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					return (type(ic) == "table" and type(ic.fx) == "string" and ic.fx ~= "") and ic.fx or "None"
				end,
				set    = function(_, val)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					ZSBT.db.profile.general.inlineCrit.fx = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritFxIntensity = {
				type  = "range",
				name  = L["Inline Crit FX Intensity"],
				order = 0.058,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					if not (ZSBT.db.profile.general.forceCritsInline == true) then return true end
					local ic = ZSBT.db.profile.general.inlineCrit
					local fx = (type(ic) == "table" and ic.fx) or "None"
					return fx == nil or fx == "" or fx == "None"
				end,
				get   = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					return (type(ic) == "table" and type(ic.fxIntensity) == "number") and ic.fxIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					ZSBT.db.profile.general.inlineCrit.fxIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritFontFace = {
				type   = "select",
				name   = L["Inline Crit Font Face"],
				desc   = L["Font used for inline crits. Leave blank to use the scroll area's normal font."],
				order  = 0.059,
				values = function()
					local fonts = ZSBT.BuildFontDropdown()
					fonts["__use_area__"] = L["(Use Area Font)"]
					return fonts
				end,
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
				get    = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					local f = (type(ic) == "table") and ic.face or nil
					return f or "__use_area__"
				end,
				set    = function(_, val)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					if val == "__use_area__" then
						ZSBT.db.profile.general.inlineCrit.face = nil
					else
						ZSBT.db.profile.general.inlineCrit.face = val
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritFontOutline = {
				type   = "select",
				name   = L["Inline Crit Outline"],
				desc   = L["Outline style for inline crits. Leave blank to use the scroll area's normal outline."],
				order  = 0.060,
				values = function()
					local o = ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES)
					o["__use_area__"] = L["(Use Area Outline)"]
					return o
				end,
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
				get    = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					local v = (type(ic) == "table") and ic.outline or nil
					return v or "__use_area__"
				end,
				set    = function(_, val)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					if val == "__use_area__" then
						ZSBT.db.profile.general.inlineCrit.outline = nil
					else
						ZSBT.db.profile.general.inlineCrit.outline = val
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritUseScale = {
				type  = "toggle",
				name  = L["Inline Crit Uses Scale"],
				desc  = L["When enabled, inline crit size is derived from the area's normal font size using Inline Crit Scale. When disabled, Inline Crit Font Size is used."],
				order = 0.061,
				width = "full",
				hidden = function() return not (ZSBT.db.profile.general.forceCritsInline == true) end,
				get   = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					return not (type(ic) == "table") or ic.useScale ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					ZSBT.db.profile.general.inlineCrit.useScale = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			inlineCritFontSize = {
				type  = "range",
				name  = L["Inline Crit Font Size"],
				desc  = L["Fixed font size for inline crits (only used if Inline Crit Uses Scale is disabled)."],
				order = 0.062,
				min   = ZSBT.FONT_SIZE_MIN,
				max   = 48,
				step  = 1,
				hidden = function()
					if not (ZSBT.db.profile.general.forceCritsInline == true) then return true end
					local ic = ZSBT.db.profile.general.inlineCrit
					return not (type(ic) == "table") or ic.useScale ~= false
				end,
				get   = function()
					local ic = ZSBT.db.profile.general.inlineCrit
					return (type(ic) == "table" and type(ic.size) == "number") and ic.size or 28
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.inlineCrit = ZSBT.db.profile.general.inlineCrit or {}
					ZSBT.db.profile.general.inlineCrit.size = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critShockwaveIntensity = {
				type  = "range",
				name  = L["Shockwave Intensity"],
				order = 33.57,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "Shockwave")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.shockwaveIntensity) == "number") and cf.shockwaveIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.shockwaveIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critIgniteIntensity = {
				type  = "range",
				name  = L["Ignite Intensity"],
				order = 33.58,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "Ignite")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.igniteIntensity) == "number") and cf.igniteIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.igniteIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critChromaticIntensity = {
				type  = "range",
				name  = L["Chromatic Intensity"],
				order = 33.59,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "Chromatic")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.chromaticIntensity) == "number") and cf.chromaticIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.chromaticIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critStompIntensity = {
				type  = "range",
				name  = L["Stomp Intensity"],
				order = 33.60,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "Stomp")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.stompIntensity) == "number") and cf.stompIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.stompIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critScreenPunchIntensity = {
				type  = "range",
				name  = L["ScreenPunch Intensity"],
				order = 33.61,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "ScreenPunch")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.screenPunchIntensity) == "number") and cf.screenPunchIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.screenPunchIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},

			headerOutgoingOwnership = {
				type  = "header",
				name  = L["Outgoing Accuracy"],
				order = 3.61,
			},
			outgoingOwnershipHelp = {
				type  = "description",
				name  = L["Normal mode is always on — every outgoing hit is proven against your combat-log lines automatically. The fallback below stays dormant unless that proof feed dies mid-fight, and normal mode resumes on its own the moment the feed returns. Most players never need to change it."],
				order = 3.62,
				width = "full",
			},
			deadFeedMode = {
				type   = "select",
				style  = "dropdown",
				name   = L["If the Proof Feed Stops"],
				desc   = L["Only ever matters during a feed outage (rare, mostly in heavy raid moments) — it does nothing while the feed is alive. Strict shows only hits that can still be proven yours. Relaxed lets unproven hits through — a group member's damage on your target may rarely appear as yours. Damage Meter substitutes Blizzard's running damage totals: fewer per-hit details, no crit flags, but your numbers never go silent."],
				order  = 3.63,
				width  = "double",
				values = {
					strict  = L["Strict — show only proven hits"],
					relaxed = L["Relaxed — show unproven hits too"],
					meter   = L["Damage Meter — aggregate totals (default)"],
				},
				get    = function() return ZSBT.db.profile.general.deadFeedMode or "strict" end,
				set    = function(_, val)
					ZSBT.db.profile.general.deadFeedMode = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			deadFeedModeReset = {
				type   = "execute",
				name   = L["Reset to Default"],
				desc   = L["Restore the default fallback."],
				order  = 3.631,
				width  = "half",
				hidden = function()
					local g = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.general
					return (g and g.deadFeedMode or "meter")
						== ZSBT._defaultDeadFeedMode()
				end,
				func   = function()
					ZSBT.db.profile.general.deadFeedMode = ZSBT._defaultDeadFeedMode()
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			provenNoLine = {
				type  = "toggle",
				name  = L["Show Proven Hits Without Lines (Experimental)"],
				desc  = L["When the feed delivers fewer proof lines than you land hits (dense raids), a hit proven by your own cast or swing normally waits for its line and may die unproven. Enable this to display proven hits even when their line never arrives. Risk: a co-attacker's hit that steals a cast record can also display, wearing your spell's name."],
				order = 3.64,
				width = "full",
				get   = function() return ZSBT.db.profile.outgoing.damage.provenNoLine == true end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.damage.provenNoLine = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			namePetMelee = {
				type   = "toggle",
				name   = L["Show Pet Melee Hits as \"Auto Attack\""],
				desc   = L["Only relevant for pet classes. A pet's physical hits display as \"Auto Attack\" instead of a generic number. The name can only appear when the combat log already proved the hit came from your pet — never applied to unproven hits."],
				order  = 3.65,
				width  = "full",
				hidden = function()
					return not (ZSBT.ClassDB and ZSBT.ClassDB.SupportsToggle
						and ZSBT.ClassDB.SupportsToggle("namePetMelee"))
				end,
				get    = function()
					return ZSBT.ClassDB and ZSBT.ClassDB.ToggleEffective
						and ZSBT.ClassDB.ToggleEffective("namePetMelee") == true
				end,
				set    = function(_, val)
					ZSBT.db.profile.classModule = ZSBT.db.profile.classModule or {}
					ZSBT.db.profile.classModule.namePetMelee = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			showDotsOnOtherEnemies = {
				type  = "toggle",
				name  = L["Show DoT Ticks on Other Enemies"],
				desc  = L["Shows your DoT ticks on enemies you are not currently targeting. A tick on another nameplated enemy is only shown when your application record for that mob and the tick's cadence both check out — it displays with the DoT's name and icon like a normal tick. Requires enemy nameplates enabled; untracked off-target hits stay hidden as before."],
				order = 3.67,
				width = "full",
				get   = function() return ZSBT.db.profile.general.showDotsOnOtherEnemies ~= false end,
				set   = function(_, val)
					ZSBT.db.profile.general.showDotsOnOtherEnemies = val and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			alwaysReselectFilter = {
				type  = "toggle",
				name  = L["Always Restore the ZBattleText Filter"],
				desc  = L["Outgoing text needs the 'ZBattleText' combat log filter to be the selected one. Normally, clicking a different combat log quick button is treated as deliberate — outgoing text turns off until you switch back. Enable this to treat every quick-button click as an accident and silently re-select the filter, so outgoing text never goes quiet. Useful when another addon puts the buttons where misclicks land."],
				order = 3.68,
				width = "full",
				get   = function() return ZSBT.db.profile.general.alwaysReselectFilter == true end,
				set   = function(_, val)
					ZSBT.db.profile.general.alwaysReselectFilter = val and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},

			headerFont = {
				type  = "header",
				name  = L["Master Font"],
                order = 10,
            },
            fontFace = {
                type   = "select",
                name   = L["Font Face"],
                desc   = L["Global font used for all ZSBT combat text."],
                order  = 11,
                values = function() return ZSBT.BuildFontDropdown() end,
                get    = function() return ZSBT.db.profile.general.font.face end,
                set    = function(_, val)
                    ZSBT.db.profile.general.font.face = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            fontSize = {
                type  = "range",
                name  = L["Font Size"],
                desc  = L["Base size for ZSBT combat text numbers."],
                order = 12,
                min   = ZSBT.FONT_SIZE_MIN,
                max   = ZSBT.FONT_SIZE_MAX,
                step  = 1,
                get   = function() return ZSBT.db.profile.general.font.size end,
                set   = function(_, val)
                    ZSBT.db.profile.general.font.size = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            fontOutline = {
                type   = "select",
                name   = L["Outline Style"],
                desc   = L["Font outline thickness."],
                order  = 13,
                values = ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES),
                get    = function() return ZSBT.db.profile.general.font.outline end,
                set    = function(_, val)
                    ZSBT.db.profile.general.font.outline = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            fontAlpha = {
                type      = "range",
                name      = L["Text Opacity"],
                desc      = L["Global transparency for ZSBT text."],
                order     = 14,
                min       = ZSBT.ALPHA_MIN,
                max       = ZSBT.ALPHA_MAX,
                step      = 0.05,
                isPercent = true,
                get       = function() return ZSBT.db.profile.general.font.alpha end,
                set       = function(_, val)
                    ZSBT.db.profile.general.font.alpha = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },

			headerNumbers = {
				type  = "header",
				name  = L["Numbers"],
				order = 15,
			},
			critShatterIntensity = {
				type  = "range",
				name  = L["Shatter Intensity"],
				order = 33.62,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "Shatter")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.shatterIntensity) == "number") and cf.shatterIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.shatterIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critAfterimageIntensity = {
				type  = "range",
				name  = L["Afterimage Intensity"],
				order = 33.63,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "Afterimage")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.afterimageIntensity) == "number") and cf.afterimageIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.afterimageIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critRumbleIntensity = {
				type  = "range",
				name  = L["Rumble Intensity"],
				order = 33.64,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function()
					local cf = ZSBT.db.profile.general.critFont
					return not (type(cf) == "table" and cf.anim == "Rumble")
				end,
				get   = function()
					local cf = ZSBT.db.profile.general.critFont
					return (type(cf) == "table" and type(cf.rumbleIntensity) == "number") and cf.rumbleIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.general.critFont = ZSBT.db.profile.general.critFont or {}
					ZSBT.db.profile.general.critFont.rumbleIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			-- Crit Font Settings
			headerCritFont = {
				type  = "header",
                name  = L["Critical Hit Font"],
                order = 20,
            },
            critFontFace = {
                type   = "select",
                name   = L["Crit Font Face"],
                desc   = L["Font used for critical hits. Leave blank to use master font."],
                order  = 21,
                values = function()
                    local fonts = ZSBT.BuildFontDropdown()
                    fonts["__use_master__"] = L["(Use Master Font)"]
                    return fonts
                end,
                get    = function()
                    local f = ZSBT.db.profile.general.critFont and ZSBT.db.profile.general.critFont.face
                    return f or "__use_master__"
                end,
                set    = function(_, val)
                    if not ZSBT.db.profile.general.critFont then
                        ZSBT.db.profile.general.critFont = {}
                    end
                    if val == "__use_master__" then
                        ZSBT.db.profile.general.critFont.face = nil
                    else
                        ZSBT.db.profile.general.critFont.face = val
                    end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            critFontSize = {
                type  = "range",
                name  = L["Crit Font Size"],
                desc  = L["Font size for critical hit text."],
                order = 22,
                min   = ZSBT.FONT_SIZE_MIN,
                max   = 48,
                step  = 1,
                hidden = function()
                    local cf = ZSBT.db.profile.general.critFont
                    return cf and cf.useScale == true
                end,
                get   = function()
                    return (ZSBT.db.profile.general.critFont and ZSBT.db.profile.general.critFont.size) or 28
                end,
                set   = function(_, val)
                    if not ZSBT.db.profile.general.critFont then
                        ZSBT.db.profile.general.critFont = {}
                    end
                    ZSBT.db.profile.general.critFont.size = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            critUseScale = {
                type  = "toggle",
                name  = L["Use Crit Scale (instead of fixed size)"],
                desc  = L["When enabled, crit size is derived from your normal font size using Crit Scale. When disabled, Crit Font Size is used."],
                order = 23,
                width = "full",
                get   = function()
                    local cf = ZSBT.db.profile.general.critFont
                    return cf and cf.useScale == true
                end,
                set   = function(_, v)
                    if not ZSBT.db.profile.general.critFont then
                        ZSBT.db.profile.general.critFont = {}
                    end
                    ZSBT.db.profile.general.critFont.useScale = v and true or false
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
			critAnim = {
				type   = "select",
				name   = L["Crit Animation"],
				desc   = L["Choose how crits animate. Pow/Slam/Shockwave/Ignite/Chromatic/Stomp/ScreenPunch/Shatter/Afterimage/Rumble are centered (sticky-style). Use Scroll Area Animation makes crits follow the scroll area's normal flow."],
				order  = 23.5,
				values = { Pow = L["Pow (Sticky)"], Slam = L["Slam (Impact)"], Shockwave = "Shockwave", Ignite = "Ignite", Chromatic = "Chromatic", Stomp = "Stomp", ScreenPunch = "ScreenPunch", Shatter = "Shatter", Afterimage = "Afterimage", Rumble = "Rumble", Area = L["Use Scroll Area Animation"] },
				get    = function()
					local cf = ZSBT.db.profile.general.critFont
					return (cf and (cf.anim == "Area" or cf.anim == "Pow" or cf.anim == "Slam" or cf.anim == "Shockwave" or cf.anim == "Ignite" or cf.anim == "Chromatic" or cf.anim == "Stomp" or cf.anim == "ScreenPunch" or cf.anim == "Shatter" or cf.anim == "Afterimage" or cf.anim == "Rumble")) and cf.anim or "Pow"
				end,
				set    = function(_, val)
					if not ZSBT.db.profile.general.critFont then
						ZSBT.db.profile.general.critFont = {}
					end
					ZSBT.db.profile.general.critFont.anim = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
            critFontOutline = {
                type   = "select",
                name   = L["Crit Outline"],
                desc   = L["Outline style for critical hit text."],
                order  = 24,
                values = { None = "None", Thin = "Thin", Thick = "Thick", Monochrome = "Monochrome" },
                get    = function()
                    return (ZSBT.db.profile.general.critFont and ZSBT.db.profile.general.critFont.outline) or "Thick"
                end,
                set    = function(_, val)
                    if not ZSBT.db.profile.general.critFont then
                        ZSBT.db.profile.general.critFont = {}
                    end
                    ZSBT.db.profile.general.critFont.outline = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            critFontScale = {
                type  = "range",
                name  = L["Crit Scale"],
                desc  = L["Scale multiplier vs normal font size."],
                order = 24.5,
                min   = 1.0,
                max   = 3.0,
                step  = 0.1,
                hidden = function()
                    local cf = ZSBT.db.profile.general.critFont
                    return not (cf and cf.useScale == true)
                end,
                get   = function()
                    return (ZSBT.db.profile.general.critFont and ZSBT.db.profile.general.critFont.scale) or 1.5
                end,
                set   = function(_, val)
                    if not ZSBT.db.profile.general.critFont then
                        ZSBT.db.profile.general.critFont = {}
                    end
                    ZSBT.db.profile.general.critFont.scale = val
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            media = ZSBT.BuildTab_Media(),
        }),
    }
end

------------------------------------------------------------------------
-- TAB 3: NOTIFICATIONS
-- Manage what categories can emit to the Notifications scroll area.
------------------------------------------------------------------------
function ZSBT.BuildTab_Notifications()
	local STYLE_CATEGORIES = {
		enterCombat = true,
		leaveCombat = true,
		playerXP = true,
		levelUp = true,
		honor = true,
		reputation = true,
		companionXP = true,
		lootItems = true,
		lootMoney = true,
		lootCurrency = true,
		tradeskillUps = true,
		tradeskillLearned = true,
		power = true,
		externalAddons = true,
		buffs = true,
		debuffs = true,
	}
	local CATEGORY_LABELS = {
		enterCombat = L["Enter Combat"],
		leaveCombat = L["Leave Combat"],
		playerXP = L["Player XP (Leveling)"],
		levelUp = L["Level Up"],
		honor = L["Honor (PvP)"],
		reputation = "Reputation (Faction)",
		companionXP = L["Companion XP"],
		lootItems = "Loot Items",
		lootMoney = "Loot Money",
		lootCurrency = "Loot Currency",
		tradeskillUps = L["Trade Skills: Skill Ups"],
		tradeskillLearned = L["Trade Skills: Learned Recipes/Spells"],
		interrupts = L["Interrupts (Successful)"],
		caststops = L["Cast Stops (Stuns/CC)"],
		power = "Power",
		externalAddons = L["External Addons (LibSink)"],
	}
	local TEMPLATE_DESCS = {
		enterCombat = L["Template codes: %e=event text."],
		leaveCombat = L["Template codes: %e=event text."],
		playerXP = L["Template codes: %e=event text."],
		levelUp = "Template codes: %e=new level, %a=stat gains, %t=talent points, %p=your name.",
		honor = L["Template codes: %e=event text."],
		reputation = "Template codes: %e=event text.",
		companionXP = L["Template codes: %e=event text."],
		lootItems = "Template codes: %e=item, %a=amount looted, %t=total owned.",
		lootMoney = "Template codes: %e=money string.",
		lootCurrency = "Template codes: %e=currency link/name, %a=amount gained, %t=total quantity.",
		tradeskillUps = L["Template codes: %e=skill, %a=amount, %t=new level."],
		tradeskillLearned = L["Template codes: %e=learned recipe/spell."],
		interrupts = L["Message template codes: %t=target, %s=your ability."],
		caststops = L["Message template codes: %t=target, %s=your ability."],
		power = L["Template codes: %e=event text."],
		externalAddons = L["Template codes: %e=event text."],
	}
	local DEFAULT_TEMPLATES = {
		enterCombat = "%e",
		leaveCombat = "%e",
		playerXP = "%e",
		levelUp = "Level %e!",
		honor = "%e",
		reputation = "%e",
		companionXP = "%e",
		lootItems = "+%a %e (%t)",
		lootMoney = "+%e",
		lootCurrency = "+%a %e (%t)",
		tradeskillUps = "%e +%a (%t)",
		tradeskillLearned = L["Learned: %e"],
		interrupts = L["%t Interrupted!"],
		caststops = L["%t Interrupted!"],
		power = "%e",
		externalAddons = "%e",
	}

	local function getCat(key)
		local p = ZSBT.db and ZSBT.db.profile
		local n = p and p.notifications
		local v = n and n[key]
		return v ~= false
	end

	local function setCat(key, val)
		ZSBT.db.profile.notifications = ZSBT.db.profile.notifications or {}
		ZSBT.db.profile.notifications[key] = val and true or false
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
	end
	local function getTpl(key, fallback)
		local p = ZSBT.db and ZSBT.db.profile
		local t = p and p.notificationsTemplates
		local v = t and t[key]
		if type(v) ~= "string" or v == "" then
			return fallback
		end
		return v
	end
	local function setTpl(key, val)
		ZSBT.db.profile.notificationsTemplates = ZSBT.db.profile.notificationsTemplates or {}
		if type(val) ~= "string" then val = "" end
		ZSBT.db.profile.notificationsTemplates[key] = val
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
	end
	local function splitLinesToSet(s)
		local out = {}
		if type(s) ~= "string" then return out end
		for part in s:gmatch("[^,\n\r]+") do
			local name = part:gsub("^%s+", ""):gsub("%s+$", "")
			if name ~= "" then
				out[name] = true
			end
		end
		return out
	end
	local function setToLines(set)
		if type(set) ~= "table" then return "" end
		local keys = {}
		for k, v in pairs(set) do
			if v == true and type(k) == "string" and k ~= "" then
				table.insert(keys, k)
			end
		end
		table.sort(keys)
		return table.concat(keys, "\n")
	end
	local function getRoute(key)
		local p = ZSBT.db and ZSBT.db.profile
		local r = p and p.notificationsRouting
		local v = r and r[key]
		if type(v) ~= "string" or v == "" then
			return "Notifications"
		end
		return v
	end
	local function setRoute(key, val)
		ZSBT.db.profile.notificationsRouting = ZSBT.db.profile.notificationsRouting or {}
		if type(val) ~= "string" or val == "" then
			ZSBT.db.profile.notificationsRouting[key] = "Notifications"
		else
			ZSBT.db.profile.notificationsRouting[key] = val
		end
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
	end
	local function routeSelect(key, order)
		return {
			type = "select",
			name = L["Route To"],
			desc = L["Choose which scroll area this notification category should emit into."],
			order = order,
			width = "normal",
			values = function() return ZSBT.GetScrollAreaNames() end,
			get = function() return getRoute(key) end,
			set = function(_, v) setRoute(key, v) end,
		}
	end

	local function getPerType(key)
		local p = ZSBT.db and ZSBT.db.profile
		local nt = p and p.notificationsPerType
		local v = nt and nt[key]
		return type(v) == "table" and v or nil
	end
	local function ensurePerType(key)
		ZSBT.db.profile.notificationsPerType = ZSBT.db.profile.notificationsPerType or {}
		ZSBT.db.profile.notificationsPerType[key] = ZSBT.db.profile.notificationsPerType[key] or {}
		local v = ZSBT.db.profile.notificationsPerType[key]
		v.style = type(v.style) == "table" and v.style or {}
		v.sound = type(v.sound) == "table" and v.sound or {}
		if v.sound.enabled == nil then v.sound.enabled = false end
		if key == "enterCombat" and v.sound.stopOnLeaveCombat == nil then v.sound.stopOnLeaveCombat = false end
		if type(v.sound.soundKey) ~= "string" or v.sound.soundKey == "" then v.sound.soundKey = "None" end
		return v
	end

	local function buildStyleSoundArgs(key, baseOrder)
		if not STYLE_CATEGORIES[key] then
			return {}
		end
		return {
			styleHeader = { type = "header", name = L["Style"], order = baseOrder },
			color = {
				type = "color",
				name = L["Color"],
				order = baseOrder + 0.1,
				get = function()
					local c = getPerType(key)
					local style = c and c.style
					local col = style and style.color
					col = col or { r = 1, g = 1, b = 1 }
					return col.r, col.g, col.b
				end,
				set = function(_, r, g, b)
					local c = ensurePerType(key)
					c.style.color = { r = r, g = g, b = b }
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			fontOverride = {
				type = "toggle",
				name = L["Font Override"],
				desc = L["Override the font settings for this notification type."],
				order = baseOrder + 0.2,
				width = "full",
				get = function()
					local c = getPerType(key)
					return c and c.style and c.style.fontOverride == true
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.style.fontOverride = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			fontFace = {
				type = "select",
				name = L["Font Face"],
				order = baseOrder + 0.3,
				values = function() return ZSBT.BuildFontDropdown() end,
				disabled = function()
					local c = getPerType(key)
					return not (c and c.style and c.style.fontOverride == true)
				end,
				get = function()
					local c = getPerType(key)
					return (c and c.style and c.style.fontFace) or ZSBT.db.profile.general.font.face
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.style.fontFace = v
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			fontOutline = {
				type = "select",
				name = L["Outline Style"],
				order = baseOrder + 0.4,
				values = ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES),
				disabled = function()
					local c = getPerType(key)
					return not (c and c.style and c.style.fontOverride == true)
				end,
				get = function()
					local c = getPerType(key)
					return (c and c.style and c.style.fontOutline) or ZSBT.db.profile.general.font.outline
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.style.fontOutline = v
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			fontSize = {
				type = "range",
				name = L["Font Size"],
				order = baseOrder + 0.5,
				min = 8,
				max = 72,
				step = 1,
				disabled = function()
					local c = getPerType(key)
					return not (c and c.style and c.style.fontOverride == true)
				end,
				get = function()
					local c = getPerType(key)
					return tonumber((c and c.style and c.style.fontSize) or 18) or 18
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.style.fontSize = v
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			soundHeader = { type = "header", name = L["Sound"], order = baseOrder + 1 },
			soundEnabled = {
				type = "toggle",
				name = L["Play a Sound"],
				order = baseOrder + 1.1,
				width = "full",
				get = function()
					local c = getPerType(key)
					return c and c.sound and c.sound.enabled == true
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.sound.enabled = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			soundKey = {
				type = "select",
				name = L["Sound"],
				order = baseOrder + 1.2,
				values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
				disabled = function()
					local c = getPerType(key)
					return not (c and c.sound and c.sound.enabled == true)
				end,
				get = function()
					local c = getPerType(key)
					local sk = c and c.sound and c.sound.soundKey
					return (type(sk) == "string" and sk ~= "") and sk or "None"
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.sound.soundKey = v
				end,
			},
			soundTest = {
				type = "execute",
				name = L["Play Sound"],
				order = baseOrder + 1.3,
				width = "half",
				disabled = function()
					local c = getPerType(key)
					return not (c and c.sound and c.sound.enabled == true)
				end,
				func = function()
					local c = getPerType(key)
					local sk = c and c.sound and c.sound.soundKey
					if type(sk) ~= "string" then sk = "None" end
					if ZSBT.PlayLSMSound then
						ZSBT.PlayLSMSound(sk)
					end
				end,
			},
			stopOnLeaveCombat = {
				type = "toggle",
				name = L["Stop sound when leaving combat"],
				desc = L["If enabled, the Enter Combat sound will be stopped when you leave combat so the Leave Combat sound can play cleanly."],
				order = baseOrder + 1.4,
				width = "full",
				hidden = function() return key ~= "enterCombat" end,
				disabled = function()
					local c = getPerType(key)
					return not (c and c.sound and c.sound.enabled == true)
				end,
				get = function()
					local c = getPerType(key)
					return c and c.sound and c.sound.stopOnLeaveCombat == true
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.sound.stopOnLeaveCombat = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			stopCombatSounds = {
				type = "toggle",
				name = L["Stop combat sounds"],
				desc = L["If enabled, Enter Combat and Leave Combat sounds are stopped when you level up so the level-up sound can play cleanly."],
				order = baseOrder + 1.5,
				width = "full",
				hidden = function() return key ~= "levelUp" end,
				disabled = function()
					local c = getPerType(key)
					return not (c and c.sound and c.sound.enabled == true)
				end,
				get = function()
					local c = getPerType(key)
					return c and c.sound and c.sound.stopCombatSounds == true
				end,
				set = function(_, v)
					local c = ensurePerType(key)
					c.sound.stopCombatSounds = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
		}
	end

	local function buildLeafGroup(key, order)
		return {
			type = "group",
			name = CATEGORY_LABELS[key] or key,
			order = order,
			args = (function()
				local args = {}
				args.enabled = {
					type = "toggle",
					name = L["Enabled"],
					order = 1,
					width = "full",
					get = function() return getCat(key) end,
					set = function(_, v) setCat(key, v) end,
				}
				args.route = routeSelect(key, 1.1)
				if key == "playerXP" then
					local function xpSparkleConf()
						local p = ZSBT.db and ZSBT.db.profile
						local t = p and p.notificationsPerType
						return (type(t) == "table" and type(t.playerXP) == "table") and t.playerXP or {}
					end
					local function xpSparkleSet(k, v)
						ZSBT.db.profile.notificationsPerType = ZSBT.db.profile.notificationsPerType or {}
						local t = ZSBT.db.profile.notificationsPerType
						t.playerXP = t.playerXP or {}
						t.playerXP[k] = v
						LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
					end
					local function xpSparkleOff()
						return not (xpSparkleConf().sparkle ~= false)
					end
					args.xpSparkle = {
						type = "toggle",
						name = L["Sparkle Effect"],
						desc = L["Show a continuous sparkle effect around the XP gain notification while it is visible."],
						order = 1.12,
						width = "normal",
						get = function() return xpSparkleConf().sparkle ~= false end,
						set = function(_, v) xpSparkleSet("sparkle", v and true or false) end,
					}
					args.xpSparkleStyle = {
						type = "select",
						name = L["Sparkle Style"],
						desc = L["Shimmer: orbiting star motes that twinkle. Fireworks: a launch burst every pulse. Halo Only: just the soft glow, no motes."],
						order = 1.125,
						width = "normal",
						disabled = xpSparkleOff,
						values = {
							shimmer = L["Shimmer"],
							fireworks = L["Fireworks"],
							halo = L["Halo Only"],
						},
						get = function()
							local v = xpSparkleConf().sparkleStyle
							return (type(v) == "string" and v ~= "") and v or "shimmer"
						end,
						set = function(_, v) xpSparkleSet("sparkleStyle", v) end,
					}
					args.xpSparkleUseEventColor = {
						type = "toggle",
						name = L["Match Notification Color"],
						desc = L["Tint the sparkle with the notification's own color instead of a custom color."],
						order = 1.13,
						width = "normal",
						disabled = xpSparkleOff,
						get = function() return xpSparkleConf().sparkleUseEventColor ~= false end,
						set = function(_, v) xpSparkleSet("sparkleUseEventColor", v and true or false) end,
					}
					args.xpSparkleColor = {
						type = "color",
						name = L["Sparkle Color"],
						order = 1.14,
						width = "normal",
						disabled = function()
							return xpSparkleOff() or xpSparkleConf().sparkleUseEventColor ~= false
						end,
						get = function()
							local c = xpSparkleConf().sparkleColor
							if type(c) == "table" then return c.r or 0.6, c.g or 0.4, c.b or 1.0 end
							return 0.6, 0.4, 1.0
						end,
						set = function(_, r, g, b)
							xpSparkleSet("sparkleColor", { r = r, g = g, b = b })
						end,
					}
					args.xpSparkleScale = {
						type = "range",
						name = L["Sparkle Scale"],
						order = 1.15,
						width = "normal",
						min = 0.5, max = 2.5, step = 0.05,
						disabled = xpSparkleOff,
						get = function() return tonumber(xpSparkleConf().sparkleScale) or 1 end,
						set = function(_, v) xpSparkleSet("sparkleScale", v) end,
					}
					args.xpSparkleDuration = {
						type = "range",
						name = L["Sparkle Pulse"],
						desc = L["Seconds per sparkle pulse — the ring expand+fade cycle and the mote twinkle speed."],
						order = 1.16,
						width = "normal",
						min = 0.3, max = 3.0, step = 0.05,
						disabled = xpSparkleOff,
						get = function() return tonumber(xpSparkleConf().sparkleDuration) or 1.0 end,
						set = function(_, v) xpSparkleSet("sparkleDuration", v) end,
					}
				end
				if key == "lootMoney" then
					args.moneyFormat = {
						type = "select",
						name = L["Money Format"],
						desc = L["Choose how looted money is displayed."],
						order = 1.15,
						width = "normal",
						values = {
							text = L["Text"],
							icons = L["Coin Icons"],
						},
						get = function()
							local p = ZSBT.db and ZSBT.db.profile
							local t = p and p.notificationsMoneyFormat
							local v = t and t.lootMoney
							if type(v) ~= "string" or v == "" then return "text" end
							return v
						end,
						set = function(_, v)
							ZSBT.db.profile.notificationsMoneyFormat = ZSBT.db.profile.notificationsMoneyFormat or {}
							if v ~= "icons" then v = "text" end
							ZSBT.db.profile.notificationsMoneyFormat.lootMoney = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					}
				end
				args.template = {
					type = "input",
					name = L["Template"],
					desc = TEMPLATE_DESCS[key] or L["Template codes: %e=event text."],
					order = 1.2,
					width = "full",
					get = function() return getTpl(key, DEFAULT_TEMPLATES[key] or "%e") end,
					set = function(_, v) setTpl(key, v) end,
				}
				local extra = buildStyleSoundArgs(key, 2)
				for k, v in pairs(extra) do
					args[k] = v
				end
				return args
			end)(),
		}
	end

	-- Buff/Debuff Tracking leaves: the "buffs"/"debuffs" notification
	-- categories, the unconfigured-aura toggles, and the Buff Rules Manager.
	local function auraGlobalGet(gainKey, fadeKey)
		-- returns getters/setters bound to spamControl.auraGlobal keys
		local function getWhich(which)
			local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
			local g = sc and sc.auraGlobal
			if type(g) ~= "table" then return true end
			local k = (which == "gain") and gainKey or fadeKey
			if g[k] == nil then
				-- debuff keys fall back to the shared buff flags when unset
				local fb = (which == "gain") and "showUnconfiguredGains" or "showUnconfiguredFades"
				return g[fb] ~= false
			end
			return g[k] ~= false
		end
		local function setWhich(which, v)
			local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
			if not sc then return end
			sc.auraGlobal = sc.auraGlobal or {}
			local k = (which == "gain") and gainKey or fadeKey
			sc.auraGlobal[k] = v and true or false
		end
		return getWhich, setWhich
	end

	local function buildAuraTrackingLeaf(key, label, order, gainKey, fadeKey, gainLabel, fadeLabel, gainDesc, fadeDesc, mgrLabel, mgrDesc, mgrFunc)
		local getA, setA = auraGlobalGet(gainKey, fadeKey)
		local leaf = {
			type = "group",
			name = label,
			order = order,
			args = {
				enabled = {
					type = "toggle",
					name = L["Enabled"],
					order = 1,
					width = "full",
					get = function() return getCat(key) end,
					set = function(_, v) setCat(key, v) end,
				},
				route = routeSelect(key, 1.1),
				showGains = {
					type = "toggle",
					name = gainLabel,
					desc = gainDesc,
					order = 2,
					width = "full",
					get = function() return getA("gain") end,
					set = function(_, v) setA("gain", v) end,
				},
				showFades = {
					type = "toggle",
					name = fadeLabel,
					desc = fadeDesc,
					order = 3,
					width = "full",
					get = function() return getA("fade") end,
					set = function(_, v) setA("fade", v) end,
				},
				rulesHeader = { type = "header", name = L["Aura Rules"], order = 4 },
				rulesDesc = {
					type = "description",
					name = L["Rules hide gains and/or fades per aura — by spell ID or exact aura name (name rules also match hidden combat auras)."],
					order = 4.1,
					fontSize = "medium",
				},
				openBuffRulesManager = {
					type = "execute",
					name = mgrLabel,
					desc = mgrDesc,
					order = 4.2,
					width = "full",
					func = mgrFunc,
				},
			},
		}
		-- Style args only: per-category sound can't fire reliably on the
		-- secret-name path (gated emits must silence it), and per-rule sound
		-- is impossible — Blizzard blocks every secret->Lua channel.
		local DROP_SOUND_ARGS = { soundHeader = true, soundEnabled = true, soundKey = true, soundTest = true, stopOnLeaveCombat = true, stopCombatSounds = true }
		local extra = buildStyleSoundArgs(key, 5)
		for k, v in pairs(extra) do
			if not DROP_SOUND_ARGS[k] then leaf.args[k] = v end
		end
		return leaf
	end

	return {
		type  = "group",
		name  = L["|cFFFFD100Notifications|r"],
		order = 3,
		childGroups = "tree",
		args  = {
			header = {
				type  = "header",
				name  = L["Notifications Scroll Area"],
				order = 1,
			},
			desc = {
				type     = "description",
				name     = L["Choose which notification categories can emit into the Notifications scroll area."],
				order    = 2,
				fontSize = "medium",
			},
			spacer = { type = "description", name = " ", order = 2.5, width = "full" },
			enabled = {
				type  = "toggle",
				name  = L["Enable Notifications Area"],
				desc  = L["If disabled, nothing will be shown in the Notifications scroll area (combat enter/leave, XP/honor/reputation, loot, etc.)."],
				order = 2.6,
				width = "full",
				get   = function() return ZSBT.db.profile.general.notificationsEnabled ~= false end,
				set   = function(_, val)
					ZSBT.db.profile.general.notificationsEnabled = val and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},

			enterCombat = buildLeafGroup("enterCombat", 3),
			leaveCombat = buildLeafGroup("leaveCombat", 3.1),
			playerXP = buildLeafGroup("playerXP", 4),
			levelUp = (function()
				local g = buildLeafGroup("levelUp", 4.05)
				local A = g.args
				local function critOff()
					local c = getPerType("levelUp")
					return c ~= nil and c.crit == false
				end
				-- Pull a flat arg out of the buildLeafGroup merge for
				-- reparenting into an inline section.
				local function take(k)
					local a = A[k]
					A[k] = nil
					return a
				end
				-- Section order: General (what it is) -> Animation (how it
				-- moves) -> Style (how it looks) -> Sound -> Preview last.
				local notifyArgs = {
					enabled = take("enabled"),
					template = take("template"),
					statsLine = {
						type = "toggle",
						name = L["Stat Gains Line"],
						desc = L["Show stat and talent gains on a second line beneath the level-up text."],
						order = 3,
						width = "full",
						get = function()
							local c = getPerType("levelUp")
							return c == nil or c.statsLine ~= false
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.statsLine = v and true or false
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					hideToast = {
						type = "toggle",
						name = L["Hide Blizzard Level-Up Toast"],
						desc = L["Dims the stock level-up toast while the level-up notification handles it."],
						order = 4,
						width = "full",
						get = function()
							local c = getPerType("levelUp")
							return c == nil or c.hideToast ~= false
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.hideToast = v and true or false
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					displayDuration = {
						type = "range",
						name = L["Display Duration"],
						desc = L["How long the level-up display stays on screen."],
						order = 5,
						min = 1,
						max = 10,
						step = 0.25,
						get = function()
							local c = getPerType("levelUp")
							return tonumber(c and c.duration) or 3
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.duration = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					delay = {
						type = "range",
						name = L["Delay"],
						desc = L["How long to wait before showing the level-up display and playing its sound."],
						order = 6,
						min = 0,
						max = 3,
						step = 0.1,
						get = function()
							local c = getPerType("levelUp")
							return tonumber(c and c.delay) or 0
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.delay = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					frameUnlock = {
						type = "execute",
						order = 7,
						width = "full",
						name = function()
							return (ZSBT.IsLevelUpUnlocked and ZSBT.IsLevelUpUnlocked())
								and L["Lock Frame"] or L["Unlock Frame"]
						end,
						func = function()
							if ZSBT.ToggleLevelUpUnlock then ZSBT.ToggleLevelUpUnlock() end
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
				}
				notifyArgs.enabled.order = 1
				notifyArgs.template.order = 2
				take("route")
				local animArgs = {
					critStyle = {
						type = "toggle",
						name = L["Level-Up Animation"],
						desc = L["Play the level-up text with the Letter Flip animation."],
						order = 1,
						width = "full",
						get = function()
							local c = getPerType("levelUp")
							return c == nil or c.crit ~= false
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.crit = v and true or false
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					animMode = {
						type = "select",
						name = L["Animation Style"],
						desc = L["Which animation the level-up text plays."],
						order = 2,
						width = "normal",
						disabled = critOff,
						values = {
							Flip = L["Letter Flip"],
							SlideLeft = L["Slide In From Left"],
							DropSlam = L["Drop Slam"],
						},
						get = function()
							local c = getPerType("levelUp")
							local v = c and c.critAnim
							return (v == "SlideLeft" or v == "DropSlam") and v or "Flip"
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.critAnim = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					animScale = {
						type = "range",
						name = L["Scale"],
						desc = L["Scale multiplier vs normal font size."],
						order = 3,
						min = 0.5,
						max = 3,
						step = 0.1,
						disabled = critOff,
						get = function()
							local c = getPerType("levelUp")
							return tonumber(c and c.critScale) or 1.5
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.critScale = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					animIntensity = {
						type = "range",
						name = L["Intensity"],
						desc = L["Strength of the animation's visual effect (tumble angle, slide distance, drop height)."],
						order = 4,
						min = 0.25,
						max = 3,
						step = 0.05,
						disabled = critOff,
						get = function()
							local c = getPerType("levelUp")
							return tonumber(c and c.critIntensity) or 1
						end,
						set = function(_, v)
							local c = ensurePerType("levelUp")
							c.critIntensity = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
				}
				local styleArgs = {
					color = take("color"),
					fontOverride = take("fontOverride"),
					fontFace = take("fontFace"),
					fontOutline = take("fontOutline"),
					fontSize = take("fontSize"),
				}
				styleArgs.color.order = 1
				styleArgs.fontOverride.order = 2
				styleArgs.fontFace.order = 3
				styleArgs.fontOutline.order = 4
				styleArgs.fontSize.order = 5
				local soundArgs = {
					soundEnabled = take("soundEnabled"),
					soundKey = take("soundKey"),
					soundTest = take("soundTest"),
					stopOnLeaveCombat = take("stopOnLeaveCombat"),
					stopCombatSounds = take("stopCombatSounds"),
				}
				soundArgs.soundEnabled.order = 1
				soundArgs.soundKey.order = 2
				soundArgs.soundTest.order = 3
				soundArgs.stopOnLeaveCombat.order = 4
				soundArgs.stopCombatSounds.order = 5
				take("styleHeader")
				take("soundHeader")
				A.notifyGrp = {
					type = "group",
					name = L["General"],
					inline = true,
					order = 1,
					args = notifyArgs,
				}
				A.animGrp = {
					type = "group",
					name = L["Animation"],
					inline = true,
					order = 2,
					args = animArgs,
				}
				A.styleGrp = {
					type = "group",
					name = L["Style"],
					inline = true,
					order = 3,
					args = styleArgs,
				}
				A.soundGrp = {
					type = "group",
					name = L["Sound"],
					inline = true,
					order = 4,
					args = soundArgs,
				}
				A.preview = {
					type = "execute",
					name = L["Preview"],
					desc = L["Show the level-up notification with sample text, sound, and animation."],
					order = 5,
					width = "full",
					func = function()
						if ZSBT.Core and ZSBT.Core.PreviewLevelUp then
							ZSBT.Core:PreviewLevelUp()
						end
					end,
				}
				return g
			end)(),
			honor = buildLeafGroup("honor", 4.1),
			reputation = buildLeafGroup("reputation", 4.2),
			companionXP = buildLeafGroup("companionXP", 4.3),
			lootItems = buildLeafGroup("lootItems", 5),
			lootMoney = buildLeafGroup("lootMoney", 5.1),
			lootCurrency = buildLeafGroup("lootCurrency", 5.2),
			tradeskillUps = buildLeafGroup("tradeskillUps", 6),
			tradeskillLearned = buildLeafGroup("tradeskillLearned", 6.1),
			interruptAlerts = {
				type = "group",
				name = L["Interrupt Alerts"],
				order = 7,
				args = {
					interrupts = {
						type  = "toggle",
						name  = L["Interrupts (Successful)"],
						order = 1,
						width = "full",
						get   = function() return getCat("interrupts") end,
						set   = function(_, v) setCat("interrupts", v) end,
					},
					interruptsTemplate = {
						type = "input",
						name = L["Interrupts Template"],
						desc = L["Message template codes: %t=target, %s=your ability."],
						order = 1.1,
						width = "full",
						get = function() return getTpl("interrupts", L["%t Interrupted!"]) end,
						set = function(_, v) setTpl("interrupts", v) end,
					},
					caststops = {
						type  = "toggle",
						name  = L["Cast Stops (Stuns/CC)"],
						desc  = L["Show a notification when your stun/CC causes a target cast to stop (optional)."],
						order = 2,
						width = "full",
						get   = function() return getCat("caststops") end,
						set   = function(_, v) setCat("caststops", v) end,
					},
					caststopsTemplate = {
						type = "input",
						name = L["Cast Stops Template"],
						desc = L["Message template codes: %t=target, %s=your ability."],
						order = 2.1,
						width = "full",
						get = function() return getTpl("caststops", L["%t Interrupted!"]) end,
						set = function(_, v) setTpl("caststops", v) end,
					},
					sharedHeader = { type = "header", name = L["Shared Style / Sound"], order = 3 },
					overrideArea = {
						type = "select",
						name = L["Route To"],
						desc = L["Choose which scroll area both Interrupts and Cast Stops should emit into."],
						order = 3.1,
						width = "normal",
						values = function()
							return ZSBT.GetScrollAreaNames and ZSBT.GetScrollAreaNames() or {}
						end,
						get = function()
							local c = ZSBT.db.profile.interruptAlerts
							return (c and type(c.scrollArea) == "string" and c.scrollArea ~= "") and c.scrollArea or "Notifications"
						end,
						set = function(_, val)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.scrollArea = val
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					color = {
						type = "color",
						name = L["Color"],
						desc = L["Color for both Interrupts and Cast Stops."],
						order = 3.2,
						get = function()
							local c = ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.color
							c = c or { r = 1.0, g = 0.6, b = 0.0 }
							return c.r, c.g, c.b
						end,
						set = function(_, r, g, b)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.color = { r = r, g = g, b = b }
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					fontOverride = {
						type = "toggle",
						name = L["Font Override"],
						desc = L["Override the font settings for both Interrupts and Cast Stops."],
						order = 3.3,
						width = "full",
						get = function() return ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.fontOverride == true end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.fontOverride = v and true or false
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					fontFace = {
						type = "select",
						name = L["Font Face"],
						order = 3.4,
						values = function() return ZSBT.BuildFontDropdown() end,
						disabled = function() return not (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.fontOverride == true) end,
						get = function() return (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.fontFace) or ZSBT.db.profile.general.font.face end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.fontFace = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					fontOutline = {
						type = "select",
						name = L["Outline Style"],
						order = 3.5,
						values = ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES),
						disabled = function() return not (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.fontOverride == true) end,
						get = function() return (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.fontOutline) or ZSBT.db.profile.general.font.outline end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.fontOutline = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					fontSize = {
						type = "range",
						name = L["Font Size"],
						order = 3.6,
						min = 8,
						max = 72,
						step = 1,
						disabled = function() return not (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.fontOverride == true) end,
						get = function() return tonumber((ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.fontSize) or 18) or 18 end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.fontSize = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					soundEnabled = {
						type = "toggle",
						name = L["Play a Sound"],
						order = 3.7,
						width = "full",
						get = function() return ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.soundEnabled == true end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.soundEnabled = v and true or false
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					sound = {
						type = "select",
						name = L["Sound"],
						order = 3.8,
						values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
						disabled = function() return not (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.soundEnabled == true) end,
						get = function()
							local c = ZSBT.db.profile.interruptAlerts
							return (c and type(c.sound) == "string" and c.sound ~= "") and c.sound or "None"
						end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.sound = v
						end,
					},
					soundTest = {
						type = "execute",
						name = L["Play Sound"],
						order = 3.9,
						width = "half",
						disabled = function() return not (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.soundEnabled == true) end,
						func = function()
							local c = ZSBT.db.profile.interruptAlerts
							if c and ZSBT.PlayLSMSound then
								ZSBT.PlayLSMSound(c.sound)
							end
						end,
					},
					chatHeader = { type = "header", name = L["Chat Announcement"], order = 4 },
					chatEnabled = {
						type = "toggle",
						name = L["Show Successful Interrupts in Chat"],
						desc = L["When enabled, ZSBT will print a chat message locally when you successfully interrupt (interrupts only; does not announce stuns/CC)."],
						order = 4.1,
						width = "full",
						get = function() return ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.chatEnabled == true end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.chatEnabled = v and true or false
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					chatTemplate = {
						type = "input",
						name = L["Template"],
						desc = L["Template codes: %p=your name, %s=your ability, %t=target."],
						order = 4.2,
						width = "full",
						disabled = function() return not (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.chatEnabled == true) end,
						get = function()
							local c = ZSBT.db.profile.interruptAlerts
							return (c and type(c.chatTemplate) == "string" and c.chatTemplate ~= "") and c.chatTemplate or L["%p %s interrupted %t!"]
						end,
						set = function(_, v)
							ZSBT.db.profile.interruptAlerts = ZSBT.db.profile.interruptAlerts or {}
							ZSBT.db.profile.interruptAlerts.chatTemplate = v
							LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
						end,
					},
					chatTest = {
						type = "execute",
						name = L["Test Chat"],
						order = 4.3,
						width = "half",
						disabled = function() return not (ZSBT.db.profile.interruptAlerts and ZSBT.db.profile.interruptAlerts.chatEnabled == true) end,
						func = function()
							local c = ZSBT.db.profile.interruptAlerts or {}
							local msg = c.chatTemplate or L["%p %s interrupted %t!"]
							msg = msg:gsub("%%p", UnitName("player") or "Player")
							msg = msg:gsub("%%s", "Pummel")
							msg = msg:gsub("%%t", "Target")
							if ZSBT.IsSafeString and not ZSBT.IsSafeString(msg) then return end
							if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
								DEFAULT_CHAT_FRAME:AddMessage(msg)
							elseif ChatFrame1 and ChatFrame1.AddMessage then
								ChatFrame1:AddMessage(msg)
							elseif ZSBT and ZSBT.Addon and ZSBT.Addon.Print then
								ZSBT.Addon:Print(msg)
							end
						end,
					},
				},
			},
			buffTracking = buildAuraTrackingLeaf("buffs", L["Buff Tracking"], 8,
				"showUnconfiguredGains", "showUnconfiguredFades",
				L["Show Buff Gains Without Rules"], L["Show Buff Fades Without Rules"],
				L["If disabled, helpful buff gain notifications only show when you have a Buff Rule for that spell (whitelist mode)."],
				L["If disabled, helpful buff fade notifications only show when you have a Buff Rule for that spell (whitelist mode)."],
				L["Open Buff Rules Manager"], L["Open the Buff Rules Manager window."],
				function()
					if Addon and Addon.OpenBuffRulesManager then
						Addon:OpenBuffRulesManager()
					end
				end),
			debuffTracking = buildAuraTrackingLeaf("debuffs", L["Debuff Tracking"], 8.1,
				"showUnconfiguredDebuffGains", "showUnconfiguredDebuffFades",
				L["Show Debuff Gains Without Rules"], L["Show Debuff Fades Without Rules"],
				L["If disabled, harmful debuff gain notifications only show when you have a Debuff Rule for that spell (whitelist mode)."],
				L["If disabled, harmful debuff fade notifications only show when you have a Debuff Rule for that spell (whitelist mode)."],
				L["Open Debuff Rules Manager"], L["Open the Debuff Rules Manager window."],
				function()
					if Addon and Addon.OpenDebuffRulesManager then
						Addon:OpenDebuffRulesManager()
					end
				end),
			externalAddons = buildLeafGroup("externalAddons", 9),
		},
	}
end

------------------------------------------------------------------------
-- Resource Counter Manager (per-resource config window)
-- ZSBT._editingResourcePowerType selects which power type's counter the
-- window edits. Opened via Addon:OpenResourceCounterConfig(powerType).
------------------------------------------------------------------------
function ZSBT.BuildResourceCounterManagerArgs()
	local function pt()
		return tonumber(ZSBT._editingResourcePowerType) or 0
	end
	local function rc()
		return ZSBT.ResourceCounterConfig and ZSBT.ResourceCounterConfig(pt())
	end
	local function rcw()
		return ZSBT.ResourceCounterConfigWrite and ZSBT.ResourceCounterConfigWrite(pt())
	end
	local _rcNotifyAt = 0
	local function notify()
		local now = GetTime()
		if now - _rcNotifyAt < 0.15 then return end
		_rcNotifyAt = now
		local ACR = LibStub("AceConfigRegistry-3.0")
		ACR:NotifyChange("ZSBT")
		ACR:NotifyChange("ZSBT_ResourceCounter")
	end
	local function touch()
		notify()
		if ZSBT.RefreshComboPoints then ZSBT.RefreshComboPoints() end
	end

	-- Per-resource "Resource Full" text notification. Uses the same
	-- category-keyed stores as every other notification ("power_<pt>"), so
	-- routing/templates/per-type style flow through EmitNotificationTemplate
	-- unchanged. Sound is intentionally absent — the counter's own
	-- full-resource sound covers it.
	local function nkey() return "power_" .. pt() end
	local function nEnabled()
		local p = ZSBT.db and ZSBT.db.profile
		local n = p and p.notifications
		-- Opt-in per resource: absent means off so enabling a counter does
		-- not silently start "X Full!" texts for every class resource.
		return n and n[nkey()] == true
	end
	local function setNEnabled(v)
		ZSBT.db.profile.notifications = ZSBT.db.profile.notifications or {}
		ZSBT.db.profile.notifications[nkey()] = v and true or false
		notify()
	end
	local function nTpl(fallback)
		local p = ZSBT.db and ZSBT.db.profile
		local t = p and p.notificationsTemplates
		local v = t and t[nkey()]
		return (type(v) == "string" and v ~= "") and v or fallback
	end
	local function setNTpl(val)
		ZSBT.db.profile.notificationsTemplates = ZSBT.db.profile.notificationsTemplates or {}
		ZSBT.db.profile.notificationsTemplates[nkey()] = (type(val) == "string") and val or ""
		notify()
	end
	local function nRoute()
		local p = ZSBT.db and ZSBT.db.profile
		local r = p and p.notificationsRouting
		local v = r and r[nkey()]
		return (type(v) == "string" and v ~= "") and v or "Notifications"
	end
	local function setNRoute(v)
		ZSBT.db.profile.notificationsRouting = ZSBT.db.profile.notificationsRouting or {}
		ZSBT.db.profile.notificationsRouting[nkey()] = (type(v) == "string" and v ~= "") and v or "Notifications"
		notify()
	end
	local function nStyle()
		local p = ZSBT.db and ZSBT.db.profile
		local nt = p and p.notificationsPerType
		local v = nt and nt[nkey()]
		return type(v) == "table" and v or nil
	end
	local function ensureNStyle()
		ZSBT.db.profile.notificationsPerType = ZSBT.db.profile.notificationsPerType or {}
		ZSBT.db.profile.notificationsPerType[nkey()] = ZSBT.db.profile.notificationsPerType[nkey()] or {}
		local v = ZSBT.db.profile.notificationsPerType[nkey()]
		v.style = type(v.style) == "table" and v.style or {}
		return v
	end

	-- Progressive disclosure predicates.
	local function counterOff()
		local c = rc()
		return not (c and c.enabled == true)
	end
	local function notifOff()
		return not nEnabled()
	end
	-- DK runes (power type 5) get a dedicated page: six per-slot cooldown
	-- shapes instead of count pips/text, and alerts fire on depletion.
	local function runeMode()
		return pt() == 5 and type(GetRuneCooldown) == "function"
	end
	local function runeTimeOn()
		local c = rc()
		return runeMode() and c and c.showRuneTime == true
	end
	local function notTextFormat()
		local c = rc()
		local f = c and c.format
		return not (f == "fraction" or f == "number")
	end
	local function fontOverrideOff()
		local c = rc()
		return notTextFormat() or not (c and c.fontOverride == true)
	end
	-- Rune pages have no count text; the font section only applies to the
	-- optional seconds-remaining readout on cooling runes.
	local function fontAreaOff()
		if counterOff() then return true end
		if runeMode() then return not runeTimeOn() end
		return notTextFormat()
	end
	local function fontCtlOff()
		if counterOff() then return true end
		if runeMode() then return not runeTimeOn() end
		return fontOverrideOff()
	end

	return {
		rcHeader = {
			type = "header",
			name = function()
				return (ZSBT.PowerTypeName and ZSBT.PowerTypeName(pt())) or "Resource"
			end,
			order = 1,
		},
		rcEnabled = {
			type  = "toggle",
			name  = L["Show Resource Tracker"],
			desc  = L["Display an on-screen counter for this resource."],
			order = 2.0,
			width = "full",
			get   = function()
				local c = rc()
				return c and c.enabled == true
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.enabled = v and true or false
					touch()
				end
			end,
		},
		placeHeader = { type = "header", name = L["Tracker Placement"], order = 3, hidden = counterOff },
		rcAttachArea = {
			hidden = counterOff,
			type  = "select",
			name  = L["Anchor To"],
			desc  = L["Attach the counter to a scroll area's position, or use a free position."],
			order = 3.1,
			width = "normal",
			values = function()
				local out = { ["None"] = L["Free Position"] }
				local names = ZSBT.GetScrollAreaNames and ZSBT.GetScrollAreaNames() or {}
				for n in pairs(names) do out[n] = n end
				return out
			end,
			get   = function()
				local c = rc()
				return (c and type(c.attachArea) == "string" and c.attachArea ~= "") and c.attachArea or "None"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.attachArea = v
					touch()
				end
			end,
		},
		rcAnchor = {
			hidden = counterOff,
			type  = "select",
			name  = L["Position"],
			order = 3.2,
			width = "normal",
			values = {
				["Top Left"] = "Top Left", ["Top"] = "Top", ["Top Right"] = "Top Right",
				["Left"] = "Left", ["Center"] = "Center", ["Right"] = "Right",
				["Bottom Left"] = "Bottom Left", ["Bottom"] = "Bottom", ["Bottom Right"] = "Bottom Right",
			},
			disabled = function()
				local c = rc()
				local a = c and c.attachArea
				return not a or a == "" or a == "None"
			end,
			get   = function()
				local c = rc()
				local a = c and c.anchor
				local valid = {
					["Top Left"]=1, ["Top"]=1, ["Top Right"]=1,
					["Left"]=1, ["Center"]=1, ["Right"]=1,
					["Bottom Left"]=1, ["Bottom"]=1, ["Bottom Right"]=1,
					["BOTTOM"]=1, ["TOP"]=1, ["CENTER"]=1, ["LEFT"]=1, ["RIGHT"]=1,
				}
				if type(a) == "string" and valid[a] then
					if a == "BOTTOM" then return "Bottom" end
					if a == "TOP" then return "Top" end
					if a == "CENTER" then return "Center" end
					if a == "LEFT" then return "Left" end
					if a == "RIGHT" then return "Right" end
					return a
				end
				return "Bottom"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.anchor = v
					touch()
				end
			end,
		},
		rcPosX = {
			hidden = counterOff,
			type  = "range",
			name  = L["X Offset"],
			order = 3.3,
			min   = -2000, max = 2000, step = 10,
			disabled = function()
				local c = rc()
				local a = c and c.attachArea
				return a and a ~= "" and a ~= "None"
			end,
			get   = function()
				local c = rc()
				return (c and tonumber(c.xOffset)) or 0
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.xOffset = v
					touch()
				end
			end,
		},
		rcPosY = {
			hidden = counterOff,
			type  = "range",
			name  = L["Y Offset"],
			order = 3.4,
			min   = -2000, max = 2000, step = 10,
			disabled = function()
				local c = rc()
				local a = c and c.attachArea
				return a and a ~= "" and a ~= "None"
			end,
			get   = function()
				local c = rc()
				return (c and tonumber(c.yOffset)) or 0
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.yOffset = v
					touch()
				end
			end,
		},
		dispHeader = { type = "header", name = L["Display"], order = 4, hidden = counterOff },
		rcFormat = {
			hidden = function() return counterOff() or runeMode() end,
			type  = "select",
			name  = L["Display Format"],
			order = 4.1,
			width = "normal",
			values = {
				["fraction"] = L["Fraction (4/6)"],
				["pips"]     = L["Diamond Pips"],
				["number"]   = L["Number Only"],
			},
			get   = function()
				local c = rc()
				return (c and type(c.format) == "string" and c.format ~= "") and c.format or "pips"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.format = v
					touch()
				end
			end,
		},
		rcRuneShape = {
			hidden = function() return counterOff() or not runeMode() end,
			type  = "select",
			name  = L["Rune Shape"],
			desc  = L["Shape drawn for each rune slot."],
			order = 4.15,
			width = "normal",
			values = {
				["square"]  = L["Square"],
				["diamond"] = L["Diamond"],
				["circle"]  = L["Circle"],
				["hexagon"] = L["Hexagon"],
			},
			get   = function()
				local c = rc()
				local v = c and c.runeShape
				local valid = { square = 1, diamond = 1, circle = 1, hexagon = 1 }
				return (type(v) == "string" and valid[v]) and v or "square"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.runeShape = v
					touch()
				end
			end,
		},
		rcRuneTime = {
			hidden = function() return counterOff() or not runeMode() end,
			type  = "toggle",
			name  = L["Show Seconds Remaining"],
			desc  = L["Display seconds left inside each rune that is recharging."],
			order = 4.16,
			width = "full",
			get   = function()
				local c = rc()
				return c and c.showRuneTime == true
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.showRuneTime = v and true or false
					touch()
				end
			end,
		},
		rcColor = {
			hidden = counterOff,
			type  = "color",
			name  = function() return runeMode() and L["Ready Color"] or L["Color"] end,
			order = 4.2,
			get   = function()
				local c = rc()
				local col = c and c.color or { r = 1, g = 0.82, b = 0 }
				return col.r or 1, col.g or 0.82, col.b or 0
			end,
			set   = function(_, r, g, b)
				local c = rcw()
				if c then
					c.color = { r = r, g = g, b = b }
					touch()
				end
			end,
		},
		rcEmptyColor = {
			hidden = counterOff,
			type  = "color",
			name  = function() return runeMode() and L["Recharging Color"] or L["Empty Pip Color"] end,
			order = 4.3,
			get   = function()
				local c = rc()
				local col = c and c.emptyColor or { r = 0.35, g = 0.35, b = 0.35 }
				return col.r or 0.35, col.g or 0.35, col.b or 0.35
			end,
			set   = function(_, r, g, b)
				local c = rcw()
				if c then
					c.emptyColor = { r = r, g = g, b = b }
					touch()
				end
			end,
		},
		rcOutlineColor = {
			hidden = counterOff,
			type  = "color",
			name  = function() return runeMode() and L["Rune Outline Color"] or L["Pip Outline Color"] end,
			order = 4.4,
			get   = function()
				local c = rc()
				local col = c and c.outlineColor or { r = 1, g = 1, b = 1 }
				return col.r or 1, col.g or 1, col.b or 1
			end,
			set   = function(_, r, g, b)
				local c = rcw()
				if c then
					c.outlineColor = { r = r, g = g, b = b }
					touch()
				end
			end,
		},
		rcWidth = {
			hidden = counterOff,
			type  = "range",
			name  = L["Width"],
			order = 4.5,
			min   = 80, max = 800, step = 5,
			get   = function()
				local c = rc()
				return (c and tonumber(c.width)) or 220
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.width = v
					touch()
				end
			end,
		},
		rcHeight = {
			hidden = counterOff,
			type  = "range",
			name  = L["Height"],
			order = 4.6,
			min   = 20, max = 200, step = 2,
			get   = function()
				local c = rc()
				return (c and tonumber(c.height)) or 26
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.height = v
					touch()
				end
			end,
		},
		rcHideAtZero = {
			hidden = function() return counterOff() or runeMode() end,
			type  = "toggle",
			name  = L["Hide at 0"],
			order = 4.7,
			width = "full",
			get   = function()
				local c = rc()
				return not c or c.hideAtZero ~= false
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.hideAtZero = v and true or false
					touch()
				end
			end,
		},
		rcHideDepleted = {
			hidden = function() return counterOff() or not runeMode() end,
			type  = "toggle",
			name  = L["Hide when All Runes Are Ready"],
			desc  = L["Hide the tracker while every rune is ready."],
			order = 4.75,
			width = "full",
			get   = function()
				local c = rc()
				return c and c.hideAllReady == true
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.hideAllReady = v and true or false
					touch()
				end
			end,
		},
		rcHideOOC = {
			hidden = counterOff,
			type  = "toggle",
			name  = L["Hide Out of Combat"],
			order = 4.8,
			width = "full",
			get   = function()
				local c = rc()
				return c and c.hideOutOfCombat == true
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.hideOutOfCombat = v and true or false
					touch()
				end
			end,
		},
		fullHeader = {
			type = "header",
			name = L["Full Resource"],
			order = 5,
			-- Runes recharge continuously; there is no "empty" alert state.
			hidden = runeMode,
		},
		rcFullSound = {
			type  = "toggle",
			name  = L["Play Sound at Max"],
			hidden = runeMode,
			order = 5.1,
			width = "full",
			get   = function()
				local c = rc()
				return c and c.fullSoundEnabled == true
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fullSoundEnabled = v and true or false
					notify()
				end
			end,
		},
		rcFullSoundKey = {
			type  = "select",
			name  = L["Sound"],
			hidden = runeMode,
			order = 5.2,
			width = "normal",
			values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
			disabled = function()
				local c = rc()
				return not (c and c.fullSoundEnabled == true)
			end,
			get   = function()
				local c = rc()
				return (c and type(c.fullSoundKey) == "string" and c.fullSoundKey ~= "") and c.fullSoundKey or "None"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fullSoundKey = v
					notify()
				end
			end,
		},
		rcFullSoundTest = {
			type  = "execute",
			name  = L["Test Sound"],
			hidden = runeMode,
			order = 5.3,
			width = "half",
			disabled = function()
				local c = rc()
				return not (c and c.fullSoundEnabled == true)
			end,
			func  = function()
				local c = rc()
				local sk = c and c.fullSoundKey
				if sk and sk ~= "None" and ZSBT.PlayLSMSound then
					ZSBT.PlayLSMSound(sk)
				end
			end,
		},
		rcFullEffect = {
			type  = "select",
			name  = L["Full Effect"],
			desc  = L["Animation that loops on the counter while the resource stays at max."],
			-- Rune slots already animate their own cooldown fill; a looping
			-- overlay on top would just be noise.
			hidden = runeMode,
			order = 5.4,
			width = "normal",
			values = {
				["none"]       = L["None"],
				["ignite"]     = "Ignite",
				["chromatic"]  = "Chromatic",
				["shatter"]    = "Shatter",
				["afterimage"] = "Afterimage",
			},
			get   = function()
				local c = rc()
				local v = c and c.fullEffect
				local valid = {
					none = 1, ignite = 1, chromatic = 1, shatter = 1,
					afterimage = 1,
				}
				return (type(v) == "string" and valid[v]) and v or "ignite"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fullEffect = v
					notify()
				end
			end,
		},
		fontHeader = {
			type = "header",
			name = function() return runeMode() and L["Rune Timer Font"] or L["Counter Font"] end,
			order = 6,
			hidden = fontAreaOff,
		},
		rcFontOverride = {
			hidden = fontAreaOff,
			type  = "toggle",
			name  = L["Override Font"],
			desc  = L["Use custom font settings for the resource counter text."],
			order = 6.1,
			width = "full",
			get   = function()
				local c = rc()
				return c and c.fontOverride == true
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fontOverride = v and true or false
					touch()
				end
			end,
		},
		rcFontFace = {
			hidden = fontCtlOff,
			type  = "select",
			name  = L["Font Face"],
			order = 6.2,
			width = "normal",
			values = function() return ZSBT.BuildFontDropdown() end,
			get   = function()
				local c = rc()
				return (c and type(c.fontFace) == "string" and c.fontFace ~= "") and c.fontFace or "Friz Quadrata TT"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fontFace = v
					touch()
				end
			end,
		},
		rcFontOutline = {
			hidden = fontCtlOff,
			type  = "select",
			name  = L["Outline Style"],
			order = 6.3,
			width = "normal",
			values = function() return ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES) end,
			get   = function()
				local c = rc()
				return (c and type(c.fontOutline) == "string" and c.fontOutline ~= "") and c.fontOutline or "Thin"
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fontOutline = v
					touch()
				end
			end,
		},
		rcFontSize = {
			hidden = fontCtlOff,
			type  = "range",
			name  = L["Font Size (0=use scale)"],
			order = 6.4,
			min   = 0, max = 72, softMax = 32, step = 1,
			get   = function()
				local c = rc()
				return (c and tonumber(c.fontSize)) or 0
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fontSize = tonumber(v) or 0
					touch()
				end
			end,
		},
		rcFontScale = {
			hidden = fontCtlOff,
			type  = "range",
			name  = L["Font Scale"],
			desc  = L["Multiplier applied to the general font size when Font Size is 0."],
			order = 6.5,
			min   = 0.5, max = 3.0, softMax = 2.0, step = 0.05,
			get   = function()
				local c = rc()
				return (c and tonumber(c.fontScale)) or 1.0
			end,
			set   = function(_, v)
				local c = rcw()
				if c then
					c.fontScale = tonumber(v) or 1.0
					touch()
				end
			end,
		},
		rcNotifEnabled = {
			type  = "toggle",
			name  = L["Resource Full Text Notification"],
			desc  = L["Show a scrolling notification when this resource reaches max."],
			-- Runes have no meaningful "full"/"empty" notification edge.
			hidden = runeMode,
			order = 1.2,
			width = "full",
			get   = function() return nEnabled() end,
			set   = function(_, v) setNEnabled(v) end,
		},
		rcNotifRoute = {
			type  = "select",
			name  = L["Route To"],
			desc  = L["Choose which scroll area this notification should emit into."],
			order = 1.3,
			width = "normal",
			hidden = function() return notifOff() or runeMode() end,
			values = function()
				local out = { ["Notifications"] = "Notifications" }
				local names = ZSBT.GetScrollAreaNames and ZSBT.GetScrollAreaNames() or {}
				for n in pairs(names) do out[n] = n end
				return out
			end,
			get   = function() return nRoute() end,
			set   = function(_, v) setNRoute(v) end,
		},
		rcNotifTemplate = {
			type = "input",
			name = L["Template"],
			desc = L["Template codes: %e=resource name. Default shows \"%e Full!\" (e.g. Combo Points Full!)."],
			order = 1.4,
			width = "full",
			hidden = function() return notifOff() or runeMode() end,
			get = function() return nTpl("%e Full!") end,
			set = function(_, v) setNTpl(v) end,
		},
		rcNotifColor = {
			type  = "color",
			name  = L["Color"],
			order = 1.5,
			hidden = function() return notifOff() or runeMode() end,
			get   = function()
				local c = nStyle()
				local style = c and c.style
				local col = style and style.color
				col = col or { r = 1, g = 1, b = 1 }
				return col.r, col.g, col.b
			end,
			set   = function(_, r, g, b)
				local c = ensureNStyle()
				c.style.color = { r = r, g = g, b = b }
				notify()
			end,
		},
		rcNotifFontOverride = {
			type  = "toggle",
			name  = L["Font Override"],
			desc  = L["Override the font settings for this notification."],
			order = 1.6,
			width = "full",
			hidden = function() return notifOff() or runeMode() end,
			get   = function()
				local c = nStyle()
				return c and c.style and c.style.fontOverride == true
			end,
			set   = function(_, v)
				local c = ensureNStyle()
				c.style.fontOverride = v and true or false
				notify()
			end,
		},
		rcNotifFontFace = {
			type  = "select",
			name  = L["Font Face"],
			order = 1.7,
			width = "normal",
			values = function() return ZSBT.BuildFontDropdown() end,
			hidden = function()
				local c = nStyle()
				return notifOff() or runeMode() or not (c and c.style and c.style.fontOverride == true)
			end,
			get   = function()
				local c = nStyle()
				return (c and c.style and c.style.fontFace) or (ZSBT.db.profile.general.font and ZSBT.db.profile.general.font.face) or "Friz Quadrata TT"
			end,
			set   = function(_, v)
				local c = ensureNStyle()
				c.style.fontFace = v
				notify()
			end,
		},
		rcNotifFontOutline = {
			type  = "select",
			name  = L["Outline Style"],
			order = 1.8,
			width = "normal",
			values = function() return ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES) end,
			hidden = function()
				local c = nStyle()
				return notifOff() or runeMode() or not (c and c.style and c.style.fontOverride == true)
			end,
			get   = function()
				local c = nStyle()
				return (c and c.style and c.style.fontOutline) or (ZSBT.db.profile.general.font and ZSBT.db.profile.general.font.outline) or "Thin"
			end,
			set   = function(_, v)
				local c = ensureNStyle()
				c.style.fontOutline = v
				notify()
			end,
		},
		rcNotifFontSize = {
			type  = "range",
			name  = L["Font Size"],
			order = 1.9,
			min   = 8, max = 72, step = 1,
			hidden = function()
				local c = nStyle()
				return notifOff() or runeMode() or not (c and c.style and c.style.fontOverride == true)
			end,
			get   = function()
				local c = nStyle()
				return tonumber((c and c.style and c.style.fontSize) or 18) or 18
			end,
			set   = function(_, v)
				local c = ensureNStyle()
				c.style.fontSize = v
				notify()
			end,
		},
		rcUnlock = {
			type = "execute",
			name = function()
				if ZSBT and ZSBT.IsResourceCounterUnlocked and ZSBT.IsResourceCounterUnlocked() then
					return L["Lock Resource Counters"]
				end
				return L["Unlock Resource Counters"]
			end,
			desc = L["Show the resource counter frames for dragging and resizing without unlocking scroll areas."],
			order = 7,
			width = "full",
			func = function()
				if ZSBT and ZSBT.ToggleResourceCounterUnlock then
					ZSBT.ToggleResourceCounterUnlock()
				end
				notify()
			end,
		},
	}
end

------------------------------------------------------------------------
-- TAB 2: SCROLL AREAS
-- Create/delete/rename scroll areas and configure their geometry.
------------------------------------------------------------------------


-- Module-level state for selected scroll area
local selectedScrollArea = nil

-- True while the selected scroll area anchors to a nameplate (any mode
-- but Screen) — drives visibility of the nameplate-attachment options
-- and the alternate X/Y/Width descriptions.
local function npModeActive()
    local area = selectedScrollArea and ZSBT.db.profile.scrollAreas[selectedScrollArea]
    return area and ZSBT.IsNpAnchored and ZSBT.IsNpAnchored(area) or false
end

-- Which setting set the Geometry / Font / Layout controls edit for a
-- nameplate-anchored area: its screen (fallback) settings, or its
-- independent nameplate settings (area.np).
local npEditCtx = "nameplate"
local function editingNp()
    return npModeActive() and npEditCtx == "nameplate"
end
local function editArea()
    local area = selectedScrollArea and ZSBT.db.profile.scrollAreas[selectedScrollArea]
    if area and editingNp() and ZSBT.EnsureAreaNp then
        return ZSBT.EnsureAreaNp(area)
    end
    return area
end
local function npArea()
    local area = selectedScrollArea and ZSBT.db.profile.scrollAreas[selectedScrollArea]
    return area and ZSBT.EnsureAreaNp and ZSBT.EnsureAreaNp(area) or nil
end
local renameScrollAreaBuffer = ""
local createScrollAreaBuffer = ""

local function GetFallbackScrollAreaName()
    -- Prefer Incoming if it exists; otherwise pick the first available area name.
    if ZSBT and ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.scrollAreas then
        if ZSBT.db.profile.scrollAreas["Incoming"] then
            return "Incoming"
        end
        for name in pairs(ZSBT.db.profile.scrollAreas) do
            return name
        end
    end
    return nil
end

local function EnsureSelectedScrollArea()
    local names = ZSBT.GetScrollAreaNames and ZSBT.GetScrollAreaNames() or nil
    if names and selectedScrollArea and names[selectedScrollArea] then
        return selectedScrollArea
    end

    -- Default to Incoming if present.
    if names and names["Incoming"] then
        selectedScrollArea = "Incoming"
        return selectedScrollArea
    end

    -- Otherwise choose first available.
    if names then
        for name in pairs(names) do
            selectedScrollArea = name
            return selectedScrollArea
        end
    end

    -- Last resort: check raw table (should not happen if values() is correct).
    selectedScrollArea = GetFallbackScrollAreaName()
    return selectedScrollArea
end

function ZSBT.GetSelectedScrollArea()
	return EnsureSelectedScrollArea()
end

function ZSBT.GetNpEditContext()
	return npEditCtx
end

function ZSBT.SetNpEditContext(view)
	if view == "nameplate" or view == "screen" then
		npEditCtx = view
	end
end

function ZSBT.SetSelectedScrollArea(areaName, view)
	if type(areaName) ~= "string" or areaName == "" then return end
	if not ZSBT or not ZSBT.db or not ZSBT.db.profile or not ZSBT.db.profile.scrollAreas then return end
	local area = ZSBT.db.profile.scrollAreas[areaName]
	if not area then return end
	selectedScrollArea = areaName
	-- Clicking an editor representation selects the matching settings
	-- view too: the nameplate box edits the np settings, the screen frame
	-- edits the screen fallback. Non-anchored areas have no split view.
	if (view == "nameplate" or view == "screen")
		and ZSBT.IsNpAnchored and ZSBT.IsNpAnchored(area) then
		npEditCtx = view
	end
	if ZSBT.UpdateSelectedAreaVisual then
		ZSBT.UpdateSelectedAreaVisual()
	end
	local reg = LibStub and LibStub("AceConfigRegistry-3.0", true)
	if reg and reg.NotifyChange then
		reg:NotifyChange("ZSBT")
	end
end

local function ReplaceScrollAreaRefsInProfile(oldName, newName)
    if not oldName or not newName or oldName == newName then return end
    if not ZSBT or not ZSBT.db or not ZSBT.db.profile then return end

    local function walk(tbl)
        for k, v in pairs(tbl) do
            if type(v) == "table" then
                walk(v)
            elseif k == "scrollArea" and v == oldName then
                tbl[k] = newName
            end
        end
    end

    walk(ZSBT.db.profile)
end

local function CreateDefaultScrollArea(name)
    name = name or "Incoming"
    if ZSBT.db.profile.scrollAreas[name] then return name end

    ZSBT.db.profile.scrollAreas[name] = {
        xOffset   = -450,
        yOffset   = 250,
        width     = 200,
        height    = 300,
        alignment = "Center",
        direction = "Up",
        animation = "Straight",
        animSpeed = 1.0,
        font      = {
            useGlobal = true,
            face      = ZSBT.db.profile.general.font.face,
            size      = ZSBT.db.profile.general.font.size,
            outline   = ZSBT.db.profile.general.font.outline,
            alpha     = ZSBT.db.profile.general.font.alpha,
        },
    }
    return name
end

local function MakeUniqueScrollAreaName(base)
    base = base or L["New Area"]
    if not ZSBT.db.profile.scrollAreas[base] then return base end
    local i = 2
    while true do
        local candidate = base .. " " .. i
        if not ZSBT.db.profile.scrollAreas[candidate] then
            return candidate
        end
        i = i + 1
    end
end

function ZSBT.DeleteScrollAreaByName(areaName, allowLast)
	if type(areaName) ~= "string" or areaName == "" then return end
	if not (ZSBT and ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.scrollAreas) then return end
	if not ZSBT.db.profile.scrollAreas[areaName] then return end

	local count = 0
	for _ in pairs(ZSBT.db.profile.scrollAreas) do count = count + 1 end
	if count <= 1 and not allowLast then
		return
	end

	-- Pick a fallback scroll area for rerouting references.
	local fallback = nil
	for name in pairs(ZSBT.db.profile.scrollAreas) do
		if name ~= areaName then
			fallback = name
			break
		end
	end

	ZSBT.db.profile.scrollAreas[areaName] = nil

	if not fallback then
		-- We deleted the last one; recreate a default.
		fallback = CreateDefaultScrollArea("Incoming")
	end

	ReplaceScrollAreaRefsInProfile(areaName, fallback)
	selectedScrollArea = fallback
	if renameScrollAreaBuffer == areaName then
		renameScrollAreaBuffer = ""
	end
	if createScrollAreaBuffer == areaName then
		createScrollAreaBuffer = ""
	end

	if ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() and ZSBT.RefreshScrollAreaFrames then
		ZSBT.RefreshScrollAreaFrames()
	end
	local reg = LibStub and LibStub("AceConfigRegistry-3.0", true)
	if reg and reg.NotifyChange then
		reg:NotifyChange("ZSBT")
	end
	if ZSBT.Addon and ZSBT.Addon.Print then
		ZSBT.Addon:Print(L["Deleted scroll area: "] .. areaName)
	end
end

function ZSBT.BuildTab_ScrollAreas()
    return {
        type  = "group",
		name  = L["|cFFFFD100Scroll Areas|r"],
        order = 7,
        args  = {
            ----------------------------------------------------------------
            -- Area Selection & Management
            ----------------------------------------------------------------
            headerAreas = {
                type  = "header",
                name  = L["Scroll Area Management"],
                order = 1,
            },
            spacerAreas = {
                type  = "description",
                name  = " ",
                order = 1.5,
                width = "full",
            },

            -- Line 1: Select + Delete
            rowSelect = {
                type   = "group",
                name   = "",
                inline = true,
                order  = 2,
                args   = {
                    selectArea = {
                        type   = "select",
                        name   = L["Select Scroll Area"],
                        desc   = L["Choose a scroll area to configure."],
                        order  = 1,
                        width  = "double",
                        values = function() return ZSBT.GetScrollAreaNames() end,
                        get    = function() return EnsureSelectedScrollArea() end,
                        set    = function(_, val)
                            ZSBT.SetSelectedScrollArea(val)
                        end,
                    },
                    deleteArea = {
                        type     = "execute",
                        name     = L["Delete Selected"],
                        desc     = L["Remove the currently selected scroll area."],
                        order    = 2,
                        width    = "normal",
                        disabled = function() return not EnsureSelectedScrollArea() end,
                        func     = function()
                            local sel = EnsureSelectedScrollArea()
                            if not sel then return end

                            local count = 0
                            for _ in pairs(ZSBT.db.profile.scrollAreas) do count = count + 1 end

                            if count <= 1 then
                                -- Last area safeguard: we never allow zero areas. We delete, then immediately create a new default.
                                StaticPopup_Show("TRUESTRIKE_DELETE_LAST_SCROLLAREA", sel, nil, sel)
                                return
                            end

                            StaticPopup_Show("TRUESTRIKE_DELETE_SCROLLAREA", sel, nil, sel)
                        end,
                    },
                },
            },

            -- Line 2: Rename + Apply
            rowRename = {
                type   = "group",
                name   = "",
                inline = true,
                order  = 3,
                args   = {
                    renameAreaName = {
                        type   = "input",
                        name   = L["Rename Selected"],
                        desc   = L["Rename the currently selected scroll area."],
                        order  = 1,
                        width  = "double",
                        hidden = function() return not EnsureSelectedScrollArea() end,
                        get    = function()
                            if renameScrollAreaBuffer == "" then
                                return EnsureSelectedScrollArea() or ""
                            end
                            return renameScrollAreaBuffer
                        end,
                        set    = function(_, val)
                            renameScrollAreaBuffer = strtrim(val or "")
                        end,
                    },
                    applyRename = {
                        type     = "execute",
                        name     = L["Apply Rename"],
                        desc     = L["Apply the rename to the selected scroll area."],
                        order    = 2,
                        width    = "normal",
                        hidden   = function() return not EnsureSelectedScrollArea() end,
                        disabled = function()
                            local sel = EnsureSelectedScrollArea()
                            local newName = strtrim(renameScrollAreaBuffer or "")
                            if not sel or newName == "" or newName == sel then return true end
                            return ZSBT.db.profile.scrollAreas[newName] ~= nil
                        end,
                        func     = function()
                            local oldName = EnsureSelectedScrollArea()
                            local newName = strtrim(renameScrollAreaBuffer or "")
                            if not oldName or newName == "" or newName == oldName then return end

                            if ZSBT.db.profile.scrollAreas[newName] then
                                ZSBT.Addon:Print(L["Scroll area '"] .. newName .. L["' already exists."])
                                return
                            end

                            ZSBT.db.profile.scrollAreas[newName] = ZSBT.db.profile.scrollAreas[oldName]
                            ZSBT.db.profile.scrollAreas[oldName] = nil

                            ReplaceScrollAreaRefsInProfile(oldName, newName)

                            selectedScrollArea = newName
                            renameScrollAreaBuffer = ""

                            if ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() and ZSBT.RefreshScrollAreaFrames then
                                ZSBT.RefreshScrollAreaFrames()
                            end

                            LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                            ZSBT.Addon:Print(L["Renamed scroll area: "] .. oldName .. " -> " .. newName)
                        end,
                    },
                },
            },

            -- Line 3: Create New Area (input + explicit Create button)
            rowCreate = {
                type   = "group",
                name   = "",
                inline = true,
                order  = 4,
                args   = {
                    createAreaName = {
                        type  = "input",
                        name  = L["Create New Area"],
                        desc  = L["Type a name and press Enter (or click OK) to create. If blank, nothing will be created."],
                        order = 1,
                        width = "full",
                        get   = function() return createScrollAreaBuffer or "" end,
                        set   = function(_, val)
                            val = strtrim(val or "")
                            createScrollAreaBuffer = val
                            if val == "" then
                                LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                                return
                            end

                            if ZSBT.db.profile.scrollAreas[val] then
                                Addon:Print(L["Scroll area '"] .. val .. L["' already exists."])
                                return
                            end

                            ZSBT.db.profile.scrollAreas[val] = {
                                xOffset   = -450,
                                yOffset   = 250,
                                width     = 200,
                                height    = 300,
                                alignment = "Center",
                                direction = "Up",
                                animation = "Straight",
                                animSpeed = 1.0,
                                font      = {
                                    useGlobal = true,
                                    face      = ZSBT.db.profile.general.font.face,
                                    size      = ZSBT.db.profile.general.font.size,
                                    outline   = ZSBT.db.profile.general.font.outline,
                                    alpha     = ZSBT.db.profile.general.font.alpha,
                                },
                            }

                            selectedScrollArea = val
                            createScrollAreaBuffer = ""
                            Addon:Print(L["Created scroll area: "] .. val)

                            if ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() and ZSBT.RefreshScrollAreaFrames then
                                ZSBT.RefreshScrollAreaFrames()
                            end
                            LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                        end,
                    },
                },
            },

            -- Line 4: Lock / Unlock
            unlockAreas = {
                type  = "execute",
                name  = function()
                    if ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() then
                        return L["Lock Scroll Areas"]
                    end
                    return L["Unlock Scroll Areas"]
                end,
                desc  = L["Show draggable frames on screen for each scroll area. Drag to reposition, then lock to save."],
                order = 5,
                width = "full",
                func  = function()
                    if ZSBT.IsScrollAreasUnlocked and ZSBT.IsScrollAreasUnlocked() then
                        ZSBT.HideScrollAreaFrames()
                        Addon:Print(L["Scroll areas locked."])
                    else
                        ZSBT.ShowScrollAreaFrames()
                    end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },

            ----------------------------------------------------------------
            -- Unlock / Lock Toggle
            ----------------------------------------------------------------
-- Geometry (only visible when an area is selected)
            ----------------------------------------------------------------
            spacerGeometry = {
                type   = "description",
                name   = " ",
                order  = 9.5,
                width  = "full",
                hidden = function() return not selectedScrollArea end,
            },
            headerGeometry = {
                type   = "header",
                name   = function() return editingNp() and L["Nameplate Geometry"] or L["Geometry"] end,
                order  = 10,
                hidden = function() return not selectedScrollArea end,
            },
            anchorMode = {
                type   = "select",
                name   = L["Anchor"],
                desc   = L["Where this scroll area sits. Screen: fixed offsets from display center. Target nameplate: every hit lands on the nameplate of the unit that took it (unresolvable hits use your target's plate), and falls back to Screen when no plate exists. Unlock the scroll areas and toggle the on-screen Nameplate Editor to lay out the plate stream."],
                order  = 10.5,
                -- Target nameplate is only offered to areas that receive
                -- outgoing events (an area already set to it keeps the
                -- entry so it can be switched back).
                values = function()
                    local v = { screen = L["Screen (fixed position)"] }
                    local area = selectedScrollArea and ZSBT.db.profile.scrollAreas[selectedScrollArea]
                    if (ZSBT.AreaReceivesOutgoing and ZSBT.AreaReceivesOutgoing(selectedScrollArea))
                        or (area and ZSBT.IsNpAnchored and ZSBT.IsNpAnchored(area)) then
                        v.hits = L["Target nameplate"]
                    end
                    return v
                end,
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = ZSBT.db.profile.scrollAreas[selectedScrollArea]
                    return (area and ZSBT.IsNpAnchored and ZSBT.IsNpAnchored(area)) and "hits" or "screen"
                end,
                set    = function(_, val)
                    local area = ZSBT.db.profile.scrollAreas[selectedScrollArea]
                    if area then
                        area.anchorMode = val
                        if ZSBT.UpdateScrollAreaFrames then
                            ZSBT.UpdateScrollAreaFrames()
                        end
                    end
                end,
            },
            settingsFor = {
                type   = "select",
                name   = L["Settings For"],
                desc   = L["A nameplate-anchored area has two independent setting sets. Nameplate: geometry, font and animation used when text is drawn on a nameplate. Screen: the fixed screen stream used when no nameplate exists. Changing one never affects the other."],
                order  = 10.52,
                values = {
                    nameplate = L["Nameplate"],
                    screen    = L["Screen (fallback)"],
                },
                hidden = function() return not npModeActive() end,
                get    = function() return npEditCtx end,
                set    = function(_, val)
                    npEditCtx = val
                    -- The selected-area glow follows the edited view —
                    -- flipping this moves it between the screen frame and
                    -- the nameplate box.
                    if ZSBT.UpdateSelectedAreaVisual then
                        ZSBT.UpdateSelectedAreaVisual()
                    end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            headerNameplate = {
                type   = "header",
                name   = L["Nameplate Attachment"],
                order  = 10.55,
                hidden = function() return not editingNp() end,
            },
            npMatchWidth = {
                type   = "toggle",
                name   = L["Match Nameplate Width"],
                desc   = L["Box width tracks the nameplate's width so text stacks in a tight column over the unit. Uncheck to set a fixed width with the Width slider."],
                order  = 10.7,
                hidden = function() return not editingNp() end,
                get    = function()
                    local area = npArea()
                    return not area or area.npMatchWidth ~= false
                end,
                set    = function(_, val)
                    local area = npArea()
                    if area then
                        area.npMatchWidth = val and true or false
                        if ZSBT.UpdateScrollAreaFrames then
                            ZSBT.UpdateScrollAreaFrames()
                        end
                    end
                end,
            },
            xOffset = {
                type   = "range",
                name   = L["X Offset"],
                desc   = function()
                    if editingNp() then
                        return L["Horizontal shift from the attach point (px)."]
                    end
                    return L["Horizontal position relative to screen center."]
                end,
                order  = 11,
                min    = ZSBT.SCROLL_OFFSET_MIN,
                max    = ZSBT.SCROLL_OFFSET_MAX,
                step   = 1,
                bigStep = 5,
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    return area and area.xOffset or 0
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then
                        area.xOffset = val
                        -- Update visualization frame in real-time
                        if ZSBT.UpdateScrollAreaFrames then
                            ZSBT.UpdateScrollAreaFrames()
                        end
                    end
                end,
            },
            yOffset = {
                type   = "range",
                name   = L["Y Offset"],
                desc   = function()
                    if editingNp() then
                        return L["Gap from the attach edge (px) — positive pushes the box away from the plate."]
                    end
                    return L["Vertical position relative to screen center."]
                end,
                order  = 12,
                min    = ZSBT.SCROLL_OFFSET_MIN,
                max    = ZSBT.SCROLL_OFFSET_MAX,
                step   = 1,
                bigStep = 5,
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    return area and area.yOffset or 0
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then
                        area.yOffset = val
                        -- Update visualization frame in real-time
                        if ZSBT.UpdateScrollAreaFrames then
                            ZSBT.UpdateScrollAreaFrames()
                        end
                    end
                end,
            },
            areaWidth = {
                type   = "range",
                name   = L["Width"],
                desc   = function()
                    if editingNp() then
                        return L["Width of the scroll area in pixels. Only applies when Match Nameplate Width is off."]
                    end
                    return L["Width of the scroll area in pixels."]
                end,
                order  = 13,
                min    = ZSBT.SCROLL_WIDTH_MIN,
                max    = ZSBT.SCROLL_WIDTH_MAX,
                step   = 10,
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    return area and area.width or 200
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then
                        area.width = val
                        -- Update visualization frame in real-time
                        if ZSBT.UpdateScrollAreaFrames then
                            ZSBT.UpdateScrollAreaFrames()
                        end
                    end
                end,
            },
            areaHeight = {
                type   = "range",
                name   = L["Height"],
                desc   = L["Height of the scroll area in pixels."],
                order  = 14,
                min    = 30,
                max    = ZSBT.SCROLL_HEIGHT_MAX,
                step   = 10,
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    return area and area.height or 300
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then
                        area.height = val
                        -- Update visualization frame in real-time
                        if ZSBT.UpdateScrollAreaFrames then
                            ZSBT.UpdateScrollAreaFrames()
                        end
                    end
                end,
            },

            ----------------------------------------------------------------
            -- Font Override (per selected area)
            ----------------------------------------------------------------
            headerAreaFont = {
                type   = "header",
                name   = function() return editingNp() and L["Nameplate Font Override"] or L["Font Override"] end,
                order  = 15,
                hidden = function() return not selectedScrollArea end,
            },
            areaFontUseGlobal = {
                type   = "toggle",
                name   = L["Use Global Font"],
                desc   = L["When enabled, this scroll area uses the Master Font from the General tab."],
                order  = 16,
                width  = "full",
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    local f = area and area.font
                    if not f then return true end
                    return f.useGlobal ~= false
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.font = area.font or {
                        useGlobal = true,
                        face      = ZSBT.db.profile.general.font.face,
                        size      = ZSBT.db.profile.general.font.size,
                        outline   = ZSBT.db.profile.general.font.outline,
                        alpha     = ZSBT.db.profile.general.font.alpha,
                    }
                    area.font.useGlobal = val and true or false
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            areaFontFace = {
                type   = "select",
                name   = L["Font Face"],
                desc   = L["Font used for this scroll area when Use Global Font is disabled."],
                order  = 17,
                values = function() return ZSBT.BuildFontDropdown() end,
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or not area.font or area.font.useGlobal ~= false
                end,
                get    = function()
                    local area = editArea()
                    return area and area.font and area.font.face or ZSBT.db.profile.general.font.face
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.font = area.font or { useGlobal = false }
                    area.font.face = val
                end,
            },
            areaFontSize = {
                type   = "range",
                name   = L["Font Size"],
                desc   = L["Font size for this scroll area when Use Global Font is disabled."],
                order  = 18,
                min    = ZSBT.FONT_SIZE_MIN,
                max    = ZSBT.FONT_SIZE_MAX,
                step   = 1,
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or not area.font or area.font.useGlobal ~= false
                end,
                get    = function()
                    local area = editArea()
                    return area and area.font and area.font.size or ZSBT.db.profile.general.font.size
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.font = area.font or { useGlobal = false }
                    area.font.size = val
                end,
            },
            areaFontOutline = {
                type   = "select",
                name   = L["Outline Style"],
                desc   = L["Outline style for this scroll area when Use Global Font is disabled."],
                order  = 19,
                values = ZSBT.ValuesFromKeys(ZSBT.OUTLINE_STYLES),
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or not area.font or area.font.useGlobal ~= false
                end,
                get    = function()
                    local area = editArea()
                    return area and area.font and area.font.outline or ZSBT.db.profile.general.font.outline
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.font = area.font or { useGlobal = false }
                    area.font.outline = val
                end,
            },
            areaFontAlpha = {
                type      = "range",
                name      = L["Text Opacity"],
                desc      = L["Text opacity for this scroll area when Use Global Font is disabled."],
                order     = 20,
                min       = ZSBT.ALPHA_MIN,
                max       = ZSBT.ALPHA_MAX,
                step      = 0.05,
                isPercent = true,
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or not area.font or area.font.useGlobal ~= false
                end,
                get    = function()
                    local area = editArea()
                    return area and area.font and area.font.alpha or ZSBT.db.profile.general.font.alpha
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.font = area.font or { useGlobal = false }
                    area.font.alpha = val
                end,
            },

            ----------------------------------------------------------------
            -- Layout & Animation
            ----------------------------------------------------------------
            spacerLayout = {
                type   = "description",
                name   = " ",
                order  = 20.5,
                width  = "full",
                hidden = function() return not selectedScrollArea end,
            },
            headerLayout = {
                type   = "header",
                name   = function() return editingNp() and L["Nameplate Layout & Animation"] or L["Layout & Animation"] end,
                order  = 21,
                hidden = function() return not selectedScrollArea end,
            },
            alignment = {
                type   = "select",
                name   = L["Text Alignment"],
                desc   = L["Horizontal text alignment within the scroll area."],
                order  = 22,
                values = ZSBT.ValuesFromKeys(ZSBT.TEXT_ALIGNMENTS),
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    return area and area.alignment or "Center"
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then area.alignment = val end
                end,
            },
            direction = {
                type   = "select",
                name   = L["Scroll Direction"],
                desc   = L["Direction text scrolls."],
                order  = 23,
                values = ZSBT.ValuesFromKeys(ZSBT.SCROLL_DIRECTIONS),
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    return area and area.direction or "Up"
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then area.direction = val end
                end,
            },
            animation = {
                type   = "select",
                name   = L["Animation Style"],
                desc   = L["How text moves through the scroll area."],
                order  = 24,
                values = ZSBT.ValuesFromKeys(ZSBT.ANIMATION_STYLES),
                hidden = function() return not selectedScrollArea end,
                get    = function()
                    local area = editArea()
                    if not area then return "Straight" end
                    -- Backward-compat migration: fold Parabola Left/Right into Parabola + side
                    if area.animation == "Parabola Left" or area.animation == "parabola_left" then
                        area.animation = "Parabola"
                        area.parabolaSide = "Left"
                    elseif area.animation == "Parabola Right" or area.animation == "parabola_right" then
                        area.animation = "Parabola"
                        area.parabolaSide = "Right"
                    elseif area.animation == "Fireworks Bottom" or area.animation == "fireworks_bottom" then
                        area.animation = "Fireworks"
                        area.fireworksOrigin = "Bottom"
                    elseif area.animation == "Fireworks Top" or area.animation == "fireworks_top" then
                        area.animation = "Fireworks"
                        area.fireworksOrigin = "Top"
                    elseif area.animation == "Fireworks Left" or area.animation == "fireworks_left" then
                        area.animation = "Fireworks"
                        area.fireworksOrigin = "Left"
                    elseif area.animation == "Fireworks Right" or area.animation == "fireworks_right" then
                        area.animation = "Fireworks"
                        area.fireworksOrigin = "Right"
                    elseif area.animation == "Waterfall Down" or area.animation == "waterfall_down" then
                        area.animation = "Waterfall"
                        area.direction = "Down"
                        if not area.waterfallStyle then area.waterfallStyle = "Smooth" end
                    elseif area.animation == "Waterfall Up" or area.animation == "waterfall_up" then
                        area.animation = "Waterfall"
                        area.direction = "Up"
                        if not area.waterfallStyle then area.waterfallStyle = "Smooth" end
                    end
                    return area.animation or "Straight"
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then area.animation = val end
                    -- Force AceConfig to re-evaluate hidden states (animSpeed depends on this)
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            waterfallStyle = {
                type   = "select",
                name   = L["Waterfall Style"],
                desc   = L["Add wave/ripple character to the waterfall movement."],
                order  = 24.7,
                values = {
                    Smooth = "Smooth",
                    Wavy = "Wavy",
                    Ripple = "Ripple",
                    Turbulent = "Turbulent",
                },
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or area.animation ~= "Waterfall"
                end,
                get    = function()
                    local area = editArea()
                    return (area and area.waterfallStyle) or "Smooth"
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.waterfallStyle = val
                end,
            },
            fireworksOrigin = {
                type   = "select",
                name   = L["Fireworks Origin"],
                desc   = L["Where the fireworks burst originates from."],
                order  = 24.6,
                values = { Bottom = "Bottom", Top = "Top", Left = "Left", Right = "Right" },
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or area.animation ~= "Fireworks"
                end,
                get    = function()
                    local area = editArea()
                    return (area and area.fireworksOrigin) or "Bottom"
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.fireworksOrigin = val
                end,
            },
            parabolaSide = {
                type   = "select",
                name   = L["Parabola Side"],
                desc   = L["Which side the parabola arcs toward (C vs backwards-C)."],
                order  = 24.5,
                values = { Left = "Left", Right = "Right" },
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or area.animation ~= "Parabola"
                end,
                get    = function()
                    local area = editArea()
                    return (area and area.parabolaSide) or "Left"
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.parabolaSide = val
                end,
            },
            parabolaIntensity = {
                type   = "range",
                name   = L["Parabola Intensity"],
                desc   = L["How wide the parabola arc is (1.0 = default)."],
                order  = 24.55,
                width  = "full",
                min    = 0.25,
                max    = 2.5,
                step   = 0.05,
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    return not area or area.animation ~= "Parabola"
                end,
                get    = function()
                    local area = editArea()
                    local v = area and area.parabolaIntensity
                    if type(v) ~= "number" or v <= 0 then return 1.0 end
                    return v
                end,
                set    = function(_, val)
                    local area = editArea()
                    if not area then return end
                    area.parabolaIntensity = val
                end,
            },
            animSpeed = {
                type   = "range",
                name   = L["Animation Speed"],
                desc   = L["Duration in seconds for text animation (1.0 = normal)."],
                order  = 25,
                width  = "full",
                min    = 0.5,
                max    = 3.0,
                step   = 0.1,
                -- Hidden when no area selected, or when animation style is Static
                hidden = function()
                    if not selectedScrollArea then return true end
                    local area = editArea()
                    if area and area.animation == "Static" then return true end
                    return false
                end,
                get    = function()
                    local area = editArea()
                    return area and area.animSpeed or 1.0
                end,
                set    = function(_, val)
                    local area = editArea()
                    if area then area.animSpeed = val end
                end,
            },
            selectedAreaLabel = {
                type   = "description",
                name   = function()
                    if not selectedScrollArea then return "" end
                    return "|cFF888888Selected:|r " .. selectedScrollArea
                end,
                order  = 28,
                width  = "full",
                fontSize = "medium",
                hidden = function() return not selectedScrollArea end,
            },
        },
    }
end

------------------------------------------------------------------------
-- TAB 3: INCOMING
-- Incoming damage and healing configuration.
------------------------------------------------------------------------
------------------------------------------------------------------------
-- Config harvest: Incoming/Outgoing/Pets builders move their args into
-- ZSBT._critBuckets / ZSBT._combatBuckets / ZSBT._diagArgs so the Crits
-- and Combat Text pages can present them as category buckets, and the
-- Debug window can host the probe controls. Arg get/set closures keep
-- their builder-locals as upvalues, so moved args behave identically.
-- header* keys are dropped — bucket group names replace them.
------------------------------------------------------------------------
ZSBT._critBuckets = ZSBT._critBuckets or {}
ZSBT._combatBuckets = ZSBT._combatBuckets or {}
ZSBT._diagArgs = ZSBT._diagArgs or { incoming = {}, outgoing = {} }

-- Non-crit combat args -> bucket key spec, per direction.
local COMBAT_BUCKET_KEYS = {
	incoming = {
		damage = {
			damageEnabled=1, damageScrollArea=1, damageShowFlags=1,
			damageMinThreshold=1, thresholdTip=1,
			useSchoolColors=1, customDamageColor=1,
			showSpellIcons=1, showSpellIconsResolved=1, showSpellIconsFallback=1,
			iconSide=1,
		},
		heal = {
			healingEnabled=1, healingScrollArea=1, healingShowHoTs=1,
			healingShowHealerNames=1, healingMinThreshold=1,
			customHealingColor=1,
		},
		miss = { damageShowMisses=1 },
	},
	outgoing = {
		damage = {
			damageEnabled=1, showSpellNames=1, showSpellIcons=1, showEmpowerIcons=1, iconSide=1,
			useSchoolColors=1, customDamageColor=1, damageScrollArea=1,
			showTargets=1, autoAttackMode=1,
			linePairDelay=1,
			damageMinThreshold=1, thresholdTip=1,
		},
		heal = {
			healingEnabled=1, healingScrollArea=1,
			healingMinThreshold=1, customHealingColor=1,
		},
		miss = { damageShowMisses=1 },
	},
}

-- Canonical option order inside each Combat Text bucket:
-- enable -> scroll area -> display toggles -> threshold ->
-- colors -> misc. Applied at bucket build time; unmapped args keep
-- their harvested order and sort after the ranked ones.
ZSBT._BUCKET_ORDER = {
	incomingDamage = {
		"damageEnabled", "damageScrollArea", "damageShowFlags",
		"showSpellIcons", "showSpellIconsResolved", "showSpellIconsFallback", "iconSide",
		"damageMinThreshold", "thresholdTip",
		"useSchoolColors", "customDamageColor",
	},
	incomingHealing = {
		"healingEnabled", "healingScrollArea", "healingShowHoTs",
		"healingShowHealerNames", "healingMinThreshold",
		"customHealingColor",
	},
	incomingMisses = {
		"damageShowMisses", "missScrollArea", "missColor", "missIconSide",
		"missGroup_DODGE", "missGroup_MISS", "missGroup_PARRY", "missGroup_BLOCK",
		"missGroup_RESIST", "missGroup_ABSORB", "missGroup_EVADE",
		"missGroup_IMMUNE", "missGroup_REFLECT", "missGroup_DEFLECT",
	},
	outgoingDamage = {
		"damageEnabled", "damageScrollArea",
		"showSpellNames", "showSpellIcons", "showEmpowerIcons", "iconSide",
		"showTargets", "autoAttackMode",
		"linePairDelay",
		"damageMinThreshold", "thresholdTip",
		"useSchoolColors", "customDamageColor",
	},
	outgoingHealing = {
		"healingEnabled", "healingScrollArea",
		"healingMinThreshold", "customHealingColor",
	},
	outgoingMisses = {
		"damageShowMisses", "missScrollArea", "missColor", "missIconSide",
		"missGroup_DODGE", "missGroup_MISS", "missGroup_PARRY", "missGroup_BLOCK",
		"missGroup_RESIST", "missGroup_ABSORB", "missGroup_EVADE",
		"missGroup_IMMUNE", "missGroup_REFLECT", "missGroup_DEFLECT",
	},
	petIncomingDamage = {
		"showIncomingDamage", "incomingDamageScrollArea",
		"incomingDamageMinThreshold",
		"incomingDamageColor", "incomingDamageCritColor",
		"spacer1", "instanceWarning",
	},
	petHealing = {
		"showHealing", "healScrollArea", "healMinThreshold",
		"incomingHealColor", "incomingHealCritColor",
	},
	petOutgoingDamage = {
		"enabled", "scrollArea", "casterMode", "aggregation",
		"minThreshold", "showSpellIcons", "mergeWindowSec", "showCount",
		"outgoingDamageColor",
	},
}

function ZSBT._orderBucket(args, rank)
	if type(args) ~= "table" or type(rank) ~= "table" then return end
	for i, k in ipairs(rank) do
		local v = args[k]
		if type(v) == "table" then v.order = i * 10 end
	end
end

-- Pet crit args live on the Crits page (Outgoing Pet Crits), not the pet
-- combat buckets. Whitelist so pet incoming/heal crit colors stay put.
local PET_CRIT_KEYS = {
	petCritDamageEnabled=1, petCritDamageScrollArea=1,
	petCritDamageSticky=1, petCritDamageStickyJiggle=1,
	petCritDamageFontEnabled=1, petCritDamageFontFace=1,
	petCritDamageFontSize=1, petCritDamageUseScale=1,
	petCritDamageAnim=1, petCritDamageFontOutline=1, petCritDamageFontScale=1,
	petCritImpactFxHeader=1, petCritDamageImpactFx=1, petCritDamageImpactFxStyle=1,
	petCritDamageImpactFxScale=1, petCritDamageImpactFxDur=1, petCritDamageImpactFxAlpha=1,
	petCritDamageShockwaveIntensity=1, petCritDamageIgniteIntensity=1,
	petCritDamageChromaticIntensity=1, petCritDamageStompIntensity=1,
	petCritDamageScreenPunchIntensity=1, petCritDamageShatterIntensity=1,
	petCritDamageAfterimageIntensity=1, petCritDamageRumbleIntensity=1,
	petCritDamageColor=1,
	petCritDamageSchoolColors=1,
	petCritDamageScreenShake=1, petCritDamageScreenShakeAmp=1, petCritDamageScreenShakeDur=1,
	petCritDamageScreenShakeStyle=1,
}
local PET_CRIT_IN_KEYS = {
	petCritIncomingEnabled=1, petCritIncomingScrollArea=1,
	petCritIncomingSticky=1, petCritIncomingStickyJiggle=1,
	petCritIncomingFontEnabled=1, petCritIncomingFontFace=1,
	petCritIncomingFontSize=1, petCritIncomingUseScale=1,
	petCritIncomingAnim=1, petCritIncomingFontOutline=1, petCritIncomingFontScale=1,
	petCritIncomingImpactFxHeader=1, petCritIncomingImpactFx=1, petCritIncomingImpactFxStyle=1,
	petCritIncomingImpactFxScale=1, petCritIncomingImpactFxDur=1, petCritIncomingImpactFxAlpha=1,
	petCritIncomingShockwaveIntensity=1, petCritIncomingIgniteIntensity=1,
	petCritIncomingChromaticIntensity=1, petCritIncomingStompIntensity=1,
	petCritIncomingScreenPunchIntensity=1, petCritIncomingShatterIntensity=1,
	petCritIncomingAfterimageIntensity=1, petCritIncomingRumbleIntensity=1,
	petCritIncomingColor=1,
	petCritIncomingSchoolColors=1,
	petCritIncomingScreenShake=1, petCritIncomingScreenShakeAmp=1, petCritIncomingScreenShakeDur=1,
	petCritIncomingScreenShakeStyle=1,
}
local PET_BUCKET_KEYS = {
	outgoing = {
		enabled=1, casterMode=1, scrollArea=1, aggregation=1, minThreshold=1,
		showSpellIcons=1,
		outgoingDamageColor=1, mergeWindowSec=1,
		showCount=1,
	},
	healing = {
		showHealing=1, healScrollArea=1, healMinThreshold=1,
		incomingHealColor=1, incomingHealCritColor=1,
	},
	incoming = {
		showIncomingDamage=1, incomingDamageScrollArea=1,
		incomingDamageMinThreshold=1, incomingDamageColor=1,
		incomingDamageCritColor=1, spacer1=1, instanceWarning=1,
	},
}

------------------------------------------------------------------------
-- General page regroup: flat section args are distributed into tree
-- child groups (System / Master Font / Numbers) at build time. Keys not
-- listed stay on the General node itself (intro, brand header, media).
------------------------------------------------------------------------
local GENERAL_GROUP_KEYS = {
	system = {
		enabled=1, combatOnly=1, hideBlizzardFCT=1, hideBlizzardFCTOutgoing=1,
		hideBlizzardFCTIncomingDamage=1, hideBlizzardFCTIncomingHealing=1,
		hideBlizzardFCTReactives=1, hideBlizzardFCTXPRepHonor=1,
		hideBlizzardFCTResourceGains=1, hideBlizzardFCTPet=1,
		restoreBlizzardFCTNow=1,
		quickControlBarEnabled=1, quickControlBarResetPos=1, minimapHide=1,
		resetDefaults=1, reloadUI=1,
		headerUI=1, headerQuickActions=1,
		critInlineHeader=1, forceCritsInline=1, forceCritsInlineHelp=1,
		critsRidePath=1,
		inlineCritHeader=1, inlineCritHelp=1, inlineCritScale=1,
		inlineCritDurationMult=1, inlineCritFx=1, inlineCritFxIntensity=1,
		inlineCritFontFace=1, inlineCritFontOutline=1, inlineCritUseScale=1,
		inlineCritFontSize=1,
	},
	masterFont = {
		fontFace=1, fontSize=1, fontOutline=1, fontAlpha=1,
		headerCritFont=1, critFontFace=1, critFontSize=1, critUseScale=1,
		critAnim=1,
		critFontOutline=1, critFontScale=1,
		critShockwaveIntensity=1, critIgniteIntensity=1,
		critChromaticIntensity=1, critStompIntensity=1,
		critScreenPunchIntensity=1, critShatterIntensity=1,
		critAfterimageIntensity=1, critRumbleIntensity=1,
	},
	numbers = { numbersHelp=1, numberFormat=1 },
	outgoing = {
		outgoingOwnershipHelp=1, deadFeedMode=1, deadFeedModeReset=1,
		provenNoLine=1, namePetMelee=1, showDotsOnOtherEnemies=1,
		alwaysReselectFilter=1,
	},
}
local GENERAL_DROP_KEYS = {
	headerMaster=1, headerFont=1, headerNumbers=1,
	headerOutgoingOwnership=1,
	brandHeader=1, brandSpacer=1,
}

-- Logical ordering inside the new tree children: core toggles first,
-- then Blizzard FCT suppression, inline crits, UI, quick actions.
local GENERAL_ORDER = {
	enabled = 1, combatOnly = 2,
	hideBlizzardFCT = 10,
	hideBlizzardFCTOutgoing = 11, hideBlizzardFCTIncomingDamage = 12,
	hideBlizzardFCTIncomingHealing = 13, hideBlizzardFCTReactives = 14,
	hideBlizzardFCTXPRepHonor = 15, hideBlizzardFCTResourceGains = 16,
	hideBlizzardFCTPet = 17, restoreBlizzardFCTNow = 18,
	critInlineHeader = 20, forceCritsInline = 21, forceCritsInlineHelp = 22,
	critsRidePath = 22.5,
	inlineCritHeader = 23, inlineCritHelp = 24, inlineCritScale = 25,
	inlineCritDurationMult = 26, inlineCritFx = 27, inlineCritFxIntensity = 28,
	inlineCritFontFace = 29, inlineCritFontOutline = 30, inlineCritUseScale = 31,
	inlineCritFontSize = 32,
	headerUI = 40, quickControlBarEnabled = 41, quickControlBarResetPos = 42,
	minimapHide = 43,
	headerQuickActions = 50, resetDefaults = 51, reloadUI = 52,
	fontFace = 10, fontSize = 11, fontOutline = 12, fontAlpha = 13,
	headerCritFont = 20, critFontFace = 21, critFontSize = 22, critUseScale = 23,
	critAnim = 24,
	critFontOutline = 25, critFontScale = 26,
	critShockwaveIntensity = 30, critIgniteIntensity = 31,
	critChromaticIntensity = 32, critStompIntensity = 33,
	critScreenPunchIntensity = 34, critShatterIntensity = 35,
	critAfterimageIntensity = 36, critRumbleIntensity = 37,
	numbersHelp = 1, numberFormat = 2,
	outgoingOwnershipHelp = 1, deadFeedMode = 2, deadFeedModeReset = 2.5,
	provenNoLine = 3, namePetMelee = 4, showDotsOnOtherEnemies = 5,
	alwaysReselectFilter = 6,
}

function ZSBT._groupGeneralArgs(args)
	local groups = { system = {}, masterFont = {}, numbers = {}, outgoing = {} }
	for key, val in pairs(args) do
		local g = GENERAL_GROUP_KEYS.system[key] and "system"
			or GENERAL_GROUP_KEYS.masterFont[key] and "masterFont"
			or GENERAL_GROUP_KEYS.numbers[key] and "numbers"
			or GENERAL_GROUP_KEYS.outgoing[key] and "outgoing" or nil
		if g then
			if type(val) == "table" and GENERAL_ORDER[key] then
				val.order = GENERAL_ORDER[key]
			end
			groups[g][key] = val
			args[key] = nil
		elseif GENERAL_DROP_KEYS[key] then
			args[key] = nil
		end
	end
	-- Section header inside System for the FCT suppression cluster.
	groups.system._hdrFCT = {
		type = "header", name = L["Blizzard Combat Text"], order = 5,
	}
	args.system = { type = "group", name = L["|cFFFFD100System|r"], order = 10, args = groups.system }
	args.masterFont = { type = "group", name = L["|cFFFFD100Master Font|r"], order = 20, args = groups.masterFont }
	args.numbers = { type = "group", name = L["|cFFFFD100Numbers|r"], order = 30, args = groups.numbers }
	args.outgoing = { type = "group", name = L["|cFFFFD100Outgoing Accuracy|r"], order = 35, args = groups.outgoing }
	if type(args.media) == "table" then args.media.order = 40 end
	return args
end

function ZSBT._harvestDirectionArgs(direction, args)
	ZSBT._critBuckets[direction] = {}
	ZSBT._combatBuckets[direction] = {}
	ZSBT._diagArgs[direction] = {}
	local critB = ZSBT._critBuckets[direction]
	local buckets = ZSBT._combatBuckets[direction]
	local diag = ZSBT._diagArgs[direction]
	local spec = COMBAT_BUCKET_KEYS[direction] or {}
	local pfx = (direction == "incoming") and "in" or "out"
	local strip = ZSBT._shellMode == true
	for key, val in pairs(args) do
		local lk = key:lower()
		if lk:sub(1, 6) == "header" then
			if strip then args[key] = nil end
		elseif lk:find("crit", 1, true) and not lk:find("headercritssplit", 1, true) then
			local kind = lk:find("heal", 1, true) and "heal" or "damage"
			local b = critB[kind]
			if not b then b = {}; critB[kind] = b end
			b[key] = val
			if strip then args[key] = nil end
		elseif lk:sub(1, 5) == "probe" then
			diag[pfx .. key:sub(1, 1):upper() .. key:sub(2)] = val
			if strip then args[key] = nil end
		else
			local kind = (spec.damage and spec.damage[key]) and "damage"
				or (spec.heal and spec.heal[key]) and "heal"
				or (spec.miss and spec.miss[key]) and "miss" or nil
			if kind then
				local b = buckets[kind]
				if not b then b = {}; buckets[kind] = b end
				b[key] = val
				if strip then args[key] = nil end
			end
		end
	end
	return args
end

function ZSBT._harvestPetArgs(args)
	ZSBT._combatBuckets.pets = {}
	ZSBT._critBuckets.pets = { damage = {}, incoming = {} }
	local buckets = ZSBT._combatBuckets.pets
	local strip = ZSBT._shellMode == true
	for key, val in pairs(args) do
		local lk = key:lower()
		if lk:sub(1, 6) == "header" then
			if strip then args[key] = nil end
		elseif PET_CRIT_IN_KEYS[key] then
			ZSBT._critBuckets.pets.incoming[key] = val
			if strip then args[key] = nil end
		elseif PET_CRIT_KEYS[key] then
			ZSBT._critBuckets.pets.damage[key] = val
			if strip then args[key] = nil end
		else
			local kind = PET_BUCKET_KEYS.outgoing[key] and "outgoing"
				or PET_BUCKET_KEYS.healing[key] and "healing"
				or PET_BUCKET_KEYS.incoming[key] and "incoming" or nil
			if kind then
				local b = buckets[kind]
				if not b then b = {}; buckets[kind] = b end
				b[key] = val
				if strip then args[key] = nil end
			end
		end
	end
	return args
end

function ZSBT._BucketGroup(label, bucket, order)
	return {
		type = "group",
		name = label,
		order = order,
		childGroups = "tree",
		args = (type(bucket) == "table") and bucket or {},
	}
end

-- Crit buckets render their flat args as three bordered inline groups —
-- Font Settings / Crit Animation / Play a Sound — partitioned by order
-- range (font <20, animation 20-49, sound 50+). Pet has no sound args,
-- so its third section simply never materializes.
local CRIT_SECTIONS = {
	{ key = "critSectionFont",  name = "|cFFFFD100" .. L["Font Settings"] .. "|r",  order = 5  },
	{ key = "critSectionAnim",  name = "|cFFFFD100" .. L["Crit Animation"] .. "|r", order = 20 },
	{ key = "critSectionSound", name = "|cFFFFD100" .. L["Play a Sound"] .. "|r",   order = 50 },
}
function ZSBT._CritBucketGroup(label, bucket, order)
	local args = {}
	if type(bucket) == "table" then
		local dst = { {}, {}, {} }
		for k, v in pairs(bucket) do
			local o = (type(v) == "table" and tonumber(v.order)) or 0
			local i = (o < 20) and 1 or (o < 50) and 2 or 3
			dst[i][k] = v
		end
		for i, s in ipairs(CRIT_SECTIONS) do
			if next(dst[i]) then
				args[s.key] = { type = "group", name = s.name, order = s.order,
					inline = true, args = dst[i] }
			end
		end
	end
	return {
		type = "group",
		name = label,
		order = order,
		childGroups = "tree",
		args = args,
	}
end

------------------------------------------------------------------------
-- Misses buckets: the harvested "Show Misses / Avoids"
-- toggle plus dedicated scroll-area, color, and per-subtype hide args
-- bound to profile.<dir>.misses. Shell-only — never enters legacy UI.
------------------------------------------------------------------------
local MISS_HIDDEN_TYPES = { "DODGE", "MISS", "PARRY", "BLOCK", "RESIST",
	"ABSORB", "EVADE", "IMMUNE", "REFLECT", "DEFLECT" }
local MISS_TYPE_LABELS = {
	DODGE = "Dodge", MISS = "Miss", PARRY = "Parry", BLOCK = "Block",
	RESIST = "Resist", ABSORB = "Absorb", EVADE = "Evade",
	IMMUNE = "Immune", REFLECT = "Reflect", DEFLECT = "Deflect",
}

function ZSBT._MissBucketExtras(direction)
	local prof = (direction == "incoming") and "incoming" or "outgoing"
	local defArea = (direction == "incoming") and "Incoming" or "Outgoing"
	local args = {
		missScrollArea = {
			type   = "select",
			name   = L["Scroll Area"],
			desc   = L["Which scroll area displays misses and avoids."],
			order  = 5,
			values = function() return ZSBT.GetScrollAreaNames() end,
			get    = function()
				local p = ZSBT.db.profile[prof]
				local m = p and p.misses
				local d = p and p.damage
				return (m and m.scrollArea) or (d and d.scrollArea) or defArea
			end,
			set    = function(_, val)
				local p = ZSBT.db.profile[prof]
				p.misses = p.misses or {}
				p.misses.scrollArea = val
			end,
		},
		missColor = {
			type  = "color",
			name  = L["Miss Color"],
			desc  = L["Color for miss and avoid text."],
			order = 6,
			get   = function()
				local p = ZSBT.db.profile[prof]
				local c = p and p.misses and p.misses.color
					or { r = 0.70, g = 0.70, b = 0.70 }
				return c.r, c.g, c.b
			end,
			set   = function(_, r, g, b)
				local p = ZSBT.db.profile[prof]
				p.misses = p.misses or {}
				p.misses.color = { r = r, g = g, b = b }
			end,
		},
		missIconSide = {
			type   = "select",
			name   = L["Icon Position"],
			desc   = L["Show the spell icon to the left or right of the text."],
			width  = "half",
			order  = 6.5,
			values = { left = L["Left"], right = L["Right"] },
			get    = function()
				local p = ZSBT.db.profile[prof]
				return (p and p.misses and p.misses.iconSide)
					or (p and p.iconSide) or "left"
			end,
			set    = function(_, val)
				local p = ZSBT.db.profile[prof]
				p.misses = p.misses or {}
				p.misses.iconSide = val
			end,
		},
	}
	local function missesOff()
		local p = ZSBT.db.profile[prof]
		return not (p and p.damage and p.damage.showMisses ~= false)
	end
	local function typeShown(sub)
		local p = ZSBT.db.profile[prof]
		local h = p and p.misses and p.misses.hidden
		return not (type(h) == "table" and h[sub] == true)
	end
	for i, sub in ipairs(MISS_HIDDEN_TYPES) do
		-- Each type gets a bordered section. Its toggle inverts the stored
		-- misses.hidden flag: ON = displayed (default), OFF = hidden. The
		-- Icon/Sound controls only exist inside a shown type's section.
		args["missGroup_" .. sub] = {
			type   = "group",
			inline = true,
			name   = L[MISS_TYPE_LABELS[sub]],
			order  = 10 + i * 10,
			hidden = missesOff,
			args   = {
				show = {
					type  = "toggle",
					name  = L["Show"] .. " " .. L[MISS_TYPE_LABELS[sub]],
					desc  = L["Display this type of miss or avoid."],
					width = "normal",
					order = 1,
					get   = function() return typeShown(sub) end,
					set   = function(_, val)
						local p = ZSBT.db.profile[prof]
						p.misses = p.misses or {}
						p.misses.hidden = type(p.misses.hidden) == "table"
							and p.misses.hidden or {}
						if val then p.misses.hidden[sub] = nil
						else p.misses.hidden[sub] = true end
					end,
				},
				icon = {
					type   = "toggle",
					name   = L["Icon"],
					desc   = L["Show an icon with this miss type — the spell's icon when known, otherwise a type marker."],
					width  = "half",
					order  = 2,
					hidden = function() return not typeShown(sub) end,
					get    = function()
						local p = ZSBT.db.profile[prof]
						local ic = p and p.misses and p.misses.icon
						return type(ic) == "table" and ic[sub] == true
					end,
					set    = function(_, val)
						local p = ZSBT.db.profile[prof]
						p.misses = p.misses or {}
						p.misses.icon = type(p.misses.icon) == "table"
							and p.misses.icon or {}
						if val then p.misses.icon[sub] = true
						else p.misses.icon[sub] = nil end
					end,
				},
				sound = {
					type   = "toggle",
					name   = L["Sound"],
					desc   = L["Play a sound when this miss type shows."],
					width  = "half",
					order  = 3,
					hidden = function() return not typeShown(sub) end,
					get    = function()
						local p = ZSBT.db.profile[prof]
						local s = p and p.misses and p.misses.sound
						return type(s) == "table" and s[sub] == true
					end,
					set    = function(_, val)
						local p = ZSBT.db.profile[prof]
						p.misses = p.misses or {}
						p.misses.sound = type(p.misses.sound) == "table"
							and p.misses.sound or {}
						if val then p.misses.sound[sub] = true
						else p.misses.sound[sub] = nil end
					end,
				},
				soundKey = {
					type   = "select",
					name   = L["Sound"],
					desc   = L["Sound played for this miss type."],
					width  = "normal",
					order  = 4,
					values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
					hidden = function()
						if not typeShown(sub) then return true end
						local p = ZSBT.db.profile[prof]
						local s = p and p.misses and p.misses.sound
						return not (type(s) == "table" and s[sub] == true)
					end,
					get    = function()
						local p = ZSBT.db.profile[prof]
						local k = p and p.misses and p.misses.soundKey
						return (type(k) == "table" and k[sub]) or "None"
					end,
					set    = function(_, val)
						local p = ZSBT.db.profile[prof]
						p.misses = p.misses or {}
						p.misses.soundKey = type(p.misses.soundKey) == "table"
							and p.misses.soundKey or {}
						p.misses.soundKey[sub] = val
					end,
				},
			},
		}
	end
	return args
end

function ZSBT.BuildTab_Incoming()
    local function cap()
        return ZSBT.Core and ZSBT.Core.IncomingProbe and ZSBT.Core.IncomingProbe.cap
    end

    local function reportLine()
        local p = ZSBT.Core and ZSBT.Core.IncomingProbe
        if not p or not p.GetCapabilityReport then
            return L["Incoming probe not loaded."]
        end
        local r = p:GetCapabilityReport()
        return ("Probe: source=%s | flags=%s | school=%s | periodic=%s | buffer=%d/%d")
            :format(r.source, r.hasFlagText, r.hasSchool, r.hasPeriodic, r.bufferCount, r.bufferMax)
    end

    return {
        type  = "group",
		name  = L["|cFFFFD100Incoming|r"],
        order = 4,
        args  = ZSBT._harvestDirectionArgs("incoming", {
            ----------------------------------------------------------------
            -- Incoming Damage
            ----------------------------------------------------------------
            headerDamage = {
                type  = "header",
                name  = L["Incoming Damage"],
                order = 1,
            },
            damageEnabled = {
                type  = "toggle",
                name  = L["Show Incoming Damage"],
                desc  = L["Display damage taken by your character."],
                width = "full",
                order = 2,
                get   = function() return ZSBT.db.profile.incoming.damage.enabled end,
                set   = function(_, val) ZSBT.db.profile.incoming.damage.enabled = val end,
            },
            damageScrollArea = {
                type   = "select",
                name   = L["Scroll Area"],
                desc   = L["Which scroll area displays incoming damage."],
                order  = 3,
                values = function() return ZSBT.GetScrollAreaNames() end,
                get    = function() return ZSBT.db.profile.incoming.damage.scrollArea end,
                set    = function(_, val) ZSBT.db.profile.incoming.damage.scrollArea = val end,
            },
			damageCritScrollArea = {
				type   = "select",
				name   = L["Crit Scroll Area (optional)"],
				desc   = L["Override scroll area for incoming damage crits only. Leave blank to use the normal Incoming Damage scroll area."],
				order  = 3.05,
				hidden = function() return true end,
				values = function()
					local t = ZSBT.GetScrollAreaNames()
					t[""] = L["(Use normal)"]
					return t
				end,
				get    = function()
					return ZSBT.db.profile.incoming.damage.critScrollArea or ""
				end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.damage.critScrollArea = (val == "") and nil or val
				end,
			},
            damageShowFlags = {
                type  = "toggle",
                name  = L["Show Damage Flags"],
                desc  = L["Display flags like Crushing, Glancing, Absorb, Block, Resist."],
                width = "full",
                order = 4,
                disabled = function()
                    local c = cap()
                    return c and c.hasFlagText == false
                end,
                get   = function() return ZSBT.db.profile.incoming.damage.showFlags end,
                set   = function(_, val) ZSBT.db.profile.incoming.damage.showFlags = val end,
            },
            damageShowMisses = {
                type  = "toggle",
                name  = L["Show Misses / Avoids"],
                desc  = L["Display avoidance text like Miss, Dodge, Parry, Block, Resist, Absorb."],
                width = "full",
                order = 4.1,
                get   = function()
                    local d = ZSBT.db.profile.incoming.damage
                    return d == nil or d.showMisses ~= false
                end,
                set   = function(_, val)
                    ZSBT.db.profile.incoming.damage.showMisses = val and true or false
                end,
            },
            thresholdTip = {
                type     = "description",
                name     = L["Tip: You can type a value above the slider (up to 15000)."],
                order    = 4.2,
                width    = "full",
                fontSize = "medium",
            },

            ----------------------------------------------------------------
            -- Color Settings
            ----------------------------------------------------------------
            headerColors = {
                type  = "header",
                name  = L["Color Settings"],
                order = 4.25,
            },
            useSchoolColors = {
                type  = "toggle",
                name  = L["Use Damage School Colors (may be limited)"],
                desc  = L["Color incoming damage numbers by damage school (Fire, Frost, etc.). On modern WoW, some events may not provide reliable school information."],
                width = "full",
                order = 4.26,
                disabled = function()
                    local cap = ZSBT.GetUnitCombatCapabilities
                    if type(cap) ~= "function" then return false end
                    local c = cap()
                    return c and c.hasSchool == false
                end,
                get   = function() return ZSBT.db.profile.incoming.useSchoolColors end,
                set   = function(_, val) ZSBT.db.profile.incoming.useSchoolColors = val end,
            },
            customDamageColor = {
                type     = "color",
                name     = L["Custom Damage Color"],
                desc     = L["Fallback damage color when school colors are disabled."],
                order    = 4.27,
                disabled = function() return ZSBT.db.profile.incoming.useSchoolColors end,
                get      = function()
                    local c = ZSBT.db.profile.incoming.customDamageColor
                    return c.r or 1, c.g or 1, c.b or 1
                end,
                set      = function(_, r, g, b)
                    local c = ZSBT.db.profile.incoming.customDamageColor
                    c.r, c.g, c.b = r, g, b
                end,
            },
            customHealingColor = {
                type     = "color",
                name     = L["Custom Healing Color"],
                desc     = L["Fallback healing color when school colors are disabled."],
                order    = 4.28,
                disabled = function() return ZSBT.db.profile.incoming.useSchoolColors end,
                get      = function()
                    local c = ZSBT.db.profile.incoming.customHealingColor
                    return c.r or 1, c.g or 1, c.b or 1
                end,
                set      = function(_, r, g, b)
                    local c = ZSBT.db.profile.incoming.customHealingColor
                    c.r, c.g, c.b = r, g, b
                end,
            },
            showSpellIcons = {
                type  = "toggle",
                name  = L["Show Spell Icons (may be inaccurate)"],
                desc  = L["Display the spell icon next to incoming damage/heal numbers. On modern WoW, spell attribution is not always reliable, so icons may be incorrect."],
                width = "full",
                order = 4.29,
                get   = function() return ZSBT.db.profile.incoming.showSpellIcons end,
                set   = function(_, val) ZSBT.db.profile.incoming.showSpellIcons = val end,
            },
			showSpellIconsResolved = {
				type  = "toggle",
				name  = L["Show Resolved Spell Icons"],
				desc  = L["Show spell icons only when ZSBT can resolve a specific spell icon from a SpellID."],
				width = "full",
				order = 4.291,
				disabled = function() return ZSBT.db.profile.incoming.showSpellIcons ~= true end,
				hidden = function() return ZSBT.db.profile.incoming.showSpellIcons ~= true end,
				get   = function() return ZSBT.db.profile.incoming.showSpellIconsResolved ~= false end,
				set   = function(_, val) ZSBT.db.profile.incoming.showSpellIconsResolved = val and true or false end,
			},
			showSpellIconsFallback = {
				type  = "toggle",
				name  = L["Show Fallback Icons"],
				desc  = L["Show generic fallback icons for incoming damage/heals when a specific spell icon cannot be resolved."],
				width = "full",
				order = 4.292,
				disabled = function() return ZSBT.db.profile.incoming.showSpellIcons ~= true end,
				hidden = function() return ZSBT.db.profile.incoming.showSpellIcons ~= true end,
				get   = function() return ZSBT.db.profile.incoming.showSpellIconsFallback ~= false end,
				set   = function(_, val) ZSBT.db.profile.incoming.showSpellIconsFallback = val and true or false end,
			},
			iconSide = {
				type  = "select",
				name  = L["Icon Position"],
				desc  = L["Show the spell icon to the left or right of the text."],
				width = "half",
				order = 4.293,
				disabled = function() return ZSBT.db.profile.incoming.showSpellIcons ~= true end,
				hidden = function() return ZSBT.db.profile.incoming.showSpellIcons ~= true end,
				values = { left = L["Left"], right = L["Right"] },
				get   = function() return ZSBT.db.profile.incoming.iconSide or "left" end,
				set   = function(_, val) ZSBT.db.profile.incoming.iconSide = val end,
			},
			headerCritsSplitDamage = {
				type  = "header",
				name  = L["Incoming Crit Damage"],
				order = 5,
			},
			incomingCritDamageFontEnabled = {
				type  = "toggle",
				name  = L["Override Crit Font (Incoming Crit Damage)"],
				desc  = L["If enabled, incoming critical damage uses this crit font instead of the Global Crit Font."],
				order = 10,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return type(cf) == "table" and cf.enabled == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.enabled = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageFontFace = {
				type   = "select",
				name   = L["Crit Font Face"],
				desc   = L["Font used for incoming critical damage."],
				order = 11,
				values = function() return ZSBT.BuildFontDropdown() end,
				disabled = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				hidden = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				get    = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return cf and cf.face or "__use_master__"
				end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					if val == "__use_master__" then
						ZSBT.db.profile.incoming.critDamage.critFont.face = nil
					else
						ZSBT.db.profile.incoming.critDamage.critFont.face = val
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageFontSize = {
				type  = "range",
				name  = L["Crit Font Size"],
				desc  = L["Font size for incoming critical damage text."],
				order = 13,
				min   = ZSBT.FONT_SIZE_MIN,
				max   = 48,
				step  = 1,
				disabled = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return type(cf) == "table" and cf.useScale == true
				end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return (cf and cf.size) or 28
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.size = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageUseScale = {
				type  = "toggle",
				name  = L["Use Crit Scale (instead of fixed size)"],
				desc  = L["When enabled, crit size is derived from your normal font size using Crit Scale."],
				order = 12,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return cf and cf.useScale == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.useScale = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageAnim = {
				type   = "select",
				name   = L["Crit Animation"],
				desc   = L["Choose how crits animate. Pow/Slam/Shockwave/Ignite/Chromatic/Stomp/ScreenPunch/Shatter/Afterimage/Rumble are centered (sticky-style). Use Scroll Area Animation makes crits follow the scroll area's normal flow."],
				order = 25,
				values = { Pow = L["Pow (Sticky)"], Slam = L["Slam (Impact)"], Shockwave = "Shockwave", Ignite = "Ignite", Chromatic = "Chromatic", Stomp = "Stomp", ScreenPunch = "ScreenPunch", Shatter = "Shatter", Afterimage = "Afterimage", Rumble = "Rumble", Area = L["Use Scroll Area Animation"] },
				get    = function() return critBucketAnim("incoming", "damage") end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.anim = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritImpactFxHeader = {
				type   = "header",
				name   = L["Impact FX"],
				order = 34,
				hidden = function()
					local a = critBucketAnim("incoming", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
			},
			incomingCritImpactFx = {
				type  = "toggle",
				name  = L["Impact FX (Crack + Flash)"],
				desc  = L["Incoming crits pop a screen-crack or splatter decal and flash at the moment of impact."],
				order = 35,
				width = "full",
				hidden = function()
					local a = critBucketAnim("incoming", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.incoming.critDamage
						and ZSBT.db.profile.incoming.critDamage.impactFx == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.impactFx = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritImpactFxStyle = {
				type   = "select",
				name   = L["Impact FX Style"],
				desc   = L["Which decal appears at the moment of impact."],
				order = 36,
				hidden = function()
					local a = critBucketAnim("incoming", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				values = { crack = L["Screen Crack"], blood = L["Blood Splatter"], school = L["School Themed"], shadow = L["Corruption"], frost = L["Snowflakes"], embers = L["Embers"], arcane = L["Arcane Motes"], holy = L["Glow & Sparkles"], nature = L["Leaves"] },
				disabled = function()
					return not (ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFx == true)
				end,
				get    = function()
					return ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFxStyle or "crack"
				end,
				set    = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.impactFxStyle = (v == "blood" or v == "school" or v == "shadow" or v == "frost" or v == "embers" or v == "arcane" or v == "holy" or v == "nature") and v or "crack"
				end,
			},
			incomingCritImpactFxScale = {
				type  = "range",
				name  = L["Impact FX Scale"],
				desc  = L["Size of the decal relative to the crit text."],
				order = 37, min = 0.5, max = 3.0, step = 0.05,
				disabled = function()
					return not (ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("incoming", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFxScale or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.impactFxScale = v
				end,
			},
			incomingCritImpactFxDur = {
				type  = "range",
				name  = L["Impact FX Duration"],
				desc  = L["How long the decal lingers before fading out."],
				order = 38, min = 0.3, max = 3.0, step = 0.1,
				disabled = function()
					return not (ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("incoming", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFxDur or 1.3
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.impactFxDur = v
				end,
			},
			incomingCritImpactFxAlpha = {
				type  = "range",
				name  = L["Impact FX Opacity"],
				desc  = L["Peak darkness of the decal."],
				order = 39, min = 0.1, max = 1.0, step = 0.05,
				disabled = function()
					return not (ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("incoming", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.impactFxAlpha or 0.95
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.impactFxAlpha = v
				end,
			},
			incomingCritScreenShake = {
				type  = "toggle",
				name  = L["Screen Shake"],
				desc  = L["Incoming damage crits jolt the camera at the moment of impact — a small decaying yaw shake."],
				order = 40,
				width = "full",
				get   = function()
					local cd = ZSBT.db.profile.incoming.critDamage
					return cd and cd.screenShake == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.screenShake = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritScreenShakeAmp = {
				type  = "range",
				name  = L["Shake Strength"],
				desc  = L["Camera yaw amplitude in degrees — keep it low so it never fights mouse-look."],
				order = 41, min = 0.1, max = 2.0, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.incoming.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.incoming.critDamage
					return (cd and cd.screenShakeAmp) or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.screenShakeAmp = v
				end,
			},
			incomingCritScreenShakeDur = {
				type  = "range",
				name  = L["Shake Duration"],
				desc  = L["How long each crit's camera shake lasts."],
				order = 42, min = 0.1, max = 0.6, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.incoming.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.incoming.critDamage
					return (cd and cd.screenShakeDur) or 0.25
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.screenShakeDur = v
				end,
			},
			incomingCritScreenShakeStyle = {
				type  = "select",
				name  = L["Shake Style"],
				desc  = L["Rumble is the classic left-right wobble. Jolt is a single punch that springs back. Shudder is a noisy vibration. Kick dips the camera downward at impact."],
				order = 40.5,
				values = { rumble = L["Rumble"], jolt = L["Jolt"], shudder = L["Shudder"], kick = L["Kick"] },
				disabled = function()
					local cd = ZSBT.db.profile.incoming.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.incoming.critDamage
					return (cd and cd.screenShakeStyle) or "rumble"
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.screenShakeStyle = v
				end,
			},
			incomingCritDamageShockwaveIntensity = {
				type  = "range",
				name  = L["Shockwave Intensity"],
				order = 26,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "Shockwave" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.shockwaveIntensity) == "number" then return cf.shockwaveIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shockwaveIntensity) == "number") and gf.shockwaveIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.shockwaveIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageIgniteIntensity = {
				type  = "range",
				name  = L["Ignite Intensity"],
				order = 27,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "Ignite" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.igniteIntensity) == "number" then return cf.igniteIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.igniteIntensity) == "number") and gf.igniteIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.igniteIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageChromaticIntensity = {
				type  = "range",
				name  = L["Chromatic Intensity"],
				order = 28,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "Chromatic" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.chromaticIntensity) == "number" then return cf.chromaticIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.chromaticIntensity) == "number") and gf.chromaticIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.chromaticIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageStompIntensity = {
				type  = "range",
				name  = L["Stomp Intensity"],
				order = 29,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "Stomp" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.stompIntensity) == "number" then return cf.stompIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.stompIntensity) == "number") and gf.stompIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.stompIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageScreenPunchIntensity = {
				type  = "range",
				name  = L["ScreenPunch Intensity"],
				order = 30,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "ScreenPunch" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.screenPunchIntensity) == "number" then return cf.screenPunchIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.screenPunchIntensity) == "number") and gf.screenPunchIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.screenPunchIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageShatterIntensity = {
				type  = "range",
				name  = L["Shatter Intensity"],
				order = 31,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "Shatter" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.shatterIntensity) == "number" then return cf.shatterIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shatterIntensity) == "number") and gf.shatterIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.shatterIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageAfterimageIntensity = {
				type  = "range",
				name  = L["Afterimage Intensity"],
				order = 32,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "Afterimage" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.afterimageIntensity) == "number" then return cf.afterimageIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.afterimageIntensity) == "number") and gf.afterimageIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.afterimageIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageRumbleIntensity = {
				type  = "range",
				name  = L["Rumble Intensity"],
				order = 33,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "damage") ~= "Rumble" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					if type(cf) == "table" and type(cf.rumbleIntensity) == "number" then return cf.rumbleIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.rumbleIntensity) == "number") and gf.rumbleIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.rumbleIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageFontOutline = {
				type   = "select",
				name   = L["Crit Outline"],
				desc   = L["Outline style for incoming critical damage text."],
				order = 15,
				values = { None = "None", Thin = "Thin", Thick = "Thick", Monochrome = "Monochrome" },
				get    = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return (cf and cf.outline) or "Thick"
				end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.outline = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritDamageFontScale = {
				type  = "range",
				name  = L["Crit Scale"],
				desc  = L["Scale multiplier vs normal font size."],
				order = 14,
				min   = 1.0,
				max   = 3.0,
				step  = 0.1,
				disabled = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return not (type(cf) == "table" and cf.useScale == true)
				end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.critFont
					return (cf and cf.scale) or 1.5
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.critFont = ZSBT.db.profile.incoming.critDamage.critFont or {}
					ZSBT.db.profile.incoming.critDamage.critFont.scale = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critDamageEnabled = {
				type  = "toggle",
				name  = L["Route Incoming Crit Damage to a Different Scroll Area"],
				desc  = L["If enabled, incoming critical damage uses the crit scroll area below."],
				width = "full",
				order = 21,
				get   = function() return ZSBT.db.profile.incoming.critDamage and ZSBT.db.profile.incoming.critDamage.enabled == true end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.enabled = v and true or false
				end,
			},
			critDamageScrollArea = {
				type   = "select",
				name   = L["Crit Damage Scroll Area"],
				desc   = L["Scroll area to use for incoming critical damage when routing is enabled."],
				order = 22,
				values = function() return ZSBT.GetScrollAreaNames() end,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return not (c and c.enabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return (c and type(c.scrollArea) == "string" and c.scrollArea ~= "") and c.scrollArea or "Incoming"
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.scrollArea = v
				end,
			},
			critDamageColor = {
				type  = "color",
				name  = L["Crit Damage Color"],
				desc  = L["Color for incoming critical damage."],
				order = 16,
				get = function()
					local c = ZSBT.db.profile.incoming.critDamage
					local col = c and c.color
					if type(col) ~= "table" then return 1, 0.2, 0.2 end
					return col.r or 1, col.g or 0.2, col.b or 0.2
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.color = { r = r, g = g, b = b }
				end,
			},
			critDamageSticky = {
				type  = "toggle",
				name  = L["Sticky Crit Damage (slightly bigger + longer)"],
				desc  = L["Makes incoming critical damage feel more impactful by slightly increasing size and on-screen duration."],
				width = "full",
				order = 23,
				get   = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return c == nil or c.sticky ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.sticky = v and true or false
				end,
			},
			critDamageStickyJiggle = {
				type  = "toggle",
				name  = L["Sticky Jiggle (shake)"],
				desc  = L["When Sticky is enabled, also apply the shake/jiggle animation. Disable this if you want Sticky sizing/placement without shaking."],
				width = "full",
				order = 24,
				hidden = function()
					local c = ZSBT.db.profile.incoming.critDamage
					if not (c == nil or c.sticky ~= false) then return true end
					return critBucketAnim("incoming", "damage") ~= "Pow"
				end,
				get   = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return c == nil or c.stickyJiggle ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.stickyJiggle = v and true or false
				end,
			},
			critDamageSoundEnabled = {
				type = "toggle",
				name = L["Play a Sound on Incoming Crit Damage"],
				desc = L["Plays a sound when you take a critical hit."],
				width = "full",
				order = 51,
				get = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return c and c.soundEnabled == true
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.soundEnabled = v and true or false
				end,
			},
			critDamageSound = {
				type = "select",
				name = L["Crit Damage Sound"],
				desc = L["Sound to play when an incoming crit damage triggers."],
				order = 52,
				values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return (c and type(c.sound) == "string" and c.sound ~= "") and c.sound or "None"
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.sound = v
				end,
			},
			critDamageSoundTest = {
				type = "execute",
				name = L["Test Crit Damage Sound"],
				order = 53,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return not (c and c.soundEnabled == true)
				end,
				func = function()
					local c = ZSBT.db.profile.incoming.critDamage
					if c and ZSBT.PlayLSMSound then
						ZSBT.PlayLSMSound(c.sound)
					end
				end,
			},
			critDamageMinSoundAmount = {
				type = "range",
				name = L["Minimum Crit Damage Amount (sound)"],
				desc = L["Only play the crit sound when the crit amount is at or above this value. In instances, the exact amount may be unavailable."],
				order = 54,
				min = 0,
				max = 999999,
				softMax = 250000,
				step = 100,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return (c and tonumber(c.minSoundAmount)) or 0
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.minSoundAmount = tonumber(v) or 0
				end,
			},
			critDamageInstanceSoundMode = {
				type = "select",
				name = L["Instances: When amount is unavailable (damage)"],
				desc = L["In dungeons/raids, crit amounts can be protected/secret. Choose how crit sounds behave when the amount can't be safely compared."],
				order = 55,
				values = function()
					return {
						["Any Crit"] = L["Any Crit"],
						["Only when amount is known"] = L["Only when amount is known"],
					}
				end,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critDamage
					return (c and type(c.instanceSoundMode) == "string" and c.instanceSoundMode ~= "") and c.instanceSoundMode or L["Only when amount is known"]
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critDamage = ZSBT.db.profile.incoming.critDamage or {}
					ZSBT.db.profile.incoming.critDamage.instanceSoundMode = v
				end,
			},
            damageMinThreshold = {
                type    = "range",
                name    = L["Minimum Damage Threshold"],
                desc    = L["Suppress incoming damage below this value (0 = show all)."],
                order   = 5,
                min     = 0,
                max     = 15000,
                softMax = 3000,
                step    = 50,
                get     = function() return ZSBT.db.profile.incoming.damage.minThreshold end,
                set     = function(_, val) ZSBT.db.profile.incoming.damage.minThreshold = val end,
            },

            ----------------------------------------------------------------
            -- Incoming Healing
            ----------------------------------------------------------------
            headerHealing = {
                type  = "header",
                name  = L["Incoming Healing"],
                order = 10,
            },
            healingEnabled = {
                type  = "toggle",
                name  = L["Show Incoming Healing"],
                desc  = L["Display healing received by your character."],
                width = "full",
                order = 11,
                get   = function() return ZSBT.db.profile.incoming.healing.enabled end,
                set   = function(_, val) ZSBT.db.profile.incoming.healing.enabled = val end,
            },
            healingScrollArea = {
                type   = "select",
                name   = L["Scroll Area"],
                desc   = L["Which scroll area displays incoming healing."],
                order  = 12,
                values = function() return ZSBT.GetScrollAreaNames() end,
                get    = function() return ZSBT.db.profile.incoming.healing.scrollArea end,
                set    = function(_, val) ZSBT.db.profile.incoming.healing.scrollArea = val end,
            },
			healingCritScrollArea = {
				type   = "select",
				name   = L["Crit Scroll Area (optional)"],
				desc   = L["Override scroll area for incoming healing crits only. Leave blank to use the normal Incoming Healing scroll area."],
				order  = 12.05,
				hidden = function() return true end,
				values = function()
					local t = ZSBT.GetScrollAreaNames()
					t[""] = L["(Use normal)"]
					return t
				end,
				get    = function()
					return ZSBT.db.profile.incoming.healing.critScrollArea or ""
				end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.healing.critScrollArea = (val == "") and nil or val
				end,
			},
            healingShowHoTs = {
                type   = "toggle",
                name   = L["Show HoT Ticks Separately"],
                desc   = L["Display each Heal-over-Time tick as its own number. (Requires periodic classification from the live source.)"],
                width  = "full",
                order  = 13,
                hidden = function() return ZSBT._shellMode end,
                get    = function() return ZSBT.db.profile.incoming.healing.showHoTTicks end,
                set    = function(_, val) ZSBT.db.profile.incoming.healing.showHoTTicks = val end,
            },
            showOverheal = {
                type  = "toggle",
                name  = L["Show Overhealing (may be limited)"],
                desc  = L["Display overheal amount next to heals (e.g. 5000 (OH 1200)). On modern WoW, overheal data may be unavailable for some events."],
                width = "full",
                order = 13.5,
                get   = function() return ZSBT.db.profile.incoming.healing.showOverheal end,
                set   = function(_, val) ZSBT.db.profile.incoming.healing.showOverheal = val end,
            },
            healingShowHealerNames = {
                type   = "toggle",
                name   = L["Show Healer Names"],
                desc   = L["Display the healer's name on incoming healing numbers. Some clients include the name in the combat text payload; when disabled, ZSBT uses the numeric heal event instead so only the amount shows."],
                width  = "full",
                order  = 13.5,
                hidden = function() return ZSBT._shellMode end,
                get    = function() return ZSBT.db.profile.incoming.healing.showHealerNames ~= false end,
                set    = function(_, val) ZSBT.db.profile.incoming.healing.showHealerNames = val and true or false end,
            },
            healingMinThreshold = {
                type    = "range",
                name    = L["Minimum Healing Threshold"],
                desc    = L["Suppress incoming heals below this value (0 = show all)."],
                order   = 14,
                min     = 0,
                max     = 15000,
                softMax = 3000,
                step    = 50,
                get     = function() return ZSBT.db.profile.incoming.healing.minThreshold end,
                set     = function(_, val) ZSBT.db.profile.incoming.healing.minThreshold = val end,
            },
			headerCritsSplitHealing = {
				type  = "header",
				name  = L["Incoming Crit Heals"],
				order = 5,
			},
			incomingCritHealingFontEnabled = {
				type  = "toggle",
				name  = L["Override Crit Font (Incoming Crit Heals)"],
				desc  = L["If enabled, incoming critical heals use this crit font instead of the Global Crit Font."],
				order = 10,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return type(cf) == "table" and cf.enabled == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.enabled = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingFontFace = {
				type   = "select",
				name   = L["Crit Font Face"],
				desc   = L["Font used for incoming critical heals."],
				order = 11,
				values = function() return ZSBT.BuildFontDropdown() end,
				disabled = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				hidden = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				get    = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return cf and cf.face or "__use_master__"
				end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					if val == "__use_master__" then
						ZSBT.db.profile.incoming.critHealing.critFont.face = nil
					else
						ZSBT.db.profile.incoming.critHealing.critFont.face = val
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingFontSize = {
				type  = "range",
				name  = L["Crit Font Size"],
				desc  = L["Font size for incoming critical heal text."],
				order = 13,
				min   = ZSBT.FONT_SIZE_MIN,
				max   = 48,
				step  = 1,
				disabled = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return type(cf) == "table" and cf.useScale == true
				end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return (cf and cf.size) or 28
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.size = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingUseScale = {
				type  = "toggle",
				name  = L["Use Crit Scale (instead of fixed size)"],
				desc  = L["When enabled, crit size is derived from your normal font size using Crit Scale."],
				order = 12,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return cf and cf.useScale == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.useScale = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingAnim = {
				type   = "select",
				name   = L["Crit Animation"],
				desc   = L["Choose how crits animate. Pow/Slam/Shockwave/Ignite/Chromatic/Stomp/ScreenPunch/Shatter/Afterimage/Rumble are centered (sticky-style). Use Scroll Area Animation makes crits follow the scroll area's normal flow."],
				order = 25,
				values = { Pow = L["Pow (Sticky)"], Slam = L["Slam (Impact)"], Shockwave = "Shockwave", Ignite = "Ignite", Chromatic = "Chromatic", Stomp = "Stomp", ScreenPunch = "ScreenPunch", Shatter = "Shatter", Afterimage = "Afterimage", Rumble = "Rumble", Area = L["Use Scroll Area Animation"] },
				get    = function() return critBucketAnim("incoming", "heal") end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.anim = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingShockwaveIntensity = {
				type  = "range",
				name  = L["Shockwave Intensity"],
				order = 26,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "Shockwave" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.shockwaveIntensity) == "number" then return cf.shockwaveIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shockwaveIntensity) == "number") and gf.shockwaveIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.shockwaveIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingIgniteIntensity = {
				type  = "range",
				name  = L["Ignite Intensity"],
				order = 27,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "Ignite" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.igniteIntensity) == "number" then return cf.igniteIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.igniteIntensity) == "number") and gf.igniteIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.igniteIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingChromaticIntensity = {
				type  = "range",
				name  = L["Chromatic Intensity"],
				order = 28,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "Chromatic" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.chromaticIntensity) == "number" then return cf.chromaticIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.chromaticIntensity) == "number") and gf.chromaticIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.chromaticIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingStompIntensity = {
				type  = "range",
				name  = L["Stomp Intensity"],
				order = 29,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "Stomp" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.stompIntensity) == "number" then return cf.stompIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.stompIntensity) == "number") and gf.stompIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.stompIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingScreenPunchIntensity = {
				type  = "range",
				name  = L["ScreenPunch Intensity"],
				order = 30,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "ScreenPunch" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.screenPunchIntensity) == "number" then return cf.screenPunchIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.screenPunchIntensity) == "number") and gf.screenPunchIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.screenPunchIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingShatterIntensity = {
				type  = "range",
				name  = L["Shatter Intensity"],
				order = 31,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "Shatter" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.shatterIntensity) == "number" then return cf.shatterIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shatterIntensity) == "number") and gf.shatterIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.shatterIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingAfterimageIntensity = {
				type  = "range",
				name  = L["Afterimage Intensity"],
				order = 32,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "Afterimage" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.afterimageIntensity) == "number" then return cf.afterimageIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.afterimageIntensity) == "number") and gf.afterimageIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.afterimageIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingRumbleIntensity = {
				type  = "range",
				name  = L["Rumble Intensity"],
				order = 33,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("incoming", "heal") ~= "Rumble" end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					if type(cf) == "table" and type(cf.rumbleIntensity) == "number" then return cf.rumbleIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.rumbleIntensity) == "number") and gf.rumbleIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.rumbleIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingFontOutline = {
				type   = "select",
				name   = L["Crit Outline"],
				desc   = L["Outline style for incoming critical heal text."],
				order = 15,
				values = { None = "None", Thin = "Thin", Thick = "Thick", Monochrome = "Monochrome" },
				get    = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return (cf and cf.outline) or "Thick"
				end,
				set    = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.outline = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingFontScale = {
				type  = "range",
				name  = L["Crit Scale"],
				desc  = L["Scale multiplier vs normal font size."],
				order = 14,
				min   = 1.0,
				max   = 3.0,
				step  = 0.1,
				disabled = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return not (type(cf) == "table" and cf.useScale == true)
				end,
				get   = function()
					local cf = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.critFont
					return (cf and cf.scale) or 1.5
				end,
				set   = function(_, val)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.critFont = ZSBT.db.profile.incoming.critHealing.critFont or {}
					ZSBT.db.profile.incoming.critHealing.critFont.scale = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingScreenShake = {
				type  = "toggle",
				name  = L["Screen Shake"],
				desc  = L["Incoming heal crits jolt the camera at the moment of impact — a small decaying yaw shake."],
				order = 40,
				width = "full",
				get   = function()
					local cd = ZSBT.db.profile.incoming.critHealing
					return cd and cd.screenShake == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.screenShake = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingScreenShakeAmp = {
				type  = "range",
				name  = L["Shake Strength"],
				desc  = L["Camera yaw amplitude in degrees — keep it low so it never fights mouse-look."],
				order = 41, min = 0.1, max = 2.0, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.incoming.critHealing
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.incoming.critHealing
					return (cd and cd.screenShakeAmp) or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.screenShakeAmp = v
				end,
			},
			incomingCritHealingScreenShakeDur = {
				type  = "range",
				name  = L["Shake Duration"],
				desc  = L["How long each crit's camera shake lasts."],
				order = 42, min = 0.1, max = 0.6, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.incoming.critHealing
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.incoming.critHealing
					return (cd and cd.screenShakeDur) or 0.25
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.screenShakeDur = v
				end,
			},
			incomingCritHealingScreenShakeStyle = {
				type  = "select",
				name  = L["Shake Style"],
				desc  = L["Rumble is the classic left-right wobble. Jolt is a single punch that springs back. Shudder is a noisy vibration. Kick dips the camera downward at impact."],
				order = 40.5,
				values = { rumble = L["Rumble"], jolt = L["Jolt"], shudder = L["Shudder"], kick = L["Kick"] },
				disabled = function()
					local cd = ZSBT.db.profile.incoming.critHealing
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.incoming.critHealing
					return (cd and cd.screenShakeStyle) or "rumble"
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.screenShakeStyle = v
				end,
			},
			incomingCritHealingImpactFx = {
				type  = "toggle",
				name  = L["Impact FX"],
				desc  = L["Play a school-themed sprite burst at the moment of impact — flames, leaves, wisps, sparkles or bubbles."],
				order = 43,
				hidden = function()
					local a = critBucketAnim("incoming", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.incoming.critHealing
						and ZSBT.db.profile.incoming.critHealing.impactFx == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.impactFx = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			incomingCritHealingImpactFxStyle = {
				type   = "select",
				name   = L["Impact FX Style"],
				desc   = L["Which sprite burst plays at the moment of impact — by school uses the heal's own school, or force a specific animation."],
				order = 44,
				hidden = function()
					local a = critBucketAnim("incoming", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				values = { sparkle = L["Sparkle"], holy = L["Glow & Sparkles"], nature = L["Leaves"], bubbles = L["Bubbles"], sheen = L["Border Glow"] },
				disabled = function()
					return not (ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFx == true)
				end,
				get    = function()
					local st = ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFxStyle
					if st == "splash" then st = "bubbles" end
					return (st == "sparkle" or st == "holy" or st == "nature" or st == "bubbles" or st == "sheen") and st or "holy"
				end,
				set    = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.impactFxStyle = (v == "sparkle" or v == "holy" or v == "nature" or v == "bubbles" or v == "sheen") and v or "holy"
				end,
			},
			incomingCritHealingImpactFxScale = {
				type  = "range",
				name  = L["Impact FX Scale"],
				desc  = L["Size of the sprites relative to the crit text."],
				order = 45, min = 0.5, max = 3.0, step = 0.05,
				hidden = function()
					local a = critBucketAnim("incoming", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				disabled = function()
					return not (ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFx == true)
				end,
				get   = function()
					return (ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFxScale) or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.impactFxScale = v
				end,
			},
			incomingCritHealingImpactFxDur = {
				type  = "range",
				name  = L["Impact FX Duration"],
				desc  = L["How long the sprite burst lasts."],
				order = 46, min = 0.3, max = 3.0, step = 0.05,
				hidden = function()
					local a = critBucketAnim("incoming", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				disabled = function()
					return not (ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFx == true)
				end,
				get   = function()
					return (ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFxDur) or 1.3
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.impactFxDur = v
				end,
			},
			incomingCritHealingImpactFxAlpha = {
				type  = "range",
				name  = L["Impact FX Opacity"],
				desc  = L["Opacity of the sprite burst."],
				order = 47, min = 0.1, max = 1.0, step = 0.05,
				hidden = function()
					local a = critBucketAnim("incoming", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				disabled = function()
					return not (ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFx == true)
				end,
				get   = function()
					return (ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.impactFxAlpha) or 0.95
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.impactFxAlpha = v
				end,
			},
			critHealingEnabled = {
				type  = "toggle",
				name  = L["Route Incoming Crit Heals to a Different Scroll Area"],
				desc  = L["If enabled, incoming critical heals use the crit scroll area below."],
				width = "full",
				order = 21,
				get   = function() return ZSBT.db.profile.incoming.critHealing and ZSBT.db.profile.incoming.critHealing.enabled == true end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.enabled = v and true or false
				end,
			},
			critHealingScrollArea = {
				type   = "select",
				name   = L["Crit Heal Scroll Area"],
				desc   = L["Scroll area to use for incoming critical heals when routing is enabled."],
				order = 22,
				values = function() return ZSBT.GetScrollAreaNames() end,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return not (c and c.enabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return (c and type(c.scrollArea) == "string" and c.scrollArea ~= "") and c.scrollArea or "Incoming"
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.scrollArea = v
				end,
			},
			critHealingColor = {
				type  = "color",
				name  = L["Crit Heal Color"],
				desc  = L["Color for incoming critical heals."],
				order = 16,
				get = function()
					local c = ZSBT.db.profile.incoming.critHealing
					local col = c and c.color
					if type(col) ~= "table" then return 0.2, 1, 0.4 end
					return col.r or 0.2, col.g or 1, col.b or 0.4
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.color = { r = r, g = g, b = b }
				end,
			},
			critHealingSticky = {
				type  = "toggle",
				name  = L["Sticky Crit Heals (slightly bigger + longer)"],
				desc  = L["Makes incoming critical heals feel more impactful by slightly increasing size and on-screen duration."],
				width = "full",
				order = 23,
				get   = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return c == nil or c.sticky ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.sticky = v and true or false
				end,
			},
			critHealingStickyJiggle = {
				type  = "toggle",
				name  = L["Sticky Jiggle (shake)"],
				desc  = L["When Sticky is enabled, also apply the shake/jiggle animation. Disable this if you want Sticky sizing/placement without shaking."],
				width = "full",
				order = 24,
				hidden = function()
					local c = ZSBT.db.profile.incoming.critHealing
					if not (c == nil or c.sticky ~= false) then return true end
					return critBucketAnim("incoming", "heal") ~= "Pow"
				end,
				get   = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return c == nil or c.stickyJiggle ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.stickyJiggle = v and true or false
				end,
			},
			critHealingSoundEnabled = {
				type = "toggle",
				name = L["Play a Sound on Incoming Crit Heals"],
				desc = L["Plays a sound when you receive a critical heal."],
				width = "full",
				order = 51,
				get = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return c and c.soundEnabled == true
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.soundEnabled = v and true or false
				end,
			},
			critHealingSound = {
				type = "select",
				name = L["Crit Heal Sound"],
				desc = L["Sound to play when an incoming crit heal triggers."],
				order = 52,
				values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return (c and type(c.sound) == "string" and c.sound ~= "") and c.sound or "None"
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.sound = v
				end,
			},
			critHealingSoundTest = {
				type = "execute",
				name = L["Test Crit Heal Sound"],
				order = 53,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return not (c and c.soundEnabled == true)
				end,
				func = function()
					local c = ZSBT.db.profile.incoming.critHealing
					if c and ZSBT.PlayLSMSound then
						ZSBT.PlayLSMSound(c.sound)
					end
				end,
			},
			critHealingMinSoundAmount = {
				type = "range",
				name = L["Minimum Crit Heal Amount (sound)"],
				desc = L["Only play the crit sound when the crit amount is at or above this value. In instances, the exact amount may be unavailable."],
				order = 54,
				min = 0,
				max = 999999,
				softMax = 250000,
				step = 100,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return (c and tonumber(c.minSoundAmount)) or 0
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.minSoundAmount = tonumber(v) or 0
				end,
			},
			critHealingInstanceSoundMode = {
				type = "select",
				name = L["Instances: When amount is unavailable (heals)"],
				desc = L["In dungeons/raids, crit amounts can be protected/secret. Choose how crit sounds behave when the amount can't be safely compared."],
				order = 55,
				values = function()
					return {
						["Any Crit"] = L["Any Crit"],
						["Only when amount is known"] = L["Only when amount is known"],
					}
				end,
				disabled = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.incoming.critHealing
					return (c and type(c.instanceSoundMode) == "string" and c.instanceSoundMode ~= "") and c.instanceSoundMode or L["Only when amount is known"]
				end,
				set = function(_, v)
					ZSBT.db.profile.incoming.critHealing = ZSBT.db.profile.incoming.critHealing or {}
					ZSBT.db.profile.incoming.critHealing.instanceSoundMode = v
				end,
			},

            ----------------------------------------------------------------
            -- UI/UX Validation Harness (Capture + Replay)
            ----------------------------------------------------------------
            headerProbe = {
                type  = "header",
                name  = L["Incoming Diagnostics (UI Test)"],
                order = 30,
            },
            probeReport = {
                type  = "description",
                name  = reportLine,
                order = 31,
                width = "full",
                fontSize = "medium",
            },
            probeStart10 = {
                type  = "execute",
                name  = L["Capture 10s"],
                desc  = L["Capture real incoming UNIT_COMBAT events for 10 seconds and emit them live."],
                order = 32,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.IncomingProbe
                    if p and p.StartCapture then p:StartCapture(10) end
                end,
            },
            probeStart30 = {
                type  = "execute",
                name  = L["Capture 30s"],
                desc  = L["Capture real incoming UNIT_COMBAT events for 30 seconds and emit them live."],
                order = 33,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.IncomingProbe
                    if p and p.StartCapture then p:StartCapture(30) end
                end,
            },
            probeStop = {
                type  = "execute",
                name  = L["Stop Capture"],
                desc  = L["Stop capture early."],
                order = 34,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.IncomingProbe
                    if p and p.StopCapture then p:StopCapture(false) end
                end,
            },
            probeReplay1 = {
                type  = "execute",
                name  = L["Replay (1x)"],
                desc  = L["Replay the captured sample through display routing."],
                order = 35,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.IncomingProbe
                    if p and p.Replay then p:Replay(1.0) end
                end,
            },
            probeReplay2 = {
                type  = "execute",
                name  = L["Replay (2x)"],
                desc  = L["Replay faster."],
                order = 36,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.IncomingProbe
                    if p and p.Replay then p:Replay(2.0) end
                end,
            },
            probeStopReplay = {
                type  = "execute",
                name  = L["Stop Replay"],
                desc  = L["Stop replay early."],
                order = 37,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.IncomingProbe
                    if p and p.StopReplay then p:StopReplay(false) end
                end,
            },
            probePrint = {
                type  = "execute",
                name  = L["Print Capability Report"],
                desc  = L["Print a one-line capability report to chat."],
                order = 38,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.IncomingProbe
                    if p and p.PrintCapabilityReport then p:PrintCapabilityReport() end
                end,
            },
        }),
    }
end

------------------------------------------------------------------------
-- TAB 5: OUTGOING
-- Outgoing damage and healing configuration.
------------------------------------------------------------------------
function ZSBT.BuildTab_Outgoing()
    local function reportLine()
        local p = ZSBT.Core and ZSBT.Core.OutgoingProbe
        if not p or not p.GetStatusLine then
            return L["Outgoing probe not available."]
        end
        local s = p:GetStatusLine() or {}
        local cap = string.format("buffer=%d/%d", tonumber(s.bufferCount) or 0,
                                  tonumber(s.bufferMax) or 0)
        if s.capturing then
            return L["Outgoing probe: capturing… "] .. cap
        end
        if s.replaying then
            return L["Outgoing probe: replaying… "] .. cap
        end
        return L["Outgoing probe: idle. "] .. cap
    end

    return {
        type  = "group",
		name  = L["|cFFFFD100Outgoing|r"],
        order = 5,
        args  = ZSBT._harvestDirectionArgs("outgoing", {
            ----------------------------------------------------------------
            -- Outgoing Damage
            ----------------------------------------------------------------
            headerDamage = {
                type  = "header",
                name  = L["Outgoing Damage"],
                order = 1,
            },
            damageEnabled = {
                type  = "toggle",
                name  = L["Show Outgoing Damage"],
                desc  = L["Display damage dealt by your character."],
                width = "full",
                order = 2,
                get   = function() return ZSBT.db.profile.outgoing.damage.enabled end,
                set   = function(_, val) ZSBT.db.profile.outgoing.damage.enabled = val end,
            },
            showSpellNames = {
                type  = "toggle",
                name  = L["Show Spell Names"],
                desc  = L["Append the spell name after damage numbers."],
                width = "full",
                order = 3,
                get   = function() return ZSBT.db.profile.outgoing.showSpellNames end,
                set   = function(_, val) ZSBT.db.profile.outgoing.showSpellNames = val end,
            },
            showSpellIcons = {
                type  = "toggle",
                name  = L["Show Spell Icons (may be inaccurate)"],
                desc  = L["Display the spell icon next to outgoing damage/heal numbers. On modern WoW, spell attribution is not always reliable, so icons may be incorrect."],
                width = "full",
                order = 3.5,
                get   = function() return ZSBT.db.profile.outgoing.showSpellIcons end,
                set   = function(_, val) ZSBT.db.profile.outgoing.showSpellIcons = val end,
            },
            showEmpowerIcons = {
                type  = "toggle",
                name  = L["Show Empowering Proc Icon (experimental)"],
                desc  = L["When a talent or proc empowered the cast that dealt this damage (e.g. Secrets of the Coven on Shadow Bolt), show both icons: the original spell, then the empowerer. Off shows only the original spell's icon. Requires the client to prove the proc is active, so it may never appear on secret-value builds. Proc tracking and learned data are unaffected."],
                width = "full",
                order = 3.49,
                disabled = function() return ZSBT.db.profile.outgoing.showSpellIcons ~= true end,
                hidden = function() return ZSBT.db.profile.outgoing.showSpellIcons ~= true end,
                get   = function() return ZSBT.db.profile.outgoing.showEmpowerIcons ~= false end,
                set   = function(_, val) ZSBT.db.profile.outgoing.showEmpowerIcons = val and true or false end,
            },
            iconSide = {
                type  = "select",
                name  = L["Icon Position"],
                desc  = L["Show the spell icon to the left or right of the text."],
                width = "half",
                order = 3.51,
                disabled = function() return ZSBT.db.profile.outgoing.showSpellIcons ~= true end,
                hidden = function() return ZSBT.db.profile.outgoing.showSpellIcons ~= true end,
                values = { left = L["Left"], right = L["Right"] },
                get   = function() return ZSBT.db.profile.outgoing.iconSide or "left" end,
                set   = function(_, val) ZSBT.db.profile.outgoing.iconSide = val end,
            },
            useSchoolColors = {
                type  = "toggle",
                name  = L["Use School Colors (may be limited)"],
                desc  = L["Color damage by school (fire=orange, frost=blue, shadow=purple, etc.). Crits always show yellow. On modern WoW, some events may not provide reliable school information."],
                width = "full",
                order = 3.6,
                get   = function() return ZSBT.db.profile.outgoing.useSchoolColors end,
                set   = function(_, val) ZSBT.db.profile.outgoing.useSchoolColors = val end,
            },
            customDamageColor = {
                type     = "color",
                name     = L["Custom Damage Color"],
                desc     = L["Fallback damage color when school colors are disabled."],
                order    = 3.7,
                disabled = function() return ZSBT.db.profile.outgoing.useSchoolColors end,
                get      = function()
                    local c = ZSBT.db.profile.outgoing.customDamageColor
                    return c.r or 1, c.g or 1, c.b or 1
                end,
                set      = function(_, r, g, b)
                    local c = ZSBT.db.profile.outgoing.customDamageColor
                    c.r, c.g, c.b = r, g, b
                end,
            },
            customHealingColor = {
                type     = "color",
                name     = L["Custom Healing Color"],
                desc     = L["Fallback healing color when school colors are disabled."],
                order    = 3.8,
                disabled = function() return ZSBT.db.profile.outgoing.useSchoolColors end,
                get      = function()
                    local c = ZSBT.db.profile.outgoing.customHealingColor
                    return c.r or 1, c.g or 1, c.b or 1
                end,
                set      = function(_, r, g, b)
                    local c = ZSBT.db.profile.outgoing.customHealingColor
                    c.r, c.g, c.b = r, g, b
                end,
            },
            damageScrollArea = {
                type   = "select",
                name   = L["Scroll Area"],
                desc   = L["Which scroll area displays outgoing damage."],
                order  = 4,
                values = function() return ZSBT.GetScrollAreaNames() end,
                get    = function() return ZSBT.db.profile.outgoing.damage.scrollArea end,
                set    = function(_, val) ZSBT.db.profile.outgoing.damage.scrollArea = val end,
            },
            showTargets = {
                type  = "toggle",
                name  = L["Show Target Names"],
                desc  = L["Display target name alongside damage numbers (where available)."],
                width = "full",
                order = 5,
                get   = function() return ZSBT.db.profile.outgoing.damage.showTargets end,
                set   = function(_, val) ZSBT.db.profile.outgoing.damage.showTargets = val end,
            },
            autoAttackMode = {
                type   = "select",
                name   = L["Auto-Attack Display"],
                desc   = L["How to display auto-attack/auto-shot damage."],
                order  = 6,
                values = ZSBT.ValuesFromKeys(ZSBT.AUTOATTACK_MODES),
                get    = function() return ZSBT.db.profile.outgoing.damage.autoAttackMode end,
                set    = function(_, val) ZSBT.db.profile.outgoing.damage.autoAttackMode = val end,
            },
            linePairDelay = {
                type    = "range",
                name    = L["Attribution Delay"],
                desc    = L["How long outgoing numbers wait for combat-log proof before displaying. Lower feels snappier; higher is more reliable in busy fights."],
                order   = 6.07,
                min     = 0.05,
                max     = 0.50,
                step    = 0.01,
                get     = function() return ZSBT.db.profile.outgoing.damage.linePairDelay or 0.20 end,
                set     = function(_, val) ZSBT.db.profile.outgoing.damage.linePairDelay = val end,
            },
            thresholdTip = {
                type     = "description",
                name     = L["Tip: You can type a value above the slider (up to 15000)."],
                order    = 6.1,
                width    = "full",
                fontSize = "medium",
            },
            damageMinThreshold = {
                type    = "range",
                name    = L["Minimum Damage Threshold"],
                desc    = L["Suppress outgoing damage below this value (0 = show all)."],
                order   = 7,
                min     = 0,
                max     = 15000,
                softMax = 3000,
                step    = 50,
                get     = function() return ZSBT.db.profile.outgoing.damage.minThreshold end,
                set     = function(_, val) ZSBT.db.profile.outgoing.damage.minThreshold = val end,
            },
            damageShowMisses = {
                type  = "toggle",
                name  = L["Show Misses / Avoids"],
                desc  = L["Display avoidance text like Miss, Dodge, Parry, Block, Immune, Resist."],
                width = "full",
                order = 7.1,
                get   = function()
                    local d = ZSBT.db.profile.outgoing.damage
                    return d == nil or d.showMisses ~= false
                end,
                set   = function(_, val)
                    ZSBT.db.profile.outgoing.damage.showMisses = val and true or false
                end,
            },

            ----------------------------------------------------------------
            -- Outgoing Crits (Routing + Sticky)
            ----------------------------------------------------------------
			headerCritsSplitDamage = {
				type  = "header",
				name  = L["Outgoing Crit Damage"],
				order = 5,
			},
			outgoingCritDamageFontEnabled = {
				type  = "toggle",
				name  = L["Override Crit Font (Outgoing Crit Damage)"],
				desc  = L["If enabled, outgoing critical damage uses this crit font instead of the Global Crit Font."],
				order = 10,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return type(cf) == "table" and cf.enabled == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.enabled = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageFontFace = {
				type   = "select",
				name   = L["Crit Font Face"],
				desc   = L["Font used for outgoing critical damage."],
				order = 11,
				values = function() return ZSBT.BuildFontDropdown() end,
				disabled = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				hidden = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				get    = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return cf and cf.face or "__use_master__"
				end,
				set    = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					if val == "__use_master__" then
						ZSBT.db.profile.outgoing.critDamage.critFont.face = nil
					else
						ZSBT.db.profile.outgoing.critDamage.critFont.face = val
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageFontSize = {
				type  = "range",
				name  = L["Crit Font Size"],
				desc  = L["Font size for outgoing critical damage text."],
				order = 13,
				min   = ZSBT.FONT_SIZE_MIN,
				max   = 48,
				step  = 1,
				disabled = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return type(cf) == "table" and cf.useScale == true
				end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return (cf and cf.size) or 28
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.size = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageUseScale = {
				type  = "toggle",
				name  = L["Use Crit Scale (instead of fixed size)"],
				desc  = L["When enabled, crit size is derived from your normal font size using Crit Scale."],
				order = 12,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return cf and cf.useScale == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.useScale = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageAnim = {
				type   = "select",
				name   = L["Crit Animation"],
				desc   = L["Choose how crits animate. Pow/Slam/Shockwave/Ignite/Chromatic/Stomp/ScreenPunch/Shatter/Afterimage/Rumble are centered (sticky-style). Use Scroll Area Animation makes crits follow the scroll area's normal flow."],
				order = 25,
				values = { Pow = L["Pow (Sticky)"], Slam = L["Slam (Impact)"], Shockwave = "Shockwave", Ignite = "Ignite", Chromatic = "Chromatic", Stomp = "Stomp", ScreenPunch = "ScreenPunch", Shatter = "Shatter", Afterimage = "Afterimage", Rumble = "Rumble", Area = L["Use Scroll Area Animation"] },
				get    = function() return critBucketAnim("outgoing", "damage") end,
				set    = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.anim = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critImpactFxHeader = {
				type   = "header",
				name   = L["Impact FX"],
				order = 34,
				hidden = function()
					local a = critBucketAnim("outgoing", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
			},
			critImpactFx = {
				type  = "toggle",
				name  = L["Impact FX (Crack + Flash)"],
				desc  = L["Outgoing crits pop a screen-crack or splatter decal and flash at the moment of impact."],
				order = 35,
				width = "full",
				hidden = function()
					local a = critBucketAnim("outgoing", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.outgoing.critDamage
						and ZSBT.db.profile.outgoing.critDamage.impactFx == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.impactFx = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critImpactFxStyle = {
				type   = "select",
				name   = L["Impact FX Style"],
				desc   = L["Which decal appears at the moment of impact."],
				order = 36,
				hidden = function()
					local a = critBucketAnim("outgoing", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				values = { crack = L["Screen Crack"], blood = L["Blood Splatter"], school = L["School Themed"], shadow = L["Corruption"], frost = L["Snowflakes"], embers = L["Embers"], arcane = L["Arcane Motes"], holy = L["Glow & Sparkles"], nature = L["Leaves"] },
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFx == true)
				end,
				get    = function()
					return ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFxStyle or "crack"
				end,
				set    = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.impactFxStyle = (v == "blood" or v == "school" or v == "shadow" or v == "frost" or v == "embers" or v == "arcane" or v == "holy" or v == "nature") and v or "crack"
				end,
			},
			critImpactFxScale = {
				type  = "range",
				name  = L["Impact FX Scale"],
				desc  = L["Size of the decal relative to the crit text."],
				order = 37, min = 0.5, max = 3.0, step = 0.05,
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("outgoing", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFxScale or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.impactFxScale = v
				end,
			},
			critImpactFxDur = {
				type  = "range",
				name  = L["Impact FX Duration"],
				desc  = L["How long the decal lingers before fading out."],
				order = 38, min = 0.3, max = 3.0, step = 0.1,
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("outgoing", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFxDur or 1.3
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.impactFxDur = v
				end,
			},
			critImpactFxAlpha = {
				type  = "range",
				name  = L["Impact FX Opacity"],
				desc  = L["Peak darkness of the decal."],
				order = 39, min = 0.1, max = 1.0, step = 0.05,
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("outgoing", "damage")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.impactFxAlpha or 0.95
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.impactFxAlpha = v
				end,
			},
			outgoingCritScreenShake = {
				type  = "toggle",
				name  = L["Screen Shake"],
				desc  = L["Outgoing damage crits jolt the camera at the moment of impact — a small decaying yaw shake."],
				order = 40,
				width = "full",
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critDamage
					return cd and cd.screenShake == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.screenShake = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritScreenShakeAmp = {
				type  = "range",
				name  = L["Shake Strength"],
				desc  = L["Camera yaw amplitude in degrees — keep it low so it never fights mouse-look."],
				order = 41, min = 0.1, max = 2.0, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.outgoing.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critDamage
					return (cd and cd.screenShakeAmp) or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.screenShakeAmp = v
				end,
			},
			outgoingCritScreenShakeDur = {
				type  = "range",
				name  = L["Shake Duration"],
				desc  = L["How long each crit's camera shake lasts."],
				order = 42, min = 0.1, max = 0.6, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.outgoing.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critDamage
					return (cd and cd.screenShakeDur) or 0.25
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.screenShakeDur = v
				end,
			},
			outgoingCritScreenShakeStyle = {
				type  = "select",
				name  = L["Shake Style"],
				desc  = L["Rumble is the classic left-right wobble. Jolt is a single punch that springs back. Shudder is a noisy vibration. Kick dips the camera downward at impact."],
				order = 40.5,
				values = { rumble = L["Rumble"], jolt = L["Jolt"], shudder = L["Shudder"], kick = L["Kick"] },
				disabled = function()
					local cd = ZSBT.db.profile.outgoing.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critDamage
					return (cd and cd.screenShakeStyle) or "rumble"
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.screenShakeStyle = v
				end,
			},
			outgoingCritDamageShockwaveIntensity = {
				type  = "range",
				name  = L["Shockwave Intensity"],
				order = 26,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "Shockwave" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.shockwaveIntensity) == "number" then return cf.shockwaveIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shockwaveIntensity) == "number") and gf.shockwaveIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.shockwaveIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageIgniteIntensity = {
				type  = "range",
				name  = L["Ignite Intensity"],
				order = 27,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "Ignite" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.igniteIntensity) == "number" then return cf.igniteIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.igniteIntensity) == "number") and gf.igniteIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.igniteIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageChromaticIntensity = {
				type  = "range",
				name  = L["Chromatic Intensity"],
				order = 28,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "Chromatic" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.chromaticIntensity) == "number" then return cf.chromaticIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.chromaticIntensity) == "number") and gf.chromaticIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.chromaticIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageStompIntensity = {
				type  = "range",
				name  = L["Stomp Intensity"],
				order = 29,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "Stomp" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.stompIntensity) == "number" then return cf.stompIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.stompIntensity) == "number") and gf.stompIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.stompIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageScreenPunchIntensity = {
				type  = "range",
				name  = L["ScreenPunch Intensity"],
				order = 30,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "ScreenPunch" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.screenPunchIntensity) == "number" then return cf.screenPunchIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.screenPunchIntensity) == "number") and gf.screenPunchIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.screenPunchIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageShatterIntensity = {
				type  = "range",
				name  = L["Shatter Intensity"],
				order = 31,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "Shatter" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.shatterIntensity) == "number" then return cf.shatterIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shatterIntensity) == "number") and gf.shatterIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.shatterIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageAfterimageIntensity = {
				type  = "range",
				name  = L["Afterimage Intensity"],
				order = 32,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "Afterimage" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.afterimageIntensity) == "number" then return cf.afterimageIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.afterimageIntensity) == "number") and gf.afterimageIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.afterimageIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageRumbleIntensity = {
				type  = "range",
				name  = L["Rumble Intensity"],
				order = 33,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "damage") ~= "Rumble" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					if type(cf) == "table" and type(cf.rumbleIntensity) == "number" then return cf.rumbleIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.rumbleIntensity) == "number") and gf.rumbleIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.rumbleIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageFontOutline = {
				type   = "select",
				name   = L["Crit Outline"],
				desc   = L["Outline style for outgoing critical damage text."],
				order = 15,
				values = { None = "None", Thin = "Thin", Thick = "Thick", Monochrome = "Monochrome" },
				get    = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return (cf and cf.outline) or "Thick"
				end,
				set    = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.outline = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageFontScale = {
				type  = "range",
				name  = L["Crit Scale"],
				desc  = L["Scale multiplier vs normal font size."],
				order = 14,
				min   = 1.0,
				max   = 3.0,
				step  = 0.1,
				disabled = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return not (type(cf) == "table" and cf.useScale == true)
				end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.critFont
					return (cf and cf.scale) or 1.5
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.critFont = ZSBT.db.profile.outgoing.critDamage.critFont or {}
					ZSBT.db.profile.outgoing.critDamage.critFont.scale = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritDamageColor = {
				type  = "color",
				name  = L["Crit Damage Color"],
				desc  = L["Color for outgoing critical damage."],
				order = 16,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return c and c.useSchoolColors == true
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					local col = c and c.color
					if type(col) ~= "table" then return 1, 1, 0 end
					return col.r or 1, col.g or 1, col.b or 0
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.color = { r = r, g = g, b = b }
				end,
			},
			outgoingCritDamageSchoolColors = {
				type  = "toggle",
				name  = L["Inherit Damage School Colors"],
				desc  = L["Color outgoing critical damage by damage school (Fire, Shadow, etc.) instead of the fixed crit color."],
				width = "full",
				order = 17,
				disabled = function()
					local cap = ZSBT.GetUnitCombatCapabilities
					if type(cap) ~= "function" then return false end
					local c = cap()
					return c and c.hasSchool == false
				end,
				get   = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return c and c.useSchoolColors == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.useSchoolColors = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			critDamageEnabled = {
				type  = "toggle",
				name  = L["Route Outgoing Crit Damage to a Different Scroll Area"],
				desc  = L["If enabled, outgoing critical damage uses the crit scroll area below."],
				width = "full",
				order = 21,
				get   = function() return ZSBT.db.profile.outgoing.critDamage and ZSBT.db.profile.outgoing.critDamage.enabled == true end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.enabled = v and true or false
				end,
			},
			critDamageScrollArea = {
				type   = "select",
				name   = L["Crit Damage Scroll Area"],
				desc   = L["Scroll area to use for outgoing critical damage when routing is enabled."],
				order = 22,
				values = function() return ZSBT.GetScrollAreaNames() end,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return not (c and c.enabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return (c and type(c.scrollArea) == "string" and c.scrollArea ~= "") and c.scrollArea or "Outgoing"
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.scrollArea = v
				end,
			},
			critDamageSticky = {
				type  = "toggle",
				name  = L["Sticky Crit Damage (slightly bigger + longer)"],
				desc  = L["Makes outgoing critical damage feel more impactful by slightly increasing size and on-screen duration."],
				width = "full",
				order = 23,
				get   = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return c == nil or c.sticky ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.sticky = v and true or false
				end,
			},
			critDamageStickyJiggle = {
				type  = "toggle",
				name  = L["Sticky Jiggle (shake)"],
				desc  = L["When Sticky is enabled, also apply the shake/jiggle animation. Disable this if you want Sticky sizing/placement without shaking."],
				width = "full",
				order = 24,
				hidden = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					if not (c == nil or c.sticky ~= false) then return true end
					return critBucketAnim("outgoing", "damage") ~= "Pow"
				end,
				get   = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return c == nil or c.stickyJiggle ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.stickyJiggle = v and true or false
				end,
			},
			critDamageSoundEnabled = {
				type = "toggle",
				name = L["Play a Sound on Outgoing Crit Damage"],
				desc = L["Plays a sound when you land a critical hit."],
				width = "full",
				order = 51,
				get = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return c and c.soundEnabled == true
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.soundEnabled = v and true or false
				end,
			},
			critDamageSound = {
				type = "select",
				name = L["Crit Damage Sound"],
				desc = L["Sound to play when an outgoing crit damage triggers."],
				order = 52,
				values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return (c and type(c.sound) == "string" and c.sound ~= "") and c.sound or "None"
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.sound = v
				end,
			},
			critDamageSoundTest = {
				type = "execute",
				name = L["Test Crit Damage Sound"],
				order = 53,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return not (c and c.soundEnabled == true)
				end,
				func = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					if c and ZSBT.PlayLSMSound then
						ZSBT.PlayLSMSound(c.sound)
					end
				end,
			},
			critDamageMinSoundAmount = {
				type = "range",
				name = L["Minimum Crit Damage Amount (sound)"],
				desc = L["Only play the crit sound when the crit amount is at or above this value. In instances, the exact amount may be unavailable."],
				order = 54,
				min = 0,
				max = 999999,
				softMax = 250000,
				step = 100,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return (c and tonumber(c.minSoundAmount)) or 0
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.minSoundAmount = tonumber(v) or 0
				end,
			},
			critDamageInstanceSoundMode = {
				type = "select",
				name = L["Instances: When amount is unavailable (damage)"],
				desc = L["In dungeons/raids, crit amounts can be protected/secret. Choose how crit sounds behave when the amount can't be safely compared."],
				order = 55,
				values = function()
					return {
						["Any Crit"] = L["Any Crit"],
						["Only when amount is known"] = L["Only when amount is known"],
					}
				end,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critDamage
					return (c and type(c.instanceSoundMode) == "string" and c.instanceSoundMode ~= "") and c.instanceSoundMode or L["Only when amount is known"]
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critDamage = ZSBT.db.profile.outgoing.critDamage or {}
					ZSBT.db.profile.outgoing.critDamage.instanceSoundMode = v
				end,
			},

            ----------------------------------------------------------------
            -- Outgoing Crit Font Override
            ----------------------------------------------------------------

            ----------------------------------------------------------------
            -- Outgoing Healing
            ----------------------------------------------------------------
            headerHealing = {
                type  = "header",
                name  = L["Outgoing Healing"],
                order = 10,
            },
            healingEnabled = {
                type  = "toggle",
                name  = L["Show Outgoing Healing"],
                desc  = L["Display healing done by your character."],
                width = "full",
                order = 11,
                get   = function() return ZSBT.db.profile.outgoing.healing.enabled end,
                set   = function(_, val) ZSBT.db.profile.outgoing.healing.enabled = val end,
            },
            healingScrollArea = {
                type   = "select",
                name   = L["Scroll Area"],
                desc   = L["Which scroll area displays outgoing healing."],
                order  = 12,
                values = function() return ZSBT.GetScrollAreaNames() end,
                get    = function() return ZSBT.db.profile.outgoing.healing.scrollArea end,
                set    = function(_, val) ZSBT.db.profile.outgoing.healing.scrollArea = val end,
            },
            showOverheal = {
                type  = "toggle",
                name  = L["Show Overhealing (may be limited)"],
                desc  = L["Display overhealing amounts. On modern WoW, overheal data may be unavailable for some events."],
                width = "full",
                order = 13,
                get   = function() return ZSBT.db.profile.outgoing.healing.showOverheal end,
                set   = function(_, val) ZSBT.db.profile.outgoing.healing.showOverheal = val end,
            },
            healingMinThreshold = {
                type    = "range",
                name    = L["Minimum Healing Threshold"],
                desc    = L["Suppress outgoing heals below this value (0 = show all)."],
                order   = 14,
                min     = 0,
                max     = 15000,
                softMax = 3000,
                step    = 50,
                get     = function() return ZSBT.db.profile.outgoing.healing.minThreshold end,
                set     = function(_, val) ZSBT.db.profile.outgoing.healing.minThreshold = val end,
            },
			headerCritsSplitHealing = {
				type  = "header",
				name  = L["Outgoing Crit Heals"],
				order = 5,
			},
			outgoingCritHealingFontEnabled = {
				type  = "toggle",
				name  = L["Override Crit Font (Outgoing Crit Heals)"],
				desc  = L["If enabled, outgoing critical heals use this crit font instead of the Global Crit Font."],
				order = 10,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return type(cf) == "table" and cf.enabled == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.enabled = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingFontFace = {
				type   = "select",
				name   = L["Crit Font Face"],
				desc   = L["Font used for outgoing critical heals."],
				order = 11,
				values = function() return ZSBT.BuildFontDropdown() end,
				disabled = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				hidden = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				get    = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return cf and cf.face or "__use_master__"
				end,
				set    = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					if val == "__use_master__" then
						ZSBT.db.profile.outgoing.critHealing.critFont.face = nil
					else
						ZSBT.db.profile.outgoing.critHealing.critFont.face = val
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingFontSize = {
				type  = "range",
				name  = L["Crit Font Size"],
				desc  = L["Font size for outgoing critical heal text."],
				order = 13,
				min   = ZSBT.FONT_SIZE_MIN,
				max   = 48,
				step  = 1,
				disabled = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return type(cf) == "table" and cf.useScale == true
				end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return (cf and cf.size) or 28
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.size = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingUseScale = {
				type  = "toggle",
				name  = L["Use Crit Scale (instead of fixed size)"],
				desc  = L["When enabled, crit size is derived from your normal font size using Crit Scale."],
				order = 12,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return cf and cf.useScale == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.useScale = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingAnim = {
				type   = "select",
				name   = L["Crit Animation"],
				desc   = L["Choose how crits animate. Pow/Slam/Shockwave/Ignite/Chromatic/Stomp/ScreenPunch/Shatter/Afterimage/Rumble are centered (sticky-style). Use Scroll Area Animation makes crits follow the scroll area's normal flow."],
				order = 25,
				values = { Pow = L["Pow (Sticky)"], Slam = L["Slam (Impact)"], Shockwave = "Shockwave", Ignite = "Ignite", Chromatic = "Chromatic", Stomp = "Stomp", ScreenPunch = "ScreenPunch", Shatter = "Shatter", Afterimage = "Afterimage", Rumble = "Rumble", Area = L["Use Scroll Area Animation"] },
				get    = function() return critBucketAnim("outgoing", "heal") end,
				set    = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.anim = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingShockwaveIntensity = {
				type  = "range",
				name  = L["Shockwave Intensity"],
				order = 26,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "Shockwave" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.shockwaveIntensity) == "number" then return cf.shockwaveIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shockwaveIntensity) == "number") and gf.shockwaveIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.shockwaveIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingIgniteIntensity = {
				type  = "range",
				name  = L["Ignite Intensity"],
				order = 27,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "Ignite" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.igniteIntensity) == "number" then return cf.igniteIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.igniteIntensity) == "number") and gf.igniteIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.igniteIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingChromaticIntensity = {
				type  = "range",
				name  = L["Chromatic Intensity"],
				order = 28,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "Chromatic" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.chromaticIntensity) == "number" then return cf.chromaticIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.chromaticIntensity) == "number") and gf.chromaticIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.chromaticIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingStompIntensity = {
				type  = "range",
				name  = L["Stomp Intensity"],
				order = 29,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "Stomp" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.stompIntensity) == "number" then return cf.stompIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.stompIntensity) == "number") and gf.stompIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.stompIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingScreenPunchIntensity = {
				type  = "range",
				name  = L["ScreenPunch Intensity"],
				order = 30,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "ScreenPunch" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.screenPunchIntensity) == "number" then return cf.screenPunchIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.screenPunchIntensity) == "number") and gf.screenPunchIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.screenPunchIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingShatterIntensity = {
				type  = "range",
				name  = L["Shatter Intensity"],
				order = 31,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "Shatter" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.shatterIntensity) == "number" then return cf.shatterIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shatterIntensity) == "number") and gf.shatterIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.shatterIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingAfterimageIntensity = {
				type  = "range",
				name  = L["Afterimage Intensity"],
				order = 32,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "Afterimage" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.afterimageIntensity) == "number" then return cf.afterimageIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.afterimageIntensity) == "number") and gf.afterimageIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.afterimageIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingRumbleIntensity = {
				type  = "range",
				name  = L["Rumble Intensity"],
				order = 33,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("outgoing", "heal") ~= "Rumble" end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					if type(cf) == "table" and type(cf.rumbleIntensity) == "number" then return cf.rumbleIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.rumbleIntensity) == "number") and gf.rumbleIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.rumbleIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingFontOutline = {
				type   = "select",
				name   = L["Crit Outline"],
				desc   = L["Outline style for outgoing critical heal text."],
				order = 15,
				values = { None = "None", Thin = "Thin", Thick = "Thick", Monochrome = "Monochrome" },
				get    = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return (cf and cf.outline) or "Thick"
				end,
				set    = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.outline = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingFontScale = {
				type  = "range",
				name  = L["Crit Scale"],
				desc  = L["Scale multiplier vs normal font size."],
				order = 14,
				min   = 1.0,
				max   = 3.0,
				step  = 0.1,
				disabled = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return not (type(cf) == "table" and cf.useScale == true)
				end,
				get   = function()
					local cf = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.critFont
					return (cf and cf.scale) or 1.5
				end,
				set   = function(_, val)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.critFont = ZSBT.db.profile.outgoing.critHealing.critFont or {}
					ZSBT.db.profile.outgoing.critHealing.critFont.scale = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingColor = {
				type  = "color",
				name  = L["Crit Heal Color"],
				desc  = L["Color for outgoing critical heals."],
				order = 16,
				get = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					local col = c and c.color
					if type(col) ~= "table" then return 0.2, 1, 0.4 end
					return col.r or 0.2, col.g or 1, col.b or 0.4
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.color = { r = r, g = g, b = b }
				end,
			},
			outgoingCritHealingScreenShake = {
				type  = "toggle",
				name  = L["Screen Shake"],
				desc  = L["Outgoing heal crits jolt the camera at the moment of impact — a small decaying yaw shake."],
				order = 40,
				width = "full",
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critHealing
					return cd and cd.screenShake == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.screenShake = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingScreenShakeAmp = {
				type  = "range",
				name  = L["Shake Strength"],
				desc  = L["Camera yaw amplitude in degrees — keep it low so it never fights mouse-look."],
				order = 41, min = 0.1, max = 2.0, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.outgoing.critHealing
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critHealing
					return (cd and cd.screenShakeAmp) or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.screenShakeAmp = v
				end,
			},
			outgoingCritHealingScreenShakeDur = {
				type  = "range",
				name  = L["Shake Duration"],
				desc  = L["How long each crit's camera shake lasts."],
				order = 42, min = 0.1, max = 0.6, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.outgoing.critHealing
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critHealing
					return (cd and cd.screenShakeDur) or 0.25
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.screenShakeDur = v
				end,
			},
			outgoingCritHealingScreenShakeStyle = {
				type  = "select",
				name  = L["Shake Style"],
				desc  = L["Rumble is the classic left-right wobble. Jolt is a single punch that springs back. Shudder is a noisy vibration. Kick dips the camera downward at impact."],
				order = 40.5,
				values = { rumble = L["Rumble"], jolt = L["Jolt"], shudder = L["Shudder"], kick = L["Kick"] },
				disabled = function()
					local cd = ZSBT.db.profile.outgoing.critHealing
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.outgoing.critHealing
					return (cd and cd.screenShakeStyle) or "rumble"
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.screenShakeStyle = v
				end,
			},
			outgoingCritHealingImpactFx = {
				type  = "toggle",
				name  = L["Impact FX"],
				desc  = L["Play a school-themed sprite burst at the moment of impact — flames, leaves, wisps, sparkles or bubbles."],
				order = 43,
				hidden = function()
					local a = critBucketAnim("outgoing", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.outgoing.critHealing
						and ZSBT.db.profile.outgoing.critHealing.impactFx == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.impactFx = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			outgoingCritHealingImpactFxStyle = {
				type   = "select",
				name   = L["Impact FX Style"],
				desc   = L["Which sprite burst plays at the moment of impact — by school uses the heal's own school, or force a specific animation."],
				order = 44,
				hidden = function()
					local a = critBucketAnim("outgoing", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				values = { sparkle = L["Sparkle"], holy = L["Glow & Sparkles"], nature = L["Leaves"], bubbles = L["Bubbles"], sheen = L["Border Glow"] },
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFx == true)
				end,
				get    = function()
					local st = ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFxStyle
					if st == "splash" then st = "bubbles" end
					return (st == "sparkle" or st == "holy" or st == "nature" or st == "bubbles" or st == "sheen") and st or "holy"
				end,
				set    = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.impactFxStyle = (v == "sparkle" or v == "holy" or v == "nature" or v == "bubbles" or v == "sheen") and v or "holy"
				end,
			},
			outgoingCritHealingImpactFxScale = {
				type  = "range",
				name  = L["Impact FX Scale"],
				desc  = L["Size of the sprites relative to the crit text."],
				order = 45, min = 0.5, max = 3.0, step = 0.05,
				hidden = function()
					local a = critBucketAnim("outgoing", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFx == true)
				end,
				get   = function()
					return (ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFxScale) or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.impactFxScale = v
				end,
			},
			outgoingCritHealingImpactFxDur = {
				type  = "range",
				name  = L["Impact FX Duration"],
				desc  = L["How long the sprite burst lasts."],
				order = 46, min = 0.3, max = 3.0, step = 0.05,
				hidden = function()
					local a = critBucketAnim("outgoing", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFx == true)
				end,
				get   = function()
					return (ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFxDur) or 1.3
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.impactFxDur = v
				end,
			},
			outgoingCritHealingImpactFxAlpha = {
				type  = "range",
				name  = L["Impact FX Opacity"],
				desc  = L["Opacity of the sprite burst."],
				order = 47, min = 0.1, max = 1.0, step = 0.05,
				hidden = function()
					local a = critBucketAnim("outgoing", "heal")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				disabled = function()
					return not (ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFx == true)
				end,
				get   = function()
					return (ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.impactFxAlpha) or 0.95
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.impactFxAlpha = v
				end,
			},
			critHealingEnabled = {
				type  = "toggle",
				name  = L["Route Outgoing Crit Heals to a Different Scroll Area"],
				desc  = L["If enabled, outgoing critical heals use the crit scroll area below."],
				width = "full",
				order = 21,
				get   = function() return ZSBT.db.profile.outgoing.critHealing and ZSBT.db.profile.outgoing.critHealing.enabled == true end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.enabled = v and true or false
				end,
			},
			critHealingScrollArea = {
				type   = "select",
				name   = L["Crit Heal Scroll Area"],
				desc   = L["Scroll area to use for outgoing critical heals when routing is enabled."],
				order = 22,
				values = function() return ZSBT.GetScrollAreaNames() end,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return not (c and c.enabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return (c and type(c.scrollArea) == "string" and c.scrollArea ~= "") and c.scrollArea or "Outgoing"
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.scrollArea = v
				end,
			},
			critHealingSticky = {
				type  = "toggle",
				name  = L["Sticky Crit Heals (slightly bigger + longer)"],
				desc  = L["Makes outgoing critical heals feel more impactful by slightly increasing size and on-screen duration."],
				width = "full",
				order = 23,
				get   = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return c == nil or c.sticky ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.sticky = v and true or false
				end,
			},
			critHealingStickyJiggle = {
				type  = "toggle",
				name  = L["Sticky Jiggle (shake)"],
				desc  = L["When Sticky is enabled, also apply the shake/jiggle animation. Disable this if you want Sticky sizing/placement without shaking."],
				width = "full",
				order = 24,
				hidden = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					if not (c == nil or c.sticky ~= false) then return true end
					return critBucketAnim("outgoing", "heal") ~= "Pow"
				end,
				get   = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return c == nil or c.stickyJiggle ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.stickyJiggle = v and true or false
				end,
			},
			critHealingSoundEnabled = {
				type = "toggle",
				name = L["Play a Sound on Outgoing Crit Heals"],
				desc = L["Plays a sound when you land a critical heal."],
				width = "full",
				order = 51,
				get = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return c and c.soundEnabled == true
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.soundEnabled = v and true or false
				end,
			},
			critHealingSound = {
				type = "select",
				name = L["Crit Heal Sound"],
				desc = L["Sound to play when an outgoing crit heal triggers."],
				order = 52,
				values = function() return (ZSBT.BuildSoundDropdown and ZSBT.BuildSoundDropdown()) or { ["None"] = L["None"] } end,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return (c and type(c.sound) == "string" and c.sound ~= "") and c.sound or "None"
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.sound = v
				end,
			},
			critHealingSoundTest = {
				type = "execute",
				name = L["Test Crit Heal Sound"],
				order = 53,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return not (c and c.soundEnabled == true)
				end,
				func = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					if c and ZSBT.PlayLSMSound then
						ZSBT.PlayLSMSound(c.sound)
					end
				end,
			},
			critHealingMinSoundAmount = {
				type = "range",
				name = L["Minimum Crit Heal Amount (sound)"],
				desc = L["Only play the crit sound when the crit amount is at or above this value. In instances, the exact amount may be unavailable."],
				order = 54,
				min = 0,
				max = 999999,
				softMax = 250000,
				step = 100,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return (c and tonumber(c.minSoundAmount)) or 0
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.minSoundAmount = tonumber(v) or 0
				end,
			},
			critHealingInstanceSoundMode = {
				type = "select",
				name = L["Instances: When amount is unavailable (heals)"],
				desc = L["In dungeons/raids, crit amounts can be protected/secret. Choose how crit sounds behave when the amount can't be safely compared."],
				order = 55,
				values = function()
					return {
						["Any Crit"] = L["Any Crit"],
						["Only when amount is known"] = L["Only when amount is known"],
					}
				end,
				disabled = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return not (c and c.soundEnabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.outgoing.critHealing
					return (c and type(c.instanceSoundMode) == "string" and c.instanceSoundMode ~= "") and c.instanceSoundMode or L["Only when amount is known"]
				end,
				set = function(_, v)
					ZSBT.db.profile.outgoing.critHealing = ZSBT.db.profile.outgoing.critHealing or {}
					ZSBT.db.profile.outgoing.critHealing.instanceSoundMode = v
				end,
			},

            ----------------------------------------------------------------
            -- UI/UX Validation Harness (Capture + Replay)
            ----------------------------------------------------------------
            headerProbe = {
                type  = "header",
                name  = L["Outgoing Diagnostics (UI Test)"],
                order = 20,
            },
            probeReport = {
                type  = "description",
                name  = reportLine,
                order = 21,
                width = "full",
                fontSize = "medium",
            },
            probeStart45 = {
                type  = "execute",
                name  = L["Capture 45s"],
                desc  = L["Capture real outgoing CLEU events for 45 seconds and emit them live."],
                order = 22,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.OutgoingProbe
                    if p and p.StartCapture then p:StartCapture(45) end
                end,
            },
            probeStart90 = {
                type  = "execute",
                name  = L["Capture 90s"],
                desc  = L["Longer capture to reliably observe at least one natural auto-attack crit."],
                order = 23,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.OutgoingProbe
                    if p and p.StartCapture then p:StartCapture(90) end
                end,
            },
            probeStop = {
                type  = "execute",
                name  = L["Stop Capture"],
                desc  = L["Stop capture early."],
                order = 24,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.OutgoingProbe
                    if p and p.StopCapture then p:StopCapture(false) end
                end,
            },
            probeReplay1 = {
                type  = "execute",
                name  = L["Replay (1x)"],
                desc  = L["Replay the captured sample through display routing."],
                order = 25,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.OutgoingProbe
                    if p and p.Replay then p:Replay(1.0) end
                end,
            },
            probeReplay2 = {
                type  = "execute",
                name  = L["Replay (2x)"],
                desc  = L["Replay faster."],
                order = 26,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.OutgoingProbe
                    if p and p.Replay then p:Replay(2.0) end
                end,
            },
            probeStopReplay = {
                type  = "execute",
                name  = L["Stop Replay"],
                desc  = L["Stop replay early."],
                order = 27,
                func  = function()
                    local p = ZSBT.Core and ZSBT.Core.OutgoingProbe
                    if p and p.StopReplay then p:StopReplay(false) end
                end,
            },
        }),
    }
end

------------------------------------------------------------------------
-- TAB 6: PETS
-- Pet damage display configuration.
------------------------------------------------------------------------
-- Incoming pet crits get the same option surface as outgoing — the
-- generator binds the standard crit-bucket controls to
-- pets[bucketKey] under prefix-prefixed arg names so _harvestPetArgs
-- splits them into Crits > Incoming Pet Crits.
local function BuildPetCritArgs(prefix, bucketKey, animKind)
	local function getB() return ZSBT.db.profile.pets[bucketKey] end
	local function putB()
		ZSBT.db.profile.pets[bucketKey] = ZSBT.db.profile.pets[bucketKey] or {}
		return ZSBT.db.profile.pets[bucketKey]
	end
	local function getF() local b = getB(); return b and b.critFont end
	local function putF()
		local b = putB()
		b.critFont = b.critFont or {}
		return b.critFont
	end
	local function notify() LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT") end
	local IMPACT = { Pow = true, Slam = true, ScreenPunch = true, Stomp = true, DropSlam = true }
	local function anim() return critBucketAnim("pets", animKind) end
	local function impactHidden() return not IMPACT[anim()] end
	local function fxOff() local b = getB(); return not (b and b.impactFx == true) end
	local function shakeOff() local b = getB(); return not (b and b.screenShake == true) end
	local function fontOff() local f = getF(); return not (type(f) == "table" and f.enabled == true) end
	local args = {}

	args[prefix .. "Color"] = {
		type = "color", name = L["Incoming Pet Crit Color"],
		desc = L["Color for incoming pet damage crits."], order = 16,
		disabled = function()
			if ZSBT.db.profile.pets.enabled ~= true then return true end
			local c = getB(); return c and c.useSchoolColors == true
		end,
		get = function()
			local col = (getB() and getB().color) or ZSBT.db.profile.pets.incomingDamageCritColor
			if type(col) ~= "table" then return 1, 0.8, 0.2 end
			return col.r or 1, col.g or 0.8, col.b or 0.2
		end,
		set = function(_, r, g, b) putB().color = { r = r, g = g, b = b } end,
	}
	args[prefix .. "SchoolColors"] = {
		type = "toggle", name = L["Inherit Damage School Colors"],
		desc = L["Color incoming pet damage crits by damage school (Fire, Shadow, etc.) instead of the fixed crit color."],
		order = 17, width = "full",
		disabled = function() return ZSBT.db.profile.pets.enabled ~= true end,
		get = function() local b = getB(); return b and b.useSchoolColors == true end,
		set = function(_, v) putB().useSchoolColors = v and true or false; notify() end,
	}
	args[prefix .. "Enabled"] = {
		type = "toggle", name = L["Route Incoming Pet Crits to a Different Scroll Area"],
		desc = L["If enabled, incoming pet crits use the crit scroll area below."],
		width = "full", order = 21,
		get = function() local b = getB(); return b and b.enabled == true end,
		set = function(_, v) putB().enabled = v and true or false end,
	}
	args[prefix .. "ScrollArea"] = {
		type = "select", name = L["Pet Crit Scroll Area"],
		desc = L["Scroll area to use for incoming pet crits when routing is enabled."],
		order = 22, values = function() return ZSBT.GetScrollAreaNames() end,
		disabled = function() local b = getB(); return not (b and b.enabled == true) end,
		get = function()
			local b = getB()
			return (b and type(b.scrollArea) == "string" and b.scrollArea ~= "")
				and b.scrollArea or "Pet Incoming"
		end,
		set = function(_, v) putB().scrollArea = v end,
	}
	args[prefix .. "Sticky"] = {
		type = "toggle", name = L["Sticky Pet Crits (slightly bigger + longer)"],
		desc = L["Makes incoming pet crits feel more impactful by slightly increasing size and on-screen duration."],
		width = "full", order = 23,
		get = function() local b = getB(); return b == nil or b.sticky ~= false end,
		set = function(_, v) putB().sticky = v and true or false end,
	}
	args[prefix .. "StickyJiggle"] = {
		type = "toggle", name = L["Sticky Jiggle (shake)"],
		desc = L["When Sticky is enabled, also apply the shake/jiggle animation. Disable this if you want Sticky sizing/placement without shaking."],
		width = "full", order = 24,
		hidden = function()
			local b = getB()
			if not (b == nil or b.sticky ~= false) then return true end
			return anim() ~= "Pow"
		end,
		get = function() local b = getB(); return b == nil or b.stickyJiggle ~= false end,
		set = function(_, v) putB().stickyJiggle = v and true or false end,
	}
	args[prefix .. "FontEnabled"] = {
		type = "toggle", name = L["Override Crit Font (Incoming Pet Crits)"],
		desc = L["If enabled, incoming pet crits use this crit font instead of the Global Crit Font."],
		order = 10, width = "full",
		get = function() local f = getF(); return type(f) == "table" and f.enabled == true end,
		set = function(_, v) putF().enabled = v and true or false; notify() end,
	}
	args[prefix .. "FontFace"] = {
		type = "select", name = L["Crit Font Face"],
		desc = L["Font used for incoming pet crits."], order = 11,
		values = function() return ZSBT.BuildFontDropdown() end,
		disabled = fontOff, hidden = fontOff,
		get = function() local f = getF(); return (f and f.face) or "__use_master__" end,
		set = function(_, v)
			putF().face = (v ~= "__use_master__") and v or nil
			notify()
		end,
	}
	args[prefix .. "FontSize"] = {
		type = "range", name = L["Crit Font Size"],
		desc = L["Font size for incoming pet crit text."], order = 13,
		min = ZSBT.FONT_SIZE_MIN, max = 48, step = 1,
		disabled = function() local f = getF(); return type(f) == "table" and f.useScale == true end,
		get = function() local f = getF(); return (f and f.size) or 28 end,
		set = function(_, v) putF().size = v; notify() end,
	}
	args[prefix .. "UseScale"] = {
		type = "toggle", name = L["Use Crit Scale (instead of fixed size)"],
		desc = L["When enabled, incoming pet crit size is derived from your normal font size using Crit Scale."],
		order = 12, width = "full",
		get = function() local f = getF(); return f and f.useScale == true end,
		set = function(_, v) putF().useScale = v and true or false; notify() end,
	}
	args[prefix .. "FontScale"] = {
		type = "range", name = L["Crit Scale"],
		desc = L["Scale multiplier vs normal font size."], order = 14,
		min = 1.0, max = 3.0, step = 0.1,
		disabled = function() local f = getF(); return not (type(f) == "table" and f.useScale == true) end,
		get = function() local f = getF(); return (f and f.scale) or 1.5 end,
		set = function(_, v) putF().scale = v; notify() end,
	}
	args[prefix .. "FontOutline"] = {
		type = "select", name = L["Crit Outline"],
		desc = L["Outline style for incoming pet crit text."], order = 15,
		values = { None = "None", Thin = "Thin", Thick = "Thick", Monochrome = "Monochrome" },
		get = function() local f = getF(); return (f and f.outline) or "Thick" end,
		set = function(_, v) putF().outline = v; notify() end,
	}
	args[prefix .. "Anim"] = {
		type = "select", name = L["Crit Animation"],
		desc = L["Choose how incoming pet crits animate. Pow/Slam/Shockwave/Ignite/Chromatic/Stomp/ScreenPunch/Shatter/Afterimage/Rumble are centered (sticky-style). Use Scroll Area Animation makes crits follow the scroll area's normal flow."],
		order = 25,
		values = { Pow = L["Pow (Sticky)"], Slam = L["Slam (Impact)"], Shockwave = "Shockwave", Ignite = "Ignite", Chromatic = "Chromatic", Stomp = "Stomp", ScreenPunch = "ScreenPunch", Shatter = "Shatter", Afterimage = "Afterimage", Rumble = "Rumble", Area = L["Use Scroll Area Animation"] },
		get = anim,
		set = function(_, v) putF().anim = v; notify() end,
	}
	args[prefix .. "ImpactFxHeader"] = {
		type = "header", name = L["Impact FX"], order = 34, hidden = impactHidden,
	}
	args[prefix .. "ImpactFx"] = {
		type = "toggle", name = L["Impact FX (Crack + Flash)"],
		desc = L["Incoming pet crits pop a screen-crack or splatter decal and flash at the moment of impact."],
		order = 35, width = "full", hidden = impactHidden,
		get = function() local b = getB(); return b and b.impactFx == true end,
		set = function(_, v) putB().impactFx = v and true or false; notify() end,
	}
	args[prefix .. "ImpactFxStyle"] = {
		type = "select", name = L["Impact FX Style"],
		desc = L["Which decal appears at the moment of impact."],
		order = 36, hidden = impactHidden, disabled = fxOff,
		values = { crack = L["Screen Crack"], blood = L["Blood Splatter"], school = L["School Themed"], shadow = L["Corruption"], frost = L["Snowflakes"], embers = L["Embers"], arcane = L["Arcane Motes"], holy = L["Glow & Sparkles"], nature = L["Leaves"] },
		get = function() local b = getB(); return (b and b.impactFxStyle) or "crack" end,
		set = function(_, v)
			putB().impactFxStyle = (v == "blood" or v == "school" or v == "shadow" or v == "frost" or v == "embers" or v == "arcane" or v == "holy" or v == "nature") and v or "crack"
		end,
	}
	args[prefix .. "ImpactFxScale"] = {
		type = "range", name = L["Impact FX Scale"],
		desc = L["Size of the decal relative to the crit text."],
		order = 37, min = 0.5, max = 3.0, step = 0.05,
		hidden = impactHidden, disabled = fxOff,
		get = function() local b = getB(); return (b and b.impactFxScale) or 1.0 end,
		set = function(_, v) putB().impactFxScale = v end,
	}
	args[prefix .. "ImpactFxDur"] = {
		type = "range", name = L["Impact FX Duration"],
		desc = L["How long the decal lingers before fading out."],
		order = 38, min = 0.3, max = 3.0, step = 0.1,
		hidden = impactHidden, disabled = fxOff,
		get = function() local b = getB(); return (b and b.impactFxDur) or 1.3 end,
		set = function(_, v) putB().impactFxDur = v end,
	}
	args[prefix .. "ImpactFxAlpha"] = {
		type = "range", name = L["Impact FX Opacity"],
		desc = L["Peak darkness of the decal."],
		order = 39, min = 0.1, max = 1.0, step = 0.05,
		hidden = impactHidden, disabled = fxOff,
		get = function() local b = getB(); return (b and b.impactFxAlpha) or 0.95 end,
		set = function(_, v) putB().impactFxAlpha = v end,
	}
	args[prefix .. "ScreenShake"] = {
		type = "toggle", name = L["Screen Shake"],
		desc = L["Incoming pet crits jolt the camera at the moment of impact — a small decaying yaw shake."],
		order = 40, width = "full",
		get = function() local b = getB(); return b and b.screenShake == true end,
		set = function(_, v) putB().screenShake = v and true or false; notify() end,
	}
	args[prefix .. "ScreenShakeAmp"] = {
		type = "range", name = L["Shake Strength"],
		desc = L["Camera yaw amplitude in degrees — keep it low so it never fights mouse-look."],
		order = 41, min = 0.1, max = 2.0, step = 0.05, disabled = shakeOff,
		get = function() local b = getB(); return (b and b.screenShakeAmp) or 1.0 end,
		set = function(_, v) putB().screenShakeAmp = v end,
	}
	args[prefix .. "ScreenShakeDur"] = {
		type = "range", name = L["Shake Duration"],
		desc = L["How long each crit's camera shake lasts."],
		order = 42, min = 0.1, max = 0.6, step = 0.05, disabled = shakeOff,
		get = function() local b = getB(); return (b and b.screenShakeDur) or 0.25 end,
		set = function(_, v) putB().screenShakeDur = v end,
	}
	args[prefix .. "ScreenShakeStyle"] = {
		type = "select", name = L["Shake Style"],
		desc = L["Rumble is the classic left-right wobble. Jolt is a single punch that springs back. Shudder is a noisy vibration. Kick dips the camera downward at impact."],
		order = 40.5, disabled = shakeOff,
		values = { rumble = L["Rumble"], jolt = L["Jolt"], shudder = L["Shudder"], kick = L["Kick"] },
		get = function() local b = getB(); return (b and b.screenShakeStyle) or "rumble" end,
		set = function(_, v) putB().screenShakeStyle = v end,
	}

	local INTENSITY = {
		{ "ShockwaveIntensity",   "Shockwave",   "Shockwave Intensity",   26 },
		{ "IgniteIntensity",      "Ignite",      "Ignite Intensity",      27 },
		{ "ChromaticIntensity",   "Chromatic",   "Chromatic Intensity",   28 },
		{ "StompIntensity",       "Stomp",       "Stomp Intensity",       29 },
		{ "ScreenPunchIntensity", "ScreenPunch", "ScreenPunch Intensity", 30 },
		{ "ShatterIntensity",     "Shatter",     "Shatter Intensity",     31 },
		{ "AfterimageIntensity",  "Afterimage",  "Afterimage Intensity",  32 },
		{ "RumbleIntensity",      "Rumble",      "Rumble Intensity",      33 },
	}
	for _, d in ipairs(INTENSITY) do
		local argName, animId, label, ord = d[1], d[2], d[3], d[4]
		local field = argName:sub(1, 1):lower() .. argName:sub(2)
		args[prefix .. argName] = {
			type = "range", name = L[label], order = ord,
			min = 0, max = 3.0, step = 0.1,
			hidden = function() return anim() ~= animId end,
			get = function()
				local f = getF()
				if type(f) == "table" and type(f[field]) == "number" then return f[field] end
				local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
				return (type(gf) == "table" and type(gf[field]) == "number") and gf[field] or 1.0
			end,
			set = function(_, v) putF()[field] = v; notify() end,
		}
	end
	return args
end

function ZSBT.BuildTab_Pets()
	local args = {
            headerPets = {
                type  = "header",
                name  = L["Outgoing Pet Damage"],
                order = 1,
            },
            enabled = {
                type  = "toggle",
                name  = L["Show Outgoing Pet Damage"],
                desc  = L["Display damage dealt by your pets and guardians."],
                width = "full",
                order = 2,
                get   = function() return ZSBT.db.profile.pets.enabled end,
                set   = function(_, val) ZSBT.db.profile.pets.enabled = val end,
            },
            scrollArea = {
                type   = "select",
                name   = L["Scroll Area"],
                desc   = L["Which scroll area displays pet damage."],
                order  = 3,
                values = function() return ZSBT.GetScrollAreaNames() end,
                get    = function() return ZSBT.db.profile.pets.scrollArea end,
                set    = function(_, val) ZSBT.db.profile.pets.scrollArea = val end,
            },
            aggregation = {
                type   = "select",
                name   = L["Aggregation Style"],
                desc   = L["How pet damage is labeled."],
                order  = 4,
                values = ZSBT.ValuesFromKeys(ZSBT.PET_AGGREGATION),
                get    = function() return ZSBT.db.profile.pets.aggregation end,
                set    = function(_, val) ZSBT.db.profile.pets.aggregation = val end,
            },
            minThreshold = {
                type    = "range",
                name    = L["Minimum Outgoing Pet Damage Threshold"],
                desc    = L["Suppress pet damage below this value (0 = show all)."],
                order   = 5,
                min     = 0,
                max     = 10000,
                softMax = 5000,
                step    = 50,
                get     = function() return ZSBT.db.profile.pets.minThreshold end,
                set     = function(_, val) ZSBT.db.profile.pets.minThreshold = val end,
            },
            showSpellIcons = {
                type  = "toggle",
                name  = L["Show Pet Spell Icons (may be inaccurate)"],
                desc  = L["Display the pet spell's icon next to pet damage (e.g. the imp's Firebolt icon). Attribution on modern WoW can be uncertain, so icons may be wrong. Merged lines show an icon only when all contributors share the same spell."],
                width = "full",
                order = 5.1,
                get   = function() return ZSBT.db.profile.pets.showSpellIcons end,
                set   = function(_, val) ZSBT.db.profile.pets.showSpellIcons = val end,
            },
			outgoingDamageColor = {
				type  = "color",
				name  = L["Outgoing Damage Color"],
				desc  = L["Color for outgoing pet damage (non-crits)."],
				order = 5.2,
				disabled = function() return ZSBT.db.profile.pets.enabled ~= true end,
				get = function()
					local col = ZSBT.db.profile.pets.outgoingDamageColor
					if type(col) ~= "table" then return 1, 1, 1 end
					return col.r or 1, col.g or 1, col.b or 1
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.pets.outgoingDamageColor = { r = r, g = g, b = b }
				end,
			},
			petCritDamageColor = {
				type  = "color",
				name  = L["Outgoing Pet Crit Color"],
				desc  = L["Color for outgoing pet damage crits."],
				order = 16,
				disabled = function()
					if ZSBT.db.profile.pets.enabled ~= true then return true end
					local c = ZSBT.db.profile.pets.critDamage
					return c and c.useSchoolColors == true
				end,
				get = function()
					local cd = ZSBT.db.profile.pets.critDamage
					local col = (cd and cd.color) or ZSBT.db.profile.pets.outgoingCritColor
					if type(col) ~= "table" then return 1, 1, 0 end
					return col.r or 1, col.g or 1, col.b or 0
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.color = { r = r, g = g, b = b }
				end,
			},
			petCritDamageSchoolColors = {
				type  = "toggle",
				name  = L["Inherit Damage School Colors"],
				desc  = L["Color outgoing pet damage crits by damage school (Fire, Shadow, etc.) instead of the fixed crit color."],
				order = 17,
				width = "full",
				disabled = function() return ZSBT.db.profile.pets.enabled ~= true end,
				get   = function()
					local c = ZSBT.db.profile.pets.critDamage
					return c and c.useSchoolColors == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.useSchoolColors = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			mergeWindowSec = {
				type    = "range",
				name    = L["Merge Pet Hits Window (sec)"],
				desc    = L["Merge multiple pet hits that occur within this time window into a single line (0 = off)."],
				order   = 6,
				min     = 0,
				max     = 1.0,
				softMax = 0.5,
				step    = 0.05,
				get     = function() return ZSBT.db.profile.pets.mergeWindowSec or 0 end,
				set     = function(_, val) ZSBT.db.profile.pets.mergeWindowSec = val end,
			},
			showCount = {
				type  = "toggle",
				name  = L["Show Merge Count (xN)"],
				desc  = L["When merging pet hits, show how many hits were combined (xN)."],
				order = 7,
				width = "full",
				get   = function() return ZSBT.db.profile.pets.showCount ~= false end,
				set   = function(_, val) ZSBT.db.profile.pets.showCount = val and true or false end,
			},

			headerPetCrits = {
				type  = "header",
				name  = L["Outgoing Pet Crits"],
				order = 5,
			},
			petCritDamageEnabled = {
				type  = "toggle",
				name  = L["Route Outgoing Pet Crits to a Different Scroll Area"],
				desc  = L["If enabled, outgoing pet crits use the crit scroll area below."],
				width = "full",
				order = 21,
				get   = function()
					local c = ZSBT.db.profile.pets.critDamage
					return c and c.enabled == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.enabled = v and true or false
				end,
			},
			petCritDamageScrollArea = {
				type   = "select",
				name   = L["Pet Crit Scroll Area"],
				desc   = L["Scroll area to use for outgoing pet crits when routing is enabled."],
				order = 22,
				values = function() return ZSBT.GetScrollAreaNames() end,
				disabled = function()
					local c = ZSBT.db.profile.pets.critDamage
					return not (c and c.enabled == true)
				end,
				get = function()
					local c = ZSBT.db.profile.pets.critDamage
					return (c and type(c.scrollArea) == "string" and c.scrollArea ~= "") and c.scrollArea or "Outgoing"
				end,
				set = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.scrollArea = v
				end,
			},
			petCritDamageSticky = {
				type  = "toggle",
				name  = L["Sticky Pet Crits (slightly bigger + longer)"],
				desc  = L["Makes outgoing pet crits feel more impactful by slightly increasing size and on-screen duration."],
				width = "full",
				order = 23,
				get   = function()
					local c = ZSBT.db.profile.pets.critDamage
					return c == nil or c.sticky ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.sticky = v and true or false
				end,
			},
			petCritDamageStickyJiggle = {
				type  = "toggle",
				name  = L["Sticky Jiggle (shake)"],
				desc  = L["When Sticky is enabled, also apply the shake/jiggle animation. Disable this if you want Sticky sizing/placement without shaking."],
				width = "full",
				order = 24,
				hidden = function()
					local c = ZSBT.db.profile.pets.critDamage
					if not (c == nil or c.sticky ~= false) then return true end
					return critBucketAnim("pets", "pet") ~= "Pow"
				end,
				get   = function()
					local c = ZSBT.db.profile.pets.critDamage
					return c == nil or c.stickyJiggle ~= false
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.stickyJiggle = v and true or false
				end,
			},
			petCritDamageFontEnabled = {
				type  = "toggle",
				name  = L["Override Crit Font (Outgoing Pet Crits)"],
				desc  = L["If enabled, outgoing pet crits use this crit font instead of the Global Crit Font."],
				order = 10,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return type(cf) == "table" and cf.enabled == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.enabled = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageFontFace = {
				type   = "select",
				name   = L["Crit Font Face"],
				desc   = L["Font used for outgoing pet crits."],
				order = 11,
				values = function() return ZSBT.BuildFontDropdown() end,
				disabled = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				hidden = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return not (type(cf) == "table" and cf.enabled == true)
				end,
				get    = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return cf and cf.face or "__use_master__"
				end,
				set    = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					if val == "__use_master__" then
						ZSBT.db.profile.pets.critDamage.critFont.face = nil
					else
						ZSBT.db.profile.pets.critDamage.critFont.face = val
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageFontSize = {
				type  = "range",
				name  = L["Crit Font Size"],
				desc  = L["Font size for outgoing pet crit text."],
				order = 13,
				min   = ZSBT.FONT_SIZE_MIN,
				max   = 48,
				step  = 1,
				disabled = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return type(cf) == "table" and cf.useScale == true
				end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return (cf and cf.size) or 28
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.size = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageUseScale = {
				type  = "toggle",
				name  = L["Use Crit Scale (instead of fixed size)"],
				desc  = L["When enabled, pet crit size is derived from your normal font size using Crit Scale."],
				order = 12,
				width = "full",
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return cf and cf.useScale == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.useScale = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageAnim = {
				type   = "select",
				name   = L["Crit Animation"],
				desc   = L["Choose how pet crits animate. Pow/Slam/Shockwave/Ignite/Chromatic/Stomp/ScreenPunch/Shatter/Afterimage/Rumble are centered (sticky-style). Use Scroll Area Animation makes crits follow the scroll area's normal flow."],
				order = 25,
				values = { Pow = L["Pow (Sticky)"], Slam = L["Slam (Impact)"], Shockwave = "Shockwave", Ignite = "Ignite", Chromatic = "Chromatic", Stomp = "Stomp", ScreenPunch = "ScreenPunch", Shatter = "Shatter", Afterimage = "Afterimage", Rumble = "Rumble", Area = L["Use Scroll Area Animation"] },
				get    = function() return critBucketAnim("pets", "pet") end,
				set    = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.anim = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritImpactFxHeader = {
				type   = "header",
				name   = L["Impact FX"],
				order = 34,
				hidden = function()
					local a = critBucketAnim("pets", "pet")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
			},
			petCritDamageImpactFx = {
				type  = "toggle",
				name  = L["Impact FX (Crack + Flash)"],
				desc  = L["Outgoing pet crits pop a screen-crack or splatter decal and flash at the moment of impact."],
				order = 35,
				width = "full",
				hidden = function()
					local a = critBucketAnim("pets", "pet")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.pets.critDamage
						and ZSBT.db.profile.pets.critDamage.impactFx == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.impactFx = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageImpactFxStyle = {
				type   = "select",
				name   = L["Impact FX Style"],
				desc   = L["Which decal appears at the moment of impact."],
				order = 36,
				hidden = function()
					local a = critBucketAnim("pets", "pet")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				values = { crack = L["Screen Crack"], blood = L["Blood Splatter"], school = L["School Themed"], shadow = L["Corruption"], frost = L["Snowflakes"], embers = L["Embers"], arcane = L["Arcane Motes"], holy = L["Glow & Sparkles"], nature = L["Leaves"] },
				disabled = function()
					return not (ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFx == true)
				end,
				get    = function()
					return ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFxStyle or "crack"
				end,
				set    = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.impactFxStyle = (v == "blood" or v == "school" or v == "shadow" or v == "frost" or v == "embers" or v == "arcane" or v == "holy" or v == "nature") and v or "crack"
				end,
			},
			petCritDamageImpactFxScale = {
				type  = "range",
				name  = L["Impact FX Scale"],
				desc  = L["Size of the decal relative to the crit text."],
				order = 37, min = 0.5, max = 3.0, step = 0.05,
				disabled = function()
					return not (ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("pets", "pet")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFxScale or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.impactFxScale = v
				end,
			},
			petCritDamageImpactFxDur = {
				type  = "range",
				name  = L["Impact FX Duration"],
				desc  = L["How long the decal lingers before fading out."],
				order = 38, min = 0.3, max = 3.0, step = 0.1,
				disabled = function()
					return not (ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("pets", "pet")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFxDur or 1.3
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.impactFxDur = v
				end,
			},
			petCritDamageImpactFxAlpha = {
				type  = "range",
				name  = L["Impact FX Opacity"],
				desc  = L["Peak darkness of the decal."],
				order = 39, min = 0.1, max = 1.0, step = 0.05,
				disabled = function()
					return not (ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFx == true)
				end,
				hidden = function()
					local a = critBucketAnim("pets", "pet")
					return not (a == "Pow" or a == "Slam" or a == "ScreenPunch" or a == "Stomp" or a == "DropSlam")
				end,
				get   = function()
					return ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.impactFxAlpha or 0.95
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.impactFxAlpha = v
				end,
			},
			petCritDamageScreenShake = {
				type  = "toggle",
				name  = L["Screen Shake"],
				desc  = L["Pet crits jolt the camera at the moment of impact — a small decaying yaw shake."],
				order = 40,
				width = "full",
				get   = function()
					local cd = ZSBT.db.profile.pets.critDamage
					return cd and cd.screenShake == true
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.screenShake = v and true or false
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageScreenShakeAmp = {
				type  = "range",
				name  = L["Shake Strength"],
				desc  = L["Camera yaw amplitude in degrees — keep it low so it never fights mouse-look."],
				order = 41, min = 0.1, max = 2.0, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.pets.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.pets.critDamage
					return (cd and cd.screenShakeAmp) or 1.0
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.screenShakeAmp = v
				end,
			},
			petCritDamageScreenShakeDur = {
				type  = "range",
				name  = L["Shake Duration"],
				desc  = L["How long each crit's camera shake lasts."],
				order = 42, min = 0.1, max = 0.6, step = 0.05,
				disabled = function()
					local cd = ZSBT.db.profile.pets.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.pets.critDamage
					return (cd and cd.screenShakeDur) or 0.25
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.screenShakeDur = v
				end,
			},
			petCritDamageScreenShakeStyle = {
				type  = "select",
				name  = L["Shake Style"],
				desc  = L["Rumble is the classic left-right wobble. Jolt is a single punch that springs back. Shudder is a noisy vibration. Kick dips the camera downward at impact."],
				order = 40.5,
				values = { rumble = L["Rumble"], jolt = L["Jolt"], shudder = L["Shudder"], kick = L["Kick"] },
				disabled = function()
					local cd = ZSBT.db.profile.pets.critDamage
					return not (cd and cd.screenShake == true)
				end,
				get   = function()
					local cd = ZSBT.db.profile.pets.critDamage
					return (cd and cd.screenShakeStyle) or "rumble"
				end,
				set   = function(_, v)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.screenShakeStyle = v
				end,
			},
			petCritDamageFontOutline = {
				type   = "select",
				name   = L["Crit Outline"],
				desc   = L["Outline style for outgoing pet crit text."],
				order = 15,
				values = { None = "None", Thin = "Thin", Thick = "Thick", Monochrome = "Monochrome" },
				get    = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return (cf and cf.outline) or "Thick"
				end,
				set    = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.outline = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageFontScale = {
				type  = "range",
				name  = L["Crit Scale"],
				desc  = L["Scale multiplier vs normal font size."],
				order = 14,
				min   = 1.0,
				max   = 3.0,
				step  = 0.1,
				disabled = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return not (type(cf) == "table" and cf.useScale == true)
				end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					return (cf and cf.scale) or 1.5
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.scale = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},

			petCritDamageShockwaveIntensity = {
				type  = "range",
				name  = L["Shockwave Intensity"],
				order = 26,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "Shockwave" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.shockwaveIntensity) == "number" then return cf.shockwaveIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shockwaveIntensity) == "number") and gf.shockwaveIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.shockwaveIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageIgniteIntensity = {
				type  = "range",
				name  = L["Ignite Intensity"],
				order = 27,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "Ignite" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.igniteIntensity) == "number" then return cf.igniteIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.igniteIntensity) == "number") and gf.igniteIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.igniteIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageChromaticIntensity = {
				type  = "range",
				name  = L["Chromatic Intensity"],
				order = 28,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "Chromatic" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.chromaticIntensity) == "number" then return cf.chromaticIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.chromaticIntensity) == "number") and gf.chromaticIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.chromaticIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageStompIntensity = {
				type  = "range",
				name  = L["Stomp Intensity"],
				order = 29,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "Stomp" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.stompIntensity) == "number" then return cf.stompIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.stompIntensity) == "number") and gf.stompIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.stompIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageScreenPunchIntensity = {
				type  = "range",
				name  = L["ScreenPunch Intensity"],
				order = 30,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "ScreenPunch" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.screenPunchIntensity) == "number" then return cf.screenPunchIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.screenPunchIntensity) == "number") and gf.screenPunchIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.screenPunchIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageShatterIntensity = {
				type  = "range",
				name  = L["Shatter Intensity"],
				order = 31,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "Shatter" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.shatterIntensity) == "number" then return cf.shatterIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.shatterIntensity) == "number") and gf.shatterIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.shatterIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageAfterimageIntensity = {
				type  = "range",
				name  = L["Afterimage Intensity"],
				order = 32,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "Afterimage" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.afterimageIntensity) == "number" then return cf.afterimageIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.afterimageIntensity) == "number") and gf.afterimageIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.afterimageIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			petCritDamageRumbleIntensity = {
				type  = "range",
				name  = L["Rumble Intensity"],
				order = 33,
				min   = 0,
				max   = 3.0,
				step  = 0.1,
				hidden = function() return critBucketAnim("pets", "pet") ~= "Rumble" end,
				get   = function()
					local cf = ZSBT.db.profile.pets.critDamage and ZSBT.db.profile.pets.critDamage.critFont
					if type(cf) == "table" and type(cf.rumbleIntensity) == "number" then return cf.rumbleIntensity end
					local gf = ZSBT.db.profile.general and ZSBT.db.profile.general.critFont
					return (type(gf) == "table" and type(gf.rumbleIntensity) == "number") and gf.rumbleIntensity or 1.0
				end,
				set   = function(_, val)
					ZSBT.db.profile.pets.critDamage = ZSBT.db.profile.pets.critDamage or {}
					ZSBT.db.profile.pets.critDamage.critFont = ZSBT.db.profile.pets.critDamage.critFont or {}
					ZSBT.db.profile.pets.critDamage.critFont.rumbleIntensity = val
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
			headerPetHealing = {
				type  = "header",
				name  = L["Incoming Pet Healing"],
				order = 8,
			},
			showHealing = {
				type  = "toggle",
				name  = L["Show Incoming Pet Healing"],
				desc  = L["Display healing done to your pet (e.g. Mend Pet ticks). When disabled, pet healing will be treated as normal Outgoing Healing."],
				width = "full",
				order = 9,
				get   = function() return ZSBT.db.profile.pets.showHealing == true end,
				set   = function(_, val) ZSBT.db.profile.pets.showHealing = val and true or false end,
			},
			healScrollArea = {
				type   = "select",
				name   = L["Pet Healing Scroll Area"],
				desc   = L["Which scroll area displays pet healing when enabled."],
				order  = 10,
				values = function() return ZSBT.GetScrollAreaNames() end,
				get    = function() return ZSBT.db.profile.pets.healScrollArea end,
				set    = function(_, val) ZSBT.db.profile.pets.healScrollArea = val end,
				disabled = function() return ZSBT.db.profile.pets.showHealing ~= true end,
			},
			healMinThreshold = {
				type    = "range",
				name    = L["Minimum Incoming Pet Healing Threshold"],
				desc    = L["Suppress pet healing below this value (0 = show all)."],
				order   = 11,
				min     = 0,
				max     = 10000,
				softMax = 5000,
				step    = 50,
				get     = function() return ZSBT.db.profile.pets.healMinThreshold or 0 end,
				set     = function(_, val) ZSBT.db.profile.pets.healMinThreshold = val end,
				disabled = function() return ZSBT.db.profile.pets.showHealing ~= true end,
			},
			incomingHealColor = {
				type  = "color",
				name  = L["Incoming Heal Color"],
				desc  = L["Color for incoming heals to your pet (non-crits)."],
				order = 11.2,
				disabled = function() return ZSBT.db.profile.pets.showHealing ~= true end,
				get = function()
					local col = ZSBT.db.profile.pets.incomingHealColor
					if type(col) ~= "table" then return 0.60, 0.80, 0.60 end
					return col.r or 0.60, col.g or 0.80, col.b or 0.60
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.pets.incomingHealColor = { r = r, g = g, b = b }
				end,
			},
			incomingHealCritColor = {
				type  = "color",
				name  = L["Incoming Heal Crit Color"],
				desc  = L["Color for incoming heal crits to your pet."],
				order = 11.3,
				disabled = function() return ZSBT.db.profile.pets.showHealing ~= true end,
				get = function()
					local col = ZSBT.db.profile.pets.incomingHealCritColor
					if type(col) ~= "table" then return 0.80, 1.00, 0.00 end
					return col.r or 0.80, col.g or 1.00, col.b or 0.00
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.pets.incomingHealCritColor = { r = r, g = g, b = b }
				end,
			},

			headerPetIncomingDamage = {
				type  = "header",
				name  = L["Incoming Pet Damage"],
				order = 12,
			},
			showIncomingDamage = {
				type  = "toggle",
				name  = L["Show Incoming Pet Damage"],
				desc  = L["Display damage taken by your pet."],
				width = "full",
				order = 13,
				get   = function() return ZSBT.db.profile.pets.showIncomingDamage == true end,
				set   = function(_, val) ZSBT.db.profile.pets.showIncomingDamage = val and true or false end,
			},
			incomingDamageScrollArea = {
				type   = "select",
				name   = L["Incoming Pet Damage Scroll Area"],
				desc   = L["Which scroll area displays incoming pet damage when enabled."],
				order  = 14,
				values = function() return ZSBT.GetScrollAreaNames() end,
				get    = function() return ZSBT.db.profile.pets.incomingDamageScrollArea end,
				set    = function(_, val) ZSBT.db.profile.pets.incomingDamageScrollArea = val end,
				disabled = function() return ZSBT.db.profile.pets.showIncomingDamage ~= true end,
			},
			incomingDamageMinThreshold = {
				type    = "range",
				name    = L["Minimum Incoming Pet Damage Threshold"],
				desc    = L["Suppress incoming pet damage below this value (0 = show all)."],
				order   = 15,
				min     = 0,
				max     = 10000,
				softMax = 5000,
				step    = 50,
				get     = function() return ZSBT.db.profile.pets.incomingDamageMinThreshold or 0 end,
				set     = function(_, val) ZSBT.db.profile.pets.incomingDamageMinThreshold = val end,
				disabled = function() return ZSBT.db.profile.pets.showIncomingDamage ~= true end,
			},
			incomingDamageColor = {
				type  = "color",
				name  = L["Incoming Damage Color"],
				desc  = L["Color for incoming damage to your pet (non-crits)."],
				order = 15.2,
				disabled = function() return ZSBT.db.profile.pets.showIncomingDamage ~= true end,
				get = function()
					local col = ZSBT.db.profile.pets.incomingDamageColor
					if type(col) ~= "table" then return 1.00, 0.30, 0.30 end
					return col.r or 1.00, col.g or 0.30, col.b or 0.30
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.pets.incomingDamageColor = { r = r, g = g, b = b }
				end,
			},
			incomingDamageCritColor = {
				type  = "color",
				name  = L["Incoming Damage Crit Color"],
				desc  = L["Color for incoming damage crits to your pet."],
				order = 15.3,
				disabled = function() return ZSBT.db.profile.pets.showIncomingDamage ~= true end,
				get = function()
					local col = ZSBT.db.profile.pets.incomingDamageCritColor
					if type(col) ~= "table" then return 1.00, 0.80, 0.20 end
					return col.r or 1.00, col.g or 0.80, col.b or 0.20
				end,
				set = function(_, r, g, b)
					ZSBT.db.profile.pets.incomingDamageCritColor = { r = r, g = g, b = b }
				end,
			},

            ----------------------------------------------------------------
            -- Instance Warning
            ----------------------------------------------------------------
            spacer1 = { type = "description", name = "\n", order = 20 },
            instanceWarning = {
                type     = "description",
                name     = L["|cFFFFAA00Note:|r In instanced content (dungeons, raids), pet names may be "] ..
                           L["unavailable due to WoW API restrictions. Pet damage will display as "] ..
                           "\"Pet\" in those scenarios regardless of aggregation setting.",
                order    = 21,
                fontSize = "medium",
            },
    }
	-- Incoming pet crits share the outgoing crit option surface; the
	-- generator binds it to pets.critIncoming — harvested to Crits >
	-- Incoming Pet Crits via PET_CRIT_IN_KEYS.
	for k, v in pairs(BuildPetCritArgs("petCritIncoming", "critIncoming", "pet_in")) do
		args[k] = v
	end
    return {
        type  = "group",
		name  = L["Pets"],
        order = 6,
        args  = ZSBT._harvestPetArgs(args),
    }
end

------------------------------------------------------------------------
-- TAB 7: SPAM CONTROL
-- Merging, throttling, and special suppression settings.
------------------------------------------------------------------------
function ZSBT.BuildTab_SpamControl()
    return {
        type  = "group",
		name  = L["|cFFFFD100Spam Control|r"],
        order = 7,
        args  = {
            ----------------------------------------------------------------
            -- Merging
            ----------------------------------------------------------------
            headerMerge = {
                type  = "header",
                name  = L["Spell Merging"],
                order = 1,
            },
            mergeDesc = {
                type     = "description",
                name     = L["Combine rapid repeated hits into a single display when they share the same SpellID. "] ..
                           L["Note: In WoW 12.x, some abilities emit multiple SpellIDs (sub-spells/procs), so Spell Rules (per-spell throttles/aggregation) may be more accurate."],
                order    = 2,
                fontSize = "medium",
            },
            mergeEnabled = {
                type  = "toggle",
                name  = L["Enable Spell Merging"],
                desc  = L["Merge rapid repeated hits when events share the same SpellID."],
                width = "full",
                order = 3,
                get   = function() return ZSBT.db.profile.spamControl.merging.enabled end,
                set   = function(_, val) ZSBT.db.profile.spamControl.merging.enabled = val end,
            },
            mergeWindow = {
                type     = "range",
                name     = L["Merge Window (seconds)"],
                desc     = L["Time window to group hits from the same spell."],
                order    = 4,
                min      = ZSBT.MERGE_WINDOW_MIN,
                max      = ZSBT.MERGE_WINDOW_MAX,
                step     = 0.1,
                disabled = function() return not ZSBT.db.profile.spamControl.merging.enabled end,
                get      = function() return ZSBT.db.profile.spamControl.merging.window end,
                set      = function(_, val) ZSBT.db.profile.spamControl.merging.window = val end,
            },
            mergeShowCount = {
                type     = "toggle",
                name     = L["Show Merge Count"],
                desc     = L["Display hit count (e.g., \"x3\") alongside merged damage."],
                width    = "full",
                order    = 5,
                disabled = function() return not ZSBT.db.profile.spamControl.merging.enabled end,
                get      = function() return ZSBT.db.profile.spamControl.merging.showCount end,
                set      = function(_, val) ZSBT.db.profile.spamControl.merging.showCount = val end,
            },
            mergeCrits = {
                type     = "toggle",
                name     = L["Merge Critical Hits"],
                desc     = L["Include critical hits in spell merging. Crits merge separately from normal hits and still show crit styling."],
                width    = "full",
                order    = 5.5,
                disabled = function() return not ZSBT.db.profile.spamControl.merging.enabled end,
                get      = function() return ZSBT.db.profile.spamControl.merging.mergeCrits == true end,
                set      = function(_, val) ZSBT.db.profile.spamControl.merging.mergeCrits = val and true or false end,
            },

            ----------------------------------------------------------------
            -- Incoming burst merging (separate system: area+kind+school key)
            ----------------------------------------------------------------
            headerMergeIncoming = {
                type  = "header",
                name  = L["Incoming Merging"],
                order = 6,
            },
            mergeIncoming = {
                type  = "toggle",
                name  = L["Merge Incoming Bursts"],
                desc  = L["Combine rapid incoming hits/heals into a single line. Keyed by scroll area, kind, crit, and school — not SpellID."],
                width = "full",
                order = 6.1,
                disabled = function() return not ZSBT.db.profile.spamControl.merging.enabled end,
                get   = function() return ZSBT.db.profile.spamControl.merging.incomingEnabled ~= false end,
                set   = function(_, val) ZSBT.db.profile.spamControl.merging.incomingEnabled = val and true or false end,
            },
            mergeIncomingWindow = {
                type     = "range",
                name     = L["Incoming Merge Window (seconds)"],
                desc     = L["Time window to group incoming bursts. Kept short by design — incoming spam is sub-second."],
                order    = 6.2,
                min      = 0.05,
                max      = 2.0,
                step     = 0.05,
                disabled = function()
                    return not ZSBT.db.profile.spamControl.merging.enabled
                        or ZSBT.db.profile.spamControl.merging.incomingEnabled == false
                end,
                get      = function() return tonumber(ZSBT.db.profile.spamControl.merging.incomingWindow) or 0.20 end,
                set      = function(_, val) ZSBT.db.profile.spamControl.merging.incomingWindow = val end,
            },
            mergeSecretStyle = {
                type     = "select",
                name     = L["Merged Hidden Amounts"],
                desc     = L["When merged incoming amounts can't be read (hidden values), show the most recent real value plus count (\"1234 x3\") or count only (\"Heals x3\")."],
                order    = 6.3,
                values   = {
                    last  = L["Last value xN"],
                    count = L["Count only"],
                },
                disabled = function()
                    return not ZSBT.db.profile.spamControl.merging.enabled
                        or ZSBT.db.profile.spamControl.merging.incomingEnabled == false
                end,
                get      = function() return ZSBT.db.profile.spamControl.merging.secretStyle or "last" end,
                set      = function(_, val) ZSBT.db.profile.spamControl.merging.secretStyle = val end,
            },

            ----------------------------------------------------------------
            -- Throttling
            ----------------------------------------------------------------
            headerThrottle = {
                type  = "header",
                name  = L["Throttling"],
                order = 10,
            },
            thresholdTip = {
                type     = "description",
                name     = L["Tip: You can type a value above the slider (up to 15000)."],
                order    = 10.5,
                width    = "full",
                fontSize = "medium",
            },
            minDamage = {
                type    = "range",
                name    = L["Global Minimum Damage"],
                desc    = L["Suppress all damage events below this value (0 = show all)."],
                order   = 11,
                min     = 0,
                max     = 15000,
                softMax = 2000,
                step    = 25,
                get     = function() return ZSBT.db.profile.spamControl.throttling.minDamage end,
                set     = function(_, val) ZSBT.db.profile.spamControl.throttling.minDamage = val end,
            },
            minHealing = {
                type    = "range",
                name    = L["Global Minimum Healing"],
                desc    = L["Suppress all healing events below this value (0 = show all)."],
                order   = 12,
                min     = 0,
                max     = 15000,
                softMax = 2000,
                step    = 25,
                get     = function() return ZSBT.db.profile.spamControl.throttling.minHealing end,
                set     = function(_, val) ZSBT.db.profile.spamControl.throttling.minHealing = val end,
            },
            hideAutoBelow = {
                type    = "range",
                name    = L["Hide Auto-Attacks Below"],
                desc    = L["Suppress auto-attack damage below this value (0 = show all)."],
                order   = 13,
                min     = 0,
                max     = 5000,
                softMax = 1000,
                step    = 25,
                get     = function() return ZSBT.db.profile.spamControl.throttling.hideAutoBelow end,
                set     = function(_, val) ZSBT.db.profile.spamControl.throttling.hideAutoBelow = val end,
            },

            headerPulse = {
                type  = "header",
                name  = L["Pulse Engine"],
                order = 14,
            },
            pulseMaxBucket = {
                type    = "range",
                name    = L["Pulse Queue Size"],
                desc    = L["Maximum queued parser events before the oldest are dropped."],
                order   = 15,
                min     = 20,
                max     = 600,
                softMax = 240,
                step    = 10,
                get     = function()
                    local pe = ZSBT.db.profile.spamControl.pulseEngine
                    return (pe and pe.maxBucketSize) or 120
                end,
                set     = function(_, val)
                    if not ZSBT.db.profile.spamControl.pulseEngine then
                        ZSBT.db.profile.spamControl.pulseEngine = {}
                    end
                    ZSBT.db.profile.spamControl.pulseEngine.maxBucketSize = val
                    local engine = ZSBT.Parser and ZSBT.Parser.PulseEngine
                    if engine and engine.ApplyConfig then engine:ApplyConfig() end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            pulseMaxWork = {
                type    = "range",
                name    = L["Max Work Per Pulse"],
                desc    = L["Maximum parser events processed per pulse tick (higher = more CPU, fewer drops)."],
                order   = 16,
                min     = 10,
                max     = 200,
                softMax = 100,
                step    = 5,
                get     = function()
                    local pe = ZSBT.db.profile.spamControl.pulseEngine
                    return (pe and pe.maxWorkPerPulse) or 80
                end,
                set     = function(_, val)
                    if not ZSBT.db.profile.spamControl.pulseEngine then
                        ZSBT.db.profile.spamControl.pulseEngine = {}
                    end
                    ZSBT.db.profile.spamControl.pulseEngine.maxWorkPerPulse = val
                    local engine = ZSBT.Parser and ZSBT.Parser.PulseEngine
                    if engine and engine.ApplyConfig then engine:ApplyConfig() end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },

            ----------------------------------------------------------------
            -- Special Cases
            ----------------------------------------------------------------
            headerSpecial = {
                type  = "header",
                name  = L["Special Cases"],
                order = 20,
            },
            suppressDummy = {
                type  = "toggle",
                name  = L["Suppress Training Dummy Internal Damage"],
                desc  = L["Filter out the large internal damage numbers that training dummies "] ..
                        L["generate (these are not real damage)."],
                width = "full",
                order = 21,
                get   = function() return ZSBT.db.profile.spamControl.suppressDummyDamage end,
                set   = function(_, val) ZSBT.db.profile.spamControl.suppressDummyDamage = val end,
            },

			----------------------------------------------------------------
			-- Spell Rules Manager
			----------------------------------------------------------------
			headerRules = {
				type  = "header",
				name  = L["Spell Rules (Per-Spell)"],
				order = 30,
			},
			routingHeader = {
				type  = "header",
				name  = L["Routing Defaults"],
				order = 29.5,
			},
			spellRulesDefaultArea = {
				type   = "select",
				name   = L["Spell Rules Default Scroll Area"],
				desc   = L["Default scroll area for Spell Rules when a rule does not specify its own scroll area."],
				order  = 29.6,
				values = function() return ZSBT.GetScrollAreaNames() end,
				get    = function()
					local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
					local r = sc and sc.routing
					return (r and r.spellRulesDefaultArea) or "Outgoing"
				end,
				set    = function(_, val)
					local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
					if not sc then return end
					sc.routing = sc.routing or {}
					sc.routing.spellRulesDefaultArea = val
				end,
			},
			rulesManagerDesc = {
				type     = "description",
				name     = L["Manage per-spell outgoing throttles in a separate window."],
				order    = 31,
				fontSize = "medium",
			},
			openSpellRulesManager = {
				type  = "execute",
				name  = L["Open Spell Rules Manager"],
				desc  = L["Open the Spell Rules Manager window."],
				order = 32,
				width = "full",
				func  = function()
					if Addon and Addon.OpenSpellRulesManager then
						Addon:OpenSpellRulesManager()
					end
				end,
			},
        },
    }
end

function ZSBT.BuildTab_SpellRulesManager()
	return {
		type  = "group",
		name  = L["|cFFFFD100Spell Rules|r"],
		order = 1,
		args  = {
			headerRules = {
				type  = "header",
				name  = L["Spell Rules (Per-Spell)"],
				order = 1,
			},
			rulesDesc = {
				type     = "description",
				name     = L["Create per-spell outgoing throttle rules. These rules apply to Outgoing damage/healing only (not notifications)."],
				order    = 2,
				fontSize = "medium",
			},
			addByIdHeader = {
				type  = "header",
				name  = L["Add Rule"],
				order = 10,
			},
			spellIdInput = {
				type  = "input",
				name  = L["SpellID"],
				desc  = L["Enter a SpellID or exact spell name to add a rule."],
				order = 11,
				width = "full",
				get   = function() return spellRuleSpellInput end,
				set   = function(_, val) spellRuleSpellInput = tostring(val or "") end,
			},
			spellIdResolved = {
				type  = "description",
				name  = function()
					local sid = nil
					if ZSBT.ResolveSpellInputToID then
						sid = ZSBT.ResolveSpellInputToID(spellRuleSpellInput)
					else
						sid = tonumber(spellRuleSpellInput)
					end
					return (ZSBT.GetResolvedSpellLabel and ZSBT.GetResolvedSpellLabel(sid)) or ""
				end,
				order = 11.05,
				width = "full",
				hidden = function()
					local sid = nil
					if ZSBT.ResolveSpellInputToID then
						sid = ZSBT.ResolveSpellInputToID(spellRuleSpellInput)
					else
						sid = tonumber(spellRuleSpellInput)
					end
					return not (type(sid) == "number")
				end,
			},
			addSpellId = {
				type  = "execute",
				name  = L["Add"],
				desc  = L["Add a rule for this SpellID (merge-only)."],
				order = 12,
				width = "full",
				func  = function()
					local spellID = nil
					if ZSBT.ResolveSpellInputToID then
						spellID = ZSBT.ResolveSpellInputToID(spellRuleSpellInput)
					else
						spellID = tonumber(spellRuleSpellInput)
					end
					if not spellID then return end
					local name = SafeGetSpellName(spellID)
					if not name then return end
					local sc = ZSBT.db.profile.spamControl
					sc.spellRules = sc.spellRules or {}
					if sc.spellRules[spellID] == nil then
						sc.spellRules[spellID] = { enabled = true, throttleSec = 0.20 }
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT_SpellRules")
				end,
			},
			addRuleSpacer = {
				type  = "description",
				name  = " ",
				order = 13,
			},
			presetsHeader = {
				type  = "header",
				name  = L["Templates"],
				order = 14,
			},
			rulesTemplateApplyAll = {
				type  = "execute",
				name  = L["Apply Class Templates (Merge Only)"],
				desc  = L["Applies built-in templates for your class. Merge-only (never overwrites existing rules)."],
				order = 15,
				width = "full",
				func  = function()
					ZSBT.ApplyCurrentClassSpecTemplates_Merge()
				end,
			},
			rulesTemplateAllSpecs = {
				type  = "toggle",
				name  = L["Include All Specs (Recommended)"],
				desc  = L["If enabled, applies templates for ALL specs for your class (more rules, less maintenance)."],
				order = 15.1,
				width = "full",
				get   = function()
					local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
					return sc and sc.templates and sc.templates.applyAllSpecs == true
				end,
				set   = function(_, v)
					local sc = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.spamControl
					if not sc then return end
					sc.templates = sc.templates or {}
					sc.templates.applyAllSpecs = v and true or false
				end,
			},
			rulesTemplateNote = {
				type  = "description",
				name  = L["Templates are merge-only: they add missing rules but never overwrite your custom rules."],
				order = 16,
				width = "full",
				fontSize = "medium",
			},

			headerRecent = {
				type  = "header",
				name  = L["Recently Seen Spells"],
				order = 20,
			},
			recentRefresh = {
				type  = "execute",
				name  = L["Refresh Recent Spells"],
				desc  = L["Refresh the Recently Seen Spells list."],
				order = 20.5,
				width = "full",
				func  = function()
					local probe = ZSBT.Core and ZSBT.Core.OutgoingProbe
					local stats = probe and probe._recentSpellStats
					local n = 0
					if type(stats) == "table" then
						for _ in pairs(stats) do n = n + 1 end
					end
					if Addon and Addon.Print then
						Addon:Print(L["Spell Rules: recorded recent spells = "] .. tostring(n))
					end
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT_SpellRules")
				end,
			},
			recentDesc = {
				type     = "description",
				name     = L["These suggestions are based on outgoing spells ZSBT has recently emitted. Attack a target for a few seconds to populate this list."],
				order    = 21,
				fontSize = "medium",
			},
			recentStatus = {
				type     = "description",
				name     = function()
					local probe = ZSBT.Core and ZSBT.Core.OutgoingProbe
					local stats = probe and probe._recentSpellStats
					local n = 0
					if type(stats) == "table" then
						for _ in pairs(stats) do n = n + 1 end
					end
					return L["Recorded recent spells: "] .. tostring(n)
				end,
				order    = 21.5,
				fontSize = "medium",
			},
			recentContainer = {
				type   = "group",
				name   = L["Recent Spells"],
				order  = 22,
				inline = true,
				args   = {},
			},

			rulesListHeader = {
				type     = "description",
				name     = function()
					local rules = ZSBT.db.char.spamControl.spellRules or {}
					local count = 0
					for _ in pairs(rules) do count = count + 1 end
					if count == 0 then
						return "\n|cFF888888No spell rules yet.|r"
					end
					return "\n|cFFFFFFFFConfigured spell rules:|r"
				end,
				order    = 30,
				fontSize = "medium",
			},
			rulesListContainer = {
				type        = "group",
				name        = L["Spell Rules List"],
				order       = 31,
				inline      = true,
				hidden      = function()
					local rules = ZSBT.db.char.spamControl.spellRules or {}
					return next(rules) == nil
				end,
				args        = {},
			},
		},
	}
end

------------------------------------------------------------------------
-- Inject dynamic per-spell throttle rule controls into Spell Rules Manager.
------------------------------------------------------------------------
do
	local originalBuilder = ZSBT.BuildTab_SpellRulesManager

	ZSBT.BuildTab_SpellRulesManager = function()
		local tab = originalBuilder()
		local container = tab.args.rulesListContainer
		if not container then return tab end

		local MAX_RULE_SLOTS = 80
		local baseOrder = 1

		local function getSortedRuleSpellIDs()
			local rules = ZSBT.db and ZSBT.db.char and ZSBT.db.char.spamControl and ZSBT.db.char.spamControl.spellRules
			if not rules then return {} end
			local sorted = {}
			for spellID, rule in pairs(rules) do
				if type(spellID) == "number" and type(rule) == "table" then
					sorted[#sorted + 1] = spellID
				end
			end
			table.sort(sorted)
			return sorted
		end

		for slot = 1, MAX_RULE_SLOTS do
			local slotIndex = slot

			local function getSpellID()
				local sorted = getSortedRuleSpellIDs()
				return sorted[slotIndex]
			end

			container.args["ruleLabel_" .. slot] = {
				type   = "description",
				name   = function()
					local spellID = getSpellID()
					if not spellID then return "" end
					local name = SafeGetSpellName(spellID) or (L["Spell #"] .. tostring(spellID))
					return "  \226\128\162 " .. name .. L["  |cFF888888(ID: "] .. tostring(spellID) .. ")|r"
				end,
				order  = baseOrder + (slot - 1) * 4,
				width  = "double",
				hidden = function() return getSpellID() == nil end,
				fontSize = "medium",
			}

			container.args["ruleEnabled_" .. slot] = {
				type   = "toggle",
				name   = L["Enabled"],
				order  = baseOrder + (slot - 1) * 4 + 1,
				width  = "half",
				hidden = function() return getSpellID() == nil end,
				get    = function()
					local spellID = getSpellID()
					if not spellID then return false end
					local rule = ZSBT.db.char.spamControl.spellRules[spellID]
					if type(rule) ~= "table" then return false end
					return rule.enabled ~= false
				end,
				set    = function(_, val)
					local spellID = getSpellID()
					if not spellID then return end
					local rules = ZSBT.db.char.spamControl.spellRules
					rules[spellID] = rules[spellID] or {}
					rules[spellID].enabled = val and true or false
				end,
			}

			container.args["ruleEdit_" .. slot] = {
				type   = "execute",
				name   = L["Edit"],
				order  = baseOrder + (slot - 1) * 4 + 2,
				width  = "half",
				hidden = function() return getSpellID() == nil end,
				func   = function()
					local spellID = getSpellID(); if not spellID then return end
					if Addon and Addon.OpenSpellRuleEditor then
						Addon:OpenSpellRuleEditor(spellID)
					end
				end,
			}

			container.args["ruleRemove_" .. slot] = {
				type   = "execute",
				name   = L["|cFFFF4444Remove|r"],
				order  = baseOrder + (slot - 1) * 4 + 3,
				width  = "half",
				hidden = function() return getSpellID() == nil end,
				func   = function()
					local spellID = getSpellID()
					if not spellID then return end
					local rules = ZSBT.db.char.spamControl.spellRules
					rules[spellID] = nil
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT_SpellRules")
				end,
			}
		end

		local recentContainer = tab.args.recentContainer
		if recentContainer then
			recentContainer.args = {}
			local probe = ZSBT.Core and ZSBT.Core.OutgoingProbe
			local stats = probe and probe._recentSpellStats
			local rules = ZSBT.db and ZSBT.db.char and ZSBT.db.char.spamControl and ZSBT.db.char.spamControl.spellRules
			if type(stats) == "table" and type(rules) == "table" then
				local items = {}
				for spellID, st in pairs(stats) do
					if type(spellID) == "number" and type(st) == "table" then
						items[#items + 1] = {
							spellID = spellID,
							count = tonumber(st.count) or 0,
							lastAt = tonumber(st.lastAt) or 0,
						}
					end
				end
				table.sort(items, function(a, b)
					if a.count == b.count then
						return a.lastAt > b.lastAt
					end
					return a.count > b.count
				end)

				local maxItems = 12
				local shown = 0
				local recentBuffs = ZSBT.Core and ZSBT.Core._recentBuffStats
				for i = 1, #items do
					if shown >= maxItems then break end
					local it = items[i]
					local spellID = it.spellID
					if rules[spellID] == nil and not (type(recentBuffs) == "table" and recentBuffs[spellID] ~= nil) then
						shown = shown + 1
						local row = shown
						local name = SafeGetSpellName(spellID) or (L["Spell #"] .. tostring(spellID))
						recentContainer.args["recentLabel_" .. row] = {
						type  = "description",
						name  = (L["%s  |cFF888888(ID: %s, seen: %d)|r"]):format(name, tostring(spellID), it.count or 0),
						order = row * 3,
						width = "double",
					}
						recentContainer.args["recentAdd_" .. row] = {
						type  = "execute",
						name  = L["Add Rule"],
						desc  = L["Create a per-spell outgoing throttle rule (merge-only)."],
						order = row * 3 + 1,
						width = "half",
						disabled = false,
						func  = function()
							if rules[spellID] == nil then
								rules[spellID] = { enabled = true, throttleSec = 0.20 }
								LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT_SpellRules")
							end
						end,
					}
						recentContainer.args["recentSpacer_" .. row] = {
						type  = "description",
						name  = " ",
						order = row * 3 + 2,
						width = "full",
					}
					end
				end
			end
		end

		return tab
	end
end

------------------------------------------------------------------------
-- TAB 8: COOLDOWNS
-- Cooldown notification settings and tracked spell management.
-- Uses C_Spell.GetSpellInfo() for WoW 12.0+ compatibility.
------------------------------------------------------------------------

-- Module-level state for spell input
local cooldownSpellInput = ""

local spellRuleSpellInput = ""

function ZSBT.BuildTab_Cooldowns()
    return {
        type  = "group",
		name  = L["|cFFFFD100Cooldowns|r"],
        order = 8,
        args  = {
            ----------------------------------------------------------------
            -- Cooldown Notifications
            ----------------------------------------------------------------
            headerCooldowns = {
                type  = "header",
                name  = L["Cooldown Notifications"],
                order = 1,
            },
            midnightChargeNote = {
				type  = "description",
				name  = L["|cFFFFD100Midnight 12.0 note:|r Multi-charge spells (charges) may not be reliably trackable because charge/recharge data can be hidden (\"secret\"). Cooldown ready notifications for charge spells may be delayed or unavailable."],
				order = 1.1,
				width = "full",
			},
			cooldownsDebugLevel = {
				type  = "select",
				name  = L["Cooldown Debug Level"],
				desc  = L["Debug output for cooldown tracking only (cooldowns debug channel). Use /zsbt debug cooldowns <0-5>."],
				order = 1.5,
				values = function()
					return {
						[0] = L["Off"],
						[1] = L["1 - Basic"],
						[2] = L["2 - Events"],
						[3] = L["3 - Timers"],
						[4] = L["4 - Cooldown API"],
						[5] = L["5 - Very Noisy"],
					}
				end,
				get = function()
					local d = ZSBT.db and ZSBT.db.profile and ZSBT.db.profile.diagnostics
					return (d and tonumber(d.cooldownsDebugLevel)) or 0
				end,
				set = function(_, val)
					ZSBT.db.profile.diagnostics.cooldownsDebugLevel = tonumber(val) or 0
				end,
			},
            enabled = {
                type  = "toggle",
                name  = L["Show Cooldown Notifications"],
                desc  = L["Display a notification when tracked spells come off cooldown."],
                width = "full",
                order = 2,
                get   = function() return ZSBT.db.profile.cooldowns.enabled end,
                set   = function(_, val) ZSBT.db.profile.cooldowns.enabled = val end,
            },
            scrollArea = {
                type     = "select",
                name     = L["Scroll Area"],
                desc     = L["Which scroll area displays cooldown notifications."],
                order    = 3,
                values   = function() return ZSBT.GetScrollAreaNames() end,
                disabled = function() return not ZSBT.db.profile.cooldowns.enabled end,
                get      = function() return ZSBT.db.profile.cooldowns.scrollArea end,
                set      = function(_, val) ZSBT.db.profile.cooldowns.scrollArea = val end,
            },
            showSpellIcon = {
                type  = "toggle",
                name  = L["Show Spell Icon"],
                desc  = L["Include the spell icon in cooldown notifications."],
                order = 3.5,
                width = "full",
                disabled = function() return not ZSBT.db.profile.cooldowns.enabled end,
                get   = function() return ZSBT.db.profile.cooldowns.showSpellIcon == true end,
                set   = function(_, v) ZSBT.db.profile.cooldowns.showSpellIcon = v and true or false end,
            },
            format = {
                type     = "input",
                name     = L["Notification Format"],
                desc     = L["Text format for cooldown notifications. Use %s for spell name."],
                order    = 4,
                width    = "double",
                disabled = function() return not ZSBT.db.profile.cooldowns.enabled end,
                get      = function() return ZSBT.db.profile.cooldowns.format end,
                set      = function(_, val) ZSBT.db.profile.cooldowns.format = val end,
            },
            -- Sound dropdown: standard select using BuildSoundDropdown()
            sound = {
                type     = "select",
                name     = L["Notification Sound"],
                desc     = L["Sound to play when a cooldown finishes."],
                order    = 5,
                values   = function() return ZSBT.BuildSoundDropdown() end,
                -- No dialogControl — uses standard dropdown
                disabled = function() return not ZSBT.db.profile.cooldowns.enabled end,
                get      = function() return ZSBT.db.profile.media.sounds.cooldownReady end,
                set      = function(_, val) ZSBT.db.profile.media.sounds.cooldownReady = val end,
            },
            -- Test button for cooldown sound
            testCooldownSound = {
                type     = "execute",
                name     = L["Play Sound"],
                desc     = L["Preview the selected notification sound."],
                order    = 6,
                width    = "half",
                disabled = function() return not ZSBT.db.profile.cooldowns.enabled end,
                func     = function()
                    ZSBT.PlayLSMSound(ZSBT.db.profile.media.sounds.cooldownReady)
                end,
            },

            ----------------------------------------------------------------
            -- Tracked Spells Management
            ----------------------------------------------------------------
            headerTracked = {
                type  = "header",
                name  = L["Tracked Spells"],
                order = 10,
            },
            manualEntryLabel = {
                type     = "description",
                name     = L["\n|cFFFFFFFFOr enter spell ID or exact spell name manually:|r"],
                order    = 20,
                fontSize = "medium",
                hidden   = function() return not ZSBT.db.profile.cooldowns.enabled end,
            },
            addSpellInput = {
                type     = "input",
                name     = L["Spell ID or Name"],
                desc     = L["Enter a numeric spell ID or exact spell name to track."],
                order    = 21,
                width    = "normal",
                disabled = function() return not ZSBT.db.profile.cooldowns.enabled end,
                get      = function() return cooldownSpellInput end,
                set      = function(_, val)
                    cooldownSpellInput = tostring(val or "")
                end,
            },
            addSpellResolved = {
                type  = "description",
                name  = function()
                    local sid = nil
                    if ZSBT.ResolveSpellInputToID then
                        sid = ZSBT.ResolveSpellInputToID(cooldownSpellInput)
                    else
                        sid = tonumber(cooldownSpellInput)
                    end
                    return (ZSBT.GetResolvedSpellLabel and ZSBT.GetResolvedSpellLabel(sid)) or ""
                end,
                order = 21.05,
                width = "full",
                hidden = function()
                    local sid = nil
                    if ZSBT.ResolveSpellInputToID then
                        sid = ZSBT.ResolveSpellInputToID(cooldownSpellInput)
                    else
                        sid = tonumber(cooldownSpellInput)
                    end
                    return not (type(sid) == "number")
                end,
            },
            addSpellButton = {
                type     = "execute",
                name     = L["Add"],
                desc     = L["Add the entered spell ID to tracking."],
                order    = 22,
                width    = "half",
                disabled = function()
                    if not ZSBT.db.profile.cooldowns.enabled then return true end
                    local sid = nil
                    if ZSBT.ResolveSpellInputToID then
                        sid = ZSBT.ResolveSpellInputToID(cooldownSpellInput)
                    else
                        sid = tonumber(cooldownSpellInput)
                    end
                    return type(sid) ~= "number"
                end,
                func     = function()
                    local spellID = nil
                    if ZSBT.ResolveSpellInputToID then
                        spellID = ZSBT.ResolveSpellInputToID(cooldownSpellInput)
                    else
                        spellID = tonumber(cooldownSpellInput)
                    end
                    if spellID then
                        local name = SafeGetSpellName(spellID)
                        if name then
                            ZSBT.db.char.cooldowns = ZSBT.db.char.cooldowns or {}
                            ZSBT.db.char.cooldowns.tracked = ZSBT.db.char.cooldowns.tracked or {}
                            ZSBT.db.char.cooldowns.tracked[spellID] = true
                            Addon:Print(L["Now tracking: "] .. name .. " (ID: " .. spellID .. ")")
                        else
                            ZSBT.db.char.cooldowns = ZSBT.db.char.cooldowns or {}
                            ZSBT.db.char.cooldowns.tracked = ZSBT.db.char.cooldowns.tracked or {}
                            ZSBT.db.char.cooldowns.tracked[spellID] = true
                            Addon:Print(L["Now tracking spell ID: "] .. spellID .. L[" (name not found)"])
                        end
                        cooldownSpellInput = ""
                        LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                    end
                end,
            },
            trackedListHeader = {
                type     = "description",
                name     = function()
                    local tracked = ZSBT.db.char and ZSBT.db.char.cooldowns and ZSBT.db.char.cooldowns.tracked or {}
                    local count = 0
                    for _ in pairs(tracked) do count = count + 1 end
                    if count == 0 then
                        return "\n|cFF888888No spells currently tracked.|r"
                    end
                    return "\n|cFFFFFFFFCurrently tracking " .. count .. L[" spell(s):|r"]
                end,
                order    = 30,
                fontSize = "medium",
            },
            trackedListContainer = {
                type     = "group",
                name     = L["Tracked Spells List"],
                order    = 31,
                childGroups = "tree",  -- Makes it a collapsible tree with auto-scroll
                hidden   = function()
                    local count = 0
                    local tracked = ZSBT.db.char and ZSBT.db.char.cooldowns and ZSBT.db.char.cooldowns.tracked or {}
                    for _ in pairs(tracked) do count = count + 1 end
                    return count == 0
                end,
                args     = {},  -- Will be populated dynamically below
            },
            -- Dynamic per-spell entries with X (remove) buttons
            -- Built dynamically below in BuildTab_Cooldowns
        },
    }
end

------------------------------------------------------------------------
-- Override BuildTab_Cooldowns to inject dynamic per-spell remove buttons.
-- We wrap the original builder to add execute buttons for each tracked
-- spell, using a stable ordering based on spell ID.
--
-- AceConfig doesn't support truly dynamic widget lists, so we rebuild
-- the args table each time the tab group is accessed by using a
-- "get children dynamically" pattern via the args function closures.
------------------------------------------------------------------------
do
    local originalBuilder = ZSBT.BuildTab_Cooldowns

    ZSBT.BuildTab_Cooldowns = function()
        local tab = originalBuilder()

        -- Get the tracked list container
        local container = tab.args.trackedListContainer

        local MAX_TRACKED_SLOTS = 50
        local baseOrder = 1  -- Start at 1 within the container

        for slot = 1, MAX_TRACKED_SLOTS do
            local slotIndex = slot

            local function getSlotIDKey()
                local sorted = {}
                local tracked = ZSBT.db.char and ZSBT.db.char.cooldowns and ZSBT.db.char.cooldowns.tracked or {}
                for idKey, _ in pairs(tracked) do
                    sorted[#sorted + 1] = idKey
                end
                -- Mixed types (numbers for spells, strings for items) require a safe comparator
                table.sort(sorted, function(a, b) return tostring(a) < tostring(b) end)
                return sorted[slotIndex]
            end

            -- Entry label
            container.args["trackedSpell_" .. slot] = {
                type   = "description",
                name   = function()
                    local idKey = getSlotIDKey()
                    if not idKey then return "" end

                    if type(idKey) == "string" and idKey:match("^item:") then
                        local itemID = tonumber(idKey:match("^item:(%d+)$"))
                        local name = SafeGetItemName(itemID) or (L["Item #"] .. tostring(itemID or "?"))
                        return "  \226\128\162 " .. name .. L["  |cFF888888(ID: "] .. tostring(itemID or "?") .. ")|r"
                    else
                        local spellID = idKey
                        local name = SafeGetSpellName(spellID) or (L["Spell #"] .. spellID)
                        return "  \226\128\162 " .. name .. L["  |cFF888888(ID: "] .. spellID .. ")|r"
                    end
                end,
                order  = baseOrder + (slot - 1) * 2,
                width  = "double",
                hidden = function() return getSlotIDKey() == nil end,
                fontSize = "medium",
            }

            -- Remove (X) button
            container.args["removeSpell_" .. slot] = {
                type   = "execute",
                name   = L["|cFFFF4444X|r"],
                desc   = function()
                    local idKey = getSlotIDKey()
                    if not idKey then return L["Remove entry"] end

                    if type(idKey) == "string" and idKey:match("^item:") then
                        local itemID = tonumber(idKey:match("^item:(%d+)$"))
                        local name = SafeGetItemName(itemID) or (L["Item #"] .. tostring(itemID or "?"))
                        return L["Remove "] .. name .. L[" from tracking"]
                    else
                        local spellID = idKey
                        local name = SafeGetSpellName(spellID) or (L["Spell #"] .. spellID)
                        return L["Remove "] .. name .. L[" from tracking"]
                    end
                end,
                order  = baseOrder + (slot - 1) * 2 + 1,
                width  = "half",
                hidden = function() return getSlotIDKey() == nil end,
                func   = function()
                    local idKey = getSlotIDKey()
                    if idKey then
                        local name
                        if type(idKey) == "string" and idKey:match("^item:") then
                            local itemID = tonumber(idKey:match("^item:(%d+)$"))
                            name = SafeGetItemName(itemID) or (L["Item #"] .. tostring(itemID or "?"))
                        else
                            local spellID = idKey
                            name = SafeGetSpellName(spellID) or (L["Spell #"] .. spellID)
                        end
                        StaticPopup_Show("TRUESTRIKE_REMOVE_SPELL", name, nil, idKey)
                    end
                end,
            }
        end

        return tab
    end
end

------------------------------------------------------------------------
-- TAB 9: MEDIA
-- Sound events and damage school color pickers.
-- All sound dropdowns use standard select with BuildSoundDropdown().
-- Each sound dropdown has a "Play Sound" test button.
------------------------------------------------------------------------
function ZSBT.BuildTab_Media()
    local customFontName = ""
    local customFontFile = ""
    local customSoundName = ""
    local customSoundFile = ""

    local function ensureCustomTables()
        local p = ZSBT.db and ZSBT.db.profile
        if not p then return nil end
        p.media = p.media or {}
        p.media.custom = p.media.custom or {}
        p.media.custom.fonts = p.media.custom.fonts or {}
        p.media.custom.sounds = p.media.custom.sounds or {}
        return p.media.custom
    end

    local function registerCustom(kind, name, path)
        local LSM = LibStub("LibSharedMedia-3.0", true)
        if not LSM then return false end
        local ok = pcall(function() LSM:Register(kind, name, path) end)
        return ok == true
    end

    local function buildCustomMediaListArgs()
        local args = {}
        local custom = ensureCustomTables()
        if not custom then return args end

        local row = 0

        local function addRow(label, onRemove, onPlay)
            row = row + 1
            args["label_" .. row] = {
                type  = "description",
                name  = label,
                order = row * 3,
                width = "double",
            }
            args["remove_" .. row] = {
                type  = "execute",
                name  = L["Remove"],
                order = row * 3 + 1,
                width = "half",
                func  = function()
                    if onRemove then onRemove() end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            }
            args["play_" .. row] = {
                type  = "execute",
                name  = L["Play"],
                order = row * 3 + 2,
                width = "half",
                hidden = function() return onPlay == nil end,
                func  = function()
                    if onPlay then onPlay() end
                end,
            }
        end

        local fontNames = {}
        for name, _ in pairs(custom.fonts) do
            if type(name) == "string" then fontNames[#fontNames + 1] = name end
        end
        table.sort(fontNames)
        for _, name in ipairs(fontNames) do
            addRow(L["Font: "] .. name, function()
                custom.fonts[name] = nil
            end, nil)
        end

        local soundNames = {}
        for name, _ in pairs(custom.sounds) do
            if type(name) == "string" then soundNames[#soundNames + 1] = name end
        end
        table.sort(soundNames)
        for _, name in ipairs(soundNames) do
            addRow(L["Sound: "] .. name, function()
                custom.sounds[name] = nil
            end, function()
                if ZSBT.PlayLSMSound then
                    ZSBT.PlayLSMSound(name)
                end
            end)
        end

        if row == 0 then
            args.none = {
                type = "description",
                name = L["No custom media registered."],
                order = 1,
                width = "full",
            }
        end

        return args
    end

    local function normalizeBaseFilename(s)
        s = tostring(s or "")
        s = s:gsub("^%s+", ""):gsub("%s+$", "")
        s = s:gsub("[/]+", "\\")
        s = s:gsub("^Interface\\AddOns\\ZSBT\\Media\\Fonts\\", "")
        s = s:gsub("^Interface\\AddOns\\ZSBT\\Media\\Sounds\\", "")
        s = s:gsub("\\+", "")
        s = s:gsub("%.[%w]+$", "")
        return s
    end

    local function resolveCustomMediaPath(input, defaultDir, ext)
        local s = tostring(input or "")
        s = s:gsub("^%s+", ""):gsub("%s+$", "")
        s = s:gsub("[/]+", "\\")
        if s == "" then return nil end
        if s:find("\\", 1, true) then
            return s
        end
        local base = normalizeBaseFilename(s)
        if base == "" then return nil end
        return defaultDir .. base .. ext
    end

    local function openRegisteredMediaWindow()
        local AceGUI = LibStub("AceGUI-3.0", true)
        if not AceGUI then return end

        if ZSBT._registeredMediaWindow then
            pcall(function() ZSBT._registeredMediaWindow:Release() end)
            ZSBT._registeredMediaWindow = nil
        end

        local frame = AceGUI:Create("Frame")
        ZSBT._registeredMediaWindow = frame
        frame:SetTitle(L["Currently Registered Media"])
        frame:SetLayout("Fill")
        frame:SetWidth(520)
        frame:SetHeight(480)
        frame:EnableResize(true)

        local scroll = AceGUI:Create("ScrollFrame")
        scroll:SetLayout("Flow")
        frame:AddChild(scroll)

        local custom = ensureCustomTables()
        local args = buildCustomMediaListArgs()

        local function addRow(label, onRemove, onPlay)
            local lbl = AceGUI:Create("Label")
            lbl:SetText(label)
            lbl:SetFullWidth(true)
            scroll:AddChild(lbl)

            local btnRow = AceGUI:Create("SimpleGroup")
            btnRow:SetLayout("Flow")
            btnRow:SetFullWidth(true)
            scroll:AddChild(btnRow)

            local removeBtn = AceGUI:Create("Button")
            removeBtn:SetText(L["Remove"])
            removeBtn:SetWidth(140)
            removeBtn:SetCallback("OnClick", function()
                if onRemove then onRemove() end
                LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                openRegisteredMediaWindow()
            end)
            btnRow:AddChild(removeBtn)

            if onPlay then
                local playBtn = AceGUI:Create("Button")
                playBtn:SetText(L["Play"])
                playBtn:SetWidth(140)
                playBtn:SetCallback("OnClick", function()
                    onPlay()
                end)
                btnRow:AddChild(playBtn)
            end

            local spacer = AceGUI:Create("Label")
            spacer:SetText(" ")
            spacer:SetFullWidth(true)
            scroll:AddChild(spacer)
        end

        local fontNames = {}
        for name, _ in pairs(custom and custom.fonts or {}) do
            if type(name) == "string" then fontNames[#fontNames + 1] = name end
        end
        table.sort(fontNames)
        for _, name in ipairs(fontNames) do
            addRow(L["Font: "] .. name, function()
                custom.fonts[name] = nil
            end, nil)
        end

        local soundNames = {}
        for name, _ in pairs(custom and custom.sounds or {}) do
            if type(name) == "string" then soundNames[#soundNames + 1] = name end
        end
        table.sort(soundNames)
        for _, name in ipairs(soundNames) do
            addRow(L["Sound: "] .. name, function()
                custom.sounds[name] = nil
            end, function()
                if ZSBT.PlayLSMSound then
                    ZSBT.PlayLSMSound(name)
                end
            end)
        end

        if #fontNames == 0 and #soundNames == 0 then
            local none = AceGUI:Create("Label")
            none:SetText(L["No custom media registered."])
            none:SetFullWidth(true)
            scroll:AddChild(none)
        end
    end

    local customMediaListArgs = buildCustomMediaListArgs()

    return {
        type  = "group",
		name  = L["|cFFFFD100Media|r"],
        order = 17,
        args  = {
            ----------------------------------------------------------------
            -- Sound Events
            ----------------------------------------------------------------
            headerSounds = {
                type  = "header",
                name  = L["Sound Events"],
                order = 1,
            },
			soundChannel = {
				type = "select",
				name = L["Sound Channel"],
				desc = L["Choose which audio channel ZSBT uses for playing sounds."],
				order = 1.1,
				width = "normal",
				values = {
					Master = "Master",
					SFX = "SFX",
					Music = "Music",
					Ambience = "Ambience",
					Dialog = "Dialog",
				},
				get = function()
					local p = ZSBT.db and ZSBT.db.profile
					local media = p and p.media
					local v = media and media.soundChannel
					if type(v) ~= "string" or v == "" then return "SFX" end
					return v
				end,
				set = function(_, v)
					ZSBT.db.profile.media = ZSBT.db.profile.media or {}
					if type(v) ~= "string" or v == "" then v = "SFX" end
					ZSBT.db.profile.media.soundChannel = v
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
				end,
			},
            -- Low Health sound: standard select
            lowHealthSound = {
                type   = "select",
                name   = L["Low Health Warning"],
                desc   = L["Sound to play when Blizzard's low health warning triggers (red border)."],
                order  = 2,
                values = function() return ZSBT.BuildSoundDropdown() end,
                -- No dialogControl — uses standard dropdown
                get    = function() return ZSBT.db.profile.media.sounds.lowHealth end,
                set    = function(_, val) ZSBT.db.profile.media.sounds.lowHealth = val end,
            },
            testLowHealth = {
                type  = "execute",
                name  = L["Play Sound"],
                desc  = L["Preview the selected low health warning sound."],
                order = 3,
                width = "half",
                func  = function()
                    ZSBT.PlayLSMSound(ZSBT.db.profile.media.sounds.lowHealth)
                end,
            },

            -- Cooldown Ready sound: standard select
            cooldownReadySound = {
                type   = "select",
                name   = L["Cooldown Ready"],
                desc   = L["Sound to play when a tracked cooldown finishes."],
                order  = 4,
                values = function() return ZSBT.BuildSoundDropdown() end,
                -- No dialogControl — uses standard dropdown
                get    = function() return ZSBT.db.profile.media.sounds.cooldownReady end,
                set    = function(_, val) ZSBT.db.profile.media.sounds.cooldownReady = val end,
            },
            testCooldownReady = {
                type  = "execute",
                name  = L["Play Sound"],
                desc  = L["Preview the selected cooldown ready sound."],
                order = 5,
                width = "half",
                func  = function()
                    ZSBT.PlayLSMSound(ZSBT.db.profile.media.sounds.cooldownReady)
                end,
            },

            ----------------------------------------------------------------
            -- Custom Media
            ----------------------------------------------------------------
            headerCustomMedia = {
                type  = "header",
                name  = L["Custom Media"],
                order = 6,
            },
            customMediaDesc = {
                type  = "description",
                name  = L["1) Create the folders Interface\\CustomMedia\\Fonts and Interface\\CustomMedia\\Sounds (inside Interface, next to AddOns — this keeps your files safe from addon updates). 2) Put your fonts (TTF) and sounds (OGG) there. 3) Enter the filename (no extension) and click Add."],
                order = 7,
                width = "full",
                fontSize = "medium",
            },

            customFontName = {
                type  = "input",
                name  = L["Custom Font Name"],
                desc  = L["Display name used in dropdowns."],
                order = 8,
                width = "normal",
                dialogControl = "ZSBT_InstantEditBox",
                get   = function() return customFontName end,
                set   = function(_, v) customFontName = tostring(v or "") end,
            },
            customFontFile = {
                type  = "input",
                name  = L["Font Filename"],
                desc  = L["Example: MyFont loads Interface\\CustomMedia\\Fonts\\MyFont.ttf, or enter any full Interface path"],
                order = 9,
                width = "double",
                dialogControl = "ZSBT_InstantEditBox",
                get   = function() return customFontFile end,
                set   = function(_, v) customFontFile = tostring(v or "") end,
            },
            customFontAdd = {
                type  = "execute",
                name  = L["Add Font"],
                order = 10,
                width = "full",
                disabled = function()
                    return customFontName == "" or customFontFile == ""
                end,
                func  = function()
                    local custom = ensureCustomTables()
                    if not custom then return end
                    local name = tostring(customFontName or "")
                    local path = resolveCustomMediaPath(customFontFile, "Interface\\CustomMedia\\Fonts\\", ".ttf")
                    if name == "" or not path then return end

                    custom.fonts[name] = path
                    registerCustom("font", name, path)
                    customFontName = ""
                    customFontFile = ""
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },

            customSoundName = {
                type  = "input",
                name  = L["Custom Sound Name"],
                desc  = L["Display name used in dropdowns."],
                order = 11,
                width = "normal",
                dialogControl = "ZSBT_InstantEditBox",
                get   = function() return customSoundName end,
                set   = function(_, v) customSoundName = tostring(v or "") end,
            },
            customSoundFile = {
                type  = "input",
                name  = L["Sound Filename"],
                desc  = L["Example: MySound loads Interface\\CustomMedia\\Sounds\\MySound.ogg, or enter any full Interface path"],
                order = 12,
                width = "double",
                dialogControl = "ZSBT_InstantEditBox",
                get   = function() return customSoundFile end,
                set   = function(_, v) customSoundFile = tostring(v or "") end,
            },
            customSoundAdd = {
                type  = "execute",
                name  = L["Add Sound"],
                order = 13,
                width = "full",
                disabled = function()
                    return customSoundName == "" or customSoundFile == ""
                end,
                func  = function()
                    local custom = ensureCustomTables()
                    if not custom then return end
                    local name = tostring(customSoundName or "")
                    local path = resolveCustomMediaPath(customSoundFile, "Interface\\CustomMedia\\Sounds\\", ".ogg")
                    if name == "" or not path then return end

                    custom.sounds[name] = path
                    registerCustom("sound", name, path)
                    customSoundName = ""
                    customSoundFile = ""
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },

            openRegisteredMedia = {
                type  = "execute",
                name  = L["Currently Registered Media"],
                desc  = L["View and manage registered custom fonts and sounds."],
                order = 14,
                width = "full",
                func  = function()
                    openRegisteredMediaWindow()
                end,
            },

            ----------------------------------------------------------------
            -- Damage School Colors
            ----------------------------------------------------------------
            headerSchoolColors = {
                type  = "header",
                name  = L["Damage School Colors"],
                order = 20,
            },
            schoolColorDesc = {
                type     = "description",
                name     = L["Customize the color used for each damage school when "] ..
                           L["school-based coloring is enabled."],
                order    = 21,
                fontSize = "medium",
            },
            colorPhysical = {
                type  = "color",
                name  = L["Physical"],
                order = 22,
                get   = function()
                    local c = ZSBT.db.profile.media.schoolColors.physical
                    return c.r, c.g, c.b
                end,
                set   = function(_, r, g, b)
                    local c = ZSBT.db.profile.media.schoolColors.physical
                    c.r, c.g, c.b = r, g, b
                end,
            },
            colorHoly = {
                type  = "color",
                name  = L["Holy"],
                order = 23,
                get   = function()
                    local c = ZSBT.db.profile.media.schoolColors.holy
                    return c.r, c.g, c.b
                end,
                set   = function(_, r, g, b)
                    local c = ZSBT.db.profile.media.schoolColors.holy
                    c.r, c.g, c.b = r, g, b
                end,
            },
            colorFire = {
                type  = "color",
                name  = L["Fire"],
                order = 24,
                get   = function()
                    local c = ZSBT.db.profile.media.schoolColors.fire
                    return c.r, c.g, c.b
                end,
                set   = function(_, r, g, b)
                    local c = ZSBT.db.profile.media.schoolColors.fire
                    c.r, c.g, c.b = r, g, b
                end,
            },
            colorNature = {
                type  = "color",
                name  = L["Nature"],
                order = 25,
                get   = function()
                    local c = ZSBT.db.profile.media.schoolColors.nature
                    return c.r, c.g, c.b
                end,
                set   = function(_, r, g, b)
                    local c = ZSBT.db.profile.media.schoolColors.nature
                    c.r, c.g, c.b = r, g, b
                end,
            },
            colorFrost = {
                type  = "color",
                name  = L["Frost"],
                order = 26,
                get   = function()
                    local c = ZSBT.db.profile.media.schoolColors.frost
                    return c.r, c.g, c.b
                end,
                set   = function(_, r, g, b)
                    local c = ZSBT.db.profile.media.schoolColors.frost
                    c.r, c.g, c.b = r, g, b
                end,
            },
            colorShadow = {
                type  = "color",
                name  = L["Shadow"],
                order = 27,
                get   = function()
                    local c = ZSBT.db.profile.media.schoolColors.shadow
                    return c.r, c.g, c.b
                end,
                set   = function(_, r, g, b)
                    local c = ZSBT.db.profile.media.schoolColors.shadow
                    c.r, c.g, c.b = r, g, b
                end,
            },
            colorArcane = {
                type  = "color",
                name  = L["Arcane"],
                order = 28,
                get   = function()
                    local c = ZSBT.db.profile.media.schoolColors.arcane
                    return c.r, c.g, c.b
                end,
                set   = function(_, r, g, b)
                    local c = ZSBT.db.profile.media.schoolColors.arcane
                    c.r, c.g, c.b = r, g, b
                end,
            },

            ----------------------------------------------------------------
            -- Reset Colors
            ----------------------------------------------------------------
            spacer1 = { type = "description", name = "\n", order = 19 },
            resetColors = {
                type    = "execute",
                name    = L["Reset School Colors to Defaults"],
                desc    = L["Restore all damage school colors to their factory defaults."],
                order   = 30,
                confirm = true,
                confirmText = L["Reset all damage school colors to defaults?"],
                func    = function()
                    local defaults = ZSBT.DEFAULTS.profile.media.schoolColors
                    local current  = ZSBT.db.profile.media.schoolColors
                    for school, color in pairs(defaults) do
                        current[school] = { r = color.r, g = color.g, b = color.b }
                    end
                    Addon:Print(L["Damage school colors reset to defaults."])
                end,
            },
        },
    }
end

------------------------------------------------------------------------
-- Test Scroll Area Function
-- Fires 3 "TEST 12345" texts into a named scroll area with 0.3s stagger.
-- Uses C_Timer for staggered firing. Falls back to chat output if
-- the Display system isn't built yet.
------------------------------------------------------------------------
if not ZSBT.TestScrollArea then
function ZSBT.TestScrollArea(areaName)
    if not areaName then return end

    local area = ZSBT.db and ZSBT.db.profile.scrollAreas[areaName]
    if not area then
        ZSBT.Addon:Print(L["Scroll area '"] .. areaName .. L["' not found."])
        return
    end

    -- Number of test texts and stagger delay
    local TEST_COUNT = 3
    local STAGGER_SECONDS = 0.3

    for i = 1, TEST_COUNT do
        -- Use C_Timer to stagger the test outputs
        C_Timer.After((i - 1) * STAGGER_SECONDS, function()
            -- If the Display system has a rendering function, use it
            if ZSBT.DisplayText then
                ZSBT.DisplayText(areaName, "TEST 12345", {
                    r = ZSBT.COLORS.ACCENT.r,
                    g = ZSBT.COLORS.ACCENT.g,
                    b = ZSBT.COLORS.ACCENT.b,
                })
            else
                -- Fallback: print to chat until Display system is implemented
                ZSBT.Addon:Print(L["|cFF00CC66TEST 12345|r ÃƒÂ¢Ã¢â‚¬Â Ã¢â‚¬â„¢ ["] .. areaName .. "] (" .. i .. "/" .. TEST_COUNT .. ")")
            end
        end)
    end
end
end

------------------------------------------------------------------------
-- Tab: Profiles — Import / Export
-- Serializes the current profile using AceSerializer-3.0 and provides
-- a text box for copy/paste sharing.
------------------------------------------------------------------------
local profileText = ""
local profileStatus = ""

local localHex = {
	["0"] = 0,
	["1"] = 1,
	["2"] = 2,
	["3"] = 3,
	["4"] = 4,
	["5"] = 5,
	["6"] = 6,
	["7"] = 7,
	["8"] = 8,
	["9"] = 9,
	["a"] = 10,
	["b"] = 11,
	["c"] = 12,
	["d"] = 13,
	["e"] = 14,
	["f"] = 15,
}

local function HexEncode(str)
	if type(str) ~= "string" then return "" end
	return (str:gsub(".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

local function HexDecode(hex)
	if type(hex) ~= "string" then return nil end
	if (#hex % 2) ~= 0 then return nil end
	local out = {}
	for i = 1, #hex, 2 do
		local hi = localHex[string.lower(hex:sub(i, i))]
		local lo = localHex[string.lower(hex:sub(i + 1, i + 1))]
		if hi == nil or lo == nil then return nil end
		out[#out + 1] = string.char(hi * 16 + lo)
	end
	return table.concat(out)
end

-- Diff the live profile against the shipped defaults so the export
-- string only carries what the player actually changed. Import
-- rebuilds the full profile (defaults + diff), so nothing is lost —
-- the string just stops paying for hundreds of untouched options.
local function ProfileDiff(cur, def)
    local out = nil
    for k, v in pairs(cur) do
        local d = (type(def) == "table") and def[k] or nil
        if type(v) == "table" and type(d) == "table" then
            if next(v) == nil then
                -- Player emptied a table the defaults populate — the
                -- sentinel is the only way the emptiness survives
                -- the round trip.
                if next(d) ~= nil then
                    out = out or {}
                    out[k] = { __zsbtEmpty = true }
                end
            else
                local sub = ProfileDiff(v, d)
                if sub ~= nil then
                    out = out or {}
                    out[k] = sub
                end
            end
        elseif d == nil or v ~= d then
            out = out or {}
            out[k] = v
        end
    end
    return out
end

-- Rebuild a complete profile: defaults with the diff applied on top.
local function ApplyProfileDiff(base, diff)
    for k, v in pairs(diff) do
        if type(v) == "table" and v.__zsbtEmpty == true then
            base[k] = {}
        elseif type(v) == "table" and type(base[k]) == "table" then
            ApplyProfileDiff(base[k], v)
        else
            base[k] = v
        end
    end
end

local function DeepCopyTable(src, dest)
    dest = dest or {}
    for k, v in pairs(src) do
        if type(v) == "table" then
            dest[k] = DeepCopyTable(v, dest[k])
        else
            dest[k] = v
        end
    end
    return dest
end

local function BuildSharePayloadFromProfile(profile)
    if type(profile) ~= "table" then return nil end

    local defaults = ZSBT.DEFAULTS and ZSBT.DEFAULTS.profile
    local diff = ProfileDiff(profile, defaults) or {}

    local payload = {
        _zsbt = "share",
        ver = 1,
        diff = true,
        addonVersion = ZSBT.VERSION,
        profile = diff,
    }
    return payload
end

function ZSBT.BuildTab_Profiles()
    return {
        type  = "group",
		name  = L["|cFFFFD100Import / Export|r"],
		order = 11,
        args  = {
            headerProfiles = {
                type  = "header",
                name  = L["|cFFFFD100Profile Management|r"],
                order = 1,
            },
            profileDesc = {
                type  = "description",
                name  = L["|cFF808C9EExport your current settings to share with others, or import a profile string to load someone else's configuration. Import will overwrite your current profile.|r"],
                order = 2,
                width = "full",
                fontSize = "medium",
            },
            spacer1 = {
                type = "description", name = " ", order = 3, width = "full",
            },
            exportBtn = {
                type    = "execute",
                name    = L["Export Current Profile"],
                desc    = L["Serialize your current profile into a versioned share string."],
                order   = 4,
                width   = "normal",
                func    = function()
                    local AceSerializer = LibStub("AceSerializer-3.0", true)
                    if not AceSerializer then
                        profileStatus = L["|cFFFF4444AceSerializer not available.|r"]
                        return
                    end
                    local profile = ZSBT.db and ZSBT.db.profile
                    if not profile then
                        profileStatus = L["|cFFFF4444No profile data found.|r"]
                        return
                    end

                    local payload = BuildSharePayloadFromProfile(profile)
                    local ok, serialized = pcall(function()
                        return AceSerializer:Serialize(payload)
                    end)
                    if not (ok and type(serialized) == "string" and serialized ~= "") then
                        profileStatus = L["|cFFFF4444Serialization failed.|r"]
                        LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                        return
                    end

                    local LibDeflate = LibStub("LibDeflate", true)
                    if LibDeflate then
                        -- Deflate + printable encode: ~10x shorter than the
                        -- legacy hex form on repetitive serializer text.
                        local compressed = LibDeflate:CompressDeflate(serialized, { level = 9 })
                        local printable = compressed and LibDeflate:EncodeForPrint(compressed)
                        if printable and printable ~= "" then
                            profileText = "ZSBT2:" .. printable
                            profileStatus = L["|cFF00CC66Profile exported! Copy the text below.|r"]
                        else
                            profileStatus = L["|cFFFF4444Compression failed.|r"]
                        end
                    else
                        -- No LibDeflate (broken install): legacy hex export
                        -- still produces a valid, if bulky, string.
                        profileText = "ZSBT1:" .. HexEncode(serialized)
                        profileStatus = L["|cFF00CC66Profile exported! Copy the text below.|r"]
                    end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            importBtn = {
                type    = "execute",
                name    = L["Import Profile"],
                desc    = L["Load settings from the text box below. This will overwrite your current profile."],
                order   = 5,
                width   = "normal",
                confirm = true,
                confirmText = L["This will overwrite your current profile settings. Are you sure?"],
                func    = function()
                    local AceSerializer = LibStub("AceSerializer-3.0", true)
                    if not AceSerializer then
                        profileStatus = L["|cFFFF4444AceSerializer not available.|r"]
                        return
                    end
                    if not profileText or profileText == "" then
                        profileStatus = L["|cFFFF4444Paste a profile string first.|r"]
                        return
                    end

                    local importStr = profileText
                    if type(importStr) == "string" then
                        local trimmed = importStr:gsub("^%s+", ""):gsub("%s+$", "")
                        if trimmed:sub(1, 6) == "ZSBT2:" then
                            local LibDeflate = LibStub("LibDeflate", true)
                            local decoded = LibDeflate and LibDeflate:DecodeForPrint(trimmed:sub(7))
                            local inflated = decoded and LibDeflate:DecompressDeflate(decoded)
                            if not inflated then
                                profileStatus = L["|cFFFF4444Invalid ZSBT2 string (decode failed).|r"]
                                LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                                return
                            end
                            importStr = inflated
                        elseif trimmed:sub(1, 6) == "ZSBT1:" then
                            local decoded = HexDecode(trimmed:sub(7))
                            if not decoded then
                                profileStatus = L["|cFFFF4444Invalid ZSBT1 string (decode failed).|r"]
                                LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                                return
                            end
                            importStr = decoded
                        end
                    end

                    local ok, data = AceSerializer:Deserialize(importStr)

                    local importedProfile = nil
                    local importKind = nil

                    if ok and type(data) == "table" then
                        if data._zsbt == "share" then
                            if data.ver ~= 1 then
                                profileStatus = L["|cFFFF4444Unsupported share string version.|r"]
                                LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                                return
                            end
                            if type(data.profile) == "table" then
                                if data.diff == true then
                                    -- Diff export: rebuild the complete
                                    -- profile (defaults + changes).
                                    local defaults = ZSBT.DEFAULTS and ZSBT.DEFAULTS.profile
                                    if type(defaults) == "table" then
                                        local merged = DeepCopyTable(defaults)
                                        ApplyProfileDiff(merged, data.profile)
                                        importedProfile = merged
                                    else
                                        importedProfile = data.profile
                                    end
                                else
                                    importedProfile = data.profile
                                end
                                importKind = "share"
                            end
                        elseif data._zsbt == nil and data.ver == nil then
                            importedProfile = data
                            importKind = "legacy"
                        end
                    end

                    if type(importedProfile) == "table" then
                        local profile = ZSBT.db.profile
                        for k, v in pairs(importedProfile) do
                            if k ~= "char" then
                                profile[k] = v
                            end
                        end

                        if importKind == "legacy" then
                            profileStatus = L["|cFF00CC66Legacy profile imported successfully! /reload to apply.|r"]
                        else
                            profileStatus = L["|cFF00CC66Profile imported successfully! /reload to apply.|r"]
                        end
                        if ZSBT.Addon and ZSBT.Addon.Print then
                            ZSBT.Addon:Print(L["Profile imported. Type /reload to apply all changes."])
                        end
                    else
                        profileStatus = L["|cFFFF4444Invalid profile string. Check that you pasted the complete text.|r"]
                    end
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            spacer2 = {
                type = "description", name = " ", order = 6, width = "full",
            },
            statusText = {
                type  = "description",
                name  = function() return profileStatus end,
                order = 7,
                width = "full",
                fontSize = "medium",
            },
            spacer3 = {
                type = "description", name = " ", order = 8, width = "full",
            },
            headerTextBox = {
                type  = "header",
                name  = L["Profile Data"],
                order = 9,
            },
            clearTextBox = {
                type  = "execute",
                name  = L["Clear"],
                desc  = L["Clear the text box."],
                order = 9.5,
                width = "half",
                func  = function()
                    profileText = ""
                    profileStatus = ""
                    LibStub("AceConfigRegistry-3.0"):NotifyChange("ZSBT")
                end,
            },
            profileTextBox = {
                type      = "input",
                name      = "",
                desc      = L["Profile data string. Export fills this, or paste an import string here."],
                order     = 10,
                multiline = 15,
                width     = "full",
                get       = function() return profileText end,
                set       = function(_, val)
                    profileText = val
                    profileStatus = ""
                end,
            },
        },
    }
end
