-- RollCall: Tracker
-- Holds the state of every roll on the panel. Sources (the game's loot history, test
-- mode) hand it roll tables through Tracker:Apply; the UI listens for changes and draws
-- whatever is here. The UI never asks the game anything about rolls itself.
--
-- A roll table (see docs/SPEC.md, section 4):
--   key       unique text id of the drop
--   itemLink  the item's chat link
--   count     stack size, or nil if unknown
--   phase     "rolling" or "done"
--   result    nil, "won", "allPassed" or "cancelled"
--   isTied    true while the top rolls are tied
--   winner    the winning entry of players, or nil
--   startedAt, finishedAt   set here (GetTime)
--   supersededAt            set here: when a newer roll started after this one finished.
--                           With "keep" on, a finished roll only starts fading from then.
--   players   list of { name, class, choice, roll, isWinner, isSelf }
--             choice: "need", "needOff", "greed", "transmog", "pass" or "none"
local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local rolls = {}     -- key -> roll
local order = {}     -- keys, oldest first
local listeners = {}
local finishListeners = {}
local dismissed = {} -- keys of finished rolls already taken off the panel; late updates for them are ignored

local function Changed()
    for i = 1, #listeners do
        listeners[i]()
    end
end

-- Calls handler() after any change to the rolls.
function Tracker:OnChange(handler)
    table.insert(listeners, handler)
end

-- Calls handler(roll) once when a roll finishes.
function Tracker:OnFinish(handler)
    table.insert(finishListeners, handler)
end

-- Saves a finished roll to the history list (newest first), as plain data.
local function AddToHistory(roll)
    local entry = {
        itemLink = roll.itemLink,
        count = roll.count,
        result = roll.result,
        time = time(),
        players = {},
    }
    for i, player in ipairs(roll.players) do
        entry.players[i] = {
            name = player.name,
            class = player.class,
            choice = player.choice,
            roll = player.roll,
            isWinner = player.isWinner or nil,
        }
    end
    local history = ns.db.history
    table.insert(history, 1, entry)
    while #history > ns.db.historySize do
        table.remove(history)
    end
end

-- Adds a roll or replaces the one with the same key.
function Tracker:Apply(roll)
    if dismissed[roll.key] then return end
    local old = rolls[roll.key]
    if not old then
        -- A new drop: everything already finished is now "the previous rolls".
        local now = GetTime()
        for _, other in pairs(rolls) do
            if other.finishedAt and not other.supersededAt then
                other.supersededAt = now
            end
        end
        table.insert(order, roll.key)
        roll.startedAt = roll.startedAt or now
    else
        roll.startedAt = roll.startedAt or old.startedAt
        roll.finishedAt = roll.finishedAt or old.finishedAt
        roll.supersededAt = roll.supersededAt or old.supersededAt
    end
    local justFinished = roll.phase == "done" and not roll.finishedAt
    if justFinished then
        roll.finishedAt = GetTime()
    end
    rolls[roll.key] = roll
    if justFinished then
        AddToHistory(roll)
        for i = 1, #finishListeners do
            finishListeners[i](roll)
        end
    end
    Changed()
end

function Tracker:Remove(key)
    if not rolls[key] then return end
    if rolls[key].phase == "done" then dismissed[key] = true end
    rolls[key] = nil
    for i = #order, 1, -1 do
        if order[i] == key then table.remove(order, i) end
    end
    Changed()
end

function Tracker:Clear()
    for key, roll in pairs(rolls) do
        if roll.phase == "done" then dismissed[key] = true end
    end
    rolls = {}
    order = {}
    Changed()
end

-- The rolls on the panel, in the order they dropped.
function Tracker:List()
    local list = {}
    for i = 1, #order do
        list[i] = rolls[order[i]]
    end
    return list
end
