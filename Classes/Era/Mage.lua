-- Classes/Era/Mage.lua — Mage attribution stub for the Forever client
-- (Camelot, project 18). Loaded ONLY on Forever via the ClassDB gate —
-- mod.client = "era" makes this file inert on Retail.
--
-- Closes the school gates (book-derived ∪ wand ∪ physical whitelist,
-- pet element schools, wand ranged family) and declares the mage's AoE
-- kit from Forever client-data diffs (1.60.1 vs Classic Era) and the
-- wow-forever spell records (build 1.60.1.70532).

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

-- Wand Shoot is the mage's ranged auto — same contract as the priest:
-- sid declared so PreferRangedLine + _wandSchool can gate off-element
-- wounds; 5019 is the unranked action id from the live book.
mod.ranged = { "Shoot" }
mod.rangedIds = { 5019 }

-- DoTs verified against the wow-forever spell records (max rank):
-- Fireball's rider dot and Pyroblast's are era-canonical (diffs retuned
-- points only); Ignite is the talent-procced burn; Frostfire Bolt keeps
-- its SoD-era rider. Flamestrike's ground zone is declared too — the
-- Forever diff moved its periodic effect to an apply-aura tick, so
-- standing-zone wounds still cadence-claim "Flamestrike" while the
-- direct hit claims via castBudgetNames.
mod.dots = {
	{ names = { "Fireball" },       school = 4,  interval = 2, duration = 8 },
	{ names = { "Pyroblast" },      school = 4,  interval = 3, duration = 12 },
	{ names = { "Ignite" },         school = 4,  interval = 2, duration = 4 },
	{ names = { "Frostfire Bolt" }, school = 20, interval = 3, duration = 9 },
	{ names = { "Flamestrike" },    school = 4,  interval = 2, duration = 8 },
}

mod.channels = {
	-- Era Blizzard: 8s channel, ~1s frost ticks (school 0x10).
	-- aoe=true: every tick wounds every mob in the area — off-target
	-- nameplate wounds claim it via resolveOffTargetChannel phase-lock.
	-- Forever may retune duration/cadence — a wrong interval fails to
	-- phase-lock and the tick stays generic, honest not misnamed.
	{ names = { "Blizzard" }, duration = 8.0, tickMin = 0.5, school = 16, interval = 1, aoe = true },
	-- Era Arcane Missiles: 5s channel, ~1s arcane ticks (school 0x40),
	-- single-target — no aoe flag, off-target wounds can't claim it.
	{ names = { "Arcane Missiles" }, duration = 5.0, tickMin = 0.5, school = 64, interval = 1 },
}

-- Denied outright: casts that never deal enemy damage — polymorphs,
-- wards/barriers, portals, conjures, utility. Evocation is a mana
-- channel whose pending record could otherwise lend its name to a
-- coincident wound (same defect class as warlock's misnames).
mod.exclude = {
	"Polymorph", "Blink", "Slow Fall", "Counterspell", "Spellsteal",
	"Remove Lesser Curse", "Detect Magic", "Dampen Magic", "Amplify Magic",
	"Arcane Intellect", "Arcane Brilliance", "Mana Shield", "Ice Barrier",
	"Fire Ward", "Frost Ward", "Invisibility", "Evocation",
	"Conjure Water", "Conjure Food", "Conjure Mana Ruby", "Conjure Mana Citrine",
	"Teleport: Stormwind", "Teleport: Ironforge", "Teleport: Darnassus",
	"Teleport: Orgrimmar", "Teleport: Undercity", "Teleport: Thunder Bluff",
	"Portal: Stormwind", "Portal: Ironforge", "Portal: Darnassus",
	"Portal: Orgrimmar", "Portal: Undercity", "Portal: Thunder Bluff",
}

-- Instant-cast multi-target spells: the cast seeds a budget so each
-- target's hit can claim the name (direct lines self-limit to the real
-- hit count). Confirmed present on Forever via the client-data diff —
-- none of these appear in the mage changed/dropped lists.
mod.castBudgetNames = {
	["Arcane Explosion"] = 8,
	["Cone of Cold"] = 8,
	["Blast Wave"] = 8,
	["Flamestrike"] = 8,
	["Frost Nova"] = 8,
}

-- book-derived ∪ wand element ∪ physical — see Era/Warlock.lua.
function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

-- Water Elemental: frost bolt kit + melee; fire/holy/shadow on a
-- pet-routed hit is provably foreign.
local PET_SCHOOLS = { [1] = true, [16] = true }

function mod.petSchoolAllowed(school, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(school)) then
		return nil
	end
	return PET_SCHOOLS[school] == true
end

mod.toggles = {
	namePetMelee = true,
}

-- Own castable buffs — auraRules-seeded; Class-page show/hide tiles.
mod.buffs = {
	"Frost Armor", "Ice Armor", "Mage Armor",
	"Arcane Intellect", "Arcane Brilliance",
	"Mana Shield", "Ice Barrier", "Fire Ward", "Frost Ward",
	"Amplify Magic", "Dampen Magic", "Ice Block",
	"Presence of Mind", "Combustion",
}

ZSBT.ClassDB.Register("MAGE", mod)
return mod
