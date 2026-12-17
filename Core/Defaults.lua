------------------------------------------------------------------------
-- Zore's Scrolling Battle Text - Default Configuration Values
-- Every user-configurable setting with its factory default.
-- Structure mirrors the AceDB profile schema.
------------------------------------------------------------------------

local ADDON_NAME, ZSBT = ...

ZSBT.DEFAULTS = {
    profile = {
        ------------------------------------------------------------------------
        -- Tab 1: General
        ------------------------------------------------------------------------
        general = {
            enabled       = true,       -- Master enable/disable
            combatOnly    = false,      -- Only show text during combat
            perCharacterProfile = false,
			numberFormat = "none",
            notificationsEnabled = true,
            autoRelaxOutgoingWhenSolo = false,
            instanceAwareOutgoing = true,
            strictOutgoingCombatLogOnly = false,
            quietOutgoingWhenIdle = false,
            quietOutgoingAutoAttacks = false,
            -- Context-tiered ownership model (veto-live vs veto-dead).
            -- deadFeedMode picks the single dead-feed behavior:
            -- "strict" (proven only) | "relaxed" (unproven flows) |
            -- "meter" (damage-meter totals). The four keys below are
            -- kept dormant for migration reads; UI and readers now use
            -- deadFeedMode.
            deadFeedMode = "meter",
            showUnprovenInGroups = false,
            pvpRelaxed = false,
			pvpStrictEnabled = true,
			pvpStrictDisableAutoAttackFallback = true,
			damageMeterOutgoingFallback = true,
			damageMeterIncomingFallback = true,
			autoAttackRestrictFallback = true,
			forceCritsInline = false,
			alwaysReselectFilter = false,
			critsRidePath = true,
			inlineCrit = {
				scale = 1.12,
				durationMult = 1.15,
				fx = "None",
				fxIntensity = 1.0,
				face = nil,
				outline = nil,
				useScale = true,
				size = 28,
			},
			quickControlBarEnabled = false,
			quickControlBarPos = { x = 0, y = 220 },

			-- Unlock-mode alignment grid + snap-to-grid.
			gridShow = false,
			gridSnap = false,

			-- Minimap button (simple native button, no LDB libs)
			minimap = {
                hide  = false,
                angle = 220,
            },

            -- Master font settings
            font = {
                face    = "Friz Quadrata TT",   -- Default WoW font
                size    = 18,
                outline = "Thin",               -- None / Thin / Thick / Monochrome
                alpha   = 1.0,                  -- 0.0 - 1.0
            },

            -- Crit font overrides (falls back to master font if nil)
            critFont = {
                face    = nil,                  -- nil = use master font face
                size    = 28,                   -- Bigger for crits
                outline = "Thick",              -- Bolder outline
                scale   = 1.5,                  -- Scale multiplier vs normal
                useScale = false,
                anim = "Pow",
            },

            			-- Suppress Blizzard's floating combat text on load
			suppressBlizzardFCT = true,
			blizzardFCTSuppressMode = "all",
			hideBlizzardFCT = true,
			hideBlizzardFCTOutgoing = true,
			hideBlizzardFCTIncomingDamage = true,
			hideBlizzardFCTIncomingHealing = true,
			hideBlizzardFCTReactives = true,
			hideBlizzardFCTXPRepHonor = true,
			hideBlizzardFCTResourceGains = true,
			hideBlizzardFCTPet = true,
        },

        notifications = {
            combatState = false,
            enterCombat = true,
            leaveCombat = true,
			playerXP = true,
			honor = true,
			reputation = true,
			companionXP = true,
			lootItems = true,
			lootMoney = true,
			lootCurrency = true,
			tradeskillUps = true,
			tradeskillLearned = true,
			interrupts = true,
			caststops = false,
            cooldowns = true,
            auras = true,
            buffs = true,
            debuffs = true,
            power = true,
            procs = true,
            triggers = true,
			levelUp = true,
			externalAddons = true,
        },

		notificationsRouting = {
			combatState = "Notifications",
			enterCombat = "Notifications",
			leaveCombat = "Notifications",
			playerXP = "Notifications",
			honor = "Notifications",
			reputation = "Notifications",
			companionXP = "Notifications",
			lootItems = "Notifications",
			lootMoney = "Notifications",
			lootCurrency = "Notifications",
			tradeskillUps = "Notifications",
			tradeskillLearned = "Notifications",
			interrupts = "Notifications",
			caststops = "Notifications",
			externalAddons = "Notifications",
			cooldowns = "Notifications",
			auras = "Notifications",
			buffs = "Notifications",
			debuffs = "Notifications",
			power = "Notifications",
			procs = "Notifications",
			triggers = "Notifications",
		},

		notificationsTemplates = {
			combatState = "%e",
			enterCombat = "%e",
			leaveCombat = "%e",
			playerXP = "%e",
			honor = "%e",
			reputation = "%e",
			companionXP = "%e",
			lootItems = "+%a %e (%t)",
			lootMoney = "+%e",
			lootCurrency = "+%a %e (%t)",
			tradeskillUps = "%e +%a (%t)",
			tradeskillLearned = "Learned: %e",
			interrupts = "%t Interrupted!",
			caststops = "%t Interrupted!",
			externalAddons = "%e",
			cooldowns = "%e",
			auras = "%e",
			buffs = "%e",
			debuffs = "%e",
			power = "%e",
			procs = "%e",
			triggers = "%e",
			levelUp = "Level %e!",
		},

		notificationsMoneyFormat = {
			lootMoney = "text",
		},

		notificationsPerType = {
			combatState = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			enterCombat = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None", stopOnLeaveCombat = false } },
			leaveCombat = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			playerXP = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			honor = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			reputation = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			companionXP = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			lootItems = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			lootMoney = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			lootCurrency = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			tradeskillUps = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			tradeskillLearned = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			levelUp = {
				critAnim = "Flip",
				critScale = 3,
				critIntensity = 0.9,
				duration = 3.5,
				delay = 0,
				statsLine = true,
				hideToast = true,
				style = {
					fontOverride = true,
					fontFace = "ZSBT: airstrike",
					fontOutline = "Thick",
					fontSize = 24,
					color = { r = 1.0, g = 0.8509804010391235, b = 0.2666666805744171 },
				},
				sound = { enabled = true, soundKey = "ZSBT: Level Up Riff 5", stopCombatSounds = true },
			},
			externalAddons = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			cooldowns = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			auras = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			buffs = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			debuffs = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			power = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			procs = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
			triggers = { style = { fontOverride = false }, sound = { enabled = false, soundKey = "None" } },
		},

		comboPoints = {
			enabled = false,
			powerType = 4,
			attachArea = "None",
			anchor = "Bottom",
			xOffset = 7,
			yOffset = 128,
			format = "pips",
			color = { r = 0.8274510502815247, g = 0.0, b = 0.03921568766236305 },
			emptyColor = { r = 0.35, g = 0.35, b = 0.35 },
			outlineColor = { r = 0.0, g = 0.0, b = 0.0 },
			fontSize = 0,
			fontOverride = true,
			fontFace = "ZSBT: Bungee",
			fontOutline = "Thin",
			fontScale = 2.0,
			width = 257,
			height = 77,
			hideAtZero = true,
			hideOutOfCombat = true,
			fullSoundEnabled = false,
			fullSoundKey = "ZSBT: Finish Him",
			fullEffect = "none",
		},

		levelUpFrame = {
			xOffset = 10,
			yOffset = 289,
			width = 340,
			height = 110,
		},

		interruptAlerts = {
			scrollArea = "Notifications",
			color = { r = 1.0, g = 0.6, b = 0.0 },
			fontOverride = false,
			fontFace = "Friz Quadrata TT",
			fontOutline = "Thin",
			fontSize = 18,
			soundEnabled = false,
			sound = "None",
			chatEnabled = false,
			chatChannel = "SAY",
			chatTemplate = "%p %s interrupted %t!",
		},

		loot = {
			alwaysShowQuestItems = true,
			showCreated = false,
			qualityExclusions = {},
			itemExclusions = {},
			itemsAllowed = {},
		},

        ------------------------------------------------------------------------
        -- Tab 2: Scroll Areas
        ------------------------------------------------------------------------
        scrollAreas = {
            ["Outgoing"] = {
                xOffset   = 250,
                yOffset   = -10,
                width     = 100,
                height    = 300,
                alignment = "Center",
                direction = "Up",
                animation = "Parabola",
                parabolaSide = "Right",
                parabolaIntensity = 1.0,
                animSpeed = 1.0,
            },
            ["Incoming"] = {
                xOffset   = -250,
                yOffset   = -10,
                width     = 100,
                height    = 300,
                alignment = "Center",
                direction = "Up",
                animation = "Parabola",
                parabolaSide = "Left",
                parabolaIntensity = 1.0,
                animSpeed = 1.0,
            },
            ["Notifications"] = {
                xOffset   = 0,
                yOffset   = 200,
                width     = 300,
                height    = 100,
                alignment = "Center",
                direction = "Up",
                animation = "Straight",
                animSpeed = 1.0,
            },
        },

        ------------------------------------------------------------------------
        -- Tab 3: Incoming
        ------------------------------------------------------------------------
        incoming = {
            damage = {
                enabled       = true,
                scrollArea    = "Incoming",
				critScrollArea = nil,
                showFlags     = true,
                minThreshold  = 0,
                showMisses    = true,
            },
            healing = {
                enabled       = true,
                scrollArea    = "Incoming",
				critScrollArea = nil,
                showHoTTicks  = true,
                showOverheal  = false,
                showHealerNames = true,
                minThreshold  = 0,
            },
            showSpellIcons  = false,
            showSpellIconsResolved = true,
            showSpellIconsFallback = true,
            iconSide        = "left",
            useSchoolColors = true,
            customDamageColor  = { r = 1.00, g = 0.25, b = 0.25 },
            customHealingColor = { r = 0.20, g = 1.00, b = 0.20 },
            customColor     = { r = 1, g = 1, b = 1 },
            misses = {
                scrollArea = nil,  -- nil -> damage.scrollArea
                color      = { r = 0.70, g = 0.70, b = 0.70 },
                hidden     = {},   -- { DODGE=true, ... } per-subtype hides
            },
        },

        ------------------------------------------------------------------------
        -- Tab 4: Outgoing
        ------------------------------------------------------------------------
        		outgoing = {
			damage = {
				enabled        = true,
				scrollArea     = "Outgoing",
				showTargets    = false,
                autoAttackMode = "Show All",
                minThreshold   = 0,
                showMisses     = true,
                linePairDelay  = 0.20,
                -- Unattributed candidates always queue for line
                -- arbitration (ranked claiming made gate suppression
                -- redundant); key kept dormant, UI removed.
                arbitrateGenerics = true,
                -- TESTING: let cast/swing-proven hits emit without a
                -- proof line when the retry confirms none is coming.
                provenNoLine = false,
            },
            healing = {
                enabled       = true,
                scrollArea    = "Outgoing",
                showOverheal  = false,
                minThreshold  = 0,
            },
            crits = {
                enabled = false,
                scrollArea = "Outgoing",
                sticky = true,
                color = { r = 1.00, g = 1.00, b = 0.00 },
                soundEnabled = false,
                sound = "None",
                minSoundAmount = 0,
                instanceSoundMode = "Only when amount is known",
            },
            showSpellNames = false,
            showSpellIcons = false,
            showEmpowerIcons = true,
            iconSide = "left",
            useSchoolColors = true,
            customDamageColor  = { r = 1.00, g = 0.25, b = 0.25 },
            customHealingColor = { r = 0.20, g = 1.00, b = 0.20 },
            misses = {
                scrollArea = nil,  -- nil -> damage.scrollArea
                color      = { r = 0.70, g = 0.70, b = 0.70 },
                hidden     = {},   -- { DODGE=true, ... } per-subtype hides
            },
        },

        ------------------------------------------------------------------------
        -- Tab 5: Pets
        ------------------------------------------------------------------------
        pets = {
            enabled       = true,
            scrollArea    = "Outgoing",
            aggregation   = "Generic (\"Pet Hit X\")",
            minThreshold  = 0,
            mergeWindowSec = 0,
            showCount = true,
            showSpellIcons = false,
			outgoingDamageColor = { r = 1.00, g = 1.00, b = 1.00 },
			outgoingCritColor = { r = 1.00, g = 1.00, b = 0.00 },
            showHealing = false,
            healScrollArea = "Outgoing",
            healMinThreshold = 0,
			incomingHealColor = { r = 0.60, g = 0.80, b = 0.60 },
			incomingHealCritColor = { r = 0.80, g = 1.00, b = 0.00 },
			showIncomingDamage = false,
			incomingDamageScrollArea = "Pet Incoming",
			incomingDamageMinThreshold = 0,
			incomingDamageColor = { r = 1.00, g = 0.30, b = 0.30 },
			incomingDamageCritColor = { r = 1.00, g = 0.80, b = 0.20 },
        },

        ------------------------------------------------------------------------
        -- Tab 6: Spam Control
        ------------------------------------------------------------------------
        spamControl = {
            merging = {
                enabled     = false,
                window      = 1.5,
                showCount   = true,
                mergeCrits  = false,
                incomingEnabled = true,
                incomingWindow  = 0.20,
                secretStyle     = "last",
            },
            whirlwindAggregate = {
                enabled = false,
                window = 0.60,
                showCount = true,
            },
            auraGlobal = {
                showUnconfiguredGains = true,
                showUnconfiguredFades = true,
                showUnconfiguredDebuffGains = true,
                showUnconfiguredDebuffFades = true,
            },
            routing = {
                spellRulesDefaultArea = "Outgoing",
            },
            templates = {
                autoApplyOnSpecChange = false,
                applyAllSpecs = true,
            },
            throttling = {
                minDamage     = 0,
                minHealing    = 0,
                hideAutoBelow = 0,
            },
            pulseEngine = {
                maxBucketSize   = 120,
                maxWorkPerPulse = 80,
            },
            suppressDummyDamage = false,
        },

        ------------------------------------------------------------------------
        -- Tab 7: Cooldowns
        ------------------------------------------------------------------------
        cooldowns = {
            enabled    = true,
            scrollArea = "Notifications",
            format     = "%s Ready!",
            sound      = "None",
			showSpellIcon = false,
            tracked    = {},
        },

        ------------------------------------------------------------------------
        -- Tab 8: Media
        ------------------------------------------------------------------------
        media = {
            soundChannel = "SFX",
            sounds = {
                lowHealth     = "None",
                cooldownReady = "None",
            },
            custom = {
                fonts = {
                    -- [displayName] = "path"
                },
                sounds = {
                    -- [displayName] = "path"
                },
            },
            schoolColors = {
                physical = { r = 1.00, g = 1.00, b = 0.00 },
                holy     = { r = 1.00, g = 0.90, b = 0.50 },
                fire     = { r = 1.00, g = 0.30, b = 0.00 },
                nature   = { r = 0.30, g = 1.00, b = 0.30 },
                frost    = { r = 0.40, g = 0.80, b = 1.00 },
                shadow   = { r = 0.60, g = 0.20, b = 1.00 },
                arcane   = { r = 1.00, g = 0.50, b = 1.00 },
            },
        },

        ------------------------------------------------------------------------
        -- Diagnostics
        ------------------------------------------------------------------------
        diagnostics = {
            debugLevel     = 0,
            cooldownsDebugLevel = 0,
			debugDefaultLevel = 0,
			debugChatFrame = 1,
			debugChannels = {
				core = 0,
				cooldowns = 0,
				incoming = 0,
				outgoing = 0,
				triggers = 0,
				notifications = 0,
				ui = 0,
				diagnostics = 0,
				safety = 0,
				perf = 0,
			},
            captureEnabled = false,
            auditLogMax    = 8000,
            maxEntries     = 1000,
            qHead          = 1,
            qTail          = 0,
            qCount         = 0,
            log            = {},
        },
    },
    char = {
        ui = {
            help = {
                expanded = false,
                selected = "gettingStarted",
            },
            configWindow = {
                width = 900,
                height = 820,
            },
        },
        spamControl = {
            spellRules = {
                -- [spellID] = { enabled=true, throttleSec=0.20 }
            },
            auraRules = {
                -- [spellID] = { enabled=true, suppressGain=false, suppressFade=false }
                -- ["name:Exact Buff Name"] = same shape; matches every rank and is
                -- the only rule form that can match secret aura names in combat.
            },
            debuffRules = {
                -- same shape as auraRules; consulted for harmful auras only.
            },
        },
        cooldowns = {
            tracked = {},
        },
        triggers = {
            enabled = true,
            items = {
                -- { id="...", enabled=true, eventType="AURA_GAIN", spellId=123, throttleSec=0, action={text="{spell}!", scrollArea="Notifications", sound="None", color={r=1,g=1,b=1}} }
            },
        },
    },
    global = {
        migrations = {
            rulesToChar_v1 = false,
        },
    },
}

-- Shared accessor: the shipped default for the dead-feed fallback mode.
-- Config UI and the quick bar both use this for "Reset to Default".
function ZSBT._defaultDeadFeedMode()
    local g = ZSBT.DEFAULTS and ZSBT.DEFAULTS.profile and ZSBT.DEFAULTS.profile.general
    return (g and g.deadFeedMode) or "meter"
end
