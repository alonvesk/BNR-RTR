---------------------------------------------------------------------------
-- BNR RTR - Big Raids: "Show all" (user, 1 Jan), the board unrolled: everybody who came that week at once, in a window of its own, as
-- high as it takes. The looks and the rows are those of the board (UI.bigKit, UI_Points.lua)
---------------------------------------------------------------------------
local _, BNR = ...

local Style = BNR.Style
local UI = BNR.UI
local kit = UI.bigKit -- (the looks of the tab, UI_Points.lua)

local function T(text)
    return BNR.T(text)
end

local ROW_H, TOP, FOOT = 20, 40, 38
local EMBLEM = 16 -- the round emblem stands out at the left

-- Where it lies, from the screen's top left corner in the screen's own units (the window itself can be scaled): where the player
-- dragged it; until then left of the main window, not over it; no room there: right of it; nor there: at the screen's left edge.
local function place(all, scale, high)
    local main, its = UI.main, UI.main:GetScale() or 1
    local screenW, screenH = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    if all.dragging then
        return
    elseif screenH <= 0 or not main:GetLeft() or not main:GetTop() then
        all:ClearAllPoints()
        all:SetPoint("TOP", main, "TOP")
        return
    end
    local wide, tall = all:GetWidth() * scale, high * scale
    local at = BNR.db.settings.bigAllAt or all.at
    if not at then
        local room, right = wide + EMBLEM * scale, main:GetRight() * its
        local left = main:GetLeft() * its - room
        if left < 0 then
            left = right + room <= screenW and right or 0
        end
        at = { left + EMBLEM * scale, screenH - main:GetTop() * its }
        all.at = at
    end
    -- (kept on the screen: that may be smaller than it was, or the window higher)
    local left = math.max(0, math.min(screenW - wide, at[1]))
    local down = math.max(0, math.min(screenH - tall, at[2]))
    all:ClearAllPoints()
    all:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left / scale, -down / scale)
end

local function build(big)
    local all = Style:window("BNRRaidBigAllFrame", "", kit.TABLE_W + 28, 600, BNR.EMBLEM)
    all.board = kit.newTable(big, all.body, kit.BOARD, kit.BOARD_BLOCKS, ROW_H)
    all.board:SetPoint("TOPLEFT", 14, -TOP)
    all.board:SetPoint("BOTTOMRIGHT", 13, FOOT) -- (never a scroll bar: no room kept for it)
    all.board.hover = true
    all.sub = BNR:newText(all.body, "GameFontNormalLarge")
    all.sub:SetPoint("TOP", 0, -12)
    all.fold = kit.unrollButton(all.body, true, function() all:Close() end)
    all.fold.text:SetText("Fold")
    all.fold:SetPoint("BOTTOM", all.body, "BOTTOMLEFT", 14 + kit.TABLE_W / 2, 14)
    all:SetScript("OnDragStart", function(me)
        me.dragging = true
        me:StartMoving()
    end)
    all:SetScript("OnDragStop", function(me)
        me:StopMovingOrSizing()
        me.dragging = nil
        local scale = me:GetScale() or 1
        if me:GetLeft() and me:GetTop() then
            BNR.db.settings.bigAllAt = { me:GetLeft() * scale, UIParent:GetHeight() - me:GetTop() * scale }
        end
    end)
    all:HookScript("OnHide", function(me) me.dragging = nil end)
    return all
end

function UI:toggleBigAll()
    local big = self.big
    if big.all and big.all:IsShown() then
        big.all:Close()
        return
    end
    big.all = big.all or build(big)
    big.all.at = nil -- (the main window may lie elsewhere now)
    big.all:Open()
    self:refreshBig()
end

function UI:closeBigAll()
    if self.big.all then
        self.big.all:Close()
    end
end

-- when it is open: only who came, on "Me" too (user, 1 Jan); a week without a raid: it goes
function UI:paintBigAll(raids)
    local big = self.big
    local all, raid = big.all, raids[big.week]
    if not all or not all:IsShown() then
        return
    elseif not raid then
        all:Close()
        return
    end
    local box, count = all.board, 0
    for _, person in ipairs((BNR:bigInGuild((BNR:bigBoard(big.key, big.week))))) do
        if person.here then
            count = count + 1
            local row = box:Row(count)
            box:Paint(row, count, person.key == big.found and "lit" or nil)
            kit.paintPerson(row, count, person)
        end
    end
    all.title:SetText(BNR.BIG_LIST[1].title)
    all.sub:SetText(T("Week %d"):format(big.week) .. "   |cffe6dccb" .. kit.dateText(raid.time) .. "   " .. T("%d people"):format(count) .. "|r")
    -- as high as its rows, as big as the main window, smaller when the screen is too low for that
    local high = 24 + TOP + kit.HEAD_H + 4 + math.max(1, count) * ROW_H + FOOT
    local room = (UIParent:GetHeight() or 0) * 0.97
    local scale = self.main:GetScale() or 1
    scale = room > 0 and math.min(scale, room / high) or scale
    all:SetHeight(high)
    all:SetScale(scale)
    box:Finish(count)
    place(all, scale, high)
end
