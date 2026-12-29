local _, BNR = ...

-- Gear window: one member's equipped items laid out like the game's character sheet
-- (left column, right column, weapons at the bottom), with item level and enchant marks on each icon.

local Style = BNR.Style
local UI = BNR.UI

local WIDTH, HEIGHT = 440, 630
local ICON = 34
local STEP = 38
local TEXT_W = 128
local TOP = -148 -- first row of items (the tabs Gear / Spec 1 / Spec 2 sit above)
local TABS_Y = -110

local function T(text)
    return BNR.T(text)
end

local function ago(t)
    local diff = math.max(0, BNR:now() - (t or 0))
    if diff < 3600 then
        return T("%d min ago"):format(math.max(1, math.floor(diff / 60)))
    elseif diff < 86400 then
        return T("%d h ago"):format(math.floor(diff / 3600))
    end
    return T("%d day(s) ago"):format(math.floor(diff / 86400))
end

-- the character sheet's order
local LEFT = { { 1, "Head", "HeadSlot" }, { 2, "Neck", "NeckSlot" }, { 3, "Shoulder", "ShoulderSlot" },
    { 15, "Back", "BackSlot" }, { 5, "Chest", "ChestSlot" }, { 4, "Shirt", "ShirtSlot" },
    { 19, "Tabard", "TabardSlot" }, { 9, "Wrist", "WristSlot" } }
local RIGHT = { { 10, "Hands", "HandsSlot" }, { 6, "Waist", "WaistSlot" }, { 7, "Legs", "LegsSlot" },
    { 8, "Feet", "FeetSlot" }, { 11, "Finger", "Finger0Slot" }, { 12, "Finger", "Finger1Slot" },
    { 13, "Trinket", "Trinket0Slot" }, { 14, "Trinket", "Trinket1Slot" } }
local BOTTOM = { { 16, "Main Hand", "MainHandSlot" }, { 17, "Off Hand", "SecondaryHandSlot" }, { 18, "Ranged", "RangedSlot" } }

local ENCHANTABLE = { [15] = true, [5] = true, [9] = true, [10] = true, [8] = true, [16] = true }

local function emptyTexture(slotName)
    if GetInventorySlotInfo then
        local ok, _, texture = pcall(GetInventorySlotInfo, slotName)
        if ok and texture then
            return texture
        end
    end
    return "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
end

-- side: "LEFT" (text on the right of the icon), "RIGHT" (text on the left), "BOTTOM" (text under it)
local function newSlot(parent, info, side)
    local slot = CreateFrame("Button", nil, parent)
    slot:SetSize(ICON, ICON)
    slot.id, slot.label, slot.empty = info[1], info[2], emptyTexture(info[3])
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetAllPoints()
    slot.bg = slot:CreateTexture(nil, "BACKGROUND")
    slot.bg:SetPoint("TOPLEFT", -2, 2)
    slot.bg:SetPoint("BOTTOMRIGHT", 2, -2)
    slot.bg:SetColorTexture(0, 0, 0, 0.8)
    -- quality colored edge: four thin lines
    slot.edges = {}
    local top = slot:CreateTexture(nil, "OVERLAY", nil, 2)
    top:SetPoint("TOPLEFT", -2, 2)
    top:SetPoint("TOPRIGHT", 2, 2)
    top:SetHeight(2)
    local bottom = slot:CreateTexture(nil, "OVERLAY", nil, 2)
    bottom:SetPoint("BOTTOMLEFT", -2, -2)
    bottom:SetPoint("BOTTOMRIGHT", 2, -2)
    bottom:SetHeight(2)
    local left = slot:CreateTexture(nil, "OVERLAY", nil, 2)
    left:SetPoint("TOPLEFT", -2, 2)
    left:SetPoint("BOTTOMLEFT", -2, -2)
    left:SetWidth(2)
    local right = slot:CreateTexture(nil, "OVERLAY", nil, 2)
    right:SetPoint("TOPRIGHT", 2, 2)
    right:SetPoint("BOTTOMRIGHT", 2, -2)
    right:SetWidth(2)
    for _, line in ipairs({ top, bottom, left, right }) do
        line:SetColorTexture(1, 1, 1, 1)
        table.insert(slot.edges, line)
    end
    slot.level = slot:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    slot.level:SetPoint("BOTTOMRIGHT", -2, 2)
    slot.mark = slot:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    slot.mark:SetPoint("TOPLEFT", 2, -2)

    slot.name = BNR:newText(parent, "GameFontHighlightSmall")
    slot.name:SetWidth(TEXT_W)
    slot.name:SetWordWrap(true)
    slot.note = BNR:newText(parent, "GameFontDisableSmall")
    slot.note:SetWidth(TEXT_W)
    if side == "LEFT" then
        slot.name:SetPoint("TOPLEFT", slot, "TOPRIGHT", 8, -2)
        slot.name:SetJustifyH("LEFT")
        slot.note:SetPoint("TOPLEFT", slot.name, "BOTTOMLEFT", 0, -2)
        slot.note:SetJustifyH("LEFT")
    elseif side == "RIGHT" then
        slot.name:SetPoint("TOPRIGHT", slot, "TOPLEFT", -8, -2)
        slot.name:SetJustifyH("RIGHT")
        slot.note:SetPoint("TOPRIGHT", slot.name, "BOTTOMRIGHT", 0, -2)
        slot.note:SetJustifyH("RIGHT")
    else
        slot.name:SetPoint("TOP", slot, "BOTTOM", 0, -4)
        slot.name:SetJustifyH("CENTER")
        slot.note:SetPoint("TOP", slot.name, "BOTTOM", 0, -2)
        slot.note:SetJustifyH("CENTER")
    end
    slot.name:SetMaxLines(2)

    slot:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.itemString then
            pcall(GameTooltip.SetHyperlink, GameTooltip, self.itemString)
        else
            GameTooltip:AddLine(BNR.T(self.label), 1, 0.82, 0)
        end
        GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    slot:SetScript("OnClick", function(self)
        if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            ChatEdit_InsertLink(self.link)
        end
    end)
    return slot
end

local function paintSlot(slot, packed)
    local _, enchant, _, itemString = BNR:unpackItem(packed)
    slot.itemString, slot.link = itemString, nil
    if not itemString then
        slot.icon:SetTexture(slot.empty)
        slot.icon:SetTexCoord(0, 1, 0, 1)
        slot.icon:SetDesaturated(false)
        for _, line in ipairs(slot.edges) do line:Hide() end
        slot.level:SetText("")
        slot.mark:SetText("")
        slot.name:SetText("|cff707070" .. T(slot.label) .. "|r")
        slot.note:SetText("")
        return
    end
    local name, link, quality, itemLevel = BNR.getItemInfo(itemString)
    slot.link = link
    Style:setIcon(slot.icon, Style:itemIcon(tonumber(itemString:match("item:(%d+)"))))
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
    for _, line in ipairs(slot.edges) do
        line:SetShown(quality ~= nil and quality >= 2)
        if color then line:SetVertexColor(color.r or 1, color.g or 1, color.b or 1, 1) end
    end
    local level = itemLevel and BNR:effectiveItemLevel(itemString, itemLevel)
    slot.level:SetText(level or "")
    slot.name:SetText(name and ((color and color.hex or "|cffffffff") .. name .. "|r") or ("|cff909090" .. T("Loading...") .. "|r"))
    local enchantable = ENCHANTABLE[slot.id]
    if slot.id == 17 and select(9, BNR.getItemInfo(itemString)) == "INVTYPE_SHIELD" then
        enchantable = true
    end
    if enchantable then
        local has = enchant and enchant > 0
        slot.mark:SetText(has and "|cff40ff40E|r" or "|cffff4040!|r")
        slot.note:SetText(has and ("|cff40c040" .. T("Enchanted") .. "|r") or ("|cffff6060" .. T("No enchant") .. "|r"))
    else
        slot.mark:SetText("")
        slot.note:SetText("")
    end
end

-- its own window, next to the raid planner; one for everybody (looking at someone else replaces it)
function UI:buildGearWindow()
    if self.gear then
        return self.gear
    end
    local frame = Style:window("BNRRaidGearFrame", "Gear", WIDTH, HEIGHT, BNR.EMBLEM)
    self.gear = frame
    local body = frame.body

    -- who: centered at the top
    frame.classIcon = body:CreateTexture(nil, "ARTWORK")
    frame.classIcon:SetSize(30, 30)
    frame.classIcon:SetPoint("TOPLEFT", 96, -30)
    frame.who = BNR:newText(body, "GameFontNormalLarge")
    frame.who:SetPoint("TOPLEFT", frame.classIcon, "TOPRIGHT", 10, 0)
    frame.who:SetJustifyH("LEFT")
    frame.sub = BNR:newText(body, "GameFontHighlightSmall")
    frame.sub:SetPoint("TOPLEFT", frame.who, "BOTTOMLEFT", 0, -3)
    frame.sub:SetJustifyH("LEFT")
    frame.score = BNR:newText(body, "GameFontHighlight")
    frame.score:SetPoint("TOPLEFT", frame.classIcon, "BOTTOMLEFT", 0, -6)
    frame.score:SetJustifyH("LEFT")
    frame.enchants = BNR:newText(body, "GameFontHighlightSmall")
    frame.enchants:SetPoint("TOPLEFT", frame.score, "BOTTOMLEFT", 0, -4)
    frame.enchants:SetPoint("RIGHT", body, "RIGHT", -20, 0)
    frame.enchants:SetJustifyH("LEFT")

    local panel = Style:inset(body)
    panel:SetPoint("TOPLEFT", 12, TOP + 10)
    panel:SetPoint("BOTTOMRIGHT", -12, 34)
    local mark = Style:watermark(panel, 150, 0.08)
    mark:SetPoint("CENTER", 0, 40)

    -- tabs: Gear | Primary | Secondary (the two specs)
    frame.tab = 1
    frame.tabs = {}
    local tabW = (WIDTH - 24 - 2 * 4) / 3
    for index, label in ipairs({ "Gear", "Primary", "Secondary" }) do -- as the game's talent window calls them
        local tab = CreateFrame("Button", nil, body, BackdropTemplateMixin and "BackdropTemplate" or nil)
        tab:SetSize(tabW, 24)
        tab:SetPoint("TOPLEFT", 12 + (index - 1) * (tabW + 4), TABS_Y)
        if tab.SetBackdrop then
            tab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                              insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        end
        tab.text = BNR:newText(tab, "GameFontNormal")
        tab.text:SetPoint("CENTER")
        tab.label = label
        tab:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        tab:SetScript("OnClick", function()
            frame.tab = index
            UI:refreshGear()
        end)
        frame.tabs[index] = tab
    end

    -- the items
    frame.gearPage = CreateFrame("Frame", nil, body)
    frame.gearPage:SetAllPoints(body)
    -- the talents: three trees side by side
    frame.talentPage = CreateFrame("Frame", nil, body)
    frame.talentPage:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
    frame.talentPage:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 4)
    frame.talentPage:Hide()
    UI.buildTalentPage(frame.talentPage)

    frame.slots = {}
    for index, info in ipairs(LEFT) do
        local slot = newSlot(frame.gearPage, info, "LEFT")
        slot:SetPoint("TOPLEFT", 20, TOP - (index - 1) * STEP)
        table.insert(frame.slots, slot)
    end
    for index, info in ipairs(RIGHT) do
        local slot = newSlot(frame.gearPage, info, "RIGHT")
        slot:SetPoint("TOPRIGHT", -20, TOP - (index - 1) * STEP)
        table.insert(frame.slots, slot)
    end
    for index, info in ipairs(BOTTOM) do
        local slot = newSlot(frame.gearPage, info, "BOTTOM")
        slot:SetPoint("TOP", body, "TOP", (index - 2) * 108, TOP - 8 * STEP - 6)
        slot.name:SetWidth(104)
        slot.note:SetWidth(104)
        table.insert(frame.slots, slot)
    end

    frame.updated = BNR:newText(body, "GameFontDisableSmall")
    frame.updated:SetPoint("BOTTOMLEFT", 14, 14)

    -- one line: when the gear was updated, and whether their BNR RTR answers ("busy in combat" or "no addon")
    frame.updated:SetPoint("RIGHT", body, "RIGHT", -14, 0)
    frame.updated:SetJustifyH("LEFT")
    frame.updated:SetWordWrap(false)
    -- no answer yet: ask again by itself every 30 seconds, a few times, while they are online
    C_Timer.NewTicker(30, function()
        if not frame:IsShown() or not (frame.waiting or frame.talentsWaiting) or BNR.testMode then
            return
        end
        if frame.tries >= 4 then
            frame.waiting, frame.talentsWaiting = false, false
            UI:refreshGear()
            return
        end
        if BNR:isOnline(frame.name) then
            frame.tries = frame.tries + 1
            if frame.waiting then
                BNR:send("GREQ", frame.name)
            end
            if frame.talentsWaiting then
                BNR:send("TREQ", frame.name)
            end
            BNR:send("PING", frame.name)
        end
    end)
    return frame
end

function UI:showGearWindow(entry)
    local name = entry and entry.name
    if not name then
        return
    end
    local frame = self:buildGearWindow()
    if self.loot and self.loot:IsShown() then
        self.loot:Close() -- (the same place: one of them)
    end
    if self.lootLog and self.lootLog:IsShown() then
        self.lootLog:Close()
    end
    if not frame.placed and self.main and self.main:IsShown() and self.main:GetRight() then
        -- first time: right of the raid planner, so it covers nothing
        frame.placed = true
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", self.main, "TOPRIGHT", 6, 0)
    end
    frame:Open()
    frame.name = name
    frame.entry = entry
    local key = BNR:nameKey(name)
    frame.waiting = false
    frame.talentsWaiting = false
    frame.tries = 0
    if key == BNR:nameKey(BNR:me()) then
        BNR:updateMyGear(false)
        BNR:checkMyTalents(false)
    elseif not BNR.testMode then
        local gear = BNR.db.gear[key or ""]
        -- ask when we have nothing, or what we have is older than an hour (and keep asking a little while)
        if not gear or BNR:now() - (gear.t or 0) > 3600 then
            BNR:send("GREQ", name)
            frame.waiting, frame.tries, frame.askedFrom = true, 0, gear and gear.t or 0
        end
        -- talents: ask when we have none, or they are older than an hour
        local talents = BNR:talentStore()[key or ""]
        local newest = talents and math.max(talents[1] and talents[1].t or 0, talents[2] and talents[2].t or 0) or 0
        frame.talentsWaiting = false
        if BNR:now() - newest > 3600 then
            BNR:send("TREQ", name)
            frame.talentsWaiting, frame.talentsFrom = true, newest
        end
        -- online and not heard from lately: is their addon there?
        if BNR:isOnline(name) and BNR:now() - (BNR:addonLastSeen(name) or 0) > 120 then
            BNR:send("PING", name)
        end
    end
    self:refreshGear()
end

function UI:refreshGear()
    local frame = self.gear
    if not frame or not frame:IsShown() or not frame.name then
        return
    end
    local entry = frame.entry or {}
    local key = BNR:nameKey(frame.name)
    local gear = (BNR.testMode and BNR.testGear and BNR.testGear[key or ""]) or BNR.db.gear[key or ""]
    frame.title:SetText(T("Gear: %s"):format(frame.name))
    Style:setClassIcon(frame.classIcon, entry.class)
    frame.who:SetText(BNR:colorName(frame.name, entry.class))
    frame.sub:SetText(("%s%s   %s"):format(BNR.ROLE_NAMES[entry.role or "DAMAGER"] or "",
        entry.spec and (" - " .. entry.spec) or "", entry.status and BNR:stateText(BNR:stateOf(BNR:getEvent(UI.selected), entry)) or ""))

    -- the numbers the member's own addon worked out from their real items (same as Gearscore_Forever)
    local ilvl, gs
    if gear and not BNR.testMode then
        ilvl, gs = gear.ilvl, gear.gs
    else
        ilvl, gs = entry.ilvl, entry.gs
    end
    frame.score:SetText(("%s |cffffffff%d|r      GearScore %s"):format(T("Average iLvl"), ilvl or 0, BNR:gsText(gs)))
    local items = gear and gear.items or {}
    local noEnchant = BNR:missingEnchants(items)
    if not gear then
        frame.enchants:SetText("")
    elseif #noEnchant == 0 then
        frame.enchants:SetText("|cff40ff40" .. T("All enchants in place") .. "|r")
    else
        local names = {}
        for _, slotName in ipairs(noEnchant) do
            table.insert(names, T(slotName))
        end
        frame.enchants:SetText("|cffff8040" .. T("No enchant:") .. "|r " .. table.concat(names, ", "))
    end

    for _, slot in ipairs(frame.slots) do
        paintSlot(slot, items[slot.id])
    end

    -- tabs, and the page of the tab
    local talents = BNR:talentStore()[key or ""]
    if frame.talentsWaiting and talents then
        local newest = math.max(talents[1] and talents[1].t or 0, talents[2] and talents[2].t or 0)
        if newest ~= (frame.talentsFrom or 0) then
            frame.talentsWaiting = false -- newer talents came in
        end
    end
    for index, tab in ipairs(frame.tabs) do
        local text = T(tab.label)
        if index > 1 and talents and talents.active == index - 1 then
            text = text .. " |cff40ff40" .. T("(in use)") .. "|r"
        end
        tab.text:SetText(text)
        if UI.setTabLook then
            UI.setTabLook(tab, frame.tab == index)
        end
    end
    frame.gearPage:SetShown(frame.tab == 1)
    frame.talentPage:SetShown(frame.tab > 1)
    if frame.tab > 1 then
        UI.paintTalentPage(frame.talentPage, talents and talents[frame.tab - 1], entry.class or (talents and talents[frame.tab - 1] and talents[frame.tab - 1].class),
            talents and talents.active == frame.tab - 1)
    end
    if frame.waiting and gear and (gear.t or 0) ~= frame.askedFrom then
        frame.waiting = false -- the newer gear came in
    end
    local text = gear and T("Updated %s"):format(ago(gear.t)) or T("No gear yet.")
    if frame.tab > 1 then
        local spec = talents and talents[frame.tab - 1]
        text = spec and spec.t and T("Updated %s"):format(ago(spec.t)) or T("No talents yet.")
        if frame.talentsWaiting and not spec then
            text = text .. "  |cffb0b0b0" .. T("(asking...)") .. "|r"
        end
    elseif frame.waiting then
        text = text .. "  |cffb0b0b0" .. T("(asking for newer gear...)") .. "|r"
    end
    -- their addon: heard just now / when last / never
    if not BNR.testMode and not BNR:sameName(frame.name, BNR:me()) then
        local seen = BNR:addonLastSeen(frame.name)
        local status
        if not seen then
            status = "|cffff9933" .. T("BNR RTR: never seen (maybe not installed)") .. "|r"
        elseif BNR:now() - seen < 180 then
            status = "|cff40ff40" .. T("BNR RTR: working") .. "|r"
        else
            status = T("BNR RTR: last heard %s"):format(ago(seen))
                .. (BNR:isOnline(frame.name) and (" |cffb0b0b0" .. T("(combat / instance?)") .. "|r") or "")
        end
        text = text .. "   |cff606060-|r   " .. status
    end
    frame.updated:SetText(text)
end

BNR:onRefresh(function()
    UI:refreshGear()
end)

-- item names arrive a moment after we ask for them
BNR:on("GET_ITEM_INFO_RECEIVED", function()
    if UI.gear and UI.gear:IsShown() and not UI.gearPending then
        UI.gearPending = true
        C_Timer.After(0.3, function()
            UI.gearPending = false
            UI:refreshGear()
            BNR:updateMyGear(false)
        end)
    end
end)

---------------------------------------------------------------------------
-- Talent page: "Affliction 31 / Demonology 20 / Destruction 0", then the three trees
---------------------------------------------------------------------------
local TREE_W = 130

function UI.buildTalentPage(page)
    page.summary = BNR:newText(page, "GameFontHighlight")
    page.summary:SetPoint("TOP", 0, -6)
    page.empty = BNR:newText(page, "GameFontDisable")
    page.empty:SetPoint("CENTER", 0, 20)
    page.empty:SetWidth(360)
    page.trees = {}
    for tree = 1, 3 do
        local column = CreateFrame("Frame", nil, page)
        column:SetSize(TREE_W, 400)
        column:SetPoint("TOPLEFT", 2 + (tree - 1) * (TREE_W + 2), -30)
        column.title = BNR:newText(column, "GameFontNormal")
        column.title:SetPoint("TOP", 0, 0)
        column.icons = {}
        page.trees[tree] = column
    end
end

local function talentIcon(column)
    local icon = CreateFrame("Button", nil, column)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    icon.border = icon:CreateTexture(nil, "BACKGROUND")
    icon.border:SetPoint("TOPLEFT", -2, 2)
    icon.border:SetPoint("BOTTOMRIGHT", 2, -2)
    icon.rank = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    icon.rank:SetPoint("BOTTOMRIGHT", 3, -3)
    icon:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.spell and not pcall(GameTooltip.SetSpellByID, GameTooltip, self.spell) then
            GameTooltip:AddLine(self.name or "?", 1, 1, 1)
        elseif not self.spell then
            GameTooltip:AddLine(self.name or "?", 1, 1, 1)
        end
        GameTooltip:AddLine(BNR.T("Rank %d/%d"):format(self.points or 0, self.max or 0), 1, 0.82, 0)
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return icon
end

function UI.paintTalentPage(page, spec, class, inUse)
    local nodes = spec and BNR:specNodes(spec) or {}
    local names = BNR.TREE_NAMES[class or ""] or { "1", "2", "3" }
    if #nodes == 0 then
        page.summary:SetText("")
        page.empty:SetText(T("No talents of this spec yet.") .. "\n\n|cff909090"
            .. T("Their BNR RTR sends a spec's talents when that spec is in use: switching to it once is enough.") .. "|r")
        for _, column in ipairs(page.trees) do
            column:Hide()
        end
        return
    end
    page.empty:SetText("")
    local points = spec.points or BNR.Talents.points(nodes)
    -- "Affliction  31 / 20 / 0   (in use)" (the trees' names are on the columns below)
    page.summary:SetText(("%s  |cffffffff%d / %d / %d|r%s"):format(T(BNR:mainTree(points, class) or ""),
        points[1] or 0, points[2] or 0, points[3] or 0, inUse and ("   |cff40ff40" .. T("(in use)") .. "|r") or ""))
    -- grid size: as many rows / columns as the biggest tree, icons as big as they fit
    local rows, cols = 1, 1
    for _, node in ipairs(nodes) do
        rows = math.max(rows, node.row + 1)
        cols = math.max(cols, node.col + 1)
    end
    local height = page:GetHeight() > 0 and page:GetHeight() or 440
    local size = math.floor(math.min((TREE_W - 4) / cols, (height - 56) / rows))
    local icon = math.max(16, math.min(30, size - 6))
    local stepX = (TREE_W - 4) / cols
    for tree, column in ipairs(page.trees) do
        column:Show()
        column.title:SetText(("%s (%d)"):format(T(names[tree]), points[tree] or 0))
        column.title:SetTextColor((points[tree] or 0) > 0 and 1 or 0.6, (points[tree] or 0) > 0 and 0.82 or 0.6, (points[tree] or 0) > 0 and 0 or 0.6)
        local used = 0
        for _, node in ipairs(nodes) do
            if node.tree == tree then
                used = used + 1
                local button = column.icons[used] or talentIcon(column)
                column.icons[used] = button
                button:SetSize(icon, icon)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", 2 + node.col * stepX + (stepX - icon) / 2, -22 - node.row * size)
                button.spell, button.points, button.max, button.name = node.spell, node.rank, node.max, node.name
                local texture = node.icon
                if not texture and node.spell then
                    texture = (C_Spell and C_Spell.GetSpellTexture and select(2, pcall(C_Spell.GetSpellTexture, node.spell)))
                        or (GetSpellTexture and select(2, pcall(GetSpellTexture, node.spell)))
                end
                button.texture:SetTexture(texture or 134400)
                button.texture:SetDesaturated(node.rank == 0)
                button.texture:SetAlpha(node.rank == 0 and 0.55 or 1)
                if node.rank >= node.max then
                    button.border:SetColorTexture(1, 0.82, 0, 1) -- full: gold
                elseif node.rank > 0 then
                    button.border:SetColorTexture(0.25, 1, 0.25, 1) -- some points: green
                else
                    button.border:SetColorTexture(0.3, 0.3, 0.3, 1)
                end
                button.rank:SetText(node.rank > 0 and (node.rank .. "/" .. node.max) or "")
                button.rank:SetTextColor(node.rank >= node.max and 1 or 0.4, node.rank >= node.max and 0.82 or 1, node.rank >= node.max and 0 or 0.4)
                button:Show()
            end
        end
        for index = used + 1, #column.icons do
            column.icons[index]:Hide()
        end
    end
end
