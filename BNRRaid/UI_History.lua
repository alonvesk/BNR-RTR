local _, BNR = ...

-- History pages (right side of the main window):
--   list of past raids (newest first): picture, name, day, leader, how many of the team came
--   one raid: everyone of the team and anyone who joined, came / didn't come / unknown, minutes in the group.
--   Nothing to click there (1.2.1, user: a click by mistake marked him as absent, for the whole guild).

local Style = BNR.Style
local UI = BNR.UI

local ROW_H = 44
local LINE_H = 22

local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t "
local NONE = "- "

local function T(text)
    return BNR.T(text)
end

-- "Boss 12/13", gold; green when all are down; "" when not known
local function bossText(entry)
    local down, total = BNR:historyBosses(entry)
    if not down then
        return ""
    end
    return (down == total and "|cff40ff40" or "|cffffd040") .. T("Boss %d/%d"):format(down, total) .. "|r"
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
local function newRaidRow(parent)
    local row = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    row:SetSize(524, ROW_H - 4)
    if row.SetBackdrop then
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                          insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        row:SetBackdropColor(0.08, 0.06, 0.04, 0.75)
        row:SetBackdropBorderColor(0.55, 0.42, 0.24, 0.9)
    end
    -- (1.1.11: no raid picture in the history, its name says it: only a spot the texts line up on)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(1, 30)
    row.icon:SetPoint("LEFT", 6, 0)
    row.title = BNR:newText(row, "GameFontNormal")
    row.title:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
    row.sub = BNR:newText(row, "GameFontHighlightSmall")
    row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 0)
    row.count = BNR:newText(row, "GameFontHighlight")
    row.count:SetPoint("TOPRIGHT", -12, -6) -- on the title's line, clear of the line under it
    row.count:SetJustifyH("RIGHT")
    row.title:SetPoint("TOPRIGHT", row.count, "TOPLEFT", -10, 1) -- (a long name is cut, never under the numbers)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if not self.entry then
            return
        end
        if button == "RightButton" then
            -- a small menu: "Delete from the history" (GM / officers), asked again before it goes
            if BNR:canDeleteHistory(self.entry) then
                BNR:hideTip()
                local entry = self.entry
                local title = entry.title or BNR:raidInfo(entry.raid).name
                UI:showMenu({ name = title }, {
                    { "|cffff6050" .. T("Delete from the history") .. "|r", function()
                        BNR:popup("BNRRAID_DELETE_HISTORY", "Delete |cffffd040%s|r (%s) from the history?\nIt goes for the whole guild and can't be undone.",
                            "Delete", "Cancel", nil, title, BNR:dayText(entry.time or 0), entry.id)
                    end },
                }, self)
            end
            return
        end
        UI:openPage("historyDetail", self.entry.id)
    end)
    row:SetScript("OnEnter", function(self)
        if self.entry and BNR:canDeleteHistory(self.entry) then
            BNR:showTip(self, "ANCHOR_RIGHT", nil, { { T("Click: who came"), 0.6, 0.6, 0.6 }, { T("Right-click: more"), 0.6, 0.6, 0.6 } })
        end
    end)
    row:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    return row
end

function UI:buildHistoryPage()
    local page = CreateFrame("Frame", nil, self.main.pageHost)
    self:pageHeader(page, "Raid history")
    page.info = BNR:newText(page, "GameFontHighlightSmall")
    page.info:SetPoint("TOPLEFT", 2, -40)
    page.info:SetPoint("RIGHT", 0, 0)
    page.info:SetJustifyH("LEFT")
    page.info:SetTextColor(0.85, 0.82, 0.7)
    page.info:SetText("The leader's addon notes who is in the raid group while the raid runs. When the raid ends (End raid, or 6 hours after the start) it shows up here.")
    local list = Style:inset(page)
    list:SetPoint("TOPLEFT", 0, -70)
    list:SetPoint("BOTTOMRIGHT", 0, 0)
    page.scroll, page.content = Style:scrollList(list, 528)
    page.scroll:SetPoint("TOPLEFT", 4, -4)
    page.scroll:SetPoint("BOTTOMRIGHT", -22, 4)
    page.rows = {}
    page.empty = BNR:newText(list, "GameFontDisable")
    page.empty:SetPoint("TOP", 0, -24)
    return page
end

function UI:showHistory()
    local page = self.pages.history
    if not page then
        return
    end
    local list = BNR:historyList()
    for index, entry in ipairs(list) do
        local row = page.rows[index] or newRaidRow(page.content)
        page.rows[index] = row
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)
        row.entry = entry
        row.title:SetText(entry.title or BNR:raidInfo(entry.raid).name) -- ("Removed at the weekly reset": inside the raid)
        row.sub:SetText(("%s %s   %s %s   %s %s"):format(BNR:dayText(entry.time or 0), BNR:clockText(entry.time or 0),
            T("Made by:"), entry.host or "-", T("Leader:"), entry.leader or "-"))
        local planned, came, unknown = BNR:historyCounts(entry)
        if entry.cancelledBy then
            row.count:SetText("|cffff4040" .. T("Cancelled by %s"):format(entry.cancelledBy) .. "|r")
        else
            row.count:SetText(unknown and ("|cff909090" .. T("not tracked") .. "|r") or T("%d came"):format(came) .. ("  |cffb0b0b0(%s %d)|r"):format(T("team"), planned))
            local bosses = bossText(entry)
            if bosses ~= "" then
                row.count:SetText(bosses .. "   " .. row.count:GetText())
            end
        end
        -- 1.1.11: played = green frame and tint, cancelled = red (the text says it too)
        if row.SetBackdropColor then
            if entry.cancelledBy then
                row:SetBackdropColor(0.2, 0.04, 0.04, 0.8)
                row:SetBackdropBorderColor(0.85, 0.22, 0.2, 0.95)
            else
                row:SetBackdropColor(0.04, 0.15, 0.05, 0.8)
                row:SetBackdropBorderColor(0.3, 0.8, 0.3, 0.95)
            end
        end
        row:Show()
    end
    for index = #list + 1, #page.rows do
        page.rows[index]:Hide()
    end
    page.scroll:SetContentHeight(#list * ROW_H)
    page.empty:SetText(#list == 0 and T("No raids in the history yet.") or "")
end

StaticPopupDialogs.BNRRAID_DELETE_HISTORY = {
    stillValid = function(id)
        return BNR:canDeleteHistory(BNR:historyStore()[id or ""])
    end,
    closeWhenInvalid = true,
    text = "", button1 = "Delete", button2 = "Cancel",
    OnAccept = function(_, id)
        local entry = BNR:historyStore()[id or ""]
        if entry and BNR:deleteHistory(entry) then
            BNR:print(BNR.T("%s was deleted from the history."):format(entry.title or "?"))
        end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

---------------------------------------------------------------------------
-- One raid
---------------------------------------------------------------------------
local function newLine(parent)
    local line = CreateFrame("Button", nil, parent)
    line:SetSize(524, LINE_H)
    line.stripe = line:CreateTexture(nil, "BACKGROUND")
    line.stripe:SetAllPoints()
    line.stripe:SetColorTexture(1, 1, 1, 0.04)
    line.role = line:CreateTexture(nil, "ARTWORK")
    line.role:SetSize(16, 16)
    line.role:SetPoint("LEFT", 4, 0)
    line.name = BNR:newText(line, "GameFontHighlightSmall")
    line.name:SetPoint("LEFT", 26, 0)
    line.name:SetWidth(170)
    line.name:SetJustifyH("LEFT")
    line.kind = BNR:newText(line, "GameFontHighlightSmall")
    line.kind:SetPoint("LEFT", 198, 0)
    line.kind:SetWidth(84)
    line.kind:SetJustifyH("LEFT")
    line.minutes = BNR:newText(line, "GameFontHighlightSmall")
    line.minutes:SetPoint("LEFT", 282, 0)
    line.minutes:SetWidth(54)
    line.minutes:SetJustifyH("RIGHT")
    line.state = BNR:newText(line, "GameFontHighlightSmall")
    line.state:SetPoint("LEFT", 352, 0)
    line.state:SetWidth(170)
    line.state:SetJustifyH("LEFT")
    line:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    line:SetScript("OnEnter", function(self)
        local entry = UI.historyEntry
        local member = entry and entry.members[self.key or ""]
        if not member then
            return
        end
        local came, total = BNR:attendanceOf(member.name)
        local lines = { { T("Came to %d of %d raids (last 60 days)"):format(came, total), 1, 1, 1 } }
        if member.from then
            lines[#lines + 1] = { T("Joined at %s, when the raid was already going."):format(BNR:clockText(member.from)), 1, 0.85, 0.45 }
        end
        if member.left then
            lines[#lines + 1] = { T("Left at %s, before the raid broke up."):format(BNR:clockText(member.left)), 1, 0.85, 0.45 }
        end
        BNR:showTip(self, "ANCHOR_RIGHT", member.name, lines)
    end)
    line:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    return line
end

function UI:buildHistoryDetailPage()
    local page = CreateFrame("Frame", nil, self.main.pageHost)
    self:pageHeader(page, "Raid history")
    page.icon = page:CreateTexture(nil, "ARTWORK") -- (1.1.11: no picture, a spot to line up on)
    page.icon:SetSize(1, 36)
    page.icon:SetPoint("TOPLEFT", 2, -38)
    page.info = BNR:newText(page, "GameFontHighlight")
    page.info:SetPoint("TOPLEFT", page.icon, "TOPRIGHT", 10, -2)
    page.info:SetPoint("RIGHT", 0, 0)
    page.info:SetJustifyH("LEFT")
    page.summary = BNR:newText(page, "GameFontHighlightSmall")
    page.summary:SetPoint("TOPLEFT", page.info, "BOTTOMLEFT", 0, -4)
    page.summary:SetJustifyH("LEFT")
    -- the bosses, behind it: names when hovered (user, 25 Dec)
    page.bosses = CreateFrame("Frame", nil, page)
    page.bosses:SetPoint("LEFT", page.summary, "RIGHT", 14, 0)
    page.bosses:SetSize(90, 16)
    page.bosses:EnableMouse(true)
    page.bosses.text = BNR:newText(page.bosses, "GameFontHighlightSmall")
    page.bosses.text:SetPoint("LEFT")
    page.bosses:SetScript("OnEnter", function(self)
        local down, _, list = BNR:historyBosses(UI.historyEntry)
        if not down then
            return
        end
        local lines = {}
        for index, boss in ipairs(list) do
            lines[index] = boss[2] and { CHECK .. boss[1], 0.25, 1, 0.25 } or { NONE .. boss[1], 0.6, 0.6, 0.6 }
        end
        BNR:showTip(self, "ANCHOR_BOTTOMRIGHT", self.text:GetText(), lines)
        BNR:solidTip() -- (it lies over the list)
    end)
    page.bosses:SetScript("OnLeave", function()
        BNR:hideTip()
    end)

    -- (user, 29 Dec) what dropped and where it went: officers only, 30 days
    page.lootLog = Style:button(page, "Loot log", 96, function()
        if UI.historyEntry then
            UI:showLootLog(UI.historyEntry.id)
        end
    end)
    page.lootLog:SetPoint("TOPRIGHT", -2, -58)
    page:HookScript("OnHide", function()
        if UI.lootLog then
            UI.lootLog:Close()
        end
    end)

    local header = CreateFrame("Frame", nil, page)
    header:SetPoint("TOPLEFT", 0, -84)
    header:SetSize(524, 16)
    for _, column in ipairs({ { "Name", 26, 170, "LEFT" }, { "In the team?", 198, 84, "LEFT" }, { "Minutes", 282, 54, "RIGHT" }, { "Came?", 352, 170, "LEFT" } }) do
        local text = BNR:newText(header, "GameFontNormalSmall")
        text:SetPoint("LEFT", column[2], 0)
        text:SetWidth(column[3])
        text:SetJustifyH(column[4])
        text:SetText(column[1])
    end
    local list = Style:inset(page)
    list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    list:SetPoint("BOTTOMRIGHT", 0, 0)
    page.scroll, page.content = Style:scrollList(list, 528)
    page.scroll:SetPoint("TOPLEFT", 4, -4)
    page.scroll:SetPoint("BOTTOMRIGHT", -22, 4)
    page.lines = {}
    return page
end

local function stateText(member, cancelled)
    if cancelled then
        return "|cff909090-|r"
    elseif member.attended == nil then
        return "|cff909090" .. T("Unknown") .. "|r"
    elseif member.attended then
        -- (user, 28 Dec) who joined later, who left earlier: the time, no red (nobody knows why)
        local from, left = member.from and BNR:clockText(member.from), member.left and BNR:clockText(member.left)
        local times = from and left and from .. " - " .. left or from and T("from %s"):format(from) or left and T("left %s"):format(left)
        return "|cff40ff40" .. T("Came") .. "|r" .. (times and "|cffffd873, " .. times .. "|r" or "")
    end
    return "|cffff4040" .. T("Didn't come") .. "|r"
end

function UI:showHistoryDetail(id)
    local page = self.pages.historyDetail
    local entry = BNR:historyStore()[id or ""]
    if entry and entry.deleted then
        entry = nil -- taken out of the history meanwhile
    end
    self.historyEntry = entry
    if not page or not entry then
        return
    end
    page.heading:SetText(entry.title or BNR:raidInfo(entry.raid).name)
    page.info:SetText(("%s %s   %s %s   %s %s"):format(BNR:dayText(entry.time or 0), BNR:clockText(entry.time or 0),
        T("Made by:"), entry.host or "-", T("Leader:"), entry.leader or "-"))
    local planned, came, unknown = BNR:historyCounts(entry)
    if entry.cancelledBy then
        page.summary:SetText("|cffff4040" .. T("Cancelled by %s"):format(entry.cancelledBy) .. "|r"
            .. (entry.cancelledAt and ("  |cffb0b0b0(" .. BNR:dayText(entry.cancelledAt) .. " " .. BNR:clockText(entry.cancelledAt) .. ")|r") or ""))
    else
        page.summary:SetText(unknown and T("Not tracked: the leader wasn't online, or the team never went into this raid.")
            or T("%d came, %d in the team"):format(came, planned))
    end
    if entry.autoRemoved then
        page.summary:SetText((page.summary:GetText() or "") .. "   |cffff9933" .. T("Removed at the weekly reset") .. "|r")
    end
    local bosses = bossText(entry)
    page.bosses.text:SetText(bosses)
    page.bosses:SetWidth(math.max(20, page.bosses.text:GetStringWidth() or 0))
    page.bosses:SetShown(bosses ~= "")
    page.lootLog:SetShown(not entry.cancelledBy and BNR:seesReceivers() and (entry.time or 0) >= BNR:now() - BNR.LOOT_KEEP)

    local list = {}
    for key, member in pairs(entry.cancelledBy and {} or entry.members) do -- (a cancelled raid: no list, 1.1.11)
        member.key = key
        table.insert(list, member)
    end
    table.sort(list, function(a, b)
        if (a.attended == true) ~= (b.attended == true) then
            return a.attended == true
        end
        if a.planned ~= b.planned then
            return a.planned
        end
        return (a.name or "") < (b.name or "")
    end)
    for index, member in ipairs(list) do
        local line = page.lines[index] or newLine(page.content)
        page.lines[index] = line
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -(index - 1) * LINE_H)
        line.key = member.key
        line.stripe:SetShown(index % 2 == 0)
        Style:setRoleIcon(line.role, member.role or "DAMAGER")
        line.name:SetText(BNR:colorName(member.name, member.class))
        line.kind:SetText(member.planned and T("Team") or ("|cffb0b0b0" .. T("Joined") .. "|r"))
        line.minutes:SetText(member.minutes and member.minutes > 0 and member.minutes or "-")
        line.state:SetText(stateText(member, entry.cancelledBy ~= nil))
        line:Show()
    end
    for index = #list + 1, #page.lines do
        page.lines[index]:Hide()
    end
    page.scroll:SetContentHeight(#list * LINE_H)
end

BNR:onRefresh(function()
    local top = UI.pageStack and UI.pageStack[#UI.pageStack]
    if top and top.name == "history" and UI.pages.history and UI.pages.history:IsShown() then
        UI:showHistory()
    elseif top and top.name == "historyDetail" and UI.pages.historyDetail and UI.pages.historyDetail:IsShown() then
        UI:showHistoryDetail(top.arg)
    end
end)
