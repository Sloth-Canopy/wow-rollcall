-- RollCall: Core
-- The addon table, saved settings, game events and slash commands.
--
-- WoW hands every file of an addon the same two values: the addon's folder name and a
-- private table. That table (ns) is how the files share code without creating globals.
local addonName, ns = ...

ns.name = addonName
ns.version = "0.6.0"

-- ---------------------------------------------------------------- settings

-- RollCallDB is the one saved variable (named in the TOC). The game loads it from disk
-- before ADDON_LOADED fires for us and writes it back on logout or /reload.
local DB_VERSION = 2

local DEFAULTS = {
    version = DB_VERSION,
    shown = true,       -- false after the X or /rc hide, until /rc show
    locked = false,     -- no dragging or resizing
    pos = nil,          -- { x, y } of the panel's top-left corner; nil = default position
    size = nil,         -- { w, h }; nil = default size
    linger = 15,        -- seconds a finished roll stays a full card (the latest drop always does)
    historySize = 30,   -- finished rolls kept in the list
    summary = false,    -- one chat line when a roll finishes
    debug = false,
    history = {},       -- the finished rolls in the list, in drop order
    suspect = {},       -- easter egg, see "the usual suspect" below: { name, needs, rolls }
}

local function LoadSettings()
    if type(RollCallDB) ~= "table" then RollCallDB = {} end
    if (RollCallDB.version or 1) < DB_VERSION then
        -- Version 1 saved rolls in another order and shape; start the list fresh.
        RollCallDB.history = nil
        RollCallDB.historySize = nil
        RollCallDB.grow = nil
        RollCallDB.keep = nil
        RollCallDB.version = DB_VERSION
    end
    for key, value in pairs(DEFAULTS) do
        if RollCallDB[key] == nil then
            RollCallDB[key] = type(value) == "table" and {} or value
        end
    end
    ns.db = RollCallDB
end

-- ---------------------------------------------------------------- output

local PREFIX = "|cff33ff99RollCall|r: "

-- Prints to your own chat frame only. Nothing here is ever sent to other players.
function ns.Print(...)
    print(PREFIX .. string.join(" ", tostringall(...)))
end

function ns.Debug(...)
    if ns.db and ns.db.debug then
        print("|cff888888RollCall debug|r: " .. string.join(" ", tostringall(...)))
    end
end

-- ---------------------------------------------------------------- events

-- Frames are the only things that can receive game events. This one is never shown.
-- Other files call ns.On("EVENT_NAME", handler) to listen.
local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, handler)
    if not handlers[event] then
        handlers[event] = {}
        eventFrame:RegisterEvent(event)
    end
    table.insert(handlers[event], handler)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        list[i](...)
    end
end)

-- ADDON_LOADED fires once for every addon; ours is ready when the name matches. By then
-- all of our files have run, so ns.Tracker and ns.UI exist.
ns.On("ADDON_LOADED", function(loadedName)
    if loadedName ~= addonName then return end
    LoadSettings()
    ns.Tracker:Restore()
    ns.Debug("loaded, version", ns.version)
end)

-- ---------------------------------------------------------------- the usual suspect

-- Easter egg (/rc nick <character>): one friend who is known to roll Need on everything
-- gets a comment next to his name on the panel and a running tally. All of it is drawn
-- on your own screen only; nothing is said in chat or sent to anyone.

-- "thrallmar-somerealm" and "Thrallmar" are the same character here.
local function ShortName(name)
    return (name:match("^[^-]+") or name):lower()
end

function ns.IsSuspect(player)
    local name = ns.db.suspect.name
    return name ~= nil and type(player.name) == "string" and ShortName(player.name) == name
end

-- The suspect's name for display: first letter capitalized.
function ns.SuspectName()
    local name = ns.db.suspect.name
    return name and (name:gsub("^%l", string.upper)) or nil
end

local NEED_QUIPS = {
    "of course", "shocker", "it's for his off-spec", "every time", "bold strategy",
    "he needs it more", "as foretold", "who could have known", "it's a big upgrade, trust him",
}
local OTHER_QUIPS = {
    "wait, what?", "is he okay?", "screenshot this", "character growth", "someone check on him",
}

-- A comment for the suspect's row, or nil for everyone else. The same roll always gets
-- the same comment, so it doesn't change every time the panel redraws.
function ns.SuspectQuip(roll, player)
    if player.choice == "none" or not ns.IsSuspect(player) then return nil end
    local quips = (player.choice == "need" or player.choice == "needOff") and NEED_QUIPS or OTHER_QUIPS
    local sum = 0
    for i = 1, #roll.key do
        sum = sum + roll.key:byte(i)
    end
    return quips[sum % #quips + 1]
end

-- Tally for /rc nick: counts the suspect's real rolls (not /rc test ones).
function ns.CountSuspect(roll)
    if roll.key:find("^test:") then return end
    local suspect = ns.db.suspect
    for _, player in ipairs(roll.players) do
        if ns.IsSuspect(player) and player.choice ~= "none" then
            suspect.rolls = (suspect.rolls or 0) + 1
            if player.choice == "need" or player.choice == "needOff" then
                suspect.needs = (suspect.needs or 0) + 1
            end
        end
    end
end

-- ---------------------------------------------------------------- slash commands

local function OnOff(value)
    return value and "on" or "off"
end

local commands = {}

commands.help = function()
    ns.Print("version " .. ns.version .. ". Commands (/rollcall or /rc):")
    print("  show, hide - show or hide the panel (it shows by itself in a party or raid)")
    print("  lock, unlock - lock or unlock moving and resizing the panel")
    print("  reset - put the panel back at its default position and size")
    print("  test [scenario] - show a fake roll. Scenarios: mixed, need, pass, tie, stack, two, raid, follow, boss")
    print("    (for example /rc test need, or just /rc need)")
    print("  clear - empty the list")
    print("  collapse <seconds> - how long a finished roll stays open at least; the latest drop stays open until the next one (now "
        .. ns.db.linger .. ")")
    print("  summary on|off - one chat line per finished roll (now " .. OnOff(ns.db.summary) .. ")")
    print("  debug on|off - print raw roll data (now " .. OnOff(ns.db.debug) .. ")")
end

commands.show = function()
    ns.UI:Show()
end

commands.hide = function()
    ns.UI:Hide()
    ns.Print("panel hidden. /rc show brings it back.")
end

commands.lock = function()
    ns.db.locked = true
    ns.UI:Refresh()
    ns.Print("panel locked.")
end

commands.unlock = function()
    ns.db.locked = false
    ns.UI:Refresh()
    ns.Print("panel unlocked.")
end

commands.reset = function()
    ns.db.pos = nil
    ns.db.size = nil
    ns.UI:ApplyGeometry()
    ns.UI:Refresh()
    ns.Print("panel position and size reset.")
end

commands.collapse = function(arg)
    local seconds = tonumber(arg)
    if not seconds or seconds < 0 or seconds > 600 then
        ns.Print("usage: /rc collapse <seconds>, from 0 to 600. Now " .. ns.db.linger .. ".")
        return
    end
    ns.db.linger = seconds
    ns.UI:Refresh()
    ns.Print("finished rolls shrink to one line after " .. seconds .. " seconds.")
end
commands.linger = commands.collapse -- old name

local function Toggle(key, label)
    return function(arg)
        if arg == "on" then
            ns.db[key] = true
        elseif arg == "off" then
            ns.db[key] = false
        else
            ns.Print("usage: /rc " .. key .. " on|off. Now " .. OnOff(ns.db[key]) .. ".")
            return
        end
        ns.Print(label .. " " .. OnOff(ns.db[key]) .. ".")
    end
end

commands.summary = Toggle("summary", "chat summary")
commands.debug = Toggle("debug", "debug output")

-- Not listed in /rc help. It's an easter egg.
commands.nick = function(arg)
    local suspect = ns.db.suspect
    if arg == "off" then
        suspect.name = nil
        ns.Print("the usual suspect is off the hook.")
    elseif arg == "reset" then
        suspect.needs, suspect.rolls = 0, 0
        ns.Print("the usual suspect's record is wiped clean.")
    elseif arg ~= "" then
        suspect.name = ShortName(arg)
        suspect.needs, suspect.rolls = 0, 0
        ns.Print("now keeping an eye on " .. ns.SuspectName() .. ". Try /rc test nick.")
    elseif not suspect.name then
        ns.Print("usage: /rc nick <character name>, then /rc nick for the tally. /rc nick off stops it.")
    else
        local rolls, needs = suspect.rolls or 0, suspect.needs or 0
        if rolls == 0 then
            ns.Print(ns.SuspectName() .. " hasn't rolled on anything yet. Give it a minute.")
        else
            ns.Print(ns.SuspectName() .. " has rolled Need on " .. needs .. " of " .. rolls
                .. " items (" .. math.floor(needs / rolls * 100 + 0.5) .. "%).")
        end
    end
    ns.UI:Refresh()
end

commands.test = function(arg)
    ns.UI:Show()
    ns.Test:Run(arg)
end

commands.clear = function()
    ns.Test:Stop()
    ns.Tracker:Clear()
end

-- The game finds slash commands by convention: SLASH_<NAME>1, SLASH_<NAME>2, ... are the
-- typed forms, and SlashCmdList["<NAME>"] is the function they run. These globals are
-- required by that convention.
SLASH_ROLLCALL1 = "/rollcall"
SLASH_ROLLCALL2 = "/rc"

SlashCmdList["ROLLCALL"] = function(message)
    local command, arg = (message or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if command == "" then command = "help" end
    local run = commands[command]
    if not run and ns.Test:Has(command) then
        -- Shortcut: "/rc need" means "/rc test need".
        commands.test(command)
        return
    end
    if not run then
        ns.Print("unknown command '" .. command .. "'. Try /rc help.")
        return
    end
    run(arg)
end
