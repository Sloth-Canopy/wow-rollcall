-- RollCall: UI
-- The panel. Draws one card per roll in the Tracker: the item, a row per player, and a
-- status line (who is still to roll, or who won). Redraws whenever the Tracker changes.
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

-- The line under the item name.
local function StatusText(roll)
    if roll.result == "allPassed" then
        return "|cffff5555Everyone passed|r"
    end
    if roll.result == "cancelled" then
        return "|cff999999Roll cancelled|r"
    end
    if roll.winner then
        local winner = roll.winner
        local text = ColoredName(winner) .. " won - " .. CHOICES[winner.choice].label
        if winner.roll then text = text .. " " .. winner.roll end
        return text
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

-- ---------------------------------------------------------------- panel

function UI:ApplyPosition()
    if not panel then return end
    panel:ClearAllPoints()
    local pos = ns.db.pos
    if pos and pos.x and pos.y then
        -- Anchored by its top-left corner so the panel grows downward as cards are added.
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
    else
        panel:SetPoint("TOPLEFT", UIParent, "CENTER", 220, 180)
    end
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
        ns.db.pos = { x = self:GetLeft(), y = self:GetTop() }
        UI:ApplyPosition()
    end)

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", PAD, -7)
    title:SetText("RollCall")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function()
        ns.Test:Stop()
        ns.Tracker:Clear()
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

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 22, 0)
    row.name:SetJustifyH("LEFT")

    row.roll = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.roll:SetPoint("RIGHT", -6, 0)
    row.roll:SetJustifyH("RIGHT")

    return row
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

    -- A button so it can show the item tooltip and take shift-clicks.
    card.item = CreateFrame("Button", nil, card)
    card.item:SetSize(ICON_SIZE, ICON_SIZE)
    card.item:SetPoint("TOPLEFT", 0, -CARD_TOP)
    card.item:SetScript("OnEnter", function(self)
        if not card.itemLink then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(card.itemLink)
        GameTooltip:Show()
    end)
    card.item:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    card.item:SetScript("OnClick", function()
        if card.itemLink and IsModifiedClick() then
            HandleModifiedItemClick(card.itemLink)
        end
    end)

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

-- ---------------------------------------------------------------- refresh

function UI:Refresh()
    local rolls = ns.Tracker:List()
    if #rolls == 0 then
        if panel then panel:Hide() end
        return
    end

    if not panel then
        panel = CreatePanel()
        UI:ApplyPosition()
    end

    local y = -TITLE_HEIGHT
    for i, roll in ipairs(rolls) do
        local card = cards[i]
        if not card then
            card = CreateCard()
            cards[i] = card
        end
        RenderCard(card, roll)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, y)
        card:Show()
        y = y - card:GetHeight()
    end
    for i = #rolls + 1, #cards do
        cards[i]:Hide()
    end

    panel:SetHeight(-y + PAD)
    panel:Show()
end

ns.Tracker:OnChange(function()
    UI:Refresh()
end)
