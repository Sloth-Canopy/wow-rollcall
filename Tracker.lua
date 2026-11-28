-- RollRoster: Tracker
-- Holds every roll on the panel, in the order they dropped. Sources (the game's loot
-- history, test mode) hand it roll tables through Tracker:Apply; the UI listens for
-- changes and draws whatever is here. The UI never asks the game about rolls itself.
--
-- Finished rolls stay in the list (it doubles as the history), up to historySize of
-- them, and are saved so the list survives /reload and logging out.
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
--   startedAt, finishedAt   set here (GetTime)
--   restored  true for rolls loaded from the saved list
--   expanded  set by the UI when you click a finished roll open or shut
local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local rolls = {}     -- key -> roll
local order = {}     -- keys, in drop order
local listeners = {}
local finishListeners = {}
local dismissed = {} -- keys of finished rolls no longer in the list; late updates for them are ignored
local serial = 0     -- for keys of saved and archived rolls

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

local function RemoveKey(key)
    rolls[key] = nil
    for i = #order, 1, -1 do
        if order[i] == key then table.remove(order, i) end
    end
end

-- Gives a roll a key the game will never use again, so a later drop that happens to get
-- the same id from the game can't be mistaken for it.
local function Archive(key)
    local roll = rolls[key]
    if not roll then return end
    serial = serial + 1
    local newKey = "old:" .. serial
    roll.key = newKey
    rolls[newKey] = roll
    rolls[key] = nil
    for i = 1, #order do
        if order[i] == key then order[i] = newKey end
    end
end

-- Drops the oldest finished rolls beyond historySize.
local function Trim()
    local finished = 0
    for i = 1, #order do
        if rolls[order[i]].phase == "done" then finished = finished + 1 end
    end
    local i = 1
    while finished > ns.db.historySize and i <= #order do
        local key = order[i]
        if rolls[key].phase == "done" then
            dismissed[key] = true
            RemoveKey(key)
            finished = finished - 1
        else
            i = i + 1
        end
    end
end

-- Writes the finished rolls to the saved variable, in drop order, as plain data.
local function Save()
    local saved = {}
    local now, clock = GetTime(), time()
    for i = 1, #order do
        local roll = rolls[order[i]]
        -- Fake rolls from /rr test are not saved.
        if roll.phase == "done" and not roll.key:find("^test:") then
            local entry = {
                itemLink = roll.itemLink,
                count = roll.count,
                result = roll.result,
                -- GetTime() restarts with the game; time() is the real clock.
                started = clock - math.floor(now - roll.startedAt),
                players = {},
            }
            for p, player in ipairs(roll.players) do
                entry.players[p] = {
                    name = player.name,
                    class = player.class,
                    choice = player.choice,
                    roll = player.roll,
                    isWinner = player.isWinner or nil,
                }
            end
            saved[#saved + 1] = entry
        end
    end
    ns.db.history = saved
end

-- Loads the saved rolls into the list. Called once, after the settings are loaded.
function Tracker:Restore()
    local now, clock = GetTime(), time()
    for _, entry in ipairs(ns.db.history) do
        if type(entry.itemLink) == "string" and type(entry.players) == "table" then
            serial = serial + 1
            local startedAt = now - (clock - (entry.started or clock))
            local roll = {
                key = "old:" .. serial,
                itemLink = entry.itemLink,
                count = entry.count,
                phase = "done",
                result = entry.result,
                players = entry.players,
                startedAt = startedAt,
                finishedAt = startedAt,
                restored = true,
            }
            for _, player in ipairs(roll.players) do
                if player.isWinner then roll.winner = player end
            end
            rolls[roll.key] = roll
            order[#order + 1] = roll.key
        end
    end
    Changed()
end

-- Adds a roll or replaces the one with the same key.
function Tracker:Apply(roll)
    if dismissed[roll.key] then return end
    local old = rolls[roll.key]
    if old and old.phase == "done" and roll.phase ~= "done" then
        -- The game reused an id for a new drop: keep the old result as its own entry.
        Archive(roll.key)
        old = nil
    end
    if not old then
        table.insert(order, roll.key)
        roll.startedAt = roll.startedAt or GetTime()
    else
        roll.startedAt = roll.startedAt or old.startedAt
        roll.finishedAt = roll.finishedAt or old.finishedAt
        if roll.expanded == nil then roll.expanded = old.expanded end
    end
    local justFinished = roll.phase == "done" and not roll.finishedAt
    if justFinished then
        roll.finishedAt = GetTime()
    end
    rolls[roll.key] = roll
    if justFinished then
        Trim()
        Save()
        for i = 1, #finishListeners do
            finishListeners[i](roll)
        end
    end
    Changed()
end

-- The game threw its own loot history away (new group, new instance). Rolls still open
-- will never finish, so they go; finished ones stay under keys the game can't reuse.
function Tracker:ArchiveLive()
    for i = #order, 1, -1 do
        local key = order[i]
        if key:find("^enc:") then
            if rolls[key].phase == "done" then
                Archive(key)
            else
                RemoveKey(key)
            end
        end
    end
    dismissed = {}
    Changed()
end

-- Empties the list, saved rolls included.
function Tracker:Clear()
    for key, roll in pairs(rolls) do
        if roll.phase == "done" then dismissed[key] = true end
    end
    rolls = {}
    order = {}
    ns.db.history = {}
    Changed()
end

-- The rolls, in the order they dropped.
function Tracker:List()
    local list = {}
    for i = 1, #order do
        list[i] = rolls[order[i]]
    end
    return list
end
