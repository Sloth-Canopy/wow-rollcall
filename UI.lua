-- RollRoster: UI
-- The panel: a fixed-size, resizable window with a scrollable list of rolls, newest drop
-- on top. It never changes size on its own.
--   A roll in progress is a full card: the item, a row per player, a status line.
--   The latest drop stays a full card after it finishes. Once something newer drops,
--   a finished roll shrinks to one line (item, winner) after the collapse delay.
--   Click a finished roll to open it up or shut it again; hover a line for the details.
-- Shown only while you are in a party or raid (or after /rr show or /rr test).
-- Redraws whenever the Tracker changes.
local _, ns = ...

local UI = {}
ns.UI = UI

local DEFAULT_WIDTH, DEFAULT_HEIGHT = 260, 300
local MIN_WIDTH, MIN_HEIGHT = 200, 120
local MAX_WIDTH, MAX_HEIGHT = 500, 900
local PAD = 8
local TITLE_HEIGHT = 24
local SCROLLBAR_WIDTH = 6
local ICON_SIZE = 30
local ROW_HEIGHT = 16
local CARD_TOP = 6                              -- gap above the item icon
local ROWS_TOP = CARD_TOP + ICON_SIZE + 4       -- where the player rows start
local LINE_HEIGHT = 20                          -- a collapsed roll
local LINE_ICON_SIZE = 16
local WHEEL_STEP = 40                           -- pixels per mouse wheel notch
local UNKNOWN_ICON = 134400                     -- the red question mark
local BATCH_SECONDS = 2                         -- drops this close together count as one batch

-- How each choice is drawn. The atlases are the icons Blizzard's own loot window uses.
local CHOICES = {
    need     = { atlas = "lootroll-icon-need", label = NEED or "Need" },
    needOff  = { atlas = "lootroll-icon-need", label = "Need (off-spec)" },
    greed    = { atlas = "lootroll-icon-greed", label = GREED or "Greed" },
    transmog = { atlas = "lootroll-icon-transmog", label = "Transmog" },
    pass     = { atlas = "lootroll-icon-pass", label = PASS or "Pass", alpha = 0.7 },
    none     = { label = "hasn't rolled", alpha = 0.5 },
}
ns.CHOICES = CHOICES

local panel
local cards = {}
local forced = false   -- shown although not in a group (/rr show, /rr test)
local topKey           -- key of the roll at the top of the list at the last redraw

-- ---------------------------------------------------------------- helpers

local function ColoredName(player)
    local color = player.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[player.class]
    if color and color.WrapTextInColorCode then
        return color:WrapTextInColorCode(player.name)
    end
    return player.name
end

local function ItemIcon(itemLink)
    local itemID = tonumber(itemLink:match("item:(%d+)"))
    local icon = itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
    return icon or UNKNOWN_ICON
end

local function ChoiceText(player)
    local text = (CHOICES[player.choice] or CHOICES.none).label
    if player.roll then text = text .. " " .. player.roll end
    return text
end

local function Winner(roll)
    if roll.winner then return roll.winner end
    for _, player in ipairs(roll.players) do
        if player.isWinner then return player end
    end
end

-- The line under the item name on a full card. Also used for the chat summary.
local function StatusText(roll)
    if roll.result == "allPassed" then
        return "|cffff5555Everyone passed|r"
    end
    if roll.result == "cancelled" then
        return "|cff999999Roll cancelled|r"
    end
    local winner = Winner(roll)
    if winner then
        return ColoredName(winner) .. " won - " .. ChoiceText(winner)
    end
    if roll.isTied then
        return "|cffffd100Tied|r"
    end
    local waiting = 0
    for _, player in ipairs(roll.players) do
        if player.choice == "none" then waiting = waiting + 1 end
    end
    if waiting > 0 then
        return "|cff999999Waiting on " .. waiting .. "|r"
    end
    return "|cff999999Rolling...|r"
end

-- The short result at the right end of a collapsed roll.
local function ShortResult(roll)
    if roll.result == "allPassed" then return "|cffff5555passed|r" end
    local winner = Winner(roll)
    if not winner then return "|cff999999-|r" end
    local text = ColoredName(winner)
    if winner.roll then text = text .. " " .. winner.roll end
    return text
end

-- A finished roll is drawn as one line once something newer has dropped and the collapse
-- delay has passed, unless you clicked it open or shut yourself. The latest drop (all of
-- it, if several items dropped together) stays a full card until then.
local function IsCollapsed(roll, now, isLatest)
    if roll.phase ~= "done" then return false end
    if roll.expanded ~= nil then return not roll.expanded end
    if roll.restored then return true end
    if isLatest then return false end
    return now - roll.finishedAt >= ns.db.linger
end

-- The rolls in the order they are drawn, top to bottom: the newest drop on top.
-- Items that dropped together (within BATCH_SECONDS, like one boss's loot) are a batch
-- and keep their drop order among themselves.
-- Also returns how many rolls at the top of the list belong to the latest batch.
local function DisplayRolls()
    local batches = {}
    local lastStart
    for _, roll in ipairs(ns.Tracker:List()) do
        if not lastStart or roll.startedAt - lastStart > BATCH_SECONDS then
            batches[#batches + 1] = {}
        end
        table.insert(batches[#batches], roll)
        lastStart = roll.startedAt
    end
    local list = {}
    for b = #batches, 1, -1 do
        for _, roll in ipairs(batches[b]) do
            list[#list + 1] = roll
        end
    end
    local latest = batches[#batches]
    return list, latest and #latest or 0
end

local function ShouldShow()
    return ns.db.shown and (forced or IsInGroup())
end

-- ---------------------------------------------------------------- geometry and scrolling

-- Puts the panel where the settings say, at the size they say.
function UI:ApplyGeometry()
    if not panel then return end
    local size = ns.db.size
    panel:SetSize(size and size.w or DEFAULT_WIDTH, size and size.h or DEFAULT_HEIGHT)
    panel:ClearAllPoints()
    local pos = ns.db.pos
    if pos and pos.x and pos.y then
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    else
        panel:SetPoint("TOPLEFT", UIParent, "CENTER", 220, 180)
    end
end

local function SaveGeometry()
    ns.db.pos = { x = panel:GetLeft(), y = panel:GetTop() }
    ns.db.size = { w = panel:GetWidth(), h = panel:GetHeight() }
    UI:ApplyGeometry()
end

-- Height of the part of the panel the list shows through.
local function ViewHeight(frame)
    return frame:GetHeight() - TITLE_HEIGHT - PAD
end

-- Keeps the scroll position inside the list and moves the scrollbar thumb to match.
local function UpdateScroll(frame, wanted)
    local view = ViewHeight(frame)
    local total = frame.content:GetHeight()
    local max = math.max(0, total - view)
    local offset = math.min(max, math.max(0, wanted or frame.scroll:GetVerticalScroll()))
    frame.scroll:SetVerticalScroll(offset)

    if max <= 0 then
        frame.thumb:Hide()
        return
    end
    local thumbHeight = math.max(16, view * view / total)
    frame.thumb:SetHeight(thumbHeight)
    frame.thumb:ClearAllPoints()
    frame.thumb:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4,
        -TITLE_HEIGHT - (offset / max) * (view - thumbHeight))
    frame.thumb:Show()
end

-- ---------------------------------------------------------------- panel

local function CreatePanel()
    -- "BackdropTemplate" gives the frame SetBackdrop (background + border).
    local frame = CreateFrame("Frame", "RollRosterPanel", UIParent, "BackdropTemplate")
    frame:SetSize(DEFAULT_WIDTH, DEFAULT_HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(0, 0, 0, 0.8)
    frame:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)

    -- Dragging: by the title bar or any empty part of the panel.
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not ns.db.locked then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveGeometry()
    end)

    -- Resizing: by the grip in the bottom-right corner.
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
    elseif frame.SetMinResize then
        frame:SetMinResize(MIN_WIDTH, MIN_HEIGHT)
        frame:SetMaxResize(MAX_WIDTH, MAX_HEIGHT)
    end

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", PAD, -7)
    title:SetText("RollRoster")

    -- X hides the panel until /rr show.
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function()
        UI:Hide()
        ns.Print("panel hidden. /rr show brings it back.")
    end)

    -- The list: a scroll frame shows a window onto "content", which holds the cards and
    -- is as tall as all of them together.
    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", PAD, -TITLE_HEIGHT)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - SCROLLBAR_WIDTH, PAD)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(DEFAULT_WIDTH - 2 * PAD - SCROLLBAR_WIDTH, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        UpdateScroll(frame, self:GetVerticalScroll() - delta * WHEEL_STEP)
    end)
    frame.scroll = scroll
    frame.content = content

    -- Scrollbar thumb: shows where you are in the list. Scroll with the mouse wheel.
    frame.thumb = frame:CreateTexture(nil, "OVERLAY")
    frame.thumb:SetColorTexture(1, 1, 1, 0.3)
    frame.thumb:SetWidth(3)
    frame.thumb:Hide()

    frame.empty = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.empty:SetPoint("TOPLEFT", PAD, -TITLE_HEIGHT - 2)
    frame.empty:SetText("No rolls yet.")

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        if not ns.db.locked then frame:StartSizing("BOTTOMRIGHT") end
    end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        SaveGeometry()
    end)
    frame.grip = grip

    -- While the corner is being dragged: keep the list as wide as the panel.
    frame:SetScript("OnSizeChanged", function(self)
        self.content:SetWidth(self:GetWidth() - 2 * PAD - SCROLLBAR_WIDTH)
        UpdateScroll(self)
    end)

    frame:Hide()
    return frame
end

-- ---------------------------------------------------------------- cards

local function CreateRow(card)
    local row = CreateFrame("Frame", nil, card)
    row:SetHeight(ROW_HEIGHT)

    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(1, 0.82, 0, 0.2)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", 4, 0)

    row.roll = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.roll:SetPoint("RIGHT", -6, 0)
    row.roll:SetJustifyH("RIGHT")

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 22, 0)
    row.name:SetPoint("RIGHT", row.roll, "LEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    return row
end

local function CreateCard()
    local card = CreateFrame("Frame", nil, panel.content)
    card.rows = {}

    local line = card:CreateTexture(nil, "BACKGROUND")
    line:SetColorTexture(1, 1, 1, 0.15)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")

    -- The card itself: click a finished roll to open or shut it; hover a collapsed one
    -- to see who picked what.
    card:EnableMouse(true)
    card:SetScript("OnMouseUp", function(self)
        local roll = self.roll
        if not roll or roll.phase ~= "done" then return end
        roll.expanded = self.collapsed
        GameTooltip:Hide()
        UI:Refresh()
    end)
    card:SetScript("OnEnter", function(self)
        local roll = self.roll
        if not roll or not self.collapsed then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(roll.itemLink)
        for _, player in ipairs(roll.players) do
            GameTooltip:AddDoubleLine(ColoredName(player), ChoiceText(player), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine("Click to expand", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    card:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- The item icon: hover for the item tooltip, shift-click to link it in chat.
    card.item = CreateFrame("Button", nil, card)
    card.item:SetScript("OnEnter", function(self)
        if not card.roll then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(card.roll.itemLink)
        GameTooltip:Show()
    end)
    card.item:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    card.item:SetScript("OnClick", function()
        if card.roll and IsModifiedClick() then
            HandleModifiedItemClick(card.roll.itemLink)
        end
    end)

    card.icon = card.item:CreateTexture(nil, "ARTWORK")
    card.icon:SetAllPoints()

    card.count = card.item:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    card.count:SetPoint("BOTTOMRIGHT", -1, 1)

    card.name = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)

    -- Full card only: the line under the item name.
    card.status = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.status:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
    card.status:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    card.status:SetJustifyH("LEFT")
    card.status:SetWordWrap(false)

    -- Collapsed only: winner at the right end of the line.
    card.result = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.result:SetPoint("RIGHT", card, "RIGHT", -2, 0)
    card.result:SetJustifyH("RIGHT")

    return card
end

local function RenderRow(row, player, roll)
    local choice = CHOICES[player.choice] or CHOICES.none
    if choice.atlas then
        row.icon:SetAtlas(choice.atlas)
        row.icon:Show()
    else
        row.icon:Hide()
    end
    local name = ColoredName(player)
    local quip = ns.SuspectQuip(roll, player)   -- easter egg, see Core.lua
    if quip then name = name .. " |cff999999(" .. quip .. ")|r" end
    row.name:SetText(name)
    if player.roll then
        row.roll:SetText(player.roll)
    elseif player.choice == "none" then
        row.roll:SetText("...")
    else
        row.roll:SetText("")
    end
    row.highlight:SetShown(player.isWinner and true or false)
    row:SetAlpha(choice.alpha or 1)
end

-- One line: small icon, item name, winner.
local function RenderCollapsed(card, roll)
    card.item:SetSize(LINE_ICON_SIZE, LINE_ICON_SIZE)
    card.item:ClearAllPoints()
    card.item:SetPoint("LEFT", card, "LEFT", 0, 0)
    card.count:Hide()
    card.status:Hide()

    card.result:SetText(ShortResult(roll))
    card.result:Show()

    local name = roll.itemLink
    if roll.count and roll.count > 1 then name = name .. " x" .. roll.count end
    card.name:SetFontObject("GameFontHighlightSmall")
    card.name:SetText(name)
    card.name:ClearAllPoints()
    card.name:SetPoint("LEFT", card.item, "RIGHT", 4, 0)
    card.name:SetPoint("RIGHT", card.result, "LEFT", -6, 0)

    for i = 1, #card.rows do
        card.rows[i]:Hide()
    end
    card:SetHeight(LINE_HEIGHT)
end

-- The whole roll: big icon, item name, status line, a row per player.
local function RenderFull(card, roll)
    card.item:SetSize(ICON_SIZE, ICON_SIZE)
    card.item:ClearAllPoints()
    card.item:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -CARD_TOP)
    card.count:SetText(roll.count and roll.count > 1 and roll.count or "")
    card.count:Show()
    card.result:Hide()

    -- An item link is text the game already knows how to draw: colored, in brackets.
    card.name:SetFontObject("GameFontNormal")
    card.name:SetText(roll.itemLink)
    card.name:ClearAllPoints()
    card.name:SetPoint("TOPLEFT", card.item, "TOPRIGHT", 6, -1)
    card.name:SetPoint("RIGHT", card, "RIGHT", 0, 0)

    card.status:SetText(StatusText(roll))
    card.status:Show()

    for i, player in ipairs(roll.players) do
        local row = card.rows[i]
        if not row then
            row = CreateRow(card)
            local y = -(ROWS_TOP + (i - 1) * ROW_HEIGHT)
            row:SetPoint("TOPLEFT", card, "TOPLEFT", 0, y)
            row:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, y)
            card.rows[i] = row
        end
        RenderRow(row, player, roll)
        row:Show()
    end
    for i = #roll.players + 1, #card.rows do
        card.rows[i]:Hide()
    end
    card:SetHeight(ROWS_TOP + #roll.players * ROW_HEIGHT + 6)
end

local function RenderCard(card, roll, collapsed)
    card.roll = roll
    card.collapsed = collapsed
    card.icon:SetTexture(ItemIcon(roll.itemLink))
    if collapsed then
        RenderCollapsed(card, roll)
    else
        RenderFull(card, roll)
    end
end

-- ---------------------------------------------------------------- refresh

function UI:Refresh()
    if not ns.db then return end
    if not ShouldShow() then
        if panel then panel:Hide() end
        return
    end

    if not panel then
        panel = CreatePanel()
        UI:ApplyGeometry()
    end
    panel.grip:SetShown(not ns.db.locked)
    panel.content:SetWidth(panel:GetWidth() - 2 * PAD - SCROLLBAR_WIDTH)

    local rolls, latestCount = DisplayRolls()
    local now = GetTime()
    local y = 0
    for i, roll in ipairs(rolls) do
        local card = cards[i]
        if not card then
            card = CreateCard()
            cards[i] = card
        end
        RenderCard(card, roll, IsCollapsed(roll, now, i <= latestCount))
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, -y)
        card:SetPoint("TOPRIGHT", panel.content, "TOPRIGHT", 0, -y)
        card:Show()
        y = y + card:GetHeight()
    end
    for i = #rolls + 1, #cards do
        cards[i]:Hide()
    end
    panel.content:SetHeight(math.max(1, y))
    panel.empty:SetShown(#rolls == 0)

    -- A new drop arrived on top: jump back up so it is in view.
    local newTopKey = rolls[1] and rolls[1].key
    local jumpToTop = newTopKey ~= topKey
    topKey = newTopKey

    panel:Show()
    UpdateScroll(panel, jumpToTop and 0 or nil)
end

-- ---------------------------------------------------------------- showing and hiding

-- /rr show, /rr test: show the panel now, in a group or not.
function UI:Show()
    ns.db.shown = true
    forced = true
    UI:Refresh()
end

-- /rr hide, the X: keep the panel away until /rr show.
function UI:Hide()
    ns.db.shown = false
    forced = false
    UI:Refresh()
end

-- Joining a group shows the panel; leaving one hides it. If the panel was hidden with
-- the X or /rr hide, joining a group says so once, in your own chat only.
local wasInGroup = false

local function OnGroupChanged()
    local inGroup = IsInGroup()
    if not inGroup then forced = false end
    if inGroup and not wasInGroup and not ns.db.shown then
        ns.Print("the panel is hidden. /rr show brings it back.")
    end
    wasInGroup = inGroup
    UI:Refresh()
end
ns.On("GROUP_ROSTER_UPDATE", OnGroupChanged)
ns.On("PLAYER_ENTERING_WORLD", OnGroupChanged)

ns.Tracker:OnChange(function()
    UI:Refresh()
end)

ns.Tracker:OnFinish(function(roll)
    -- Redraw once the collapse delay is over, so the card shrinks to its one line.
    C_Timer.After(ns.db.linger + 0.1, function()
        UI:Refresh()
    end)
    -- Optional chat line (/rr summary on). Printed to you only.
    if ns.db.summary then
        ns.Print(roll.itemLink .. ": " .. StatusText(roll))
    end
end)
