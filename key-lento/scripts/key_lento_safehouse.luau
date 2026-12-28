-- Key Lento Safehouse — v1.3.1 (restore build)
--
-- An independent PengVIn/VISE implementation: after the Chapter 1 fire, Jason's Key Lento house
-- is left burnt-out inside and out. This script restores the house's look — near the house it
-- removes the fire and damage IPLs, requests the intact ones and puts the interior entity sets
-- back the way they were. The map icon, bed and wardrobe come from the game's own safehouse
-- system once tools/Own-JasonsHouse.py has handed the property back to your save — the script
-- does not add them itself.
--
-- With the GTA VI disc golf mod installed it also asks its spawner plugin for a basket and a
-- disc in the yard; without that mod they just don't appear.
--
-- Safety: it only acts once it has seen the burnt look active near the house (a pre-fire save
-- is left untouched), holds off while a story mission is running, re-asserts the restore
-- whenever the game re-arms the burnt look (cell reload, fast travel, mission end), and logs
-- one-time status lines instead of spamming the VISE log. The IPL status readout (one line,
-- once per session) shows which fire/intact IPLs the game actually has active, for verification.

local ENABLED = true
local SPAWN_YARD_GOLF = true -- yard basket + disc (needs the disc golf mod's spawner plugin)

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
-- The house interior's entity sets: these nine are active in the restored house, the rest are not.
local ACTIVE_SETS = {
    "0x4F0FAB8B", "0xC8688877", "0x560641BC",
    "0x4D96C241", "0x4E099AFE", "0x5790D9EF",
    "0x5FE36F79", "0xD3968ADD", "0xE960744F",
}
-- Every entity set the interior knows about, so a wrongly-toggled set can be put right.
local ALL_SETS = {
    "0xB1944400", "0xD70191C4", "0x06884C7B", "0x4F0FAB8B", "0x7880A5A0", "0x70A232AD",
    "0xEE09F148", "0xD77F7717", "0x78776D6E", "0xE479904D", "0xC8688877", "0xF373BD48",
    "0x94FD3F7A", "0x560641BC", "0x4D96C241", "0xA4EB6C43", "0x870099A5", "0xF53C6278",
    "0xA1C8F7FC", "0x04ADAF5E", "0x4E099AFE", "0x5A6D6AB7", "0x7DC00CDF", "0x6895E28B",
    "0x683A7B42", "0x5790D9EF", "0x27D69B70", "0x39EE3F9F", "0x8821F864", "0x749BD158",
    "0x7EBE9BBF", "0x88E0B003", "0xE9642E47", "0x9521A742", "0x4E123323", "0x9E3BB22D",
    "0x5FE36F79", "0xCE6E5524", "0xC3D013A2", "0xC64B28C7", "0x2462B9ED", "0xAB5C6C8C",
    "0xFAEC3800", "0xBDA4F2B4", "0xB3C5DEF6", "0x1AB6612D", "0xD3968ADD", "0xE960744F",
}
local SET_WANT = {} -- [entitySet] = wanted active state, for the house interior
for _, h in ipairs(ALL_SETS) do SET_WANT[h] = false end
for _, h in ipairs(ACTIVE_SETS) do SET_WANT[h] = true end

-- ---------- native helpers ----------
-- Log lines are buffered and flushed a few per tick (see the on_tick drain) so a burst of
-- restore messages never floods the VISE log in one frame.
local LOG_PREFIX = "Key Lento Safehouse: "
local LOG_FLUSH_PER_TICK = 8 -- max buffered lines on_tick flushes per tick
local logBuffer = {}
local function noteMsg(text)
    logBuffer[#logBuffer + 1] = LOG_PREFIX .. text
end

-- Invoke one game native through the VISE bridge. The native's own return values come back
-- first; the second slot is reserved for an error string, so callers can read (result, err)
-- and treat a nil result as "the call failed".
local function runNative(nativeName, signature, ...)
    local didRun, first, second, third = pcall(vise.native.call, nativeName, signature, ...)
    if didRun then
        return first, nil, second, third
    end
    return nil, first
end

-- Player position as (x, y, z), or nil when the player ped or the coords call is unavailable.
local function playerPosition()
    local ped = runNative("PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil then
        return nil
    end
    local got, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if got and px then
        return px, py, pz
    end
    return nil
end

local function iplActive(name)
    return runNative("STREAMING::IS_IPL_ACTIVE_HASH", "u64->b", vise.mm3_64(name))
end

local function setIplState(name, wantOn)
    if wantOn then
        runNative("STREAMING::REQUEST_IPL_HASH", "u64->", vise.mm3_64(name))
    else
        runNative("STREAMING::REMOVE_IPL_HASH", "u64->", vise.mm3_64(name))
    end
end

-- Hold while a story mission is running: the mission's own streaming owns the house look then.
-- The story table may be absent or the call may error — only an explicit true blocks.
local function missionActive()
    local s = (vise :: any).story
    if type(s) ~= "table" or type(s.is_mission_active) ~= "function" then return false end
    local ok, on = pcall(s.is_mission_active)
    return ok and on == true
end

-- ---------- house restore ----------
local iplStatusLogged = false
local announcedOutside, announcedInside = false, false
local burntSeen = false -- post-fire gate: a burnt/aftermath IPL has been seen active near the house;
                        -- the restore actions run only once/after it has, so a pre-fire save (which
                        -- never arms those IPLs) is left untouched. Reset when you leave or a
                        -- mission ends, so the next approach/mission needs fresh evidence.
local requestedRestored = {} -- [name] = true — restored IPL already requested this approach;
                             -- cleared whenever the burnt look returns or a mission ends, so a
                             -- re-burnt house gets its intact look back without leaving the area
local missionHeld = false

local function restoreHouse()
    if missionActive() then
        if not missionHeld then
            missionHeld = true
            noteMsg("a story mission is running — holding the restore until it is over")
        end
        return
    end
    if missionHeld then
        missionHeld = false
        -- the mission's streaming may have re-burnt the house, dropped the restored IPLs, or
        -- changed the state entirely: clear the per-approach memo and re-gate, so the next
        -- cycle acts again only on fresh evidence of the burnt look
        burntSeen, requestedRestored = false, {}
        noteMsg("story mission over — resuming the restore")
    end
    -- one-time status readout so the log shows which fire/intact IPLs the game actually has
    -- active (and which name form resolves) — verification that doesn't depend on the visuals.
    if not iplStatusLogged then
        iplStatusLogged = true
        local parts = {}
        -- includes the doubled-prefix house_1 form on purpose: the motel research showed doubled
        -- name forms never go active, but that was evidence for one area only — this line settles
        -- it for ky_35 in-game before a later version prunes it from the request list
        for _, n in ipairs({
            "ky_35_billionaire_house_fire", "ky_35_playerhouse_aftermath",
            "ky_35_player_broken_steps", "ky_35_billionaire_house_1",
            "ky_35_ky_35_billionaire_house_1",
            "ky_35_player_fixed_steps", "ky_35_playerhouse_interior",
        }) do
            table.insert(parts, string.format("%s=%s", n:gsub("^ky_35_", ""), tostring(iplActive(n))))
        end
        noteMsg("IPL status: " .. table.concat(parts, ", "))
    end
    local edits = 0
    -- Removal sweep every cycle: the game re-arms the burnt look between checks (its streaming
    -- system owns that content), so re-removing is what keeps the fire off across cell reloads,
    -- fast travel and save loads.
    local reburnt = false
    for _, burntName in ipairs(BURNT_IPLS) do
        if iplActive(burntName) then
            burntSeen = true -- this cycle is evidence of the burnt look: opens the gate below
            setIplState(burntName, false)
            edits += 1
            reburnt = true
        end
    end
    if reburnt then
        -- the game re-armed the burnt look while we were nearby: the restored IPLs may have been
        -- dropped with it, so forget the per-approach memo and re-request them in this same cycle
        requestedRestored = {}
    end
    -- Post-fire gate: the restore actions (intact IPL requests + interior set repairs) run only
    -- once a burnt/aftermath IPL has actually been seen active near the house — the removal
    -- sweep above is the sensor. The game may not have streamed the burnt look yet, so keep
    -- re-checking every cycle until it has. On a pre-fire save those IPLs never go active, so
    -- the script stays inert there instead of requesting intact forms or touching interior
    -- sets the story hasn't damaged.
    if burntSeen then
        -- Request each restored IPL at most once per approach (the memo is cleared above
        -- whenever the burnt look returns or a mission ends).
        for _, restoredName in ipairs(RESTORED_IPLS) do
            if not requestedRestored[restoredName] and iplActive(restoredName) == false then
                setIplState(restoredName, true)
                requestedRestored[restoredName] = true
                edits += 1
            end
        end
        if edits > 0 and not announcedOutside then
            noteMsg(string.format("house exterior restored (%d change(s)); keeping it that way while you are nearby", edits))
            announcedOutside = true
        end
        -- Interior: once the house interior has streamed in (ready), put its entity sets the way
        -- they were before the fire.
        local interiorId = runNative("INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", HOUSE[1], HOUSE[2], HOUSE[3])
        if not interiorId or interiorId == 0 then
            return
        end
        if runNative("INTERIOR::IS_INTERIOR_READY", "i32->b", interiorId) ~= true then
            return
        end
        local repaired = 0
        for index = 1, #ALL_SETS do
            local setHash = ALL_SETS[index]
            local active = runNative("INTERIOR::IS_INTERIOR_ENTITY_SET_ACTIVE", "i32,u32->b", interiorId, tonumber(setHash))
            if active ~= nil and active ~= SET_WANT[setHash] then
                if SET_WANT[setHash] then
                    runNative("INTERIOR::ACTIVATE_INTERIOR_ENTITY_SET", "i32,u32,i32,b->", interiorId, tonumber(setHash), 0, false)
                else
                    runNative("INTERIOR::DEACTIVATE_INTERIOR_ENTITY_SET", "i32,u32,b->", interiorId, tonumber(setHash), false)
                end
                repaired += 1
            end
        end
        if repaired > 0 and not announcedInside then
            noteMsg(string.format("house interior restored (%d entity set(s) changed)", repaired))
            announcedInside = true
        end
    end
end

-- ---------- disc golf basket and disc in the yard ----------
-- The disc golf mod's spawner plugin places them (through its events); without that mod the
-- events go nowhere and nothing appears. The basket is the disc golf mod's basket model, built
-- at 0.30 size, hence the 1/0.30 scale to full size.
local YARD_OBJECTS = {
    { id = "jh-yard-basket", model = "0x6EFFD188BE34A35C", x = -2361.97, y = -5537.65, z = 2.17,
      heading = math.rad(0.7), scale = 1 / 0.30, ground = true, freeze = true, dynamic = false },
    { id = "jh-yard-disc", model = "0x09988C074D0943B4", x = -2347.06, y = -5542.83, z = 2.12,
      heading = math.rad(4.1), scale = 1, ground = true, freeze = true, dynamic = false },
}
local yardAsked, yardVisibleFor = false, 0
-- The spawner plugin listens on these events; the pcall keeps a missing mod from taking the
-- script down, and a failed emit is worth one log line.
local function askSpawner(eventName, payload)
    local delivered, why = pcall(vise.events.emit, eventName, payload)
    if not delivered then
        noteMsg("yard: the spawner event " .. eventName .. " did not go through (" .. tostring(why) .. ")")
    end
end
local function placeYardObjects(dt)
    if yardAsked or not SPAWN_YARD_GOLF then
        return
    end
    if runNative("CAMERA::IS_SCREEN_FADED_IN", "->b") then
        yardVisibleFor = yardVisibleFor + dt
    else
        yardVisibleFor = 0
    end
    if yardVisibleFor < 3 then
        return -- in the world for 3 s and near the house
    end
    yardAsked = true
    for index = 1, #YARD_OBJECTS do
        local object = YARD_OBJECTS[index]
        askSpawner("discgolf:obj_delete", { id = object.id })
        askSpawner("discgolf:obj_spawn", object)
    end
    noteMsg("yard: sent the disc golf spawner a basket and a disc to place")
end

-- ---------- main tick ----------
local sinceCheck, wasInsideHouse = 0, false
noteMsg("v1.3.1 loaded. Walk to Jason's house (Key Lento, around " .. tostring(HOUSE[1]) .. ", "
    .. tostring(HOUSE[2]) .. ") in a save from the house storyline; the VISE log reports the restore.")

vise.on_tick(function(dt: number)
    -- flush the buffered log lines (noteMsg) a few per tick so bursts stay readable
    local flushed = 0
    while flushed < LOG_FLUSH_PER_TICK and #logBuffer > 0 do
        vise.log(table.remove(logBuffer, 1))
        flushed += 1
    end
    if not ENABLED then return end
    local x, y, z = playerPosition()
    if x == nil then return end
    local offsetX = x - HOUSE[1]
    local offsetY = y - HOUSE[2]
    local offsetZ = z - HOUSE[3]
    local near = offsetX * offsetX + offsetY * offsetY + offsetZ * offsetZ <= NEAR * NEAR
    if near then
        wasInsideHouse = true
        placeYardObjects(dt)
        sinceCheck = sinceCheck + 1
        if sinceCheck >= CHECK_EVERY then
            sinceCheck = 0
            restoreHouse()
        end
    elseif wasInsideHouse then
        -- left the area: re-announce, re-gate and re-request on the next approach
        announcedOutside, announcedInside = false, false
        burntSeen, requestedRestored = false, {}
        wasInsideHouse = false
    end
end)
