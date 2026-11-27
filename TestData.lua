-- RollCall: TestData
-- /rc test: plays scripted fake rolls through the Tracker, the same way real rolls will
-- arrive, so the panel can be checked without a group. Players pick one at a time, then
-- the numbers appear, then the winner.
local _, ns = ...

local Test = {}
ns.Test = Test

local run = 0       -- bumped by Stop(); timers from an older run do nothing
local serial = 0    -- makes each fake roll's key unique

local ITEMS = {
    ironfoe   = "|cffa335ee|Hitem:11684::::::::60:::::|h[Ironfoe]|h|r",
    justice   = "|cff0070dd|Hitem:11815::::::::60:::::|h[Hand of Justice]|h|r",
    chain     = "|cff0070dd|Hitem:11726::::::::60:::::|h[Savage Gladiator Chain]|h|r",
    runecloth = "|cffffffff|Hitem:14047::::::::60:::::|h[Runecloth]|h|r",
}

-- Forever characters have a first and a last name.
local PARTY = {
    { name = "Thrallmar Ironside", class = "WARRIOR", isSelf = true },
    { name = "Holy Tuberculosis", class = "PALADIN" },
    { name = "Funky Stuff", class = "PRIEST" },
    { name = "Natural Angus", class = "DRUID" },
    { name = "Dripdop Mcdot", class = "WARLOCK" },
}

-- Raid test: the party of five, plus 20 more made from these first and last names.
local RAID_FIRST = { "Grom", "Tilda", "Borin", "Sylva", "Kaz" }
local RAID_LAST = { "Ashford", "Brightwater", "Coalbeard", "Dunmore", "Emberfall" }

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- Order the game lists players in: need first, pass last, higher rolls first.
local RANK = { need = 1, needOff = 2, transmog = 3, greed = 4, none = 5, pass = 6 }

local function SortPlayers(players)
    table.sort(players, function(a, b)
        if RANK[a.choice] ~= RANK[b.choice] then return RANK[a.choice] < RANK[b.choice] end
        if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
        return a.name < b.name
    end)
end

-- Runs fn after delay seconds, unless the test was stopped in the meantime.
local function Later(delay, fn)
    local mine = run
    C_Timer.After(delay, function()
        if mine == run then fn() end
    end)
end

-- Plays one fake roll.
--   picks: one { choice, roll } per member, in the order they pick. roll is the number
--          revealed at the end (nil for pass).
--   opts:  count = stack size, slow = index of a member who takes longer,
--          tie = show "Tied" for a moment before the winner
local function Play(itemLink, members, picks, opts)
    opts = opts or {}
    serial = serial + 1

    local players = {}
    for i, member in ipairs(members) do
        players[i] = { name = member.name, class = member.class, isSelf = member.isSelf, choice = "none" }
    end
    local byIndex = { unpack(players) }  -- players gets re-sorted; this keeps pick order

    local roll = {
        key = "test:" .. serial,
        itemLink = itemLink,
        count = opts.count,
        phase = "rolling",
        players = players,
    }
    ns.Tracker:Apply(roll)

    -- Each member picks in turn.
    local step = #members > 10 and 0.15 or 0.7
    local last = 0
    for i, pick in ipairs(picks) do
        local delay = i * step
        if opts.slow == i then delay = #picks * step + 2 end
        if delay > last then last = delay end
        Later(delay, function()
            byIndex[i].choice = pick[1]
            SortPlayers(players)
            ns.Tracker:Apply(roll)
        end)
    end

    local function Finish()
        local top = players[1]
        if top.choice == "pass" or top.choice == "none" then
            roll.result = "allPassed"
        else
            top.isWinner = true
            roll.winner = top
            roll.result = "won"
        end
        roll.isTied = nil
        roll.phase = "done"
        ns.Tracker:Apply(roll)
    end

    -- Numbers appear, then the result.
    Later(last + 1, function()
        for i, pick in ipairs(picks) do
            byIndex[i].roll = pick[2]
        end
        SortPlayers(players)
        if opts.tie then
            roll.isTied = true
            ns.Tracker:Apply(roll)
            Later(1.5, Finish)
        else
            Finish()
        end
    end)

    -- How long this roll takes to finish, in seconds.
    return last + 1 + (opts.tie and 1.5 or 0)
end

local function Raid()
    local members, picks = {}, {}
    local choices = { "need", "greed", "greed", "pass", "pass" }
    for i = 1, 25 do
        if PARTY[i] then
            members[i] = PARTY[i]
        else
            local name = RAID_FIRST[(i - 1) % 5 + 1] .. " " .. RAID_LAST[math.floor((i - 1) / 5)]
            members[i] = { name = name, class = CLASSES[(i - 1) % #CLASSES + 1] }
        end
        local choice = choices[math.random(#choices)]
        picks[i] = { choice, choice ~= "pass" and math.random(1, 100) or nil }
    end
    return members, picks
end

local scenarios = {}

scenarios.mixed = function()
    return Play(ITEMS.ironfoe, PARTY, {
        { "need", 87 }, { "need", 42 }, { "greed", 91 }, { "pass" }, { "greed", 15 },
    }, { slow = 5 })
end

scenarios.need = function()
    Play(ITEMS.justice, PARTY, {
        { "need", 12 }, { "need", 68 }, { "need", 99 }, { "need", 35 }, { "need", 71 },
    })
end

scenarios.pass = function()
    return Play(ITEMS.chain, PARTY, {
        { "pass" }, { "pass" }, { "pass" }, { "pass" }, { "pass" },
    })
end

scenarios.tie = function()
    Play(ITEMS.justice, PARTY, {
        { "need", 92 }, { "greed", 55 }, { "need", 92 }, { "pass" }, { "greed", 30 },
    }, { tie = true })
end

scenarios.stack = function()
    return Play(ITEMS.runecloth, PARTY, {
        { "greed", 44 }, { "greed", 73 }, { "greed", 8 }, { "pass" }, { "greed", 61 },
    }, { count = 3 })
end

scenarios.two = function()
    scenarios.mixed()
    scenarios.stack()
end

scenarios.raid = function()
    local members, picks = Raid()
    Play(ITEMS.ironfoe, members, picks)
end

-- One roll finishes; a few seconds later another drop starts. With "keep" on, the first
-- result stays until then, drops below the new roll, lingers and fades.
scenarios.follow = function()
    local duration = scenarios.mixed()
    Later(duration + 4, scenarios.pass)
end

-- A boss drops three items at once; they finish and stay together. A few seconds later a
-- trash drop starts: it goes on top, and the three old results linger and fade together.
scenarios.boss = function()
    local longest = scenarios.mixed()
    scenarios.need()
    scenarios.tie()
    Later(longest + 5, scenarios.stack)
end

-- Easter egg (/rc nick): everyone greeds a stack of cloth; the usual suspect needs it.
scenarios.nick = function()
    local members = { unpack(PARTY) }
    -- The suspect takes Dripdop Mcdot's place (the last slot). With no suspect set,
    -- Dripdop does the needing himself.
    members[#members] = { name = ns.SuspectName() or members[#members].name, class = members[#members].class }
    if not ns.db.suspect.name then
        ns.Print("no suspect set, so this shows nothing special. Set one with /rc nick <character name>.")
    end
    return Play(ITEMS.runecloth, members, {
        { "greed", 44 }, { "greed", 73 }, { "pass" }, { "greed", 61 }, { "need", 3 },
    }, { count = 3 })
end

function Test:Has(name)
    return scenarios[name] ~= nil
end

function Test:Run(name)
    if name == nil or name == "" then name = "mixed" end
    local scenario = scenarios[name]
    if not scenario then
        ns.Print("unknown test '" .. name .. "'. Try: mixed, need, pass, tie, stack, two, raid, follow, boss.")
        return
    end
    scenario()
end

-- Cancels the timers of any test still playing.
function Test:Stop()
    run = run + 1
end
