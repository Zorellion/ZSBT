-- Classes/Era/Druid.lua — Druid attribution stub for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- Closes the generic school gate (book-derived ∪ wand ∪ physical
-- whitelist) and declares the druid's dot/AoE kit from Forever
-- client-data diffs (1.60.1 vs Classic Era) and the wow-forever spell
-- records (build 1.60.1.70532). Force of Nature treants do not exist
-- on Forever (31pt Balance talent is Moonkin Form) — no guardians,
-- no petSchoolAllowed.

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

-- DoTs verified against the wow-forever spell records (max rank):
-- durations/intervals below are the Forever client values — Forever
-- flattened Rip to 12s at all combo points (era was CP-varying).
mod.dots = {
	{ names = { "Moonfire" },     school = 64, interval = 3, duration = 12 }, -- arcane, r10 9835
	{ names = { "Insect Swarm" }, school = 8,  interval = 2, duration = 12 }, -- nature, r6 24977
	{ names = { "Lacerate" },     school = 1,  interval = 3, duration = 15 }, -- bleed, stacks x5
	{ names = { "Rake" },         school = 1,  interval = 3, duration = 9 },  -- bleed (r4 9904)
	{ names = { "Rip" },          school = 1,  interval = 2, duration = 12 }, -- fixed 12s all CP
	{ names = { "Entangling Roots" }, school = 8, interval = 3, duration = 27 }, -- nature DoT on Forever
	{ names = { "Pounce" },       school = 1,  interval = 3, duration = 18 }, -- stealth-opener bleed
	-- Primal Bite is direct-only on Forever (no periodic effect).
}

mod.channels = {
	-- Era Hurricane: 10s channel, ~1s nature ticks (school 0x8).
	-- aoe=true: every tick wounds every mob in the area — off-target
	-- nameplate wounds claim it via resolveOffTargetChannel phase-lock.
	-- Forever may retune duration/cadence — a wrong interval fails to
	-- phase-lock and the tick stays generic, honest not misnamed.
	{ names = { "Hurricane" }, duration = 10.0, tickMin = 0.5, school = 8, interval = 1, aoe = true },
}

-- Instant multi-target casts: budget seeds so each target's hit can
-- claim the name (direct lines self-limit to the real hit count).
mod.castBudgetNames = {
	["Swipe"] = 3, -- bear-form frontal, ~3 targets (era-canonical)
	-- Primal Bite cleaves only under Berserk on Forever — left
	-- undeclared rather than over-claim outside the window.
}

-- HoTs are module-declared only (no book fallback) — HotEntry needs
-- deliberate cadence data, and the collector seeds a record on cast
-- then claims friendly-unit HEALs while the aura verifies. Era values:
-- Rejuvenation 12s w/ 3s ticks; Regrowth carries a 21s HoT tail after
-- its direct heal. Forever may retune — interval is a cadence hint.
mod.hots = {
	{ names = { "Rejuvenation" }, interval = 3, duration = 12 },
	{ names = { "Regrowth" },     interval = 3, duration = 21 },
	-- Tranquility is channeled, but its party heals arrive on the same
	-- friendly-HEAL path: the cast-armed record phase-locks the 2s
	-- ticks for the channel's 8s.
	{ names = { "Tranquility" },  interval = 2, duration = 8 },
	-- Wild Growth: Forever-new smart heal with a 7s / 1s HoT tail.
	{ names = { "Wild Growth" },  interval = 1, duration = 7 },
}

-- Maul is a next-swing bear attack: the cast marks the next physical
-- wound for the name — resolved name-keyed (rank sids vary).
mod.nextSwingNames = { "Maul" }

-- Thorns: reflective nature damage while the buff holds. Aura-gated —
-- the buff must be verifiably on the player when the wound lands.
mod.reflective = {
	{ names = { "Thorns" }, school = 8 },
}

-- Denied outright: casts that never deal enemy damage — without
-- exclusion a pending record's name can ride a coincident wound.
-- Heals stay UNexcluded: their landing names through the cast-window
-- heal path (Healing Touch precedent).
mod.exclude = {
	-- buffs / utility
	"Mark of the Wild", "Gift of the Wild", "Thorns",
	"Omen of Clarity", "Nature's Grasp", "Barkskin",
	"Innervate", "Rebirth", "Hibernate", "Soothe Animal",
	"Faerie Fire", "Faerie Fire (Feral)",
	-- feral non-damage
	"Prowl", "Dash", "Tiger's Fury", "Berserk",
	"Growl", "Challenging Roar", "Demoralizing Roar",
	"Bash", "Feral Charge", "Enrage",
	"Cower", "Feline Grace",
	-- shapeshifts
	"Bear Form", "Dire Bear Form", "Cat Form",
	"Aquatic Form", "Travel Form", "Moonkin Form",
	"Teleport: Moonglade",
}

-- Druids can't equip wands, so the wand term is always absent; the set
-- is effectively book-derived ∪ physical (nature/arcane kit plus feral
-- melee — weapon procs outside the book set are the accepted residual).
function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

-- Own castable buffs — seeded into the auraRules store at login so
-- the watched-presence scanner tracks their gain/fade lines; each is
-- a Class-page "Self buffs" tile for show/hide.
mod.buffs = {
	"Mark of the Wild", "Gift of the Wild", "Thorns",
	"Omen of Clarity", "Nature's Grasp", "Barkskin", "Innervate",
	"Bear Form", "Dire Bear Form", "Cat Form", "Travel Form",
	"Aquatic Form", "Moonkin Form", "Prowl", "Dash", "Tiger's Fury",
}

ZSBT.ClassDB.Register("DRUID", mod)
return mod
