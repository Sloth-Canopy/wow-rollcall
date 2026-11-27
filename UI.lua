-- RollCall: UI
-- The panel. Two views:
--   rolls:   one card per roll in the Tracker (the item, a row per player, a status line).
--            The newest drop sits on top. Finished cards stay
--            until a newer roll starts (with "keep" on), then for the linger time,
--            then fade out.
--   history: one line per finished roll, newest first.
-- Redraws whenever the Tracker changes.
local _, ns = ...

local UI = {}
ns.UI = UI

local WIDTH = 260
local PAD = 8
local TITLE_HEIGHT = 24
local ICON_SIZE = 30
local ROW_HEIGHT = 16
local CARD_TOP = 6                              -- gap above the item icon
local ROWS_TOP = CARD_TOP + ICON_SIZE + 4       -- where the player rows start
local UNKNOWN_ICON = 134400                     -- the red question mark
local FADE_SECONDS = 1.5                        -- fade-out after the linger time
local TICK_SECONDS = 0.1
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
local historyLines = {}
local showingHistory = false
local ticker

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

-- The line under the item name. Also used for the chat summary.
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

-- When a roll's linger countdown started, or nil if it isn't counting down.
--   keep off: the moment it finished
--   keep on:  the moment a newer roll started (until then it just stays)
local function CountdownStart(roll)
    if not roll.finishedAt then return nil end
    if ns.db.keep then return roll.supersededAt end
    return roll.finishedAt
end

-- 1 while a card is fresh, dropping to 0 over FADE_SECONDS once its linger time is up.
-- nil means the card's time is over.
local function CardAlpha(roll, now)
    local start = CountdownStart(roll)
    if not start then return 1 end
    local left = ns.db.linger + FADE_SECONDS - (now - start)
    if left <= 0 then return nil end
    return math.min(1, left / FADE_SECONDS)
end

-- ---------------------------------------------------------------- panel

-- The rolls in the order they are drawn, top to bottom: the newest drop on top.
-- Items that dropped together (within BATCH_SECONDS, like one boss's loot) are a batch
-- and keep their drop order among themselves. A card never changes place when its roll
-- finishes; it only moves down when something newer drops.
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
    return list
end

-- The panel is pinned by one edge and gets taller away from it:
--   grow "up":   bottom edge stays put; a new card pushes the older ones upward
--   grow "down": top edge stays put; a new card extends the panel downward
function UI:ApplyPosition()
    if not panel then return end
    panel:ClearAllPoints()
    local pos = ns.db.pos
    local up = ns.db.grow ~= "down"
    if pos and pos.x and up then
        local bottom = pos.bottom or (pos.y and pos.y - panel:GetHeight()) or 300
        panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos.x, bottom)
    elseif pos and pos.x then
        local top = pos.y or (pos.bottom and pos.bottom + panel:GetHeight()) or 600
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, top)
    elseif up then
        panel:SetPoint("BOTTOMLEFT", UIParent, "CENTER", 220, -120)
    else
        panel:SetPoint("TOPLEFT", UIParent, "CENTER", 220, 180)
    end
end

function UI:ToggleHistory()
    showingHistory = not showingHistory
    UI:Refresh()
end

local function CreatePanel()
    -- "BackdropTemplate" gives the frame SetBackdrop (background + border).
    local frame = CreateFrame("Frame", "RollCallPanel", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, 100)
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

    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not ns.db.locked then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.db.pos = { x = self:GetLeft(), y = self:GetTop(), bottom = self:GetBottom() }
        UI:ApplyPosition()
    end)

    frame.title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    frame.title:SetPoint("TOPLEFT", PAD, -7)

    -- X: in the rolls view it clears the panel; in the history view it goes back.
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function()
        if showingHistory then
            UI:ToggleHistory()
        else
            ns.Test:Stop()
            ns.Tracker:Clear()
        end
    end)

    -- Text button that switches between the two views.
    local toggle = CreateFrame("Button", nil, frame)
    toggle:SetSize(56, 16)
    toggle:SetPoint("TOPRIGHT", -24, -5)
    toggle.text = toggle:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    toggle.text:SetAllPoints()
    toggle.text:SetJustifyH("RIGHT")
    toggle:SetScript("OnClick", function()
        UI:ToggleHistory()
    end)
    frame.toggle = toggle

    frame.empty = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.empty:SetPoint("TOPLEFT", PAD, -TITLE_HEIGHT - 2)
    frame.empty:SetText("No finished rolls yet.")

    frame:Hide()
    return frame
end

-- ---------------------------------------------------------------- cards (rolls view)

local function CreateRow(card)
    local row = CreateFrame("Frame", nil, card)
    row:SetHeight(ROW_HEIGHT)

    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(1, 0.82, 0, 0.2)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", 4, 0)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 22, 0)
    row.name:SetJustifyH("LEFT")

    row.roll = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.roll:SetPoint("RIGHT", -6, 0)
    row.roll:SetJustifyH("RIGHT")

    return row
end

-- Shows the item tooltip on hover and links the item on shift-click.
-- getLink() returns the item link the button currently stands for.
local function MakeItemButton(button, getLink)
    button:SetScript("OnEnter", function(self)
        local link = getLink()
        if not link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(link)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function()
        local link = getLink()
        if link and IsModifiedClick() then
            HandleModifiedItemClick(link)
        end
    end)
end

local function CreateCard()
    local card = CreateFrame("Frame", nil, panel)
    card:SetWidth(WIDTH - 2 * PAD)
    card.rows = {}

    local line = card:CreateTexture(nil, "BACKGROUND")
    line:SetColorTexture(1, 1, 1, 0.15)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")

    card.item = CreateFrame("Button", nil, card)
    card.item:SetSize(ICON_SIZE, ICON_SIZE)
    card.item:SetPoint("TOPLEFT", 0, -CARD_TOP)
    MakeItemButton(card.item, function() return card.itemLink end)

    card.icon = card.item:CreateTexture(nil, "ARTWORK")
    card.icon:SetAllPoints()

    card.count = card.item:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    card.count:SetPoint("BOTTOMRIGHT", -1, 1)

    card.name = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    card.name:SetPoint("TOPLEFT", card.item, "TOPRIGHT", 6, -1)
    card.name:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)

    card.status = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.status:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
    card.status:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    card.status:SetJustifyH("LEFT")
    card.status:SetWordWrap(false)

    return card
end

local function RenderRow(row, player)
    local choice = CHOICES[player.choice] or CHOICES.none
    if choice.atlas then
        row.icon:SetAtlas(choice.atlas)
        row.icon:Show()
    else
        row.icon:Hide()
    end
    row.name:SetText(ColoredName(player))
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

local function RenderCard(card, roll)
    card.itemLink = roll.itemLink
    card.icon:SetTexture(ItemIcon(roll.itemLink))
    card.count:SetText(roll.count and roll.count > 1 and roll.count or "")
    -- An item link is text the game already knows how to draw: colored, in brackets.
    card.name:SetText(roll.itemLink)
    card.status:SetText(StatusText(roll))

    for i, player in ipairs(roll.players) do
        local row = card.rows[i]
        if not row then
            row = CreateRow(card)
            local y = -(ROWS_TOP + (i - 1) * ROW_HEIGHT)
            row:SetPoint("TOPLEFT", card, "TOPLEFT", 0, y)
            row:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, y)
            card.rows[i] = row
        end
        RenderRow(row, player)
        row:Show()
    end
    for i = #roll.players + 1, #card.rows do
        card.rows[i]:Hide()
    end

    card:SetHeight(ROWS_TOP + #roll.players * ROW_HEIGHT + 6)
end

-- ---------------------------------------------------------------- history view

local function HistoryResult(entry)
    if entry.result == "allPassed" then return "|cffff5555passed|r" end
    local winner = Winner(entry)
    if not winner then return "|cff999999-|r" end
    local text = ColoredName(winner)
    if winner.roll then text = text .. " " .. winner.roll end
    return text
end

local function CreateHistoryLine()
    local line = CreateFrame("Button", nil, panel)
    line:SetHeight(ROW_HEIGHT)

    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(14, 14)
    line.icon:SetPoint("LEFT", 0, 0)

    line.result = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    line.result:SetPoint("RIGHT", 0, 0)
    line.result:SetJustifyH("RIGHT")

    line.item = line:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    line.item:SetPoint("LEFT", 18, 0)
    line.item:SetPoint("RIGHT", line.result, "LEFT", -6, 0)
    line.item:SetJustifyH("LEFT")
    line.item:SetWordWrap(false)

    -- Hover: who picked what. Shift-click: link the item.
    line:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(entry.itemLink)
        for _, player in ipairs(entry.players) do
            GameTooltip:AddDoubleLine(ColoredName(player), ChoiceText(player), 1, 1, 1, 1, 1, 1)
        end
        if entry.time then
            GameTooltip:AddLine(date("%b %d %H:%M", entry.time), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    line:SetScript("OnClick", function(self)
        if self.entry and IsModifiedClick() then
            HandleModifiedItemClick(self.entry.itemLink)
        end
    end)

    return line
end

-- Draws the history lines; returns the y offset below the last one.
local function RenderHistory()
    local history = ns.db.history
    local y = -TITLE_HEIGHT
    for i, entry in ipairs(history) do
        local line = historyLines[i]
        if not line then
            line = CreateHistoryLine()
            line:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -TITLE_HEIGHT - (i - 1) * ROW_HEIGHT)
            line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -TITLE_HEIGHT - (i - 1) * ROW_HEIGHT)
            historyLines[i] = line
        end
        line.entry = entry
        line.icon:SetTexture(ItemIcon(entry.itemLink))
        line.result:SetText(HistoryResult(entry))
        local name = entry.itemLink
        if entry.count and entry.count > 1 then name = name .. " x" .. entry.count end
        line.item:SetText(name)
        line:Show()
        y = y - ROW_HEIGHT
    end
    for i = #history + 1, #historyLines do
        historyLines[i]:Hide()
    end
    panel.empty:SetShown(#history == 0)
    if #history == 0 then y = y - ROW_HEIGHT end
    return y
end

-- ---------------------------------------------------------------- fade timer

-- Runs only while some card is counting down: fades cards whose linger time is up and
-- removes them when the fade ends.
local function Tick()
    local now = GetTime()
    local anyFinished = false   -- any card counting down
    local expired
    for i, roll in ipairs(DisplayRolls()) do
        if CountdownStart(roll) then
            anyFinished = true
            local alpha = CardAlpha(roll, now)
            if not alpha then
                expired = expired or {}
                expired[#expired + 1] = roll.key
            elseif cards[i] and not showingHistory then
                cards[i]:SetAlpha(alpha)
            end
        end
    end
    if expired then
        for _, key in ipairs(expired) do
            ns.Tracker:Remove(key)
        end
    end
    if not anyFinished and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

-- ---------------------------------------------------------------- refresh

function UI:Refresh()
    local rolls = DisplayRolls()

    for _, roll in ipairs(rolls) do
        if CountdownStart(roll) and not ticker then
            ticker = C_Timer.NewTicker(TICK_SECONDS, Tick)
            break
        end
    end

    if #rolls == 0 and not showingHistory then
        if panel then panel:Hide() end
        return
    end

    if not panel then
        panel = CreatePanel()
        UI:ApplyPosition()
    end

    panel.title:SetText(showingHistory and "RollCall - History" or "RollCall")
    panel.toggle.text:SetText(showingHistory and "Rolls" or "History")

    local y
    if showingHistory then
        for i = 1, #cards do cards[i]:Hide() end
        y = RenderHistory()
    else
        for i = 1, #historyLines do historyLines[i]:Hide() end
        panel.empty:Hide()

        local now = GetTime()
        y = -TITLE_HEIGHT
        for i, roll in ipairs(rolls) do
            local card = cards[i]
            if not card then
                card = CreateCard()
                cards[i] = card
            end
            RenderCard(card, roll)
            card:SetAlpha(CardAlpha(roll, now) or 0)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
            card:Show()
            y = y - card:GetHeight()
        end
        for i = #rolls + 1, #cards do
            cards[i]:Hide()
        end
    end

    panel:SetHeight(-y + PAD)
    panel:Show()
end

ns.Tracker:OnChange(function()
    UI:Refresh()
end)

-- Optional chat line when a roll finishes (/rc summary on). Printed to you only.
ns.Tracker:OnFinish(function(roll)
    if ns.db.summary then
        ns.Print(roll.itemLink .. ": " .. StatusText(roll))
    end
end)
