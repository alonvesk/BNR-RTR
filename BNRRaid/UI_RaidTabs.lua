local _, BNR = ...

-- 1.1.12 (user, 21 Dec): the raid page in two tabs, under the header.
--   Header (both tabs): the raid's picture, its name (as the leader called it), the pencil / lock, and my
--   state on the right ("Signed up" with a green tick, "In team", "Bench", "Waiting to confirm").
--   "Raid info": a framed box - Raid (the instance), Leader, Date (+ the day picker for a raid over several
--   days), Min GS, signed up (per role) | in the team (per role), then my state with its button (Sign up ->
--   the Sign-ups tab, Cancel sign-up).
--   Under it the leader's note: its own box with a scroll bar; links in it are blue, a click copies them.
--   Under that the leader's letter (question Yes / No, bench, not taken).
-- The header is in its own framed box (user, 21 Dec).
--   "Boss list" (1.2.1): UI_Bosses.lua.
--   "Sign-up list (n)": the "Your sign-up" bar (its form drops from it) beside the list's bar, everyone's
--   sign-ups (with a Note column), Ask someone.
-- The window opens on "Raid info"; picking another raid keeps the tab shown (user, 21 Dec).
-- The bottom buttons (Team, Cancel / End raid, Continue) show on both tabs.
-- (Kept out of UI_Main.lua, which is big enough already: C3 will split it further.)

local Style = BNR.Style
local UI = BNR.UI

local function T(text)
    return BNR.T(text)
end

local TAB_H = 24
UI.HEAD_BOX_H = 60 -- the header's framed box: the raid's picture (48) and a little room
local HEAD_H = UI.HEAD_BOX_H + 6
UI.DETAIL_TABS_H = HEAD_H + TAB_H + 6 -- the panes start under the header and the tabs

local function newTab(parent, onClick)
    local tab = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    tab:SetHeight(TAB_H)
    if tab.SetBackdrop then
        tab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                          insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    end
    tab.text = BNR:newText(tab, "GameFontNormal")
    tab.text:SetPoint("CENTER", 0, 0)
    tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    tab:SetScript("OnClick", onClick)
    return tab
end

-- Built once by UI:buildMain: the two tabs under the header and the two panes under them.
-- Returns the panes: what goes on each is made on it by buildMain.
function UI:buildDetailTabs(frame, right)
    local info = CreateFrame("Frame", nil, right)
    info:SetPoint("TOPLEFT", 0, -UI.DETAIL_TABS_H)
    info:SetPoint("BOTTOMRIGHT", 0, 0)
    local signups = CreateFrame("Frame", nil, right)
    signups:SetPoint("TOPLEFT", 0, -UI.DETAIL_TABS_H)
    signups:SetPoint("BOTTOMRIGHT", 0, 0)
    signups:Hide()
    frame.infoPane, frame.signupPane = info, signups

    frame.infoTab = newTab(right, function()
        UI:showDetailTab("info")
    end)
    frame.infoTab:SetWidth(150)
    frame.infoTab:SetPoint("TOPLEFT", 0, -HEAD_H)
    frame.signupTab = newTab(right, function()
        UI:showDetailTab("signups")
    end)
    frame.signupTab:SetWidth(170)
    frame.signupTab:SetPoint("LEFT", frame.infoTab, "RIGHT", 4, 0)
    frame.bossTab = newTab(right, function()
        UI:showDetailTab("bosses")
    end)
    frame.bossTab:SetWidth(150)
    frame.bossTab:SetPoint("LEFT", frame.signupTab, "RIGHT", 4, 0)
    UI:buildBossPane(frame, right) -- (1.2.1: UI_Bosses.lua)
    return info, signups
end

---------------------------------------------------------------------------
-- The header's background (user, 21 Dec): the raid card's picture (Media/Card*.tga, 4:1: the raid's colour on
-- the left, darker to the right, the boss's head near its right edge) at its own shape, placed so the boss's
-- head sits at three quarters of the width; left of it the picture's first column is drawn out to the edge (the
-- raid's colour). Its right end fades to dark, dark on to the edge (its last column is part of the boss: drawn
-- out it made stripes). No new picture. A raid without one: the plain box.
---------------------------------------------------------------------------
local ART_INSET = 3
local ART_RATIO = 256 / (64 * 0.88) -- (the picture with a thin band less top and bottom, as on the cards)
local BOSS_AT = 0.78                -- where the boss's head is in the picture (left to right)
local BOSS_WANT = 0.75              -- where it goes in the header (user, 21 Dec: left of "Your state")
local FADE_FROM = 0.8               -- the picture fades to dark from here to its right end
local DARK = { 0.04, 0.03, 0.04 }

function UI:buildHeadArt(frame, head)
    local art = {}
    for _, name in ipairs({ "left", "middle", "right", "fade" }) do
        -- (the picture under, the dark and the fade over it)
        local texture = head:CreateTexture(nil, "BACKGROUND", nil, (name == "left" or name == "middle") and 6 or 7)
        texture:SetPoint("TOP", head, "TOP", 0, -ART_INSET)
        texture:SetPoint("BOTTOM", head, "BOTTOM", 0, ART_INSET)
        texture:Hide()
        art[name] = texture
    end
    art.left:SetPoint("LEFT", head, "LEFT", ART_INSET, 0)
    art.left:SetPoint("RIGHT", art.middle, "LEFT", 0, 0)
    art.right:SetPoint("LEFT", art.middle, "RIGHT", 0, 0)
    art.right:SetPoint("RIGHT", head, "RIGHT", -ART_INSET, 0)
    art.right:SetColorTexture(DARK[1], DARK[2], DARK[3], 1)
    art.fade:SetPoint("RIGHT", art.middle, "RIGHT", 0, 0)
    art.fadeOK = pcall(function()
        art.fade:SetColorTexture(1, 1, 1, 1)
        art.fade:SetGradient("HORIZONTAL", CreateColor(DARK[1], DARK[2], DARK[3], 0), CreateColor(DARK[1], DARK[2], DARK[3], 1))
    end)
    frame.headArt = art
    head:HookScript("OnSizeChanged", function()
        UI:placeHeadArt()
    end)
end

function UI:placeHeadArt()
    local frame = self.main
    local art = frame and frame.headArt
    if not art then
        return
    end
    local width = (frame.headBox:GetWidth() or 0) - 2 * ART_INSET
    local tall = (frame.headBox:GetHeight() or 60) - 2 * ART_INSET
    local artWidth = tall * ART_RATIO
    local x = math.max(0, math.min(width - artWidth, width * BOSS_WANT - artWidth * BOSS_AT))
    art.middle:SetWidth(artWidth)
    art.middle:ClearAllPoints()
    art.middle:SetPoint("TOP", frame.headBox, "TOP", 0, -ART_INSET)
    art.middle:SetPoint("BOTTOM", frame.headBox, "BOTTOM", 0, ART_INSET)
    art.middle:SetPoint("LEFT", frame.headBox, "LEFT", ART_INSET + x, 0)
    art.fade:SetWidth(artWidth * (1 - FADE_FROM))
end

function UI:paintHeadArt(event)
    local frame = self.main
    local art = frame and frame.headArt
    if not art then
        return
    end
    local shown = BNR:setCardArt(art.middle, event and event.raid)
    if shown then
        local file = BNR.MEDIA .. BNR:raidInfo(event.raid).card
        art.file = file
        art.left:SetTexture(file)
        art.left:SetTexCoord(0, 1 / 256, 0.06, 0.94)
    end
    local light = BNR:isLocked(event) and 0.55 or 0.85 -- (an ended raid a little dimmer, as its card)
    for _, name in ipairs({ "left", "middle" }) do
        art[name]:SetShown(shown)
        art[name]:SetVertexColor(light, light, light)
    end
    art.right:SetShown(shown)
    art.fade:SetShown(shown and art.fadeOK)
    self:placeHeadArt()
end

---------------------------------------------------------------------------
-- My state, right of the header
---------------------------------------------------------------------------
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16|t "
local BADGE_STATES = { signed = true, confirmed = true, team = true, bench = true, pending = true }

-- returns how wide it is (0: nothing shown)
function UI:paintStateBadge(event)
    local frame = self.main
    local badge = frame and frame.myBadge
    if not badge then
        return 0
    end
    local state = BNR:stateOf(event, BNR:mySignup(event))
    if not BADGE_STATES[state or ""] then
        badge:SetText("")
        badge:Hide()
        frame.myBadgeLabel:Hide()
        return 0
    end
    badge:SetText((state == "signed" and TICK or "") .. BNR:stateText(state))
    badge:Show()
    frame.myBadgeLabel:SetText("Your state")
    frame.myBadgeLabel:Show()
    return math.max(badge:GetStringWidth() or 0, frame.myBadgeLabel:GetStringWidth() or 0)
end

---------------------------------------------------------------------------
-- The "Raid info" box
---------------------------------------------------------------------------
local ROW_H = 21
local LABEL_W = 116 -- (1.2.1, user, 24 Dec: 150 left a wide gap; the longest is "Tình trạng của bạn:", about 110)
local INFO_ROWS = { "Raid", "Leader", "Date", "Min GS", "Sign-ups", "Team" }

local function rowLabel(box, index, text)
    local label = BNR:newText(box, "GameFontNormal")
    label:SetPoint("TOPLEFT", 12, -10 - (index - 1) * ROW_H)
    label:SetWidth(LABEL_W)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    return label
end

local function rowValue(box, label)
    local value = BNR:newText(box, "GameFontHighlight")
    value:SetPoint("LEFT", label, "RIGHT", 4, 0)
    value:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    value:SetJustifyH("LEFT")
    value:SetWordWrap(false)
    return value
end

function UI:buildInfoBox(frame, info)
    local box = Style:inset(info)
    box:SetPoint("TOPLEFT", 0, -6)
    box:SetPoint("RIGHT", 0, 0)
    box:SetHeight(10 + #INFO_ROWS * ROW_H + 14 + 32)
    frame.infoBox = box
    -- (user, 22 Dec) the brown of BnR LA's right column
    box.shade = box:CreateTexture(nil, "BACKGROUND", nil, 7)
    box.shade:SetPoint("TOPLEFT", 3, -3)
    box.shade:SetPoint("BOTTOMRIGHT", -3, 3)
    Style.setGradient(box.shade, { 0.12, 0.086, 0.063 }, { 0.082, 0.063, 0.043 })
    box.shade:SetAlpha(0.85)
    box.labels, box.values = {}, {}
    for index, text in ipairs(INFO_ROWS) do
        box.labels[index] = rowLabel(box, index, text .. ":")
        box.values[index] = rowValue(box, box.labels[index])
    end
    box.values[3]:Hide() -- (the date row: the date and the day picker are put there by UI_Main)
    frame.whenAnchor = CreateFrame("Frame", nil, box)
    frame.whenAnchor:SetSize(1, ROW_H)
    frame.whenAnchor:SetPoint("LEFT", box.labels[3], "RIGHT", 4, 0)

    -- a line, then my state
    local line = box:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.35)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 10, -10 - #INFO_ROWS * ROW_H - 4)
    line:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    local stateLabel = BNR:newText(box, "GameFontNormal")
    stateLabel:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 2, -9)
    stateLabel:SetWidth(LABEL_W)
    stateLabel:SetJustifyH("LEFT")
    stateLabel:SetText("Your state:")
    box.stateLabel = stateLabel
    box.state = BNR:newText(box, "GameFontHighlight")
    box.state:SetPoint("LEFT", stateLabel, "RIGHT", 4, 0)
    box.state:SetJustifyH("LEFT")
    box.state:SetWordWrap(false)
    -- the button after it: Sign up (to the Sign-ups tab) / Cancel sign-up
    box.action = Style:button(box, "Sign up", 130, function(self)
        if self.kind == "signup" then
            UI:showDetailTab("signups")
            UI:setSignupDrop(true) -- (the form open, ready)
        elseif self.kind == "cancel" then
            local cancel = frame.cancelButton
            local click = cancel and cancel:GetScript("OnClick")
            if click then
                click(cancel) -- (the same question as the Cancel sign-up button)
            end
        end
    end)
    box.action:SetPoint("LEFT", box.state, "RIGHT", 12, 0)
    box.action:Hide()

    -- the leader's letter (question, bench, not taken): under the note, see buildNoteBox
end

local function roleCounts(list)
    local counts = { TANK = 0, HEALER = 0, DAMAGER = 0 }
    for _, entry in ipairs(list) do
        local role = entry.role or "DAMAGER"
        counts[role] = (counts[role] or 0) + 1
    end
    return counts
end

local function rolesText(counts)
    return ("%s%d  %s%d  %s%d"):format(UI.roleIconString("TANK", 14), counts.TANK, UI.roleIconString("HEALER", 14), counts.HEALER,
        UI.roleIconString("DAMAGER", 14), counts.DAMAGER)
end

local CANCELLED = { cancelled = true, declined = true, rejected = true, removed = true }

function UI:paintInfoBox(event)
    local frame = self.main
    local box = frame and frame.infoBox
    if not box then
        return
    end
    local raid = BNR:raidInfo(event.raid)
    box.values[1]:SetText(T(raid.name or "Raid"))
    local teams = BNR:teamCount(event)
    box.labels[2]:SetText(T(teams > 1 and "Leaders:" or "Leader:"))
    box.values[2]:SetText(UI.leaderNames(event))
    -- Min GS; signed up (per role); in the team (per role): a row each (1.2.1: one row was cut at the end)
    local signed = {}
    for _, entry in pairs(event.signups or {}) do
        if not entry.guest and not BNR:askDeclined(entry) and not CANCELLED[BNR:stateOf(event, entry) or ""] then
            table.insert(signed, entry)
        end
    end
    local team = BNR:teamMembers(event)
    box.values[4]:SetText((event.minGS or 0) > 0 and ("|cffffd040" .. event.minGS .. "|r") or "-")
    -- (the numbers in the colors of the sign-up list: signed up light blue, in team teal)
    box.values[5]:SetText(("|cff%s%d|r   %s"):format(BNR.STATES.signed.color, #signed, rolesText(roleCounts(signed))))
    box.labels[6]:SetText(teams > 1 and "All teams:" or "Team:")
    box.values[6]:SetText(("|cff%s%d/%d|r   %s"):format(BNR.STATES.team.color, #team, BNR:raidSize(event) * teams, rolesText(roleCounts(team))))

    -- my state and its button
    local mine = BNR:mySignup(event)
    local state = BNR:stateOf(event, mine)
    local locked = BNR:isLocked(event)
    local signedUp = mine ~= nil and state ~= "cancelled" and state ~= "removed"
    local asking = not locked and BNR:myOpenQuestion(event)
    local text = BNR:stateText(signedUp and state or nil)
    local kind
    if locked then
        text = text .. "   |cff909090" .. T("Raid ended: view only.") .. "|r"
    elseif state == "rejected" then
        kind = nil -- (the letter under the note says who and why)
    elseif not signedUp then
        kind = "signup"
    elseif not asking and frame.cancelButton and frame.cancelButton:IsShown() then
        kind = "cancel" -- (the same rule as the Cancel sign-up button: not a leader, not a raid started...)
    end
    box.state:SetText(text)
    box.action.kind = kind
    box.action:SetShown(kind ~= nil)
    box.action:SetText(kind == "cancel" and "Cancel sign-up" or "Sign up")
    -- the leader's letter under the note: the question (Yes / No), bench, not taken
    if locked then
        frame.notice:Hide()
    else
        UI:paintInlineNotice(frame.notice, event)
    end
end

---------------------------------------------------------------------------
-- The leader's note: its own box with a scroll bar (the game's). Links in it (https://..., www...,
-- discord.gg/...) are blue, in the text; a click on one opens a small box with the link already selected:
-- Ctrl+C, then paste it in the browser or Discord (addons can't open a browser). (user, 21 Dec)
-- A client without clickable text in frames: each link on its own line, as a button.
---------------------------------------------------------------------------
local NOTE_H = 86
local LINE_H = 16
local LINK_COLOR = "59a6ff"
local LINK_R, LINK_G, LINK_B = 0.35, 0.65, 1

-- the note cut in plain parts and links, in order: { { link = false, text = "Bring flasks" }, { link = true, ... } }
local LINK_PATTERNS = { "https?://%S+", "www%.%S+", "discord%.gg/%S+", "discord%.com/%S+" }
function BNR.splitLinks(text)
    local parts, pos = {}, 1
    text = text or ""
    while pos <= #text do
        local first, last
        for _, pattern in ipairs(LINK_PATTERNS) do
            local s, e = text:find(pattern, pos)
            if s and (not first or s < first) then
                first, last = s, e
            end
        end
        if not first then
            break
        end
        -- (a dot, comma or bracket right after a link is the sentence's, not the link's)
        while last > first and text:sub(last, last):match("[%.,;:!%?%)%]\"']") do
            last = last - 1
        end
        if first > pos then
            table.insert(parts, { link = false, text = text:sub(pos, first - 1) })
        end
        table.insert(parts, { link = true, text = text:sub(first, last) })
        pos = last + 1
    end
    if pos <= #text then
        table.insert(parts, { link = false, text = text:sub(pos) })
    end
    return parts
end

-- the note as one text, its links blue and clickable (|H bnrurl: ... |h)
function BNR.noteWithLinks(text)
    local out = {}
    for _, part in ipairs(BNR.splitLinks(text)) do
        if part.link then
            table.insert(out, ("|cff%s|Hbnrurl:%s|h%s|h|r"):format(LINK_COLOR, part.text, part.text))
        else
            table.insert(out, part.text)
        end
    end
    return table.concat(out)
end

StaticPopupDialogs.BNRRAID_COPY_LINK = {
    text = "", button1 = "Close",
    hasEditBox = true, editBoxWidth = 320,
    OnShow = function(popup, data)
        local box = popup.editBox or popup.EditBox
        data = data or popup.data
        if type(box) == "table" and data then
            box:SetText(data.url)
            box:HighlightText()
            box:SetFocus()
        end
    end,
    -- the link can't be changed: whatever is typed, it comes back, selected
    EditBoxOnTextChanged = function(box, data)
        data = data or box:GetParent().data
        if data and box:GetText() ~= data.url then
            box:SetText(data.url)
            box:HighlightText()
        end
    end,
    EditBoxOnEnterPressed = function(box)
        box:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(box)
        box:GetParent():Hide()
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:copyLink(url)
    local popup = BNR:popup("BNRRAID_COPY_LINK", "Ctrl+C to copy the link, then paste it in your browser or Discord.",
        "Close", false, nil, nil, nil, { url = url })
    local box = popup and (popup.editBox or popup.EditBox)
    if type(box) == "table" then -- (on every client, whatever OnShow was given)
        popup.data = popup.data or { url = url }
        box:SetText(url)
        box:HighlightText()
        box:SetFocus()
    end
end

local function showLinkTip(owner)
    BNR:showTip(owner, "ANCHOR_CURSOR", T("Link"), { T("Click: copy the link (Ctrl+C), then paste it in your browser or Discord.") })
end

function UI:buildNoteBox(frame, info)
    local holder = Style:inset(info)
    holder:SetPoint("TOPLEFT", frame.infoBox, "BOTTOMLEFT", 0, -10)
    holder:SetPoint("RIGHT", 0, 0)
    holder:SetHeight(NOTE_H)
    frame.raidNoteBox = holder
    local scroll, content = Style:scrollList(holder, 400)
    scroll:SetPoint("TOPLEFT", 10, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    holder.scroll, holder.content = scroll, content
    holder.links, holder.texts = {}, {}
    -- clickable links in the text, when the game has them for any frame
    holder.inline = content.SetHyperlinksEnabled ~= nil
    holder.body = content:CreateFontString(nil, "OVERLAY", "BNRRP_GameFontHighlight")
    BNR:keepReadable(holder.body)
    holder.body:SetPoint("TOPLEFT", 0, 0)
    holder.body:SetJustifyH("LEFT")
    holder.body:SetWordWrap(true)
    if holder.inline then
        content:SetHyperlinksEnabled(true)
        content:SetScript("OnHyperlinkClick", function(_, link)
            local url = type(link) == "string" and link:match("^bnrurl:(.+)$")
            if url then
                UI:copyLink(url)
            end
        end)
        content:SetScript("OnHyperlinkEnter", function(self)
            showLinkTip(self)
        end)
        content:SetScript("OnHyperlinkLeave", function()
            BNR:hideTip()
        end)
    end
    -- (the window's width is known only once it shows: the lines are laid out again then)
    holder:SetScript("OnSizeChanged", function(self)
        self.paintedWidth = nil
        UI:paintNoteBox(self.painted)
    end)
    -- (no note: a grey line in the box)
    frame.raidNoteEmpty = BNR:newText(holder, "GameFontDisable")
    frame.raidNoteEmpty:SetPoint("TOPLEFT", 10, -8)
    -- the leader's letter (the same small letter as before), under the note
    frame.notice = UI:buildInlineNotice(info)
    frame.notice:SetPoint("TOP", holder, "BOTTOM", 0, -10)
    frame.notice:SetSize(440, 112)
    frame.notice:Hide()
end

-- (no clickable text: a link is a button on its own line)
local function noteLink(holder, index)
    local link = holder.links[index]
    if not link then
        link = CreateFrame("Button", nil, holder.content)
        link:SetHeight(LINE_H)
        link.text = link:CreateFontString(nil, "OVERLAY", "BNRRP_GameFontHighlight")
        link.text:SetPoint("LEFT", 0, 0)
        link.text:SetWordWrap(false)
        link.text:SetTextColor(LINK_R, LINK_G, LINK_B)
        link:SetScript("OnEnter", function(self)
            self.text:SetTextColor(0.6, 0.85, 1)
            showLinkTip(self)
        end)
        link:SetScript("OnLeave", function(self)
            self.text:SetTextColor(LINK_R, LINK_G, LINK_B)
            BNR:hideTip()
        end)
        link:SetScript("OnClick", function(self)
            if self.url then
                UI:copyLink(self.url)
            end
        end)
        holder.links[index] = link
    end
    return link
end

local function noteText(holder, index)
    local text = holder.texts[index]
    if not text then
        text = holder.content:CreateFontString(nil, "OVERLAY", "BNRRP_GameFontHighlight")
        BNR:keepReadable(text)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(true)
        holder.texts[index] = text
    end
    return text
end

function UI:paintNoteBox(note)
    local frame = self.main
    local holder = frame and frame.raidNoteBox
    if not holder then
        return
    end
    note = note or ""
    local width = math.max(120, (holder:GetWidth() or 0) - 46)
    if holder.painted == note and holder.paintedWidth == width then
        return
    end
    local newNote = holder.painted ~= note
    holder.painted, holder.paintedWidth = note, width
    holder.content:SetWidth(width)
    local tall
    if holder.inline then
        -- (the leader's own words: not run through the translation)
        holder.body:SetWidth(width)
        holder.body:SetText(BNR.noteWithLinks(note))
        holder.body:SetShown(note ~= "")
        tall = holder.body:GetStringHeight() or LINE_H
    else
        holder.body:Hide()
        local y, texts, links = 0, 0, 0
        for _, part in ipairs(BNR.splitLinks(note)) do
            if part.link then
                links = links + 1
                local link = noteLink(holder, links)
                link.url = part.text
                link.text:SetText(part.text)
                link:SetWidth(math.min(width, math.max(1, link.text:GetStringWidth() or 0)))
                link:ClearAllPoints()
                link:SetPoint("TOPLEFT", 0, y)
                link:Show()
                y = y - LINE_H - 2
            else
                local words = part.text:gsub("^%s+", ""):gsub("%s+$", "")
                if words ~= "" then
                    texts = texts + 1
                    local text = noteText(holder, texts)
                    text:SetWidth(width)
                    text:SetText(words)
                    text:ClearAllPoints()
                    text:SetPoint("TOPLEFT", 0, y)
                    text:Show()
                    y = y - math.max(LINE_H, text:GetStringHeight() or LINE_H) - 2
                end
            end
        end
        for index = texts + 1, #holder.texts do
            holder.texts[index]:Hide()
        end
        for index = links + 1, #holder.links do
            holder.links[index]:Hide()
            holder.links[index].url = nil
        end
        tall = -y
    end
    holder.scroll:SetContentHeight(tall)
    if newNote and holder.scroll.SetVerticalScroll then
        holder.scroll:SetVerticalScroll(0) -- (a new note starts at the top)
    end
    frame.raidNoteEmpty:SetShown(note == "")
    frame.raidNoteEmpty:SetText(T("No note."))
end

---------------------------------------------------------------------------
-- "Your sign-up" on the Sign-up list tab (1.1.12 step 3, user, 21-22 Dec): one bar, left of the list's own bar -
-- an arrow, "Your sign-up" (once signed up: my state in its colour), my spec icons on the right (main | off),
-- brown, grey on an ended raid. A click drops the sign-up form under it, over the top of the list (the list
-- doesn't move): my state and a small letter (the leader's question) top right, Mainspec / Offspec, gear, note,
-- then Sign up (Save when signed up) / Cancel sign-up / Close. It folds up after Sign up /
-- Save, on Close, a click on the bar, another raid or the other tab; a click elsewhere leaves it open (a note
-- being typed stays).
---------------------------------------------------------------------------
local BAR_LOOKS = {
    plain = { { 0.25, 0.17, 0.10 }, { 0.16, 0.11, 0.07 }, { 0.55, 0.42, 0.24 } },
    grey = { { 0.20, 0.20, 0.20 }, { 0.12, 0.12, 0.12 }, { 0.40, 0.40, 0.40 } },
}
local ARROW_DOWN, ARROW_UP = "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up", "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up"
local DROP_H, DROP_H_SHORT = 154, 84
local DROP_W = 340 -- (a bit wider than the bar: 4 specs, the gear line and 3 buttons)

function UI:buildSignupDrop(frame, pane, bar)
    bar.dash:Hide()
    bar.plus:Hide()
    bar.arrow = bar:CreateTexture(nil, "OVERLAY")
    bar.arrow:SetSize(18, 18)
    bar.arrow:SetPoint("LEFT", 8, 0)
    bar.arrow:SetTexture(ARROW_DOWN)
    bar.text:ClearAllPoints()
    bar.text:SetPoint("LEFT", bar.arrow, "RIGHT", 6, 0)
    bar.text:SetWordWrap(false)
    frame.mySpecIcons = BNR:newText(bar, "GameFontHighlightSmall")
    frame.mySpecIcons:SetPoint("RIGHT", -12, 0)
    frame.mySpecIcons:SetJustifyH("RIGHT")
    frame.myState:Hide() -- (user, 22 Dec: the state is in the form, top right; the header shows it too)
    bar.text:SetPoint("RIGHT", frame.mySpecIcons, "LEFT", -6, 0) -- (too long: cut, never over the icons)
    bar:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    bar:SetScript("OnClick", function()
        local event = BNR:getEvent(UI.selected)
        if event and not BNR:isLocked(event) then
            UI:setSignupDrop(not UI.signupDropOpen)
        end
    end)
    bar:SetScript("OnEnter", function(self)
        if self.tipLines then
            BNR:showTip(self, "ANCHOR_TOP", T("Your sign-up"), self.tipLines)
        end
    end)
    bar:SetScript("OnLeave", function()
        BNR:hideTip()
    end)

    local drop = CreateFrame("Frame", nil, pane, BackdropTemplateMixin and "BackdropTemplate" or nil)
    drop:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -2)
    drop:SetSize(DROP_W, DROP_H)
    drop:SetFrameLevel((pane:GetFrameLevel() or 1) + 40) -- (over the list's rows)
    drop:EnableMouse(true) -- (a click on it doesn't reach the list under it)
    if drop.SetBackdrop then
        drop:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                           insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        drop:SetBackdropColor(0.07, 0.06, 0.05, 0.98)
        drop:SetBackdropBorderColor(0.85, 0.68, 0.3, 1)
    end
    drop:Hide()
    frame.signupDrop = drop
    -- (signed up and the spec can't be changed now: why, instead of the form)
    drop.msg = BNR:newText(drop, "GameFontNormalSmall")
    drop.msg:SetPoint("TOPLEFT", 12, -34)
    drop.msg:SetPoint("RIGHT", -12, 0)
    -- my state, top right; the leader's question waiting: a small letter under it, a click opens the big one
    drop.stateLabel = BNR:newText(drop, "GameFontDisableSmall")
    drop.stateLabel:SetText("Your state")
    drop.stateLabel:SetPoint("TOPRIGHT", -14, -12)
    drop.state = BNR:newText(drop, "GameFontNormalSmall")
    drop.state:SetPoint("TOPRIGHT", drop.stateLabel, "BOTTOMRIGHT", 0, -3)
    drop.state:SetJustifyH("RIGHT")
    local letter = CreateFrame("Button", nil, drop)
    letter:SetSize(54, 36)
    letter:SetPoint("TOPRIGHT", drop.state, "BOTTOMRIGHT", 0, -4)
    letter.paper = letter:CreateTexture(nil, "ARTWORK")
    letter.paper:SetAllPoints()
    letter.paper:SetTexture(BNR.MEDIA .. "Letter")
    letter.crest = letter:CreateTexture(nil, "OVERLAY")
    letter.crest:SetSize(34, 34) -- (user, 22 Dec: bigger)
    letter.crest:SetPoint("CENTER", 0, 0)
    letter.crest:SetTexture(BNR.MEDIA .. "Crest")
    letter.glow = letter:CreateTexture(nil, "HIGHLIGHT")
    letter.glow:SetAllPoints()
    letter.glow:SetColorTexture(1, 0.9, 0.5, 0.18)
    letter:SetScript("OnClick", function()
        local event = BNR:getEvent(UI.selected)
        if event and BNR:myOpenQuestion(event) and not BNR:isLocked(event) then
            BNR:hideTip()
            UI:showNotice(event, "invite") -- (the big letter: Yes / No)
        end
    end)
    letter:SetScript("OnEnter", function(self)
        BNR:showTip(self, "ANCHOR_RIGHT", T("Raid invitation waiting for your answer"), { T("Click: open the letter.") })
    end)
    letter:SetScript("OnLeave", function()
        BNR:hideTip()
    end)
    letter:Hide()
    drop.letter = letter
    drop.msg:SetJustifyH("LEFT")
    drop.msg:SetWordWrap(true)
    drop.msg:SetTextColor(1, 0.6, 0.4)
    -- Cancel sign-up: the same question as before
    frame.dropCancel = Style:button(drop, "Cancel sign-up", 124, function()
        local cancel = frame.cancelButton
        local click = cancel and cancel:GetScript("OnClick")
        if click then
            click(cancel)
        end
    end)
    frame.dropCancel:SetTint(1, 0.82, 0.15)
    frame.dropCancel:SetHeight(20)
    return drop
end

function UI:setSignupDrop(open)
    self.signupDropOpen = open and true or false
    if not open then
        self.editMine = nil
        self.shownEvent = nil -- (the picks and note go back to the sign-up's)
        if self.main and self.main.noteBox then
            self.main.noteBox:ClearFocus()
        end
    end
    self:refreshMain()
end

local function specIcons(class, spec, role)
    return UI.specIconText(class, spec, role, 16)
end

-- Called by refreshMain for the raid shown.
function UI:paintSignupBar(event, mine, state, signedUp, locked, editing)
    local frame = self.main
    local bar, drop = frame.myBar, frame.signupDrop
    local open = self.signupDropOpen and not locked
    bar.arrow:SetTexture(open and ARROW_UP or ARROW_DOWN)
    bar.isOpen = open
    bar.arrow:SetDesaturated(locked and true or false)
    -- (user, 22 Dec) no green any more: brown, grey once the raid has ended; the bar's own text says my state
    local look = BAR_LOOKS[locked and "grey" or "plain"]
    Style.setGradient(bar.bg, look[1], look[2])
    if bar.SetBackdropBorderColor then
        bar:SetBackdropBorderColor(look[3][1], look[3][2], look[3][3], 1)
    end
    bar.look = look == BAR_LOOKS.grey and "grey" or "plain"
    frame.myState:SetText(BNR:stateText(signedUp and state or nil))
    -- not signed up (or cancelled / taken off): "Your sign-up"; else my state in its colour ("Signed up"...)
    if signedUp then
        bar.text:SetText(BNR:stateText(state))
    else
        bar.text:SetText("Your sign-up")
    end
    -- my spec icons: main | off (a leader leads with the main only)
    local leading = BNR:isLeaderOf(event, BNR:me())
    local tip = {}
    if signedUp then
        local _, myClass = UnitClass("player")
        local class = mine.class or myClass
        local icons = specIcons(class, mine.spec, mine.role or "DAMAGER")
        table.insert(tip, T("Mainspec: %s"):format(BNR:specOptionText({ role = mine.role or "DAMAGER", spec = mine.spec })))
        if mine.offRole and not leading then
            icons = icons .. "  |cffb0b0b0||  |r" .. specIcons(class, mine.offSpec, mine.offRole)
            table.insert(tip, T("Offspec: %s"):format(BNR:specOptionText({ role = mine.offRole, spec = mine.offSpec })))
        end
        frame.mySpecIcons:SetText(icons)
    else
        frame.mySpecIcons:SetText("")
    end
    if locked then
        table.insert(tip, { T("Raid ended: view only."), 0.6, 0.6, 0.6 })
    else
        table.insert(tip, { T("Click: open / close the sign-up form."), 0.6, 0.85, 1 })
    end
    bar.tipLines = tip

    -- (painted closed too: the drop shows them as it opens)
    drop.state:SetText(BNR:stateText(signedUp and state or nil))
    local asking = (BNR:myOpenQuestion(event) and not locked) and true or false
    drop.letter:SetShown(asking)
    drop:SetShown(open)
    if not open then
        return
    end
    local formShown = not signedUp or editing
    drop.msg:SetPoint("RIGHT", asking and -90 or -12, 0)
    drop.msg:SetShown(not formShown)
    if not formShown then
        drop.msg:SetText(T(BNR:changeBlockedByTeam(event)
            and "In a team: your spec can't be changed. Ask the leader to move you back to Confirmed first."
            or "The raid has started: your sign-up can't be changed any more."))
    end
    drop:SetHeight(formShown and DROP_H or DROP_H_SHORT)
    drop:SetWidth(math.max(DROP_W, bar:GetWidth() or 0))
    -- the buttons in a row: Sign up / Save (in the form), Cancel sign-up, Close
    local cancel = signedUp and frame.cancelButton:IsShown()
    frame.dropCancel:SetShown(cancel and true or false)
    frame.dropCancel:ClearAllPoints()
    frame.backButton:ClearAllPoints()
    local last
    if formShown then
        last = frame.signButton
    end
    if cancel then
        if last then
            frame.dropCancel:SetPoint("LEFT", last, "RIGHT", 8, 0)
        else
            frame.dropCancel:SetPoint("BOTTOMLEFT", 10, 10)
        end
        last = frame.dropCancel
    end
    if last then
        frame.backButton:SetPoint("LEFT", last, "RIGHT", 8, 0)
    else
        frame.backButton:SetPoint("BOTTOMLEFT", 10, 10)
    end
    frame.backButton:SetText("Close")
    frame.backButton:Show()
end

---------------------------------------------------------------------------
-- The tabs
---------------------------------------------------------------------------
function UI:showDetailTab(which)
    which = (which == "signups" or which == "bosses") and which or "info"
    if which ~= self.detailTab and self.signupDropOpen then
        self.signupDropOpen = false -- (the other tab: the form folds up)
        self.editMine = nil
        self.shownEvent = nil
    end
    self.detailTab = which
    self:refreshMain()
end

-- Called at the end of UI:refreshMain, for the raid shown.
function UI:paintDetailTabs(event)
    local frame = self.main
    if not (frame and frame.infoPane and event) then
        return
    end
    -- the window opened again: "Raid info" first; another raid picked: the same tab stays (user, 21 Dec)
    if self.detailTabFor == nil then
        self.detailTabFor = event.id
        self.detailTab = "info"
    end
    local onList = self.detailTab == "signups"
    local onBosses = self.detailTab == "bosses"
    frame.infoPane:SetShown(not onList and not onBosses)
    frame.bossPane:SetShown(onBosses)
    frame.signupPane:SetShown(onList)
    frame.infoTab.text:SetText(T("Raid info"))
    frame.signupTab.text:SetText(T("Sign-up list (%d)"):format(BNR:stateCounts(event).total or 0))
    frame.bossTab.text:SetText(T("Boss list"))
    if UI.setTabLook then
        UI.setTabLook(frame.infoTab, not onList and not onBosses)
        UI.setTabLook(frame.bossTab, onBosses)
        UI.setTabLook(frame.signupTab, onList)
    end
    self:paintInfoBox(event)
    if onBosses then
        self:paintBossPane(event)
    end
end
