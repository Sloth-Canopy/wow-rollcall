-- RollCall: Source
-- Real rolls. Listens to the game's loot history and hands each drop to the Tracker.
--
-- The game fires LOOT_HISTORY_UPDATE_DROP(encounterID, lootListKey) whenever anything
-- about a drop changes (someone picks, numbers come in, a winner is set).
-- C_LootHistory.GetSortedInfoForDrop then returns the whole picture for that drop:
--   itemHyperlink, allPassed, isTied, winner,
--   rollInfos = { { playerName, playerClass, state, roll, isWinner, isSelf }, ... }
local _, ns = ...

if not (C_LootHistory and C_LootHistory.GetSortedInfoForDrop and Enum and Enum.EncounterLootDropRollState) then
    ns.On("PLAYER_LOGIN", function()
        ns.Print("this game client has no loot history; real rolls can't be tracked. /rc test still works.")
    end)
    return
end

local State = Enum.EncounterLootDropRollState
local CHOICE_BY_STATE = {
    [State.NeedMainSpec] = "need",
    [State.NeedOffSpec] = "needOff",
    [State.Transmog] = "transmog",
    [State.Greed] = "greed",
    [State.Pass] = "pass",
    [State.NoRoll] = "none",
}

-- The modern engine can hand addons "secret" values, mostly in combat inside instances.
-- Comparing or joining one throws an error, so everything read from the game goes
-- through here: the value, or nil when it is secret.
local function Plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function ItemID(link)
    return link and tonumber(link:match("item:(%d+)"))
end

-- Stack sizes by item id. The loot history doesn't carry them; START_LOOT_ROLL does,
-- but only for rolls you can take part in.
local stackCounts = {}

local function ToRoll(encounterID, lootListKey, drop)
    local itemLink = Plain(drop.itemHyperlink)
    if type(itemLink) ~= "string" then return nil end

    local roll = {
        key = "enc:" .. encounterID .. ":" .. lootListKey,
        itemLink = itemLink,
        count = stackCounts[ItemID(itemLink) or 0],
        phase = "rolling",
        isTied = Plain(drop.isTied) and true or nil,
        players = {},
    }

    local infos = Plain(drop.rollInfos)
    if type(infos) == "table" then
        for _, info in ipairs(infos) do
            local player = {
                name = Plain(info.playerName) or "?",
                class = Plain(info.playerClass),
                choice = CHOICE_BY_STATE[Plain(info.state) or State.NoRoll] or "none",
                roll = Plain(info.roll),
                isWinner = Plain(info.isWinner) and true or false,
                isSelf = Plain(info.isSelf) and true or false,
            }
            roll.players[#roll.players + 1] = player
            if player.isWinner then roll.winner = player end
        end
    end

    if Plain(drop.allPassed) then
        roll.phase, roll.result = "done", "allPassed"
    elseif roll.winner then
        roll.phase, roll.result = "done", "won"
    end
    return roll
end

local function DebugRoll(roll)
    if not ns.db.debug then return end
    ns.Debug(roll.key, roll.itemLink, roll.phase, roll.result or "", roll.isTied and "tied" or "")
    for _, player in ipairs(roll.players) do
        ns.Debug("   ", player.name, player.class or "?", player.choice, player.roll or "-",
            player.isWinner and "WINNER" or "")
    end
end

ns.On("LOOT_HISTORY_UPDATE_DROP", function(encounterID, lootListKey)
    encounterID, lootListKey = Plain(encounterID), Plain(lootListKey)
    if not encounterID or not lootListKey then
        ns.Debug("drop update with secret ids; skipped")
        return
    end
    local drop = Plain(C_LootHistory.GetSortedInfoForDrop(encounterID, lootListKey))
    if type(drop) ~= "table" then
        ns.Debug("no drop info for", encounterID, lootListKey)
        return
    end
    local roll = ToRoll(encounterID, lootListKey, drop)
    if not roll then
        ns.Debug("drop", encounterID, lootListKey, "has no readable item; skipped")
        return
    end
    DebugRoll(roll)
    ns.Tracker:Apply(roll)
end)

-- The game threw its loot history away (new group, new instance): rolls still open on
-- the panel will never finish, so take them off. Finished cards fade on their own.
ns.On("LOOT_HISTORY_CLEAR_HISTORY", function()
    ns.Debug("game cleared its loot history")
    for _, roll in ipairs(ns.Tracker:List()) do
        if roll.phase == "rolling" and roll.key:find("^enc:") then
            ns.Tracker:Remove(roll.key)
        end
    end
end)

-- A roll you can take part in started. Only used for the stack size (and, with debug
-- on, to see whether every roll also shows up in the loot history).
ns.On("START_LOOT_ROLL", function(rollID)
    rollID = Plain(rollID)
    if not rollID then return end
    local link = Plain(GetLootRollItemLink(rollID))
    local _, _, count = GetLootRollItemInfo(rollID)
    count = Plain(count)
    ns.Debug("START_LOOT_ROLL", rollID, link or "?", "x" .. tostring(count or "?"))
    local itemID = ItemID(link)
    if itemID and type(count) == "number" then
        stackCounts[itemID] = count
    end
end)
