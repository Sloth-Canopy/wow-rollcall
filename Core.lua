-- RollCall: Core
-- The addon table, saved settings, game events and slash commands.
--
-- WoW hands every file of an addon the same two values: the addon's folder name and a
-- private table. That table (ns) is how the files share code without creating globals.
local addonName, ns = ...

ns.name = addonName
ns.version = "0.4.1"

-- ---------------------------------------------------------------- settings

-- RollCallDB is the one saved variable (named in the TOC). The game loads it from disk
-- before ADDON_LOADED fires for us and writes it back on logout or /reload.
local DEFAULTS = {
    version = 1,
    locked = false,
    pos = nil,          -- { x, y } of the panel's top-left corner; nil = default position
    grow = "up",        -- "up": panel's bottom edge stays put; "down": its top edge does
    keep = true,        -- finished rolls stay until a newer roll starts, then linger
    linger = 15,        -- seconds a finished roll stays on the panel (see keep)
    historySize = 20,
    summary = false,    -- one chat line when a roll finishes
    debug = false,
    history = {},
}

local function LoadSettings()
    if type(RollCallDB) ~= "table" then RollCallDB = {} end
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

-- ADDON_LOADED fires once for every addon; ours is ready when the name matches.
ns.On("ADDON_LOADED", function(loadedName)
    if loadedName ~= addonName then return end
    LoadSettings()
    ns.Debug("loaded, version", ns.version)
end)

-- ---------------------------------------------------------------- slash commands

local function OnOff(value)
    return value and "on" or "off"
end

local commands = {}

commands.help = function()
    ns.Print("version " .. ns.version .. ". Commands (/rollcall or /rc):")
    print("  lock, unlock - lock or unlock dragging the panel")
    print("  reset - put the panel back at its default position")
    print("  grow up|down - which way the panel gets taller (now " .. ns.db.grow .. ")")
    print("  test [scenario] - show a fake roll. Scenarios: mixed, need, pass, tie, stack, two, raid, follow, boss")
    print("    (for example /rc test need, or just /rc need)")
    print("  clear - remove all rolls from the panel")
    print("  history - toggle the list of finished rolls")
    print("  keep on|off - finished rolls stay until the next roll starts (now " .. OnOff(ns.db.keep) .. ")")
    print("  linger <seconds> - how long finished rolls stay after that (now " .. ns.db.linger .. ")")
    print("  summary on|off - one chat line per finished roll (now " .. OnOff(ns.db.summary) .. ")")
    print("  debug on|off - print raw roll data (now " .. OnOff(ns.db.debug) .. ")")
end

commands.lock = function()
    ns.db.locked = true
    ns.Print("panel locked.")
end

commands.unlock = function()
    ns.db.locked = false
    ns.Print("panel unlocked.")
end

commands.reset = function()
    ns.db.pos = nil
    ns.UI:ApplyPosition()
    ns.Print("panel position reset.")
end

commands.grow = function(arg)
    if arg ~= "up" and arg ~= "down" then
        ns.Print("usage: /rc grow up|down. Now " .. ns.db.grow .. ".")
        return
    end
    ns.db.grow = arg
    ns.UI:ApplyPosition()
    ns.Print("panel grows " .. arg .. ".")
end

commands.linger = function(arg)
    local seconds = tonumber(arg)
    if not seconds or seconds < 0 or seconds > 600 then
        ns.Print("usage: /rc linger <seconds>, from 0 to 600. Now " .. ns.db.linger .. ".")
        return
    end
    ns.db.linger = seconds
    ns.Print("finished rolls stay for " .. seconds .. " seconds.")
end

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
commands.keep = function(arg)
    Toggle("keep", "keep finished rolls until the next roll:")(arg)
    ns.UI:Refresh()
end
commands.debug = Toggle("debug", "debug output")

commands.test = function(arg)
    ns.Test:Run(arg)
end

commands.clear = function()
    ns.Test:Stop()
    ns.Tracker:Clear()
end

commands.history = function()
    ns.UI:ToggleHistory()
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
        ns.Test:Run(command)
        return
    end
    if not run then
        ns.Print("unknown command '" .. command .. "'. Try /rc help.")
        return
    end
    run(arg)
end
