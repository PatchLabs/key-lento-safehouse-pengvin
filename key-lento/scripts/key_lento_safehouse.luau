-- Key Lento Safehouse — v1.4.1 (restore build)
--
-- An independent PengVIn/VISE implementation: after the Chapter 1 fire, Jason's Key Lento house
-- is left burnt-out inside and out. This script restores the house's look — near the house it
-- removes the fire and damage IPLs, requests the intact ones and puts the interior entity sets
-- back the way they were. The map icon, bed and wardrobe come from the game's own safehouse
-- system once tools/Own-JasonsHouse.py has handed the property back to your save — the script
-- does not add them itself.
--
-- Safety: it only acts once it has seen the burnt look active near the house (a pre-fire save
-- is left untouched), holds off while a story mission is running, re-asserts the restore
-- whenever the game re-arms the burnt look (cell reload, fast travel, mission end), and logs
-- one-time status lines instead of spamming the VISE log. The IPL status readout (one line,
-- once per session) shows which fire/intact IPLs the game actually has active, for verification.
--
-- v1.4.1: how a "visit" is tracked changed. There is no near/far boolean any more; the tick
-- accumulates the time spent away from the house, and coming back after any absence counts as a
-- fresh visit that re-arms the gate, the per-visit request memo and the announcements. Restore
-- announcements are now driven by state transitions — a cycle that changes something right after
-- one that didn't — instead of per-visit "told" flags, so the log stays quiet while the restore
-- is simply being held in place and speaks again on the next genuine change.
-- v1.4.0: the restore runs as three phases — burnt-look sweep, intact-look requests, interior
-- set repair — over one flat entity-set plan; log lines go straight out (a cycle emits at most
-- a handful of them, and cycles are 45 ticks apart). The disc-golf yard feature of earlier
-- builds is gone.

local ENABLED = true

-- ---------- game facts ----------
-- The house (Key Lento): building centre, from the game's own estate data.
local HOUSE = { -2350.4, -5530.5, 6.0 }
local NEAR, CHECK_EVERY = 350.0, 45

-- The burnt-out look (fire, aftermath, broken steps/roof): removed when restoring. The game's
-- .#map entries double the area name, so both the single- and doubled-prefix forms are listed;
-- a form that never goes active only ever acts as an extra removal candidate.
local BURNT_IPLS = {
    "ky_35_billionaire_house_fire",
    "ky_35_billionaire_house_fire_slod",
    "ky_35_ky_35_billionaire_house_fire",
    "ky_35_ky_35_billionaire_house_fire_slod",
    "ky_35_playerhouse_aftermath",
    "ky_35_playerhouse_aftermath_lod",
    "ky_35_player_broken_steps",
    "ky_35_player_broken_steps_02",
    "ky_35_player_broken_steps_singles",
    "ky_35_player_broken_roof",
}
-- The intact look (the house as it was before the fire): requested when restoring.
local RESTORED_IPLS = {
    "ky_35_billionaire_house_1",
    "ky_35_billionaire_house_1_slod",
    "ky_35_ky_35_billionaire_house_1",
    "ky_35_ky_35_billionaire_house_1_slod",
    "ky_35_player_fixed_steps",
    "ky_35_player_fixed_steps_02",
    "ky_35_player_fixed_steps_singles",
    "ky_35_player_completed_roof",
    "ky_35_player_completed_slats",
    "ky_35_player_completed_steps",
    "ky_35_playerhouse_interior",
}
-- The house interior's entity sets and their state before the fire, as one flat plan walked in
-- a fixed order (game data mined from the interior's own entity-set table): 9 active, 39 not.
local SET_PLAN = {
    { "0xB1944400", false }, { "0xD70191C4", false }, { "0x06884C7B", false }, { "0x4F0FAB8B", true },
    { "0x7880A5A0", false }, { "0x70A232AD", false }, { "0xEE09F148", false }, { "0xD77F7717", false },
    { "0x78776D6E", false }, { "0xE479904D", false }, { "0xC8688877", true },  { "0xF373BD48", false },
    { "0x94FD3F7A", false }, { "0x560641BC", true },  { "0x4D96C241", true },  { "0xA4EB6C43", false },
    { "0x870099A5", false }, { "0xF53C6278", false }, { "0xA1C8F7FC", false }, { "0x04ADAF5E", false },
    { "0x4E099AFE", true },  { "0x5A6D6AB7", false }, { "0x7DC00CDF", false }, { "0x6895E28B", false },
    { "0x683A7B42", false }, { "0x5790D9EF", true },  { "0x27D69B70", false }, { "0x39EE3F9F", false },
    { "0x8821F864", false }, { "0x749BD158", false }, { "0x7EBE9BBF", false }, { "0x88E0B003", false },
    { "0xE9642E47", false }, { "0x9521A742", false }, { "0x4E123323", false }, { "0x9E3BB22D", false },
    { "0x5FE36F79", true },  { "0xCE6E5524", false }, { "0xC3D013A2", false }, { "0xC64B28C7", false },
    { "0x2462B9ED", false }, { "0xAB5C6C8C", false }, { "0xFAEC3800", false }, { "0xBDA4F2B4", false },
    { "0xB3C5DEF6", false }, { "0x1AB6612D", false }, { "0xD3968ADD", true },  { "0xE960744F", true },
}

-- ---------- native bridge ----------
-- One call into the game's native table. On success every return value comes back as-is; on
-- error the call simply yields nothing, so callers treat a nil first value as "no answer".
local function invoke(nativeName, signature, ...)
    local ok, first, second, third = pcall(vise.native.call, nativeName, signature, ...)
    if ok then
        return first, second, third
    end
    return nil
end

-- Player position as (x, y, z), or nil when the player ped or the coords call is unavailable.
local function playerPosition()
    local ped = invoke("PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil then
        return nil
    end
    return invoke("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
end

local function iplActive(name)
    return invoke("STREAMING::IS_IPL_ACTIVE_HASH", "u64->b", vise.mm3_64(name))
end

local function iplRemove(name)
    invoke("STREAMING::REMOVE_IPL_HASH", "u64->", vise.mm3_64(name))
end

local function iplRequest(name)
    invoke("STREAMING::REQUEST_IPL_HASH", "u64->", vise.mm3_64(name))
end

-- Hold while a story mission is running: the mission's own streaming owns the house look then.
-- Only an explicit true blocks — a missing story table or a failing probe counts as "not running".
local function missionOwnsScene()
    local ok, flag = pcall(function()
        return (vise :: any).story.is_mission_active()
    end)
    return ok == true and flag == true
end

-- ---------- log ----------
-- One line per event, straight to the VISE log: a restore cycle emits at most a handful of
-- lines (status, two announcements, mission notices) and cycles are 45 ticks apart, so no
-- buffering is needed to keep bursts readable.
local LOG_PREFIX = "Key Lento Safehouse: "
local function noteMsg(text)
    vise.log(LOG_PREFIX .. text)
end

-- ---------- restore state ----------
local statusLogged = false
local burntSeen = false -- post-fire gate: a burnt/aftermath IPL has been seen active near the house;
                        -- the restore actions run only once/after it has, so a pre-fire save (which
                        -- never arms those IPLs) is left untouched. Re-armed on a fresh visit or a
                        -- mission end, so the next approach/mission needs fresh evidence.
local intactAsked = {}  -- [name] = true — intact IPL already requested this visit; cleared
                        -- whenever the burnt look returns or a mission ends, so a re-burnt house
                        -- gets its intact look back without leaving the area
local heldForMission = false
-- Announcement state: a cycle reports the exterior/interior restore only when it changes
-- something right after a cycle that didn't (a 0 -> positive transition). That keeps the log to
-- one line per restore episode with no per-visit flags; both go back to 0 on a fresh visit (see
-- the tick) so a re-approach that actually changes something reports again.
local lastExteriorChanges, lastInteriorRepaired = 0, 0

-- One-time status readout: shows which fire/intact IPLs the game actually has active (and which
-- name form resolves) — verification that doesn't depend on the visuals. Includes the
-- doubled-prefix house_1 form on purpose: the motel research showed doubled name forms never go
-- active, but that was evidence for one area only — this line settles it for ky_35 in-game
-- before a later version prunes it from the request list.
local STATUS_PROBES = {
    "ky_35_billionaire_house_fire", "ky_35_playerhouse_aftermath",
    "ky_35_player_broken_steps", "ky_35_billionaire_house_1",
    "ky_35_ky_35_billionaire_house_1",
    "ky_35_player_fixed_steps", "ky_35_playerhouse_interior",
}
local function logIplStatus()
    if statusLogged then
        return
    end
    statusLogged = true
    local parts = {}
    for _, n in ipairs(STATUS_PROBES) do
        parts[#parts + 1] = string.format("%s=%s", n:gsub("^ky_35_", ""), tostring(iplActive(n)))
    end
    noteMsg("IPL status: " .. table.concat(parts, ", "))
end

-- Phase 1 — sweep/sensor: remove every burnt-form IPL that is active; the first hit is the
-- post-fire evidence that opens the gate. Returns (evidence, removedCount). The game re-arms
-- the burnt look between checks (its streaming system owns that content), so sweeping every
-- cycle is what keeps the fire off across cell reloads, fast travel and save loads.
local function sweepBurnt()
    local evidence, removed = false, 0
    for _, name in ipairs(BURNT_IPLS) do
        if iplActive(name) then
            evidence = true
            iplRemove(name)
            removed += 1
        end
    end
    return evidence, removed
end

-- Phase 2 — requests: ask for each intact IPL at most once per visit (intactAsked is
-- cleared whenever the burnt look returns or a mission ends). A failed probe (nil) is left
-- for a later cycle; only an explicit false is asked for.
local function requestIntact()
    local requested = 0
    for _, name in ipairs(RESTORED_IPLS) do
        if not intactAsked[name] and iplActive(name) == false then
            iplRequest(name)
            intactAsked[name] = true
            requested += 1
        end
    end
    return requested
end

-- Phase 3 — interior: once the house interior has streamed in (ready), walk the set plan and
-- put every entity set back to its pre-fire state. Returns the number of sets changed.
local function repairInterior()
    local interiorId = invoke("INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", HOUSE[1], HOUSE[2], HOUSE[3])
    if interiorId == nil or interiorId == 0 then
        return 0
    end
    if invoke("INTERIOR::IS_INTERIOR_READY", "i32->b", interiorId) ~= true then
        return 0
    end
    local repaired = 0
    for _, plan in ipairs(SET_PLAN) do
        local setHash, wanted = plan[1], plan[2]
        local active = invoke("INTERIOR::IS_INTERIOR_ENTITY_SET_ACTIVE", "i32,u32->b", interiorId, tonumber(setHash))
        if active ~= nil and active ~= wanted then
            if wanted then
                invoke("INTERIOR::ACTIVATE_INTERIOR_ENTITY_SET", "i32,u32,i32,b->", interiorId, tonumber(setHash), 0, false)
            else
                invoke("INTERIOR::DEACTIVATE_INTERIOR_ENTITY_SET", "i32,u32,b->", interiorId, tonumber(setHash), false)
            end
            repaired += 1
        end
    end
    return repaired
end

-- One restore cycle: mission hold -> (re)gate -> sweep -> requests -> interior.
local function restoreCycle()
    if missionOwnsScene() then
        if not heldForMission then
            heldForMission = true
            noteMsg("a story mission is running — holding the restore until it is over")
        end
        return
    end
    if heldForMission then
        heldForMission = false
        -- the mission's streaming may have re-burnt the house, dropped the intact IPLs, or
        -- changed the state entirely: clear the per-visit memo and re-gate, so the next
        -- cycle acts again only on fresh evidence of the burnt look. The announcement state is
        -- left alone — the player never left, so a held restore is not re-announced.
        burntSeen, intactAsked = false, {}
        noteMsg("story mission over — resuming the restore")
    end
    logIplStatus()
    local evidence, removed = sweepBurnt()
    if evidence then
        burntSeen = true
        -- the game re-armed the burnt look while we were nearby: the intact IPLs may have been
        -- dropped with it, so forget the per-visit memo and re-request them in this same cycle
        intactAsked = {}
    end
    if not burntSeen then
        return -- pre-fire gate: no restore actions until the burnt look has actually been seen
    end
    local changes = removed + requestIntact()
    if changes > 0 and lastExteriorChanges == 0 then
        noteMsg(string.format("house exterior restored (%d change(s)); keeping it that way while you are nearby", changes))
    end
    lastExteriorChanges = changes
    local repaired = repairInterior()
    if repaired > 0 and lastInteriorRepaired == 0 then
        noteMsg(string.format("house interior restored (%d entity set(s) changed)", repaired))
    end
    lastInteriorRepaired = repaired
end

-- ---------- main tick ----------
-- Visit tracking: rather than flipping a near/far boolean, the tick integrates the time spent
-- away from the house into awayTime. Coming back after any absence (awayTime > 0) is a fresh
-- visit: re-arm the gate, the per-visit request memo and the announcement state, so the next
-- cycle acts on fresh evidence and reports again. While the player stays nearby awayTime stays
-- 0, so nothing is re-armed and the held restore stays quiet.
local ticksNear, awayTime = 0, 0
noteMsg("v1.4.1 loaded. Walk to Jason's house (Key Lento, around " .. tostring(HOUSE[1]) .. ", "
    .. tostring(HOUSE[2]) .. ") in a save from the house storyline; the VISE log reports the restore.")

vise.on_tick(function(dt: number)
    if not ENABLED then return end
    local x, y, z = playerPosition()
    if x == nil then return end
    local dx, dy, dz = x - HOUSE[1], y - HOUSE[2], z - HOUSE[3]
    if dx * dx + dy * dy + dz * dz > NEAR * NEAR then
        awayTime += dt
        ticksNear = 0
        return
    end
    if awayTime > 0 then
        -- fresh visit: re-gate, re-request and re-arm the announcements
        burntSeen, intactAsked = false, {}
        lastExteriorChanges, lastInteriorRepaired = 0, 0
        awayTime = 0
    end
    ticksNear += 1
    if ticksNear >= CHECK_EVERY then
        ticksNear = 0
        restoreCycle()
    end
end)