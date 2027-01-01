local _, BNR = ...

-- (user, 30 Dec) The main tab "Big Raids", beside "Raid Calendar": two tabs on the window's top edge, at the left.
--   top: the rules, the loot, the changes (a window beside this one); top left: the raid; middle: the week (circles, a list of all weeks); right: everybody / me;
--   below: the board (who came, what they won, last / this / next week's score), a name to look for.
-- Data and counting: Points.lua. Filling in and loading: UI_PointsLoad.lua. The guild: PointsSync.lua.

local Style = BNR.Style
local UI = BNR.UI

local function T(text)
    return BNR.T(text)
end

local TABLE_W, ROW_H, HEAD_H = 805, 22, 30 -- (whole rows: the board shows 16, "Me" 13, the loot 18)
local LIST_FOOT = 38 -- under the board: the button that unrolls it
local PAGE_TOP = -152 -- the board and "Me" start here; the row of the search box above it also gets the guild master's line
-- the top (user's sketch, 30 Dec): the boss on the left, everybody / me on the right, the weeks in the middle of what is between
local FACE_X, FACE_Y, FRAME, RIBBON_W, RIBBON_H = 97, -65, 109, 160, 40
local TURN_X, TURN_Y, TURN_W, TURN_H = 786, -87, 110, 92 -- (its middle level with that of the weeks)
local MIDDLE = ((FACE_X + RIBBON_W / 2) + (TURN_X - TURN_W / 2)) / 2
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- a white disc of the game's own
local KINDS = { MS = "Mainspec", OS = "Offspec", SOLO = "Solo", NONE = "Nobody took it" }
local SCORE = { [1] = "|cffff6a5a+1|r", [0] = "|cffe8c870+0|r", [-1] = "|cff5cd684-1|r" }
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14:0:0|t"
local DASH = "|cff808080-|r"

-- The look of each raid: its picture, a strip of it behind the headings (Media, 2:1; user, 30 Dec: plain behind the
-- names, however faint it was hard to read); strip: which part of its height (0 to 1) and its colours. A new raid: one more entry here.
--   bar: the part behind "Me"; glow: the light in the circles; deep: the filling of the weeks' list; head: headings and the line across; edge: borders
local PLAIN = { glow = { 0.62, 0.42, 0.9 }, deep = { 0.12, 0.08, 0.18 }, head = { 0.22, 0.14, 0.29 }, edge = { 0.55, 0.42, 0.24 } }
local THEMES = {
    ONYXIA = { ground = "BigOnyxia", strip = { 205 / 512, 239 / 512 }, glow = { 0.9, 0.36, 0.14 }, deep = { 0.19, 0.07, 0.045 }, head = { 0.3, 0.115, 0.07 },
               bar = { 250 / 512, 330 / 512 }, edge = { 0.52, 0.32, 0.17 } },
}

local function dateText(t)
    return date("%d/%m/%Y", t + 30 - BNR:clockShift())
end

local function backdrop(frame, r, g, b, a)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                            insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        frame:SetBackdropColor(r, g, b, a)
        frame:SetBackdropBorderColor(0.55, 0.42, 0.24, 1)
    end
end

-- one line, smaller when it is too long: it ends before the groove (most: its size when there is room)
local function fitLine(text, wide, most)
    if text.SetTextScale then
        text:SetTextScale(1)
        text:SetTextScale(math.min(most or 1, wide / math.max(1, text:GetStringWidth() or 0)))
    end
end

local function plate(parent, kind)
    return CreateFrame(kind or "Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
end

-- a flat button that can stay lit (the raid's lines, "Everyone" / "Me")
local function flatButton(parent, label, width, height, onClick)
    local button = plate(parent, "Button")
    button:SetSize(width, height)
    backdrop(button, 0.07, 0.05, 0.09, 0.95)
    button.text = BNR:newText(button, "GameFontHighlightSmall")
    button.text:SetPoint("CENTER")
    button.text:SetText(label)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button:SetScript("OnClick", onClick)
    function button:SetLit(lit)
        self.lit = lit and true or false
        if self.SetBackdropColor then
            self:SetBackdropColor(lit and 0.38 or 0.07, lit and 0.29 or 0.05, lit and 0.06 or 0.09, 0.95)
            self:SetBackdropBorderColor(lit and 1 or 0.55, lit and 0.82 or 0.42, lit and 0 or 0.24, 1)
        end
        self.text:SetTextColor(lit and 1 or 0.75, lit and 0.82 or 0.72, lit and 0 or 0.65)
    end
    button:SetLit(false)
    return button
end

---------------------------------------------------------------------------
-- Items: their name in their colour, the game's tooltip when we have the item
---------------------------------------------------------------------------
local function itemText(item)
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.q or 4]
    return (color and color.hex or "|cffa335ee") .. (item.n or "...") .. "|r"
end

local function lootText(items)
    if not items or #items == 0 then
        return ""
    end
    return itemText(items[1]) .. (#items > 1 and (" |cffffffff+" .. (#items - 1) .. "|r") or "")
end

local function showLootTip(owner, items)
    if not items or #items == 0 then
        return
    end
    local link = #items == 1 and (items[1].i or BNR:bigItemNamed(items[1].n))
    if link then
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then
            GameTooltip:Show()
            return
        end
        GameTooltip:Hide()
    end
    local lines = {}
    for index, item in ipairs(items) do
        lines[index] = { itemText(item) .. "  |cffb0b0b0" .. T(KINDS[item.kind] or "?") .. "|r", 1, 1, 1 }
    end
    if #items == 1 and not link then
        lines[#lines + 1] = { "Entered by name: its stats show once the addon has seen this item.", 0.6, 0.6, 0.6 }
    end
    BNR:showTip(owner, "ANCHOR_RIGHT", T("Loot"), lines)
    BNR:solidTip() -- (it lies over the headings)
end

---------------------------------------------------------------------------
-- A table: headings, rows, scroll. columns = { { key, heading, x, width, align } }
-- blocks = { { x, width, now } }: the upright boxes the columns stand in, a gap between them (user, 30 Dec); now: the gold one
---------------------------------------------------------------------------
-- high: the height of a row
local function newTable(big, parent, columns, blocks, high)
    high = high or ROW_H
    local wide = blocks[#blocks][1] + blocks[#blocks][2]
    local box = CreateFrame("Frame", nil, parent)
    box.columns, box.rows, box.blocks, box.heads = columns, {}, blocks, {}
    for _, spec in ipairs(blocks) do
        local block = plate(box)
        block:SetPoint("TOPLEFT", spec[1], 0)
        block:SetPoint("BOTTOMLEFT", spec[1], 0)
        block:SetWidth(spec[2])
        backdrop(block, 0.05, 0.04, 0.04, 0.95)
        local head = block:CreateTexture(nil, "ARTWORK")
        head:SetPoint("TOPLEFT", 3, -3)
        head:SetPoint("TOPRIGHT", -3, -3)
        head:SetHeight(HEAD_H - 4)
        local picture = block:CreateTexture(nil, "ARTWORK", nil, 1) -- the piece of the picture that lies there
        picture:SetAllPoints(head)
        picture:SetAlpha(spec[3] and 0.2 or 0.36)
        block.picture = picture
        big:Dress(function(theme)
            picture:SetShown(theme.ground ~= nil)
            if theme.ground then
                picture:SetTexture(BNR.MEDIA .. theme.ground)
                picture:SetTexCoord((spec[1] + 3) / TABLE_W, (spec[1] + spec[2] - 3) / TABLE_W, theme.strip[1], theme.strip[2])
            end
            if spec[3] then
                head:SetColorTexture(0.4, 0.29, 0.07, 0.95)
                if block.SetBackdropBorderColor then
                    block:SetBackdropBorderColor(1, 0.78, 0.25, 1)
                end
                return
            end
            head:SetColorTexture(theme.head[1], theme.head[2], theme.head[3], 0.95)
            if block.SetBackdropBorderColor then
                block:SetBackdropBorderColor(theme.edge[1], theme.edge[2], theme.edge[3], 1)
            end
        end)
    end
    local top = CreateFrame("Frame", nil, box) -- the headings, above the boxes
    top:SetPoint("TOPLEFT")
    top:SetSize(wide, HEAD_H)
    top:SetFrameLevel((box:GetFrameLevel() or 1) + 4)
    for _, column in ipairs(columns) do
        local text = BNR:newText(top, "BoldHead")
        text:SetPoint("LEFT", column[3], 0)
        text:SetWidth(column[4])
        text:SetJustifyH(column[5] or "LEFT")
        text:SetWordWrap(false)
        text:SetText(column[2])
        box.heads[column[1]] = text
    end
    box.top = top
    box.scroll, box.content = Style:scrollList(box, wide)
    box.scroll:SetPoint("TOPLEFT", 0, -HEAD_H)
    box.scroll:SetPoint("BOTTOMRIGHT", -27, 4)
    box.scroll:SetFrameLevel((box:GetFrameLevel() or 1) + 4)
    box.empty = BNR:newText(top, "GameFontDisable")
    box.empty:SetPoint("TOP", 0, -60)

    function box:Row(index)
        local row = self.rows[index]
        if row then
            return row
        end
        row = CreateFrame("Button", nil, self.content)
        row:SetSize(wide, high)
        row:SetPoint("TOPLEFT", 0, -(index - 1) * high)
        row.stripes = {} -- one in each box: the gaps stay clear
        for place, spec in ipairs(self.blocks) do
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetPoint("TOPLEFT", spec[1] + 3, 0)
            stripe:SetPoint("BOTTOMLEFT", spec[1] + 3, 0)
            stripe:SetWidth(spec[2] - 6)
            row.stripes[place] = stripe
        end
        -- (user, 1 Jan) the row under the mouse: a gold line round all of it (box.hover: only the board)
        local edge = CreateFrame("Frame", nil, row)
        edge:SetPoint("TOPLEFT", 1, 0)
        edge:SetPoint("BOTTOMRIGHT", -1, 0)
        for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local line = edge:CreateTexture(nil, "OVERLAY")
            line:SetPoint(side[1])
            line:SetPoint(side[2])
            line:SetSize(1.5, 1.5)
            line:SetColorTexture(1, 0.82, 0.25, 0.9)
        end
        local light = edge:CreateTexture(nil, "BACKGROUND")
        light:SetAllPoints()
        light:SetColorTexture(1, 0.82, 0.25, 0.1)
        edge:Hide()
        row.edge = edge
        local function under(on)
            edge:SetShown(on and box.hover and not row.across or false)
        end
        row:SetScript("OnEnter", function() under(true) end)
        row:SetScript("OnLeave", function() under(false) end)
        row:SetScript("OnHide", function() under(false) end)
        row.cells = {}
        for _, column in ipairs(self.columns) do
            local cell
            if column[1] == "role" then
                cell = row:CreateTexture(nil, "ARTWORK")
                cell:SetSize(16, 16)
                cell:SetPoint("CENTER", row, "LEFT", column[3] + column[4] / 2, 0)
            else
                cell = BNR:newText(row, "GameFontHighlightSmall")
                cell:SetPoint("LEFT", column[3], 0)
                cell:SetWidth(column[4])
                cell:SetJustifyH(column[5] or "LEFT")
                cell:SetWordWrap(false)
            end
            row.cells[column[1]] = cell
            if column[1] == "loot" then
                local hit = CreateFrame("Frame", nil, row)
                hit:SetPoint("LEFT", column[3], 0)
                hit:SetSize(column[4], high)
                hit:EnableMouse(true)
                hit:SetScript("OnEnter", function(me)
                    under(true) -- (it lies over the row: for the game the mouse has left that)
                    showLootTip(me, row.items)
                end)
                hit:SetScript("OnLeave", function()
                    under(false)
                    GameTooltip:Hide()
                    BNR:hideTip()
                end)
                row.lootHit = hit
            end
        end
        -- a line across the table ("Not in this raid")
        row.wide = BNR:newText(row, "GameFontDisableSmall")
        row.wide:SetPoint("LEFT", 10, 0)
        -- the mark of who stayed away: never faded with the row
        row.mark = CreateFrame("Frame", nil, row)
        row.mark:SetSize(15, 15)
        local disc = row.mark:CreateTexture(nil, "ARTWORK")
        disc:SetAllPoints()
        disc:SetTexture(ROUND)
        disc:SetVertexColor(0.86, 0.16, 0.12)
        row.mark.text = row.mark:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.mark.text:SetPoint("CENTER", 0, 0)
        row.mark.text:SetText("!")
        row.mark:EnableMouse(true)
        row.mark:SetScript("OnEnter", function(me)
            under(true)
            BNR:showTip(me, "ANCHOR_RIGHT", nil, { { T("Missed %d raids in a row"):format(row.away or 0), 1, 0.6, 0.5 },
                { T("Only a reminder: the score doesn't change."), 0.7, 0.7, 0.7 } })
        end)
        row.mark:SetScript("OnLeave", function()
            under(false)
            BNR:hideTip()
        end)
        row.mark:Hide()
        self.rows[index] = row
        return row
    end

    -- the head of a group of rows (the loot of one week): a bar in a frame, a click folds the group or opens it
    function box:Bar(row, open, left, right, onClick)
        local bar = row.bar
        if not bar then
            bar = plate(row, "Button")
            bar:SetPoint("TOPLEFT", 1, 0)
            bar:SetPoint("BOTTOMRIGHT", -1, 0)
            backdrop(bar, 0, 0, 0, 1)
            bar:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
            bar.arrow = bar:CreateTexture(nil, "ARTWORK")
            bar.arrow:SetSize(12, 12)
            bar.arrow:SetPoint("CENTER", bar, "LEFT", 15, 0)
            bar.arrow:SetTexture(BNR.MEDIA .. "BigDown")
            bar.left = BNR:newText(bar, "BoldHead")
            bar.left:SetPoint("LEFT", 27, 0)
            bar.right = BNR:newText(bar, "GameFontHighlightSmall")
            bar.right:SetPoint("RIGHT", -12, 0)
            bar.right:SetTextColor(0.9, 0.82, 0.72)
            row.bar = bar
        end
        local head, edge = big.theme.head, big.theme.edge
        if bar.SetBackdropColor then -- (lighter than the headings)
            bar:SetBackdropColor(math.min(1, head[1] * 1.6), math.min(1, head[2] * 1.6), math.min(1, head[3] * 1.6), 1)
            bar:SetBackdropBorderColor(math.min(1, edge[1] * 1.6), math.min(1, edge[2] * 1.7), math.min(1, edge[3] * 1.8), 1)
        end
        bar.arrow:SetRotation(open and 0 or math.pi / 2) -- (folded: to the right)
        bar.left:SetText(left)
        bar.right:SetText(right)
        bar:SetScript("OnClick", onClick)
        bar:Show()
        if row.lootHit then
            row.lootHit:Hide() -- (it lay over the bar's text and took the click)
        end
    end

    -- empties a row: plain, faded, across, or lit
    function box:Paint(row, index, how)
        for _, cell in pairs(row.cells) do
            if cell.SetText and cell.SetJustifyH then
                cell:SetText("")
            else
                cell:Hide()
            end
            cell:SetAlpha(how == "faded" and 0.4 or 1)
        end
        row.items, row.away, row.across = nil, nil, how == "across"
        if row.across then
            row.edge:Hide()
        end
        row.mark:Hide()
        row.wide:SetText("")
        if row.bar then
            row.bar:Hide()
        end
        if row.lootHit then
            row.lootHit:Show()
        end
        for _, stripe in ipairs(row.stripes) do
            if how == "across" then
                local head = big.theme.head
                stripe:SetColorTexture(head[1], head[2], head[3], 0.9)
            elseif how == "lit" then
                stripe:SetColorTexture(1, 0.82, 0, 0.24)
            else
                stripe:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.055 or 0)
            end
        end
        row:Show()
    end

    function box:Finish(count)
        for index = count + 1, #self.rows do
            self.rows[index]:Hide()
        end
        self.count = count
        self.scroll:SetContentHeight(count * high)
    end

    -- row index in the middle of what is seen
    function box:ScrollTo(index)
        local seen = self.scroll:GetHeight() or 0
        local most = math.max(0, (self.count or 0) * high - seen)
        self.scroll:SetVerticalScroll(math.max(0, math.min(most, (index - 0.5) * high - seen / 2)))
    end
    return box
end

---------------------------------------------------------------------------
-- The weeks: ovals on a line of time, the one looked at big in the middle, the one before / after small and dim beside it.
-- Another week: the line slides (user, 30 Dec), however it was picked (an oval, « », the list, "back"). Pictures: BigBody (stone, grey:
-- takes the raid's colour), BigRing (the gold frame, its spikes and shadow); the oval is 440x200 of their 512x256, from (36, 28)
---------------------------------------------------------------------------
local BIG_W, BIG_H, SMALL_W, SMALL_H = 152, 92, 96, 56
local ASIDE, LEAVE = 182, 26 -- from the middle to an oval beside it; how much further one goes while it fades away
local DIM = 0.5
local OVALS = 5 -- (never more than 5 within two weeks of the middle)

local function mix(a, b, k)
    return a + (b - a) * k
end

-- the week going on: the newest raid loaded
local function weekNow(raids)
    return math.max(1, #raids)
end

local function newOval(strip, big)
    local oval = CreateFrame("Button", nil, strip)
    local body = oval:CreateTexture(nil, "BACKGROUND")
    body:SetTexture(BNR.MEDIA .. "BigBody")
    local ring = oval:CreateTexture(nil, "BORDER")
    ring:SetTexture(BNR.MEDIA .. "BigRing")
    big:Dress(function(theme)
        body:SetVertexColor(theme.glow[1], theme.glow[2], theme.glow[3])
    end)
    local glow = oval:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetTexture(ROUND)
    glow:SetVertexColor(1, 0.82, 0)
    glow:SetAlpha(0.13)
    oval.glow = glow
    -- only in the big one: the triangle (the list of weeks) and "back to this week"; they come and go with it
    oval.mark = oval:CreateTexture(nil, "ARTWORK")
    oval.mark:SetTexture(BNR.MEDIA .. "BigDown")
    local home = CreateFrame("Button", nil, oval)
    home:SetNormalTexture(BNR.MEDIA .. "BigBack")
    home:SetHighlightTexture(BNR.MEDIA .. "BigBack", "ADD")
    home:SetScript("OnClick", function()
        BNR:hideTip()
        UI:setBigWeek(weekNow(strip.raids))
    end)
    Style:tooltip(home, "Back to this week")
    oval.home = home
    oval.name = BNR:newText(oval, "GameFontNormalLarge")
    oval.name:SetTextColor(1, 0.82, 0)
    oval.day = BNR:newText(oval, "GameFontHighlightSmall")
    oval.day:SetTextColor(0.86, 0.8, 0.74)
    oval.day:SetPoint("TOP", oval.name, "BOTTOM", 0, -2)
    oval:SetScript("OnClick", function(me)
        if me.week == big.week then
            UI:toggleBigWeeks()
        else
            UI:setBigWeek(me.week)
        end
    end)
    -- away: how many weeks from the middle (0: the big one, 1: beside it, 2: gone)
    function oval:Place(offset)
        local away = math.abs(offset)
        local near, side = math.min(1, away), offset < 0 and -1 or 1
        local width, height = mix(BIG_W, SMALL_W, near), mix(BIG_H, SMALL_H, near)
        self:SetSize(width, height)
        self:ClearAllPoints()
        self:SetPoint("CENTER", strip, "CENTER", side * (near * ASIDE + math.max(0, away - 1) * LEAVE), 0)
        self:SetFrameLevel(strip.level + (away < 0.5 and 4 or 2))
        for _, layer in ipairs({ body, ring }) do
            layer:ClearAllPoints()
            layer:SetPoint("TOPLEFT", -width * 36 / 440, height * 28 / 200)
            layer:SetSize(width * 512 / 440, height * 256 / 200)
        end
        if self.name.SetTextScale then
            self.name:SetTextScale(mix(1, 0.78, near))
        end
        self.name:ClearAllPoints()
        self.name:SetPoint("CENTER", 0, mix(self.dated and 13 or 6, self.dated and 7 or 0, near))
        local size, there = width / BIG_W, math.max(0, 1 - 1.5 * away)
        self.mark:SetSize(16 * size, 16 * size)
        self.mark:ClearAllPoints()
        self.mark:SetPoint("CENTER", self, "BOTTOM", 0, 19 * size)
        self.mark:SetAlpha(there)
        home:SetSize(23 * size, 23 * size)
        home:ClearAllPoints()
        home:SetPoint("CENTER", self, "CENTER", -51 * size, 0)
        home:SetFrameLevel(self:GetFrameLevel() + 1)
        home:SetAlpha(there)
        home:SetShown(there > 0 and self.week ~= weekNow(strip.raids))
        self.dim = away <= 1 and mix(1, DIM, near) or DIM * (2 - away)
        self:SetAlpha(self.dim)
    end
    oval:SetScript("OnEnter", function(me)
        if me.week ~= big.week and not strip.goal then
            me:SetAlpha(0.85)
        end
    end)
    oval:SetScript("OnLeave", function(me) me:SetAlpha(me.dim or 1) end)
    oval:Hide()
    return oval
end

local function newStrip(big)
    local strip = CreateFrame("Frame", nil, big)
    strip:SetPoint("TOP", big, "TOPLEFT", MIDDLE, -41)
    strip:SetSize(BIG_W, BIG_H)
    strip.level = (big:GetFrameLevel() or 1) + 42 -- (over the open list of weeks)
    strip.ovals = {}
    for slot = 0, OVALS - 1 do
        strip.ovals[slot] = newOval(strip, big)
    end
    function strip:SetOpen(open) -- the list of weeks
        for slot = 0, OVALS - 1 do
            self.ovals[slot].mark:SetTexCoord(0, 1, open and 1 or 0, open and 0 or 1)
        end
    end
    -- sliding: no light on the oval that happens to pass under the mouse
    function strip:SetQuiet(quiet)
        for slot = 0, OVALS - 1 do
            self.ovals[slot].glow:SetAlpha(quiet and 0 or 0.13)
        end
    end
    -- « » make room for the ovals passing over them: out quickly, back when the line is nearly there
    strip.arrows = 1
    function strip:FadeArrows(elapsed)
        local want = self.goal and math.abs(self.goal - self.place) > 0.12 and 0 or 1
        local step = elapsed and elapsed / 0.1 or 1
        self.arrows = want > self.arrows and math.min(want, self.arrows + step) or math.max(want, self.arrows - step)
        big.back:SetAlpha(self.arrows)
        big.on:SetAlpha(self.arrows)
    end

    -- everything where it belongs with this place of the line in the middle
    function strip:Lay(place)
        self.place = place
        local last = #self.raids + 1
        local first, final = math.ceil(place - 1.99), math.floor(place + 1.99)
        local used = {}
        for week = math.max(1, first), math.min(last, final) do
            local slot = week % OVALS
            local oval = self.ovals[slot]
            local raid = self.raids[week]
            used[slot] = true
            if oval.week ~= week or oval.raid ~= raid or oval.lang ~= BNR.db.settings.language then
                oval.week, oval.raid, oval.lang, oval.dated = week, raid, BNR.db.settings.language, raid ~= nil
                oval.name:SetText(T("Week %d"):format(week))
                oval.day:SetText(raid and dateText(raid.time) or "")
            end
            oval:Place(week - place)
            oval:Show()
        end
        for slot = 0, OVALS - 1 do
            if not used[slot] then
                self.ovals[slot]:Hide()
            end
        end
    end
    local function step(me, elapsed)
        me.spent = me.spent + elapsed
        local part = math.min(1, me.spent / me.time)
        if part >= 1 then
            local goal = me.goal
            me:Stop(goal)
            return
        end
        local rest = 1 - part
        me:Lay(mix(me.from, me.goal, 1 - rest * rest * rest)) -- quick, then slowing down
        me:FadeArrows(elapsed)
    end
    -- to this week: at once when just opened / other raids, else sliding (from where it is, when it still moves)
    function strip:Go(week, raids)
        local same = self.raids == raids or self.raids and #self.raids == #raids
        self.raids = raids
        if self.goal == week then
            return
        end
        if not self.place or not same or self.place == week then
            self:Stop(week)
            return
        end
        self.from, self.goal, self.spent = self.place, week, 0
        self.time = math.min(0.8, 0.4 + 0.1 * (math.abs(week - self.place) - 1))
        self:SetQuiet(true)
        self:SetScript("OnUpdate", step)
    end
    function strip:Stop(week)
        self:SetScript("OnUpdate", nil)
        self.goal = nil
        self:SetQuiet(false)
        if week then
            self:Lay(week)
            self:FadeArrows()
        end
    end
    return strip
end

function UI:setBigWeek(week)
    local big = self.big
    local raids = BNR:bigRaids(big.key)
    big.week = math.max(1, math.min(#raids + 1, week))
    big.weekList:Hide()
    big.scrollToFound = big.found ~= nil
    self:refreshBig()
end

local LIST_W, LIST_ROW, LIST_MOST, FOOT = 142, 20, 12, 32 -- the weeks' list; FOOT: its round foot (half of BigFoot)

local function buildWeeks(big)
    local level = (big:GetFrameLevel() or 1) + 40 -- the open list, over the board; the ovals above it, so it seems to come out of one
    local strip = newStrip(big)
    big.strip = strip
    local function arrow(step)
        local button = CreateFrame("Button", nil, big)
        button:SetSize(32, 40)
        local picture = button:CreateTexture(nil, "ARTWORK")
        picture:SetSize(30, 30)
        picture:SetPoint("CENTER")
        picture:SetTexture(BNR.MEDIA .. "BigArrow")
        if step > 0 then
            picture:SetTexCoord(1, 0, 0, 1)
        end
        picture:SetAlpha(0.88)
        button:SetScript("OnEnter", function() picture:SetAlpha(1) picture:SetSize(33, 33) end)
        button:SetScript("OnLeave", function() picture:SetAlpha(0.88) picture:SetSize(30, 30) end)
        button:SetScript("OnClick", function() UI:setBigWeek(big.week + step) end)
        return button
    end
    big.back = arrow(-1)
    big.back:SetPoint("RIGHT", strip, "LEFT", -13, 0)
    big.on = arrow(1)
    big.on:SetPoint("LEFT", strip, "RIGHT", 13, 0)

    -- every week in a list, the past above, the coming one last
    local list = CreateFrame("Frame", nil, big)
    list:SetPoint("TOP", strip, "CENTER", 0, -10)
    list:SetFrameLevel(level)
    list:EnableMouse(true)
    local fill = list:CreateTexture(nil, "BACKGROUND")
    fill:SetPoint("TOPLEFT", 1, 0)
    fill:SetPoint("BOTTOMRIGHT", -1, FOOT)
    local foot = list:CreateTexture(nil, "BACKGROUND")
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(FOOT)
    foot:SetTexture(BNR.MEDIA .. "BigFoot")
    foot:SetTexCoord(0, 1, 0.5 / 128, 63.5 / 128)
    local edge = list:CreateTexture(nil, "BORDER")
    edge:SetAllPoints(foot)
    edge:SetTexture(BNR.MEDIA .. "BigFoot")
    edge:SetTexCoord(0, 1, 64.5 / 128, 127.5 / 128)
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local line = list:CreateTexture(nil, "BORDER")
        line:SetPoint("TOP" .. side)
        line:SetPoint("BOTTOM" .. side, 0, FOOT - 2)
        line:SetWidth(2)
        line:SetColorTexture(0.745, 0.557, 0.212, 1)
    end
    big:Dress(function(theme)
        local deep = theme.deep
        fill:SetColorTexture(deep[1], deep[2], deep[3], 1)
        foot:SetVertexColor(deep[1], deep[2], deep[3])
    end)
    list.rows = {}
    list.scroll, list.content = Style:scrollList(list, LIST_W - 12)
    list.scroll:SetPoint("TOPLEFT", 6, -44)
    list.scroll:SetPoint("BOTTOMRIGHT", -6, 14)
    list:SetScript("OnShow", function() strip:SetOpen(true) end)
    list:SetScript("OnHide", function() strip:SetOpen(false) end)
    list:Hide()
    big.weekList = list
end

function UI:toggleBigWeeks()
    local big = self.big
    local list = big.weekList
    if list:IsShown() then
        list:Hide()
        return
    end
    big.names:Hide()
    local raids = BNR:bigRaids(big.key)
    local count = #raids + 1
    local long = count > LIST_MOST -- (then a scroll bar: the list is wider by it)
    for week = 1, count do
        local row = list.rows[week]
        if not row then
            row = CreateFrame("Button", nil, list.content)
            row:SetSize(LIST_W - 12, LIST_ROW)
            row:SetPoint("TOPLEFT", 0, -(week - 1) * LIST_ROW)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.lit = row:CreateTexture(nil, "BACKGROUND")
            row.lit:SetPoint("TOPLEFT", 2, -1)
            row.lit:SetPoint("BOTTOMRIGHT", -2, 1)
            row.lit:SetColorTexture(0.5, 0.36, 0.08, 0.9)
            row.name = BNR:newText(row, "GameFontNormalSmall")
            row.name:SetPoint("LEFT", 18, 0)
            row.now = row:CreateTexture(nil, "ARTWORK") -- the week going on (the lit row: the one looked at)
            row.now:SetTexture(BNR.MEDIA .. "BigDown")
            row.now:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1) -- turned to point right
            row.now:SetSize(11, 11)
            row.now:SetPoint("LEFT", 5, 0)
            row.day = BNR:newText(row, "GameFontDisableSmall")
            row.day:SetPoint("RIGHT", -6, 0)
            row:SetScript("OnClick", function(me) UI:setBigWeek(me.week) end)
            list.rows[week] = row
        end
        local here = week == big.week
        row.week = week
        row.name:SetText(T("Week %d"):format(week))
        row.name:SetTextColor(1, here and 0.82 or 1, here and 0 or 1)
        row.day:SetText(raids[week] and dateText(raids[week].time) or T("coming"))
        row.day:SetTextColor(here and 1 or 0.72, here and 0.92 or 0.66, here and 0.72 or 0.6)
        row.lit:SetShown(here)
        row.now:SetShown(#raids > 0 and week == weekNow(raids))
        row:Show()
    end
    for week = count + 1, #list.rows do
        list.rows[week]:Hide()
    end
    local seen = math.min(count, LIST_MOST) * LIST_ROW
    list:SetSize(LIST_W + (long and 22 or 0), seen + 58)
    list.scroll:SetPoint("BOTTOMRIGHT", long and -28 or -6, 14)
    list:Show()
    list.scroll:SetContentHeight(count * LIST_ROW)
    if long then
        list.scroll:SetVerticalScroll(math.max(0, math.min((count * LIST_ROW) - seen, (big.week - 0.5) * LIST_ROW - seen / 2)))
    end
end

---------------------------------------------------------------------------
-- Look for a name: type, pick; the row lights up and goes to the middle
---------------------------------------------------------------------------
local function buildSearch(big)
    local box = CreateFrame("EditBox", nil, big, "InputBoxTemplate")
    box:SetSize(150, 18)
    box:SetPoint("TOPLEFT", 22, -130)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)
    if _G.BNRRP_GameFontHighlight then
        box:SetFontObject("BNRRP_GameFontHighlight")
    end
    BNR:keepReadable(box, true)
    box.hint = BNR:newText(box, "GameFontDisable")
    box.hint:SetPoint("LEFT", 4, 0)
    box.hint:SetText("Find a name...")
    big.search = box

    local names = plate(big)
    backdrop(names, 0.05, 0.04, 0.06, 1)
    names:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, 0)
    names:SetFrameLevel((big:GetFrameLevel() or 1) + 40)
    names:EnableMouse(true)
    names.rows = {}
    names:Hide()
    big.names = names

    box:HookScript("OnTextChanged", function(me, typed)
        local text = me:GetText() or ""
        me.hint:SetShown(text == "")
        if strtrim(text) == "" then
            names:Hide()
            if big.found then
                big.found = nil
                UI:refreshBig()
            end
        elseif typed then
            UI:showBigNames(text)
        end
    end)
    box:SetScript("OnEnterPressed", function()
        local first = names:IsShown() and names.rows[1]
        if first and first.key then
            UI:findBig(first.key, first.plain)
        end
    end)
    box:SetScript("OnEscapePressed", function(me)
        me:SetText("")
        me:ClearFocus()
    end)
end

function UI:showBigNames(text)
    local names = self.big.names
    self.big.weekList:Hide()
    local list = BNR:bigSearch((BNR:bigInGuild((BNR:bigBoard(self.big.key, self.big.week)))), text, 8)
    for index, person in ipairs(list) do
        local row = names.rows[index]
        if not row then
            row = CreateFrame("Button", nil, names)
            row:SetSize(196, 20)
            row:SetPoint("TOPLEFT", 4, -4 - (index - 1) * 20)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.name = BNR:newText(row, "GameFontHighlight")
            row.name:SetPoint("LEFT", 6, 0)
            row:SetScript("OnClick", function(me) UI:findBig(me.key, me.plain) end)
            names.rows[index] = row
        end
        row.key, row.plain = person.key, person.name
        row.name:SetText(BNR:colorName(person.name, person.class))
        row:Show()
    end
    for index = #list + 1, #names.rows do
        names.rows[index].key = nil
        names.rows[index]:Hide()
    end
    if not names.none then
        names.none = BNR:newText(names, "GameFontDisable")
        names.none:SetPoint("LEFT", 10, 0)
        names.none:SetText("No such name here.")
    end
    names.none:SetShown(#list == 0)
    names:SetSize(204, math.max(1, #list) * 20 + 8)
    names:Show()
end

function UI:findBig(key, name)
    local big = self.big
    big.found, big.scrollToFound = key, true
    big.names:Hide()
    big.search:SetText(name or "")
    big.search:ClearFocus()
    self:refreshBig()
end

---------------------------------------------------------------------------
-- The rules, as text (LUAT-LOOT-ONYXIA.md section 1)
---------------------------------------------------------------------------
local RULES = "|cffffd040Who gets an item|r\nMainspec before Offspec. Among Mainspec: -1 first, then +0, then +1. The same score: roll.\n\n"
    .. "|cffffd040Being there|r\nYou came if you were in the raid when the boss died.\n\n"
    .. "|cffff6a5a+1|r\nYou won a Mainspec item that 2 or more people wanted. No more rolls that day, and +1 in the next raid you come to; after that raid you are back at +0.\n\n"
    .. "|cff5cd684-1|r\nFrom +0, 4 raids with the boss down without winning a Mainspec item. It stays until you win one, and you go straight to +1.\n\n"
    .. "|cffffd040What doesn't change the score|r\nOffspec items, and Solo: an item nobody else wanted. Staying away: your score and your count wait for you.\n\n"
    .. "|cffffd040The mark !|r\nMissed 3 raids or more in a row. Only a reminder, gone when you come again.\n\n"
    .. "|cffffd040Trading|r\nAn item won with a roll may not be traded on to somebody else."

---------------------------------------------------------------------------
-- The loot of every week, the rules, and (part 3) who changed what: one window beside the main one, a bar for each
-- page at the top of the main one (user, 30 Dec: not over the board, all in one window). It goes with the tab.
---------------------------------------------------------------------------
local SIDE_PAGES = { { "rules", "Raid rules" }, { "loot", "Loot history" }, { "log", "Changelog" } }

local function buildSide(big)
    local frame = Style:window("BNRRaidBigSideFrame", "", 536, 510, BNR.EMBLEM)
    frame.pages = {}
    frame.sub = BNR:newText(frame.body, "GameFontNormal")
    frame.sub:SetPoint("TOPLEFT", 70, -14)
    frame:HookScript("OnHide", function() UI:lightBigButtons() end) -- (the X, Escape)

    frame.pages.loot = newTable(big, frame.body, { { "nr", "", 4, 20, "RIGHT" }, { "loot", "Item", 32, 186 }, { "name", "Winner", 236, 136 }, { "kind", "MS / OS", 388, 95 } },
        { { 0, 222 }, { 227, 148 }, { 380, 105 } })

    local function paper()
        local box = plate(frame.body)
        backdrop(box, 0.05, 0.04, 0.04, 0.95)
        return box
    end
    local rules = paper()
    frame.pages.rules = rules
    rules.scroll, rules.content = Style:scrollList(rules, 462)
    rules.scroll:SetPoint("TOPLEFT", 14, -12)
    rules.scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    rules.text = BNR:newText(rules.content, "GameFontHighlight")
    rules.text:SetPoint("TOPLEFT")
    rules.text:SetWidth(462)
    rules.text:SetJustifyH("LEFT")
    rules.text:SetSpacing(4)

    -- the guild master: the tab for everybody, or for nobody
    rules.switch = CreateFrame("CheckButton", nil, rules, "UICheckButtonTemplate")
    rules.switch:SetSize(24, 24)
    rules.switch:SetPoint("BOTTOMLEFT", 10, 8)
    rules.switch.label = BNR:newText(rules.switch, "GameFontHighlightSmall")
    rules.switch.label:SetPoint("LEFT", rules.switch, "RIGHT", 2, 0)
    rules.switch.label:SetText("The whole guild sees Big Raids")
    rules.switch:SetScript("OnClick", function(self) BNR:bigSwitch(self:GetChecked() and true or false) end)
    Style:tooltip(rules.switch, "The whole guild sees Big Raids", { "Only the guild master has this switch. Off: the tab is gone for the others, the data stays." })

    local log = paper()
    frame.pages.log = log
    log.scroll, log.content = Style:scrollList(log, 462)
    log.scroll:SetPoint("TOPLEFT", 14, -12)
    log.scroll:SetPoint("BOTTOMRIGHT", -30, 10)
    log.text = BNR:newText(log.content, "GameFontHighlight")
    log.text:SetPoint("TOPLEFT")
    log.text:SetWidth(462)
    log.text:SetJustifyH("LEFT")
    log.text:SetSpacing(3)
    log.empty = BNR:newText(log, "GameFontDisable")
    log.empty:SetPoint("CENTER")
    log.empty:SetText("No changes yet")

    -- its own size once the player drags the corner, until then that of the main window
    Style:scaleGrip(frame, "bigSide")
    for _, page in pairs(frame.pages) do
        page:SetPoint("TOPLEFT", 12, -42)
        page:SetPoint("BOTTOMRIGHT", -12, 14)
    end
    return frame
end

function UI:showBigPage(name)
    self.big.side.page = name
    self:refreshBig()
end

-- the buttons of the main window: open it on that page; it is on that page already: close it
function UI:toggleBigSide(name)
    local big = self.big
    local frame = big.side
    if frame and frame:IsShown() then
        if frame.page == name then
            frame:Close()
            return
        end
    else
        if not frame then
            frame = buildSide(big)
            big.side = frame
        end
        frame:SetScale(BNR.db.settings.scales.bigSide or self.main:GetScale() or 1)
        if not frame.placed and self.main:GetRight() then
            frame.placed = true -- (afterwards where the player drags it)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", self.main, "TOPRIGHT", 6, 0)
        end
        frame:Open()
    end
    self:showBigPage(name)
end

function UI:lightBigButtons()
    local big = self.big
    local page = big.side and big.side:IsShown() and big.side.page
    for name, bar in pairs(big.bars) do
        bar:SetLit(page == name)
    end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
-- a round gold frame, a disc in the raid's colour in it; with a face: a portrait of the game's, cut to a circle
local function newMedallion(big, parent, width, face)
    local medallion = CreateFrame("Frame", nil, parent)
    medallion:SetSize(width, width)
    local size = width * 0.70
    local ground = medallion:CreateTexture(nil, "BACKGROUND")
    ground:SetSize(size, size)
    ground:SetPoint("CENTER")
    ground:SetTexture(ROUND)
    big:Dress(function(theme)
        ground:SetVertexColor(theme.deep[1] * 1.7, theme.deep[2] * 1.7, theme.deep[3] * 1.7)
    end)
    if face then
        medallion.face = medallion:CreateTexture(nil, "BORDER")
        medallion.face:SetSize(size, size)
        medallion.face:SetPoint("CENTER")
        if medallion.CreateMaskTexture and medallion.face.AddMaskTexture then -- (no SetTexCoord on it from here on)
            local mask = medallion:CreateMaskTexture()
            mask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(medallion.face)
            medallion.face:AddMaskTexture(mask)
        end
        -- (asked for again a moment later: the game may still have to load the model)
        medallion:SetScript("OnShow", function(me)
            me:Look()
            BNR:after(1, function()
                if me:IsVisible() then
                    me:Look()
                end
            end)
        end)
    end
    local frame = medallion:CreateTexture(nil, "ARTWORK")
    frame:SetAllPoints()
    frame:SetTexture(BNR.MEDIA .. "BigFrame")
    return medallion
end

local function bossLook(face, key)
    local id = BNR.BOSS_FACES[key] and BNR.BOSS_FACES[key][1]
    local ok = id and SetPortraitTextureFromCreatureDisplayID and pcall(SetPortraitTextureFromCreatureDisplayID, face, id)
    if not ok then
        face:SetTexture(BNR.MEDIA .. (BNR:raidInfo(key).head or "Emblem"))
    end
end

-- the raid: its first boss (the game's own portrait of it, no picture of ours) in a frame, its name on a ribbon of old paper
local function buildCrest(big)
    local crest = newMedallion(big, big, FRAME, true)
    crest:SetPoint("CENTER", big, "TOPLEFT", FACE_X, FACE_Y)
    local ribbon = crest:CreateTexture(nil, "ARTWORK", nil, 2)
    ribbon:SetSize(RIBBON_W, RIBBON_H)
    ribbon:SetPoint("CENTER", 0, -42)
    ribbon:SetTexture(BNR.MEDIA .. "BigRibbon")
    -- in the font of the game's own old papers; a raid's name isn't translated
    crest.name = crest:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    crest.name:SetFont("Fonts\\MORPHEUS.TTF", 16, "")
    crest.name:SetPoint("CENTER", ribbon, "CENTER", 0, 1)
    crest.name:SetTextColor(0.24, 0.09, 0.03)
    crest.name:SetShadowOffset(0, 0)
    function crest:Look()
        bossLook(self.face, big.key)
    end
    crest.name:SetText(BNR.BIG_LIST[1].title)
    crest:Look()
    return crest
end

-- Everybody / me: two medals on a wheel, the one in use in front, the other small behind it. A click turns the wheel, always the
-- way the arrows show: what was in front goes up on the right, the other comes down on the left (user's sketch, 30 Dec).
local TURN_TIME = 0.5
local function buildTurn(big)
    local wheel = CreateFrame("Button", nil, big)
    wheel:SetSize(TURN_W, TURN_H)
    wheel:SetPoint("CENTER", big, "TOPLEFT", TURN_X, TURN_Y)
    local level = (big:GetFrameLevel() or 1) + 2
    wheel:SetFrameLevel(level)
    local function other()
        big.view = big.view == "list" and "mine" or "list"
        UI:refreshBig()
    end
    wheel:SetScript("OnClick", other)
    wheel.arrows = {}
    for side = 1, 2 do
        local arrow = wheel:CreateTexture(nil, "ARTWORK")
        arrow:SetAllPoints()
        arrow:SetTexture(BNR.MEDIA .. "BigTurn")
        if side == 2 then
            arrow:SetTexCoord(1, 0, 1, 0) -- turned half round
        end
        arrow:SetAlpha(0.85)
        wheel.arrows[side] = arrow
    end
    local function medal(view, left, title, line)
        local button = CreateFrame("Button", nil, wheel)
        button.picture = button:CreateTexture(nil, "ARTWORK")
        button.picture:SetAllPoints()
        button.picture:SetTexture(BNR.MEDIA .. "BigMedals")
        button.picture:SetTexCoord(left, left + 0.5, 0, 1)
        local glow = button:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAllPoints()
        glow:SetTexture(ROUND)
        glow:SetVertexColor(1, 0.82, 0)
        glow:SetAlpha(0.15)
        button:SetScript("OnClick", function() -- (the one in front: to the other)
            if big.view == view then
                other()
            else
                big.view = view
                UI:refreshBig()
            end
        end)
        Style:tooltip(button, title, { line, "Click: change between everyone and yourself." })
        return button
    end
    big.listButton = medal("list", 0.5, "Everyone", "The whole raid, week by week.")
    big.mineButton = medal("mine", 0, "Me", "Your own score, raids and loot.")
    -- The two pages go round with the medals: the one in front draws back to the right while it fades, the other comes forward from the
    -- left (the game can't turn a window in space). They stay inside the window; still, they lie where they always do, at full size.
    function wheel:LayPages(angle, still)
        local wide = big:GetWidth() - 28
        for index, page in ipairs({ big.board, big.mine }) do
            local foot = index == 1 and LIST_FOOT or 16
            local high = big:GetHeight() + PAGE_TOP - foot
            local at = angle + (index - 1) * math.pi
            local near = (1 + math.cos(at)) / 2
            local seen = still and (near > 0.5 and 1 or 0) or math.max(0, math.min(1, (near - 0.4) / 0.5))
            page:SetShown(seen > 0)
            page:SetAlpha(seen)
            page:ClearAllPoints()
            if still then
                page:SetScale(1)
                page:SetPoint("TOPLEFT", 14, PAGE_TOP)
                page:SetPoint("BOTTOMRIGHT", -14, foot)
            elseif seen > 0 then
                local size, aside = mix(0.6, 1, near), 70 * math.sin(at) * math.abs(math.sin(at))
                page:SetScale(size)
                page:SetSize(wide, high)
                page:SetPoint("CENTER", big, "TOPLEFT", (14 + wide / 2 + aside) / size, (PAGE_TOP - high / 2) / size)
            end
        end
        big.search:SetAlpha(big.board:IsShown() and big.board:GetAlpha() or 0) -- (they belong to that page)
        big.loadButton:SetAlpha(big.search:GetAlpha())
    end
    -- angle: 0 = everybody in front, half a turn = me; it only ever grows
    function wheel:Lay(angle)
        self.angle = angle
        for index, button in ipairs({ big.listButton, big.mineButton }) do
            local at = angle + (index - 1) * math.pi
            local near = (1 + math.cos(at)) / 2 -- 1: in front, 0: behind
            local size = mix(33, 56, near)
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("CENTER", self, "CENTER", 30 * math.sin(at), mix(26, -13, near))
            button:SetFrameLevel(level + (near >= 0.5 and 4 or 2))
            local light = mix(0.6, 1, near)
            button.picture:SetVertexColor(light, light, light)
        end
    end
    local function turning(on)
        for _, arrow in ipairs(wheel.arrows) do
            arrow:SetAlpha(on and 1 or 0.85)
        end
    end
    function wheel:Stop()
        self:SetScript("OnUpdate", nil)
        self.goal = self.view == "mine" and math.pi or 0
        self:Lay(self.goal)
        self:LayPages(self.goal, true)
        turning(false)
    end
    function wheel:Go(view)
        if self.view == view then
            return
        end
        local first = self.view == nil
        self.view = view
        if first then
            self:Stop()
            return
        end
        self.from, self.goal, self.spent = self.angle, self.goal + math.pi, 0
        turning(true)
        self:SetScript("OnUpdate", function(me, elapsed)
            me.spent = me.spent + elapsed
            local part = math.min(1, me.spent / TURN_TIME)
            if part >= 1 then
                me:Stop()
                return
            end
            local angle = mix(me.from, me.goal, part * part * (3 - 2 * part))
            me:Lay(angle)
            me:LayPages(angle)
        end)
    end
    return wheel
end

local BAR_H = 78
-- a stone in a gold frame, across the page (BigPlaque: its end and a piece of its middle); grooves: where its parts end
local function newPlaque(big, parent, grooves, width)
    local bar = CreateFrame("Frame", nil, parent)
    width = width or TABLE_W
    bar:SetSize(width, BAR_H)
    local stone = bar:CreateTexture(nil, "BACKGROUND")
    stone:SetPoint("TOPLEFT", 6, -6)
    stone:SetPoint("BOTTOMRIGHT", -6, 6)
    local picture = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    picture:SetAllPoints(stone)
    picture:SetAlpha(0.24)
    bar.picture = picture
    big:Dress(function(theme)
        stone:SetColorTexture(theme.deep[1] * 0.9, theme.deep[2] * 0.9, theme.deep[3] * 0.9, 1)
        picture:SetShown(theme.ground ~= nil)
        if theme.ground then
            picture:SetTexture(BNR.MEDIA .. theme.ground)
            picture:SetTexCoord(0, 1, theme.bar[1], theme.bar[2])
        end
    end)
    local END, PIECES = 256 / 3, 8
    local half = 0.5 / 512
    local function piece(x, long, left, right)
        local texture = bar:CreateTexture(nil, "BORDER")
        texture:SetTexture(BNR.MEDIA .. "BigPlaque")
        texture:SetTexCoord(left, right, 0, 1)
        texture:SetSize(long, END)
        texture:SetPoint("LEFT", x, 0)
    end
    local step = (width + 16 - 2 * END) / PIECES
    piece(-8, END, 0, 0.5 - half)
    piece(width + 8 - END, END, 0.5 - half, 0)
    for index = 0, PIECES - 1 do -- (every second one turned over: no seam)
        local over = index % 2 == 1
        piece(-8 + END + index * step, step, over and 1 - half or 0.5 + half, over and 0.5 + half or 1 - half)
    end
    for _, x in ipairs(grooves) do -- a groove between the parts
        for side = 0, 1 do
            local line = bar:CreateTexture(nil, "ARTWORK")
            line:SetSize(1, 46)
            line:SetPoint("LEFT", x + side, 0)
            line:SetColorTexture(side == 0 and 0.62 or 0.05, side == 0 and 0.44 or 0.02, side == 0 and 0.18 or 0.01, 0.9)
        end
    end
    return bar
end

local function buildMine(big)
    local mine = CreateFrame("Frame", nil, big)
    local bar = newPlaque(big, mine, { 276, 624, 716 })
    bar:SetPoint("TOPLEFT")
    mine.bar = bar
    local function text(font, point, x, y, label)
        local fs = BNR:newText(bar, font)
        fs:SetPoint(point, bar, "LEFT", x, y)
        if label then
            fs:SetText(label)
            fs:SetTextColor(0.68, 0.62, 0.56)
        end
        return fs
    end
    mine.portrait = newMedallion(big, bar, 86, true)
    mine.portrait:SetPoint("CENTER", bar, "LEFT", 46, 0)
    function mine.portrait:Look()
        if SetPortraitTexture then
            pcall(SetPortraitTexture, self.face, "player")
        end
    end
    mine.name = text("GameFontNormalLarge", "LEFT", 96, 9)
    mine.role = bar:CreateTexture(nil, "ARTWORK")
    mine.role:SetSize(18, 18)
    mine.role:SetPoint("LEFT", bar, "LEFT", 96, -13)
    mine.roleName = text("GameFontHighlightSmall", "LEFT", 119, -13)
    local seal = newMedallion(big, bar, 68)
    seal:SetPoint("CENTER", bar, "LEFT", 324, 0)
    mine.score = BNR:newText(seal, "GameFontHighlightHuge")
    mine.score:SetPoint("CENTER", -1, 0)
    mine.hint = text("GameFontNormal", "LEFT", 366, -8)
    mine.hint:SetWordWrap(false) -- (no width: while the page turns its size changes, and a line that just fits would jump)
    mine.hint:SetJustifyH("LEFT")
    local now = BNR:newText(bar, "GameFontHighlightSmall")
    now:SetPoint("BOTTOMLEFT", mine.hint, "TOPLEFT", 0, 3)
    now:SetTextColor(0.68, 0.62, 0.56)
    now:SetText("score now")
    mine.came = text("GameFontHighlightLarge", "CENTER", 670, 8)
    text("GameFontHighlightSmall", "CENTER", 670, -13, "raids you came to")
    mine.got = text("GameFontHighlightLarge", "CENTER", 756, 8)
    text("GameFontHighlightSmall", "CENTER", 756, -13, "items won")
    mine.table = newTable(big, mine, { { "week", "Week", 10, 72 }, { "day", "Day", 90, 84 }, { "came", "Boss Killed", 184, 78, "CENTER" },
        { "kind", "MS / OS", 278, 84 }, { "loot", "Loot won", 366, 256 }, { "now", "Going in", 634, 82, "CENTER" }, { "after", "After it", 723, 81, "CENTER" } },
        { { 0, 178 }, { 183, 80 }, { 268, 360 }, { 633, 84 }, { 722, 83 } })
    mine.table:SetPoint("TOPLEFT", 0, -BAR_H - 10)
    mine.table:SetPoint("BOTTOMRIGHT")
    return mine
end

-- The columns of the board, and the button that unrolls it or folds it again (UI_PointsAll.lua)
local BOARD = { { "nr", "", 4, 22, "RIGHT" }, { "name", "Name", 32, 150 }, { "role", "Role", 184, 36, "CENTER" },
    { "came", "Boss Killed", 228, 78, "CENTER" }, { "kind", "MS / OS", 321, 62 }, { "loot", "Loot won", 386, 173 },
    { "before", "Last week", 568, 74, "CENTER" }, { "now", "This week", 649, 74, "CENTER" }, { "after", "Next week", 730, 74, "CENTER" } }
local BOARD_BLOCKS = { { 0, 222 }, { 227, 80 }, { 312, 250 }, { 567, 76 }, { 648, 76, true }, { 729, 76 } }

local function unrollButton(parent, open, onClick)
    local button = flatButton(parent, "", 170, 20, onClick)
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local arrow = button:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture(BNR.MEDIA .. "BigDown")
        arrow:SetSize(11, 11)
        arrow:SetPoint(side, side == "LEFT" and 10 or -10, 0)
        arrow:SetTexCoord(0, 1, open and 1 or 0, open and 0 or 1)
    end
    return button
end

function UI:buildBig(frame)
    local big = CreateFrame("Frame", nil, frame)
    big:SetPoint("TOPLEFT", 0, -24)
    big:SetPoint("BOTTOMRIGHT")
    big:Hide()
    self.big = big
    big.key, big.view = BNR.BIG_LIST[1].key, "list"
    big.theme = THEMES[big.key] or PLAIN
    -- what wears the raid's colours: called with them now, and again when another raid is picked (wearing)
    big.wardrobe = {}
    function big:Dress(put)
        self.wardrobe[#self.wardrobe + 1] = put
        put(self.theme)
    end
    function big:Wear(theme)
        if theme ~= self.theme then
            self.theme = theme
            for _, put in ipairs(self.wardrobe) do
                put(theme)
            end
        end
    end

    -- the rules, the loot, the changes: three bars at the top right (user, 1 Jan: the raid leader's plate left of them)
    big.bars = {}
    for index, page in ipairs(SIDE_PAGES) do
        local bar = flatButton(big, page[2], 112, 22, function() UI:toggleBigSide(page[1]) end)
        bar:SetPoint("TOPRIGHT", big, "TOPLEFT", 14 + TABLE_W + (index - 3) * 118, -9)
        big.bars[page[1]] = bar
    end
    -- officers: change the loaded week (user, 30 Dec: a small picture beside the rules, not a big red button)
    local edit = flatButton(big, "", 26, 22, function() UI:openBigLoad() end)
    edit:SetPoint("LEFT", big.bars.log, "RIGHT", 4, 0)
    edit.picture = edit:CreateTexture(nil, "ARTWORK")
    edit.picture:SetSize(18, 18)
    edit.picture:SetPoint("CENTER")
    edit.picture:SetTexture(BNR.MEDIA .. "BigEdit")
    Style:tooltip(edit, "Edit this week", { "Who came, what dropped, who won it. Every change is in the Changelog." })
    big.editButton = edit
    big.leader = self:buildBigLeader(big)
    big.leader:SetPoint("CENTER", big, "TOPLEFT", 266, -22)
    -- the guild master, while the tab is off for the others
    local off = CreateFrame("Frame", nil, big)
    off:SetSize(300, 22)
    off:SetPoint("TOPRIGHT", big, "TOPLEFT", 14 + TABLE_W, PAGE_TOP + 25)
    off:SetFrameLevel((big:GetFrameLevel() or 1) + 6)
    off.button = Style:button(off, "Turn on for the guild", 140, function()
        BNR:popup("BNRRAID_BIG_ON", "Turn on Big Raids for the whole guild? Everybody with BNR RTR then sees the tab, the scores and the loot.", "Turn on", "Not yet")
    end)
    off.button:SetPoint("RIGHT")
    off.text = BNR:newText(off, "GameFontNormalSmall")
    off.text:SetPoint("RIGHT", off.button, "LEFT", -8, 0)
    off.text:SetText("Only the GM sees this tab")
    big.offLine = off
    big.crest = buildCrest(big)
    big.turn = buildTurn(big)

    buildWeeks(big)
    buildSearch(big)

    big.board = newTable(big, big, BOARD, BOARD_BLOCKS)
    big.board.hover = true
    big.board.unroll = unrollButton(big.board, false, function() UI:toggleBigAll() end)
    big.board.unroll:SetPoint("TOP", big.board, "BOTTOMLEFT", TABLE_W / 2, -2)
    big.board.none = BNR:newText(big.board.scroll, "GameFontHighlightHuge")
    big.board.none:SetPoint("CENTER", 0, 10)
    big.board.none:SetTextColor(0.6, 0.56, 0.5)
    big.board.none:SetText("No information yet")
    -- (part 2) who was there is noted on this computer: how many, and their names on hover
    local noted = CreateFrame("Frame", nil, big.board.scroll)
    noted:SetSize(420, 22)
    noted:SetPoint("TOP", big.board.none, "BOTTOM", 0, -10)
    noted:EnableMouse(true)
    noted.text = BNR:newText(noted, "GameFontNormal")
    noted.text:SetPoint("CENTER")
    noted:SetScript("OnEnter", function(self)
        if self.draft then
            BNR:showTip(self, "ANCHOR_BOTTOM", "Present when the boss died", UI.bigDraftLines(self.draft))
        end
    end)
    noted:SetScript("OnLeave", function() BNR:hideTip() end)
    noted:Hide()
    big.board.noted = noted
    -- officers: fill in and load the coming week (UI_PointsLoad.lua)
    big.loadButton = Style:button(big, "Load the information", 180, function() UI:openBigLoad() end)
    big.mine = buildMine(big)
    big:SetScript("OnHide", function()
        if big.side then
            big.side:Close()
        end
        self:closeBigAll()
        big.leader.pick:Hide()
        self:closeBigLoad()
        big.strip:Stop(big.week and big.strip.place and big.week)
        big.turn:Stop()
        big.turn.view = nil -- (opened again: at once on its page)
        big.weekList:Hide()
        big.names:Hide()
        big.search:ClearFocus()
    end)
    return big
end

---------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------
local function cameText(here)
    return here and CHECK or DASH
end

-- one person of the board, on a row that was painted already
local function paintPerson(row, nr, person)
    local cells = row.cells
    cells.nr:SetText("|cff909090" .. nr .. "|r")
    cells.name:SetText(BNR:colorName(person.name, person.class))
    Style:setRoleIcon(cells.role, person.role)
    cells.came:SetText(cameText(person.here))
    cells.kind:SetText(person.kind and T(KINDS[person.kind]) or "")
    cells.loot:SetText(lootText(person.items))
    cells.before:SetText(person.before and SCORE[person.before] or DASH)
    cells.now:SetText(SCORE[person.now])
    cells.after:SetText(SCORE[person.after])
    row.items, row.away = person.items, person.away
end

-- the names of a draft, three in a line; those to check on their own below
function UI.bigDraftLines(draft)
    local sure, unsure, lines = {}, {}, {}
    for _, person in pairs(draft.people) do
        table.insert(person.unsure and unsure or sure, person)
    end
    local function add(list)
        table.sort(list, function(a, b) return a.name < b.name end)
        for index = 1, #list, 3 do
            local names = {}
            for at = index, math.min(#list, index + 2) do
                names[#names + 1] = BNR:colorName(list[at].name, list[at].class)
            end
            lines[#lines + 1] = table.concat(names, ", ")
        end
    end
    add(sure)
    if #unsure > 0 then
        lines[#lines + 1] = { "Came or left around the kill, to check:", 1, 0.6, 0.2 }
        add(unsure)
    end
    if draft.missing then
        lines[#lines + 1] = { T("%d more whose names the game didn't show."):format(draft.missing), 1, 0.6, 0.2 }
    end
    return lines
end

local function paintBoard(big, raids)
    local box = big.board
    local coming = big.week > #raids
    box.none:SetShown(coming)
    local draft = coming and BNR:bigDraft(big.key)
    box.noted.draft = draft
    box.noted:SetShown(draft ~= nil and draft ~= false)
    if draft then
        box.noted.text:SetText(T("%d people noted when the boss died, %s"):format((BNR:bigDraftCount(draft)),
            date("%d/%m %H:%M", draft.time - BNR:clockShift())))
    end
    box.empty:SetText("")
    local list, out = BNR:bigInGuild(coming and {} or (BNR:bigBoard(big.key, big.week)))
    local index, faded, foundAt, here = 0, false, nil, 0
    for nr, person in ipairs(list) do
        if not person.here and not faded then
            faded = true
            index = index + 1
            local row = box:Row(index)
            box:Paint(row, index, "across")
            row.wide:SetText("Not in this raid")
        end
        index = index + 1
        local row = box:Row(index)
        local lit = person.key == big.found
        box:Paint(row, index, lit and "lit" or faded and "faded" or nil)
        if lit then
            foundAt = index
        end
        paintPerson(row, nr, person)
        here = here + (person.here and 1 or 0)
        if person.away >= BNR.BIG_AWAY_MARK then
            row.mark:ClearAllPoints()
            row.mark:SetPoint("LEFT", row, "LEFT", 32 + math.min(133, (row.cells.name:GetStringWidth() or 0)) + 5, 0)
            row.mark:Show()
        end
    end
    if #out > 0 then -- (so that nobody wonders where they went)
        index = index + 1
        local row = box:Row(index)
        box:Paint(row, index, "across")
        local names = table.concat(out, ", ", 1, math.min(#out, 6)) .. (#out > 6 and " +" .. (#out - 6) or "")
        row.wide:SetText(T("Not in the guild, not shown (%d): %s"):format(#out, names))
    end
    box:Finish(index)
    box.unroll:SetShown(here > 0)
    box.unroll.text:SetText(T("Show all %d"):format(here))
    if big.scrollToFound then
        big.scrollToFound = nil
        if foundAt then
            box:ScrollTo(foundAt)
        end
    end
end

local function paintMine(big)
    local mine = big.mine
    local me = BNR:me()
    local key = BNR:nameKey(me)
    local person, lines, all = BNR:bigPerson(big.key, key)
    local member = BNR:guildMember(me)
    mine.name:SetText(BNR:colorName(me, person and person.class or member and member.class))
    fitLine(mine.name, 172)
    mine.portrait:Look()
    Style:setRoleIcon(mine.role, person and person.role)
    mine.roleName:SetText(person and person.role and BNR.ROLE_NAMES[person.role] or "")
    mine.score:SetText(SCORE[person and person.after or 0])
    mine.came:SetText(("%d / %d"):format(person and person.came or 0, all))
    mine.got:SetText(tostring(person and person.got or 0))
    local left = person and BNR.pointsLeft(person.state)
    if not person then
        mine.hint:SetText("You haven't been in a raid yet.")
    elseif person.after == 1 then
        mine.hint:SetText("Finish 1 raid: back to +0 from the week after")
    elseif left then
        -- (user, 1 Jan) how far the streak is, first
        mine.hint:SetText(T(left == 1 and "Pity streak %d/4: 1 more raid without MS loot: -1" or "Pity streak %d/4: %d more raids without MS loot: -1"):format(4 - left, left))
    else
        mine.hint:SetText("-1 until you win a Mainspec item")
    end
    fitLine(mine.hint, 248)
    local box = mine.table
    for index, line in ipairs(lines) do
        local row = box:Row(index)
        box:Paint(row, index, line.week == big.week and "lit" or nil)
        local cells = row.cells
        cells.week:SetText(T("Week %d"):format(line.week))
        cells.day:SetText(dateText(line.time))
        cells.came:SetText(cameText(line.here))
        cells.kind:SetText(line.kind and T(KINDS[line.kind]) or "")
        cells.loot:SetText(lootText(line.items))
        cells.now:SetText(SCORE[line.now])
        cells.after:SetText(SCORE[line.after])
        row.items = line.items
    end
    box:Finish(#lines)
    box.empty:SetText(#lines == 0 and "No information yet" or "")
end

local function paintLoot(big, box)
    local list = BNR:bigLoot(big.key)
    local index, week, line_in_week = 0, nil, 0
    local many, open = {}, false
    for _, line in ipairs(list) do
        many[line.week] = (many[line.week] or 0) + 1
    end
    box.folds = box.folds or {} -- [a raid's day] = opened / folded by hand; else only the newest week is open (user, 30 Dec)
    for _, line in ipairs(list) do
        if line.week ~= week then -- (newest week first) a head for each week, its items below it
            week, line_in_week, index = line.week, 0, index + 1
            local head = box:Row(index)
            box:Paint(head, index)
            local fold = big.key .. line.time
            open = box.folds[fold]
            if open == nil then
                open = index == 1
            end
            local was = open
            box:Bar(head, open, T("Week %d"):format(week) .. "   |cffe6dccb" .. dateText(line.time) .. "|r",
                many[week] == 1 and T("1 item") or T("%d items"):format(many[week]), function()
                    box.folds[fold] = not was
                    paintLoot(big, box)
                end)
        end
        if open then
            index, line_in_week = index + 1, line_in_week + 1
            local row = box:Row(index)
            box:Paint(row, line_in_week)
            local cells = row.cells
            cells.nr:SetText("|cff909090" .. line_in_week .. "|r")
            cells.loot:SetText(itemText(line.item))
            cells.name:SetText(line.person and BNR:colorName(line.person.name, line.person.class) or DASH)
            cells.kind:SetText(KINDS[line.kind] and T(KINDS[line.kind]) or "")
            row.items = { line.item }
        end
    end
    box:Finish(index)
    box.empty:SetText(#list == 0 and "No information yet" or "")
end

-- "Load the information" in the empty week, the pen beside the rules for a loaded one: officers only
local function placeButtons(big, raids)
    local button, coming, may = big.loadButton, big.week > #raids, BNR:bigMayLoad()
    button:SetShown(big.view == "list" and may and coming)
    button:ClearAllPoints()
    button:SetPoint("TOP", big.board.none, "BOTTOM", 0, -42)
    button:SetFrameLevel(big.board.scroll:GetFrameLevel() + 6)
    big.editButton:SetShown(may and not coming)
    big.offLine:SetShown(BNR:isGuildMaster() and not BNR:bigIsOn())
end

StaticPopupDialogs.BNRRAID_BIG_ON = {
    stillValid = function()
        return BNR:isGuildMaster() and not BNR:bigIsOn()
    end,
    closeWhenInvalid = true,
    text = "Turn on?",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function() BNR:bigSwitch(true) end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- what was loaded and changed, newest first
local function logText(key)
    local list, lines = BNR:bigLog(key), {}
    local function winner(name, kind)
        local text = name ~= "" and name or T("Nobody took it")
        return name ~= "" and KINDS[kind] and text .. " (" .. T(KINDS[kind]) .. ")" or text
    end
    for index = 1, math.min(#list, 60) do
        local entry = list[index]
        lines[#lines + 1] = ("%s|cffffd040%s|r  |cffcbbfae%s|r  %s"):format(index > 1 and "\n" or "", entry.week and T("Week %d"):format(entry.week) or T("Removed week, %s"):format(dateText(entry.time)),
            date("%d/%m/%Y %H:%M", entry.t - BNR:clockShift()), entry.by)
        local came, gone = {}, {}
        for _, what in ipairs(entry) do
            local kind, a, b, c, d, e = strsplit(";", what)
            local item = "|cffc77dff" .. (a or "") .. "|r"
            if kind == "n" then
                lines[#lines + 1] = T("Loaded: %s people, %s items"):format(a or "?", b or "?")
            elseif kind == "r" then
                lines[#lines + 1] = "|cffff6a5a" .. T("The week was removed") .. "|r"
            elseif kind == "a" then
                came[#came + 1] = a
            elseif kind == "d" then
                gone[#gone + 1] = a
            elseif kind == "i" then
                lines[#lines + 1] = "+ " .. item .. ": " .. winner(b or "", c)
            elseif kind == "x" then
                lines[#lines + 1] = "- " .. item .. ": " .. winner(b or "")
            elseif kind == "w" then
                lines[#lines + 1] = item .. ": |cff909090" .. winner(d or "", e) .. "|r > " .. winner(b or "", c)
            elseif kind == "o" then
                lines[#lines + 1] = T("... and %s more"):format(a or "?")
            end
        end
        if #came > 0 then
            lines[#lines + 1] = T("Present: %s"):format(table.concat(came, ", "))
        end
        if #gone > 0 then
            lines[#lines + 1] = T("Not present: %s"):format(table.concat(gone, ", "))
        end
        if #entry == 0 then
            lines[#lines + 1] = "|cff909090" .. T("Loaded again, only small changes") .. "|r"
        end
    end
    return table.concat(lines, "\n")
end

function UI:refreshBig()
    local big = self.big
    if not big or not big:IsShown() then
        return
    end
    local filling = big.load and big.load.draft
    if filling and not (BNR:bigDraftKept(filling) and BNR:bigMayLoad()) then
        self:closeBigLoad() -- (loaded, dropped, test mode left)
        return
    end
    if big.load then
        big.load:SetShown(filling ~= nil)
    end
    for _, part in ipairs({ big.crest, big.turn, big.strip, big.leader, big.bars.rules, big.bars.loot, big.bars.log }) do
        part:SetShown(not filling)
    end
    if filling then
        for _, part in ipairs({ big.back, big.on, big.search, big.board, big.mine, big.loadButton, big.editButton, big.offLine, big.weekList, big.names }) do
            part:Hide()
        end
        big.covered = true
        if big.side then
            big.side:Close()
        end
        self:closeBigAll()
        big.leader.pick:Hide()
        self:paintBigLoad()
        return
    elseif big.covered then
        big.covered = nil
        big.turn:Stop() -- (its page comes back)
    end
    local raids = BNR:bigRaids(big.key)
    -- opened, or other raids than before (test mode): the newest one loaded
    if not big.week or big.week > #raids + 1 or big.seen ~= BNR.testMode then
        big.week, big.seen = math.max(1, #raids), BNR.testMode
    end
    local week = big.week
    big:Wear(THEMES[big.key] or PLAIN)
    big.strip:Go(week, raids)
    big.back:SetShown(week > 1)
    big.on:SetShown(week <= #raids)
    local view = big.view
    self:lightBigButtons()
    self:paintBigLeader()
    self:paintBigAll(raids)
    big.turn:Go(view) -- (shows the page too)
    big.search:SetShown(view == "list")
    placeButtons(big, raids)
    if view ~= "list" then
        big.names:Hide()
    end
    if view == "list" then
        paintBoard(big, raids)
    else
        paintMine(big)
    end
    local side = big.side
    if side and side:IsShown() then
        side.sub:SetText(BNR.BIG_LIST[1].title)
        for _, page in ipairs(SIDE_PAGES) do
            side.pages[page[1]]:SetShown(page[1] == side.page)
            if page[1] == side.page then
                side.title:SetText(T(page[2]))
            end
        end
        if side.page == "loot" then
            paintLoot(big, side.pages.loot)
        elseif side.page == "rules" then
            local rules = side.pages.rules
            rules.text:SetText(RULES)
            local gm = BNR:isGuildMaster()
            rules.switch:SetShown(gm)
            rules.switch:SetChecked(BNR:bigIsOn())
            rules.scroll:SetPoint("BOTTOMRIGHT", -30, gm and 38 or 10)
            rules.scroll:SetContentHeight((rules.text:GetStringHeight() or 0) + 4)
        else
            local log = side.pages.log
            local text = logText(big.key)
            log.text:SetText(text)
            log.empty:SetShown(text == "")
            log.scroll:SetContentHeight((log.text:GetStringHeight() or 0) + 4)
        end
    end
end

-- for the window of an officer (UI_PointsLoad.lua)
UI.bigKit = { TABLE_W = TABLE_W, HEAD_H = HEAD_H, DASH = DASH, BOARD = BOARD, BOARD_BLOCKS = BOARD_BLOCKS, fitLine = fitLine,
    unrollButton = unrollButton, paintPerson = paintPerson, plate = plate, backdrop = backdrop, flatButton = flatButton, newTable = newTable, newMedallion = newMedallion, newPlaque = newPlaque,
    bossLook = bossLook, itemText = itemText, dateText = dateText }

---------------------------------------------------------------------------
-- The two tabs on the top edge (user, 1 Jan: gold when picked, else grey; before, they hung under the window)
---------------------------------------------------------------------------
function UI:buildMainTabs(frame)
    if not BNR.BIG_RAIDS then
        return
    end
    local function tab(label, name, x)
        local button = CreateFrame("Button", nil, frame)
        button:SetSize(122, 28)
        local function picture(layer)
            local region = button:CreateTexture(nil, layer)
            region:SetTexture(BNR.MEDIA .. "BigTab") -- (gold above, grey below; its foot goes behind the window's edge)
            region:SetSize(128, 32)
            region:SetPoint("TOP", 0, 3)
            return region
        end
        button.picture, button.glow = picture("BACKGROUND"), picture("HIGHLIGHT")
        button.glow:SetBlendMode("ADD")
        button.glow:SetAlpha(0.3)
        button.text = BNR:newText(button, "GameFontNormal")
        button.text:SetPoint("CENTER", 0, -1)
        button.text:SetText(label)
        button:SetScript("OnClick", function() UI:showMainTab(name) end)
        function button:SetLit(lit)
            self.lit = lit and true or false
            for _, region in ipairs({ self.picture, self.glow }) do
                region:SetTexCoord(0, 1, lit and 0 or 0.5, lit and 0.5 or 1)
            end
            self.text:SetTextColor(lit and 1 or 0.6, lit and 0.82 or 0.59, lit and 0 or 0.57)
            self:ClearAllPoints()
            self:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", x, lit and -2 or -5) -- (the picked one stands a little higher)
        end
        frame.mainTabs[name] = button
    end
    frame.mainTabs = {}
    tab("Raid Calendar", "calendar", 14)
    tab("Big Raids", "big", 140)
    self:showMainTab("calendar")
end

function UI:showMainTab(name)
    local frame = self.main
    if not frame or not frame.mainTabs then
        return
    end
    local changed = frame.mainTab ~= name
    frame.mainTab = name
    if name == "big" and not self.big then
        self:buildBig(frame)
    end
    for key, button in pairs(frame.mainTabs) do
        button:SetLit(key == name)
    end
    frame.body:SetShown(name ~= "big")
    if self.big then
        self.big:SetShown(name == "big")
    end
    if name == "big" then
        if changed then
            BNR:bigOpened()
            self.big.view, self.big.week, self.big.found = "list", nil, nil
            self.big.search:SetText("")
            -- (they belong to the raid page)
            for _, window in ipairs({ "loot", "lootLog", "gear" }) do
                if self[window] and self[window].Close then
                    self[window]:Close()
                end
            end
        end
        self:refreshBig()
    end
end

-- both tabs go when "Big Raids" isn't there for me
function UI:refreshMainTabs()
    local frame = self.main
    if not frame or not frame.mainTabs then
        return
    end
    local shown = BNR:bigShown()
    for _, button in pairs(frame.mainTabs) do
        button:SetShown(shown)
    end
    if frame.SetClampRectInsets then
        frame:SetClampRectInsets(0, 0, shown and 27 or 0, 0) -- (the tabs stay on the screen too)
    end
    if not shown and frame.mainTab == "big" then
        self:showMainTab("calendar")
    end
end

BNR:onRefresh(function()
    UI:refreshMainTabs()
    UI:refreshBig()
end)
