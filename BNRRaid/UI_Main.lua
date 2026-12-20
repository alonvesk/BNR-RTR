local _, BNR = ...

-- Main window: upcoming raids on the left; on the right the selected raid (your sign-up on top,
-- everyone's sign-ups below) or another page (new raid, team, gear) with a back arrow.

local Style = BNR.Style
local UI = {}
BNR.UI = UI

local WIDTH, HEIGHT = 860, 600
UI.WIDTH = WIDTH
local LEFT_W = 262
UI.LEFT_W = LEFT_W
local CARD_H = 56 -- (3 lines: name / day and countdown / leader and team count)
local WEEK_HEADER_H = 24
local ROW_H = 22
local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }

local function T(text)
    return BNR.T(text)
end

-- old name, used by other files
function UI.statusText(state)
    return BNR:stateText(state)
end

-- green dot = online, light grey dot = offline
function UI.setOnlineDot(texture, online)
    -- the game's round portrait mask is a soft white circle: tinted, it makes a clean round dot
    texture:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    texture:SetSize(7, 7)
    if online then
        texture:SetVertexColor(0.2, 0.95, 0.2, 1)
    else
        texture:SetVertexColor(0.62, 0.62, 0.62, 1)
    end
end

-- a role icon from the game's role sheet, cut round
local ROLE_COORDS = {
    TANK = { 0, 19 / 64, 22 / 64, 41 / 64 },
    HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}
function UI.roleIconString(role, size)
    local c = ROLE_COORDS[role or "DAMAGER"]
    return ("|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:%d:%d:0:0:64:64:%d:%d:%d:%d|t"):format(size, size, c[1] * 64, c[2] * 64, c[3] * 64, c[4] * 64)
end

-- One person, from the game's group finder / social icons (white, so it can be tinted)
local PERSON_ATLAS = { "groupfinder-icon-friend", "socialqueuing-icon-friend", "UI-ChatIcon-ClassicPlayer" }
function UI.setPersonIcon(texture)
    for _, atlas in ipairs(PERSON_ATLAS) do
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
            texture:SetAtlas(atlas)
            texture:SetDesaturated(true)
            return
        end
    end
    texture:SetTexture("Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon")
    texture:SetDesaturated(true)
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
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(36, 36)
    card.icon:SetPoint("TOPLEFT", 8, -7)
    card.title = BNR:newText(card, "GameFontNormal")
    card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 8, 1)
    card.title:SetPoint("RIGHT", -8, 0)
    card.title:SetJustifyH("LEFT")
    card.title:SetWordWrap(false)
    card.when = BNR:newText(card, "GameFontHighlightSmall")
    card.when:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -3)
    card.when:SetJustifyH("LEFT")
    card.leader = BNR:newText(card, "GameFontNormalSmall")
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

    -- you signed up: a small blue person in the bottom right corner
    local me = CreateFrame("Button", nil, card)
    me:SetSize(24, 24)
    me:SetPoint("BOTTOMRIGHT", -5, 4)
    me.icon = me:CreateTexture(nil, "ARTWORK")
    me.icon:SetAllPoints()
    UI.setPersonIcon(me.icon)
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
    local crown = CreateFrame("Button", nil, card)
    crown:SetSize(18, 18)
    crown:SetPoint("TOPRIGHT", -6, -6)
    crown.icon = crown:CreateTexture(nil, "ARTWORK")
    crown.icon:SetAllPoints()
    crown.icon:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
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
    BNR:setRaidIcon(card.icon, event.raid)
    card.title:SetText(event.title or BNR:raidInfo(event.raid).name)
    local started = BNR:hasStarted(event)
    if started then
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
    local room = card:GetWidth() - 52 - 52 - (card.count:GetStringWidth() or 30) - 8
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
            card:SetBackdropColor(0.35, 0.26, 0.08, 0.85)
            card:SetBackdropBorderColor(1, 0.82, 0, 1)
        elseif started and not BNR:isOngoing(event) then
            -- a raid of earlier this week: a bit darker
            card:SetBackdropColor(0.04, 0.035, 0.03, 0.75)
            card:SetBackdropBorderColor(0.4, 0.34, 0.26, 0.9)
        else
            card:SetBackdropColor(0.08, 0.06, 0.04, 0.75)
            card:SetBackdropBorderColor(0.55, 0.42, 0.24, 0.9)
        end
    end
end

---------------------------------------------------------------------------
-- Sign-up rows (right). Leader / officers get two buttons at the end of each row:
--   [+] add to the team (or [-] take out),  [bench] put on the bench (or take off it)
---------------------------------------------------------------------------
local COLUMNS = {
    { key = "name", title = "Name", x = 26, w = 126 },
    { key = "spec", title = "Spec", x = 184, w = 98 },
    { key = "ilvl", title = "iLvl", x = 280, w = 30 },
    { key = "gs", title = "GS", x = 314, w = 40 },
    { key = "status", title = "Status", x = 382, w = 100 },
}

-- bench / standby: the pocket watch icon ("waiting for a place"); in color when the member is on the bench
function UI.drawBench(button)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    function button:SetBenchColor(on)
        icon:SetDesaturated(not on)
        icon:SetAlpha(on and 1 or 0.75)
    end
    button:SetBenchColor(false)
end

-- a thick "+" (add) or "-" (take out) drawn from two bars
function UI.drawPlus(button)
    local across = button:CreateTexture(nil, "ARTWORK")
    across:SetSize(12, 3)
    across:SetPoint("CENTER")
    across:SetColorTexture(1, 1, 1, 1)
    local down = button:CreateTexture(nil, "ARTWORK")
    down:SetSize(3, 12)
    down:SetPoint("CENTER")
    down:SetColorTexture(1, 1, 1, 1)
    function button:SetPlus(plus)
        down:SetShown(plus)
        local r, g, b = 0.3, 1, 0.3
        if not plus then
            r, g, b = 1, 0.45, 0.3
        end
        across:SetVertexColor(r, g, b)
        down:SetVertexColor(r, g, b)
    end
    button:SetPlus(true)
end

local function smallButton(parent, onClick) -- (also UI.smallButton: the "-" of a day in the raid page)
    local button = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(22, 20)
    if button.SetBackdrop then
        button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
                             insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        button:SetBackdropColor(0, 0, 0, 0.7)
        button:SetBackdropBorderColor(0.8, 0.65, 0.2, 0.9)
    end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetPoint("CENTER")
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    button.text:SetPoint("CENTER", 0, 1)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button:SetScript("OnClick", onClick)
    return button
end

UI.smallButton = smallButton

-- the leader(s) of a raid, in class colours ("A, B, C" for several teams)
function UI.leaderNames(event)
    local names = {}
    for _, leader in ipairs(BNR:leadersOf(event)) do
        local member = BNR:guildMember(leader)
        local entry = event.signups and event.signups[BNR:nameKey(leader) or ""]
        table.insert(names, BNR:colorName(leader, (entry and entry.class) or (member and member.class)))
    end
    return #names > 0 and table.concat(names, "|cffb0b0b0,|r ") or "-"
end

-- green check: this member is in your group right now
function UI.groupCheck(parent)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(14, 14)
    holder.icon = holder:CreateTexture(nil, "OVERLAY")
    holder.icon:SetAllPoints()
    holder.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    holder:EnableMouse(true)
    if holder.SetMouseClickEnabled then
        holder:SetMouseClickEnabled(false) -- clicks and drags go to the name under it
    end
    holder:SetScript("OnEnter", function(self)
        BNR:showTip(self, "ANCHOR_RIGHT", nil, { T("In your group") })
    end)
    holder:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    holder:Hide()
    return holder
end

-- small magnifier button: view a member's gear
function UI.gearButton(parent, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(16, 16)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    button.icon:SetVertexColor(1, 0.85, 0.4)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(1, 1, 1)
        BNR:showTip(self, "ANCHOR_RIGHT", nil, { T("View gear") })
    end)
    button:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(1, 0.85, 0.4)
        BNR:hideTip()
    end)
    return button
end

local function newRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(530, ROW_H) -- as wide as the scroll area, so the buttons at the end aren't cut off
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetAllPoints()
    row.stripe:SetColorTexture(1, 1, 1, 0.04)
    -- your own line: a soft gold band, a gold bar on the left and thin gold lines above and below
    -- (plain colours, no picture: nothing to load)
    row.mine = {}
    local band = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    band:SetAllPoints()
    band:SetColorTexture(1, 0.78, 0.2, 0.13)
    table.insert(row.mine, band)
    local bar = row:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetPoint("BOTTOMLEFT", 0, 0)
    bar:SetWidth(3)
    bar:SetColorTexture(1, 0.82, 0.1, 0.95)
    table.insert(row.mine, bar)
    for _, edge in ipairs({ "TOP", "BOTTOM" }) do
        local line = row:CreateTexture(nil, "BORDER")
        line:SetPoint(edge .. "LEFT", 0, 0)
        line:SetPoint(edge .. "RIGHT", 0, 0)
        line:SetHeight(1)
        line:SetColorTexture(1, 0.82, 0.1, 0.45)
        table.insert(row.mine, line)
    end
    for _, texture in ipairs(row.mine) do
        texture:Hide()
    end
    row.role = row:CreateTexture(nil, "ARTWORK")
    row.role:SetSize(16, 16)
    row.role:SetPoint("LEFT", 4, 0)
    row.dot = row:CreateTexture(nil, "OVERLAY")
    row.dot:SetPoint("LEFT", 170, 0)
    row.inGroup = UI.groupCheck(row)
    row.inGroup:SetPoint("LEFT", 154, 0)
    row.texts = {}
    for _, column in ipairs(COLUMNS) do
        local text = BNR:newText(row, "GameFontHighlightSmall")
        text:SetPoint("LEFT", column.x, 0)
        text:SetWidth(column.w)
        text:SetJustifyH((column.key == "ilvl" or column.key == "gs") and "RIGHT" or "LEFT")
        text:SetWordWrap(false)
        row.texts[column.key] = text
    end
    row.add = smallButton(row, function(self)
        local event = BNR:getEvent(UI.selected)
        local entry = self.row and self.row.entry
        if event and entry then
            -- "+": invite (they answer Yes / No); "-": take the invite back (also out of the team / bench)
            if entry.asked and BNR:stateOf(event, entry) == "pending" then
                BNR:takeBackAsk(event, entry.name) -- asked with the Ask box, no answer yet: gone, as if never asked
                return
            end
            BNR:assign(event, entry.name, BNR:teamOf(event, entry.name) == 0 and BNR.INVITED or 0)
        end
    end)
    row.add:SetPoint("RIGHT", -28, 0)
    UI.drawPlus(row.add)
    row.add.row = row
    row.bench = smallButton(row, function(self)
        local event = BNR:getEvent(UI.selected)
        local entry = self.row and self.row.entry
        if event and entry then
            BNR:assign(event, entry.name, BNR:teamOf(event, entry.name) == BNR.BENCH and 0 or BNR.BENCH)
        end
    end)
    row.bench:SetPoint("RIGHT", -2, 0)
    row.bench.row = row
    UI.drawBench(row.bench)
    row.add:SetScript("OnEnter", function(self)
        local inTeam = self.inTeam
        BNR:showTip(self, "ANCHOR_RIGHT", inTeam and "Take back" or "Ask to confirm",
            { inTeam and "Back to the sign-up list (out of the team page too)." or "They get a message to confirm they will come (not a group invite). After a Yes they show on the team page." })
    end)
    row.add:SetScript("OnLeave", function() BNR:hideTip() end)
    row.bench:SetScript("OnEnter", function(self)
        BNR:showTip(self, "ANCHOR_RIGHT", self.onBench and "Take off the bench" or "Bench",
            { self.onBench and "Back to the sign-up list." or "Standby: they get a notice that they are on the bench." })
    end)
    row.bench:SetScript("OnLeave", function() BNR:hideTip() end)

    -- magnifier after the GearScore: view their gear (double-clicking the row does the same)
    row.look = UI.gearButton(row, function()
        if row.entry then
            UI:showGearWindow(row.entry)
        end
    end)
    row.look:SetPoint("LEFT", 360, 0)

    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" and self.entry then
            UI:signupMenu(self)
        end
    end)
    row:SetScript("OnDoubleClick", function(self)
        if self.entry then
            UI:showGearWindow(self.entry)
        end
    end)
    row:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry then
            return
        end
        local lines = UI.specLines(entry)
        table.insert(lines, { T("iLvl %d  -  GS %d"):format(entry.ilvl or 0, entry.gs or 0), 1, 1, 1 })
        if entry.note and entry.note ~= "" then
            table.insert(lines, { "\"" .. entry.note .. "\"", 0.8, 0.8, 0.6, true })
        end
        table.insert(lines, { BNR:isOnline(entry.name) and "|cff40ff40" .. T("Online") .. "|r" or "|cff909090" .. T("Offline") .. "|r", 1, 1, 1 })
        local came, total = BNR:attendanceOf(entry.name)
        if total > 0 then
            table.insert(lines, { T("Came to %d of %d raids (last 60 days)"):format(came, total), 1, 0.82, 0 })
        end
        -- the same raid again this week / another raid at the same time
        local ev = BNR:getEvent(UI.selected)
        if ev then
            for _, line in ipairs((UI.otherSignupInfo(ev, entry.name))) do
                table.insert(lines, line)
            end
        end
        -- officers / leaders: the bosses of this raid they already killed this week
        if ev then
            local team = BNR:teamOf(ev, entry.name)
            if not BNR:isTeam(ev, team) then
                team = BNR:teamCount(ev) == 1 and 1 or nil
            end
            for _, line in ipairs(BNR:lockoutLines(ev, entry.name, team)) do
                table.insert(lines, line)
            end
        end
        table.insert(lines, { T("Double-click or magnifier: view gear"), 0.6, 0.6, 0.6 })
        table.insert(lines, { T(ev and BNR:canTakeOff(ev, entry) and "Right-click: whisper, gear, take off the list" or "Right-click: whisper, gear"), 0.6, 0.6, 0.6 })
        BNR:showTip(self, "ANCHOR_RIGHT", entry.name, lines)
    end)
    row:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    return row
end

-- the other sign-ups of a name; an error here must never stop the list from showing (it says it once)
-- the other raids someone is going to (this raid again this week / another at the same time): tooltip lines and how many
function UI.otherSignupInfo(event, name)
    local lines = {}
    local sameRaid, sameTime = UI.safeOtherSignups(event, name)
    if #sameRaid > 0 then
        table.insert(lines, { T("Also this raid this week:"), 1, 0.55, 0.2 })
        for _, item in ipairs(sameRaid) do
            table.insert(lines, { "  " .. BNR:otherSignupLine(item), 1, 1, 1 })
        end
    end
    local clash = {}
    for _, item in ipairs(sameTime) do
        local listed = false
        for _, raid in ipairs(sameRaid) do
            listed = listed or raid.event == item.event
        end
        if not listed then
            table.insert(clash, item)
        end
    end
    if #clash > 0 then
        table.insert(lines, { T("Another raid at the same time:"), 1, 0.4, 0.4 })
        for _, item in ipairs(clash) do
            table.insert(lines, { "  " .. BNR:otherSignupLine(item), 1, 1, 1 })
        end
    end
    return lines, #sameRaid + #clash
end

function UI.safeOtherSignups(event, name)
    local ok, sameRaid, sameTime = pcall(BNR.otherSignups, BNR, event, name)
    if ok then
        return sameRaid or {}, sameTime or {}
    end
    if not UI.otherSignupsError then
        UI.otherSignupsError = true
        BNR:print("|cffff6060debug|r " .. tostring(sameRaid))
    end
    return {}, {}
end

local function paintRow(row, entry, event, index, manage)
    row.entry = entry
    local mine = BNR:sameName(entry.name, BNR:me())
    row.stripe:SetShown(index % 2 == 0 and not mine)
    for _, texture in ipairs(row.mine) do
        texture:SetShown(mine) -- easy to find yourself in a long list
    end
    Style:setRoleIcon(row.role, entry.role or "DAMAGER")
    local state = BNR:stateOf(event, entry)
    local cancelled = state == "cancelled"
    local crown = BNR:isLeaderOf(event, entry.name) and "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:12:12|t " or ""
    local sameRaid, sameTime = UI.safeOtherSignups(event, entry.name)
    local others = #sameRaid
    for _, item in ipairs(sameTime) do
        local counted = false
        for _, raid in ipairs(sameRaid) do
            counted = counted or raid.event == item.event
        end
        others = others + (counted and 0 or 1)
    end
    local warning = (others > 0 and state ~= "cancelled" and state ~= "declined")
        and (" |TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14:14|t|cffff9040" .. others .. "|r") or ""
    row.texts.name:SetText(crown .. BNR:colorName(entry.name, entry.class) .. warning)
    UI.setOnlineDot(row.dot, BNR:isOnline(entry.name))
    row.inGroup:SetShown(BNR:inMyGroup(entry.name))
    row.texts.spec:SetText(UI.specColumnText(entry))
    row.texts.ilvl:SetText(entry.ilvl and entry.ilvl > 0 and entry.ilvl or "-")
    local low = (event.minGS or 0) > 0 and (entry.gs or 0) < event.minGS
    row.texts.gs:SetText(entry.gs and entry.gs > 0 and (low and ("|cffff6060" .. entry.gs .. "|r") or BNR:gsText(entry.gs)) or "-")
    local team = BNR:teamOf(event, entry.name)
    if state == "team" and BNR:teamCount(event) > 1 then
        row.texts.status:SetText(("|cff%s%s|r"):format(BNR.STATES.team.color, T("Team %d"):format(team))) -- which team
    else
        row.texts.status:SetText(BNR:stateText(state))
    end
    -- cancelled: faded; offline: a little faded
    row:SetAlpha(cancelled and 0.5 or (BNR:isOnline(entry.name) and 1 or 0.6))

    -- officers / the raid's leader; in a raid of several teams each team's leader too (not for the other teams)
    local allowed = manage or (team == 0 and BNR:canArrange(event)) or (team ~= 0 and BNR:canMoveTo(event, entry.name, 0))
    local showButtons = allowed and not cancelled and not BNR:isLeaderOf(event, entry.name) -- the leader stays in the team
    row.add:SetShown(showButtons)
    row.bench:Hide() -- the bench is set on the team page, from the members who said yes
    row.add.inTeam = team ~= 0
    row.add:SetPlus(team == 0)
    row.bench.onBench = team == BNR.BENCH
    row.bench:SetBenchColor(team == BNR.BENCH)
    if row.bench.SetBackdropBorderColor then
        row.bench:SetBackdropBorderColor(team == BNR.BENCH and 1 or 0.8, team == BNR.BENCH and 1 or 0.65, team == BNR.BENCH and 1 or 0.2, 0.9)
    end
end

---------------------------------------------------------------------------
-- Language: small "EN / VI" button in the title bar, a menu under it (same as BNR LA)
---------------------------------------------------------------------------
function UI:buildLanguageButton(frame)
    local button = CreateFrame("Button", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(34, 18)
    button:SetPoint("RIGHT", frame.closeButton, "LEFT", -4, 0)
    button:SetFrameLevel((frame.closeButton:GetFrameLevel() or 1))
    if button.SetBackdrop then
        button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
                             insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        button:SetBackdropColor(0, 0, 0, 0.75)
        button:SetBackdropBorderColor(0.8, 0.65, 0.2, 0.9)
    end
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.text:SetPoint("CENTER", 0, 0)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    frame.languageButton = button

    local menu = CreateFrame("Frame", nil, button, BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetSize(130, 2 * 22 + 10)
    menu:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -2)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    if menu.SetBackdrop then
        menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
                           insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        menu:SetBackdropColor(0.06, 0.05, 0.04, 0.95)
        menu:SetBackdropBorderColor(0.8, 0.65, 0.2, 1)
    end
    menu:Hide()
    menu.rows = {}
    for index, language in ipairs(BNR.LANGUAGES) do
        local row = CreateFrame("Button", nil, menu)
        row:SetSize(122, 22)
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -5 - (index - 1) * 22)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.label = row:CreateFontString(nil, "OVERLAY", language.code == "vi" and "BNRRP_AlwaysVietnamese" or "GameFontHighlight")
        row.label:SetPoint("LEFT", 8, 0)
        row.label:SetText(language.name)
        row.check = row:CreateTexture(nil, "OVERLAY")
        row.check:SetSize(16, 16)
        row.check:SetPoint("RIGHT", -4, 0)
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.code = language.code
        row:SetScript("OnClick", function(self)
            menu:Hide()
            if BNR:language() ~= self.code then
                BNR:setLanguage(self.code)
            end
        end)
        menu.rows[index] = row
    end
    function button:Refresh()
        self.text:SetText(BNR:language() == "vi" and "VI" or "EN")
        for _, row in ipairs(menu.rows) do
            row.check:SetShown(row.code == BNR:language())
        end
    end
    button:SetScript("OnClick", function(self)
        self:Refresh()
        menu:SetShown(not menu:IsShown())
        BNR:hideTip()
    end)
    Style:tooltip(button, "Language", { "Choose the language of BNR RTR's windows.",
                                         "Chat lines are written without accents so they show on every screen." })
    button:Refresh()
end

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------
-- The game's own big round role icons (the ones of the Looking For Group window).
-- Atlas on clients that have it, else the classic texture sheet.
local ROLE_ATLAS = {
    TANK = { "UI-LFG-RoleIcon-Tank", "groupfinder-icon-role-large-tank" },
    HEALER = { "UI-LFG-RoleIcon-Healer", "groupfinder-icon-role-large-heal" },
    DAMAGER = { "UI-LFG-RoleIcon-DPS", "groupfinder-icon-role-large-dps" },
}
local ROLE_SHEET = {
    TANK = { 0, 67 / 256, 67 / 256, 134 / 256 },
    HEALER = { 67 / 256, 134 / 256, 0, 67 / 256 },
    DAMAGER = { 67 / 256, 134 / 256, 67 / 256, 134 / 256 },
}

function UI.setBigRoleIcon(texture, role)
    for _, atlas in ipairs(ROLE_ATLAS[role] or {}) do
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
            texture:SetAtlas(atlas)
            return
        end
    end
    texture:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-ROLES")
    if GetTexCoordsForRole then
        local ok, l, r, t, b = pcall(GetTexCoordsForRole, role)
        if ok and l then
            texture:SetTexCoord(l, r, t, b)
            return
        end
    end
    texture:SetTexCoord(unpack(ROLE_SHEET[role] or ROLE_SHEET.DAMAGER))
end

---------------------------------------------------------------------------
-- Mainspec / offspec: little icons for the list, lines for tooltips
---------------------------------------------------------------------------
local ROLE_PIXELS = { TANK = "0:19:22:41", HEALER = "20:39:1:20", DAMAGER = "20:39:22:41" }

-- the spec's icon when we know it ("Holy" of a paladin), else the role's
function UI.specIconText(class, spec, role, size)
    size = size or 17
    local icon = BNR.specIcon and BNR:specIcon(class, spec, role)
    if icon then
        return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(icon, size, size)
    end
    return ("|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:%d:%d:0:0:64:64:%s|t"):format(size, size, ROLE_PIXELS[role or "DAMAGER"] or ROLE_PIXELS.DAMAGER)
end

-- "MS [icon]  |  OS [icon]" for the Spec column
function UI.specColumnText(entry)
    local text = "MS " .. UI.specIconText(entry.class, entry.spec, entry.role, 17)
    if entry.offRole then
        text = text .. " |cff707070|||r OS " .. UI.specIconText(entry.class, entry.offSpec, entry.offRole, 17)
    end
    return text
end

-- tooltip lines: "Mainspec: Healer - Holy", "Offspec: Tank - Protection"
function UI.specLines(entry)
    local function line(role, spec)
        return BNR.ROLE_NAMES[role or "DAMAGER"] .. (spec and (" - " .. T(spec)) or "")
    end
    if not entry.offRole then
        return { { line(entry.role, entry.spec), 1, 1, 1 } }
    end
    return {
        { T("Mainspec: %s"):format(line(entry.role, entry.spec)), 1, 1, 1 },
        { T("Offspec: %s"):format(line(entry.offRole, entry.offSpec)), 0.75, 0.75, 0.75 },
    }
end

local function roleButton(parent, role)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(46, 46)
    button.glow = button:CreateTexture(nil, "BACKGROUND")
    button.glow:SetPoint("CENTER")
    button.glow:SetSize(64, 64)
    button.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    button.glow:SetBlendMode("ADD")
    button.glow:SetVertexColor(1, 0.82, 0.2, 0.9)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    UI.setBigRoleIcon(button.icon, role)
    button.check = button:CreateTexture(nil, "OVERLAY")
    button.check:SetSize(20, 20)
    button.check:SetPoint("BOTTOMLEFT", -4, -4)
    button.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button.role = role
    function button:SetRole(newRole)
        self.role = newRole
        UI.setBigRoleIcon(self.icon, newRole)
    end
    function button:SetSelected(on)
        self.glow:SetShown(on)
        self.check:SetShown(on)
        self.icon:SetDesaturated(not on)
        self.icon:SetAlpha(on and 1 or 0.7)
    end
    return button
end

function UI:buildMain()
    if self.main then
        return self.main
    end
    local frame = Style:window("BNRRaidMainFrame", "BNR RTR - Ready to Raid", WIDTH, HEIGHT, BNR.EMBLEM)
    self.main = frame
    local body = frame.body
    local mark = Style:watermark(body, 300, 0.07)
    mark:SetPoint("CENTER", body, "CENTER", LEFT_W / 2, -10)

    UI:buildLanguageButton(frame)

    ------------------------------------------------------------------ left
    local left = Style:inset(body)
    left:SetPoint("TOPLEFT", 14, -68)
    left:SetPoint("BOTTOMLEFT", 14, 44)
    left:SetWidth(LEFT_W)
    frame.left = left

    local listBar = Style:sectionBar(body, LEFT_W, 24)
    listBar:SetPoint("BOTTOMLEFT", left, "TOPLEFT", 0, 2)
    frame.listBar = listBar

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

    frame.newButton = Style:button(body, "New raid", 120, function()
        UI:openPage("editor", nil)
    end)
    frame.newButton:SetPoint("BOTTOMLEFT", 14, 14)
    Style:tooltip(frame.newButton, "New raid", { "Plan a raid: pick the raid, its leader, the day and time. Everyone in the guild with BNR RTR sees it and can sign up." })

    frame.historyButton = Style:button(body, "History", 110, function()
        UI:openPage("history")
    end)
    Style:tooltip(frame.historyButton, "History", { "Past raids and who really came." })

    frame.welcome = BNR:newText(body, "GameFontHighlight")
    frame.welcome:SetPoint("TOPLEFT", left, "TOPRIGHT", 40, -30)
    frame.welcome:SetPoint("RIGHT", body, "RIGHT", -40, 0)
    frame.welcome:SetJustifyH("LEFT")
    frame.welcome:SetSpacing(6)

    ------------------------------------------------------------------ right
    -- everything on the right is a "page" (raid view, new raid, team, gear);
    -- buttons open a page here instead of a new window, the arrow on a page goes back.
    local host = CreateFrame("Frame", nil, body)
    host:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 54)
    host:SetPoint("BOTTOMRIGHT", -14, 14)
    frame.pageHost = host
    UI.pages = {}

    local right = CreateFrame("Frame", nil, host)
    right:SetAllPoints()
    frame.right = right
    UI.pages.detail = right

    local iconHolder = CreateFrame("Frame", nil, right, BackdropTemplateMixin and "BackdropTemplate" or nil)
    iconHolder:SetSize(48, 48)
    iconHolder:SetPoint("TOPLEFT", 0, 0)
    if iconHolder.SetBackdrop then
        iconHolder:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                                 insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        iconHolder:SetBackdropColor(0, 0, 0, 1)
        iconHolder:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    end
    frame.raidIcon = iconHolder:CreateTexture(nil, "ARTWORK")
    frame.raidIcon:SetPoint("TOPLEFT", 3, -3)
    frame.raidIcon:SetPoint("BOTTOMRIGHT", -3, 3)

    frame.raidTitle = BNR:newText(right, "GameFontNormalLarge")
    frame.raidTitle:SetPoint("TOPLEFT", iconHolder, "TOPRIGHT", 10, -2)
    frame.raidTitle:SetPoint("RIGHT", -34, 0) -- room for the pencil
    frame.raidTitle:SetJustifyH("LEFT")
    frame.raidTitle:SetWordWrap(false)
    -- the whole name on mouse-over (a long one is cut)
    frame.raidTitleHit = CreateFrame("Frame", nil, right)
    frame.raidTitleHit:SetPoint("TOPLEFT", frame.raidTitle, "TOPLEFT", 0, 0)
    frame.raidTitleHit:SetSize(200, 22) -- as wide as the name shown (set in refreshMain), never over the pencil
    frame.raidTitleHit:EnableMouse(true)
    frame.raidTitleHit:SetScript("OnEnter", function(self)
        local event = BNR:getEvent(UI.selected)
        if event then
            BNR:showTip(self, "ANCHOR_BOTTOMLEFT", nil, UI.raidTipLines(event))
        end
    end)
    frame.raidTitleHit:SetScript("OnLeave", function() BNR:hideTip() end)
    -- small square pencil button right after the raid's name: edit the raid (who may edit only)
    frame.editButton = smallButton(right, function()
        UI:openPage("editor", UI.selected)
    end)
    frame.editButton:SetSize(24, 24)
    frame.editButton.icon:SetSize(16, 16)
    frame.editButton.icon:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
    frame.editButton:SetScript("OnEnter", function(self)
        BNR:showTip(self, "ANCHOR_RIGHT", T("Edit raid"), { T("Change the raid, day, time, minimum GearScore or note.") })
    end)
    frame.editButton:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    frame.raidWhen = BNR:newText(right, "GameFontHighlight")
    frame.raidWhen:SetPoint("TOPLEFT", frame.raidTitle, "BOTTOMLEFT", 0, -5)
    frame.raidWhen:SetPoint("RIGHT", 0, 0)
    frame.raidWhen:SetJustifyH("LEFT")
    UI:buildDayPicker(frame, right)
    frame.raidNote = BNR:newText(right, "GameFontHighlightSmall")
    frame.raidNote:SetPoint("TOPLEFT", iconHolder, "BOTTOMLEFT", 0, -6)
    frame.raidNote:SetPoint("RIGHT", 0, 0)
    frame.raidNote:SetJustifyH("LEFT")
    frame.raidNote:SetTextColor(0.85, 0.82, 0.7)
    -- "Continues: <raid> (day)" (back to the one before) / "Back to the latest raid": a click opens the other raid
    local function chainButton()
        local button = CreateFrame("Button", nil, right)
        button:SetHeight(22)
        button.text = BNR:newText(button, "GameFontHighlightSmall")
        button.text:SetPoint("RIGHT", 0, 0)
        button.text:SetJustifyH("RIGHT")
        button.text:SetWordWrap(false)
        button:SetScript("OnEnter", function(self)
            self.text:SetAlpha(0.75)
            local other = self.target and BNR:getEvent(self.target)
            if other then
                local lines = UI.raidTipLines(other)
                table.insert(lines, { T("Click: open this raid"), 0.6, 0.6, 0.6 })
                BNR:showTip(self, "ANCHOR_BOTTOMRIGHT", nil, lines)
            end
        end)
        button:SetScript("OnLeave", function(self)
            self.text:SetAlpha(1)
            BNR:hideTip()
        end)
        button:SetScript("OnClick", function(self)
            if self.target and BNR:getEvent(self.target) then
                UI.selected = self.target
                UI:resetPages()
                UI:refreshMain()
                -- the page changed under the mouse: the tooltip follows (or goes when this link is gone)
                BNR:hideTip()
                if self:IsShown() and self:IsMouseOver() then
                    self:GetScript("OnEnter")(self)
                end
            end
        end)
        button:Hide()
        return button
    end
    -- the days of a raid over several days, right of the title: "T5 17  T6 18  T7 19"
    frame.dayStrip = CreateFrame("Frame", nil, right)
    frame.dayStrip:SetHeight(22)
    frame.dayStrip:SetPoint("TOPRIGHT", 0, -4)
    frame.dayStrip.buttons = {}
    frame.chainLink = chainButton()   -- the raid before (the notes' line)
    frame.latestLink = chainButton()  -- back to the newest (the notes' line, or one line up when both show)
    ---------------------------------------------------------- your sign-up
    local myBar = Style:sectionBar(right, 10, 24)
    myBar:SetPoint("TOPLEFT", 0, -78)
    myBar:SetPoint("RIGHT", 0, 0)
    myBar.text:SetText("Your sign-up")
    frame.myBar = myBar
    frame.myState = BNR:newText(myBar, "GameFontHighlightSmall")
    frame.myState:SetPoint("RIGHT", -12, 0)
    frame.myState:SetJustifyH("RIGHT")

    -- not signed up yet: roles of your class, gear, note, Sign up
    local signup = CreateFrame("Frame", nil, right)
    signup:SetPoint("TOPLEFT", myBar, "BOTTOMLEFT", 0, -6)
    signup:SetPoint("RIGHT", 0, 0)
    signup:SetHeight(104)
    frame.signupBox = signup
    -- tabs: Mainspec | [x] Offspec (the offspec only for classes with two roles or more)
    UI.roleTab = 1
    frame.specTabs = {}
    for index, label in ipairs({ "Mainspec", "Offspec" }) do
        local tab = CreateFrame("Button", nil, signup, BackdropTemplateMixin and "BackdropTemplate" or nil)
        tab:SetSize(index == 1 and 80 or 104, 20)
        tab:SetPoint("TOPLEFT", index == 1 and 0 or 84, 0)
        if tab.SetBackdrop then
            tab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                              insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        end
        tab.text = BNR:newText(tab, "GameFontNormalSmall")
        tab.text:SetPoint("CENTER", index == 2 and 8 or 0, 0)
        tab.label = label
        tab:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        frame.specTabs[index] = tab
    end
    local check = CreateFrame("CheckButton", nil, frame.specTabs[2], "UICheckButtonTemplate")
    check:SetSize(20, 20)
    check:SetPoint("LEFT", 2, 0)
    frame.offCheck = check
    local function offTip(owner)
        local _, myClass = UnitClass("player")
        local count = 0
        for _, role in ipairs(BNR.ROLES) do
            if BNR:canPlay(myClass, role) then
                count = count + 1
            end
        end
        if #BNR:specOptions(myClass) < 2 then
            BNR:showTip(owner, "ANCHOR_TOP", T("Offspec"), { T("Your class has only one role.") })
        else
            BNR:showTip(owner, "ANCHOR_TOP", T("Offspec"), { T("Tick it to sign up with a second spec too. It is only shown to the others; the team counts your mainspec."),
                { T("It can't be changed after signing up (cancel and sign up again)."), 1, 0.6, 0.2 } })
        end
    end
    check:SetScript("OnEnter", offTip)
    check:SetScript("OnLeave", function() BNR:hideTip() end)
    frame.specTabs[2]:SetScript("OnEnter", offTip)
    frame.specTabs[2]:SetScript("OnLeave", function() BNR:hideTip() end)
    check:SetScript("OnClick", function(self)
        UI.offOn = not UI.offOn -- the box is set again from this on the refresh
        UI.roleTab = UI.offOn and 2 or 1
        UI:refreshMain()
    end)
    frame.specTabs[1]:SetScript("OnClick", function()
        UI.roleTab = 1
        UI:refreshMain()
    end)
    frame.specTabs[2]:SetScript("OnClick", function()
        if UI.offOn then
            UI.roleTab = 2
            UI:refreshMain()
        end
    end)
    -- what you sign up as: a spec with its role (its icon, the role in the corner), up to 4 (a druid)
    frame.specButtons = {}
    for index = 1, 4 do
        local button = roleButton(signup, "DAMAGER")
        button:SetSize(44, 44)
        -- round, like the talent window's tree icons: the spec's icon cut to a circle, in a ring
        -- (gold when picked). Mask textures: an icon's own square border is cut off by a mask a bit
        -- smaller than the icon. (A masked texture can't take tex coords.)
        button.glow:Hide()
        local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
        local function circle(layer, sub, size)
            local texture = button:CreateTexture(nil, layer, nil, sub)
            texture:SetPoint("CENTER")
            texture:SetSize(size, size)
            if button.CreateMaskTexture then
                local mask = button:CreateMaskTexture()
                if mask then
                    mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                    mask:SetPoint("CENTER")
                    mask:SetSize(size, size)
                    texture:AddMaskTexture(mask)
                end
            end
            return texture
        end
        button.edge = circle("BACKGROUND", 0, 46)
        button.edge:SetColorTexture(0, 0, 0, 0.9)
        button.ring = circle("BACKGROUND", 1, 44)
        button.ring:SetColorTexture(1, 1, 1, 1)
        button.inner = circle("BACKGROUND", 2, 39)
        button.inner:SetColorTexture(0, 0, 0, 1)
        button.icon:Hide()
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("CENTER")
        button.icon:SetSize(44, 44) -- (the mask below is smaller: the icon's square border falls outside)
        if button.CreateMaskTexture then
            local mask = button:CreateMaskTexture()
            if mask then
                mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                mask:SetPoint("CENTER")
                mask:SetSize(37, 37)
                button.icon:AddMaskTexture(mask)
            end
        end
        button.roleIcon = button:CreateTexture(nil, "ARTWORK")
        button.roleIcon:SetPoint("CENTER")
        button.roleIcon:SetSize(30, 30)
        button.roleIcon:Hide()
        button:SetHighlightTexture("")
        button.hover = circle("HIGHLIGHT", 0, 37)
        button.hover:SetColorTexture(1, 1, 1, 0.18)
        -- the role: a rounded square in the corner
        button.plate = CreateFrame("Frame", nil, button, BackdropTemplateMixin and "BackdropTemplate" or nil)
        button.plate:SetSize(28, 28)
        button.plate:SetPoint("BOTTOMRIGHT", 10, -6)
        button.plate:SetFrameLevel(button:GetFrameLevel() + 3)
        if button.plate.SetBackdrop then
            button.plate:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                                       insets = { left = 2, right = 2, top = 2, bottom = 2 } })
            button.plate:SetBackdropColor(0.05, 0.04, 0.03, 0.95)
        end
        button.badge = button.plate:CreateTexture(nil, "OVERLAY")
        button.badge:SetSize(23, 23)
        button.badge:SetPoint("CENTER")
        button.check:SetDrawLayer("OVERLAY", 3)
        function button:SetSelected(on)
            self.ring:SetVertexColor(on and 1 or 0.25, on and 0.82 or 0.22, on and 0 or 0.18, 1)
            self.check:SetShown(on)
            self.icon:SetDesaturated(not on); self.roleIcon:SetDesaturated(not on)
            self.icon:SetAlpha(on and 1 or 0.75); self.roleIcon:SetAlpha(on and 1 or 0.75)
            if self.plate.SetBackdropBorderColor then
                self.plate:SetBackdropBorderColor(on and 1 or 0.5, on and 0.82 or 0.45, on and 0 or 0.35, 1)
            end
        end
        button.index = index
        button:SetScript("OnClick", function(self)
            if UI.roleTab == 2 then
                UI.offPick = self.index
            else
                UI.myPick = self.index
            end
            UI:refreshMain()
        end)
        button:SetScript("OnEnter", function(self)
            if self.option then
                BNR:showTip(self, "ANCHOR_TOP", BNR:specOptionText(self.option), { T(UI.roleTab == 2 and "Your offspec in this raid." or "What you will play in this raid.") })
            end
        end)
        button:SetScript("OnLeave", function() BNR:hideTip() end)
        frame.specButtons[index] = button
    end
    frame.myGear = BNR:newText(signup, "GameFontHighlightSmall")
    frame.myGear:SetPoint("TOPLEFT", 238, -4) -- (room for 4 round specs: a druid)
    frame.myGear:SetPoint("RIGHT", 0, 0)
    frame.myGear:SetJustifyH("LEFT")
    frame.noteBox = CreateFrame("EditBox", nil, signup, "InputBoxTemplate")
    frame.noteBox:SetSize(220, 20)
    frame.noteBox:SetAutoFocus(false)
    frame.noteBox:SetMaxLetters(60)
    frame.noteBox:SetFontObject("BNRRP_ChatFontNormal")
    frame.noteBox:SetPoint("TOPLEFT", frame.myGear, "BOTTOMLEFT", 6, -6)
    frame.noteBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.noteBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    frame.noteHint = BNR:newText(frame.noteBox, "GameFontDisableSmall")
    frame.noteHint:SetPoint("LEFT", 2, 0)
    frame.noteBox:SetScript("OnTextChanged", function(self)
        frame.noteHint:SetShown(self:GetText() == "" and not self:HasFocus())
    end)
    frame.noteBox:SetScript("OnEditFocusGained", function() frame.noteHint:Hide() end)
    frame.noteBox:SetScript("OnEditFocusLost", function(self) frame.noteHint:SetShown(self:GetText() == "") end)
    frame.signButton = Style:button(signup, "Sign up", 130, function()
        local event = BNR:getEvent(UI.selected)
        if event and UI.editMine == event.id then
            -- changing my sign-up: the new spec, role, offspec and note
            local _, myClass = UnitClass("player")
            local options = BNR:specOptions(myClass)
            local main = options[UI.myPick or 1] or options[1]
            local off = UI.offOn and UI.offPick and UI.offPick ~= UI.myPick and options[UI.offPick] or nil
            UI.editMine = nil
            if not BNR:changeSignup(event, main.role, strtrim(frame.noteBox:GetText() or ""), off and off.role or nil, main.spec, off and off.spec or nil) then
                BNR:print(T("The raid has started: your sign-up can't be changed any more."))
            end
            frame.noteBox:ClearFocus()
            UI:refreshMain()
            return
        end
        if event then
            BNR:updateMyGear(false)
            local _, myClass = UnitClass("player")
            local options = BNR:specOptions(myClass)
            local main = options[UI.myPick or 1] or options[1]
            local off = UI.offOn and UI.offPick and UI.offPick ~= UI.myPick and options[UI.offPick] or nil
            local offRole = off and off.role or nil
            local note = strtrim(frame.noteBox:GetText() or "")
            local function go()
                BNR:signUp(event, main.role, note, offRole, main.spec, off and off.spec or nil)
                frame.noteBox:ClearFocus()
                if offRole and not BNR:haveBothSpecs() then
                    -- so the leader sees both specs: switch talents once
                    BNR:popup("BNRRAID_BOTH_SPECS", "Please switch to your other talent spec once, so the leader can see both of your specs.",
                        "OK", false)
                end
            end
            -- already going to this raid this week, or to another raid at the same time: ask first
            local text = UI.doubleSignupText(event)
            if text then
                BNR:popup("BNRRAID_DOUBLE", text, "Sign up anyway", "Cancel", nil, nil, nil, { go = go })
            else
                go()
            end
        end
    end)
    frame.signButton:SetPoint("TOPLEFT", 0, -76)
    -- changing a sign-up: back without saving
    frame.backButton = Style:button(signup, "Cancel", 100, function()
        UI.editMine = nil
        UI.shownEvent = nil -- (the picks go back to the sign-up's)
        UI:refreshMain()
    end)
    frame.backButton:SetTint(1, 0.82, 0.15)
    frame.backButton:SetPoint("LEFT", frame.signButton, "RIGHT", 10, 0)
    frame.backButton:Hide()
    Style:tooltip(frame.signButton, "Sign up", { "Your role and gear (iLvl / GS) are sent with it.",
        "The leader then adds you to the team (you confirm) or puts you on the bench." })

    -- signed up: your role, Cancel sign-up, and the leader's notice on the right
    local signed = CreateFrame("Frame", nil, right)
    signed:SetPoint("TOPLEFT", myBar, "BOTTOMLEFT", 0, -6)
    signed:SetPoint("RIGHT", 0, 0)
    signed:SetHeight(104)
    frame.signedBox = signed

    frame.myRoleIcon = roleButton(signed, "DAMAGER")
    frame.myRoleIcon:SetPoint("TOPLEFT", 4, -2)
    frame.myRoleIcon:SetSelected(true)
    frame.myRoleIcon:EnableMouse(false)
    frame.myRoleText = BNR:newText(signed, "GameFontHighlight")
    frame.myRoleText:SetPoint("LEFT", frame.myRoleIcon, "RIGHT", 10, 0)
    frame.myRoleText:SetPoint("RIGHT", signed, "RIGHT", -10, 0) -- (the whole width: "Offspec: DPS (Destruction)" on one line)
    frame.myRoleText:SetJustifyH("LEFT")
    frame.cancelButton = Style:button(signed, "Cancel sign-up", 140, function()
        local event = BNR:getEvent(UI.selected)
        if event and not BNR:isLeaderOf(event, BNR:me()) then
            BNR:popup("BNRRAID_CANCEL_SIGNUP", "Cancel your sign-up for |cffffd040%s|r?", "Yes", "No", nil, event.title, nil, event.id)
        end
    end)
    frame.cancelButton:SetTint(1, 0.82, 0.15)
    frame.cancelButton:SetPoint("TOPLEFT", 0, -58)
    -- change the spec (role, offspec, note) until the raid starts: the sign-up form again, with "Save"
    frame.changeButton = Style:button(signed, "Change spec", 100, function()
        local event = BNR:getEvent(UI.selected)
        if event and BNR:changeBlockedByTeam(event) then
            frame.changeNote:SetText("In a team: your spec can't be changed. Ask the leader to move you back to Confirmed first.")
            frame.changeNote:Show()
            UI.changeNoteToken = (UI.changeNoteToken or 0) + 1
            local token = UI.changeNoteToken
            BNR:after(8, function()
                if UI.changeNoteToken == token then
                    frame.changeNote:Hide()
                end
            end)
            return
        end
        if event and BNR:canChangeSignup(event) then
            UI.editMine = event.id
            UI.shownEvent = nil -- (the picks start from the sign-up's)
            UI:refreshMain()
        end
    end)
    frame.changeButton:SetTint(1, 0.82, 0.15)
    -- (in a team: why it can't be changed now)
    frame.changeNote = BNR:newText(signed, "GameFontNormalSmall")
    frame.changeNote:SetPoint("LEFT", frame.changeButton, "RIGHT", 10, 0) -- (in a team: no letter shown there)
    frame.changeNote:SetPoint("RIGHT", signed, "RIGHT", -8, 0) -- (inside the window, wraps on 2 lines)
    frame.changeNote:SetWordWrap(true)
    frame.changeNote:SetJustifyH("LEFT")
    frame.changeNote:SetTextColor(1, 0.45, 0.35)
    frame.changeNote:Hide()
    Style:tooltip(frame.changeButton, "Change spec", { "Pick another spec, role or offspec, or change your note.",
        "Where you stand stays (team, bench, your answer). Until the raid starts." })
    frame.notice = UI:buildInlineNotice(signed)
    frame.notice:SetPoint("TOPLEFT", 250, 0)
    frame.notice:SetPoint("TOPRIGHT", 0, 0)
    frame.notice:SetHeight(104)

    ---------------------------------------------------------- everyone's sign-ups
    local listTitle = Style:sectionBar(right, 10, 24)
    listTitle:SetPoint("TOPLEFT", 0, -212)
    listTitle:SetPoint("RIGHT", 0, 0)
    frame.signupBar = listTitle
    frame.roleSummary = BNR:newText(listTitle, "GameFontHighlightSmall")
    frame.roleSummary:SetPoint("RIGHT", -12, 0)

    local header = CreateFrame("Frame", nil, right)
    header:SetPoint("TOPLEFT", listTitle, "BOTTOMLEFT", 0, -4)
    header:SetSize(540, 16)
    for _, column in ipairs(COLUMNS) do
        local text = BNR:newText(header, "GameFontNormalSmall")
        text:SetPoint("LEFT", column.x, 0)
        text:SetWidth(column.w)
        text:SetJustifyH((column.key == "ilvl" or column.key == "gs") and "RIGHT" or "LEFT")
        text:SetText(column.title)
    end

    local list = Style:inset(right)
    list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    list:SetPoint("BOTTOMRIGHT", 0, 34)
    frame.signupInset = list
    UI:buildAskBar(frame, right)
    local rows, rowContent = Style:scrollList(list, 530)
    rows:SetPoint("TOPLEFT", 4, -4)
    rows:SetPoint("BOTTOMRIGHT", -22, 4)
    frame.rowScroll, frame.rowContent, frame.rows = rows, rowContent, {}
    frame.noSignups = BNR:newText(list, "GameFontDisable")
    frame.noSignups:SetPoint("TOP", 0, -20)

    -- bottom buttons (leader / officers: team, edit, cancel; everyone: team view)
    frame.teamsButton = Style:button(right, "Team", 110, function()
        UI:openPage("teams", UI.selected)
    end)
    frame.teamsButton:SetPoint("BOTTOMLEFT", 0, 4)
    frame.deleteButton = Style:button(right, "Cancel raid", 110, function()
        local event = BNR:getEvent(UI.selected)
        if event then
            -- a raid over several days: this day and the ones after it are cancelled, the earlier ones leave the list
            local days = #BNR:chainOf(event)
            if days > 1 then
                BNR:popup("BNRRAID_DELETE", "Cancel |cffffd040%s|r?\nIt runs over %s days: this day and every day after it are cancelled, the earlier days leave the raid list, with their sign-ups and teams.\nHistory keeps the days that were played.",
                    "Cancel all", "No", nil, event.title, tostring(days), { id = event.id, chain = true })
            else
                BNR:popup("BNRRAID_DELETE", "Cancel |cffffd040%s|r?\nEveryone will see it is cancelled.", "Yes", "No", nil, event.title, nil, event.id)
            end
        end
    end)
    frame.deleteButton:SetPoint("LEFT", frame.teamsButton, "RIGHT", 6, 0)
    -- a started raid, another day: the same raid and people (teal: it goes on, not red like the rest)
    frame.continueButton = Style:button(right, "Continue", 110, function()
        local event = BNR:getEvent(UI.selected)
        if event and BNR:canContinue(event) then
            local leader = BNR:continueLeaderOnline(event)
            if leader then
                -- not the raid's leader: always asked first (let the leader do it, or go ahead anyway)
                BNR:popup("BNRRAID_CONTINUE_LEADER", "Let the leader of this raid, %s, do it.", "Continue anyway", "Cancel", nil,
                    BNR:colorName(leader, (BNR:guildMember(leader) or {}).class), nil, event.id)
            else
                UI:openPage("editor", { continueFrom = event.id })
            end
        end
    end)
    frame.continueButton:SetTint(0.25, 0.75, 0.8)
    frame.continueButton:SetPoint("LEFT", frame.deleteButton, "RIGHT", 6, 0)
    Style:tooltip(frame.continueButton, "Continue", { "Plan this raid again another day (same lockout before the weekly reset):",
        "same raid, leader, minimum GS and note; who was in the team is invited again." })

    Style:scaleGrip(frame, "main")
    -- the version in use, bottom right (and a newer one when someone in the guild has it)
    frame.versionTag = CreateFrame("Frame", nil, frame)
    frame.versionTag:SetSize(220, 14)
    frame.versionTag:SetPoint("RIGHT", frame.languageButton, "LEFT", -10, 0) -- in the title bar, left of EN / VI
    frame.versionTag:SetFrameLevel(frame.languageButton:GetFrameLevel())
    frame.versionTag.text = BNR:newText(frame.versionTag, "GameFontDisableSmall")
    frame.versionTag.text:SetPoint("RIGHT", 0, 0)
    frame.versionTag.text:SetJustifyH("RIGHT")
    frame.versionTag:EnableMouse(true)
    frame.versionTag:SetScript("OnEnter", function(self)
        local lines = { { T("Version in use: %s"):format(BNR.version), 1, 1, 1 } }
        if BNR.newestVersion then
            table.insert(lines, { T("Someone in the guild has %s: update it in the CurseForge app."):format(BNR.newestVersion), 1, 0.6, 0.2, true })
        end
        BNR:showTip(self, "ANCHOR_BOTTOMLEFT", "BNR RTR", lines)
    end)
    frame.versionTag:SetScript("OnLeave", function() BNR:hideTip() end)
    -- loading state, left of the version: "Loading data" (turning yellow arrows) / "Up to date" (green tick).
    -- A click asks the guild again (not more often than every 30 seconds).
    local sync = CreateFrame("Button", nil, frame)
    frame.syncTag = sync
    sync:SetSize(120, 16)
    sync:SetPoint("RIGHT", frame.versionTag, "LEFT", -12, 0)
    sync:SetFrameLevel(frame.languageButton:GetFrameLevel())
    sync.icon = sync:CreateTexture(nil, "ARTWORK")
    sync.icon:SetSize(14, 14)
    sync.icon:SetPoint("LEFT", 0, 0)
    sync.text = BNR:newText(sync, "GameFontNormalSmall")
    sync.text:SetPoint("LEFT", sync.icon, "RIGHT", 4, 0)
    sync:SetScript("OnClick", function()
        if BNR:syncAgain() then
            UI:refreshSyncTag()
        end
        if sync:IsMouseOver() then
            sync:GetScript("OnEnter")(sync)
        end
    end)
    sync:SetScript("OnEnter", function(self)
        local lines = UI.syncTipLines()
        local title = table.remove(lines, 1) -- (the first line is the title: "Up to date"...)
        BNR:showTip(self, "ANCHOR_BOTTOM", title[1], lines)
    end)
    sync:SetScript("OnLeave", function() BNR:hideTip() end)
    sync:Hide()
    UI:refreshVersionTag()
    frame:HookScript("OnHide", function()
        UI:resetPages() -- open again on the raid view
    end)
    frame:SetScript("OnShow", function()
        BNR:requestGuildRoster()
        BNR:updateMyGear(false)
        UI:refreshMain()
    end)
    return frame
end

-- after signing up with an offspec, when one of the two specs isn't known yet
-- the warning before signing up twice for one raid in a week / for two raids at once (nil: nothing to say)
function UI.doubleSignupText(event)
    local sameRaid, sameTime = BNR:otherSignups(event, BNR:me())
    if #sameRaid == 0 and #sameTime == 0 then
        return nil
    end
    local parts = {}
    if #sameTime > 0 then
        table.insert(parts, "|cffff6060" .. BNR.T("At about the same time you are signed up for:") .. "|r")
        for _, item in ipairs(sameTime) do
            table.insert(parts, BNR:otherSignupLine(item))
        end
    end
    local other = {}
    for _, item in ipairs(sameRaid) do
        local listed = false
        for _, clash in ipairs(sameTime) do
            listed = listed or clash.event == item.event
        end
        if not listed then
            table.insert(other, item)
        end
    end
    if #other > 0 then
        table.insert(parts, "|cffff9040" .. BNR.T("This week you already signed up for this raid:") .. "|r")
        for _, item in ipairs(other) do
            table.insert(parts, BNR:otherSignupLine(item))
        end
        table.insert(parts, BNR.T("One lockout a week (reset: Tuesday night): you can only go once."))
    end
    table.insert(parts, " ")
    table.insert(parts, BNR.T("Sign up anyway?"))
    return (table.concat(parts, "\n"):gsub("%%", "%%%%"))
end

StaticPopupDialogs.BNRRAID_DOUBLE = {
    text = "", button1 = "Sign up anyway", button2 = "Cancel",
    OnAccept = function(_, data)
        if data and data.go then
            data.go()
        end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs.BNRRAID_BOTH_SPECS = {
    text = "", button1 = OKAY or "OK",
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs.BNRRAID_DELETE = {
    text = "Cancel %s?",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function(_, data)
        local chain = type(data) == "table" and data.chain
        local event = BNR:getEvent(type(data) == "table" and data.id or data)
        if event then
            if chain then
                BNR:deleteFrom(event)
            else
                BNR:deleteEvent(event)
            end
            BNR:print(BNR.T(chain and "%s was cancelled (all its days)." or "%s was cancelled."):format(event.title))
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs.BNRRAID_CONTINUE_LEADER = {
    text = "Let the leader of this raid, %s, do it.",
    button1 = "Continue anyway",
    button2 = "Cancel",
    OnAccept = function(_, id)
        local event = BNR:getEvent(id)
        if event and BNR:canContinue(event) then
            UI:openPage("editor", { continueFrom = event.id })
        end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs.BNRRAID_CANCEL_SIGNUP = {
    text = "Cancel your sign-up for %s?",
    button1 = "Yes",
    button2 = "No",
    OnAccept = function(_, id)
        local event = BNR:getEvent(id)
        if event then
            BNR:cancelSignup(event)
            BNR:print(BNR.T("You cancelled your sign-up for %s."):format(event.title))
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
-- sign-ups: in the team first (confirmed, pending, declined), bench, signed up, cancelled last
-- sign-up list order: the team first, those who said No near the end (only cancelled ones after them)
local STATE_ORDER = { team = 1, confirmed = 2, pending = 3, bench = 4, signed = 5, declined = 6, cancelled = 7 }

function UI:refreshMain()
    self:refreshSyncTag()
    local frame = self.main
    if not frame or not frame:IsShown() then
        return
    end
    frame.title:SetText(BNR.testMode and "BNR RTR - Ready to Raid (TEST)" or "BNR RTR - Ready to Raid")
    frame.languageButton:Refresh()

    local all, allUpcoming = BNR:eventList()
    -- a started raid that goes on in a "Continue" raid hides behind it (a link in the new raid's page opens it);
    -- the newest day cancelled: the whole chain goes from the list (History keeps the days played)
    local events, upcoming = {}, 0
    for index, event in ipairs(all) do
        if BNR:shownInList(event) then -- a raid over several days: one card, the day it is at
            table.insert(events, event)
            if index <= allUpcoming then
                upcoming = upcoming + 1
            end
        end
    end
    if not BNR:getEvent(self.selected) then
        self.selected = events[1] and events[1].id or nil
    end
    frame.listBar.text:SetText(T("Upcoming raids (%d)"):format(upcoming))
    frame.remindCheck:SetChecked(BNR.db.settings.loginList ~= false)
    frame.newButton:SetShown(BNR:canCreate())
    frame.historyButton:ClearAllPoints()
    if frame.newButton:IsShown() then
        frame.historyButton:SetPoint("LEFT", frame.newButton, "RIGHT", 8, 0)
    else
        frame.historyButton:SetPoint("BOTTOMLEFT", frame.body, "BOTTOMLEFT", 14, 14)
    end

    -- the raids of this week that already started: under their own bar, which folds them away (remembered)
    local header = frame.weekHeader
    if not header then
        header = Style:sectionBar(frame.cardContent, LEFT_W - 30, WEEK_HEADER_H, function(collapsed)
            BNR.db.settings.startedFolded = collapsed and true or nil
            UI:refreshMain()
        end)
        header.text:SetFontObject(BNR:fontName("GameFontNormalSmall")) -- (the addon's font: Vietnamese letters)
        header.text:SetTextColor(1, 0.6, 0.2)
        -- an arrow instead of the "-" / "+": down = open, right = folded
        header.dash:SetAlpha(0)
        header.plus:SetAlpha(0)
        header.arrow = header:CreateTexture(nil, "OVERLAY")
        header.arrow:SetSize(18, 18)
        header.arrow:SetPoint("RIGHT", -6, 0)
        header:HookScript("OnEnter", function(self)
            BNR:showTip(self, "ANCHOR_RIGHT", T("Started this week"),
                { T("These raids already started. Their cards stay until the weekly reset, so a team can go on another day with the same people (same lockout)."),
                  { T("Click: fold / unfold them."), 0.6, 0.6, 0.6 } })
        end)
        header:HookScript("OnLeave", function()
            BNR:hideTip()
        end)
        frame.weekHeader = header
    end
    local folded = BNR.db.settings.startedFolded and true or false
    header:SetCollapsed(folded)
    header.arrow:SetTexture(folded and "Interface\\ChatFrame\\ChatFrameExpandArrow" or "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    header:Hide()
    local y = 0
    for index, event in ipairs(events) do
        local started = index > upcoming
        if index == upcoming + 1 then
            if index > 1 then
                y = y + 4
            end
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", 0, -y)
            header.text:SetText(T("Started - kept until the weekly reset (%d)"):format(#events - upcoming))
            header:Show()
            y = y + WEEK_HEADER_H + 4
        end
        local card = frame.cards[index] or newCard(frame.cardContent)
        frame.cards[index] = card
        if started and folded then
            card:Hide()
        else
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", 0, -y)
            paintCard(card, event, event.id == self.selected)
            card:Show()
            y = y + CARD_H
        end
    end
    for index = #events + 1, #frame.cards do
        frame.cards[index]:Hide()
    end
    frame.cardScroll:SetContentHeight(y)
    local noGuild = not BNR.testMode and not BNR:inGuild()
    if noGuild then
        frame.newButton:Hide()
        frame.historyButton:ClearAllPoints()
        frame.historyButton:SetPoint("BOTTOMLEFT", frame.body, "BOTTOMLEFT", 14, 14)
    end
    frame.empty:SetText(#events > 0 and "" or noGuild and ("|cffff9933" .. T("You are not in a guild.") .. "|r\n\n"
        .. T("BNR RTR plans raids for a guild: join one to see and plan its raids.")) or (BNR:canCreate() and T("No raids planned yet.\n\nClick \"New raid\" to plan one.")
        or T("No raids planned yet.\n\nYour officers will post raids here.")))

    local event = BNR:getEvent(self.selected)
    local page = self:currentPage()
    frame.pageHost:SetShown(event ~= nil or page ~= "detail")
    frame.right:SetShown(event ~= nil and page == "detail")
    frame.welcome:SetShown(event == nil and page == "detail")
    frame.welcome:SetText(T("|cffffd040How it works|r\n\n1.  An officer plans a raid: raid, leader, day and time.\n2.  Members sign up as Tank, Healer or DPS. Their iLvl and GearScore are sent by themselves.\n3.  The leader adds members to the team; they confirm Yes or No. Others can go on the bench.\n4.  The leader invites the team into the raid group.") .. (BNR.setTestMode and T("\n\n|cffb0b0b0Try it alone first: type /rtr test|r") or ""))
    if not event then
        return
    end

    -- header
    BNR:setRaidIcon(frame.raidIcon, event.raid)
    frame.raidTitle:SetText(event.title)
    local stripWidth = UI:dayStripWidth(event)
    frame.raidTitle:SetPoint("RIGHT", stripWidth > 0 and -(stripWidth + 40) or -34, 0)
    -- the pencil sits right after the name (the name is cut if too long)
    local maxWidth = frame.raidTitle:GetWidth() or 0
    local width = frame.raidTitle:GetStringWidth() or 0
    if maxWidth > 0 and width > maxWidth then
        width = maxWidth
    end
    frame.editButton:ClearAllPoints()
    frame.editButton:SetPoint("LEFT", frame.raidTitle, "LEFT", width + 8, 0)
    frame.raidTitleHit:SetWidth(math.max(1, width))
    frame.editButton:SetFrameLevel(frame.raidTitleHit:GetFrameLevel() + 2) -- the pencil stays on top
    local teams = BNR:teamCount(event)
    local several = UI:paintDayPicker(event) -- a raid over several days: its date is a drop-down of its days
    frame.raidWhen:SetText(("%s%s%s|r   %s %s"):format(several and "" or (BNR:whenText(event.time) .. "  "),
        BNR:hasStarted(event) and "|cffff9933" or "|cff70ff70", BNR:countdown(event.time),
        T(teams > 1 and "Leaders:" or "Leader:"), UI.leaderNames(event)))
    local note = teams > 1 and ("|cffb0b0b0" .. T("%d teams of %d") .. "|r   "):format(teams, BNR:raidSize(event))
        or ("|cffb0b0b0" .. T("%d players") .. "|r   "):format(BNR:raidSize(event))
    if (event.minGS or 0) > 0 then
        note = note .. ("|cffffd040" .. T("Min GS: %d") .. "|r   "):format(event.minGS)
    end
    frame.raidNote:SetText(note .. (event.note or ""))
    -- a raid over several days: its days in the title line, a click opens one (the old links stay hidden)
    frame.chainLink:Hide()
    frame.latestLink:Hide()
    frame.raidNote:SetPoint("RIGHT", 0, 0)
    UI:paintDayStrip(event)

    -- your sign-up
    local mine = BNR:mySignup(event)
    local myState = BNR:stateOf(event, mine)
    local signedUp = mine ~= nil and myState ~= "cancelled" and myState ~= "removed"
    local _, myClass = UnitClass("player")
    local options = BNR:specOptions(myClass)
    -- the option for a role and spec (the spec unknown: the first of that role)
    local function pickFor(role, spec)
        local first
        for index, option in ipairs(options) do
            if option.role == role then
                first = first or index
                if spec and option.spec == spec then
                    return index
                end
            end
        end
        return first
    end
    if self.shownEvent ~= event.id then
        self.shownEvent = event.id
        self.myPick = mine and mine.role and pickFor(mine.role, mine.spec) or nil
        self.offPick = mine and mine.offRole and pickFor(mine.offRole, mine.offSpec) or nil
        self.offOn = self.offPick ~= nil
        self.roleTab = 1
        frame.noteBox:SetText(mine and mine.note or "")
    end
    if not self.myPick or not options[self.myPick] then
        -- the spec of my talents (a druid's Feral Combat: as DPS)
        local _, spec, specRole = BNR:mySpec()
        self.myPick = pickFor(specRole, spec) or pickFor("DAMAGER", spec) or 1
    end
    self.myRole = options[self.myPick].role
    frame.myState:SetText(BNR:stateText(myState))
    if UI.editMine and (UI.editMine ~= event.id or not BNR:canChangeSignup(event)) then
        UI.editMine = nil -- (another raid shown, or this one started meanwhile)
    end
    local editing = signedUp and UI.editMine == event.id
    frame.signupBox:SetShown(not signedUp or editing)
    frame.signedBox:SetShown(signedUp and not editing)
    frame.backButton:SetShown(editing)
    if signedUp and not editing then
        frame.myRoleIcon:SetRole(mine.role or "DAMAGER")
        frame.myRoleIcon:SetSelected(true)
        frame.myRoleIcon.check:Hide()
        local leading = BNR:isLeaderOf(event, BNR:me())
        local mainText = BNR:specOptionText({ role = mine.role or "DAMAGER", spec = mine.spec })
        if mine.offRole and not leading then
            frame.myRoleText:SetText(T("Signed up as") .. "\n" .. T("Mainspec: %s"):format(mainText)
                .. "\n|cffb0b0b0" .. T("Offspec: %s"):format(BNR:specOptionText({ role = mine.offRole, spec = mine.offSpec })) .. "|r")
        else
            frame.myRoleText:SetText(T(leading and "Leading as %s" or "Signed up as %s"):format(mainText))
        end
        frame.cancelButton:SetText(T("Cancel sign-up"))
        frame.cancelButton:SetShown(myState ~= "rejected" and not leading) -- (not taken: nothing to cancel; a leader stays in)
        frame.changeButton:SetShown(BNR:canChangeSignup(event))
        frame.changeButton:ClearAllPoints()
        if frame.cancelButton:IsShown() then
            frame.changeButton:SetPoint("LEFT", frame.cancelButton, "RIGHT", 6, 0) -- (ends before the letter at x 250)
        else
            frame.changeButton:SetPoint("TOPLEFT", 0, -58)
        end
        UI:paintInlineNotice(frame.notice, event)
    else
        -- Mainspec / Offspec tabs: a spec each; the offspec, any other one (a druid: Feral as DPS and as tank)
        local playable = #options
        if playable < 2 then
            self.offOn, self.roleTab = false, 1
        end
        if self.offOn and (not self.offPick or self.offPick == self.myPick or not options[self.offPick]) then
            self.offPick = nil
            for index = 1, #options do
                if index ~= self.myPick then
                    self.offPick = index
                    break
                end
            end
        end
        self.offRole = self.offOn and self.offPick and options[self.offPick].role or nil
        frame.offCheck:SetChecked(self.offOn and true or false)
        frame.offCheck:SetEnabled(playable >= 2)
        for index, tab in ipairs(frame.specTabs) do
            local text = T(tab.label)
            if index == 1 then
                text = text .. " " .. UI.specIconText(myClass, options[self.myPick].spec, options[self.myPick].role, 15)
            elseif self.offOn and self.offPick then
                text = text .. " " .. UI.specIconText(myClass, options[self.offPick].spec, options[self.offPick].role, 15)
            end
            tab.text:SetText(text)
            tab.text:SetTextColor((index == 2 and not self.offOn) and 0.5 or 1, (index == 2 and not self.offOn) and 0.5 or 0.82, (index == 2 and not self.offOn) and 0.5 or 0)
            if UI.setTabLook then
                UI.setTabLook(tab, self.roleTab == index)
            end
        end
        local x = 4
        local picked = self.roleTab == 2 and self.offPick or self.myPick
        for index, button in ipairs(frame.specButtons) do
            local option = options[index]
            -- the offspec tab: not the mainspec's own pick
            local allowed = option ~= nil and not (self.roleTab == 2 and index == self.myPick)
            button:SetShown(allowed)
            button.option = option
            if allowed then
                local icon = BNR:specIcon(myClass, option.spec, option.role)
                -- (a masked texture can't take tex coords: the role fallback has its own, unmasked texture)
                button.icon:SetShown(icon ~= nil)
                button.roleIcon:SetShown(icon == nil)
                if icon then
                    button.icon:SetTexture(icon)
                else
                    UI.setBigRoleIcon(button.roleIcon, option.role)
                end
                UI.setBigRoleIcon(button.badge, option.role)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", x, -24)
                x = x + 56
                button:SetSelected(index == picked)
                button.badge:SetDesaturated(index ~= picked)
            end
        end
        frame.noteHint:SetText(T("Note (optional)"))
        frame.noteHint:SetShown(frame.noteBox:GetText() == "" and not frame.noteBox:HasFocus())
        local gear = BNR:myGear()
        if gear then
            local missing = #BNR:missingEnchants(gear.items)
            local low = (event.minGS or 0) > 0 and (gear.gs or 0) < event.minGS
            frame.myGear:SetText(("%s |cffffffff%d|r   GS %s%s"):format(T("Your iLvl"), gear.ilvl or 0,
                low and ("|cffff6060" .. (gear.gs or 0) .. "|r") or BNR:gsText(gear.gs),
                missing > 0 and ("   |cffff8040" .. T("%d slot(s) without enchant") .. "|r"):format(missing) or ""))
        else
            frame.myGear:SetText(T("Reading your gear..."))
        end
        frame.signButton:SetText(editing and "Save" or mine and "Sign up again" or "Sign up")
    end

    -- everyone's sign-ups
    local list = {}
    for _, entry in pairs(event.signups or {}) do
        local state = BNR:stateOf(event, entry)
        -- players from outside the guild only show on the team page; who was taken off doesn't show
        if not entry.guest and state ~= "rejected" and state ~= "removed" and not BNR:askDeclined(entry) then
            table.insert(list, entry)
        end
    end
    local states = {}
    for _, entry in ipairs(list) do
        states[entry] = BNR:stateOf(event, entry)
    end
    table.sort(list, function(a, b)
        local sa, sb = STATE_ORDER[states[a]] or 9, STATE_ORDER[states[b]] or 9
        if sa ~= sb then
            return sa < sb
        end
        local ra, rb = ROLE_ORDER[a.role or "DAMAGER"] or 3, ROLE_ORDER[b.role or "DAMAGER"] or 3
        if ra ~= rb then
            return ra < rb
        end
        if (a.gs or 0) ~= (b.gs or 0) then
            return (a.gs or 0) > (b.gs or 0)
        end
        return a.name < b.name
    end)
    local counts = BNR:stateCounts(event)
    local coming = {}
    for _, entry in ipairs(list) do
        if states[entry] ~= "cancelled" then
            table.insert(coming, entry)
        end
    end
    local teamList = BNR:teamMembers(event) -- every team: their roles, next to "Team x/y"
    local roles = BNR:roleCounts(teamList)
    local teamsCount = BNR:teamCount(event)
    frame.signupBar.text:SetText(T("Sign-ups (%d)"):format(counts.total))
    frame.roleSummary:SetText(("%s %d/%d   %s%d  %s%d  %s%d"):format(T(teamsCount > 1 and "All teams" or "Team"), #teamList, BNR:raidSize(event) * teamsCount,
        UI.roleIconString("TANK", 14), roles.TANK, UI.roleIconString("HEALER", 14), roles.HEALER, UI.roleIconString("DAMAGER", 14), roles.DAMAGER))
    local manage = BNR:canManage(event)
    for index, entry in ipairs(list) do
        local row = frame.rows[index] or newRow(frame.rowContent)
        frame.rows[index] = row
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)
        paintRow(row, entry, event, index, manage)
        row:Show()
    end
    for index = #list + 1, #frame.rows do
        frame.rows[index]:Hide()
    end
    frame.rowScroll:SetContentHeight(#list * ROW_H)
    local asking = BNR:canAsk(event)
    frame.ask:SetShown(asking)
    frame.signupInset:SetPoint("BOTTOMRIGHT", 0, asking and 66 or 34)
    if asking then
        UI:refreshAskBar()
        if frame.ask.panel:IsShown() then
            UI:refreshAskList(true) -- a GS that just came in
        end
    end
    frame.noSignups:SetText(#list == 0 and T("Nobody has signed up yet.") or "")

    -- edit / cancel the raid: officers (any raid), raid leaders (their own); a leader of another rank builds the team only
    local editable = BNR:canEditEvent(event)
    -- a day that was played and goes on in a later day stays as it was (no edit, no cancel)
    local playedDay = BNR:hasStarted(event) and BNR:continuedBy(event) ~= nil
    frame.editButton:SetShown(editable and not playedDay)
    frame.deleteButton:SetShown(editable and not playedDay)
    frame.continueButton:SetShown(BNR:canContinue(event))
    if not editable then
        frame.continueButton:SetPoint("LEFT", frame.teamsButton, "RIGHT", 6, 0)
    else
        frame.continueButton:SetPoint("LEFT", frame.deleteButton, "RIGHT", 6, 0)
    end
    frame.teamsButton:SetText(BNR:canArrange(event) and "Build team" or "Team")
end

BNR:onRefresh(function()
    UI:refreshMain()
end)

-- the countdowns tick
C_Timer.NewTicker(30, function()
    if UI.main and UI.main:IsShown() then
        UI:refreshMain()
    end
end)

function UI:toggleMain()
    if self.reminder and self.reminder:IsShown() then
        self.reminder:Hide() -- the small list is open: the icon opens the full window instead
    end
    local frame = self:buildMain()
    if frame:IsOpen() then
        frame:Close()
    else
        frame:Open()
        self:refreshMain()
    end
end

function UI:openMain(eventID)
    if self.reminder then
        self.reminder:Hide()
    end
    local frame = self:buildMain()
    if eventID then
        self.selected = eventID
    end
    frame:Open()
    self:refreshMain()
end

---------------------------------------------------------------------------
-- Pages on the right side. Each sub page has a header: a back arrow and its title.
--   UI:openPage(name, arg)   name = "editor" | "teams" | "history" | "historyDetail"
--   UI:back()                 the page before
---------------------------------------------------------------------------
UI.pageStack = {}

function UI:currentPage()
    local top = self.pageStack[#self.pageStack]
    return top and top.name or "detail"
end

-- header for a sub page: [<]  Title
function UI:pageHeader(page, title)
    local back = CreateFrame("Button", nil, page)
    back:SetSize(28, 28)
    back:SetPoint("TOPLEFT", -2, 2)
    back:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    back:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
    back:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    back:SetScript("OnClick", function()
        UI:back()
    end)
    Style:tooltip(back, "Go back", { "Go back to the previous page." })
    page.backButton = back
    page.heading = BNR:newText(page, "GameFontNormalLarge")
    page.heading:SetPoint("LEFT", back, "RIGHT", 4, 0)
    page.heading:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    page.heading:SetJustifyH("LEFT")
    page.heading:SetWordWrap(false)
    page.heading:SetText(title or "")
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.35)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, -30)
    line:SetPoint("TOPRIGHT", 0, -30)
    return back
end

local BUILDERS = {
    editor = function() return UI:buildEditorPage() end,
    teams = function() return UI:buildTeamsPage() end,
    history = function() return UI:buildHistoryPage() end,
    historyDetail = function() return UI:buildHistoryDetailPage() end,
}
local SHOWERS = {
    editor = function(arg) UI:showEditor(arg) end,
    teams = function(arg) UI:showTeams(arg) end,
    history = function(arg) UI:showHistory(arg) end,
    historyDetail = function(arg) UI:showHistoryDetail(arg) end,
}

local function showTop()
    local frame = UI.main
    local top = UI.pageStack[#UI.pageStack]
    for name, page in pairs(UI.pages) do
        local on = top and name == top.name or (not top and name == "detail")
        page:SetShown(on)
        if page.holder then
            page.holder:SetShown(on)
        end
    end
    if top then
        SHOWERS[top.name](top.arg)
    end
    UI:refreshMain()
end

function UI:openPage(name, arg)
    local frame = self:buildMain()
    if not self.pages[name] then
        self.pages[name] = BUILDERS[name]()
        -- a page that scrolls (the raid page) sits in its own scroll frame
        local host = self.pages[name].holder or self.pages[name]
        host:SetParent(frame.pageHost)
        host:SetAllPoints(frame.pageHost)
    end
    -- the same page again (another member's gear): replace it, don't stack it
    local top = self.pageStack[#self.pageStack]
    if top and top.name == name then
        top.arg = arg
    else
        table.insert(self.pageStack, { name = name, arg = arg })
    end
    frame:Open()
    showTop()
end

function UI:back()
    table.remove(self.pageStack)
    showTop()
end

function UI:resetPages()
    wipe(self.pageStack)
    if self.main then
        showTop()
    end
end

-- old names, used by other files
function UI:openEditor(eventID) self:openPage("editor", eventID) end
function UI:openTeams(eventID) self:openPage("teams", eventID) end


---------------------------------------------------------------------------
-- Ask bar (under the sign-up list, GM / officers / the raid's leader): type a name, pick a guild member with
-- BNR RTR who hasn't signed up, "Ask": they are signed up for it and get the letter.
---------------------------------------------------------------------------
local ASK_ROWS = 8
local ALERT = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:14:14|t"

function UI:buildAskBar(frame, parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetPoint("BOTTOMLEFT", 0, 36)
    bar:SetPoint("RIGHT", 0, 0)
    bar:SetHeight(26)
    frame.ask = bar
    bar.label = BNR:newText(bar, "GameFontNormal")
    bar.label:SetPoint("LEFT", 4, 0)
    bar.label:SetText("Ask someone:") -- (raw: translated again when the language changes)
    bar.box = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
    bar.box:SetSize(200, 22)
    bar.box:SetAutoFocus(false)
    bar.box:SetMaxLetters(40)
    if _G.BNRRP_ChatFontNormal then
        bar.box:SetFontObject("BNRRP_ChatFontNormal")
    end
    -- a small arrow before the box: opens the list too (as clicking in the box)
    bar.arrow = CreateFrame("Button", nil, bar)
    bar.arrow:SetSize(24, 24)
    bar.arrow:SetPoint("LEFT", bar.label, "RIGHT", 6, 0)
    bar.arrow:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up")
    bar.arrow:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Down")
    bar.arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    bar.arrow:SetScript("OnClick", function()
        if bar.panel:IsShown() then
            bar.panel:Hide()
            bar.box:ClearFocus()
        else
            bar.open = true
            bar.box:SetFocus()
            UI:refreshAskList()
        end
    end)
    Style:tooltip(bar.arrow, "Ask someone:", { "Show the guild members with BNR RTR who can be asked." })
    bar.box:SetPoint("LEFT", bar.arrow, "RIGHT", 10, 0)
    -- grey "Find someone" while the box is empty and not typed in
    bar.hint = BNR:newText(bar.box, "GameFontDisableSmall")
    bar.hint:SetPoint("LEFT", 2, 0)
    bar.hint:SetText("Find someone")
    local function hint()
        bar.hint:SetShown((bar.box:GetText() or "") == "" and not bar.box:HasFocus())
    end
    bar.updateHint = hint -- (called from the box's own scripts below)
    bar.button = Style:button(bar, "Ask", 80, function()
        UI:sendAsk()
    end)
    bar.button:SetPoint("LEFT", bar.box, "RIGHT", 8, 0)
    Style:tooltip(bar.button, "Ask", { "Sends them the letter to confirm (not a group invite), as the \"+\" does.",
        "They are signed up for it: a Yes puts them with the confirmed ones, a No and nothing happened." })
    -- what is picked: spec, GS and the other raids they go to
    bar.info = BNR:newText(bar, "GameFontHighlightSmall")
    bar.info:SetPoint("LEFT", bar.button, "RIGHT", 10, 0)
    bar.info:SetPoint("RIGHT", -4, 0)
    bar.info:SetJustifyH("LEFT")
    bar.info:SetWordWrap(false)
    bar.infoHit = CreateFrame("Frame", nil, bar)
    bar.infoHit:SetAllPoints(bar.info)
    bar.infoHit:SetScript("OnEnter", function(self)
        if bar.pickedLines and #bar.pickedLines > 0 then
            BNR:showTip(self, "ANCHOR_TOP", bar.picked and bar.picked.name, bar.pickedLines)
        end
    end)
    bar.infoHit:SetScript("OnLeave", function() BNR:hideTip() end)

    -- the names that match, above the box (the box sits at the bottom of the window)
    local panel = UI.popupPanel(bar.box)
    panel.owner = bar.box
    panel:SetPoint("BOTTOMLEFT", bar.box, "TOPLEFT", -6, 2)
    panel:SetWidth(290)
    panel.rows = {}
    for index = 1, ASK_ROWS do
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(272, 20)
        row:SetPoint("TOPLEFT", 6, -6 - (index - 1) * 20)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.dot = row:CreateTexture(nil, "OVERLAY")
        row.dot:SetPoint("LEFT", 4, 0)
        row.name = BNR:newText(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 16, 0)
        row.name:SetWidth(176)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.spec = BNR:newText(row, "GameFontHighlightSmall")
        row.spec:SetPoint("LEFT", 196, 0)
        row.gs = BNR:newText(row, "GameFontHighlightSmall")
        row.gs:SetPoint("RIGHT", -6, 0)
        row.gs:SetJustifyH("RIGHT")
        row:SetScript("OnClick", function(self)
            UI:pickAsk(self.item)
            bar.box:ClearFocus()
            panel:Hide()
        end)
        row:SetScript("OnEnter", function(self)
            local item = self.item
            if not item then
                return
            end
            local lines = UI.specLines(item)
            table.insert(lines, { T("iLvl %d  -  GS %d"):format(item.ilvl or 0, item.gs or 0), 1, 1, 1 })
            table.insert(lines, { item.online and "|cff40ff40" .. T("Online") .. "|r" or "|cff909090" .. T("Offline") .. "|r", 1, 1, 1 })
            for _, line in ipairs(item.lines or {}) do
                table.insert(lines, line)
            end
            BNR:showTip(self, "ANCHOR_RIGHT", item.name, lines)
        end)
        row:SetScript("OnLeave", function() BNR:hideTip() end)
        panel.rows[index] = row
    end
    -- more names than rows: the mouse wheel scrolls; a thin bar on the right shows where you are
    panel.offset = 0
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(self, delta)
        local most = math.max(0, #(self.list or {}) - ASK_ROWS)
        local offset = math.min(most, math.max(0, self.offset - delta))
        if offset ~= self.offset then
            self.offset = offset
            UI:paintAskRows()
        end
    end)
    panel.track = panel:CreateTexture(nil, "ARTWORK")
    panel.track:SetColorTexture(1, 1, 1, 0.08)
    panel.track:SetWidth(4)
    panel.thumb = panel:CreateTexture(nil, "OVERLAY")
    panel.thumb:SetColorTexture(0.95, 0.75, 0.3, 0.8)
    panel.thumb:SetWidth(4)
    panel:HookScript("OnHide", function(self)
        bar.open = nil
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end)
    -- a click anywhere but the list (or the box / the arrow, which have their own) closes it, and lets go of the keyboard
    panel:HookScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    panel:SetScript("OnEvent", function(self, event)
        if event == "GLOBAL_MOUSE_DOWN" and self:IsShown() and not self:IsMouseOver()
            and not bar.box:IsMouseOver() and not bar.arrow:IsMouseOver() then
            self:Hide()
            bar.box:ClearFocus()
        end
    end)
    panel.empty = BNR:newText(panel, "GameFontDisableSmall")
    panel.empty:SetPoint("TOPLEFT", 12, -10)
    panel.empty:SetPoint("RIGHT", -12, 0)
    panel.empty:SetJustifyH("LEFT")
    bar.panel = panel

    bar.box:SetScript("OnTextChanged", function(self, userInput)
        hint()
        if userInput then
            bar.picked = nil
            bar.panel.offset = 0
            UI:refreshAskList()
            UI:refreshAskBar()
        end
    end)
    bar.box:SetScript("OnEditFocusLost", hint)
    bar.box:SetScript("OnEditFocusGained", function()
        hint()
        UI:refreshAskList()
    end)
    -- a click in the box opens the list again (also when it closed by itself and the box still has the cursor)
    bar.box:SetScript("OnMouseDown", function()
        if not bar.panel:IsShown() then
            bar.open = true
            UI:refreshAskList()
        end
    end)
    bar.box:SetScript("OnEnterPressed", function(self)
        local first = panel:IsShown() and panel.rows[1]:IsShown() and panel.rows[1].item
        if first then
            UI:pickAsk(first)
        elseif bar.picked then
            UI:sendAsk()
        end
        self:ClearFocus()
        panel:Hide()
    end)
    bar.box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        panel:Hide()
    end)
    bar:SetScript("OnHide", function()
        panel:Hide()
    end)
    bar:Hide()
end

-- one name of the list: who, their spec, GS (red under the raid's minimum), a warning for their other raids
local function askItem(event, item)
    local lines, others = UI.otherSignupInfo(event, item.name)
    item.lines, item.others = lines, others
    item.low = (event.minGS or 0) > 0 and (item.gs or 0) < event.minGS
    return item
end

-- the guild members with BNR RTR who match what is typed: names that start with it first; online first, then GS
function UI:refreshAskList(keepShown)
    local frame = self.main
    local bar = frame and frame.ask
    local event = BNR:getEvent(UI.selected)
    if not (bar and event and BNR:canAsk(event)) then
        return
    end
    local typed = strtrim(bar.box:GetText() or ""):lower()
    local list = {}
    for _, item in ipairs(BNR:askCandidates(event)) do
        local key = item.name:lower()
        local at = typed == "" and 1 or key:find(typed, 1, true)
        if at then
            item.starts = at == 1 or key:find(" " .. typed, 1, true) ~= nil
            table.insert(list, item)
        end
    end
    table.sort(list, function(a, b)
        if a.starts ~= b.starts then return a.starts end
        if a.online ~= b.online then return a.online end
        if (a.gs or 0) ~= (b.gs or 0) then return (a.gs or 0) > (b.gs or 0) end
        return a.name < b.name
    end)
    bar.panel.list = list
    bar.panel.typed = typed
    bar.panel.offset = math.min(bar.panel.offset or 0, math.max(0, #list - ASK_ROWS))
    self:paintAskRows()
    if not keepShown then
        bar.panel:SetShown(bar.box:HasFocus() or bar.open)
    end
end

function UI:paintAskRows()
    local bar = self.main and self.main.ask
    local event = BNR:getEvent(UI.selected)
    if not (bar and event) then
        return
    end
    local panel = bar.panel
    local list = panel.list or {}
    local shown = math.min(#list, ASK_ROWS)
    for index, row in ipairs(panel.rows) do
        local item = list[index + panel.offset]
        row:SetShown(item ~= nil)
        row.item = item and askItem(event, item)
        if item then
            row.name:SetText(BNR:colorName(item.name, item.class) .. (item.others > 0 and (" " .. ALERT .. "|cffff9040" .. item.others .. "|r") or ""))
            row.spec:SetText(UI.specIconText(item.class, item.spec, item.role, 16))
            row.gs:SetText(item.gs > 0 and (item.low and ("|cffff6060" .. item.gs .. "|r") or BNR:gsText(item.gs)) or "|cff909090-|r")
            UI.setOnlineDot(row.dot, item.online)
            row:SetAlpha(item.online and 1 or 0.7)
        end
    end
    -- names on show without a GS: ask the guild for their gear once a session (they, or anyone who knows it, answer)
    BNR.askedGear = BNR.askedGear or {}
    for index = 1, shown do
        local item = list[index + panel.offset]
        local key = item and (item.gs or 0) == 0 and BNR:nameKey(item.name)
        if key and not BNR.askedGear[key] and (BNR.askedGearCount or 0) < 60 then
            BNR.askedGear[key] = true
            BNR.askedGearCount = (BNR.askedGearCount or 0) + 1
            -- behind my own messages (a sign-up, a letter...): the slow lane
            BNR:answering(function()
                BNR:send("GREQ", item.name)
            end)
        end
    end
    -- the scroll bar: only when there are more names than rows
    local scrolls = #list > ASK_ROWS
    panel.track:SetShown(scrolls)
    panel.thumb:SetShown(scrolls)
    if scrolls then
        local height = shown * 20
        panel.track:ClearAllPoints()
        panel.track:SetPoint("TOPRIGHT", -5, -6)
        panel.track:SetHeight(height)
        local thumb = math.max(14, height * ASK_ROWS / #list)
        panel.thumb:ClearAllPoints()
        panel.thumb:SetPoint("TOPRIGHT", -5, -6 - (height - thumb) * panel.offset / (#list - ASK_ROWS))
        panel.thumb:SetHeight(thumb)
    end
    panel.empty:SetShown(shown == 0)
    panel.empty:SetText(panel.typed == "" and T("Nobody left to ask: everyone with BNR RTR is in this raid already.") or T("No guild member with BNR RTR has that name (or they are in this raid already)."))
    panel.empty:SetWidth(266)
    panel:SetHeight(shown > 0 and (12 + shown * 20) or 46)
end

function UI:pickAsk(item)
    local bar = self.main and self.main.ask
    if not bar or not item then
        return
    end
    bar.picked = item
    bar.box:SetText(item.name)
    self:refreshAskBar()
end

-- the button and the line next to it
function UI:refreshAskBar()
    local bar = self.main and self.main.ask
    local event = BNR:getEvent(UI.selected)
    if not (bar and event) then
        return
    end
    if bar.forEvent ~= event.id then
        bar.forEvent, bar.picked = event.id, nil -- another raid: start empty
        bar.box:SetText("")
        bar.panel:Hide()
    end
    local item = bar.picked
    if item and not BNR:askable(event, item.name) then
        -- asked already (here or by someone else), or they signed up meanwhile
        item, bar.picked = nil, nil
        bar.box:SetText("")
    end
    if item then
        askItem(event, item)
    end
    bar.button:SetEnabled(item ~= nil)
    bar.hint:SetText(T("Find someone"))
    bar.updateHint()
    bar.pickedLines = item and item.lines or nil
    if item then
        local gs = item.gs > 0 and (item.low and ("|cffff6060GS " .. item.gs .. "|r") or ("GS " .. BNR:gsText(item.gs))) or ""
        bar.info:SetText(UI.specIconText(item.class, item.spec, item.role, 16) .. "  " .. gs
            .. (item.others > 0 and ("   " .. ALERT .. "|cffff9040" .. T("%d other raid(s)"):format(item.others) .. "|r") or ""))
    else
        bar.info:SetText("|cff909090" .. T("Pick a name: guild members with BNR RTR") .. "|r")
    end
end

function UI:sendAsk()
    local bar = self.main and self.main.ask
    local event = BNR:getEvent(UI.selected)
    local item = bar and bar.picked
    if not (event and item) then
        return
    end
    if BNR:askToRaid(event, item.name) then
        BNR:print(T("Asked %s to come to %s: the letter is on its way."):format(BNR:colorName(item.name, item.class), event.title or "?"))
        bar.picked = nil
        bar.box:SetText("")
        bar.box:ClearFocus()
        bar.panel:Hide()
    end
    self:refreshAskBar()
end

function UI:refreshVersionTag()
    local tag = self.main and self.main.versionTag
    if not tag then
        return
    end
    local text = "v" .. (BNR.version or "?")
    if BNR.newestVersion then
        text = text .. "  |cffff9933" .. T("(new: %s)"):format(BNR.newestVersion) .. "|r"
    end
    tag.text:SetText(text)
    tag:SetWidth(math.max(40, (tag.text:GetStringWidth() or 100) + 4))
end

-- the loading state in the title bar (see BNR.sync in Comm.lua)
function UI:refreshSyncTag()
    local tag = self.main and self.main.syncTag
    if not tag then
        return
    end
    local state = BNR:syncState()
    if state == "idle" then
        tag:Hide()
        return
    end
    tag:Show()
    if state == "loading" then
        tag.icon:SetTexture("Interface\\Buttons\\UI-RefreshButton")
        tag.icon:SetVertexColor(1, 0.82, 0.2)
        tag.icon:SetDesaturated(false)
        tag.text:SetText("Loading data")
        tag.text:SetTextColor(1, 0.82, 0.2)
        -- (turns while shown; only this small icon, only while loading)
        tag.angle = tag.angle or 0
        tag:SetScript("OnUpdate", function(self, elapsed)
            self.angle = (self.angle - elapsed * 4) % (math.pi * 2)
            if self.icon.SetRotation then
                self.icon:SetRotation(self.angle)
            end
        end)
    elseif state == "noguild" then
        tag:SetScript("OnUpdate", nil)
        tag.icon:SetTexture(nil)
        tag.text:SetText("Not in a guild")
        tag.text:SetTextColor(0.55, 0.55, 0.55)
    else
        tag:SetScript("OnUpdate", nil)
        if tag.icon.SetRotation then
            tag.icon:SetRotation(0)
        end
        tag.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        tag.icon:SetVertexColor(1, 1, 1)
        tag.text:SetText("Up to date")
        tag.text:SetTextColor(0.35, 0.9, 0.35)
    end
    tag:SetWidth(18 + (tag.text:GetStringWidth() or 80))
end

function UI.syncTipLines()
    local sync = BNR.sync
    local lines = {}
    local state = BNR:syncState()
    if state == "loading" then
        table.insert(lines, { T("Loading data"), 1, 0.82, 0.2, true })
        table.insert(lines, { T("Getting what you missed from the guild members online."), 1, 1, 1 })
        table.insert(lines, { T("Raids updated so far: %d"):format(sync.raidCount or 0), 0.8, 0.8, 0.8 })
        table.insert(lines, { T("Wait for it before answering a letter or changing your sign-up."), 1, 0.6, 0.3 })
    elseif state == "noguild" then
        table.insert(lines, { T("Not in a guild"), 0.7, 0.7, 0.7, true })
    else
        table.insert(lines, { T("Up to date"), 0.35, 0.9, 0.35, true })
        if sync.doneAt then
            table.insert(lines, { T("Last update: %s"):format(date("%H:%M", sync.doneAt)), 1, 1, 1 })
        end
        table.insert(lines, { T("Raids updated: %d"):format(sync.raidCount or 0), 0.8, 0.8, 0.8 })
        if (sync.raidCount or 0) == 0 then
            table.insert(lines, { T("(Nobody online had anything newer: what you see is what you had.)"), 0.6, 0.6, 0.6 })
        end
    end
    local wait = BNR:syncWait()
    if state ~= "noguild" then
        table.insert(lines, { " ", 1, 1, 1 })
        if wait > 0 then
            table.insert(lines, { T("Click to load again: in %d s"):format(wait), 0.6, 0.6, 0.6 })
        elseif state ~= "loading" then
            table.insert(lines, { T("Click: load again"), 0.7, 0.7, 0.7 })
        end
    end
    return lines
end

-- a raid's tooltip: its whole name, the full day and time ("Thursday 17 Dec, 20:00"), how long until / since
-- "17/20": in the team, of the room (several teams: all of them)
function UI.teamCountText(event)
    local teams = BNR:teamCount(event)
    if teams > 1 then
        return ("%d/%d"):format(#BNR:teamMembers(event), BNR:raidSize(event) * teams)
    end
    return ("%d/%d"):format(#BNR:membersOf(event, BNR.TEAM), BNR:raidSize(event))
end

function UI.raidTipLines(event)
    local title = (event.title and event.title ~= "") and event.title or (BNR:raidInfo(event.raid) or {}).name or "?"
    local counts = BNR:stateCounts(event)
    local teams = BNR:teamCount(event)
    local signed = teams > 1
        and T("%d signed up, %d teams %d/%d"):format(counts.total, teams, #BNR:teamMembers(event), BNR:raidSize(event) * teams)
        or T("%d signed up, team %d/%d"):format(counts.total, #BNR:membersOf(event, BNR.TEAM), BNR:raidSize(event))
    return {
        { title, 1, 0.82, 0, true },
        { BNR:fullDateText(event.time or 0), 1, 1, 1 },
        { BNR:countdown(event.time or 0), 0.45, 1, 0.45 },
        { signed, 0.85, 0.85, 0.85 },
        -- who made it (two raids of the same name - two "continues" - can be told apart)
        { T("Made by %s"):format(event.host or "?"), 0.7, 0.7, 0.7 },
    }
end

---------------------------------------------------------------------------
-- Day strip: the days of a raid over several days, in the raid's title line. The day shown is gold, the days
-- played are grey; a click opens a day. (It also shows the days made with "Continue".)
---------------------------------------------------------------------------
local DAY_W, DAY_GAP, DAY_MAX = 52, 4, 8

function UI:dayStripWidth(event)
    if true then
        return 0 -- (the days are in the date's drop-down now)
    end
    local count = math.min(DAY_MAX, #BNR:chainOf(event))
    if count <= 1 then
        return 0
    end
    return count * DAY_W + (count - 1) * DAY_GAP
end

local function dayButton(strip)
    local button = CreateFrame("Button", nil, strip, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetSize(DAY_W, 22)
    if button.SetBackdrop then
        button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    end
    button.text = BNR:newText(button, "GameFontHighlightSmall")
    button.text:SetPoint("CENTER", 0, 0)
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    button:SetScript("OnClick", function(self)
        if self.target and BNR:getEvent(self.target) and UI.selected ~= self.target then
            UI.selected = self.target
            UI:resetPages()
            UI:refreshMain()
            BNR:hideTip()
            if self:IsMouseOver() then
                self:GetScript("OnEnter")(self)
            end
        end
    end)
    button:SetScript("OnEnter", function(self)
        local day = self.target and BNR:getEvent(self.target)
        if day then
            local lines = UI.raidTipLines(day)
            table.insert(lines, 2, { T("Day %d/%d"):format(self.index or 1, self.count or 1), 0.25, 0.75, 0.8 })
            if UI.selected ~= day.id then
                table.insert(lines, { T("Click: open this raid"), 0.6, 0.6, 0.6 })
            end
            BNR:showTip(self, "ANCHOR_BOTTOMRIGHT", nil, lines)
        end
    end)
    button:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    return button
end

function UI:paintDayStrip(event)
    local strip = self.main and self.main.dayStrip
    if not strip then
        return
    end
    local days = BNR:chainOf(event)
    if true or #days <= 1 then
        strip:Hide() -- (the days are in the date's drop-down now)
        return
    end
    -- more days than room: the ones around the day shown
    local first = 1
    if #days > DAY_MAX then
        local at = 1
        for index, day in ipairs(days) do
            if day.id == event.id then
                at = index
            end
        end
        first = math.max(1, math.min(#days - DAY_MAX + 1, at - math.floor(DAY_MAX / 2)))
    end
    local shown = math.min(DAY_MAX, #days)
    strip:SetWidth(self:dayStripWidth(event))
    for slot = 1, math.max(shown, #strip.buttons) do
        local button = strip.buttons[slot]
        local day = days[first + slot - 1]
        if slot <= shown and day then
            if not button then
                button = dayButton(strip)
                strip.buttons[slot] = button
            end
            button:ClearAllPoints()
            button:SetPoint("LEFT", (slot - 1) * (DAY_W + DAY_GAP), 0)
            button.target, button.index, button.count = day.id, first + slot - 1, #days
            local d = date("*t", (day.time or 0) + 30 - BNR:clockShift())
            button.text:SetText(("%s %d"):format(T(({ "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" })[d.wday]), d.day))
            local current, played = day.id == event.id, BNR:hasStarted(day) and not BNR:isOngoing(day)
            if button.SetBackdropColor then
                if current then
                    button:SetBackdropColor(0.35, 0.26, 0.08, 0.95)
                    button:SetBackdropBorderColor(1, 0.82, 0, 1)
                else
                    button:SetBackdropColor(0.06, 0.05, 0.04, 0.9)
                    button:SetBackdropBorderColor(0.25, 0.6, 0.65, played and 0.5 or 0.9)
                end
            end
            button.text:SetTextColor(current and 1 or (played and 0.55 or 0.85), current and 0.82 or (played and 0.55 or 0.85), current and 0 or (played and 0.55 or 0.85))
            button:Show()
        elseif button then
            button:Hide()
        end
    end
    strip:Show()
end

---------------------------------------------------------------------------
-- Day picker: for a raid over several days the date under the title is a drop-down. The days after it open
-- below it, the days before it above it (red once they are over); a click opens that day.
---------------------------------------------------------------------------
local PICK_ROW = 20

local function pickerPanel(parent)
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
    panel.rows = {}
    panel:Hide()
    return panel
end

local function pickerRow(panel, index)
    local row = panel.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, panel)
    row:SetHeight(PICK_ROW)
    row:SetPoint("TOPLEFT", 6, -6 - (index - 1) * PICK_ROW)
    row:SetPoint("RIGHT", -6, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.text = BNR:newText(row, "GameFontHighlight")
    row.text:SetPoint("LEFT", 4, 0)
    row.when = BNR:newText(row, "GameFontHighlightSmall")
    row.when:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function(self)
        if self.target and BNR:getEvent(self.target) then
            UI.selected = self.target
            UI:closeDayPicker()
            UI:resetPages()
            UI:refreshMain()
        end
    end)
    panel.rows[index] = row
    return row
end

function UI:buildDayPicker(frame, parent)
    local button = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button:SetHeight(24)
    button:SetPoint("TOPLEFT", frame.raidTitle, "BOTTOMLEFT", -4, -2)
    if button.SetBackdrop then
        button:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                             insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        button:SetBackdropColor(0, 0, 0, 0.6)
        button:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
    end
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    button.text = BNR:newText(button, "GameFontHighlight")
    button.text:SetPoint("LEFT", 6, 0)
    button.arrow = button:CreateTexture(nil, "OVERLAY")
    button.arrow:SetSize(18, 18)
    button.arrow:SetPoint("RIGHT", -3, 0)
    button.arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    button:SetScript("OnClick", function()
        if frame.dayDown:IsShown() or frame.dayUp:IsShown() then
            UI:closeDayPicker()
        else
            UI:openDayPicker()
        end
    end)
    button:Hide()
    frame.dayPick = button
    frame.dayUp = pickerPanel(parent)     -- the days before (above the date)
    frame.dayDown = pickerPanel(parent)   -- the days after (below the date)
    frame.dayUp:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, 2)
    frame.dayDown:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    -- closes when the mouse has been off the date and both lists for a moment
    local watch = CreateFrame("Frame", nil, button)
    watch:SetScript("OnUpdate", function(self, elapsed)
        if not (frame.dayUp:IsShown() or frame.dayDown:IsShown()) then
            return
        end
        if button:IsMouseOver() or frame.dayUp:IsMouseOver(8, -8, -8, 8) or frame.dayDown:IsMouseOver(8, -8, -8, 8) then
            self.away = 0
        else
            self.away = (self.away or 0) + elapsed
            if self.away > 1.5 then
                UI:closeDayPicker()
            end
        end
    end)
    button:SetScript("OnHide", function()
        UI:closeDayPicker()
    end)
    -- a click anywhere but the date and its lists closes them
    watch:SetScript("OnEvent", function()
        if (frame.dayUp:IsShown() or frame.dayDown:IsShown()) and not button:IsMouseOver()
            and not frame.dayUp:IsMouseOver() and not frame.dayDown:IsMouseOver() then
            UI:closeDayPicker()
        end
    end)
    pcall(watch.RegisterEvent, watch, "GLOBAL_MOUSE_DOWN")
end

function UI:closeDayPicker()
    local frame = self.main
    if frame and frame.dayUp then
        frame.dayUp:Hide()
        frame.dayDown:Hide()
    end
end

-- shows the date as the drop-down when the raid has several days; true when it does
function UI:paintDayPicker(event)
    local frame = self.main
    local button = frame and frame.dayPick
    if not button then
        return false
    end
    local days = BNR:chainOf(event)
    if #days <= 1 then
        button:Hide()
        self:closeDayPicker()
        frame.raidWhen:ClearAllPoints()
        frame.raidWhen:SetPoint("TOPLEFT", frame.raidTitle, "BOTTOMLEFT", 0, -5)
        frame.raidWhen:SetPoint("RIGHT", 0, 0)
        return false
    end
    local index = 1
    for at, day in ipairs(days) do
        if day.id == event.id then
            index = at
        end
    end
    button.event = event.id
    button.text:SetText(("%s  |cff40c0d0%d/%d|r"):format(BNR:whenText(event.time), index, #days))
    button:SetWidth((button.text:GetStringWidth() or 120) + 34)
    button:Show()
    frame.raidWhen:ClearAllPoints()
    frame.raidWhen:SetPoint("LEFT", button, "RIGHT", 8, 0)
    frame.raidWhen:SetPoint("RIGHT", 0, 0)
    if frame.dayUp:IsShown() or frame.dayDown:IsShown() then
        self:openDayPicker() -- (repaint for the day shown now)
    end
    return true
end

function UI:openDayPicker()
    local frame = self.main
    local event = frame and BNR:getEvent(frame.dayPick.event)
    if not event then
        return
    end
    local days = BNR:chainOf(event)
    local before, after, seen = {}, {}, false
    for index, day in ipairs(days) do
        if day.id == event.id then
            seen = true
        elseif seen then
            table.insert(after, { day = day, index = index })
        else
            table.insert(before, { day = day, index = index })
        end
    end
    local width = 300
    local currentDay = BNR:chainCurrent(event)
    local function fill(panel, list)
        for slot, item in ipairs(list) do
            local row = pickerRow(panel, slot)
            local day = item.day
            local over = BNR:hasStarted(day) and not BNR:isOngoing(day)
            local current = currentDay and currentDay.id == day.id -- the day the raid is at (its card): green
            row.target = day.id
            row.text:SetText(("%d.  %s"):format(item.index, BNR:fullDateText(day.time or 0)))
            if current then
                row.text:SetTextColor(0.3, 1, 0.3)
            else
                row.text:SetTextColor(1, over and 0.35 or 1, over and 0.35 or 1) -- over: red
            end
            row.when:SetText(BNR:countdown(day.time or 0))
            row.when:SetTextColor(over and 0.85 or 0.6, over and 0.35 or 0.6, over and 0.35 or 0.6)
            width = math.max(width, (row.text:GetStringWidth() or 0) + (row.when:GetStringWidth() or 0) + 40)
            row:Show()
        end
        for slot = #list + 1, #panel.rows do
            panel.rows[slot]:Hide()
        end
        panel:SetHeight(12 + #list * PICK_ROW)
        panel:SetShown(#list > 0)
    end
    fill(frame.dayUp, before)
    fill(frame.dayDown, after)
    frame.dayUp:SetWidth(width)
    frame.dayDown:SetWidth(width)
end
