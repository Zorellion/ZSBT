-- Classes/Era/Shaman.lua — Shaman attribution stub for the Forever
-- client (Camelot, project 18). Loaded ONLY on Forever via the ClassDB
-- gate — mod.client = "era" makes this file inert on Retail.
--
-- Closes the school gates (book-derived ∪ wand ∪ physical whitelist,
-- elemental guardian schools) and declares the shaman's multi-target
-- cast kit from Forever client-data diffs (1.60.1 vs Classic Era)
-- and the wow-forever spell records (build 1.60.1.70532): Flame Shock
-- is the only outgoing DoT (diff retuned points only — era 12s/2s
-- holds); Riptide is a new Forever HoT (15s/3s, r3 1239243).

local ADDON_NAME, ZSBT = ...
if not ZSBT or not ZSBT.ClassDB then return end

local mod = {}
mod.client = "era"

mod.bookScopedKnowledge = true

-- Instant multi-target casts: budget seeds so each target's hit can
-- claim the name (direct lines self-limit to the real hit count).
--   Chain Lightning — jumps to ~3 targets (era-canonical; all eight
--     Forever rank ids covered name-keyed).
--   Fire Nova — on Forever this is a direct AoE SPELL, not a totem:
--     the diff shows "your Fire Nova spell… reduces its cooldown" and
--     the Fire Nova Totem ranks are dropped. Magma Totem stays a
--     pulsing totem — its ticks are pet/guardian-routed, NOT covered
--     by this budget path.
mod.castBudgetNames = {
	["Chain Lightning"] = 4,
	["Fire Nova"] = 8,
}

-- Flame Shock: the only outgoing DoT on Forever — the diff retuned
-- base points only, so era 12s / 2s fire ticks hold.
mod.dots = {
	{ names = { "Flame Shock" }, school = 4, interval = 2, duration = 12 },
}

-- Riptide: new Forever HoT — direct heal + 15s / 3s nature ticks.
mod.hots = {
	{ names = { "Riptide" }, interval = 3, duration = 15 },
}

-- Lightning Shield: reflective nature damage while the buff holds —
-- aura must be verifiably on the player when the wound lands. The
-- cast stays excluded (it deals no enemy damage itself); exclusion
-- denies cast anchoring only, the reflective claim still emits.
mod.reflective = {
	{ names = { "Lightning Shield" }, school = 8 },
}

-- Weapon imbues are Imbue-type weapon enchants, not auras — `imbue =
-- true` requires the named enchant verifiably on a melee hand before a
-- matching-school wound near a swing claims it. The wound displays the
-- imbue's own name (the book carries the imbue cast; the separate
-- proc-damage spell id isn't castable and won't resolve name-keyed).
-- Windfury's extra swings land as melee — the normal path names them;
-- Rockbiter deals no proc damage. The imbue casts stay excluded —
-- exclusion denies cast anchoring, not the claim.
mod.procRiders = {
	{ name = "Flametongue Weapon", school = 4,  minGap = 0.30, imbue = true },
	{ name = "Frostbrand Weapon",  school = 16, minGap = 0.30, imbue = true },
}

-- Denied outright: casts that never deal enemy damage — heals, buffs,
-- shields, and the totem summons (totem damage is pet/guardian-routed;
-- the summon cast's pending record could otherwise misname a swing).
mod.exclude = {
	-- Heals are deliberately UNexcluded: exclusion kills the cast anchor
	-- the outgoing-heal path names with (dsid), and the no-damage
	-- verdict already keeps them off damage claims.
	"Healing Stream Totem", "Mana Spring Totem", "Mana Tide Totem",
	"Searing Totem", "Magma Totem", "Fire Nova Totem",
	"Stoneclaw Totem", "Earthbind Totem", "Strength of Earth Totem",
	"Stoneskin Totem", "Tremor Totem", "Grounding Totem",
	"Windfury Totem", "Windwall Totem", "Grace of Air Totem",
	"Frost Resistance Totem", "Fire Resistance Totem",
	"Nature Resistance Totem", "Flametongue Totem",
	"Sentry Totem", "Poison Cleansing Totem", "Disease Cleansing Totem",
	-- Earth Shield is NOT excluded: it heals (reactive procs on the
	-- shielded target) — exclusion would kill the cast anchor.
	"Water Shield", "Lightning Shield",
	"Rockbiter Weapon", "Flametongue Weapon", "Frostbrand Weapon",
	"Windfury Weapon", "Ancestral Spirit", "Reincarnation",
	"Astral Recall", "Far Sight", "Water Walking", "Water Breathing",
	"Cure Disease", "Cure Poison", "Ghost Wolf",
	"Call of the Elements", "Call of the Ancestors", "Call of the Spirits",
	"Totemic Recall",
}

function mod.schoolAllowed(schoolMask, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(schoolMask)) then
		return nil
	end
	local allowed = ZSBT.ClassDB.BookAndWandSchoolMask()
	if allowed == nil then return nil end
	return bit.band(schoolMask, allowed) ~= 0
end

-- Fire Elemental (fire) and Earth Elemental (physical): if they arrive
-- as pet units their school gate is physical + fire; holy/frost/arcane
-- on a pet-routed hit is provably foreign. If Forever logs show them as
-- unverifiable guardians instead, drop this and let the generic gate
-- handle them (Retail Warlock.lua has the guardian pattern).
local PET_SCHOOLS = { [1] = true, [4] = true }

function mod.petSchoolAllowed(school, helpers)
	if not (helpers and helpers.safeNumber and helpers.safeNumber(school)) then
		return nil
	end
	return PET_SCHOOLS[school] == true
end

mod.toggles = {
	namePetMelee = true,
}

-- Own castable buffs — weapon imbues are enchants (not auras), so
-- they are not listed here; auraRules-seeded; Class-page tiles.
mod.buffs = {
	"Water Shield", "Earth Shield", "Lightning Shield",
	"Ghost Wolf", "Nature's Swiftness", "Elemental Mastery",
}

ZSBT.ClassDB.Register("SHAMAN", mod)
return mod
