local _, BNR = ...

-- Notices to you, from the raid's leader:
--   invited ("+" in the sign-up list) -> "Will you join?"  Yes / No / Answer later
--   put on the bench  -> a notice only (OK)
-- They pop up a little above the middle of the screen, and the same notice shows on the raid's page
-- next to "Your sign-up".

local Style = BNR.Style
local UI = BNR.UI

local function T(text)
    return BNR.T(text)
end

-- the notice's text for an event
function UI:noticeText(event, kind)
    -- my team's leader (a raid of several teams), else the raid's leader
    local myTeam = BNR:teamOf(event, BNR:me())
    local leaderName = (BNR:isTeam(event, myTeam) and BNR:leaderOf(event, myTeam)) or BNR:leaderOf(event) or "-"
    local member = BNR:guildMember(leaderName)
    local entry = event.signups and event.signups[BNR:nameKey(leaderName) or ""]
    local leader = ("%s: [%s]"):format(T("Leader"), BNR:colorName(leaderName, (member and member.class) or (entry and entry.class)))
    local when = BNR:whenText(event.time)
    if kind == "bench" then
        return T("You are on the bench (standby) for |cffffd040%s|r."):format(event.title) .. "\n" .. leader .. "\n" .. when
    elseif kind == "soon" then
        return T("|cffffd040%s|r starts %s!"):format(event.title, BNR:countdown(event.time)) .. "\n" .. leader .. "\n" .. when
            .. "\n" .. T("Get ready and head to the raid.")
    end
    return T("You are invited to |cffffd040%s|r."):format(event.title) .. "\n" .. leader .. "\n" .. when
        .. "\n" .. T("Will you join?")
end


---------------------------------------------------------------------------
-- The pop-up
---------------------------------------------------------------------------
-- The pop-up looks like a letter: parchment, the guild's seal on top, big ink-coloured text
local LETTER_W, LETTER_H = 500, 220
local SHIFT = 30 -- the text sits a little right of the middle: the guild crest is on the top left
local INK = { 0.24, 0.14, 0.06 }
local RED = { 0.50, 0.06, 0.06 }

local FONT_LETTER = BNR.MEDIA .. "Fonts\\PlayfairDisplay-Bold.ttf" -- a letter-like serif (with Vietnamese)

-- the game loads a font file the first time it is drawn: draw it once, out of sight, right after logging in,
-- so the first letter (which can come seconds later) never shows an empty name
BNR:whenLoaded(function()
    local warm = CreateFrame("Frame", nil, UIParent)
    warm:SetSize(1, 1)
    warm:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -200, -200)
    warm:SetAlpha(0.01)
    for _, size in ipairs({ 15, 19, 26 }) do
        local text = warm:CreateFontString(nil, "OVERLAY")
        if text:SetFont(FONT_LETTER, size, "") then
            text:SetText("ÀÁẢÃẠ Đđ Ơơ Ưư Lời mời Raid Onyxia's Lair 0123")
            text:SetPoint("BOTTOMLEFT")
        end
    end
    -- (1.2.1: the Vietnamese fonts too, English screens use them for names typed in Vietnamese: see fitFont)
    for _, file in ipairs({ BNR.FONT_VI, BNR.FONT_VI_BOLD }) do
        local text = warm:CreateFontString(nil, "OVERLAY")
        if text:SetFont(file, 15, "") then
            text:SetText("Đđ Ơơ Ưư đánh tiếp 0123")
            text:SetPoint("BOTTOMLEFT")
        end
    end
    warm:Show()
    C_Timer.After(30, function()
        warm:Hide()
    end)
end)

local function letterText(parent, bold, size, color, font)
    local text = BNR:newText(parent, "GameFontHighlight")
    text.bnrOwnFont = true
    if not text:SetFont(font or (bold and BNR.FONT_VI_BOLD or BNR.FONT_VI), size, "") and font then
        -- not loaded yet (right after logging in, or a new file before a game restart): Fira for now,
        -- and try again each time the letter is painted
        text:SetFont(BNR.FONT_VI_BOLD, size, "")
        text.wantFont = { font, size }
    end
    text:SetTextColor(color[1], color[2], color[3])
    text:SetShadowOffset(0, 0)
    return text
end

-- a class colour dark enough for parchment
local function inkName(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local r, g, b = 0.24, 0.14, 0.06
    if type(color) == "table" and type(color.r) == "number" then
        r, g, b = color.r * 0.55, color.g * 0.55, color.b * 0.55
    end
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), name or "?")
end

-- ✓ / ✗ in front of Yes / No: the buttons don't rely on red and green alone (colour blindness)
local MARK_YES = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14:0:0|t "
local MARK_NO = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14:14:0:0|t "
local function markButton(button, mark)
    local setText = button.SetText -- the translating one
    button.SetText = function(self, text)
        setText(self, text)
        local fontString = self:GetFontString()
        if fontString and fontString.GetText and fontString.SetText then
            fontString:SetText(mark .. (fontString:GetText() or ""))
        end
    end
    button:SetText(button.bnrRaw or "")
end

-- Yes / No / Answer later. play(kind, then) runs the letter's animation, if any, before onDone.
local function answerButtons(parent, getEvent, onDone, play)
    local function finish(kind)
        if play then
            play(kind, onDone)
        else
            onDone()
        end
    end
    local yes = Style:button(parent, "Yes", 90, function()
        local event = getEvent()
        if not event then
            return onDone()
        end
        BNR:answerInvite(event, "yes")
        BNR:print(BNR.T("Thanks! You confirmed %s."):format(event.title))
        finish("yes")
    end)
    yes:SetTint(0.35, 0.85, 0.35)
    markButton(yes, MARK_YES)
    local no = Style:button(parent, "No", 90, function()
        local event = getEvent()
        if not event then
            return onDone()
        end
        -- ask first: a No shows as Declined in the sign-up list
        local letter = UI.notice
        if letter and parent == letter.body then
            -- on the letter itself: "Decline" / "Go back" take the place of the buttons
            return letter.askDecline(function()
                BNR:answerInvite(event, "no")
                BNR:print(BNR.T("Got it, you can't come to %s."):format(event.title))
                finish("no")
            end)
        end
        BNR:popup("BNRRAID_DECLINE", "You can't come to |cffffd040%s|r?\nYou will show as |cffff4040Declined|r in the sign-up list.",
            "Decline", "Go back", nil, event.title, nil,
            { id = event.id, finish = function() finish("no") end })
    end)
    markButton(no, MARK_NO)
    local later = Style:button(parent, "Answer later", 120, function()
        finish("later") -- the letter folds into the small one in the corner
    end)
    later:SetTint(0.75, 0.75, 0.75)
    Style:tooltip(later, "Answer later", { "The letter waits, small, in a corner of the screen: click it to open it again.",
        "The question also stays on the raid's page (red ! in the raid list)." })
    return yes, no, later
end

---------------------------------------------------------------------------
-- The answer, played on the letter: a stamp comes down, then
--   Yes: a shrinking spell takes the letter away (to the minimap button)
--   No:  the letter burns up from the bottom
---------------------------------------------------------------------------
local fxDriver = CreateFrame("Frame") -- always shown, so the animation runs whatever is hidden
UI.fxDriver = fxDriver

-- step(p) for p = 0..1 over `seconds`, then after(); a timer ends it too, in case OnUpdate stops
local function tween(seconds, step, after)
    local token = {}
    fxDriver.token = token
    local t = 0
    local function stop()
        if fxDriver.token ~= token then
            return
        end
        fxDriver.token = nil
        fxDriver:SetScript("OnUpdate", nil)
        step(1, 0)
        after()
    end
    step(0, 0)
    fxDriver:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed
        if t >= seconds then
            return stop()
        end
        step(t / seconds, elapsed)
    end)
    C_Timer.After(seconds + 1, stop)
end

local function easeIn(p)
    return p * p
end

local function easeOut(p)
    return 1 - (1 - p) * (1 - p)
end

local function playSound(name)
    if BNR.db and BNR.db.settings.sound == false then
        return
    end
    local id = SOUNDKIT and SOUNDKIT[name]
    if id and PlaySound then
        pcall(PlaySound, id, "SFX")
    end
end

-- the letter is moved and scaled around its centre (UIParent units)
local function placeLetter(frame, x, y, scale)
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end

local function saveLetterPlace(frame)
    local points = {}
    for index = 1, (frame:GetNumPoints() or 0) do
        points[#points + 1] = { frame:GetPoint(index) }
    end
    frame.savedPoints = points
    local x, y = frame:GetCenter()
    return x or 0, y or 0
end

local function resetLetter(frame)
    fxDriver.token = nil
    fxDriver:SetScript("OnUpdate", nil)
    frame:Hide()
    frame:SetScale(1)
    frame:SetAlpha(1)
    if frame.savedPoints and #frame.savedPoints > 0 then
        frame:ClearAllPoints()
        for _, point in ipairs(frame.savedPoints) do
            frame:SetPoint(unpack(point))
        end
    end
    frame.savedPoints = nil
    frame.stamp:Hide()
    frame.body:SetAlpha(1)
    frame.body:ClearAllPoints()
    frame.body:SetAllPoints(frame)
    for _, bit in ipairs(frame.particles) do
        bit.live = nil
        bit:Hide()
    end
    frame.clip:ClearAllPoints()
    frame.clip:SetPoint("TOPLEFT", -60, 60)
    frame.clip:SetPoint("BOTTOMRIGHT", 10, -10)
    frame.paper:SetVertexColor(1, 1, 1)
    frame.glow:Hide()
    for _, ember in ipairs(frame.embers) do
        ember:Hide()
    end
    frame.yes:Enable()
    frame.no:Enable()
    frame.later:Enable()
    frame.decline:Enable()
    frame.goBack:Enable()
    frame.confirming = nil
    frame.animating = nil
end

local STAMP_W, STAMP_H = 240, 120

local function playAnswer(frame, kind, onDone)
    local yes = kind == "yes"
    frame.animating = true
    frame.yes:Disable()
    frame.no:Disable()
    frame.later:Disable()
    frame.decline:Disable()
    frame.goBack:Disable()
    frame:Show()
    local homeX, homeY = saveLetterPlace(frame)
    local finished
    local function finish()
        if finished then
            return
        end
        finished = true
        frame.finishNow = nil
        resetLetter(frame)
        onDone()
    end
    frame.finishNow = finish -- combat: skip to the end at once
    -- "Answer later" / Esc: the letter shrinks into the small letter in the corner
    if kind == "later" then
        local toX, toY = UI:miniTarget()
        local endScale = UI:miniScale() -- it lands as big as the small letter, right on it
        tween(0.5, function(p)
            local move = easeIn(p)
            placeLetter(frame, homeX + (toX - homeX) * move, homeY + (toY - homeY) * move, 1 - (1 - endScale) * easeOut(p))
            frame:SetAlpha(p < 0.9 and 1 or (1 - (p - 0.9) / 0.1))
        end, finish)
        return
    end
    -- 1) the stamp comes down hard, the letter shakes
    frame.stamp:SetTexture(BNR.MEDIA .. (yes and "StampYes_" or "StampNo_") .. (BNR:language() == "vi" and "vi" or "en"))
    frame.stamp:Show()
    local flyAway, burnUp
    tween(0.18, function(p)
        local size = 2.4 - 1.4 * easeIn(p)
        frame.stamp:SetSize(STAMP_W * size, STAMP_H * size)
        frame.stamp:SetAlpha(0.2 + 0.8 * p)
    end, function()
        playSound(yes and "IG_QUEST_LIST_COMPLETE" or "IG_QUEST_LOG_ABANDON_QUEST")
        tween(0.16, function(p)
            local amount = 4 * (1 - p)
            placeLetter(frame, homeX + (math.random() - 0.5) * amount, homeY + (math.random() - 0.5) * amount, 1)
        end, function()
            placeLetter(frame, homeX, homeY, 1)
            tween(yes and 0.5 or 0.4, function() end, yes and flyAway or burnUp)
        end)
    end)
    -- 2a) Yes: a soft arcane glow, the letter shrinks and flies to the minimap button
    function flyAway()
        local toX, toY = homeX, homeY + 420
        local button = BNR.minimapButton
        if button and button:IsVisible() then
            local bx, by = button:GetCenter()
            if bx and by then
                local ratio = (button:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
                toX, toY = bx * ratio, by * ratio
            end
        end
        frame.glow:SetVertexColor(0.75, 0.6, 1)
        frame.glow:Show()
        for index, ember in ipairs(frame.embers) do
            ember.angle = index / #frame.embers * math.pi * 2
            ember:SetVertexColor(0.85, 0.75, 1)
            ember:Show()
        end
        tween(0.75, function(p)
            local grow = math.min(1, p / 0.3)
            frame.glow:SetSize(LETTER_W * (0.6 + 0.6 * grow), LETTER_H * (0.8 + 0.8 * grow))
            frame.glow:SetAlpha(0.9 * grow * (1 - easeIn(p)))
            for _, ember in ipairs(frame.embers) do
                local angle = ember.angle + p * 6
                ember:ClearAllPoints()
                ember:SetPoint("CENTER", frame, "CENTER", math.cos(angle) * (LETTER_W / 2) * (1 - p * 0.5),
                    math.sin(angle) * (LETTER_H / 2) * (1 - p * 0.5))
                ember:SetAlpha(grow)
            end
            local move = easeIn(p)
            local scale = math.max(0.05, 1 - 0.95 * easeIn(p))
            local arc = math.sin(p * math.pi) * 60
            placeLetter(frame, homeX + (toX - homeX) * move, homeY + (toY - homeY) * move + arc, scale)
            frame:SetAlpha(p < 0.65 and 1 or (1 - (p - 0.65) / 0.35))
        end, finish)
    end
    -- 2b) No: the letter fades away into grey smoke, a little ash drifting off
    function burnUp()
        local function spawn(kind)
            for _, bit in ipairs(frame.particles) do
                if not bit.live then
                    bit.live = kind
                    bit.age = 0
                    bit.x = math.random(40, LETTER_W - 40)
                    bit.y = math.random(30, LETTER_H - 20)
                    bit.turn = math.random() * 6
                    if kind == "smoke" then
                        local puff = math.random(0, 3)
                        bit:SetTexture(BNR.MEDIA .. "Smoke")
                        bit:SetTexCoord((puff % 2) * 0.5, (puff % 2) * 0.5 + 0.5, math.floor(puff / 2) * 0.5, math.floor(puff / 2) * 0.5 + 0.5)
                        local grey = 0.45 + math.random() * 0.2
                        bit:SetVertexColor(grey, grey * 0.97, grey * 0.94)
                        bit.size = math.random(60, 110)
                        bit.life = 1.1 + math.random() * 0.6
                        bit.vx = (math.random() - 0.5) * 30
                        bit.vy = 25 + math.random() * 35
                        bit.spin = (math.random() - 0.5) * 1.2
                    else
                        local flake = math.random(0, 3)
                        bit:SetTexture(BNR.MEDIA .. "Ash")
                        bit:SetTexCoord((flake % 2) * 0.5, (flake % 2) * 0.5 + 0.5, math.floor(flake / 2) * 0.5, math.floor(flake / 2) * 0.5 + 0.5)
                        bit:SetVertexColor(1, 1, 1)
                        bit.size = math.random(6, 11)
                        bit.life = 1.2 + math.random() * 0.7
                        bit.vx = (math.random() - 0.5) * 50
                        bit.vy = 30 + math.random() * 40
                        bit.spin = (math.random() - 0.5) * 7
                    end
                    bit:SetBlendMode("BLEND")
                    bit:SetSize(bit.size, bit.size)
                    bit:SetAlpha(0)
                    bit:Show()
                    return
                end
            end
        end
        local function moveParticles(dt)
            for _, bit in ipairs(frame.particles) do
                if bit.live then
                    bit.age = bit.age + dt
                    if bit.age >= bit.life then
                        bit.live = nil
                        bit:Hide()
                    else
                        local life = bit.age / bit.life
                        bit.x = bit.x + (bit.vx + math.sin(bit.age * 3 + bit.turn) * 12) * dt
                        bit.y = bit.y + bit.vy * dt
                        bit.turn = bit.turn + bit.spin * dt
                        if bit.SetRotation then
                            bit:SetRotation(bit.turn)
                        end
                        bit:ClearAllPoints()
                        bit:SetPoint("CENTER", frame, "BOTTOMLEFT", bit.x, bit.y)
                        if bit.live == "smoke" then
                            local size = bit.size * (0.6 + 0.8 * life) -- the puff spreads
                            bit:SetSize(size, size)
                            bit:SetAlpha(0.7 * (life < 0.25 and life / 0.25 or (1 - life) / 0.75))
                        else
                            bit:SetAlpha(life < 0.15 and life / 0.15 or (1 - life))
                        end
                    end
                end
            end
        end
        local smoke, ash = 0, 0
        local made = 0
        tween(1.0, function(p, dt)
            dt = dt or 0
            -- the letter dims and lifts a little as it goes
            local fade = easeIn(p)
            frame.body:SetAlpha(1 - fade)
            frame.stamp:SetAlpha(1 - fade) -- the stamp goes with the letter
            frame.body:ClearAllPoints()
            frame.body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 12 * fade)
            frame.body:SetSize(LETTER_W, LETTER_H)
            frame.paper:SetVertexColor(1 - 0.3 * p, 1 - 0.32 * p, 1 - 0.35 * p)
            if p < 0.7 then
                smoke = smoke + dt * 24
                ash = ash + dt * 18
            end
            while smoke >= 1 do
                smoke = smoke - 1
                spawn("smoke")
                made = made + 1
            end
            while ash >= 1 do
                ash = ash - 1
                spawn("ash")
            end
            moveParticles(dt)
        end, function()
            frame.body:SetAlpha(0)
            tween(1.0, function(_, dt)
                moveParticles(dt or 0)
            end, finish)
        end)
    end
end

function UI:buildNoticePopup()
    if self.notice then
        return self.notice
    end
    local frame = CreateFrame("Frame", "BNRRaidNoticeFrame", UIParent)
    frame:SetSize(LETTER_W, LETTER_H)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -190)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

    -- everything on the letter is in `body`, inside `clip`: burning cuts the letter away from the bottom up
    frame.clip = CreateFrame("Frame", nil, frame)
    frame.clip:SetClipsChildren(true)
    frame.clip:SetPoint("TOPLEFT", -60, 60) -- room for the crest over the corner
    frame.clip:SetPoint("BOTTOMRIGHT", 10, -10)
    local body = CreateFrame("Frame", nil, frame.clip)
    body:SetAllPoints(frame)
    frame.body = body

    frame.paper = body:CreateTexture(nil, "BACKGROUND")
    frame.paper:SetAllPoints()
    frame.paper:SetTexture(BNR.MEDIA .. "Letter")
    -- the guild's crest (made by the guild master), over the top left corner
    frame.crest = body:CreateTexture(nil, "OVERLAY")
    frame.crest:SetSize(136, 136)
    frame.crest:SetPoint("CENTER", body, "TOPLEFT", 42, -34)
    frame.crest:SetTexture(BNR.MEDIA .. "Crest")

    frame.heading = letterText(body, true, 19, RED, FONT_LETTER)
    frame.heading:SetPoint("TOP", SHIFT, -26)
    -- raid picture and name
    frame.raidLine = CreateFrame("Frame", nil, body)
    frame.raidLine:SetSize(10, 34)
    frame.raidLine:SetPoint("TOP", SHIFT, -50)
    frame.icon = frame.raidLine:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(32, 32)
    frame.icon:SetPoint("LEFT")
    frame.iconBorder = frame.raidLine:CreateTexture(nil, "BORDER")
    frame.iconBorder:SetPoint("TOPLEFT", frame.icon, -2, 2)
    frame.iconBorder:SetPoint("BOTTOMRIGHT", frame.icon, 2, -2)
    frame.iconBorder:SetColorTexture(0.36, 0.22, 0.10, 0.9)
    -- the raid's name in the addon's own bold font (always loaded): it must never come out blank
    frame.raidName = letterText(frame.raidLine, true, 25, RED)
    frame.raidName:SetPoint("LEFT", frame.icon, "RIGHT", 10, 0)
    frame.raidName:SetWordWrap(false)
    frame.raidName:SetJustifyH("LEFT")
    frame.title = frame.raidName -- (older code paints the title)
    -- the lines under the raid line (placed in paintNotice): a note (bench), the leader, the time
    frame.details = letterText(body, false, 15, INK)
    frame.details:SetWidth(LETTER_W - 150)
    frame.details:SetJustifyH("CENTER")
    frame.details:SetWordWrap(false) -- one line: a long one is cut, never runs into the leader line
    frame.text = frame.details
    frame.leaderLine = CreateFrame("Frame", nil, body)
    frame.leaderLine:SetHeight(18)
    frame.leaderLabel = letterText(frame.leaderLine, false, 15, INK)
    frame.leaderLabel:SetPoint("LEFT")
    frame.leaderName = letterText(frame.leaderLine, true, 15, INK) -- the leader's name in bold
    frame.leaderName:SetPoint("LEFT", frame.leaderLabel, "RIGHT", 0, 0)
    frame.when = letterText(body, false, 15, INK)
    frame.question = letterText(body, true, 17, INK)
    -- more letters waiting: "1/3" in the top right corner
    frame.counter = letterText(body, true, 15, INK)
    frame.counter:SetPoint("TOPRIGHT", -30, -24)

    local function done()
        frame:Hide()
        UI.noticeShowing = nil
        UI.noticeDone = (UI.noticeDone or 0) + 1
        UI:updateMini(true)
        C_Timer.After(0.3, function()
            UI:showNextNotice()
        end)
    end
    frame.yes, frame.no, frame.later = answerButtons(body, function()
        return BNR:getEvent(UI.noticeShowing and UI.noticeShowing.id)
    end, done, function(kind, after)
        playAnswer(frame, kind, after)
    end)
    frame.no:SetPoint("BOTTOM", SHIFT, 24)
    frame.yes:SetPoint("RIGHT", frame.no, "LEFT", -8, 0)
    frame.later:SetPoint("LEFT", frame.no, "RIGHT", 8, 0)
    frame.ok = Style:button(body, "OK", 110, done)
    frame.ok:SetPoint("BOTTOM", SHIFT, 24)

    -- the answer's animation, above everything on the letter
    frame.fx = CreateFrame("Frame", nil, frame)
    frame.fx:SetAllPoints()
    frame.fx:SetFrameLevel((frame:GetFrameLevel() or 1) + 30)
    frame.stamp = frame.fx:CreateTexture(nil, "ARTWORK")
    frame.stamp:SetPoint("CENTER", body, "CENTER", SHIFT + 60, -6)
    frame.stamp:Hide()
    frame.glow = frame.fx:CreateTexture(nil, "OVERLAY")
    frame.glow:SetTexture(BNR.MEDIA .. "Glow")
    frame.glow:SetBlendMode("ADD")
    frame.glow:SetPoint("CENTER")
    frame.glow:Hide()
    -- the No answer: smoke puffs and ash
    frame.particles = {}
    for index = 1, 40 do
        local bit = frame.fx:CreateTexture(nil, "OVERLAY", nil, 2)
        bit:Hide()
        frame.particles[index] = bit
    end
    frame.embers = {}
    for index = 1, 12 do
        local ember = frame.fx:CreateTexture(nil, "OVERLAY")
        ember:SetTexture(BNR.MEDIA .. "Ember")
        ember:SetBlendMode("ADD")
        ember:SetSize(index % 3 == 0 and 14 or 9, index % 3 == 0 and 14 or 9)
        ember:Hide()
        frame.embers[index] = ember
    end

    -- "No" asks once more, on the letter: You can't come? -> Decline / Go back
    frame.confirmNote = letterText(body, false, 12, INK)
    frame.confirmNote:SetPoint("TOP", frame.question, "BOTTOM", 0, -2)
    frame.confirmNote:SetWidth(LETTER_W - 110)
    frame.confirmNote:SetWordWrap(false) -- one line, inside the letter, above the buttons
    frame.confirmNote:Hide()
    frame.decline = Style:button(body, "Decline", 110, function()
        local confirm = frame.confirming
        frame.confirming = nil
        if confirm then
            confirm()
        end
    end)
    markButton(frame.decline, MARK_NO)
    frame.decline:SetPoint("BOTTOM", SHIFT - 60, 24)
    frame.decline:Hide()
    frame.goBack = Style:button(body, "Go back", 110, function()
        frame.showDecline(false)
    end)
    frame.goBack:SetTint(0.75, 0.75, 0.75)
    frame.goBack:SetPoint("BOTTOM", SHIFT + 60, 24)
    frame.goBack:Hide()
    function frame.showDecline(on)
        if not on then
            frame.confirming = nil
        end
        frame.yes:SetShown(not on)
        frame.no:SetShown(not on)
        frame.later:SetShown(not on)
        frame.decline:SetShown(on)
        frame.goBack:SetShown(on)
        frame.confirmNote:SetShown(on)
        local event = UI.noticeShowing and BNR:getEvent(UI.noticeShowing.id)
        local mine = event and BNR:mySignup(event)
        frame.confirmNote:SetText(T(mine and mine.asked and "You didn't sign up yourself: you just leave the list."
            or "You will show as |cff9a1010Declined|r in the sign-up list."))
        frame.question:SetText(T(on and "You can't come?" or "Will you join?"))
        if frame.questionY then
            frame.question:ClearAllPoints()
            frame.question:SetPoint("TOP", SHIFT, frame.questionY + (on and 6 or 0))
        end
    end
    function frame.askDecline(confirm)
        frame.confirming = confirm
        frame.showDecline(true)
    end

    -- Esc = "Answer later" (or OK, or "Go back" from the decline question); other keys go on to the game
    frame:EnableKeyboard(true)
    frame:SetScript("OnShow", function(self)
        -- keys go on to the game until Esc: never swallow them (combat may start while the letter is open)
        if not (InCombatLockdown and InCombatLockdown()) then
            pcall(self.SetPropagateKeyboardInput, self, true)
        end
    end)
    frame:SetScript("OnKeyDown", function(self, key)
        local esc = key == "ESCAPE" and not self.animating
        if not (InCombatLockdown and InCombatLockdown()) then
            pcall(self.SetPropagateKeyboardInput, self, not esc)
        end
        if esc then
            local button = (self.goBack:IsShown() and self.goBack) or (self.later:IsShown() and self.later) or self.ok
            local onClick = button:GetScript("OnClick")
            if onClick then
                onClick(button)
            end
        end
    end)
    frame:Hide()
    self.notice = frame
    return frame
end

UI.noticeQueue = {}

function UI:showNotice(event, kind)
    for _, item in ipairs(self.noticeQueue) do
        if item.id == event.id then
            item.kind = kind
            return
        end
    end
    if self.noticeShowing and self.noticeShowing.id == event.id then
        self.noticeShowing.kind = kind
        self:paintNotice()
        return
    end
    table.insert(self.noticeQueue, { id = event.id, kind = kind })
    if self.noticeShowing then
        self:paintNotice() -- the counter grows (1/2 -> 1/3)
    end
    self:showNextNotice()
    self:updateMini() -- now on the big letter's list, not the small one's
end

-- the icon and name are centred right of the middle, never start over the crest,
-- and the name is cut short ("...") only at the right margin
function UI:placeRaidName()
    local frame = self.notice
    if not frame then
        return
    end
    local CREST_RIGHT, RIGHT_MARGIN = 112, LETTER_W - 24
    local room = RIGHT_MARGIN - CREST_RIGHT - 42
    -- a font still loading can leave the name blank: set the font and the text again each time
    if frame.raidName.wantFont and frame.raidName:SetFont(frame.raidName.wantFont[1], frame.raidName.wantFont[2], "") then
        frame.raidName.wantFont = nil
    end
    if frame.raidTitle then
        frame.raidName:SetText("")
        frame.raidName:SetText(frame.raidTitle)
    end
    frame.raidName:SetWidth(room)
    local full = frame.raidName.GetUnboundedStringWidth and frame.raidName:GetUnboundedStringWidth()
    if not full or full <= 0 or full > 4000 then
        full = frame.raidName:GetStringWidth() or room
    end
    local nameW = math.min(math.ceil(full) + 2, room)
    local left = math.max(CREST_RIGHT, LETTER_W / 2 + SHIFT - (42 + nameW) / 2)
    -- the name's box always reaches the right margin: a wrong measure moves it, it never cuts it
    frame.raidName:SetWidth(RIGHT_MARGIN - left - 42)
    frame.raidLine:SetWidth(RIGHT_MARGIN - left)
    frame.raidLine:ClearAllPoints()
    frame.raidLine:SetPoint("TOPLEFT", frame.body, "TOPLEFT", left, -50)
end

local function retryFonts(...)
    for index = 1, select("#", ...) do
        local text = select(index, ...)
        if text and text.wantFont and text:SetFont(text.wantFont[1], text.wantFont[2], "") then
            text.wantFont = nil
        end
    end
end

-- "Continues Team Leo (Wed 16 Dec) - 3/5 bosses down" for a raid made with "Continue" ("" otherwise)
function UI.continueLine(event)
    if not event or not event.continues then
        return ""
    end
    local source = BNR:getEvent(event.continues)
    local name = source and (BNR:shortText(source.title or "?", 20)) or nil
    local text = T("Continues %s"):format(name and ("%s (%s)"):format(name, BNR:dayText(source.time)) or T("an earlier raid"))
    -- the leader's progress in this lockout, when known
    local ok, raid = pcall(BNR.lockoutOf, BNR, BNR:leaderOf(event) or "", event.raid)
    if ok and type(raid) == "table" and type(raid.killed) == "table" then
        local killed = 0
        for _ in pairs(raid.killed) do
            killed = killed + 1
        end
        local total = (raid.total or 0) > 0 and raid.total or BNR:bossCount(event.raid)
        if killed > 0 and (total or 0) > 0 then
            -- (the day makes way for the bosses: the line stays on one line)
            text = (name and T("Continues %s"):format(name) or text) .. "  -  " .. T("%d/%d bosses down"):format(killed, total)
        end
    end
    return "|cff5a3a1a" .. text .. "|r"
end

function UI:paintNotice(preview)
    local frame = self.notice
    if frame then
        retryFonts(frame.heading, frame.raidName)
    end
    local item = preview or self.noticeShowing
    local event = item and BNR:getEvent(item.id)
    if not frame or not event then
        return
    end
    local kind = item.kind
    BNR:setRaidHead(frame.icon, event.raid) -- (1.1.11: the first boss)
    -- the raid's own name when the title is empty
    local title = (event.title and event.title ~= "") and event.title or (BNR:raidInfo(event.raid) or {}).name or "?"
    frame.raidTitle = title
    frame.raidName:SetText(title)
    self:placeRaidName()
    -- the first measure can come before the font is ready: measure again once it is drawn
    C_Timer.After(0, function() UI:placeRaidName() end)
    C_Timer.After(0.2, function() UI:placeRaidName() end)
    C_Timer.After(1, function() UI:placeRaidName() end)
    -- my team's leader (a raid of several teams), else the raid's leader
    local myTeam = BNR:teamOf(event, BNR:me())
    local leaderName = (BNR:isTeam(event, myTeam) and BNR:leaderOf(event, myTeam)) or BNR:leaderOf(event) or "-"
    local member = BNR:guildMember(leaderName)
    local entry = event.signups and event.signups[BNR:nameKey(leaderName) or ""]
    frame.leaderLabel:SetText(T("Leader") .. ": ")
    frame.leaderName:SetText(inkName(leaderName, (member and member.class) or (entry and entry.class)))
    frame.when:SetText(BNR:whenText(event.time) .. "   |cff7a5a3a" .. BNR:countdown(event.time) .. "|r")
    local note = ""
    if kind == "bench" then
        frame.heading:SetText(T("STANDBY"))
        note = T("You are on the bench (standby) for this raid.")
        frame.question:SetText("")
    elseif kind == "soon" then
        frame.heading:SetText(T("THE RAID STARTS SOON"))
        frame.question:SetText(T("Get ready and head to the raid."))
    else
        frame.heading:SetText(T("RAID INVITATION"))
        frame.question:SetText(T("Will you join?"))
        note = UI.continueLine(event)
        local mine = BNR:mySignup(event)
        if note == "" and mine and mine.asked then
            -- asked with the Ask box (didn't sign up themselves): who asked, and as what
            note = T("%s asked you, as %s"):format(mine.askedBy or BNR:leaderOf(event) or "?", T(BNR.ROLE_NAMES[mine.role or "DAMAGER"] or "DPS"))
        end
    end
    -- stack the lines under the raid line (it may slide right of the crest, these stay put)
    local y = -92
    local step = 20
    if kind == "invite" and note ~= "" then
        y, step = -88, 17 -- one line more above the question: a little tighter
    end
    frame.details:SetText(note)
    frame.details:SetShown(note ~= "")
    frame.details:ClearAllPoints()
    frame.details:SetPoint("TOP", SHIFT, y)
    if note ~= "" then
        y = y - step
    end
    local labelW = frame.leaderLabel:GetStringWidth() or 0
    local nameW = frame.leaderName:GetStringWidth() or 0
    frame.leaderLine:SetWidth(math.max(1, math.ceil(labelW + nameW)))
    frame.leaderLine:ClearAllPoints()
    frame.leaderLine:SetPoint("TOP", SHIFT, y)
    frame.when:ClearAllPoints()
    frame.when:SetPoint("TOP", SHIFT, y - step)
    frame.question:ClearAllPoints()
    frame.question:SetPoint("TOP", SHIFT, y - step - 26)
    frame.questionY = y - step - 26 -- (the No confirmation lifts it a little: room for its note)
    -- 1/3: this letter, and how many are still waiting behind it
    local total = preview and 1 or ((self.noticeDone or 0) + 1 + self:waitingNotices())
    frame.counter:SetText(total > 1 and (((self.noticeDone or 0) + 1) .. "/" .. total) or "")
    local invite = kind == "invite"
    frame.yes:SetShown(invite)
    frame.no:SetShown(invite)
    frame.later:SetShown(invite)
    frame.ok:SetShown(not invite)
    if invite then
        frame.showDecline(frame.confirming ~= nil) -- a new letter waiting doesn't undo "You can't come?"
    else
        frame.confirming = nil
        frame.decline:Hide()
        frame.goBack:Hide()
        frame.confirmNote:Hide()
    end
end

-- beta: /rtr letter shows the pop-up for the selected raid (nothing is answered);
-- /rtr letter yes | no also plays the answer's animation
function UI:previewNotice(kind)
    if kind == "yes" or kind == "no" then
        self:previewNotice("invite")
        return C_Timer.After(0.6, function()
            if self.notice:IsShown() and not self.noticeShowing then
                playAnswer(self.notice, kind, function() end)
            end
        end)
    end
    local event = BNR:getEvent(self.selected) or BNR:eventList()[1]
    if not event then
        return BNR:print("No raid to show.")
    end
    self:buildNoticePopup()
    self:paintNotice({ id = event.id, kind = kind or "invite" })
    self.notice:Show()
end

-- is a waiting notice still true? (the leader may have changed it again, or you already answered)
local function stillTrue(item)
    local event = BNR:getEvent(item.id)
    if not event or (item.kind == "invite" and not BNR:myOpenQuestion(event))
        or (item.kind == "bench" and BNR:teamOf(event, BNR:me()) ~= BNR.BENCH)
        or (item.kind == "soon" and event.time < BNR:now()) then
        return nil
    end
    return event
end

function UI:waitingNotices()
    local n = 0
    for _, item in ipairs(self.noticeQueue) do
        if stillTrue(item) then
            n = n + 1
        end
    end
    return n
end

function UI:showNextNotice()
    if self.noticeShowing then
        return
    end
    if #self.noticeQueue == 0 then
        self.noticeDone = 0 -- all answered: the next letter starts again at 1/...
        return
    end
    -- in combat, a dungeon, a raid or a battleground: wait (shown when free again)
    if BNR:isBusy() then
        return
    end
    -- still loading what the guild has: wait (a letter from this computer's old copy could be one already
    -- answered elsewhere; shown when the loading is over)
    if BNR.isSyncing and BNR:isSyncing() then
        return
    end
    local item = table.remove(self.noticeQueue, 1)
    local event = stillTrue(item)
    if not event then
        return self:showNextNotice()
    end
    self:buildNoticePopup()
    self.noticeShowing = item
    if item.kind == "invite" then
        -- the question was really shown (for this invite): only then may "no answer" count as no
        local place = BNR:placeOf(event, BNR:me())
        BNR.db.asked[event.id] = { inv = place and (place.inv or place.t) or 0, t = BNR:now() }
    end
    self:paintNotice()
    self.notice:Show()
    self:updateMini()
    playSound("IG_ABILITY_PAGE_TURN") -- a page turning: a letter arrived...
    BNR:alert() -- ...and the ready-check bell, loud enough to hear (Master channel), and the blinking WoW icon
end

---------------------------------------------------------------------------
-- The same notice inside the raid page, right of "Your sign-up"
---------------------------------------------------------------------------
function UI:buildInlineNotice(parent)
    -- a small letter: the same parchment and ink, no crest
    local box = CreateFrame("Frame", nil, parent)
    box.paper = box:CreateTexture(nil, "BACKGROUND")
    box.paper:SetAllPoints()
    box.paper:SetTexture(BNR.MEDIA .. "Letter")
    box.heading = letterText(box, true, 15, RED, FONT_LETTER)
    box.heading:SetPoint("TOPLEFT", 18, -12)
    box.note = letterText(box, false, 13, INK)
    box.leaderLine = CreateFrame("Frame", nil, box)
    box.leaderLine:SetSize(10, 16)
    box.leaderLabel = letterText(box.leaderLine, false, 13, INK)
    box.leaderLabel:SetPoint("LEFT")
    box.leaderName = letterText(box.leaderLine, true, 13, INK)
    box.leaderName:SetPoint("LEFT", box.leaderLabel, "RIGHT", 0, 0)
    box.when = letterText(box, false, 13, INK)
    box.question = letterText(box, true, 14, INK)
    box.text = box.note
    local function done()
        UI:refreshMain()
        if UI.notice and UI.notice:IsShown() and UI.noticeShowing and UI.noticeShowing.id == UI.selected
            and not UI.notice.animating then
            UI.notice:Hide()
            UI.noticeShowing = nil
        end
    end
    box.yes, box.no, box.later = answerButtons(box, function()
        return BNR:getEvent(UI.selected)
    end, done)
    box.later:Hide() -- here the question just stays until answered
    box.yes:SetWidth(84)
    box.no:SetWidth(84)
    box.no:SetPoint("BOTTOMRIGHT", -16, 14)
    box.yes:SetPoint("RIGHT", box.no, "LEFT", -6, 0)
    return box
end

function UI:paintInlineNotice(box, event)
    retryFonts(box.heading)
    local team = BNR:teamOf(event, BNR:me())
    local place = BNR:placeOf(event, BNR:me())
    local kind = (place and place.team == BNR.REJECTED and "rejected")
        or ((team ~= 0 and BNR:myOpenQuestion(event)) and "invite") or (team == BNR.BENCH and "bench") or nil
    if not kind then
        return box:Hide()
    end
    retryFonts(box.heading)
    if kind == "rejected" then
        -- not taken: who decided it, and their note
        box.heading:SetText(T("NOT TAKEN"))
        box.note:SetWidth(math.max(120, (box:GetWidth() or 360) - 36)) -- wraps inside the small letter
        box.note:SetWordWrap(true)
        box.note:SetText(T("%s didn't take you for this raid."):format(inkName(place.by or "?", (BNR:guildMember(place.by or "") or {}).class))
            .. ((place.note and place.note ~= "") and ("\n|cff5a3a1a\"" .. place.note .. "\"|r") or ""))
        box.note:ClearAllPoints()
        box.note:SetPoint("TOPLEFT", 18, -36)
        box.note:Show()
        box.leaderLine:Hide()
        box.when:Hide()
        box.question:Hide()
        box.yes:Hide()
        box.no:Hide()
        return box:Show()
    end
    box.note:SetWordWrap(false)
    local myTeam = BNR:teamOf(event, BNR:me())
    local leaderName = (BNR:isTeam(event, myTeam) and BNR:leaderOf(event, myTeam)) or BNR:leaderOf(event) or "-"
    local member = BNR:guildMember(leaderName)
    local entry = event.signups and event.signups[BNR:nameKey(leaderName) or ""]
    box.heading:SetText(T(kind == "bench" and "STANDBY" or "RAID INVITATION"))
    box.leaderLabel:SetText(T("Leader") .. ": ")
    box.leaderName:SetText(inkName(leaderName, (member and member.class) or (entry and entry.class)))
    box.leaderLine:SetWidth(math.max(1, math.ceil((box.leaderLabel:GetStringWidth() or 0) + (box.leaderName:GetStringWidth() or 0))))
    box.when:SetText(BNR:whenText(event.time) .. "   |cff7a5a3a" .. BNR:countdown(event.time) .. "|r")
    -- the lines, one under another
    local y = -34
    local function line(region, show)
        region:SetShown(show)
        if show then
            region:ClearAllPoints()
            region:SetPoint("TOPLEFT", 18, y)
            y = y - 17
        end
    end
    box.note:SetText(T("You are on the bench (standby) for this raid."))
    line(box.note, kind == "bench")
    line(box.leaderLine, true)
    line(box.when, true)
    box.question:SetText(T("Will you join?"))
    y = y - 2
    line(box.question, kind == "invite")
    box.yes:SetShown(kind == "invite")
    box.no:SetShown(kind == "invite")
    box:Show()
end

StaticPopupDialogs.BNRRAID_DECLINE = {
    -- (not closed by itself: its "Go back" brings the letter back)
    stillValid = function(data)
        local event = data and BNR:getEvent(data.id)
        return event ~= nil and event.status ~= "deleted"
    end,
    text = "You can't come to %s?",
    button1 = "Decline",
    button2 = "Go back",
    OnAccept = function(_, data)
        local event = data and BNR:getEvent(data.id)
        if event then
            BNR:answerInvite(event, "no")
            BNR:print(BNR.T("Got it, you can't come to %s."):format(event.title))
        end
        if data and data.finish then
            data.finish() -- the letter comes back and burns, then the next one
        end
    end,
    OnCancel = function(_, data)
        if data and data.parent then
            data.parent:Show()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

BNR:whenFree(function()
    UI:showNextNotice()
    UI:updateMini()
end)

---------------------------------------------------------------------------
-- The small letter: questions answered "later" wait in a corner of the screen.
-- The guild crest in the middle lights up under the mouse; click = open the letter again; drag = move it
-- (the place is kept). Still unanswered after 6 hours: it shakes and rings once (no big pop-up).
---------------------------------------------------------------------------
local MINI_W, MINI_H = 90, 62
local NUDGE_AFTER = 6 * 3600

-- open questions that are not on the big letter now and not waiting to be shown on it
function UI:laterQuestions()
    local skip = {}
    if self.noticeShowing then
        skip[self.noticeShowing.id] = true
    end
    for _, item in ipairs(self.noticeQueue) do
        skip[item.id] = true
    end
    local list = {}
    for _, event in ipairs(BNR:eventList()) do
        if not skip[event.id] and event.time > BNR:now() and BNR:myOpenQuestion(event) then
            list[#list + 1] = event
        end
    end
    return list
end

local function placeMini(mini)
    mini:ClearAllPoints()
    local saved = BNR.db and BNR.db.settings.miniLetter
    if type(saved) == "table" and saved[1] then
        mini:SetPoint(saved[1], UIParent, saved[2] or saved[1], saved[3] or 0, saved[4] or 0)
    else
        -- above the chat, on the left
        mini:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 24, math.floor((UIParent:GetHeight() or 768) * 0.36))
    end
end

-- a small animation on the mini letter's face (its own clock; a timer ends it if frames stop)
local function animateMini(mini, seconds, step)
    local t = 0
    local token = {}
    mini.animToken = token
    local function stop()
        if mini.animToken == token then
            mini.animToken = nil
            mini:SetScript("OnUpdate", nil)
            step(1)
        end
    end
    mini:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed
        if t >= seconds then
            return stop()
        end
        step(t / seconds)
    end)
    C_Timer.After(seconds + 0.5, stop)
end

function UI:buildMini()
    if self.mini then
        return self.mini
    end
    local mini = CreateFrame("Button", "BNRRaidMiniLetter", UIParent)
    mini:SetSize(MINI_W, MINI_H)
    mini:SetFrameStrata("HIGH")
    mini:SetClampedToScreen(true)
    mini:SetMovable(true)
    mini:RegisterForDrag("LeftButton")
    mini:RegisterForClicks("LeftButtonUp")
    -- the face moves / grows for the animations; the button itself stays put
    local face = CreateFrame("Frame", nil, mini)
    face:SetSize(MINI_W, MINI_H)
    face:SetPoint("CENTER")
    mini.face = face
    mini.shadow = face:CreateTexture(nil, "BACKGROUND", nil, -2)
    mini.shadow:SetTexture(BNR.MEDIA .. "Glow")
    mini.shadow:SetVertexColor(0, 0, 0)
    mini.shadow:SetAlpha(0.8)
    mini.shadow:SetPoint("TOPLEFT", -16, 14)
    mini.shadow:SetPoint("BOTTOMRIGHT", 16, -18)
    mini.paper = face:CreateTexture(nil, "BACKGROUND")
    mini.paper:SetAllPoints()
    mini.paper:SetTexture(BNR.MEDIA .. "Letter")
    mini.glow = face:CreateTexture(nil, "BACKGROUND", nil, -1)
    mini.glow:SetTexture(BNR.MEDIA .. "Glow")
    mini.glow:SetBlendMode("ADD")
    mini.glow:SetVertexColor(1, 0.8, 0.35)
    mini.glow:SetSize(150, 120)
    mini.glow:SetPoint("CENTER")
    mini.glow:SetAlpha(0)
    mini.crest = face:CreateTexture(nil, "ARTWORK")
    mini.crest:SetTexture(BNR.MEDIA .. "Crest")
    mini.crest:SetSize(70, 70)
    mini.crest:SetPoint("CENTER", 0, 1)
    mini.shine = face:CreateTexture(nil, "OVERLAY")
    mini.shine:SetTexture(BNR.MEDIA .. "Crest")
    mini.shine:SetBlendMode("ADD")
    mini.shine:SetSize(70, 70)
    mini.shine:SetPoint("CENTER", 0, 1)
    mini.shine:SetAlpha(0)
    -- how many questions wait (2 or more)
    mini.badge = face:CreateTexture(nil, "OVERLAY", nil, 2)
    mini.badge:SetTexture(BNR.MEDIA .. "Ember")
    mini.badge:SetVertexColor(0.7, 0.05, 0.05)
    mini.badge:SetSize(26, 26)
    mini.badge:SetPoint("CENTER", face, "TOPRIGHT", -4, -4)
    mini.count = letterText(face, true, 12, { 1, 0.95, 0.85 })
    mini.count:SetDrawLayer("OVERLAY", 3)
    mini.count:SetPoint("CENTER", mini.badge, "CENTER", 0, 0)

    mini:SetScript("OnMouseDown", function(self)
        self.dragged = nil
    end)
    mini:SetScript("OnDragStart", function(self)
        self.dragged = true
        self:StartMoving()
    end)
    mini:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint(1)
        if point and BNR.db then
            BNR.db.settings.miniLetter = { point, relative, x, y }
        end
    end)
    mini:SetScript("OnClick", function(self)
        if self.dragged then
            return
        end
        BNR:hideTip()
        UI:openLaterLetters()
    end)
    mini:SetScript("OnEnter", function(self)
        self.glow:SetAlpha(1)
        self.shine:SetAlpha(0.65)
        self.face:SetSize(MINI_W * 1.08, MINI_H * 1.08)
        local lines = {}
        for _, event in ipairs(UI:laterQuestions()) do
            lines[#lines + 1] = "|cffffd040" .. event.title .. "|r  " .. BNR:whenText(event.time)
        end
        lines[#lines + 1] = " "
        lines[#lines + 1] = T("Click: open the letter. Drag: move it.")
        BNR:showTip(self, "ANCHOR_RIGHT", T("Raid invitation waiting for your answer"), lines)
    end)
    mini:SetScript("OnLeave", function(self)
        self.glow:SetAlpha(0)
        self.shine:SetAlpha(0)
        self.face:SetSize(MINI_W, MINI_H)
        BNR:hideTip()
    end)
    placeMini(mini)
    mini:Hide()
    self.mini = mini
    return mini
end

-- the big letter's scale when it is as wide as the small one
function UI:miniScale()
    return MINI_W / LETTER_W
end

-- where the big letter flies to on "Answer later" (UIParent units)
function UI:miniTarget()
    local mini = self:buildMini()
    local x, y = mini:GetCenter()
    if x and y then
        local ratio = (mini:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        return x * ratio, y * ratio
    end
    return 24 + MINI_W / 2, (UIParent:GetHeight() or 768) * 0.36 + MINI_H / 2
end

-- show / hide / count; pop = a little bounce as a letter lands in it
function UI:updateMini(pop)
    if not BNR.db then
        return
    end
    local list = self:laterQuestions()
    local show = #list > 0 and not BNR:isBusy()
    local mini = self.mini
    if not show then
        if mini then
            mini:Hide()
        end
        return
    end
    mini = self:buildMini()
    mini.count:SetText(#list)
    mini.badge:SetShown(#list > 1)
    mini.count:SetShown(#list > 1)
    if not mini:IsShown() then
        mini:Show()
        self.miniSince = self.miniSince or BNR:now()
    end
    if pop then
        animateMini(mini, 0.3, function(p)
            local size = 1 + 0.35 * math.sin(p * math.pi)
            mini.face:SetSize(MINI_W * size, MINI_H * size)
            mini.glow:SetAlpha(0.8 * math.sin(p * math.pi))
        end)
    end
end

function UI:openLaterLetters()
    self.miniSince = nil
    for _, event in ipairs(self:laterQuestions()) do
        self:showNotice(event, "invite")
    end
    self:updateMini()
end

-- still no answer after 6 hours of play: shake and ring once (then again 6 hours later)
function UI:nudgeMini()
    local mini = self.mini
    if not mini or not mini:IsShown() then
        self.miniSince = nil
        return
    end
    self.miniSince = self.miniSince or BNR:now()
    if BNR:now() - self.miniSince < NUDGE_AFTER then
        return
    end
    self.miniSince = BNR:now()
    BNR:alert()
    animateMini(mini, 1.2, function(p)
        local swing = math.sin(p * math.pi * 10) * 5 * (1 - p)
        mini.face:ClearAllPoints()
        mini.face:SetPoint("CENTER", swing, 0)
        mini.glow:SetAlpha(0.8 * (1 - p))
    end)
end

-- (1.1.12, user 22 Dec) the open letter folds by itself once its question is gone: I cancelled my sign-up,
-- the leader took the question back, the raid was cancelled or has started, I answered somewhere else, I'm
-- no longer on the bench. Just closed: no answer is sent, the next letter (if any) comes.
function UI:dropStaleNotice()
    local letter, item = self.notice, self.noticeShowing
    if not letter or not item or not letter:IsShown() or letter.animating or stillTrue(item) then
        return
    end
    letter.confirming = nil
    letter:Hide()
    self.noticeShowing = nil
    self.noticeDone = (self.noticeDone or 0) + 1
    self:updateMini()
    C_Timer.After(0.3, function()
        UI:showNextNotice()
    end)
end

BNR:onRefresh(function()
    UI:dropStaleNotice()
    UI:updateMini() -- answered on the raid page, or the raid has started: the small letter goes
end)

BNR:whenLoaded(function()
    C_Timer.NewTicker(60, function()
        UI:dropStaleNotice() -- (the raid has started)
        UI:updateMini()
        UI:nudgeMini()
    end)
end)

---------------------------------------------------------------------------
-- A fight starts: nothing of BNR RTR stays in the way. The letter folds into the small one
-- (an invitation) or waits (a bench / "starts soon" notice), windows and menus close, a text box
-- lets go of the keyboard. The small letter itself hides until the fight is over.
---------------------------------------------------------------------------
local function ours(region)
    local roots = { UI.main, UI.gear, UI.reminder, UI.notice, UI.mini }
    local depth = 0
    while region and depth < 30 do
        for _, root in ipairs(roots) do
            if region == root or (root and region == root.compact) then
                return true
            end
        end
        region = region.GetParent and region:GetParent()
        depth = depth + 1
    end
    return false
end

function UI:clearForCombat()
    local letter = self.notice
    if letter and letter:IsShown() then
        if letter.animating and letter.finishNow then
            letter.finishNow()
        else
            local item = self.noticeShowing
            letter.confirming = nil
            letter:Hide()
            self.noticeShowing = nil
            if item and item.kind ~= "invite" then
                table.insert(self.noticeQueue, 1, item) -- shown again after the fight
            elseif item then
                self.noticeDone = (self.noticeDone or 0) + 1 -- the invitation waits in the small letter
            end
        end
    end
    for _, name in ipairs({ "main", "gear", "loot", "reminder" }) do
        local window = self[name]
        if window and window.Close then
            window:Close()
        elseif window then
            window:Hide()
        end
    end
    if self.menu then
        self.menu:Hide()
    end
    if self.ghost then
        self.ghost:Hide()
    end
    for _, name in ipairs({ "BNRRAID_DECLINE", "BNRRAID_CANCEL_SIGNUP", "BNRRAID_DELETE", "BNRRAID_BOTH_SPECS",
        "BNRRAID_DOUBLE", "BNRRAID_REJECT", "BNRRAID_DELETE_SURE", "BNRRAID_END", "BNRRAID_END_SURE" }) do
        if StaticPopup_Hide then
            StaticPopup_Hide(name)
        end
    end
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus and focus.ClearFocus and ours(focus) then
        focus:ClearFocus()
    end
    BNR:hideTip()
    if self.mini then
        self.mini:Hide()
    end
end

BNR:on("PLAYER_REGEN_DISABLED", function()
    UI:clearForCombat()
end)
