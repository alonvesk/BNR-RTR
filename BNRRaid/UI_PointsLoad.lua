local _, BNR = ...

-- (user, 30 Dec: SPEC-TAB-DIEM-ONYXIA.md section 2) The window where an officer goes over a raid before it counts: what
-- dropped, who won it and how, who was there. It lies over the whole page of the tab "Big Raids". Data: PointsLoad.lua.
-- Closing it (also a fight, which closes the main window) keeps everything that was picked.

local Style = BNR.Style
local UI = BNR.UI
local kit = UI.bigKit -- (the looks of the tab, UI_Points.lua)

local function T(text)
    return BNR.T(text)
end

local TOP, BAR_H, GAP = -10, 78, 8
local LOOT_ROWS, PEOPLE_ROWS, PEOPLE_H, ACROSS = 7, 10, 20, 4
local KIND_LIST = { { "MS", "Mainspec" }, { "OS", "Offspec" }, { "SOLO", "Solo" } }

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------
-- a line to type in, with offers below it. offers(text) -> { { name, ... } }, take(what): one of them or the text
local function newEntry(load, parent, width, hint, offers, take, show)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 18)
    box:SetAutoFocus(false)
    if _G.BNRRP_GameFontHighlightSmall then
        box:SetFontObject("BNRRP_GameFontHighlightSmall")
    end
    BNR:keepReadable(box, true)
    box.hint = BNR:newText(box, "GameFontDisableSmall")
    box.hint:SetPoint("LEFT", 4, 0)
    box.hint:SetText(hint)
    local drop = kit.plate(load)
    kit.backdrop(drop, 0.05, 0.04, 0.06, 1)
    drop:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, 0)
    drop:SetFrameLevel((load:GetFrameLevel() or 1) + 40)
    drop:EnableMouse(true)
    drop:Hide()
    drop.rows = {}
    box.drop = drop
    local function done(what)
        drop:Hide()
        box:SetText("")
        take(what)
        UI:refreshBig()
    end
    function box:Offer()
        local text = strtrim(self:GetText() or "")
        local list = text ~= "" and not text:find("[,;|]") and offers(text) or {}
        if text ~= "" then
            list[#list + 1] = { typed = text }
        end
        for index, one in ipairs(list) do
            local row = drop.rows[index]
            if not row then
                row = CreateFrame("Button", nil, drop)
                row:SetSize(232, 19)
                row:SetPoint("TOPLEFT", 4, -4 - (index - 1) * 19)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                row.text = BNR:newText(row, "GameFontHighlightSmall")
                row.text:SetPoint("LEFT", 6, 0)
                row.text:SetWidth(222)
                row.text:SetJustifyH("LEFT")
                row.text:SetWordWrap(false)
                row:SetScript("OnClick", function(me) done(me.what) end)
                drop.rows[index] = row
            end
            row.what = one.typed or one
            row.text:SetText(one.typed and T("Add \"%s\""):format(BNR.cutBytes(one.typed, 60)) or show(one))
            row:Show()
        end
        for index = #list + 1, #drop.rows do
            drop.rows[index]:Hide()
        end
        drop:SetSize(240, #list * 19 + 8)
        drop:SetShown(#list > 0)
    end
    box:HookScript("OnTextChanged", function(me, typed)
        me.hint:SetShown((me:GetText() or "") == "")
        if typed then
            me:Offer()
        end
    end)
    box:SetScript("OnEnterPressed", function(me)
        me:Offer()
        if drop:IsShown() then
            done(drop.rows[1].what)
        else
            me:ClearFocus()
        end
    end)
    box:SetScript("OnEscapePressed", function(me)
        me:SetText("")
        drop:Hide()
        me:ClearFocus()
    end)
    box.Take = done
    return box
end

-- who won it: everybody who is ticked, side by side
local function buildPick(load)
    local shield = CreateFrame("Button", nil, load) -- (a click beside it closes it)
    shield:SetAllPoints()
    shield:SetFrameLevel((load:GetFrameLevel() or 1) + 44)
    shield:Hide()
    local pick = kit.plate(shield)
    kit.backdrop(pick, 0.05, 0.04, 0.06, 1)
    pick:SetFrameLevel((load:GetFrameLevel() or 1) + 46)
    pick:EnableMouse(true)
    shield:SetScript("OnClick", function() shield:Hide() end)
    pick.cells = {}
    local function cell(index)
        local button = pick.cells[index]
        if not button then
            button = CreateFrame("Button", nil, pick)
            button:SetSize(index == 0 and 260 or 134, 18)
            button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            button.text = BNR:newText(button, "GameFontHighlightSmall")
            button.text:SetPoint("LEFT", 6, 0)
            button.text:SetWidth(index == 0 and 250 or 124)
            button.text:SetJustifyH("LEFT")
            button.text:SetWordWrap(false)
            button:SetScript("OnClick", function(me)
                shield:Hide()
                BNR:bigSetWinner(load.draft, pick.item, me.id)
                UI:refreshBig()
            end)
            pick.cells[index] = button
        end
        button:ClearAllPoints()
        button:Show()
        return button
    end
    function shield:Open(owner, item)
        pick.item = item
        local list = {}
        for id, person in pairs(load.draft.people) do
            if person.here or id == item.who then
                list[#list + 1] = { id = id, name = person.name, class = person.class }
            end
        end
        table.sort(list, function(a, b) return a.name < b.name end)
        local none = cell(0)
        none:SetPoint("TOPLEFT", 6, -6)
        none.text:SetText("|cffff9c40" .. T("Nobody took it") .. "|r")
        local lines = math.max(PEOPLE_ROWS, math.ceil(#list / ACROSS))
        for index, person in ipairs(list) do -- (down the first column, then the next)
            local button = cell(index)
            button.id = person.id
            button:SetPoint("TOPLEFT", 6 + math.floor((index - 1) / lines) * 136, -26 - (index - 1) % lines * 18)
            button.text:SetText(BNR:colorName(person.name, person.class))
        end
        for index = #list + 1, #pick.cells do
            pick.cells[index]:Hide()
        end
        pick:SetSize(ACROSS * 136 + 10, 32 + lines * 18)
        pick:ClearAllPoints()
        pick:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", -4, 0)
        self:Show()
    end
    shield.pick = pick
    return shield
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function number(bar, x, label)
    local value = BNR:newText(bar, "GameFontHighlightLarge")
    value:SetPoint("CENTER", bar, "LEFT", x, 8)
    local under = BNR:newText(bar, "GameFontHighlightSmall")
    under:SetPoint("CENTER", bar, "LEFT", x, -13)
    under:SetTextColor(0.68, 0.62, 0.56)
    under:SetText(label)
    return value
end

-- the raid as text: copy it, or paste another one over it (user, 30 Dec)
local function buildPaper(load)
    local paper = kit.plate(load)
    paper:SetSize(560, 380)
    paper:SetPoint("CENTER", load, "TOPLEFT", 416, -290)
    paper:SetFrameLevel((load:GetFrameLevel() or 1) + 60)
    paper:EnableMouse(true)
    kit.backdrop(paper, 0.05, 0.04, 0.06, 1)
    paper:Hide()
    local title = BNR:newText(paper, "BoldHead")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Copy / paste")
    local hint = BNR:newText(paper, "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 16, -34)
    hint:SetWidth(528)
    hint:SetJustifyH("LEFT")
    hint:SetText("Ctrl+C copies this raid. Or paste another one here with Ctrl+V and click \"Fill in\": you can still check everything before loading.")
    local ground = kit.plate(paper)
    kit.backdrop(ground, 0, 0, 0, 0.7)
    ground:SetPoint("TOPLEFT", 14, -66)
    ground:SetPoint("BOTTOMRIGHT", -14, 66)
    local scroll, content = Style:scrollList(ground, 490)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local box = CreateFrame("EditBox", nil, content)
    box:SetPoint("TOPLEFT")
    box:SetWidth(490)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject("BNRRP_ChatFontNormal")
    box:SetScript("OnEscapePressed", function() paper:Hide() end)
    box:SetScript("OnTextChanged", function(me)
        scroll:SetContentHeight((me:GetHeight() or 0) + 8)
    end)
    ground:EnableMouse(true)
    ground:SetScript("OnMouseDown", function() box:SetFocus() end)
    paper.box = box
    paper.why = BNR:newText(paper, "GameFontNormalSmall")
    paper.why:SetPoint("BOTTOMLEFT", 16, 44)
    paper.why:SetWidth(528)
    paper.why:SetJustifyH("LEFT")
    paper.why:SetTextColor(1, 0.42, 0.35)
    paper.go = Style:button(paper, "Fill in", 130, function()
        local draft, why = BNR:bigPaste(box:GetText())
        if not draft then
            paper.why:SetText(why or "")
            return
        end
        paper:Hide()
        load.draft = draft
        UI:refreshBig()
    end)
    paper.go:SetPoint("BOTTOMRIGHT", -16, 14)
    local back = Style:button(paper, "Close", 110, function() paper:Hide() end)
    back:SetPoint("BOTTOMLEFT", 16, 14)
    paper:SetScript("OnHide", function() box:ClearFocus() end)
    function paper:Open()
        self.why:SetText("")
        box:SetText(BNR:bigExport(load.draft))
        self:Show()
        scroll:SetVerticalScroll(0)
        box:SetFocus()
        box:HighlightText()
    end
    return paper
end

local function buildLoad(big)
    local load = CreateFrame("Frame", nil, big)
    load:SetAllPoints()
    load:SetFrameLevel((big:GetFrameLevel() or 1) + 4)
    load:Hide()

    -- (user, 30 Dec) beside the round icon of the window, not under it; the lava fainter: there is text on it
    local bar = kit.newPlaque(big, load, { 288, 526, 608, 690 }, 755)
    bar:SetPoint("TOPLEFT", 64, TOP)
    bar.picture:SetAlpha(0.13)
    local face = kit.newMedallion(big, bar, 86, true)
    face:SetPoint("CENTER", bar, "LEFT", 46, 0)
    function face:Look()
        kit.bossLook(self.face, big.key)
    end
    load.title = BNR:newText(bar, "GameFontNormalLarge")
    load.title:SetPoint("LEFT", 96, 17)
    load.day = BNR:newText(bar, "GameFontHighlight")
    load.day:SetPoint("LEFT", 96, -3)
    load.leader = BNR:newText(bar, "GameFontHighlightSmall")
    load.leader:SetPoint("LEFT", 96, -20)
    load.leader:SetWidth(186)
    load.leader:SetJustifyH("LEFT")
    load.leader:SetWordWrap(false)
    -- by hand: which day it was
    load.days = {}
    for index, step in ipairs({ -1, 1 }) do
        local button = kit.flatButton(bar, step < 0 and "<" or ">", 20, 17, function()
            BNR:bigMoveDay(load.draft, step)
            UI:refreshBig()
        end)
        button:SetPoint("LEFT", load.day, "RIGHT", index == 1 and 8 or 32, 0)
        Style:tooltip(button, step < 0 and "A day earlier" or "A day later")
        load.days[index] = button
    end
    load.why = BNR:newText(bar, "BoldHead")
    load.why:SetPoint("LEFT", 300, 0)
    load.why:SetWidth(218)
    load.why:SetJustifyH("LEFT")
    load.people = number(bar, 567, "people")
    load.items = number(bar, 649, "items")
    load.up = number(bar, 720, "to +1")

    -- 1. what dropped
    local loot = kit.newTable(big, load, { { "nr", "", 4, 20, "RIGHT" }, { "loot", "Item", 32, 224 }, { "who", "Winner", 277, 200 }, { "kind", "MS / OS", 500, 250 } },
        { { 0, 262 }, { 267, 222 }, { 494, 311 } })
    loot:SetPoint("TOPLEFT", 14, TOP - BAR_H - GAP)
    loot:SetSize(832, 34 + LOOT_ROWS * 22)
    load.loot = loot
    load.addItem = newEntry(load, loot.top, 170, "Add: name or shift-click", function(text) return BNR:bigItemsFor(big.key, text) end,
        function(what) BNR:bigAddItem(load.draft, what) end, kit.itemText)
    load.addItem:SetPoint("LEFT", 82, 0)

    -- 2. who was there
    local crowd = kit.newTable(big, load, { { "who", "Present when the boss died", 10, 400 } }, { { 0, 805 } })
    crowd:SetPoint("TOPLEFT", loot, "BOTTOMLEFT", 0, -GAP)
    crowd:SetSize(832, 34 + PEOPLE_ROWS * PEOPLE_H)
    load.crowd = crowd
    crowd.cells = {}
    load.addPerson = newEntry(load, crowd.top, 180, "Add a name...", function(text) return BNR:bigPeopleFor(load.draft, text) end,
        function(what) BNR:bigAddPeople(load.draft, type(what) == "table" and what.name or what) end,
        function(one) return BNR:colorName(one.name, one.class) end)
    load.addPerson:SetPoint("LEFT", 610, 0)

    load.pick = buildPick(load)

    load.back = Style:button(load, "Close", 120, function() UI:closeBigLoad() end)
    load.back:SetPoint("BOTTOMLEFT", 14, 14)
    Style:tooltip(load.back, "Close", { "What you picked is kept: open it again and go on." })
    load.paper = buildPaper(load)
    load.copy = Style:button(load, "Copy / paste", 106, function()
        if load.paper:IsShown() then
            load.paper:Hide()
        else
            load.pick:Hide()
            load.paper:Open()
        end
    end)
    load.copy:SetPoint("LEFT", load.back, "RIGHT", 6, 0)
    Style:tooltip(load.copy, "Copy / paste", { "The raid as text: to copy it, or to paste one that was written down elsewhere." })
    load.off = Style:button(load, "Remove week", 106, function()
        local draft = load.draft
        BNR:popup("BNRRAID_BIG_REMOVE", "%s", "Remove", "Keep", nil, T("Remove week %d, %s? The scores of the later weeks are counted again, for the whole guild."):format(
            BNR:bigDraftWeek(draft), kit.dateText(draft.time)), nil, draft)
    end)
    load.off:SetPoint("BOTTOMRIGHT", load, "BOTTOMLEFT", 693, 14)
    Style:tooltip(load.off, "Remove week", { "A week loaded by mistake: off the board for everybody. Its people and items stay in this window, to load them again." })
    load.go = Style:button(load, "Load the data", 220, function() UI:askBigLoad() end)
    load.go:SetPoint("BOTTOM", load, "BOTTOMLEFT", 14 + 805 / 2, 14)
    -- somebody else loaded this week meanwhile: look at theirs, or load mine over it
    load.see = Style:button(load, "See that one", 160, function()
        local clash = load.state and load.state.clash
        local id = clash and clash.id
        UI:closeBigLoad()
        for week, raid in ipairs(BNR:bigRaids(big.key)) do
            if raid.id == id then
                big.week = week
            end
        end
        UI:refreshBig()
    end)
    load.see:SetPoint("BOTTOM", load, "BOTTOMLEFT", 14 + 805 / 2 - 85, 14)
    -- who else has it open, over the button
    load.others = BNR:newText(load, "GameFontNormalSmall")
    load.others:SetPoint("BOTTOM", load, "BOTTOMLEFT", 14 + 805 / 2, 38)
    load.others:SetTextColor(1, 0.61, 0.25)
    load.forget = Style:button(load, "Start over", 120, function()
        BNR:popup("BNRRAID_BIG_FORGET", "Start over? Everything picked and typed in this window is dropped.", "Start over", "Keep", nil, nil, nil, load.draft)
    end)
    Style:tooltip(load.forget, "Start over", { "Drops everything picked and typed in this window. A loaded week stays as it was loaded." })
    load.forget:SetPoint("BOTTOMRIGHT", load, "BOTTOMLEFT", 819, 14)
    return load
end

---------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------
local function lootRow(load, box, index)
    local row = box:Row(index)
    if row.kinds then
        return row
    end
    row.pick = CreateFrame("Button", nil, row)
    row.pick:SetSize(210, 20)
    row.pick:SetPoint("LEFT", 273, 0)
    row.pick:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.pick:SetScript("OnClick", function(me) load.pick:Open(me, row.item) end)
    row.arrow = row.pick:CreateTexture(nil, "ARTWORK")
    row.arrow:SetSize(12, 12)
    row.arrow:SetPoint("RIGHT", -4, 0)
    row.arrow:SetTexture(BNR.MEDIA .. "BigDown")
    row.kinds = {}
    for at, kind in ipairs(KIND_LIST) do
        local button = kit.flatButton(row, kind[2], 80, 19, function()
            BNR:bigSetKind(load.draft, row.item, kind[1])
            UI:refreshBig()
        end)
        button:SetPoint("LEFT", 500 + (at - 1) * 84, 0)
        row.kinds[kind[1]] = button
    end
    Style:tooltip(row.kinds.MS, "Mainspec", { "2 or more people wanted it for their Mainspec: +1." })
    Style:tooltip(row.kinds.OS, "Offspec", { "The score doesn't change." })
    Style:tooltip(row.kinds.SOLO, "Solo", { "Nobody else wanted it; also mounts, recipes and Legendary items. The score doesn't change." })
    row.drop = CreateFrame("Button", nil, row)
    row.drop:SetSize(18, 18)
    row.drop:SetPoint("LEFT", 772, 0)
    row.drop:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    row.drop:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up", "ADD")
    row.drop:SetScript("OnClick", function()
        BNR:hideTip()
        BNR:bigDropItem(load.draft, row.item)
        UI:refreshBig()
    end)
    Style:tooltip(row.drop, "Take it off the list")
    return row
end

local function paintItems(load)
    local draft, box = load.draft, load.loot
    local list = BNR:bigItems(draft)
    for index, item in ipairs(list) do
        local row = lootRow(load, box, index)
        box:Paint(row, index)
        row.item, row.items = item, { item }
        row.cells.nr:SetText("|cff909090" .. index .. "|r")
        row.cells.loot:SetText(kit.itemText(item))
        local person = item.who and draft.people[item.who]
        local none = item.kind == "NONE"
        local text = none and "|cffff9c40" .. T("Nobody took it") .. "|r"
            or person and BNR:colorName(person.name, person.class) or "|cffff9c40" .. T("Pick who won") .. "|r"
        if item.unhanded and not item.kind and person then
            text = text .. " |cffff9c40" .. T("(not handed out)") .. "|r"
        end
        row.cells.who:SetText(text)
        row.cells.kind:SetText(none and "|cff909090" .. T("nothing to pick") .. "|r" or "")
        for kind, button in pairs(row.kinds) do
            button:SetShown(not none)
            button:SetLit(item.kind == kind)
        end
    end
    box:Finish(#list)
    box.empty:SetText(#list > 0 and "" or (draft.manual or draft.edit) and "No items yet: add them above, or load the raid without any."
        or "No items: nobody with the addon has opened the corpse yet. You can add them above by hand.")
end

local function personCell(load, index)
    local crowd = load.crowd
    local cell = crowd.cells[index]
    if cell then
        return cell
    end
    cell = CreateFrame("Button", nil, crowd.content)
    cell:SetSize(196, PEOPLE_H)
    cell:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local square = cell:CreateTexture(nil, "BACKGROUND")
    square:SetSize(22, 22)
    square:SetPoint("LEFT", 0, 0)
    square:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    cell.tick = cell:CreateTexture(nil, "ARTWORK")
    cell.tick:SetSize(22, 22)
    cell.tick:SetPoint("LEFT", 0, 0)
    cell.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    cell.name = BNR:newText(cell, "GameFontHighlightSmall")
    cell.name:SetPoint("LEFT", 24, 0)
    cell.name:SetWidth(146)
    cell.name:SetJustifyH("LEFT")
    cell.name:SetWordWrap(false)
    cell:SetScript("OnClick", function(me)
        BNR:hideTip()
        BNR:bigTick(load.draft, me.id)
        UI:refreshBig()
    end)
    cell:SetScript("OnEnter", function(me)
        local person = load.draft and load.draft.people[me.id]
        if person and person.unsure then
            BNR:showTip(me, "ANCHOR_RIGHT", person.name, { { T("Came or left around the kill: were they there?"), 1, 0.6, 0.2 },
                T("Click: yes. Click again: no.") })
        end
    end)
    cell:SetScript("OnLeave", function() BNR:hideTip() end)
    cell.role = CreateFrame("Button", nil, cell)
    cell.role:SetSize(17, 17)
    cell.role:SetPoint("LEFT", 174, 0)
    cell.role.art = cell.role:CreateTexture(nil, "ARTWORK")
    cell.role.art:SetAllPoints()
    cell.role:SetScript("OnClick", function()
        BNR:bigTurnRole(load.draft, cell.id)
        UI:refreshBig()
    end)
    Style:tooltip(cell.role, "Role", { "Click: Tank, Healer, DPS. Only shown, it doesn't change the score." })
    crowd.cells[index] = cell
    return cell
end

local function paintPeople(load, state)
    local draft, crowd = load.draft, load.crowd
    local list = {}
    for id, person in pairs(draft.people) do
        list[#list + 1] = { id = id, person = person }
    end
    table.sort(list, function(a, b) return (a.person.name or "") < (b.person.name or "") end)
    local lines = math.max(PEOPLE_ROWS, math.ceil(#list / ACROSS))
    for index, one in ipairs(list) do -- (down the first column, then the next: as in the list of winners)
        local cell, person = personCell(load, index), one.person
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", 6 + math.floor((index - 1) / lines) * 199, -((index - 1) % lines) * PEOPLE_H)
        cell.id = one.id
        cell.tick:SetShown(person.here and true or false)
        cell.name:SetText(BNR:colorName(person.name, person.class) .. (person.unsure and person.here and " |cffff9c40?|r" or ""))
        Style:setRoleIcon(cell.role.art, person.role or "DAMAGER")
        cell:SetAlpha(person.here and 1 or 0.45)
        cell:Show()
    end
    for index = #list + 1, #crowd.cells do
        crowd.cells[index]:Hide()
    end
    crowd.scroll:SetContentHeight(lines * PEOPLE_H)
    local head = T("Present when the boss died") .. " (" .. state.people .. ")"
    if state.unsure > 0 or draft.missing then
        head = head .. "  |cffff9c40" .. T("%d to check."):format(state.unsure + (draft.missing or 0)) .. "|r"
    end
    crowd.heads.who:SetText(head)
    crowd.empty:SetText(#list == 0 and "Nobody yet: type names above, several with commas between them." or "")
end

function UI:paintBigLoad()
    local big = self.big
    local load, draft = big.load, big.load.draft
    BNR:bigFill(draft)
    local state = BNR:bigCheck(draft)
    load.state = state
    load.title:SetText(T("Week %d"):format(BNR:bigDraftWeek(draft)) .. " - " .. BNR.BIG_LIST[1].title)
    load.day:SetText(kit.dateText(draft.time))
    load.leader:SetText(draft.leader and T("Leader: %s"):format(draft.leader) or "")
    for index, button in ipairs(load.days) do
        button:SetShown(draft.manual and (index == 1 or draft.time + 86400 <= BNR:now()) or false)
    end
    local clash = state.clash
    local text = state.why and "|cffff9c40" .. state.why .. "|r" or not clash and "|cff5cd684" .. T("Everything is filled in: ready to load.") .. "|r" or nil
    if clash then
        text = "|cffff6a5a" .. (clash.gone and T("%s just removed this week."):format(clash.by or "?")
            or T("%s just loaded week %d."):format(clash.by or "?", BNR:bigDraftWeek(draft))) .. "|r" .. (text and "\n" .. text or "")
    end
    load.why:SetText(text)
    load.off:SetShown(draft.edit ~= nil and not clash)
    local gone = clash and clash.gone
    clash = not gone and clash or nil
    load.see:SetShown(clash ~= nil)
    load.go:SetText(clash and "Overwrite" or gone and "Load it again" or "Load the data")
    load.go:SetWidth(clash and 160 or 220)
    load.go:ClearAllPoints()
    load.go:SetPoint("BOTTOM", load, "BOTTOMLEFT", 14 + 805 / 2 + (clash and 85 or 0), 14)
    BNR:bigViewing(draft)
    local others = BNR:bigOthers(draft)
    load.others:SetText(#others > 0 and T("%s: this window is open there too."):format(table.concat(others, ", ")) or "")
    load.people:SetText(tostring(state.people))
    load.items:SetText(tostring(state.items))
    load.up:SetText(tostring(#state.up))
    load.go:SetEnabled(state.why == nil)
    load.forget:SetShown((draft.edit or draft.manual) and true or false)
    paintItems(load)
    paintPeople(load, state)
    -- an item the game hasn't loaded yet: its name a moment later
    for _, item in ipairs(BNR:bigItems(draft)) do
        if not item.n and item.i and not load.waits then
            load.waits = true
            BNR:after(1, function()
                load.waits = nil
                item.n = item.n or BNR.getItemInfo(item.i)
                UI:refreshBig()
            end)
        end
    end
end

---------------------------------------------------------------------------
-- Opening, closing, loading
---------------------------------------------------------------------------
function UI:openBigLoad()
    local big = self.big
    local draft = BNR:bigOpenDraft(big.key, big.week)
    if not draft then
        return
    end
    big.load = big.load or buildLoad(big)
    big.load.draft = draft
    self:refreshBig()
end

-- the people of a kill came from somebody else's computer: into the window, unless something was picked there already
function UI:bigDraftCame()
    local load = self.big and self.big.load
    if load and load.draft and load.draft.manual and load.draft.auto then
        load.draft = nil
        self:openBigLoad()
    end
end

function UI:closeBigLoad()
    local load = self.big and self.big.load
    if load and load.draft then
        load.draft = nil
        BNR:bigViewing(nil)
        load.pick:Hide()
        load.paper:Hide()
        for _, box in ipairs({ load.addItem, load.addPerson }) do
            box:SetText("")
            box.drop:Hide()
            box:ClearFocus()
        end
        self:refreshBig()
    end
end

function UI:askBigLoad()
    local draft = self.big.load.draft
    local state = BNR:bigCheck(draft)
    if state.why then
        return
    end
    BNR:bigAgree(draft)
    local lines = { T("Load week %d, %s?"):format(BNR:bigDraftWeek(draft), kit.dateText(draft.time)), "",
        T("People: %d, items: %d"):format(state.people, state.items) }
    lines[#lines + 1] = T("Going to +1: %s"):format(#state.up > 0 and table.concat(state.up, ", ") or "-")
    if state.unsure > 0 then
        lines[#lines + 1] = "|cffff9c40" .. T("Still marked \"to check\", counted as there: %d"):format(state.unsure) .. "|r"
    end
    lines[#lines + 1] = ""
    if state.clash and state.clash.gone then
        lines[#lines + 1] = "|cffff6a5a" .. T("%s just removed this week."):format(state.clash.by or "?") .. "|r"
    elseif state.clash then
        lines[#lines + 1] = "|cffff6a5a" .. T("It takes the place of what %s loaded."):format(state.clash.by or "?") .. "|r"
    end
    lines[#lines + 1] = "|cffb0b0b0" .. T(BNR.testMode and "Test mode: nothing is sent to the guild." or "It goes to the whole guild.") .. "|r"
    BNR:popup("BNRRAID_BIG_LOAD", "%s", state.clash and not state.clash.gone and "Overwrite" or "Load", "Not yet", nil, table.concat(lines, "\n"), nil, draft)
end

StaticPopupDialogs.BNRRAID_BIG_LOAD = {
    stillValid = function(draft)
        return BNR:bigMayLoad() and BNR:bigDraftKept(draft) and BNR:bigCheck(draft).why == nil and BNR:bigAgreed(draft)
    end,
    closeWhenInvalid = true,
    text = "%s",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function(_, draft)
        local week = BNR:bigLoad(draft)
        if week then
            UI:closeBigLoad()
            if UI.big then
                UI.big.week = week
                UI:refreshBig()
            end
            BNR:refreshAll()
        end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs.BNRRAID_BIG_REMOVE = {
    stillValid = function(draft)
        return BNR:bigMayLoad() and BNR:bigDraftKept(draft) and draft.edit ~= nil and not BNR:bigClash(draft)
    end,
    closeWhenInvalid = true,
    text = "%s",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function(_, draft)
        if BNR:bigRemove(draft) then
            UI:closeBigLoad()
            if UI.big then
                UI.big.week = nil -- (the newest one)
                UI:refreshBig()
            end
            BNR:refreshAll()
        end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs.BNRRAID_BIG_FORGET = {
    stillValid = function(draft)
        return BNR:bigDraftKept(draft)
    end,
    closeWhenInvalid = true,
    text = "Drop?",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function(_, draft)
        BNR:bigForget(draft)
        UI:closeBigLoad()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- shift-click on an item while the line "Add" has the cursor (the game may tell it twice: once is enough)
local lastLink, lastAt
local function linked(link)
    local load = UI.big and UI.big.load
    if not load or not load.draft or not load.addItem:HasFocus() or type(link) ~= "string" or not BNR.itemOf(link) then
        return
    end
    local now = GetTime()
    if link == lastLink and now == lastAt then
        return
    end
    lastLink, lastAt = link, now
    load.addItem.Take(link)
end
if hooksecurefunc then
    if ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", linked)
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", linked)
    end
end
