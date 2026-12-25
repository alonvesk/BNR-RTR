local _, BNR = ...

-- New raid / Edit raid page: raid (drop-down), name, day (calendar), time, minimum GearScore, note.

local Style = BNR.Style
local UI = BNR.UI

local function T(text)
    return BNR.T(text)
end

-- "<  value  >" stepper
local function stepper(parent, width, onStep)
    local holder = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    holder:SetSize(width, 26)
    if holder.SetBackdrop then
        holder:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                             insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        holder:SetBackdropColor(0, 0, 0, 0.5)
        holder:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
    end
    local function arrow(side, step)
        local button = CreateFrame("Button", nil, holder)
        button:SetSize(24, 24)
        local base = side == "LEFT" and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-"
        button:SetNormalTexture(base .. "Up")
        button:SetPushedTexture(base .. "Down")
        button:SetDisabledTexture(base .. "Disabled")
        button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        button:SetPoint(side, side == "LEFT" and 1 or -1, 0)
        button:SetScript("OnClick", function()
            onStep(step)
        end)
        return button
    end
    holder.prev = arrow("LEFT", -1)
    holder.next = arrow("RIGHT", 1)
    holder.text = BNR:newText(holder, "GameFontHighlight")
    holder.text:SetPoint("LEFT", 26, 0)
    holder.text:SetPoint("RIGHT", -26, 0)
    holder.text:SetJustifyH("CENTER")
    holder:EnableMouseWheel(true)
    holder:SetScript("OnMouseWheel", function(_, delta)
        onStep(delta > 0 and 1 or -1)
    end)
    return holder
end

-- "15/40" right of a box: letters used of the most it takes (orange near the end, red when full)
local function letterCounter(parent, box, most, anchor)
    local text = BNR:newText(parent, "GameFontDisableSmall")
    text:SetPoint("LEFT", anchor or box, "RIGHT", 8, 0)
    text:SetJustifyH("LEFT")
    local function update()
        local value = box:GetText() or ""
        local used = box.GetNumLetters and box:GetNumLetters() or nil
        if type(used) ~= "number" then
            used = select(2, value:gsub("[^\128-\191]", ""))
        end
        local color = used >= most and "ff5050" or used >= most - 5 and "ffa040" or "909090"
        text:SetText(("|cff%s%d/%d|r"):format(color, used, most))
    end
    box:HookScript("OnTextChanged", update)
    BNR:keepReadable(box, true)
    text.update = update
    update()
    return text
end

local function label(parent, text)
    local fontString = BNR:newText(parent, "GameFontNormal")
    fontString:SetText(text)
    fontString:SetJustifyH("LEFT")
    return fontString
end

local function editBox(parent, width, letters, numeric)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(letters)
    box:SetFontObject("BNRRP_ChatFontNormal")
    if numeric then
        box:SetNumeric(true)
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

-- a dark box with a gold edge (drop-down button, day button)
local function boxButton(parent, width, height)
    local button = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(width, height)
    if button.SetBackdrop then
        button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                             insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        button:SetBackdropColor(0, 0, 0, 0.6)
        button:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
    end
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    button.arrow = button:CreateTexture(nil, "OVERLAY")
    button.arrow:SetSize(20, 20)
    button.arrow:SetPoint("RIGHT", -6, 0)
    button.arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    return button
end

-- small floating panel that closes when you click elsewhere or leave it for a moment
local function popupPanel(parent)
    local panel = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    if panel.SetBackdrop then
        panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        panel:SetBackdropColor(0.07, 0.06, 0.05, 0.97)
        panel:SetBackdropBorderColor(0.85, 0.68, 0.3, 1)
    end
    panel:SetScript("OnUpdate", function(self, elapsed)
        if self:IsMouseOver(10, -10, -10, 10) or (self.owner and self.owner:IsMouseOver()) then
            self.away = 0
        else
            self.away = (self.away or 0) + elapsed
            if self.away > 1.5 then
                self:Hide()
            end
        end
    end)
    panel:SetScript("OnShow", function(self)
        self.away = 0
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
        if self.onOpen then
            self.onOpen()
        end
    end)
    -- a click anywhere else closes it (the buttons that open it toggle it themselves: see panel.keep)
    panel:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    panel:SetScript("OnEvent", function(self, event)
        if event ~= "GLOBAL_MOUSE_DOWN" or not self:IsShown() or self:IsMouseOver() then
            return
        end
        if self.owner and self.owner:IsMouseOver() then
            return
        end
        for _, frame in ipairs(self.keep or {}) do
            if frame:IsShown() and frame:IsMouseOver() then
                return
            end
        end
        self:Hide()
    end)
    panel:Hide()
    return panel
end
UI.popupPanel = popupPanel
UI.SEVERAL_TEAMS = false -- the "Teams" stepper of a new raid (put away for now; a raid that has several teams still shows them)
UI.SEVERAL_DAYS = false -- the "Day / Several days" tabs of a new raid (planned for a later version) -- (the Ask box under the sign-up list uses it too)

---------------------------------------------------------------------------
-- Raid drop-down: icon + name + arrow, a list of the raids under it
---------------------------------------------------------------------------
local function raidDropdown(page)
    local button = boxButton(page, 300, 40)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(32, 32)
    button.icon:SetPoint("LEFT", 5, 0)
    button.name = BNR:newText(button, "GameFontHighlight")
    button.name:SetPoint("LEFT", button.icon, "RIGHT", 10, 0)
    button.size = BNR:newText(button, "GameFontDisableSmall")
    button.size:SetPoint("RIGHT", button.arrow, "LEFT", -6, 0)

    local list = popupPanel(button)
    list.owner = button
    list:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    list:SetSize(300, 12 + #BNR.RAIDS * 40)
    for index, raid in ipairs(BNR.RAIDS) do
        local row = CreateFrame("Button", nil, list)
        row:SetSize(288, 38)
        row:SetPoint("TOPLEFT", 6, -6 - (index - 1) * 40)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(30, 30)
        row.icon:SetPoint("LEFT", 4, 0)
        BNR:setRaidHead(row.icon, raid.key) -- (1.1.11: the first boss)
        row.name = BNR:newText(row, "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
        row.name:SetText(raid.name)
        row.size = BNR:newText(row, "GameFontDisableSmall")
        row.size:SetPoint("RIGHT", -8, 0)
        row.size:SetText(T("%d players"):format(raid.size))
        row:SetScript("OnClick", function()
            list:Hide()
            local page = UI.pages.editor
            local typed = strtrim(page.titleBox:GetText() or "")
            local oldName = BNR:raidInfo(page.raid).name
            page.raid = raid.key
            -- the name follows the raid unless you typed your own
            if typed == "" or typed == oldName then
                page.titleBox:SetText(raid.name)
            end
            UI:refreshEditor()
        end)
    end
    button:SetScript("OnClick", function()
        list:SetShown(not list:IsShown())
    end)
    button.list = list
    return button
end

---------------------------------------------------------------------------
-- Day picker: a month calendar like Windows'. Today and the next 30 days can be picked.
---------------------------------------------------------------------------
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local WEEK = { "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }
local CELL = 32
local MAX_DAYS = 30

local function midnight(t)
    local d = date("*t", t)
    return time({ year = d.year, month = d.month, day = d.day, hour = 12 })
end

local function calendar(page, owner)
    local panel = popupPanel(owner)
    panel.owner = owner
    panel:SetSize(7 * CELL + 20, 6 * CELL + 70)
    panel:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)

    panel.month = BNR:newText(panel, "GameFontNormal")
    panel.month:SetPoint("TOPLEFT", 12, -12)
    local function arrow(kind, step)
        local button = CreateFrame("Button", nil, panel)
        button:SetSize(24, 24)
        local base = kind == "prev" and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-"
        button:SetNormalTexture(base .. "Up")
        button:SetPushedTexture(base .. "Down")
        button:SetDisabledTexture(base .. "Disabled")
        button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        button:SetScript("OnClick", function()
            panel.monthOffset = panel.monthOffset + step
            UI:refreshCalendar()
        end)
        return button
    end
    panel.next = arrow("next", 1)
    panel.next:SetPoint("TOPRIGHT", -8, -6)
    panel.prev = arrow("prev", -1)
    panel.prev:SetPoint("RIGHT", panel.next, "LEFT", -2, 0)

    for index, name in ipairs(WEEK) do
        local text = BNR:newText(panel, "GameFontNormalSmall")
        text:SetPoint("TOP", panel, "TOPLEFT", 10 + (index - 0.5) * CELL, -40)
        text:SetText(name)
    end
    panel.cells = {}
    for index = 1, 42 do
        local cell = CreateFrame("Button", nil, panel)
        cell:SetSize(CELL - 2, CELL - 2)
        local column, row = (index - 1) % 7, math.floor((index - 1) / 7)
        cell:SetPoint("TOPLEFT", 11 + column * CELL, -56 - row * CELL)
        cell.circle = cell:CreateTexture(nil, "BACKGROUND")
        cell.circle:SetPoint("CENTER")
        cell.circle:SetSize(CELL - 4, CELL - 4)
        cell.circle:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        cell.ring = cell:CreateTexture(nil, "BORDER")
        cell.ring:SetPoint("CENTER")
        cell.ring:SetSize(CELL - 4, CELL - 4)
        cell.ring:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        cell.hover = cell:CreateTexture(nil, "HIGHLIGHT")
        cell.hover:SetPoint("CENTER")
        cell.hover:SetSize(CELL - 4, CELL - 4)
        cell.hover:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        cell.hover:SetVertexColor(1, 1, 1, 0.15)
        cell.text = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        cell.text:SetPoint("CENTER")
        cell:SetScript("OnClick", function(self)
            if self.offset then
                if page.multi and page.pick and page.extra[page.pick - 1] then
                    page.extra[page.pick - 1].day = self.offset -- one day of a raid over several days
                else
                    page.day = self.offset
                end
                panel:Hide()
                UI:refreshEditor()
            end
        end)
        panel.cells[index] = cell
    end
    panel.onOpen = function()
        local today = date("*t", time())
        local chosen = date("*t", time() + UI.calendarDay(page) * 86400)
        panel.monthOffset = (chosen.year - today.year) * 12 + (chosen.month - today.month)
        UI:refreshCalendar()
    end
    return panel
end

-- the day the calendar is choosing: the raid's day, or one of its days ("Several days")
function UI.calendarDay(page)
    if page.multi and page.pick and page.extra and page.extra[page.pick - 1] then
        return page.extra[page.pick - 1].day
    end
    return page.day or 0
end

function UI:refreshCalendar()
    local page = self.pages.editor
    local panel = page and page.calendar
    if not panel then
        return
    end
    local today = date("*t", time())
    panel.monthOffset = panel.monthOffset or 0
    local month0 = today.month - 1 + panel.monthOffset
    local year, month = today.year + math.floor(month0 / 12), month0 % 12 + 1
    panel.month:SetText(("%s %d"):format(T(MONTHS[month]), year))
    local first = time({ year = year, month = month, day = 1, hour = 12 })
    local startWeekday = date("*t", first).wday -- 1 = Sunday
    local todayNoon = midnight(time())
    local lastOffset = 0
    for index, cell in ipairs(panel.cells) do
        local t = first + (index - startWeekday) * 86400
        local d = date("*t", t)
        local offset = math.floor((midnight(t) - todayNoon) / 86400 + 0.5)
        local inMonth = d.month == month
        local allowed = offset >= 0 and offset <= MAX_DAYS
        cell.text:SetText(d.day)
        cell.offset = allowed and offset or nil
        cell:EnableMouse(allowed)
        local picked = UI.calendarDay(page)
        local otherDay = false
        if page.multi and page.extra then
            otherDay = (page.pick and page.day == offset) or false
            for index, d in ipairs(page.extra) do
                otherDay = otherDay or (d.day == offset and index + 1 ~= page.pick)
            end
        end
        if offset == picked then
            cell.circle:SetVertexColor(0.3, 0.75, 1, 1)
            cell.circle:Show()
        elseif otherDay then
            cell.circle:SetVertexColor(0.25, 0.6, 0.65, 0.45) -- the raid's other days
            cell.circle:Show()
        else
            cell.circle:Hide()
        end
        cell.ring:SetShown(offset == 0 and picked ~= 0)
        cell.ring:SetVertexColor(1, 0.82, 0, 0.35)
        if not allowed then
            cell.text:SetTextColor(0.35, 0.35, 0.35)
        elseif inMonth then
            cell.text:SetTextColor(1, 1, 1)
        else
            cell.text:SetTextColor(0.6, 0.6, 0.6)
        end
        if allowed then
            lastOffset = math.max(lastOffset, offset)
        end
    end
    panel.prev:SetEnabled(panel.monthOffset > 0)
    panel.next:SetEnabled(lastOffset < MAX_DAYS)
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function UI:buildEditorPage()
    -- the page scrolls when it is taller than the window (a raid over several days): mouse wheel, a thin bar
    local holder = CreateFrame("ScrollFrame", nil, self.main.pageHost)
    holder:SetAllPoints(self.main.pageHost)
    local page = CreateFrame("Frame", nil, holder)
    page.holder = holder
    holder:SetScrollChild(page)
    page:SetSize(600, 500)
    holder:SetScript("OnSizeChanged", function(self, width)
        page:SetWidth(width)
        UI:sizeEditor(page.grow or 0)
    end)
    holder:EnableMouseWheel(true)
    holder:SetScript("OnMouseWheel", function(self, delta)
        local most = math.max(0, (page:GetHeight() or 0) - (self:GetHeight() or 0))
        self:SetVerticalScroll(math.max(0, math.min(most, (self:GetVerticalScroll() or 0) - delta * 40)))
        UI:paintEditorScroll()
    end)
    holder.thumb = holder:CreateTexture(nil, "OVERLAY")
    holder.thumb:SetColorTexture(0.95, 0.75, 0.3, 0.7)
    holder.thumb:SetWidth(4)
    holder.thumb:Hide()
    self:pageHeader(page, "New raid")

    local raidLabel = label(page, "Raid")
    raidLabel:SetPoint("TOPLEFT", 4, -44)
    page.raidButton = raidDropdown(page)
    page.raidButton:SetPoint("TOPLEFT", raidLabel, "BOTTOMLEFT", -2, -6)

    local nameLabel = label(page, "Name")
    nameLabel:SetPoint("TOPLEFT", raidLabel, "BOTTOMLEFT", 0, -60)
    page.titleBox = editBox(page, 290, 40) -- 40 letters fit, a little room left
    page.titleBox:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 6, -4)
    page.titleCount = letterCounter(page, page.titleBox, 40)

    -- the raid's leader: type a name, the guild members that match show under the box
    local leaderLabel = label(page, "Leader")
    leaderLabel:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -42)
    page.leaderBox = editBox(page, 220, 40)
    page.leaderBox:SetPoint("TOPLEFT", leaderLabel, "BOTTOMLEFT", 6, -4)
    page.leaderClass = BNR:newText(page, "GameFontDisableSmall")
    page.leaderClass:SetPoint("LEFT", page.leaderBox, "RIGHT", 10, 0)
    -- the leader must have BNR RTR: a red X and a line under the box when we never saw their addon
    page.leaderWarn = BNR:newText(page, "GameFontNormalSmall")
    page.leaderWarn:SetPoint("TOPLEFT", page.leaderBox, "BOTTOMLEFT", -4, -3)
    page.leaderWarn:SetTextColor(1, 0.3, 0.3)
    page.suggest = popupPanel(page.leaderBox)
    page.suggest.owner = page.leaderBox
    page.suggest:SetPoint("TOPLEFT", page.leaderBox, "BOTTOMLEFT", -6, -2)
    page.suggest:SetWidth(240)
    page.suggest.rows = {}
    for index = 1, 8 do
        local row = CreateFrame("Button", nil, page.suggest)
        row:SetSize(228, 20)
        row:SetPoint("TOPLEFT", 6, -6 - (index - 1) * 20)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.dot = row:CreateTexture(nil, "OVERLAY")
        row.dot:SetPoint("LEFT", 4, 0)
        row.text = BNR:newText(row, "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 16, 0)
        -- GM / Officer / Raid Leader in grey at the end (other ranks: nothing)
        row.rank = BNR:newText(row, "GameFontDisableSmall")
        row.rank:SetPoint("RIGHT", -4, 0)
        row.rank:SetJustifyH("RIGHT")
        row:SetScript("OnClick", function(self)
            local slot = page.suggest.slot or page.slots[1]
            slot.leader = self.name
            if slot.index == 1 then
                page.leader = self.name
            end
            slot.box:SetText(self.name)
            slot.box:ClearFocus()
            page.suggest:Hide()
            UI:refreshEditor()
        end)
        page.suggest.rows[index] = row
    end
    -- leader boxes: team 1 here, teams 2..5 below (raids of several teams); the suggestion list follows the box in use
    page.slots = {}
    local function hookSlot(slot)
        slot.box:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                slot.leader = nil
                if slot.index == 1 then
                    page.leader = nil
                end
                page.suggest.slot = slot
                UI:refreshSuggestions()
                UI:refreshEditor() -- the row's status and Save follow what is typed (empty: can't save)
            end
        end)
        slot.box:SetScript("OnEditFocusGained", function()
            page.suggest.slot = slot
            page.suggest:ClearAllPoints()
            page.suggest:SetPoint("TOPLEFT", slot.box, "BOTTOMLEFT", -6, -2)
            UI:refreshSuggestions()
        end)
        slot.box:SetScript("OnEnterPressed", function(self)
            local first = page.suggest:IsShown() and page.suggest.rows[1].name
            if first then
                page.suggest.rows[1]:Click()
            end
            self:ClearFocus()
        end)
    end
    -- one row per team: "Team 2  [ name ]  status" (rows are placed in refreshEditor)
    page.leaderWarn:Hide()
    page.slots[1] = { index = 1, box = page.leaderBox, status = page.leaderClass }
    for index = 2, BNR.MAX_TEAMS do
        page.slots[index] = { index = index, box = editBox(page, 220, 40), status = BNR:newText(page, "GameFontDisableSmall") }
    end
    for _, slot in ipairs(page.slots) do
        slot.tag = BNR:newText(page, "GameFontNormal")
        slot.tag:SetPoint("RIGHT", slot.box, "LEFT", -10, 0)
        slot.status:ClearAllPoints()
        slot.status:SetPoint("LEFT", slot.box, "RIGHT", 10, 0)
        slot.status:SetJustifyH("LEFT")
        slot.status:SetWordWrap(false)
        slot.status:SetWidth(240)
        hookSlot(slot)
    end
    page.leaderLabel = leaderLabel
    Style:tooltip(page.leaderBox, "Leader", { "Who leads this raid. Type part of a name: the guild members that match show below.",
        "The leader (and officers) add members to the team.",
        "Raid Leader rank: you lead the raids you make (only officers pick someone else)." })

    local dayLabel = label(page, "Day")
    dayLabel:SetPoint("TOPLEFT", leaderLabel, "BOTTOMLEFT", 0, -42)
    page.dayLabel = dayLabel

    -- how many teams (officers): 1..5, each with its own leader
    local teamsLabel = label(page, "Teams")
    teamsLabel:SetPoint("TOPLEFT", raidLabel, "TOPLEFT", 330, 0)
    page.teamsStep = stepper(page, 90, function(step)
        page.teamCount = math.max(1, math.min(BNR.MAX_TEAMS, (page.teamCount or 1) + step))
        UI:refreshEditor()
    end)
    page.teamsStep:SetPoint("TOPLEFT", teamsLabel, "BOTTOMLEFT", 0, -6)
    page.teamsLabel = teamsLabel
    Style:tooltip(page.teamsStep, "Teams", { "Several teams run the same raid at the same time, each with its own leader.",
        "Everyone signs up once; officers put the confirmed members into the teams.",
        "Each leader can only invite their own team into the group." })
    page.dayButton = boxButton(page, 190, 28)
    page.dayButton:SetPoint("TOPLEFT", dayLabel, "BOTTOMLEFT", -2, -4)
    page.dayButton.text = BNR:newText(page.dayButton, "GameFontHighlight")
    page.dayButton.text:SetPoint("LEFT", 10, 0)
    page.calendar = calendar(page, page.dayButton)
    page.dayButton:SetScript("OnClick", function()
        local open = page.calendar:IsShown() and not page.pick
        page.calendar:ClearAllPoints()
        page.calendar:SetPoint("TOPLEFT", page.dayButton, "BOTTOMLEFT", 0, -2)
        page.pick = nil
        page.calendar:SetShown(not open)
        if not open and page.calendar.onOpen then
            page.calendar.onOpen()
        end
    end)

    -- tabs "Day" / "Several days" in place of the "Day" title (a new raid only): plan up to 7 days at once
    page.dayTabs = {}
    for index, text in ipairs({ "Day", "Several days" }) do
        local tab = CreateFrame("Button", nil, page, BackdropTemplateMixin and "BackdropTemplate" or nil)
        tab:SetSize(index == 1 and 70 or 110, 20)
        tab:SetPoint("BOTTOMLEFT", dayLabel, "BOTTOMLEFT", index == 1 and 0 or 74, -2)
        if tab.SetBackdrop then
            tab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                              insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        end
        tab.text = BNR:newText(tab, "GameFontNormalSmall")
        tab.text:SetPoint("CENTER")
        tab.text:SetText(text)
        tab:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        tab:SetScript("OnClick", function()
            if (page.multi and true or false) ~= (index == 2) then
                page.multi = index == 2
                page.pick = nil
                page.calendar:Hide()
                page.scrollTo = 0
                UI:refreshEditor()
            end
        end)
        page.dayTabs[index] = tab
    end
    Style:tooltip(page.dayTabs[2], "Several days", { "Plan the same raid over several days at once (up to 7): one lockout, one card in the raid list.",
        "Members sign up once: their sign-up goes on to the days after. Each day has its own team." })

    -- several days: "1" in front of the first day; a row per day after it (its own day and time, "-" drops it)
    page.dayNumber = BNR:newText(page, "GameFontNormalLarge")
    page.dayNumber:SetPoint("RIGHT", page.dayButton, "LEFT", -6, 0)
    page.dayNumber:SetText("1")
    page.extra = {}
    page.dayRows = {}
    for number = 2, 7 do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(560, 28)
        row.num = BNR:newText(row, "GameFontNormalLarge")
        row.num:SetPoint("LEFT", 0, 0)
        row.num:SetText(number)
        row.dayButton = boxButton(row, 172, 28)
        row.dayButton:SetPoint("LEFT", 16, 0)
        row.dayButton.text = BNR:newText(row.dayButton, "GameFontHighlight")
        row.dayButton.text:SetPoint("LEFT", 10, 0)
        row.dayButton:SetScript("OnClick", function(self)
            local open = page.calendar:IsShown() and page.pick == number
            page.pick = number
            page.calendar:ClearAllPoints()
            page.calendar:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
            page.calendar:SetShown(not open)
            if not open and page.calendar.onOpen then
                page.calendar.onOpen()
            end
        end)
        local function data()
            return page.extra[number - 1]
        end
        row.hourStep = stepper(row, 82, function(step)
            local d = data()
            if d then
                d.hour = (d.hour + step) % 24
                UI:refreshEditor()
            end
        end)
        row.hourStep:SetPoint("LEFT", 210, 0)
        row.minuteStep = stepper(row, 82, function(step)
            local d = data()
            if d then
                d.minute = (d.minute + step * 15) % 60
                UI:refreshEditor()
            end
        end)
        row.minuteStep:SetPoint("LEFT", row.hourStep, "RIGHT", 14, 0)
        local colon = BNR:newText(row, "GameFontNormalLarge")
        colon:SetPoint("CENTER", row.hourStep, "RIGHT", 7, 1)
        colon:SetText(":")
        row.remove = UI.smallButton(row, function()
            table.remove(page.extra, number - 1)
            page.pick = nil
            page.calendar:Hide()
            UI:refreshEditor()
        end)
        UI.drawPlus(row.remove)
        row.remove:SetPlus(false)
        row.remove:SetPoint("LEFT", row.minuteStep, "RIGHT", 12, 0)
        Style:tooltip(row.remove, "Remove", { "Drop this day." })
        row:Hide()
        page.dayRows[number] = row
    end
    page.addDay = Style:button(page, "+ Add day", 120, function()
        if #page.extra < 6 then
            local last = page.extra[#page.extra] or { day = page.day, hour = page.hour, minute = page.minute }
            table.insert(page.extra, { day = math.min(MAX_DAYS, last.day + 1), hour = last.hour, minute = last.minute })
            UI:refreshEditor()
        end
    end)
    page.addDay:SetTint(1, 0.82, 0.15)
    page.addDay:Hide()
    -- the calendar stays open for a click on a day button (each one toggles it itself)
    page.calendar.keep = { page.dayButton }
    for number = 2, 7 do
        table.insert(page.calendar.keep, page.dayRows[number].dayButton)
    end

    local timeLabel = label(page, "Time")
    timeLabel:SetPoint("LEFT", dayLabel, "LEFT", 210, 0)
    page.hourStep = stepper(page, 82, function(step)
        page.hour = (page.hour + step) % 24
        UI:refreshEditor()
    end)
    page.hourStep:SetPoint("TOPLEFT", timeLabel, "BOTTOMLEFT", 0, -4)
    page.minuteStep = stepper(page, 82, function(step)
        page.minute = (page.minute + step * 15) % 60
        UI:refreshEditor()
    end)
    page.minuteStep:SetPoint("LEFT", page.hourStep, "RIGHT", 14, 0)
    local colon = BNR:newText(page, "GameFontNormalLarge")
    colon:SetPoint("CENTER", page.hourStep, "RIGHT", 7, 1)
    colon:SetText(":")
    local clockHint = BNR:newText(page, "GameFontDisableSmall")
    clockHint:SetPoint("TOPLEFT", page.hourStep, "BOTTOMLEFT", 0, -3)
    clockHint:SetText("Your own clock")

    -- (1.2.1, user, 24 Dec) about how long it takes: "Not set", then 1h to 6h by 30 minutes (a raid ends by itself after 6)
    local lengthLabel = label(page, "Expected length")
    lengthLabel:SetPoint("LEFT", dayLabel, "LEFT", 412, 0)
    page.lengthStep = stepper(page, 130, function(step)
        local at = (page.lasts or 0) == 0 and 0 or page.lasts / 30 - 1 -- 0: not set, 1: 1h ... 11: 6h
        at = (at + step) % 12
        page.lasts = at == 0 and 0 or (at + 1) * 30
        UI:refreshEditor()
    end)
    page.lengthStep:SetPoint("TOPLEFT", lengthLabel, "BOTTOMLEFT", 0, -4)
    page.lengthHint = BNR:newText(page, "GameFontDisableSmall")
    page.lengthHint:SetPoint("TOPLEFT", page.lengthStep, "BOTTOMLEFT", 0, -3)

    local gsLabel = label(page, "Min GS")
    gsLabel:SetPoint("TOPLEFT", nameLabel, "TOPLEFT", 356, 0) -- next to the name: the leader rows get the whole width
    page.gsBox = editBox(page, 80, 5, true)
    page.gsBox:SetPoint("TOPLEFT", gsLabel, "BOTTOMLEFT", 6, -6)
    local gsHint = BNR:newText(page, "GameFontDisableSmall")
    gsHint:SetPoint("LEFT", page.gsBox, "RIGHT", 8, 0)
    gsHint:SetText("0 = none")
    Style:tooltip(page.gsBox, "Min GS", { "Members below this GearScore show in red. They can still sign up." })

    local noteLabel = label(page, "Note")
    noteLabel:SetPoint("TOPLEFT", dayLabel, "BOTTOMLEFT", 0, -52)
    page.noteLabel = noteLabel
    -- (1.1.12, user 22 Dec) twice as tall: two lines, the text wraps. Still one line of text for the guild:
    -- Enter leaves the box, a line break (pasted) becomes a space.
    local noteFrame = CreateFrame("Frame", nil, page, BackdropTemplateMixin and "BackdropTemplate" or nil)
    noteFrame:SetSize(426, 44)
    noteFrame:SetPoint("TOPLEFT", noteLabel, "BOTTOMLEFT", 0, -4)
    if noteFrame.SetBackdrop then
        noteFrame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                                insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        noteFrame:SetBackdropColor(0, 0, 0, 0.6)
        noteFrame:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
    end
    page.noteBox = CreateFrame("EditBox", nil, noteFrame)
    page.noteBox:SetPoint("TOPLEFT", 8, -5)
    page.noteBox:SetPoint("BOTTOMRIGHT", -8, 5)
    page.noteBox:SetMultiLine(true)
    page.noteBox:SetAutoFocus(false)
    page.noteBox:SetMaxLetters(120)
    page.noteBox:SetFontObject("BNRRP_ChatFontNormal")
    page.noteBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    page.noteBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    page.noteBox:SetScript("OnTextChanged", function(self) -- (the letter counter hooks on after it)
        local text = self:GetText() or ""
        if text:find("[\r\n]") then
            self:SetText((text:gsub("[\r\n]+", " ")))
        end
    end)
    noteFrame:EnableMouse(true)
    noteFrame:SetScript("OnMouseDown", function() page.noteBox:SetFocus() end) -- (a click anywhere in it)
    page.noteFrame = noteFrame
    page.noteCount = letterCounter(page, page.noteBox, 120, noteFrame)
    local noteHint = BNR:newText(page, "GameFontDisableSmall")
    noteHint:SetPoint("TOPLEFT", noteFrame, "BOTTOMLEFT", 0, -3)
    noteHint:SetText("Example: Bring fire resistance. Meet at the BRD entrance.")

    page.teamsInfo = BNR:newText(page, "GameFontHighlightSmall")
    page.teamsInfo:SetPoint("TOPLEFT", noteHint, "BOTTOMLEFT", 0, -10)
    page.teamsInfo:SetPoint("RIGHT", page, "RIGHT", -10, 0)
    page.teamsInfo:SetJustifyH("LEFT")
    page.teamsInfo:SetTextColor(0.85, 0.82, 0.7)

    page.preview = BNR:newText(page, "GameFontHighlight")
    page.preview:SetPoint("BOTTOMLEFT", 4, 44)
    page.preview:SetJustifyH("LEFT")
    page.preview:SetSpacing(5) -- room between its lines (the warnings under "Starts: ...")

    -- "Continue": ask the old raid's people again (only shown then)
    local function tick(text, tipTitle, tipLines)
        local check = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check.label = BNR:newText(check, "GameFontHighlight")
        check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
        check.label:SetText(text)
        check:SetScript("OnClick", function()
            UI:refreshEditor()
        end)
        Style:tooltip(check, tipTitle, tipLines)
        check:Hide()
        return check
    end
    page.inviteTeam = tick("Invite again everyone who was in the team", "Invite again",
        { "They are signed up again (same role and offspec) and get the invitation letter.",
          "Saying yes puts them straight back in their team. They can still say no." })
    page.inviteTeam:SetPoint("BOTTOMLEFT", 0, 96)
    page.inviteOthers = tick("Also the bench and the confirmed ones", "Invite again",
        { "Who was on the bench or confirmed (not in a team) is asked too, back to the same place." })
    page.inviteOthers:SetPoint("BOTTOMLEFT", 0, 70)

    page.saveButton = Style:button(page, "Save", 120, function()
        UI:saveEditor()
    end)
    page.saveButton:SetPoint("BOTTOMLEFT", 0, 4)
    local cancel = Style:button(page, "Cancel", 100, function()
        UI:back()
    end)
    cancel:SetPoint("LEFT", page.saveButton, "RIGHT", 8, 0)
    page:SetScript("OnHide", function()
        page.calendar:Hide()
        page.raidButton.list:Hide()
        page.suggest:Hide()
    end)
    -- the drop-downs live outside the scroll frame (it would cut them off), anchored as before
    for _, panel in ipairs({ page.calendar, page.raidButton.list, page.suggest }) do
        panel:SetParent(self.main.pageHost)
        panel:SetFrameStrata("FULLSCREEN_DIALOG")
    end
    return page
end

-- guild members matching what was typed: names that start with it first, then names that contain it; online first
function UI:refreshSuggestions()
    local page = self.pages.editor
    local slot = page.suggest.slot or page.slots[1]
    local typed = strtrim(slot.box:GetText() or ""):lower()
    local list = {}
    local seen = {}
    local function add(name, class, online)
        local key = name:lower()
        if seen[key] then
            return
        end
        seen[key] = true
        local at = typed == "" and 1 or key:find(typed, 1, true)
        if at then
            table.insert(list, { name = name, class = class, online = online, starts = at == 1 or key:find(" " .. typed, 1, true) ~= nil,
                rank = UI.rankLabel(name) })
        end
    end
    for _, member in pairs(BNR.guild) do
        add(member.name, member.class, member.online)
    end
    if BNR.testMode then
        for _, event in pairs(BNR:store()) do
            for _, entry in pairs(event.signups or {}) do
                add(entry.name, entry.class, BNR:isOnline(entry.name))
            end
        end
    end
    local me = BNR:me()
    if me then
        local _, class = UnitClass("player")
        add(me, class, true)
    end
    table.sort(list, function(a, b)
        if typed == "" then
            -- nothing typed yet: the guild's Raid Leaders first (the GM and officers stay in the list below)
            local ra, rb = a.rank == "Raid Leader", b.rank == "Raid Leader"
            if ra ~= rb then return ra end
        end
        if a.starts ~= b.starts then return a.starts end
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    local panel = page.suggest
    local shown = math.min(#list, #panel.rows)
    for index, row in ipairs(panel.rows) do
        local item = list[index]
        row:SetShown(item ~= nil)
        if item then
            row.name = item.name
            row.text:SetText(BNR:colorName(item.name, item.class))
            row.rank:SetText(item.rank and T(item.rank) or "")
            UI.setOnlineDot(row.dot, item.online)
        end
    end
    panel:SetHeight(12 + shown * 20)
    panel:SetShown(shown > 0 and slot.box:HasFocus())
end

-- "GM", "Officer", "Raid Leader" for those ranks of the guild, nil for the others
function UI.rankLabel(name)
    local member = BNR:guildMember(name)
    if member and member.rankIndex == 0 then
        return "GM"
    end
    if BNR:sameName(name, BNR:me()) and IsGuildLeader and IsGuildLeader() then
        return "GM"
    end
    local tier = BNR:rankTier(name)
    return tier == "officer" and "Officer" or tier == "raidleader" and "Raid Leader" or nil
end

-- the leader name typed in the box, matched to a guild member when possible (nil when empty)
local function typedLeader(page)
    if page.leader then
        return page.leader
    end
    local typed = strtrim(page.leaderBox:GetText() or "")
    if typed == "" then
        return nil
    end
    local member = BNR:guildMember(typed)
    return member and member.name or BNR:normalizeName(typed)
end

-- the leader of team 2..5: chosen from the list, or typed (nil when empty)
local function slotLeader(slot)
    if slot.leader then
        return slot.leader
    end
    local typed = strtrim(slot.box:GetText() or "")
    if typed == "" then
        return nil
    end
    local member = BNR:guildMember(typed)
    return member and member.name or BNR:normalizeName(typed)
end

-- every team's leader as chosen in the editor
local function chosenLeaders(page)
    local list = { typedLeader(page) }
    for index = 2, page.teamCount or 1 do
        list[index] = slotLeader(page.slots[index])
    end
    return list
end

function UI:showEditor(eventID)
    local page = self.pages.editor
    -- "Continue" (a table): a new raid made from a started one
    local source = type(eventID) == "table" and BNR:getEvent(eventID.continueFrom) or nil
    if type(eventID) == "table" then
        eventID = nil
    end
    page.continueFrom = source and source.id or nil
    page.multi, page.pick = false, nil -- "Several days" starts off, with no day after the first
    page.extra = {}
    local event = BNR:getEvent(eventID)
    page.eventID = event and event.id or nil
    if event then
        page.raid = BNR:raidInfo(event.raid).key
        page.day, page.hour, page.minute = BNR:splitTime(event.time + 30)
        page.day = math.max(0, page.day)
        page.titleBox:SetText(event.title or "")
        page.gsBox:SetText(tostring(event.minGS or 0))
        page.lasts = event.lasts -- (nil: not known here, stays so unless changed)
        page.noteBox:SetText(event.note or "")
        page.leader = BNR:leaderOf(event)
        page.teamCount = BNR:teamCount(event)
        page.manyTeams = page.teamCount > 1 -- a raid that has several teams keeps them (several teams are put away for now)
        for index = 2, BNR.MAX_TEAMS do
            local leader = BNR:leaderOf(event, index)
            page.slots[index].leader = leader
            page.slots[index].box:SetText(leader or "")
        end
    else
        page.leader = BNR:me()
        page.teamCount = 1
        page.manyTeams = nil
        for index = 2, BNR.MAX_TEAMS do
            page.slots[index].leader = nil
            page.slots[index].box:SetText("")
        end
        local first = BNR.RAIDS[1]
        page.raid = first.key
        page.day, page.hour, page.minute = 1, 20, 0
        page.titleBox:SetText(first.name)
        page.gsBox:SetText("0")
        page.lasts = 0
        page.noteBox:SetText("")
    end
    page.leaderBox:SetText(page.leader or "")
    -- raid leaders lead their own raids: the leader can't be changed
    page.leaderLocked = not BNR:amOfficer()
    if page.leaderLocked then
        page.leaderBox:ClearFocus()
        page.leaderBox:Disable()
        page.leaderBox:SetTextColor(0.6, 0.6, 0.6)
    else
        page.leaderBox:Enable()
        page.leaderBox:SetTextColor(1, 1, 1)
    end
    page.heading:SetText(event and "Edit raid" or "New raid")
    if source then
        -- the same raid, leader(s), teams, minimum GS and note; tomorrow at the same time
        page.raid = BNR:raidInfo(source.raid).key
        local _, hour, minute = BNR:splitTime(source.time + 30)
        page.day, page.hour, page.minute = 1, hour, minute
        local suffix = " " .. T("(continued)")
        local title = source.title or ""
        -- a day made in the other language: its ending is swapped, not added twice
        for _, other in ipairs({ " (continued)", " (đánh tiếp)" }) do
            if other ~= suffix and title:sub(-#other) == other then
                title = title:sub(1, -#other - 1)
            end
        end
        if title:sub(-#suffix) ~= suffix then
            -- a long name is shortened so " (continued)" still fits in the 40 letters
            local _, suffixLetters = suffix:gsub("[^\128-\191]", "")
            title = BNR:shortText(title, 40 - suffixLetters) .. suffix
        end
        page.titleBox:SetText(title)
        page.gsBox:SetText(tostring(source.minGS or 0))
        page.lasts = source.lasts or 0
        page.noteBox:SetText(source.note or "")
        if not page.leaderLocked then
            page.leader = BNR:leaderOf(source)
            page.leaderBox:SetText(page.leader or "")
            page.teamCount = BNR:teamCount(source)
            page.manyTeams = page.teamCount > 1
            for index = 2, BNR.MAX_TEAMS do
                local leader = BNR:leaderOf(source, index)
                page.slots[index].leader = leader
                page.slots[index].box:SetText(leader or "")
            end
        end
        page.heading:SetText("Continue raid")
        page.inviteTeam:SetChecked(true)
        page.inviteOthers:SetChecked(false)
    end
    page.inviteTeam:SetShown(source ~= nil)
    page.inviteOthers:SetShown(source ~= nil)
    self:refreshEditor()
end

function UI:refreshEditor()
    local page = self.pages and self.pages.editor
    if not page or not page:IsShown() then
        return
    end
    page.titleCount.update()
    page.noteCount.update()
    local raid = BNR:raidInfo(page.raid)
    BNR:setRaidHead(page.raidButton.icon, raid.key)
    page.raidButton.name:SetText(raid.name)
    page.raidButton.size:SetText(T("%d players"):format(raid.size))
    -- "Day" / "Several days": a new raid only (not an edit, not "Continue")
    -- (1.1.8: "Several days" waits for a later version; the code stays, the tabs don't show)
    local canMulti = UI.SEVERAL_DAYS and not page.eventID and not page.continueFrom
    if not canMulti then
        page.multi = false
    end
    page.dayLabel:SetAlpha(canMulti and 0 or 1) -- the tabs take the title's place
    for index, tab in ipairs(page.dayTabs) do
        tab:SetShown(canMulti)
        UI.setTabLook(tab, (index == 2) == (page.multi and true or false))
    end
    local count = page.multi and (#page.extra + 1) or 1
    -- "1" in front of the first day once there is a second; the day buttons step right to make room
    page.dayNumber:SetShown(count > 1)
    page.dayButton:ClearAllPoints()
    page.dayButton:SetPoint("TOPLEFT", page.dayLabel, "BOTTOMLEFT", count > 1 and 16 or -2, -4)
    page.dayButton:SetWidth(count > 1 and 172 or 190)
    for number = 2, 7 do
        local row = page.dayRows[number]
        local d = page.multi and page.extra[number - 1]
        row:SetShown(d and true or false)
        if d then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", page.dayLabel, "BOTTOMLEFT", 0, -54 - (number - 2) * 36)
            local dt = BNR:makeTime(d.day, d.hour, d.minute)
            row.dayButton.text:SetText(d.day == 0 and (T("Today") .. ", " .. BNR:dayText(dt)) or d.day == 1 and (T("Tomorrow") .. ", " .. BNR:dayText(dt)) or BNR:dayText(dt))
            row.hourStep.text:SetText(("%02d"):format(d.hour))
            row.minuteStep.text:SetText(("%02d"):format(d.minute))
        end
    end
    page.addDay:SetShown(page.multi and count < 7)
    page.addDay:ClearAllPoints()
    page.addDay:SetPoint("TOPLEFT", page.dayLabel, "BOTTOMLEFT", 16, -54 - (count - 1) * 36)
    -- the note goes down with the days; the page grows and scrolls
    local below = page.multi and (54 + (count - 1) * 36 + (count < 7 and 34 or 0)) or 52
    page.noteLabel:ClearAllPoints()
    page.noteLabel:SetPoint("TOPLEFT", page.dayLabel, "BOTTOMLEFT", 0, -below)
    UI:sizeEditor(below - 52)
    local t = BNR:makeTime(page.day, page.hour, page.minute)
    page.dayButton.text:SetText(page.day == 0 and (T("Today") .. ", " .. BNR:dayText(t)) or page.day == 1 and (T("Tomorrow") .. ", " .. BNR:dayText(t)) or BNR:dayText(t))
    page.hourStep.text:SetText(("%02d"):format(page.hour))
    page.minuteStep.text:SetText(("%02d"):format(page.minute))
    local lasts = page.lasts or 0
    page.lengthStep.text:SetText(lasts > 0 and BNR:lengthText(lasts) or "Not set")
    page.lengthHint:SetText(lasts > 0 and T("ends about %s"):format(BNR:clockText(t + lasts * 60)) or "Optional")
    page.teamsInfo:SetText(T("%s is a %d player raid: its team holds %d. More people want to go? Plan another raid with its own leader, day and time."):format(raid.name, raid.size, raid.size))
    -- teams: officers choose 1..5; a Raid Leader rank makes one-team raids
    local teams = page.leaderLocked and 1 or (page.teamCount or 1)
    if not UI.SEVERAL_TEAMS and not page.manyTeams then
        teams = 1 -- several teams are put away: only a raid that already has them keeps the stepper
    end
    page.teamCount = teams
    local stepper = not page.leaderLocked and (UI.SEVERAL_TEAMS or page.manyTeams)
    page.teamsLabel:SetShown(stepper)
    page.teamsStep:SetShown(stepper)
    page.teamsStep.text:SetText(teams)
    page.teamsStep.prev:SetEnabled(teams > 1)
    page.teamsStep.next:SetEnabled(teams < BNR.MAX_TEAMS)
    -- leader rows: one per team, the same width, the team's number in front when there are several
    page.leaderLabel:SetText(T(teams > 1 and "Leaders" or "Leader"))
    local indent = teams > 1 and 72 or 6
    for index, slot in ipairs(page.slots) do
        local on = index <= teams
        slot.box:SetShown(on)
        slot.status:SetShown(on)
        slot.tag:SetShown(on and teams > 1)
        slot.tag:SetText(T("Team %d"):format(index))
        slot.box:ClearAllPoints()
        slot.box:SetPoint("TOPLEFT", page.leaderLabel, "BOTTOMLEFT", indent, -4 - (index - 1) * 27)
    end
    page.dayLabel:ClearAllPoints()
    page.dayLabel:SetPoint("TOPLEFT", page.leaderLabel, "BOTTOMLEFT", 0, -16 - teams * 27)
    -- every leader: must have BNR RTR (checked when picked: a raid's leader who was already set stays fine),
    -- can lead only one team
    local problem = false
    local used = {}
    local current = page.eventID and BNR:getEvent(page.eventID)
    -- (1.1.11: also a leader of the raid being continued: their addon may be unknown here - offline, or not heard
    -- for 60 days - and Save stayed greyed out for an officer continuing someone else's raid)
    local source = not page.eventID and page.continueFrom and BNR:getEvent(page.continueFrom) or nil
    local function wasLeader(name)
        return (current ~= nil and BNR:isLeaderOf(current, name)) or (source ~= nil and BNR:isLeaderOf(source, name))
    end
    local picked = chosenLeaders(page)
    for index = 1, teams do -- (not ipairs: an empty row leaves a hole in the list)
        local name = picked[index]
        local slot = page.slots[index]
        local text = ""
        if not name and not (index == 1 and page.leaderLocked) then
            text = T(teams > 1 and "Pick a leader for this team." or "Pick a leader for this raid.")
        elseif name and used[BNR:nameKey(name) or ""] then
            text = T("Already leads team %d."):format(used[BNR:nameKey(name)])
        elseif name and not BNR:hasAddon(name) and not wasLeader(name) then
            if slot.pinged ~= name then
                slot.pinged = name
                BNR:pingAddon(name)
            end
            text = T("The leader must have BNR RTR installed.")
        end
        if name then
            used[BNR:nameKey(name) or ""] = used[BNR:nameKey(name) or ""] or index
        end
        if text ~= "" then
            problem = true
            text = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14:14|t " .. text
        end
        slot.problem = text ~= "" and text or nil
    end
    local leader = typedLeader(page)
    local member = leader and BNR:guildMember(leader)
    -- each row's status: what is wrong (red), else online / offline
    local names = chosenLeaders(page)
    for index = 1, teams do
        local slot = page.slots[index]
        local name = names[index]
        local who = name and BNR:guildMember(name)
        if slot.problem then
            slot.status:SetText("|cffff5050" .. slot.problem .. "|r")
        elseif index == 1 and page.leaderLocked then
            slot.status:SetText("|cffb0b0b0" .. T("You lead it.") .. "|r")
        elseif who then
            slot.status:SetText(who.online and ("|cff40ff40" .. T("Online") .. "|r") or ("|cff909090" .. T("Offline") .. "|r"))
        else
            slot.status:SetText("")
        end
    end
    local past = t < BNR:now()
    page.preview:SetText(past and ("|cffff6060" .. T("That time has already passed.") .. "|r")
        or ("%s |cffffd040%s|r  (%s)"):format(T("Starts:"), BNR:whenText(t), BNR:countdown(t)))
    local source = page.continueFrom and BNR:getEvent(page.continueFrom)
    if source then
        page.inviteTeam.label:SetText(T("Invite again everyone who was in the team") .. "  |cffb0b0b0("
            .. #BNR:continueList(source, true, false) .. ")|r")
        page.inviteOthers.label:SetText(T("Also the bench and the confirmed ones") .. "  |cffb0b0b0("
            .. #BNR:continueList(source, false, true) .. ")|r")
        if not past and BNR:lockoutPeriod(t) ~= BNR:lockoutPeriod(source.time) then
            -- a warning only: it can still be saved (the same people another week)
            page.preview:SetText(page.preview:GetText() .. "\n|cffff6060" ..
                T("After the weekly reset: the bosses are back, it won't continue the same lockout.") .. "|r")
        end
    end
    if page.multi and #page.extra > 0 and not past then
        -- "Starts: Tomorrow 20:00 (in 1d 2h). Next days: Sat 19, Sun 20 21:00"; each day after the one before
        local list, before, order = {}, t, true
        for number, d in ipairs(page.extra) do
            local dt = BNR:makeTime(d.day, d.hour, d.minute)
            local name = (BNR:dayText(dt):gsub("%s%S+$", ""))
            if d.hour ~= page.hour or d.minute ~= page.minute then
                name = name .. " " .. BNR:clockText(dt)
            end
            if dt <= before then
                order = false
                name = "|cffff6060" .. name .. "|r"
            end
            before = dt
            table.insert(list, name)
        end
        page.preview:SetText(page.preview:GetText() .. ".  " .. T("Next days:") .. " |cffffd040" .. table.concat(list, ", ") .. "|r")
        if not order then
            problem = true
            page.preview:SetText(page.preview:GetText() .. "\n|cffff6060" .. T("Each day must come after the day before it.") .. "|r")
        elseif BNR:lockoutPeriod(before) ~= BNR:lockoutPeriod(t) then
            page.preview:SetText(page.preview:GetText() .. "\n|cffff6060" ..
                T("Some days are after the weekly reset: the bosses are back from then on.") .. "|r")
        end
    end
    page.saveButton:SetEnabled(not past and not problem)
    if teams > 1 then
        -- one short line: with 5 teams the page is full
        page.teamsInfo:SetText(T("%d teams of %d players. Officers split the teams; each leader invites their own team."):format(teams, raid.size))
    end
    if page.calendar:IsShown() then
        self:refreshCalendar()
    end
end

function UI:saveEditor()
    local page = self.pages.editor
    if not page.leaderLocked then
        local current = page.eventID and BNR:getEvent(page.eventID)
        local source = not page.eventID and page.continueFrom and BNR:getEvent(page.continueFrom) or nil
        local picked = chosenLeaders(page)
        for index = 1, page.teamCount or 1 do
            local chosen = picked[index]
            if not chosen then
                BNR:print(BNR.T((page.teamCount or 1) > 1 and "Pick a leader for this team." or "Pick a leader for this raid."))
                return
            end
            if not BNR:hasAddon(chosen) and not (current and BNR:isLeaderOf(current, chosen))
                and not (source and BNR:isLeaderOf(source, chosen)) then
                BNR:print(BNR.T("The leader must have BNR RTR installed."))
                return
            end
        end
    end
    local title = strtrim(page.titleBox:GetText() or "")
    if title == "" then
        title = BNR:raidInfo(page.raid).name
    end
    if page.multi and not page.eventID and #page.extra > 0 then
        -- a raid over several days: one raid per day, each going on from the day before (one lockout)
        local days = { { day = page.day, hour = page.hour, minute = page.minute } }
        for _, d in ipairs(page.extra) do
            table.insert(days, d)
        end
        local first, before
        for _, d in ipairs(days) do
            local dayEvent = BNR:saveEvent({
                raid = page.raid,
                title = title,
                time = BNR:makeTime(d.day, d.hour, d.minute),
                minGS = tonumber(page.gsBox:GetText()) or 0,
                lasts = page.lasts,
                leader = page.leaderLocked and BNR:me() or typedLeader(page),
                teams = page.leaderLocked and nil or page.teamCount,
                leaders = (not page.leaderLocked) and chosenLeaders(page) or nil,
                note = strtrim(((page.noteBox:GetText() or ""):gsub("[\r\n]+", " "))),
                continues = before and before.id or nil,
            })
            first = first or dayEvent
            before = dayEvent
        end
        BNR:print(BNR.T("Posted: %s, %d days from %s. The guild can sign up now."):format(title, #days, BNR:whenText(first.time)))
        page.multi, page.extra = false, {}
        self.selected = first.id
        self:resetPages()
        return
    end
    local event = BNR:saveEvent({
        id = page.eventID,
        raid = page.raid,
        title = title,
        time = BNR:makeTime(page.day, page.hour, page.minute),
        minGS = tonumber(page.gsBox:GetText()) or 0,
        lasts = page.lasts,
        -- raid leaders can't change the leader: their own new raids are theirs, an edit keeps it
        leader = page.leaderLocked and ((page.eventID and BNR:leaderOf(BNR:getEvent(page.eventID))) or BNR:me()) or typedLeader(page),
        teams = page.leaderLocked and nil or page.teamCount,
        leaders = (not page.leaderLocked) and chosenLeaders(page) or nil,
        note = strtrim(((page.noteBox:GetText() or ""):gsub("[\r\n]+", " "))),
        continues = (not page.eventID) and page.continueFrom or nil,
    })
    local source = (not page.eventID) and page.continueFrom and BNR:getEvent(page.continueFrom)
    if source and (page.inviteTeam:GetChecked() or page.inviteOthers:GetChecked()) then
        local asked = BNR:inviteBack(event, source, page.inviteTeam:GetChecked() and true or false,
            page.inviteOthers:GetChecked() and true or false)
        if asked > 0 then
            BNR:print(BNR.T("Asked %d member(s) again: they get the invitation letter (it can take a minute for everyone)."):format(asked))
        end
    end
    page.continueFrom = nil
    BNR:print((page.eventID and BNR.T("Saved: %s, %s.") or BNR.T("Posted: %s, %s. The guild can sign up now."))
        :format(event.title, BNR:whenText(event.time)))
    self.selected = event.id
    self:resetPages()
end

-- the raid page's height: the window's, plus what the extra days take; scrolled back into range
function UI:sizeEditor(grow)
    local page = self.pages and self.pages.editor
    local holder = page and page.holder
    if not holder then
        return
    end
    page.grow = grow or 0
    page:SetHeight(math.max(1, (holder:GetHeight() or 0) + page.grow))
    if page.scrollTo then
        holder:SetVerticalScroll(page.scrollTo)
        page.scrollTo = nil
    end
    local most = math.max(0, page.grow)
    if (holder:GetVerticalScroll() or 0) > most then
        holder:SetVerticalScroll(most)
    end
    self:paintEditorScroll()
end

function UI:paintEditorScroll()
    local page = self.pages and self.pages.editor
    local holder = page and page.holder
    if not holder then
        return
    end
    local view, total = holder:GetHeight() or 0, page:GetHeight() or 0
    local scrolls = total > view + 1 and view > 0
    holder.thumb:SetShown(scrolls)
    if scrolls then
        local size = math.max(20, view * view / total)
        local at = (holder:GetVerticalScroll() or 0) / (total - view)
        holder.thumb:ClearAllPoints()
        holder.thumb:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -1, -(view - size) * at)
        holder.thumb:SetHeight(size)
    end
end
