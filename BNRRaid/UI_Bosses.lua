local ADDON, BNR = ...

-- (1.2.1) The raid page's third tab, "Boss list": the raid's bosses, killed or not by the team (its leader's
-- lockout) and by me, with one summary line on top. Data: Bosses.lua. Look only: nothing here changes a raid.
-- (user, 24 Dec) Two columns of boxes, 1 2 / 3 4 / ...: portrait, name, the team's lockout, mine.
--   team killed: check, the portrait grey with a cross on it.  me: check = killed like the team, yellow ! = the
--   team killed it and I didn't, red ! in a ring = I killed it and the team didn't (hover it: what that means).  No mark: nobody did.
--   (25 Dec) Bosses with loot: a button under the texts opens the loot window (UI_Loot.lua). "Trash" comes last.

local Style = BNR.Style
local UI = BNR.UI

local function T(text)
    return BNR.T(text)
end

local CARD_W, CARD_H, GAP = 261, 62, 6
local LOOT_H = 22 -- a row of cards with loot is this much taller: the button
local FACE = 50
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16:0:0|t "
local WARN = "|TInterface\\AddOns\\" .. ADDON .. "\\Media\\Alert:16:16:0:0|t " -- (a red ! in a red ring. user, 24 Dec)
local ALERT = "|TInterface\\GossipFrame\\AvailableQuestIcon:16:16:0:0|t "
local HEAD_H = 58
local COUNT_W, COUNT_H = 84, 42 -- the box with the big "9/13" at the start of the head (user, 24 Dec)
local LINE_X = 8 + COUNT_W + 12
local GREEN, YELLOW, RED, GREY, WHITE = { 0.4, 0.95, 0.4 }, { 1, 0.82, 0.2 }, { 1, 0.35, 0.3 }, { 0.6, 0.6, 0.6 }, { 0.92, 0.92, 0.92 }

local function color(text, c)
    text:SetTextColor(c[1], c[2], c[3])
end

function UI:buildBossPane(frame, right)
    local pane = CreateFrame("Frame", nil, right)
    pane:SetPoint("TOPLEFT", 0, -UI.DETAIL_TABS_H)
    pane:SetPoint("BOTTOMRIGHT", 0, 0)
    pane:Hide()
    frame.bossPane = pane

    local head = Style:inset(pane)
    head:SetPoint("TOPLEFT", 0, -6)
    head:SetPoint("RIGHT", 0, 0)
    head:SetHeight(HEAD_H)
    pane.head = head
    head.shade = head:CreateTexture(nil, "BACKGROUND", nil, 7)
    head.shade:SetPoint("TOPLEFT", 3, -3)
    head.shade:SetPoint("BOTTOMRIGHT", -3, 3)
    Style.setGradient(head.shade, { 0.12, 0.086, 0.063 }, { 0.082, 0.063, 0.043 })
    head.shade:SetAlpha(0.85)
    local box = CreateFrame("Frame", nil, head, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(COUNT_W, COUNT_H)
    box:SetPoint("LEFT", 8, 0)
    if box.SetBackdrop then
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                          insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        box:SetBackdropColor(0, 0, 0, 0.55)
        box:SetBackdropBorderColor(0.62, 0.48, 0.18, 1)
    end
    pane.count = BNR:newText(box, "GameFontHighlightHuge")
    pane.count:SetPoint("CENTER", 0, 0)
    pane.lines = {}
    for index = 1, 3 do
        local line = BNR:newText(head, index == 3 and "GameFontHighlightSmall" or "GameFontNormal")
        line:SetPoint("LEFT", LINE_X, 0)
        line:SetPoint("RIGHT", -10, 0)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        pane.lines[index] = line
    end

    local list = Style:inset(pane)
    list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    list:SetPoint("BOTTOMRIGHT", 0, 34)
    pane.scroll, pane.content = Style:scrollList(list, 530)
    pane.scroll:SetPoint("TOPLEFT", 4, -4)
    pane.scroll:SetPoint("BOTTOMRIGHT", -22, 4)
    pane.rows = {}
    -- (the game may drop its drawn portraits: drawn again each time the tab opens)
    local function forget()
        for _, card in ipairs(pane.rows) do
            card.faceID = nil
        end
    end
    pane:SetScript("OnShow", forget)
    BNR:on("PORTRAITS_UPDATED", function()
        forget()
        if pane:IsVisible() then
            BNR:refreshAll()
        end
    end)
    return pane
end

local function bossCard(pane, index)
    local card = pane.rows[index]
    if card then
        return card
    end
    card = CreateFrame("Frame", nil, pane.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
    card:SetSize(CARD_W, CARD_H)
    if card.SetBackdrop then
        card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                           insets = { left = 2, right = 2, top = 2, bottom = 2 } })
        card:SetBackdropColor(0.1, 0.075, 0.055, 0.9)
        card:SetBackdropBorderColor(0.62, 0.48, 0.18, 1)
    end
    card.back = card:CreateTexture(nil, "BORDER")
    card.back:SetSize(FACE, FACE)
    card.back:SetPoint("LEFT", 6, 0)
    card.back:SetColorTexture(0, 0, 0, 0.5)
    card.face = card:CreateTexture(nil, "ARTWORK")
    card.face:SetAllPoints(card.back)
    card.dead = card:CreateTexture(nil, "OVERLAY")
    card.dead:SetSize(FACE - 10, FACE - 10)
    card.dead:SetPoint("CENTER", card.back, "CENTER", 0, 0)
    card.dead:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    card.dead:SetAlpha(0.85)
    local function cell(font, x, y, width)
        local text = BNR:newText(card, font)
        text:SetPoint("TOPLEFT", x, y)
        text:SetWidth(width)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        return text
    end
    card.name = cell("GameFontNormal", 63, -9, CARD_W - 70)
    card.team = cell("GameFontHighlightSmall", 63, -30, 95)
    card.mine = cell("GameFontHighlightSmall", 161, -30, 95)
    for _, text in ipairs({ card.team, card.mine }) do
        text:SetHeight(16) -- (with or without a mark: the same line)
        text:SetJustifyV("MIDDLE")
    end
    -- hovering my line: what it means for me (user, 24 Dec)
    card.hit = CreateFrame("Frame", nil, card)
    card.hit:SetPoint("TOPLEFT", card.mine, "TOPLEFT", -2, 3)
    card.hit:SetPoint("BOTTOMRIGHT", card.mine, "BOTTOMRIGHT", 2, -3)
    card.hit:EnableMouse(true)
    card.hit:SetScript("OnEnter", function(self)
        local tip = card.tip
        if tip then
            BNR:showTip(self, "ANCHOR_RIGHT", card.name:GetText(), {
                { tip[1], tip[3][1], tip[3][2], tip[3][3], true },
                tip[2] and { tip[2], 0.9, 0.9, 0.9, true } or nil,
            })
            BNR:solidTip() -- (it lies over the next card's text)
        end
    end)
    card.hit:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    card.loot = Style:button(card, "", 104, function()
        UI:showLootWindow(pane.eventID, card.boss)
    end)
    card.loot:SetHeight(20)
    card.loot:SetPoint("BOTTOMLEFT", 63, 8)
    card.loot:Hide()
    pane.rows[index] = card
    return card
end

local function setFace(card, id)
    if card.faceID == (id or 0) then
        return
    end
    card.faceID = id or 0
    local ok = id and SetPortraitTextureFromCreatureDisplayID and pcall(SetPortraitTextureFromCreatureDisplayID, card.face, id)
    if not ok then
        card.face:SetTexture(Style.QUESTION)
    end
end

-- the tooltip of my line: { what, what it means for me, color }
local function meaning(data, team, teamKnown, mine)
    if data.lastWeek then
        return nil
    elseif not data.mineKnown then
        return { "Your own lockout isn't known yet.", nil, GREY }
    elseif not teamKnown then
        if data.past then
            return { "Not known whether this boss was down when the raid ended.", nil, GREY }
        end
        return { "The leader's lockout isn't known yet.", "So this boss can't be compared with yours.", GREY }
    elseif team and mine then
        return { "The team and you both killed this boss.", "Your lockouts match here: nothing to worry about.", GREEN }
    elseif team then
        return { "The team killed this boss, you haven't.",
            not data.ended and "If you join this raid, you take over its lockout: you lose this boss until the weekly reset." or nil, YELLOW }
    elseif mine then
        return { "You killed this boss, the team hasn't.",
            not data.ended and "The game may not let you into this raid. Ask the leader before the raid starts." or nil, RED }
    end
    return { "Neither the team nor you killed this boss yet.", not data.ended and "You can kill it with the team." or nil, WHITE }
end

-- what the raid means for me: { text, color } lines, the worst first
local function summary(event, data, waiting)
    if data.nextWeek then
        return { { T("This raid is after the weekly reset: every boss is back."), GREEN } }
    end
    if data.total == 0 then
        return { { T("No boss list for this raid."), GREY } }
    end
    if data.past then
        return { { waiting and T("Asking the guild for the result...") or T("The result of this day isn't known."), GREY } }
    end
    if not data.teamKnown and data.down == 0 then
        return { waiting and { T("Asking the guild for the leader's lockout..."), GREY }
            or { T("The leader's lockout isn't known yet."), GREY } }
    end
    if BNR:isEnded(event) and not data.ended then
        return { { T("The result at the end isn't known: this is the leader's lockout now."), GREY } }
    end
    if data.ended then
        return { { T("Raid ended: this is what the team killed."), WHITE } }
    end
    if data.iLead and data.more + data.less == 0 and data.teamKnown then
        return { { T("You lead this raid: the team's progress is your lockout."), GREEN } }
    end
    if not data.mineKnown then
        return { { T("Your own lockout isn't known yet."), GREY } }
    end
    local lines = {}
    if data.more > 0 then
        lines[#lines + 1] = { T("You killed %d the team hasn't: you may not get into the raid."):format(data.more), RED }
    end
    if data.less > 0 then
        lines[#lines + 1] = { T("The team killed %d you haven't: if you join, you lose them."):format(data.less), YELLOW }
    end
    if not data.teamKnown then
        -- (Continue with another leader: what one of them killed isn't known)
        table.insert(lines, 1, { waiting and T("Asking the guild for the leader's lockout...") or T("Part of the team's progress isn't known yet."), GREY })
        lines[3] = nil
    elseif #lines == 0 then
        lines[1] = { T("Your lockout matches the team's."), GREEN }
    end
    return lines
end

-- the loot buttons, and where each card goes: only rows with a button are taller
local function placeCards(pane, event, count, loot)
    local y = 0
    for first = 1, count, 2 do
        local tall = false
        for index = first, math.min(first + 1, count) do
            local card = pane.rows[index]
            local rows = loot[card.boss]
            card.loot:SetShown(rows ~= nil)
            if rows then
                card.loot:SetText(T("Loot (%d)"):format(#rows))
                card:SetAlpha(1) -- (a hidden boss with loot: it did die)
                tall = true
            end
        end
        local height = CARD_H + (tall and LOOT_H or 0)
        for index = first, math.min(first + 1, count) do
            local card = pane.rows[index]
            card:SetHeight(height)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", (index - first) * (CARD_W + GAP), -y)
            if card.SetBackdropBorderColor then
                if UI:lootShown(event.id, card.boss) then
                    card:SetBackdropBorderColor(1, 0.88, 0.35, 1)
                else
                    card:SetBackdropBorderColor(0.62, 0.48, 0.18, 1)
                end
            end
        end
        y = y + height + GAP
    end
    return y - GAP
end

local function paint(pane, event)
    pane.eventID = event.id
    local waiting = BNR:askBossProgress(event)
    local data = BNR:bossProgress(event)
    local lines = summary(event, data, waiting)
    local shown = #lines + 1
    -- where the team's progress comes from
    local source
    local unknown = not data.teamKnown and data.down == 0
    pane.count:SetText((unknown and "?" or tostring(data.down) .. (data.past and "+" or "")) .. "/" .. data.total)
    color(pane.count, not data.teamKnown and GREY or (data.total > 0 and data.down == data.total) and GREEN or YELLOW)
    if data.past then
        source = T("The team raided on after it: the leader's lockout of now doesn't fit this day.")
    elseif data.nextWeek or unknown then
        source = T("The team's progress is its leader's lockout (%s)."):format(data.leader or "?")
    else
        source = T("Bosses the team killed, by the lockout of %s (%s)"):format(data.leader or "?",
            (data.at or 0) > 0 and date("%d/%m %H:%M", data.at) or "?")
    end
    local step = shown == 3 and 16 or 20
    local top = -(HEAD_H - (shown - 1) * step) / 2
    for index = 1, 3 do
        local line = pane.lines[index]
        local item = index == 3 and { source, GREY } or lines[index]
        line:SetShown(item ~= nil)
        if item then
            local place = index == 3 and shown or index
            line:SetPoint("LEFT", pane.head, "TOPLEFT", LINE_X, top - (place - 1) * step)
            line:SetText(item[1])
            color(line, item[2])
        end
    end

    for index = 1, data.total do
        local card = bossCard(pane, index)
        card.boss = index
        local team, mine = data.team[index] == true, data.mine[index] == true
        local teamKnown = data.teamKnown or team
        setFace(card, data.faces[index])
        card.face:SetDesaturated(team)
        card.dead:SetShown(team)
        card.name:SetText(data.names[index])
        color(card.name, YELLOW)
        card.team:SetText(teamKnown and (team and CHECK .. T("Team: killed") or T("Team: not killed")) or "?")
        color(card.team, team and GREEN or GREY)
        local text, c, mark = data.lastWeek and "" or "?", GREY, ""
        if data.mineKnown then
            text = T(mine and "You: killed" or "You: not killed")
            if teamKnown and team ~= mine then
                mark, c = team and ALERT or WARN, team and YELLOW or RED
            elseif mine then
                mark, c = teamKnown and CHECK or "", teamKnown and GREEN or WHITE
            end
        end
        card.mine:SetText(mark .. text)
        color(card.mine, c)
        card.tip = meaning(data, team, teamKnown, mine)
        card:SetAlpha(1)
        card:Show()
    end
    -- hidden bosses: there, but dimmed (user, 24 Dec)
    local count = data.total
    for at, name in ipairs(data.hidden) do
        count = count + 1
        local card = bossCard(pane, count)
        card.boss = BNR.LOOT_HIDDEN + at
        setFace(card, BNR.BOSS_FACES[name])
        card.face:SetDesaturated(true)
        card.dead:Hide()
        card.name:SetText(name)
        card.team:SetText(T("Hidden boss"))
        card.mine:SetText(T("Not in lockouts"))
        color(card.name, WHITE)
        color(card.team, WHITE)
        color(card.mine, WHITE)
        card.tip = { "Hidden boss", "The game doesn't keep it in lockouts: nobody can tell who killed it.", WHITE }
        card:SetAlpha(0.45)
        card:Show()
    end
    -- the loot (its own data: if it fails, the bosses above are painted already)
    local loot = {}
    local ok, err = pcall(function()
        BNR:askLoot(event)
        loot = BNR:lootOf(event)
    end)
    if loot[BNR.LOOT_TRASH] then
        count = count + 1
        local card = bossCard(pane, count)
        card.boss = BNR.LOOT_TRASH
        card.faceID = nil
        card.face:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
        card.face:SetDesaturated(false)
        card.dead:Hide()
        card.name:SetText(T("Trash"))
        card.team:SetText(T("Not in lockouts"))
        card.mine:SetText("")
        color(card.name, WHITE)
        color(card.team, GREY)
        card.tip = nil
        card:SetAlpha(1)
        card:Show()
    end
    for index = count + 1, #pane.rows do
        pane.rows[index]:Hide()
    end
    pane.scroll:SetContentHeight(placeCards(pane, event, count, loot))
    if not ok then
        error(err, 0)
    end
end

-- an error in here stays in this tab: the raid, the sign-ups and the buttons are painted already
local complained
function UI:paintBossPane(event)
    local frame = self.main
    local pane = frame and frame.bossPane
    if not pane then
        return
    end
    local ok, err = pcall(paint, pane, event)
    if not ok and not complained then
        complained = true
        if geterrorhandler then
            geterrorhandler()(err)
        end
    end
end
