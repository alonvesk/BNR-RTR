local _, BNR = ...

-- Team page: on the left the members who said yes, with tabs "Confirmed" / "Bench"; on the right the team(s),
-- with a tab per team (a raid can run as up to 5 teams, each with its leader on top).
-- Who arranges (officers; in a one-team raid also its maker and leader): drag a name onto a column or a tab,
-- or right-click it. A team holds at most the raid's size. A team's leader in a raid of several teams only
-- invites their team and gives the lead. Everyone else sees the same page without dragging.

local Style = BNR.Style
local UI = BNR.UI

local CARD_H = 20
local POOL_W, TEAM_W = 264, 284
local GAP = 8

local function T(text)
    return BNR.T(text)
end

local function event()
    return BNR:getEvent(UI.teamsEvent)
end

local STATE_EDGE = {
    signed = { 0.5, 0.75, 1 }, pending = { 1, 0.6, 0.2 }, confirmed = { 0.25, 1, 0.25 },
    declined = { 1, 0.25, 0.25 }, bench = { 0.9, 0.9, 0.9 },
}

---------------------------------------------------------------------------
-- Name cards
---------------------------------------------------------------------------
local function newCard(parent, width)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(width, CARD_H - 2)
    card.bg = card:CreateTexture(nil, "BACKGROUND")
    card.bg:SetAllPoints()
    card.bg:SetColorTexture(0.12, 0.09, 0.06, 0.85)
    card.edge = card:CreateTexture(nil, "BORDER")
    card.edge:SetPoint("TOPLEFT")
    card.edge:SetPoint("BOTTOMLEFT")
    card.edge:SetWidth(3)
    card.role = card:CreateTexture(nil, "ARTWORK")
    card.role:SetSize(16, 16)
    card.role:SetPoint("LEFT", 5, 0)
    card.name = BNR:newText(card, "GameFontHighlightSmall")
    card.name:SetPoint("LEFT", card.role, "RIGHT", 4, 0)
    card.name:SetPoint("RIGHT", -66, 0)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)
    card.gs = BNR:newText(card, "GameFontHighlightSmall")
    card.gs:SetPoint("RIGHT", -18, 0)
    card.gs:SetJustifyH("RIGHT")
    card.dot = card:CreateTexture(nil, "OVERLAY")
    card.dot:SetPoint("RIGHT", -5, 0)
    card.inGroup = UI.groupCheck(card)
    card.inGroup:SetPoint("RIGHT", -50, 0)
    card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnMouseDown", function(self)
        self.pressX, self.pressY = GetCursorPosition() -- where the name was grabbed
    end)

    card:SetScript("OnClick", function(self, button)
        if not self.entry then
            return
        end
        local ev = event()
        -- the menu: who arranges; a team's leader for their own team (invite to group, gear)
        if button == "RightButton" and ev and (BNR:canArrange(ev) or BNR:canLeadTeam(ev, BNR:teamOf(ev, self.entry.name))) then
            UI:cardMenu(self)
        end
    end)
    card:SetScript("OnDoubleClick", function(self, button)
        if self.entry and button ~= "RightButton" then
            UI:showGearWindow(self.entry)
        end
    end)
    card:SetScript("OnDragStart", function(self)
        local ev = event()
        if self.entry and ev and BNR:canMovePerson(ev, self.entry.name) then
            UI:startDrag(self)
        end
    end)
    card:SetScript("OnDragStop", function()
        UI:stopDrag()
    end)
    card:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry then
            return
        end
        local lines = UI.specLines and UI.specLines(entry) or {}
        table.insert(lines, { T("iLvl %d  -  GS %d"):format(entry.ilvl or 0, entry.gs or 0), 1, 1, 1 })
        if UI.addWearingLine then
            UI.addWearingLine(lines, entry)
        end
        table.insert(lines, { BNR:stateText(BNR:stateOf(event(), entry)), 1, 1, 1 })
        if entry.guest then
            table.insert(lines, { "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14:14|t " .. T("Not in the guild"), 1, 0.7, 0.1 })
        end
        if entry.fromGroup then
            table.insert(lines, { T("Added by the leader from the group"), 0.7, 0.7, 0.7 })
        end
        if entry.note and entry.note ~= "" then
            table.insert(lines, { "\"" .. entry.note .. "\"", 0.8, 0.8, 0.6, true })
        end
        table.insert(lines, { BNR:isOnline(entry.name) and "|cff40ff40" .. T("Online") .. "|r" or "|cff909090" .. T("Offline") .. "|r", 1, 1, 1 })
        -- the bosses of this raid they already killed this week (against their team, or the team tab open now)
        local ev = event()
        if ev then
            local team = BNR:teamOf(ev, entry.name)
            if not BNR:isTeam(ev, team) then
                team = UI.teams and UI.teams.teamTab or 1
            end
            for _, line in ipairs(BNR:lockoutLines(ev, entry.name, team)) do
                table.insert(lines, line)
            end
        end
        if ev and BNR:canMovePerson(ev, entry.name) then
            table.insert(lines, { T("Drag: move between the columns"), 0.6, 0.6, 0.6 })
            table.insert(lines, { T("Right-click: team / bench / gear"), 0.6, 0.6, 0.6 })
        end
        table.insert(lines, { T("Double-click: view gear"), 0.6, 0.6, 0.6 })
        BNR:showTip(self, "ANCHOR_RIGHT", entry.name, lines)
    end)
    card:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    return card
end

local function paintCard(card, entry, ev)
    card.entry = entry
    Style:setRoleIcon(card.role, entry.role or "DAMAGER")
    local crown = BNR:isLeaderOf(ev, entry.name) and "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:12:12|t " or ""
    local warn = entry.guest and " |TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:13:13|t" or ""
    card.name:SetText(crown .. BNR:colorName(entry.name, entry.class) .. warn)
    UI.setOnlineDot(card.dot, BNR:isOnline(entry.name))
    card.inGroup:SetShown(BNR:inMyGroup(entry.name))
    local low = (ev.minGS or 0) > 0 and (entry.gs or 0) < ev.minGS
    card.gs:SetText(low and ("|cffff6060" .. (entry.gs or 0) .. "|r") or BNR:gsText(entry.gs))
    local state = BNR:stateOf(ev, entry)
    local edge = STATE_EDGE[state] or STATE_EDGE.signed
    card.edge:SetColorTexture(edge[1], edge[2], edge[3], 1)
    -- said no or offline: a little faded
    card:SetAlpha((state == "declined" or not BNR:isOnline(entry.name)) and 0.6 or 1)
end

---------------------------------------------------------------------------
-- Columns (drop zones)
---------------------------------------------------------------------------
local function newColumn(parent, width, team)
    local column = Style:inset(parent)
    column:SetWidth(width)
    column.team = team
    column.bar = Style:sectionBar(parent, width, 24)
    column.bar:SetPoint("BOTTOMLEFT", column, "TOPLEFT", 0, 82)
    column.sub = BNR:newText(parent, "GameFontHighlight")
    column.sub:SetPoint("TOPLEFT", column.bar, "BOTTOMLEFT", 4, -5)
    column.sub:SetPoint("RIGHT", column.bar, "RIGHT", -4, 0)
    column.sub:SetJustifyH("LEFT")
    column.sub:SetWordWrap(false)
    column.scroll, column.content = Style:scrollList(column, width - 28)
    column.scroll:SetPoint("TOPLEFT", 5, -5)
    column.scroll:SetPoint("BOTTOMRIGHT", -22, 5)
    column.cards = {}
    column.glow = column:CreateTexture(nil, "OVERLAY")
    column.glow:SetPoint("TOPLEFT", 3, -3)
    column.glow:SetPoint("BOTTOMRIGHT", -3, 3)
    column.glow:SetColorTexture(1, 0.82, 0, 0.12)
    column.glow:Hide()
    return column
end

-- tanks / healers / DPS
local function roleLine(counts)
    return ("%s %d   %s %d   %s %d"):format(UI.roleIconString("TANK", 18), counts.TANK, UI.roleIconString("HEALER", 18), counts.HEALER,
        UI.roleIconString("DAMAGER", 18), counts.DAMAGER)
end

-- Bench button at the end of a name in the Confirmed / Bench column (who arranges only):
-- Confirmed tab: orange bench = put on the bench. Bench tab: the same bench with a red X = back to Confirmed.
local function benchButton(card)
    if card.benchButton then
        return card.benchButton
    end
    local button = CreateFrame("Button", nil, card, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(20, 18)
    button:SetPoint("RIGHT", -1, 0)
    if button.SetBackdrop then
        button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
                             insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        button:SetBackdropColor(0, 0, 0, 0.6)
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(14, 14)
    button.icon:SetPoint("CENTER")
    button.icon:SetTexture(BNR.MEDIA .. "Bench")
    button.cross = button:CreateTexture(nil, "OVERLAY")
    button.cross:SetSize(11, 11)
    button.cross:SetPoint("TOPRIGHT", 3, 3)
    button.cross:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button:SetScript("OnClick", function(self)
        local ev = event()
        local entry = card.entry
        if ev and entry then
            BNR:assign(ev, entry.name, self.onBench and BNR.INVITED or BNR.BENCH)
        end
    end)
    button:SetScript("OnEnter", function(self)
        BNR:showTip(self, "ANCHOR_RIGHT", T(self.onBench and "Take off the bench" or "Bench"),
            { T(self.onBench and "Back to Confirmed." or "Standby: they get a notice that they are on the bench.") })
    end)
    button:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    card.benchButton = button
    return button
end

-- with the bench button the name, GearScore and dot move left to make room
local function layoutCard(card, withBench, onBench)
    local shift = withBench and 22 or 0
    card.name:SetPoint("RIGHT", -66 - shift, 0)
    card.gs:SetPoint("RIGHT", -18 - shift, 0)
    card.dot:SetPoint("RIGHT", -5 - shift, 0)
    card.inGroup:SetPoint("RIGHT", -50 - shift, 0)
    if withBench then
        local button = benchButton(card)
        button.onBench = onBench
        if button.SetBackdropBorderColor then
            button:SetBackdropBorderColor(0.55, 0.55, 0.55, 1)
        end
        button.cross:SetShown(onBench and true or false)
        button:Show()
    elseif card.benchButton then
        card.benchButton:Hide()
    end
end

local function fillColumn(column, list, ev)
    -- the bench button: in the Confirmed tab (to the bench) and the Bench tab (with an X: back to Confirmed)
    local withBench = UI.teams and column == UI.teams.pool and BNR:canArrange(ev)
    for index, entry in ipairs(list) do
        local card = column.cards[index] or newCard(column.content, column.content:GetWidth())
        column.cards[index] = card
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 0, -(index - 1) * CARD_H)
        layoutCard(card, withBench, BNR:teamOf(ev, entry.name) == BNR.BENCH)
        paintCard(card, entry, ev)
        card:Show()
    end
    for index = #list + 1, #column.cards do
        column.cards[index]:Hide()
        column.cards[index].entry = nil
    end
    column.scroll:SetContentHeight(#list * CARD_H)
end

-- Tabs on top of a column (where its title bar was). Each tab is also a drop zone.
local function setTabLook(tab, selected)
    if tab.SetBackdrop then
        tab:SetBackdropColor(selected and 0.32 or 0.12, selected and 0.22 or 0.09, selected and 0.06 or 0.05, 0.95)
        tab:SetBackdropBorderColor(selected and 1 or 0.55, selected and 0.82 or 0.42, selected and 0 or 0.24, 1)
    end
    tab.text:SetTextColor(selected and 1 or 0.75, selected and 0.82 or 0.7, selected and 0 or 0.55)
end

UI.setTabLook = setTabLook

local function newTabs(parent, column, count, onPick)
    column.tabs = column.tabs or {}
    local width = column:GetWidth()
    local each = (width - (count - 1) * 3) / count
    for index = 1, math.max(count, #column.tabs) do
        local tab = column.tabs[index]
        if not tab and index <= count then
            tab = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
            tab:SetHeight(24)
            if tab.SetBackdrop then
                tab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                                  insets = { left = 2, right = 2, top = 2, bottom = 2 } })
            end
            tab.text = BNR:newText(tab, "GameFontNormal")
            tab.text:SetPoint("CENTER", 0, 0)
            tab.text:SetWordWrap(false)
            tab:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
            tab.glow = tab:CreateTexture(nil, "OVERLAY")
            tab.glow:SetAllPoints()
            tab.glow:SetColorTexture(1, 0.82, 0, 0.25)
            tab.glow:Hide()
            -- the team I lead: a crown at the right end of its tab
            tab.crown = tab:CreateTexture(nil, "OVERLAY")
            tab.crown:SetSize(14, 14)
            tab.crown:SetPoint("RIGHT", -5, 0)
            tab.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
            tab.crown:Hide()
            tab:SetScript("OnClick", function(self)
                onPick(self.index)
            end)
            column.tabs[index] = tab
        end
        if tab then
            tab.index = index
            tab:SetShown(index <= count)
            if index <= count then
                tab:ClearAllPoints()
                tab:SetWidth(each)
                tab:SetPoint("BOTTOMLEFT", column, "TOPLEFT", (index - 1) * (each + 3), 82)
                tab.text:SetWidth(each - 6)
            end
        end
    end
end

-- the raid's leader, above the team. Click: whisper them.
local function newLeaderBox(parent, column)
    local box = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetHeight(28)
    box:SetPoint("BOTTOMLEFT", column, "TOPLEFT", 0, 30)
    box:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", 0, 30)
    if box.SetBackdrop then
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                          insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        box:SetBackdropColor(0.22, 0.16, 0.05, 0.9)
        box:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    end
    box.crown = box:CreateTexture(nil, "ARTWORK")
    box.crown:SetSize(16, 16)
    box.crown:SetPoint("LEFT", 8, 0)
    box.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    box.label = BNR:newText(box, "GameFontNormalSmall")
    box.label:SetPoint("LEFT", box.crown, "RIGHT", 4, 0)
    box.label:SetText("Leader:")
    box.name = BNR:newText(box, "GameFontHighlight")
    box.name:SetPoint("LEFT", box.label, "RIGHT", 6, 0)
    box.name:SetPoint("RIGHT", -22, 0)
    box.name:SetJustifyH("LEFT")
    box.name:SetWordWrap(false)
    box.dot = box:CreateTexture(nil, "OVERLAY")
    box.dot:SetPoint("RIGHT", -9, 0)
    box:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    box:SetScript("OnClick", function(self)
        if self.leader then
            UI:whisper(self.leader)
        end
    end)
    box:SetScript("OnEnter", function(self)
        if self.leader then
            BNR:showTip(self, "ANCHOR_TOP", self.leader, {
                { BNR:isOnline(self.leader) and "|cff40ff40" .. T("Online") .. "|r" or "|cff909090" .. T("Offline") .. "|r", 1, 1, 1 },
                { T("Click: whisper the leader"), 0.6, 0.6, 0.6 },
            })
        end
    end)
    box:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    column.leaderBox = box

    -- the team's average GearScore, in its own small bar under the leader
    local gs = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    gs:SetHeight(22)
    gs:SetPoint("BOTTOMLEFT", column, "TOPLEFT", 0, 4)
    gs:SetPoint("BOTTOMRIGHT", column, "TOPRIGHT", 0, 4)
    if gs.SetBackdrop then
        gs:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
                         insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        gs:SetBackdropColor(0.08, 0.06, 0.04, 0.85)
        gs:SetBackdropBorderColor(0.55, 0.42, 0.24, 0.9)
    end
    gs.label = BNR:newText(gs, "GameFontNormalSmall")
    gs.label:SetPoint("LEFT", 9, 0)
    gs.value = BNR:newText(gs, "GameFontHighlightSmall")
    gs.value:SetPoint("LEFT", gs.label, "RIGHT", 6, 0)
    column.gsBar = gs
    return box
end

function UI:whisper(name)
    local member = BNR:guildMember(name)
    local target = (member and member.raw) or name
    if ChatFrame_SendTell then
        pcall(ChatFrame_SendTell, target)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then
        pcall(ChatFrameUtil.SendTell, target)
    end
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function UI:buildTeamsPage()
    local page = CreateFrame("Frame", nil, self.main.pageHost)
    self.teams = page
    self:pageHeader(page, "Team")

    page.info = BNR:newText(page, "GameFontHighlight")
    page.info:SetPoint("TOPLEFT", 2, -40)
    page.info:SetJustifyH("LEFT")
    page.hint = BNR:newText(page, "GameFontDisableSmall")
    page.hint:SetPoint("TOPLEFT", page.info, "BOTTOMLEFT", 0, -5)
    page.hint:SetJustifyH("LEFT")

    page.pool = newColumn(page, POOL_W, BNR.INVITED) -- said yes, not placed yet (tab "Confirmed") or the bench (tab "Bench")
    page.pool:SetPoint("TOPLEFT", 0, -176)
    page.pool:SetPoint("BOTTOM", 0, 34)
    page.pool.bar:Hide()
    page.poolTab = BNR.INVITED
    -- where the teams have their leader box: "Online only" for the sign-up list
    page.onlineOnly = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
    page.onlineOnly:SetSize(22, 22)
    page.onlineOnly:SetPoint("BOTTOMLEFT", page.pool, "TOPLEFT", 2, 32)
    page.onlineOnly.label = BNR:newText(page.onlineOnly, "GameFontHighlightSmall")
    page.onlineOnly.label:SetPoint("LEFT", page.onlineOnly, "RIGHT", 2, 0)
    page.onlineOnly.label:SetText("Online only")
    page.onlineOnly:SetScript("OnClick", function()
        UI:refreshTeams()
    end)
    newTabs(page, page.pool, 2, function(index)
        page.poolTab = index == 2 and BNR.BENCH or BNR.INVITED
        UI:refreshTeams()
    end)
    page.team = newColumn(page, TEAM_W, BNR.TEAM)
    page.team:SetPoint("TOPLEFT", page.pool, "TOPRIGHT", GAP, 0)
    page.team:SetPoint("BOTTOM", page.pool, "BOTTOM")
    page.team.bar:Hide()
    page.teamTab = 1
    newLeaderBox(page, page.team)

    page.autoButton = Style:button(page, "Auto-fill", 96, function()
        UI:toggleFillBox()
    end)
    page.autoButton:SetPoint("BOTTOMLEFT", 0, 4)
    Style:tooltip(page.autoButton, "Auto-fill", { "Pick how many tanks, healers and DPS you want, then fill the team",
        "from the team and the sign-up list, highest GearScore first.",
        "Members who are offline or said No are left out (you can still add them by hand).",
        "Too many of a role: the lowest GearScore goes back to the sign-up list. The leader always stays in.",
        "Everyone newly added gets the message to confirm." })
    page.clearButton = Style:button(page, "Clear", 70, function()
        local ev = event()
        if ev then BNR:clearTeams(ev) end
    end)
    page.clearButton:SetPoint("LEFT", page.autoButton, "RIGHT", 4, 0)
    Style:tooltip(page.clearButton, "Clear", { "Everyone in the teams goes back to Confirmed (the bench stays)." })
    page.inviteButton = Style:button(page, "Invite All", 116, function()
        local ev = event()
        if ev then BNR:inviteTeam(ev, page.teamTab) end
    end)
    page.inviteButton:SetPoint("LEFT", page.clearButton, "RIGHT", 4, 0)
    Style:tooltip(page.inviteButton, "Invite All", { "Invite everyone of the team who is online into your group (it becomes a raid by itself).",
        "Members who said No are left out.",
        "Players already in your group go into the team, as confirmed (not signed up yet: signed up for them).",
        "Players from outside the guild go into the team only, marked as not in the guild." })
    page.promoteButton = Style:button(page, "Give lead", 96, function()
        local ev = event()
        if ev then BNR:promoteLeader(ev, page.teamTab) end
    end)
    page.promoteButton:SetPoint("LEFT", page.inviteButton, "RIGHT", 4, 0)

    Style:tooltip(page.promoteButton, "Give lead", { "Make the team's leader the group leader (they must be in your group)." })

    page:SetScript("OnShow", function()
        BNR:requestGuildRoster()
    end)
    page:SetScript("OnHide", function()
        if page.fillBox then page.fillBox:Hide() end
        UI:stopDrag(true)
        if UI.menu then UI.menu:Hide() end
    end)
    return page
end

function UI:showTeams(eventID)
    if self.teamsEvent ~= eventID and self.teams then
        -- a new raid: show the team I lead (or team 1) and the confirmed list
        local ev = BNR:getEvent(eventID)
        self.teams.teamTab = (ev and BNR:leaderTeam(ev, BNR:me())) or 1
        self.teams.poolTab = BNR.INVITED
    end
    self.teamsEvent = eventID
    self:refreshTeams()
end

function UI:refreshTeams()
    local page = self.teams
    if not page or not page:IsShown() or self.dragging then
        return
    end
    local ev = event()
    if not ev then
        UI:resetPages()
        return
    end
    local manage = BNR:canManageNow(ev) -- (1.1.12: an ended raid is view-only, for everyone)
    local size = BNR:raidSize(ev)
    local teams = BNR:teamCount(ev)
    if page.teamTab > teams then
        page.teamTab = 1
    end
    local tab = page.teamTab
    page.heading:SetText(T("%s - Team"):format(ev.title))
    page.info:SetText(("%s  |cffb0b0b0%s|r"):format(BNR:whenText(ev.time), BNR:countdown(ev.time))
        .. ((ev.minGS or 0) > 0 and ("   |cffffd040" .. T("Min GS: %d") .. "|r"):format(ev.minGS) or ""))
    local hint
    if BNR:isLocked(ev) then
        hint = T("Raid ended: view only. The team can't be changed any more.")
    elseif manage then
        hint = teams > 1 and T("Drag names onto a column or a tab. Each team holds %d players."):format(size)
            or T("Drag names between the columns. The team holds %d players."):format(size)
    elseif teams > 1 and BNR:leaderTeam(ev, BNR:me()) then
        hint = T("You arrange your own team (team %d): drag names onto it. Each team holds %d players."):format(BNR:leaderTeam(ev, BNR:me()), size)
    elseif teams > 1 then
        hint = T("Officers set up the teams. Leaders invite their own team.")
    else
        hint = T("Only the raid's leader and officers can change the team.")
    end
    page.hint:SetText(hint)

    -- left: Confirmed / Bench
    local function online(list)
        if not page.onlineOnly:GetChecked() then
            return list
        end
        local out = {}
        for _, entry in ipairs(list) do
            if BNR:isOnline(entry.name) then
                table.insert(out, entry)
            end
        end
        return out
    end
    local confirmed = online(BNR:confirmedPool(ev))
    local bench = online(BNR:membersOf(ev, BNR.BENCH))
    local pool = page.poolTab == BNR.BENCH and bench or confirmed
    page.pool.team = page.poolTab
    page.pool.tabs[1].team, page.pool.tabs[2].team = BNR.INVITED, BNR.BENCH
    page.pool.tabs[1].text:SetText(T("Confirmed (%d)"):format(#confirmed))
    page.pool.tabs[2].text:SetText(T("Bench (%d)"):format(#bench))
    setTabLook(page.pool.tabs[1], page.poolTab ~= BNR.BENCH)
    setTabLook(page.pool.tabs[2], page.poolTab == BNR.BENCH)
    page.pool.sub:SetText(roleLine(BNR:roleCounts(pool)))
    fillColumn(page.pool, pool, ev)

    -- right: the team(s)
    newTabs(page, page.team, teams, function(index)
        page.teamTab = index
        UI:refreshTeams()
    end)
    local myTeam = BNR:leaderTeam(ev, BNR:me())
    for index = 1, teams do
        local t = page.team.tabs[index]
        local count = #BNR:membersOf(ev, index)
        t.team = index
        local mine = index == myTeam
        t.crown:SetShown(mine)
        t.text:ClearAllPoints()
        t.text:SetPoint("CENTER", mine and -7 or 0, 0)
        local full = count >= size and "|cff40ff40" or "|cffffffff"
        if teams == 1 then
            t.text:SetText(("%s  %s(%d/%d)|r"):format(T("Team"), full, count, size))
        elseif teams <= 3 then
            t.text:SetText(("%s %d  %s%d/%d|r"):format(T("Team"), index, full, count, size))
        else
            t.text:SetText(("%d  %s%d/%d|r"):format(index, full, count, size))
        end
        setTabLook(t, index == tab)
    end
    local team = BNR:membersOf(ev, tab)
    -- the team's leader always first
    local tabLeader = BNR:leaderOf(ev, tab)
    for index, entry in ipairs(team) do
        if tabLeader and BNR:sameName(entry.name, tabLeader) then
            table.insert(team, 1, table.remove(team, index))
            break
        end
    end
    page.team.team = tab
    local teamCounts = BNR:roleCounts(team)
    page.team.sub:SetText((teams > 1 and ("|cffffd040" .. T("Team %d"):format(tab) .. "|r   ") or "") .. roleLine(teamCounts))
    page.team.gsBar.label:SetText(T("Team GS:"))
    page.team.gsBar.value:SetText(#team > 0 and BNR:gsText(teamCounts.avgGS) or "-")
    fillColumn(page.team, team, ev)
    local box = page.team.leaderBox
    local leader = BNR:leaderOf(ev, tab)
    box.leader = leader
    local entry = ev.signups[BNR:nameKey(leader) or ""]
    local member = BNR:guildMember(leader)
    box.name:SetText(leader and BNR:colorName(leader, (entry and entry.class) or (member and member.class)) or "-")
    UI.setOnlineDot(box.dot, leader and BNR:isOnline(leader))

    for _, button in ipairs({ page.autoButton, page.clearButton }) do
        button:SetShown(manage)
    end
    -- Invite All / Give lead: who arranges, and the leader of the team on screen
    local leads = BNR:canLeadTeam(ev, tab)
    page.inviteButton:SetShown(leads)
    page.promoteButton:SetShown(leads)
    page.inviteButton:ClearAllPoints()
    if manage then
        page.inviteButton:SetPoint("LEFT", page.clearButton, "RIGHT", 4, 0)
    else
        page.inviteButton:SetPoint("BOTTOMLEFT", 0, 4)
    end
end

BNR:onRefresh(function()
    UI:refreshTeams()
end)

---------------------------------------------------------------------------
-- Drag & drop
---------------------------------------------------------------------------
local function dragGhost()
    if UI.ghost then
        return UI.ghost
    end
    local ghost = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ghost:SetSize(190, 18)
    ghost:SetFrameStrata("TOOLTIP")
    if ghost.SetBackdrop then
        ghost:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                            insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        ghost:SetBackdropColor(0.2, 0.14, 0.06, 0.95)
        ghost:SetBackdropBorderColor(1, 0.82, 0, 1)
    end
    ghost.role = ghost:CreateTexture(nil, "ARTWORK")
    ghost.role:SetSize(16, 16)
    ghost.role:SetPoint("LEFT", 5, 0)
    ghost.text = BNR:newText(ghost, "GameFontHighlightSmall")
    ghost.text:SetPoint("LEFT", ghost.role, "RIGHT", 4, 0)
    ghost.gs = BNR:newText(ghost, "GameFontHighlightSmall")
    ghost.gs:SetPoint("RIGHT", -18, 0)
    ghost:Hide()
    UI.ghost = ghost
    return ghost
end

local function dropZones()
    local page = UI.teams
    local zones = { page.pool, page.team }
    for _, column in ipairs({ page.pool, page.team }) do
        for _, tab in ipairs(column.tabs or {}) do
            if tab:IsShown() then
                table.insert(zones, tab)
            end
        end
    end
    return zones
end

function UI:startDrag(card)
    local ghost = dragGhost()
    self.dragging = card.entry
    BNR:hideTip()
    Style:setRoleIcon(ghost.role, card.entry.role or "DAMAGER")
    ghost.text:SetText(BNR:colorName(card.entry.name, card.entry.class))
    ghost.gs:SetText(card.gs:GetText() or "")
    -- the dragged name looks like the card and stays under the mouse exactly where it was grabbed
    local cardScale = card:GetEffectiveScale()
    ghost:SetScale(cardScale / UIParent:GetEffectiveScale())
    ghost:SetSize(card:GetWidth(), card:GetHeight())
    local pressX, pressY = card.pressX, card.pressY
    if not pressX then
        pressX, pressY = GetCursorPosition()
    end
    local offsetX = pressX / cardScale - (card:GetLeft() or 0)
    local offsetY = (card:GetTop() or 0) - pressY / cardScale
    ghost:Show()
    card:SetAlpha(0.3)
    self.dragCard = card
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local scale = self:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - offsetX, y / scale + offsetY)
        for _, zone in ipairs(dropZones()) do
            zone.glow:SetShown(zone:IsMouseOver())
        end
    end)
end

function UI:stopDrag(cancel)
    local entry = self.dragging
    if not entry then
        return
    end
    self.dragging = nil
    local ghost = dragGhost()
    ghost:SetScript("OnUpdate", nil)
    ghost:Hide()
    if self.dragCard then
        self.dragCard:SetAlpha(1)
        self.dragCard = nil
    end
    local target
    for _, zone in ipairs(dropZones()) do
        if not cancel and zone:IsMouseOver() then
            target = zone.team -- a tab wins over the column under it (tabs come later in the list)
        end
        zone.glow:Hide()
    end
    local ev = event()
    if ev and target ~= nil then
        if BNR:canMoveTo(ev, entry.name, target) then
            BNR:assign(ev, entry.name, target) -- says so when the team is full
        else
            local text = BNR.TC(BNR.T("You can only arrange your own team."))
            if UIErrorsFrame and UIErrorsFrame.AddMessage then
                UIErrorsFrame:AddMessage(text, 1, 0.15, 0.15, 1)
            else
                BNR:print(text)
            end
        end
    end
    self:refreshTeams()
end

---------------------------------------------------------------------------
-- Right-click menu
---------------------------------------------------------------------------
local function menuFrame()
    if UI.menu then
        return UI.menu
    end
    local menu = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    if menu.SetBackdrop then
        menu:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                           tile = true, tileSize = 16, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        menu:SetBackdropColor(0.07, 0.05, 0.03, 0.96)
        menu:SetBackdropBorderColor(0.85, 0.68, 0.3, 1)
    end
    menu.title = BNR:newText(menu, "GameFontNormalSmall")
    menu.title:SetPoint("TOPLEFT", 10, -8)
    menu.items = {}
    menu:SetScript("OnUpdate", function(self, elapsed)
        -- closes itself shortly after the mouse leaves it
        if self:IsMouseOver(8, -8, -8, 8) then
            self.away = 0
        else
            self.away = (self.away or 0) + elapsed
            if self.away > 0.8 then
                self:Hide()
            end
        end
    end)
    -- a click anywhere else closes it too
    menu:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    menu:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    menu:SetScript("OnEvent", function(self)
        if self:IsShown() and not self:IsMouseOver() then
            self:Hide()
        end
    end)
    menu:Hide()
    UI.menu = menu
    return menu
end

function UI:cardMenu(card)
    local ev = event()
    local entry = card.entry
    if not ev or not entry then
        return
    end
    local team = BNR:teamOf(ev, entry.name)
    local options = {}
    local teams = BNR:teamCount(ev)
    local manage = BNR:canManageNow(ev)
    local leader = BNR:isLeaderOf(ev, entry.name)
    -- officers: any team; a team's leader: their own team only
    for index = 1, teams do
        if team ~= index and BNR:canMoveTo(ev, entry.name, index) then
            local text = teams > 1 and T("Add to team %d"):format(index) or T("Add to team")
            table.insert(options, { "|cff60ff60+|r " .. text, function() BNR:assign(ev, entry.name, index) end })
        end
    end
    if team ~= BNR.BENCH and not leader and BNR:canMoveTo(ev, entry.name, BNR.BENCH) then
        table.insert(options, { T("Move to Bench"), function() BNR:assign(ev, entry.name, BNR.BENCH) end })
    end
    if not leader and BNR:canMoveTo(ev, entry.name, BNR.INVITED) then
        if entry.guest then
            table.insert(options, { "|cffff8060" .. T("Take out of the team") .. "|r", function() BNR:assign(ev, entry.name, 0) end })
        else
            if team ~= BNR.INVITED then
                table.insert(options, { T("Back to Confirmed"), function() BNR:assign(ev, entry.name, BNR.INVITED) end })
            end
        end
    end
    UI.addPartyOption(options, entry)
    UI.addWhisperOption(options, entry)
    -- added from the group by the leader: the leader picks their role
    if (manage or (BNR:isTeam(ev, team) and BNR:canMovePerson(ev, entry.name))) and (entry.fromGroup or entry.autoLeader) then
        for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
            if role ~= entry.role and BNR:canPlay(entry.class, role) then
                table.insert(options, { UI.roleIconString(role, 14) .. " " .. T("Role: %s"):format(BNR.ROLE_NAMES[role]),
                    function() BNR:setRole(ev, entry.name, role) end })
            end
        end
    end
    table.insert(options, { T("View gear"), function() UI:showGearWindow(entry) end })
    self:showMenu(entry, options, self.teams)
end

-- "Invite to Group" for anyone online who isn't in my group yet
function UI.addPartyOption(options, entry)
    if not BNR:sameName(entry.name, BNR:me()) and not BNR:inMyGroup(entry.name) and BNR:isOnline(entry.name) then
        table.insert(options, { "|TInterface\\FriendsFrame\\UI-Toast-FriendRequestIcon:14:14|t " .. T("Invite to Group"),
            function() BNR:invitePlayer(entry.name) end })
    end
end

-- "Whisper" for anyone online but me
function UI.addWhisperOption(options, entry)
    if not BNR:sameName(entry.name, BNR:me()) and BNR:isOnline(entry.name) then
        table.insert(options, { "|TInterface\\ChatFrame\\UI-ChatWhisperIcon:14:14|t " .. T("Whisper"),
            function() BNR:whisper(entry.name) end })
    end
end

-- Right-click on a name in the sign-up list: whisper, view gear; the leader / officers also invite to the group
function UI:signupMenu(row)
    local ev = BNR:getEvent(self.selected)
    local entry = row.entry
    if not ev or not entry then
        return
    end
    local options = {}
    if BNR:canManage(ev) or BNR:canLeadTeam(ev, BNR:teamOf(ev, entry.name)) then
        UI.addPartyOption(options, entry)
    end
    UI.addWhisperOption(options, entry)
    table.insert(options, { T("View gear"), function() UI:showGearWindow(entry) end })
    -- the leader / officers take someone off the sign-up list
    local takeOff = BNR:canTakeOff(ev, entry)
    if takeOff == "reject" then
        table.insert(options, { "|cffff6060" .. T("Don't take (off the list)") .. "|r", function()
            BNR:popup("BNRRAID_REJECT", "Don't take |cffffd040%s|r for %s?\nThey leave the sign-up list, see who decided it (and your note), and can't sign up again.",
                "Don't take", "Cancel", nil, entry.name, ev.title, { id = ev.id, name = entry.name })
        end })
    elseif takeOff == "remove" then
        table.insert(options, { "|cffb0b0b0" .. T("Clear off the list") .. "|r", function()
            BNR:removeSignup(ev, entry.name)
        end })
    end
    self:showMenu(entry, options, self.main)
end

-- "Don't take": an optional note for them
StaticPopupDialogs.BNRRAID_REJECT = {
    stillValid = function(data)
        local event = data and BNR:getEvent(data.id)
        return event ~= nil and event.status ~= "deleted" and BNR:canArrange(event)
    end,
    closeWhenInvalid = true,
    text = "", button1 = "Don't take", button2 = "Cancel",
    hasEditBox = true, maxLetters = 120, editBoxWidth = 260,
    OnShow = function(popup)
        local box = popup.editBox or popup.EditBox
        if box then
            box:SetText("")
            box:SetFocus()
        end
    end,
    OnAccept = function(popup, data)
        local box = popup.editBox or popup.EditBox
        local event = data and BNR:getEvent(data.id)
        if event then
            BNR:rejectSignup(event, data.name, box and box:GetText() or "")
        end
    end,
    EditBoxOnEnterPressed = function(box)
        local popup = box:GetParent()
        local accept = StaticPopupDialogs.BNRRAID_REJECT.OnAccept
        accept(popup, popup.data)
        popup:Hide()
    end,
    EditBoxOnEscapePressed = function(box)
        box:GetParent():Hide()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:showMenu(entry, options, owner)
    local menu = menuFrame()
    menu.title:SetText(BNR:colorName(entry.name, entry.class))
    local width = 170
    for index, option in ipairs(options) do
        local item = menu.items[index]
        if not item then
            item = CreateFrame("Button", nil, menu)
            item:SetHeight(18)
            item.text = BNR:newText(item, "GameFontHighlightSmall")
            item.text:SetPoint("LEFT", 4, 0)
            item.text:SetJustifyH("LEFT")
            item:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            menu.items[index] = item
        end
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", 8, -24 - (index - 1) * 18)
        item:SetPoint("RIGHT", -8, 0)
        item.text:SetText(option[1])
        item:SetScript("OnClick", function()
            menu:Hide()
            option[2]()
        end)
        item:Show()
        width = math.max(width, (item.text:GetStringWidth() or 0) + 28)
    end
    for index = #options + 1, #menu.items do
        menu.items[index]:Hide()
    end
    menu:SetSize(width, 32 + #options * 18)
    menu:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
    local x, y = GetCursorPosition()
    local scale = menu:GetEffectiveScale()
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 10, y / scale + 10)
    menu.away = 0
    menu:Show()
end

---------------------------------------------------------------------------
-- Auto-fill window: how many tanks / healers / DPS to take (up / down arrows).
-- The total can't go over the raid's size. Dragging by hand has no role limits.
---------------------------------------------------------------------------
local FILL_ROLES = { "TANK", "HEALER", "DAMAGER" }

local function arrowButton(parent, up, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(22, 22)
    local path = up and "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-" or "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-"
    button:SetNormalTexture(path .. "Up")
    button:SetPushedTexture(path .. "Down")
    button:SetDisabledTexture(path .. "Disabled")
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button:SetScript("OnClick", onClick)
    return button
end

function UI:buildFillBox()
    local page = self.teams
    local box = CreateFrame("Frame", nil, page, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(230, 196)
    box:SetPoint("BOTTOMLEFT", page.autoButton, "TOPLEFT", 0, 4)
    box:SetFrameStrata("FULLSCREEN_DIALOG") -- above the name lists of the team page
    box:SetScale(0.8) -- a small window, 80% of its drawn size
    box:EnableMouse(true)
    if box.SetBackdrop then
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                          insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        box:SetBackdropColor(0.07, 0.05, 0.03, 1)
        box:SetBackdropBorderColor(1, 0.82, 0, 1)
    end
    box.title = BNR:newText(box, "GameFontNormal")
    box.title:SetPoint("TOPLEFT", 12, -10)
    box.rows = {}
    for index, role in ipairs(FILL_ROLES) do
        local row = CreateFrame("Frame", nil, box)
        row:SetSize(206, 30)
        row:SetPoint("TOPLEFT", 12, -32 - (index - 1) * 32)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("LEFT", 0, 0)
        UI.setBigRoleIcon(row.icon, role)
        row.name = BNR:newText(row, "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.value = BNR:newText(row, "GameFontNormalLarge")
        row.value:SetPoint("RIGHT", -52, 0)
        row.value:SetJustifyH("RIGHT")
        row.up = arrowButton(row, true, function()
            UI:changeFill(index, 1)
        end)
        row.up:SetPoint("RIGHT", -24, 0)
        row.down = arrowButton(row, false, function()
            UI:changeFill(index, -1)
        end)
        row.down:SetPoint("RIGHT", 0, 0)
        row.role = role
        box.rows[index] = row
    end
    box.total = BNR:newText(box, "GameFontHighlightSmall")
    box.total:SetPoint("TOPLEFT", 12, -132)
    box.total:SetPoint("RIGHT", -12, 0)
    box.total:SetJustifyH("LEFT")
    box.fill = Style:button(box, "Fill", 100, function()
        local ev = event()
        if ev then
            BNR:saveFillTargets(ev, box.targets)
            local added, removed, open = BNR:autoFill(ev, box.targets)
            BNR:print(BNR.T("Auto-fill: %d added, %d taken out."):format(added, removed)
                .. (open > 0 and ("  " .. BNR.T("%d places still open."):format(open)) or ""))
        end
        box:Hide()
    end)
    box.fill:SetPoint("BOTTOMLEFT", 10, 10)
    box.cancel = Style:button(box, "Cancel", 100, function()
        box:Hide()
    end)
    box.cancel:SetPoint("BOTTOMRIGHT", -10, 10)
    box:Hide()
    page.fillBox = box
    return box
end

function UI:toggleFillBox()
    local page = self.teams
    local box = page.fillBox or self:buildFillBox()
    if box:IsShown() then
        box:Hide()
        return
    end
    local ev = event()
    if not ev then
        return
    end
    box.targets = BNR:fillTargets(ev)
    box:Show()
    self:paintFillBox()
end

function UI:changeFill(index, step)
    local box = self.teams.fillBox
    local ev = event()
    if not box or not ev then
        return
    end
    local size = BNR:raidSize(ev)
    local t = box.targets
    local total = t[1] + t[2] + t[3]
    if step > 0 and total >= size then
        return
    end
    t[index] = math.max(0, t[index] + step)
    self:paintFillBox()
end

function UI:paintFillBox()
    local box = self.teams.fillBox
    local ev = event()
    if not box or not ev then
        return
    end
    local size = BNR:raidSize(ev)
    local t = box.targets
    local total = t[1] + t[2] + t[3]
    box.title:SetText(T("Auto-fill"))
    for index, row in ipairs(box.rows) do
        row.name:SetText(T(BNR.ROLE_NAMES[row.role]))
        row.value:SetText(t[index])
        row.up:SetEnabled(total < size)
        row.down:SetEnabled(t[index] > 0)
    end
    box.total:SetText((BNR:teamCount(ev) > 1 and T("Each team: %d / %d places") or T("Team: %d / %d places")):format(total, size)
        .. (total < size and ("\n|cffb0b0b0" .. T("The other places stay open.") .. "|r") or ""))
    box.fill:SetText(T("Fill"))
    box.cancel:SetText(T("Cancel"))
end
