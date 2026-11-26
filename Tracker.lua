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
--   players   list of { name, class, choice, roll, isWinner, isSelf }
--             choice: "need", "needOff", "greed", "transmog", "pass" or "none"
local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local rolls = {}     -- key -> roll
local order = {}     -- keys, oldest first
local listeners = {}

local function Changed()
    for i = 1, #listeners do
        listeners[i]()
    end
end

-- Calls handler() after any change to the rolls.
function Tracker:OnChange(handler)
    table.insert(listeners, handler)
end

-- Adds a roll or replaces the one with the same key.
function Tracker:Apply(roll)
    local old = rolls[roll.key]
    if not old then
        table.insert(order, roll.key)
        roll.startedAt = roll.startedAt or GetTime()
    else
        roll.startedAt = roll.startedAt or old.startedAt
        roll.finishedAt = roll.finishedAt or old.finishedAt
    end
    if roll.phase == "done" and not roll.finishedAt then
        roll.finishedAt = GetTime()
    end
    rolls[roll.key] = roll
    Changed()
end

function Tracker:Remove(key)
    if not rolls[key] then return end
    rolls[key] = nil
    for i = #order, 1, -1 do
        if order[i] == key then table.remove(order, i) end
    end
    Changed()
end

function Tracker:Clear()
    rolls = {}
    order = {}
    Changed()
end

-- The rolls on the panel, oldest first.
function Tracker:List()
    local list = {}
    for i = 1, #order do
        list[i] = rolls[order[i]]
    end
    return list
end
