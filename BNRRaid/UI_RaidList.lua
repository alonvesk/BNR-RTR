local _, BNR = ...

-- The raid list on the left of the main window: the event cards and the list around them.
-- (moved out of UI_Main.lua in 1.1.11, unchanged; UI_Main calls UI:buildRaidList / UI:refreshRaidList)

local Style = BNR.Style
local UI = BNR.UI

local LEFT_W = UI.LEFT_W
local CARD_H = 56 -- (3 lines: name / day and countdown / leader and team count)

local function T(text)
    return BNR.T(text)
end

-- the colour of the frames (gold; green in the beta's Lab, set by Lab.lua): selected card, open tab
UI.ACCENT = UI.ACCENT or { 1, 0.82, 0 }

-- a black outline around a small icon: four black copies of it, one pixel off each way, behind it
-- (set(texture): puts the same picture on a texture)
local function outline(button, set)
    for _, offset in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { -1, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 } }) do
        local shadow = button:CreateTexture(nil, "BORDER")
        shadow:SetPoint("TOPLEFT", offset[1], offset[2])
        shadow:SetPoint("BOTTOMRIGHT", offset[1], offset[2])
        set(shadow)
        shadow:SetVertexColor(0, 0, 0, 0.95)
    end
end

---------------------------------------------------------------------------
-- Event cards (left): picture, name, time, counts; a blue person when you signed up,
-- a blinking red "!" when the leader added you and waits for your answer.
---------------------------------------------------------------------------
local function newCard(parent)
    local card = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    card:SetSize(LEFT_W - 30, CARD_H - 4)
    if card.SetBackdrop then
        card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                           insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    end
    -- 1.1.11: the whole card's background is the raid's picture (its colour, the first boss faded in on the
    -- right; the text sits on the plain left part), no small picture any more: all the width for the text
    card.art = card:CreateTexture(nil, "BACKGROUND", nil, 7)
    card.art:SetPoint("TOPLEFT", 3, -3)
    card.art:SetPoint("BOTTOMRIGHT", -3, 3)
    card.wash = card:CreateTexture(nil, "BORDER", nil, -8)
    card.wash:SetAllPoints(card.art)
    card.wash:SetBlendMode("ADD")
    card.wash:Hide()
    card.title = BNR:newText(card, "GameFontNormal")
    card.title:SetPoint("TOPLEFT", 10, -6)
    card.title:SetPoint("RIGHT", -8, 0)
    card.title:SetJustifyH("LEFT")
    card.title:SetWordWrap(false)
    card.when = BNR:newText(card, "GameFontHighlightSmall")
    card.when:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -3)
    card.when:SetJustifyH("LEFT")
    card.leader = BNR:newText(card, "BoldSmall") -- (the leader in bold, 1.1.11)
    card.leader:SetPoint("TOPLEFT", card.when, "BOTTOMLEFT", 0, -3)
    -- team count (17/20) right after the leader's name (the name is cut short to leave it room)
    card.count = BNR:newText(card, "GameFontHighlightSmall")
    card.count:SetPoint("LEFT", card.leader, "RIGHT", 8, 0)
    card.count:SetJustifyH("LEFT")
    card.leader:SetJustifyH("LEFT")
    card.leader:SetWordWrap(false)
    card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    -- the whole name when it is cut short on the card
    card:SetScript("OnEnter", function(self)
        local event = self.eventID and BNR:getEvent(self.eventID)
        if event then
            local lines = UI.raidTipLines(event)
            -- a raid over several days: the days after this one, one line each
            local after = false
            for index, day in ipairs(BNR:chainOf(event)) do
                if after then
                    table.insert(lines, { ("%d.  %s"):format(index, BNR:fullDateText(day.time or 0)), 0.25, 0.75, 0.8 })
                end
                after = after or day.id == event.id
            end
            BNR:showTip(self, "ANCHOR_RIGHT", nil, lines)
        end
    end)
    card:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    card:SetScript("OnClick", function(self)
        UI.selected = self.eventID
        UI:resetPages() -- picking a raid shows its page
        UI:refreshMain()
    end)

    -- you signed up: a small green person in the bottom right corner (1.1.11: right in the corner, outlined in
    -- black so it stands out on the card's picture)
    local me = CreateFrame("Button", nil, card)
    me:SetSize(22, 22)
    me:SetPoint("BOTTOMRIGHT", -3, 3)
    me.icon = me:CreateTexture(nil, "ARTWORK")
    me.icon:SetAllPoints()
    UI.setPersonIcon(me.icon)
    outline(me, UI.setPersonIcon)
    local GREEN, BRIGHT = { 0.25, 0.9, 0.3 }, { 0.6, 1, 0.6 }
    me.icon:SetVertexColor(unpack(GREEN))
    me:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(unpack(BRIGHT))
        BNR:showTip(self, "ANCHOR_RIGHT", nil, { "You signed up for this raid." })
    end)
    me:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(unpack(GREEN))
        BNR:hideTip()
    end)
    me:SetScript("OnClick", function()
        card:Click()
    end)
    card.me = me

    -- waiting for your answer: a red "!" that blinks
    local alert = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    alert:SetPoint("RIGHT", me, "LEFT", -2, 1)
    alert:SetText("|cffff2020!|r")
    if alert.CreateAnimationGroup then
        local blink = alert:CreateAnimationGroup()
        if blink then
            local fade = blink:CreateAnimation("Alpha")
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0.15)
            fade:SetDuration(0.55)
            blink:SetLooping("BOUNCE")
            alert.blink = blink
        end
    end
    card.alert = alert

    -- you lead this raid: a crown in the top right corner (only the raid's leaders see it)
    -- (1.1.11: right in the corner, outlined)
    local crown = CreateFrame("Button", nil, card)
    crown:SetSize(18, 18)
    crown:SetPoint("TOPRIGHT", -3, -3)
    crown.icon = crown:CreateTexture(nil, "ARTWORK")
    crown.icon:SetAllPoints()
    crown.icon:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    outline(crown, function(texture) texture:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon") end)
    crown:SetScript("OnEnter", function(self)
        BNR:showTip(self, "ANCHOR_RIGHT", nil, { self.tip or T("You lead this raid.") })
    end)
    crown:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    crown:SetScript("OnClick", function()
        card:Click()
    end)
    card.crown = crown
    return card
end

local paintCard
UI.newCard = newCard
UI.CARD_H = CARD_H
function UI.paintCard(...) return paintCard(...) end

function paintCard(card, event, selected)
    card.eventID = event.id
    local hasArt = BNR:setCardArt(card.art, event.raid)
    -- picked: the picture at full light and a soft wash of the frame colour; ended: dimmer
    local light = selected and 1 or (BNR:isEnded(event) and 0.5 or 0.82)
    card.art:SetVertexColor(light, light, light)
    card.wash:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.13)
    card.wash:SetShown(selected and hasArt)
    card.title:SetText(event.title or BNR:raidInfo(event.raid).name)
    local started = BNR:hasStarted(event)
    if BNR:isEnded(event) then
        -- ended (1.1.11): only the day and time it started, no "started ... ago"
        card.when:SetText("|cffd8d0c0" .. BNR:whenText(event.time) .. "|r")
    elseif started then
        -- already started: only "Started 1d 2h ago", in orange, easy to tell from the raids still to come
        card.when:SetText("|cffff9933" .. BNR:countdown(event.time) .. "|r")
    else
        card.when:SetText(BNR:whenText(event.time) .. "  |cff70ff70" .. BNR:countdown(event.time) .. "|r") -- (green: grey and gold were hard to read)
    end
    local myTeam = BNR:leaderTeam(event, BNR:me())
    card.crown:SetShown(myTeam ~= nil)
    card.crown.tip = myTeam and (BNR:teamCount(event) > 1 and T("You lead team %d of this raid."):format(myTeam) or T("You lead this raid.")) or nil
    card.title:SetPoint("RIGHT", myTeam and -28 or -8, 0)
    -- in the team / room: "17/20" (how many signed up: in the tooltip)
    card.count:SetText(UI.teamCountText(event))
    local dayIndex, dayCount = BNR:chainPosition(event)
    if dayIndex then
        card.when:SetText(card.when:GetText() .. "  |cff40c0d0" .. T("Day %d/%d"):format(dayIndex, dayCount) .. "|r")
    end
    card.leader:SetText("|TInterface\\GroupFrame\\UI-Group-LeaderIcon:11:11|t " .. UI.leaderNames(event))
    -- the leader's line ends before the person / "!" in the corner: the name gives way to "17/20"
    local room = card:GetWidth() - 10 - 52 - (card.count:GetStringWidth() or 30) - 8
    card.leader:SetWidth(math.max(40, math.min(card.leader:GetStringWidth() or room, room)))
    local mine = BNR:mySignup(event)
    card.me:SetShown(mine ~= nil and BNR:stateOf(event, mine) ~= "cancelled")
    local waiting = BNR:myOpenQuestion(event)
    card.alert:SetShown(waiting)
    if card.alert.blink then
        if waiting then card.alert.blink:Play() else card.alert.blink:Stop() end
    end
    if card.SetBackdropColor then
        if selected then
            local a = UI.ACCENT
            card:SetBackdropColor(a[1] * 0.35, a[2] * 0.32, a[3] * 0.35 + 0.08, 0.85)
            card:SetBackdropBorderColor(a[1], a[2], a[3], 1)
        elseif BNR:isEnded(event) then
            -- a raid that ended (earlier this week): a bit darker
            card:SetBackdropColor(0.04, 0.035, 0.03, 0.75)
            card:SetBackdropBorderColor(0.4, 0.34, 0.26, 0.9)
        else
            card:SetBackdropColor(0.08, 0.06, 0.04, 0.75)
            card:SetBackdropBorderColor(0.55, 0.42, 0.24, 0.9)
        end
    end
end

---------------------------------------------------------------------------
-- 1.1.11: the list in three tabs: Upcoming (not started) / Ongoing (started, not ended) / Ended (played,
-- kept until the weekly reset so a team can Continue). A cancelled raid is in none (History has it).
---------------------------------------------------------------------------
local TABS = { "upcoming", "ongoing", "ended" }
local TAB_GAP = 2
local TAB_LABEL = { upcoming = "Upcoming (%d)", ongoing = "Ongoing (%d)", ended = "Ended (%d)" }
local TAB_TIP = {
    upcoming = { "Upcoming", "Raids still to come." },
    ongoing = { "Ongoing", "Raids running now: started, not ended yet. They end with \"End raid\", or by themselves 6 hours after the start." },
    ended = { "Ended", "Raids played this week. Their cards stay until the weekly reset, so a team can Continue another day (same lockout)." },
}
UI.LIST_TABS = TABS

-- the tab a raid's card is in (a raid over several days: the day its card shows); nil: in none
function UI.listTabOf(event)
    local shown = event and BNR:chainCurrent(event)
    local state = shown and BNR:raidState(shown)
    if not state or state == "cancelled" then
        return nil
    end
    return state
end

-- I lead it, or I am in its team
local function inRaid(event)
    local me = BNR:me()
    if BNR:isLeaderOf(event, me) then
        return true
    end
    local mine = BNR:mySignup(event)
    local state = mine and BNR:stateOf(event, mine)
    return state == "team" or state == "confirmed" or state == "pending"
end

-- opening the window: Ongoing when I am in a raid running now, else Upcoming
local function defaultTab(byTab)
    for _, event in ipairs(byTab.ongoing) do
        if inRaid(event) then
            return "ongoing"
        end
    end
    -- (Upcoming empty: the first tab that has raids, so the page on the right is one of the cards shown)
    for _, key in ipairs(TABS) do
        if byTab[key][1] then
            return key
        end
    end
    return "upcoming"
end

-- the History, or a new raid being made (New raid / Continue) is open in place of a raid: no tab is lit, a click
-- on any tab goes back to its raid. (Editing the raid or building its team: still that raid, its tab stays lit.)
function UI.awayFromRaid()
    local stack = UI.pageStack or {}
    local top = stack[#stack]
    if not top then
        return false
    end
    return top.name == "history" or top.name == "historyDetail" or (top.name == "editor" and type(top.arg) ~= "string")
end

local function paintTab(tab, current, count, alert)
    tab.text:SetText(T(TAB_LABEL[tab.key]):format(count))
    tab.current = current
    local a = UI.ACCENT
    if tab.SetBackdropBorderColor then
        tab:SetBackdropBorderColor(current and a[1] or 0.45, current and a[2] or 0.36, current and math.max(a[3], 0.2) or 0.22, 1)
    end
    tab.bg:SetAlpha(current and 1 or 0.45)
    tab.line:SetShown(current)
    tab.line:SetColorTexture(a[1], a[2], a[3], 0.9)
    tab.text:SetTextColor(current and a[1] or 0.62, current and a[2] or 0.58, current and a[3] or 0.5)
    -- a raid in another tab waits for my answer: a red "!" on that tab
    tab.alert:SetShown(alert and not current)
end

local function newTab(parent, key, width)
    local tab = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    tab.key = key
    tab:SetSize(width, 24)
    if tab.SetBackdrop then
        tab:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                          insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    end
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetPoint("TOPLEFT", 2, -2)
    tab.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    Style.setGradient(tab.bg, { 0.25, 0.17, 0.10 }, { 0.16, 0.11, 0.07 })
    -- the open tab: a thin gold line along its bottom
    tab.line = tab:CreateTexture(nil, "BORDER")
    tab.line:SetPoint("BOTTOMLEFT", 3, 3)
    tab.line:SetPoint("BOTTOMRIGHT", -3, 3)
    tab.line:SetHeight(2)
    tab.line:SetColorTexture(1, 0.82, 0, 0.9)
    -- one size smaller than the old bar: "Upcoming (12)" / "Đang đánh (12)" fit in a third of it
    tab.text = BNR:newText(tab, "GameFontNormalSmall", "OVERLAY")
    tab.text:SetPoint("LEFT", 4, 0)
    tab.text:SetPoint("RIGHT", -4, 0)
    tab.text:SetJustifyH("CENTER")
    tab.text:SetWordWrap(false)
    tab.alert = tab:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    tab.alert:SetPoint("TOPRIGHT", -3, 3)
    tab.alert:SetText("|cffff2020!|r")
    tab.alert:Hide()
    tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    tab:SetScript("OnEnter", function(self)
        local tip = TAB_TIP[key]
        local lines = { { T(tip[2]), 1, 1, 1, true } }
        if self.alert:IsShown() then
            table.insert(lines, { T("A raid in this tab waits for your answer."), 1, 0.3, 0.3, true })
        end
        BNR:showTip(self, "ANCHOR_TOP", T(tip[1]), lines)
    end)
    tab:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    tab:SetScript("OnClick", function()
        local away = UI.awayFromRaid()
        if UI.listTab == key and not away then
            return
        end
        UI.listTab = key
        -- the raid shown on the right goes with the tab (when the tab has raids): the one last open in it, else its
        -- first. From the History / a new raid: back to the raid page (the arrow still goes back page by page).
        local want = UI.tabLast and UI.tabLast[key]
        if not (want and UI.listTabOf(BNR:getEvent(want)) == key) then
            want = UI.tabFirst and UI.tabFirst[key]
        end
        local changed = false
        if want and (UI.listTabOf(BNR:getEvent(UI.selected)) ~= key or away) then
            changed = UI.selected ~= want
            UI.selected = want
            UI.paintedSelected = want -- (picked by the tab: not "follow the raid")
        end
        if away or changed then
            UI:resetPages()
        end
        UI:refreshMain()
    end)
    return tab
end

---------------------------------------------------------------------------
-- The left column of the main window (built once): the list bar, the cards' scroll list,
-- the "raid list after logging in" tick and the empty-list text. Returns the column.
---------------------------------------------------------------------------
function UI:buildRaidList(frame, body)
    ------------------------------------------------------------------ left
    local left = Style:inset(body)
    left:SetPoint("TOPLEFT", 14, -68)
    left:SetPoint("BOTTOMLEFT", 14, 44)
    left:SetWidth(LEFT_W)
    frame.left = left

    -- 1.1.11: three tabs in place of the "Upcoming raids (N)" bar, as wide as it was, split in three
    frame.listTabs = {}
    local tabW = math.floor((LEFT_W - 2 * TAB_GAP) / #TABS)
    for index, key in ipairs(TABS) do
        local tab = newTab(body, key, tabW)
        if index == 1 then
            tab:SetPoint("BOTTOMLEFT", left, "TOPLEFT", 0, 2)
        else
            tab:SetPoint("LEFT", frame.listTabs[TABS[index - 1]], "RIGHT", TAB_GAP, 0)
        end
        frame.listTabs[key] = tab
    end
    -- a tab with no raid in it
    frame.tabEmpty = BNR:newText(left, "GameFontDisable")
    frame.tabEmpty:SetPoint("TOPLEFT", 14, -24)
    frame.tabEmpty:SetPoint("RIGHT", -14, 0)
    frame.tabEmpty:SetJustifyH("CENTER")
    -- closed: it opens again on the tab that fits then (see defaultTab)
    frame:HookScript("OnHide", function()
        UI.listTab = nil
    end)

    local scroll, content = Style:scrollList(left, LEFT_W - 26)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -24, 40)
    frame.cardScroll, frame.cardContent, frame.cards = scroll, content, {}

    -- at the bottom of the raid list: show the small raid list after logging in (once every 12 hours)
    local remind = CreateFrame("CheckButton", nil, left, "UICheckButtonTemplate")
    remind:SetSize(24, 24)
    remind:SetPoint("BOTTOMLEFT", 6, 7)
    remind.label = BNR:newText(remind, "GameFontHighlightSmall")
    remind.label:SetPoint("LEFT", remind, "RIGHT", 2, 0)
    remind.label:SetWidth(LEFT_W - 46)
    remind.label:SetJustifyH("LEFT")
    remind.label:SetText("Show the raid list after logging in (every 12 hours)")
    remind:SetScript("OnClick", function(self)
        BNR.db.settings.loginList = self:GetChecked() and true or false
    end)
    Style:tooltip(remind, "Raid list after login", { "The first time you log in within 12 hours, a small list of the upcoming raids opens by itself.",
        "It shows again after the next 12 hours." })
    frame.remindCheck = remind
    local line = left:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.55, 0.42, 0.24, 0.6)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", 6, 36)
    line:SetPoint("BOTTOMRIGHT", -6, 36)

    frame.empty = BNR:newText(left, "GameFontDisable")
    frame.empty:SetPoint("TOPLEFT", 14, -20)
    frame.empty:SetPoint("RIGHT", -14, 0)
    frame.empty:SetJustifyH("CENTER")
    return left
end

-- Paints the tabs and the cards of the open tab; returns every raid listed (in any tab: UI_Main uses the
-- count for its empty text).
function UI:refreshRaidList(frame)
    -- a started raid that goes on in a "Continue" raid hides behind it (a link in the new raid's page opens it);
    -- the newest day cancelled: the whole chain goes from the list (History keeps the days played)
    local events, byTab = {}, { upcoming = {}, ongoing = {}, ended = {} }
    for _, event in ipairs(BNR:eventList()) do
        if BNR:shownInList(event) then -- a raid over several days: one card, the day it is at
            local list = byTab[BNR:raidState(event)]
            if list then
                table.insert(events, event)
                table.insert(list, event)
            end
        end
    end

    -- which tab: the raid picked from elsewhere (a letter, the login list, a new raid saved...) opens its tab;
    -- opening the window: the default tab. A raid changing tab while shown keeps the page on the right.
    local selected = BNR:getEvent(self.selected)
    local picked = self.followSelected or (self.selected ~= nil and self.selected ~= self.paintedSelected)
    local selectedTab = selected and UI.listTabOf(selected)
    if picked and selectedTab then
        self.listTab = selectedTab
    elseif not self.listTab then
        self.listTab = defaultTab(byTab)
        if selectedTab ~= self.listTab and byTab[self.listTab][1] then
            self.selected = byTab[self.listTab][1].id
        end
    end
    if not BNR:getEvent(self.selected) then
        local first = byTab[self.listTab][1] or events[1]
        self.selected = first and first.id or nil
    end

    self.tabFirst = {}
    self.tabLast = self.tabLast or {}
    local away = UI.awayFromRaid()
    if not away and self.selected and UI.listTabOf(BNR:getEvent(self.selected)) == self.listTab then
        self.tabLast[self.listTab] = self.selected -- (the raid open in this tab: opened again when the tab is)
    end
    for _, key in ipairs(TABS) do
        local alert = false
        for _, event in ipairs(byTab[key]) do
            alert = alert or BNR:myOpenQuestion(event)
        end
        self.tabFirst[key] = byTab[key][1] and byTab[key][1].id or nil
        paintTab(frame.listTabs[key], key == self.listTab and not away, #byTab[key], alert)
    end

    local list = byTab[self.listTab]
    local y = 0
    for index, event in ipairs(list) do
        local card = frame.cards[index] or newCard(frame.cardContent)
        frame.cards[index] = card
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 0, -y)
        paintCard(card, event, event.id == self.selected)
        card:Show()
        y = y + CARD_H
    end
    for index = #list + 1, #frame.cards do
        frame.cards[index]:Hide()
    end
    frame.cardScroll:SetContentHeight(y)
    frame.tabEmpty:SetText((#list == 0 and #events > 0) and T("No raids here.") or "")
    self.paintedSelected = self.selected
    self.followSelected = nil
    return events
end
