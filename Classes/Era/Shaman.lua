-- Classes/Era/Shaman.lua — Shaman attribution stub for the Forever
-- client (Camelot, project 18). Loaded ONLY on Forever via the ClassDB
-- gate — mod.client = "era" makes this file inert on Retail.
--
-- Closes the school gates (book-derived ∪ wand ∪ physical whitelist,
-- elemental guardian schools) and declares the shaman's multi-target
-- cast kit from Forever client-data diffs (1.60.1 vs Classic Era).
-- No dots/channels/exclude yet: unverified era mechanics stay generic
-- rather than misnamed (verify from a Camelot log before declaring).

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

ZSBT.ClassDB.Register("SHAMAN", mod)
return mod
