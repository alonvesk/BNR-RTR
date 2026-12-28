local _, BNR = ...

-- (user, 25 Dec) The loot of one boss: a small window next to the raid page, opened by the button "Loot (n)" of the
-- boss list. Where the gear window goes: only one of the two is open. Data: Loot.lua. Look only.
--   icon, name, who got it first; traded: an arrow and who has it now. Blue items are folded.

local Style = BNR.Style
local UI = BNR.UI

local function T(text)
    return BNR.T(text)
end

local WIDTH, HEIGHT = 400, 500
local ROW_W, ROW_H, ICON = 348, 60, 42
local BOX_H, BOX_MAX = 26, 132 -- (user, 25 Dec: the names were too small) two of the widest boxes and the arrow fit in a row
local ARROW = "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14:14:0:0|t"

local function nameBox(row)
    local box = CreateFrame("Frame", nil, row, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetHeight(BOX_H)
    if box.SetBackdrop then
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
                          insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        box:SetBackdropColor(0.13, 0.105, 0.075, 0.95)
        box:SetBackdropBorderColor(0.42, 0.34, 0.22, 1)
    end
    box.text = BNR:newText(box, "GameFontHighlight")
    box.text:SetPoint("LEFT", 8, 0)
    box.text:SetPoint("RIGHT", -8, 0)
    box.text:SetWordWrap(false)
    box:EnableMouse(true)
    box:SetScript("OnEnter", function(self)
        if self.tip then
            BNR:showTip(self, "ANCHOR_RIGHT", self.text:GetText(), self.tip)
        end
    end)
    box:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    return box
end

local function lootRow(frame, index)
    local row = frame.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, frame.content)
    row:SetSize(ROW_W, ROW_H)
    local icon = CreateFrame("Button", nil, row)
    icon:SetSize(ICON, ICON)
    icon:SetPoint("TOPLEFT", 6, -6)
    icon.edge = icon:CreateTexture(nil, "BACKGROUND")
    icon.edge:SetPoint("TOPLEFT", -2, 2)
    icon.edge:SetPoint("BOTTOMRIGHT", 2, -2)
    icon.edge:SetColorTexture(1, 1, 1, 1)
    icon.art = icon:CreateTexture(nil, "ARTWORK")
    icon.art:SetAllPoints()
    icon:SetScript("OnEnter", function(self)
        if self.itemString then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetHyperlink, GameTooltip, self.itemString)
            GameTooltip:Show()
        end
    end)
    icon:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    icon:SetScript("OnClick", function(self)
        if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            ChatEdit_InsertLink(self.link)
        end
    end)
    row.icon = icon
    row.name = BNR:newText(row, "GameFontNormal")
    row.name:SetPoint("TOPLEFT", ICON + 16, -5)
    row.name:SetWidth(ROW_W - ICON - 20)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.first = nameBox(row)
    row.first:SetPoint("TOPLEFT", ICON + 14, -24)
    row.arrow = BNR:newText(row, "GameFontHighlightSmall")
    row.arrow:SetPoint("LEFT", row.first, "RIGHT", 4, 0)
    row.arrow:SetText(ARROW)
    row.second = nameBox(row)
    row.second:SetPoint("LEFT", row.first, "RIGHT", 22, 0)
    row.line = row:CreateTexture(nil, "BACKGROUND")
    row.line:SetPoint("BOTTOMLEFT", 4, 0)
    row.line:SetPoint("BOTTOMRIGHT", -4, 0)
    row.line:SetHeight(1)
    row.line:SetColorTexture(0.62, 0.48, 0.18, 0.3)
    frame.rows[index] = row
    return row
end

local function fill(box, text, r, g, b, tip)
    box.text:SetWidth(0)
    box.text:SetText(text)
    box.text:SetTextColor(r, g, b)
    box:SetWidth(math.min(BOX_MAX, math.max(48, (box.text:GetStringWidth() or 60) + 18)))
    box.tip = tip
end

local function paintRow(row, item)
    local name, link = BNR.getItemInfo(item.i)
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.q] or {}
    row.icon.itemString, row.icon.link = item.i, link
    Style:setIcon(row.icon.art, Style:itemIcon(tonumber(item.i:match("item:(%d+)"))))
    row.icon.edge:SetVertexColor(color.r or 1, color.g or 1, color.b or 1, 1)
    row.name:SetText(name or T("Loading..."))
    row.name:SetTextColor(color.r or 1, color.g or 1, color.b or 1)
    if item.w then
        fill(row.first, item.w, 0.95, 0.92, 0.85, { { T("Got it first"), 0.7, 0.7, 0.7 }, item.r and { T("Roll: %d"):format(item.r), 1, 0.82, 0.2 } or nil })
    else
        fill(row.first, item.p and T("Everyone passed") or T("Receiver not known"), 0.6, 0.6, 0.6, nil)
    end
    row.arrow:SetShown(item.h ~= nil)
    row.second:SetShown(item.h ~= nil)
    if item.h then
        fill(row.second, item.h, 0.4, 0.95, 0.4, { { T("Traded to"), 0.7, 0.7, 0.7 }, { date("%d/%m %H:%M", item.ht), 1, 1, 1 } })
    end
end

function UI:buildLootWindow()
    if self.loot then
        return self.loot
    end
    local frame = Style:window("BNRRaidLootFrame", "Loot", WIDTH, HEIGHT, BNR.EMBLEM)
    self.loot = frame
    frame.sub = BNR:newText(frame.body, "GameFontHighlightSmall")
    frame.sub:SetPoint("TOPLEFT", 70, -14)
    frame.sub:SetPoint("RIGHT", -16, 0)
    frame.sub:SetJustifyH("LEFT")
    frame.sub:SetWordWrap(false)
    local panel = Style:inset(frame.body)
    panel:SetPoint("TOPLEFT", 12, -42)
    panel:SetPoint("BOTTOMRIGHT", -12, 14)
    frame.scroll, frame.content = Style:scrollList(panel, ROW_W)
    frame.scroll:SetPoint("TOPLEFT", 4, -4)
    frame.scroll:SetPoint("BOTTOMRIGHT", -22, 4)
    frame.rows = {}
    frame.fold = Style:button(frame.content, "", 190, function()
        frame.blue = not frame.blue
        UI:refreshLoot()
    end)
    -- the card in the boss list isn't lit any more
    frame:HookScript("OnHide", function()
        if UI.main and UI.main:IsShown() then
            BNR:refreshAll()
        end
    end)
    return frame
end

function UI:lootShown(eventID, boss)
    local frame = self.loot
    return frame ~= nil and frame:IsShown() and frame.eventID == eventID and frame.boss == boss
end

function UI:showLootWindow(eventID, boss)
    if not eventID or not boss then
        return
    end
    local frame = self:buildLootWindow()
    if self.gear and self.gear:IsShown() then
        self.gear:Close()
    end
    if not frame.placed and self.main and self.main:IsShown() and self.main:GetRight() then
        frame.placed = true
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", self.main, "TOPRIGHT", 6, 0)
    end
    if frame.eventID ~= eventID or frame.boss ~= boss then
        frame.blue = false
        frame.scroll:SetVerticalScroll(0)
    end
    frame.eventID, frame.boss = eventID, boss
    frame:Open()
    BNR:refreshAll()
end

local function paint(frame, event)
    local boss = frame.boss
    local loot = BNR:lootOf(event)[boss] or {}
    local title
    if boss == BNR.LOOT_TRASH then
        title = T("Trash")
    elseif boss > BNR.LOOT_HIDDEN then
        title = (BNR.HIDDEN_BOSSES[BNR:raidInfo(event.raid).key] or {})[boss - BNR.LOOT_HIDDEN]
    else
        title = BNR:bossProgress(event).names[boss]
    end
    frame.title:SetText(title or T("Loot"))
    frame.sub:SetText(("%s, %s"):format(BNR:raidInfo(event.raid).name, date("%d/%m", loot[1] and loot[1].item.t or event.time)))
    local blue = 0
    for _, row in ipairs(loot) do
        blue = blue + (row.item.q <= 3 and 1 or 0)
    end
    local y, used = 0, 0
    local function show(row)
        used = used + 1
        local line = lootRow(frame, used)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        paintRow(line, row.item)
        line:Show()
        y = y + ROW_H
    end
    for _, row in ipairs(loot) do -- (purple and orange come first)
        if row.item.q > 3 then
            show(row)
        end
    end
    frame.fold:SetShown(blue > 0)
    if blue > 0 then
        frame.fold:SetText(T(frame.blue and "Hide blue items (%d)" or "Show blue items (%d)"):format(blue))
        frame.fold:ClearAllPoints()
        frame.fold:SetPoint("TOPLEFT", 6, -y - 8)
        y = y + 38
        if frame.blue then
            for _, row in ipairs(loot) do
                if row.item.q <= 3 then
                    show(row)
                end
            end
        end
    end
    for index = used + 1, #frame.rows do
        frame.rows[index]:Hide()
    end
    frame.scroll:SetContentHeight(y)
end

-- an error in here stays in this window
local complained
function UI:refreshLoot()
    local frame = self.loot
    if not frame or not frame:IsShown() then
        return
    end
    local event = BNR:getEvent(frame.eventID)
    if not event or event.status == "deleted" or self.selected ~= frame.eventID or not (self.main and self.main:IsShown()) then
        frame:Close() -- (another raid is shown, or none)
        return
    end
    local ok, err = pcall(paint, frame, event)
    if not ok and not complained then
        complained = true
        if geterrorhandler then
            geterrorhandler()(err)
        end
    end
end

BNR:onRefresh(function()
    UI:refreshLoot()
end)

BNR:on("GET_ITEM_INFO_RECEIVED", function()
    if UI.loot and UI.loot:IsShown() and not UI.lootPending then
        UI.lootPending = true
        C_Timer.After(0.3, function()
            UI.lootPending = false
            UI:refreshLoot()
        end)
    end
end)
