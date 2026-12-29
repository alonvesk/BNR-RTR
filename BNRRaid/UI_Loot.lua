local _, BNR = ...

-- (user, 25 Dec) The loot of one boss: a small window next to the raid page, opened by the button "Loot (n)" of the
-- boss list. Where the gear window goes: only one of the two is open. Data: Loot.lua. Look only.
--   icon, name; for the guild master and officers (BNR:seesReceivers) also who got it and everyone it was traded to, with
--   the money of the trade; the others see the item only. Blue items are folded.
-- (user, 29 Dec) And the "Loot log" of a raid in the history: the same rows, kept for 30 days, for officers.

local Style = BNR.Style
local UI = BNR.UI

local function T(text)
    return BNR.T(text)
end

local WIDTH, HEIGHT = 400, 500
local ROW_W, ROW_H, ICON = 348, 60, 42
local BOX_LONG = 270 -- a name with "Not in guild"
local GOLD_H, NOTE_H = 15, 15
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
    row.boxes, row.arrows, row.deals = {}, {}, {}
    row.note = BNR:newText(row, "GameFontHighlightSmall")
    row.note:SetJustifyH("LEFT")
    row.note:SetTextColor(0.7, 0.7, 0.7)
    row.line = row:CreateTexture(nil, "BACKGROUND")
    row.line:SetPoint("BOTTOMLEFT", 4, 0)
    row.line:SetPoint("BOTTOMRIGHT", -4, 0)
    row.line:SetHeight(1)
    row.line:SetColorTexture(0.62, 0.48, 0.18, 0.3)
    frame.rows[index] = row
    return row
end

local function fill(box, text, r, g, b, tip, most)
    box.text:SetWidth(0)
    box.text:SetText(text)
    box.text:SetTextColor(r, g, b)
    box:SetWidth(math.min(most or BOX_MAX, math.max(30, (box.text:GetStringWidth() or 60) + 18)))
    box.tip = tip
end

-- copper -> "500g", "12g 50s"
local function moneyText(copper)
    local parts = {}
    for _, unit in ipairs({ { 10000, "g" }, { 100, "s" }, { 1, "c" } }) do
        local count = math.floor(copper / unit[1])
        copper = copper - count * unit[1]
        if count > 0 then
            parts[#parts + 1] = count .. unit[2]
        end
    end
    return table.concat(parts, " ")
end

-- everyone who had it, in order, as many lines as it takes; then the money. Returns where it ends
local function paintChain(row, item)
    local nodes, deals = BNR:lootChain(item)
    local left, right = ICON + 14, ROW_W - 4
    local x, y = left, 24
    for index, node in ipairs(nodes) do
        local box = row.boxes[index] or nameBox(row)
        row.boxes[index] = box
        if node.gap then
            fill(box, "?", 0.6, 0.6, 0.6, { { T("A trade nobody with BNR RTR saw."), 1, 1, 1 } })
        elseif not node.name then
            fill(box, item.p and T("Everyone passed") or T("Receiver not known"), 0.6, 0.6, 0.6, nil, BOX_LONG)
        else
            local tip = { { node.first and T("Got it first") or T("Traded to"), 0.7, 0.7, 0.7 } }
            if node.roll then
                tip[#tip + 1] = { T("Roll: %d"):format(node.roll), 1, 0.82, 0.2 }
            end
            if node.t then
                tip[#tip + 1] = { date("%d/%m %H:%M", node.t), 1, 1, 1 }
            elseif not node.first then
                tip = nil -- (had it before a trade, nobody saw how)
            end
            if node.out then
                fill(box, node.name .. " - " .. T("Not in guild"), 1, 0.62, 0.25, tip, BOX_LONG)
            elseif index == #nodes and index > 1 then
                fill(box, node.name, 0.4, 0.95, 0.4, tip) -- (has it now)
            else
                fill(box, node.name, 0.95, 0.92, 0.85, tip)
            end
        end
        local width = box:GetWidth()
        if index > 1 then
            if x + 22 + width > right then
                x, y = left, y + BOX_H + 3
            end
            local arrow = row.arrows[index]
            if not arrow then
                arrow = BNR:newText(row, "GameFontHighlightSmall")
                arrow:SetText(ARROW)
                row.arrows[index] = arrow
            end
            arrow:ClearAllPoints()
            arrow:SetPoint("TOPLEFT", x + 4, -y - 6)
            arrow:Show()
            x = x + 22
        end
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", x, -y)
        box:Show()
        x = x + width
    end
    y = y + BOX_H + 3
    for index, deal in ipairs(deals) do
        local text = row.deals[index]
        if not text then
            text = BNR:newText(row, "GameFontHighlightSmall")
            text:SetJustifyH("LEFT")
            text:SetWidth(ROW_W - ICON - 20)
            text:SetWordWrap(false)
            text:SetTextColor(1, 0.82, 0.2)
            row.deals[index] = text
        end
        text:SetText(deal.n and T("%s paid %s for %d items"):format(deal.who or "?", moneyText(deal.gold), deal.n)
            or T("%s paid %s"):format(deal.who or "?", moneyText(deal.gold)))
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", ICON + 16, -y)
        text:Show()
        y = y + GOLD_H
    end
    return y, #nodes, #deals
end

-- note: a small line under it (the loot log: when, which boss). Returns the row's height
local function paintRow(row, item, note)
    local name, link = BNR.getItemInfo(item.i)
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.q] or {}
    row.icon.itemString, row.icon.link = item.i, link
    Style:setIcon(row.icon.art, Style:itemIcon(tonumber(item.i:match("item:(%d+)"))))
    row.icon.edge:SetVertexColor(color.r or 1, color.g or 1, color.b or 1, 1)
    row.name:SetText(name or T("Loading..."))
    row.name:SetTextColor(color.r or 1, color.g or 1, color.b or 1)
    local sees = BNR:seesReceivers()
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", ICON + 16, sees and -5 or -20)
    local y, boxes, deals = 24, 0, 0
    if sees then
        y, boxes, deals = paintChain(row, item)
    end
    for index = boxes + 1, #row.boxes do
        row.boxes[index]:Hide()
    end
    for index, arrow in pairs(row.arrows) do
        arrow:SetShown(index <= boxes)
    end
    for index = deals + 1, #row.deals do
        row.deals[index]:Hide()
    end
    row.note:SetShown(note ~= nil)
    if note then
        row.note:SetText(note)
        row.note:ClearAllPoints()
        row.note:SetPoint("TOPLEFT", ICON + 16, -y)
        y = y + NOTE_H
    end
    local height = math.max(ROW_H, y + 6)
    row:SetHeight(height)
    return height
end

-- the window's place: right of the main window; the gear window, the loot of a boss and the loot log share it
local function takePlace(frame)
    for _, other in ipairs({ "gear", "loot", "lootLog" }) do
        local window = UI[other]
        if window and window ~= frame and window:IsShown() then
            window:Close()
        end
    end
    if not frame.placed and UI.main and UI.main:IsShown() and UI.main:GetRight() then
        frame.placed = true
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UI.main, "TOPRIGHT", 6, 0)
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
    takePlace(frame)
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
        y = y + paintRow(line, row.item)
        line:Show()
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

---------------------------------------------------------------------------
-- The loot log: a raid of the history, officers only
---------------------------------------------------------------------------
local function bossName(raid, boss)
    local key = BNR:raidInfo(raid).key
    if boss == BNR.LOOT_TRASH then
        return T("Trash")
    elseif boss > BNR.LOOT_HIDDEN then
        return (BNR.HIDDEN_BOSSES[key] or {})[boss - BNR.LOOT_HIDDEN] or T("Hidden boss")
    end
    return (BNR.db.bossNames[key] or {})[boss] or (BNR.BOSSES[key] or {})[boss] or "?"
end

function UI:buildLootLog()
    if self.lootLog then
        return self.lootLog
    end
    local frame = Style:window("BNRRaidLootLogFrame", "Loot log", WIDTH, HEIGHT, BNR.EMBLEM)
    self.lootLog = frame
    frame.sub = BNR:newText(frame.body, "GameFontHighlightSmall")
    frame.sub:SetPoint("TOPLEFT", 70, -14)
    frame.sub:SetWidth(130)
    frame.sub:SetJustifyH("LEFT")
    local function pick(traded)
        return function()
            frame.traded = traded
            frame.scroll:SetVerticalScroll(0)
            UI:refreshLootLog()
        end
    end
    frame.onlyTraded = Style:button(frame.body, "Traded only", 104, pick(true))
    frame.onlyTraded:SetPoint("TOPRIGHT", -14, -12)
    frame.all = Style:button(frame.body, "All", 60, pick(false))
    frame.all:SetPoint("RIGHT", frame.onlyTraded, "LEFT", -4, 0)
    local panel = Style:inset(frame.body)
    panel:SetPoint("TOPLEFT", 12, -42)
    panel:SetPoint("BOTTOMRIGHT", -12, 14)
    frame.scroll, frame.content = Style:scrollList(panel, ROW_W)
    frame.scroll:SetPoint("TOPLEFT", 4, -4)
    frame.scroll:SetPoint("BOTTOMRIGHT", -22, 4)
    frame.empty = BNR:newText(panel, "GameFontDisable")
    frame.empty:SetPoint("CENTER")
    frame.empty:SetWidth(ROW_W - 20)
    frame.rows = {}
    return frame
end

function UI:showLootLog(id)
    local entry = BNR:historyStore()[id or ""]
    if not entry or not BNR:seesReceivers() then
        return
    end
    local frame = self:buildLootLog()
    takePlace(frame)
    frame.entryID, frame.traded = id, false
    frame.scroll:SetVerticalScroll(0)
    frame:Open()
    BNR:askLootLog(entry)
    self:refreshLootLog()
end

local function paintLog(frame, entry)
    frame.title:SetText(T("Loot log"))
    frame.sub:SetText(("%s, %s"):format(BNR:raidInfo(entry.raid).name, date("%d/%m", entry.time or 0)))
    frame.all:SetEnabled(frame.traded)
    frame.onlyTraded:SetEnabled(not frame.traded)
    local y, used = 0, 0
    local list = BNR:lootLog(entry)
    for _, row in ipairs(list) do
        if not frame.traded or row.item.path then
            used = used + 1
            local line = lootRow(frame, used)
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", 0, -y)
            y = y + paintRow(line, row.item, date("%d/%m %H:%M", row.item.t) .. ", " .. bossName(entry.raid, row.item.b))
            line:Show()
        end
    end
    for index = used + 1, #frame.rows do
        frame.rows[index]:Hide()
    end
    frame.empty:SetText(used > 0 and "" or #list > 0 and T("Nothing was traded.") or T("No loot kept for this raid."))
    frame.scroll:SetContentHeight(y)
end

-- an error in here stays in this window
local complained
local function try(paintIt, frame, about)
    local ok, err = pcall(paintIt, frame, about)
    if not ok and not complained then
        complained = true
        if geterrorhandler then
            geterrorhandler()(err)
        end
    end
end

function UI:refreshLootLog()
    local frame = self.lootLog
    if not frame or not frame:IsShown() then
        return
    end
    local entry = BNR:historyStore()[frame.entryID or ""]
    local page = self.pages and self.pages.historyDetail
    if not entry or entry.deleted or not BNR:seesReceivers() or not (self.main and self.main:IsShown())
        or not (page and page:IsShown()) or self.historyEntry ~= entry then
        frame:Close() -- (another raid or page is shown, or my rank changed)
        return
    end
    try(paintLog, frame, entry)
end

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
    try(paint, frame, event)
end

BNR:onRefresh(function()
    UI:refreshLoot()
    UI:refreshLootLog()
end)

BNR:on("GET_ITEM_INFO_RECEIVED", function()
    if ((UI.loot and UI.loot:IsShown()) or (UI.lootLog and UI.lootLog:IsShown())) and not UI.lootPending then
        UI.lootPending = true
        C_Timer.After(0.3, function()
            UI.lootPending = false
            UI:refreshLoot()
            UI:refreshLootLog()
        end)
    end
end)
