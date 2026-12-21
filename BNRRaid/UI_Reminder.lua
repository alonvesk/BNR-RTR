local _, BNR = ...

-- Small raid list after logging in: the first login within 12 hours opens it by itself (a reminder of
-- the upcoming raids: only those not started yet, 1.1.11). Up to 4 raids, more scroll. "Open raid planner" opens the full window.
-- It sits on the left of the screen, under the sign-up questions, so it never covers them.
-- The minimap icon always opens the full window (and closes this one).

local Style = BNR.Style
local UI = BNR.UI

local REMIND_EVERY = 12 * 3600
local SHOWN = 4

function UI:buildReminder()
    if self.reminder then
        return self.reminder
    end
    local cardH = UI.CARD_H
    local width = UI.LEFT_W + 20
    local frame = Style:window("BNRRaidReminderFrame", "Upcoming raids", width, 24 + 30 + SHOWN * cardH + 12 + 44, BNR.EMBLEM)
    frame:SetFrameStrata("MEDIUM") -- under the "Will you join?" question and other windows
    frame:ClearAllPoints()
    frame:SetPoint("LEFT", UIParent, "LEFT", 40, 40)
    local body = frame.body

    local list = Style:inset(body)
    list:SetPoint("TOPLEFT", 10, -36)
    list:SetPoint("BOTTOMRIGHT", -10, 44)
    local scroll, content = Style:scrollList(list, UI.LEFT_W - 26)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -24, 6)
    frame.scroll, frame.content, frame.cards = scroll, content, {}

    frame.openButton = Style:button(body, "Open raid planner", 180, function()
        UI:openMain()
    end)
    frame.openButton:SetPoint("BOTTOM", 0, 12)
    frame:Hide()
    self.reminder = frame
    return frame
end

function UI:refreshReminder()
    local frame = self.reminder
    if not frame or not frame:IsShown() then
        return
    end
    local events = BNR:remindList()
    frame.title:SetText(BNR.T("Upcoming raids (%d)"):format(#events))
    for index, event in ipairs(events) do
        local card = frame.cards[index]
        if not card then
            card = UI.newCard(frame.content)
            -- a click opens the full planner on that raid
            card:SetScript("OnClick", function(self)
                UI:openMain(self.eventID)
            end)
            frame.cards[index] = card
        end
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 0, -(index - 1) * UI.CARD_H)
        UI.paintCard(card, event, false)
        card:Show()
    end
    for index = #events + 1, #frame.cards do
        frame.cards[index]:Hide()
    end
    frame.scroll:SetContentHeight(#events * UI.CARD_H)
    if #events == 0 then
        frame:Hide()
    end
end

-- once every 12 hours, the first time you log in
function UI:loginList()
    local settings = BNR.db.settings
    if settings.loginList == false or BNR.testMode then
        return
    end
    local now = time()
    if now - (settings.lastLoginList or 0) < REMIND_EVERY then
        return
    end
    if #BNR:remindList() == 0 then
        return -- nothing to remind of: the next login tries again
    end
    if self.main and self.main:IsOpen() then
        return -- already looking at the full planner
    end
    if BNR:isBusy() then
        self.loginListWaiting = true -- logged in inside a dungeon / raid / battleground: later
        return
    end
    self.loginListWaiting = nil
    settings.lastLoginList = now
    local frame = self:buildReminder()
    frame:Show()
    self:refreshReminder()
end

BNR:onRefresh(function()
    UI:refreshReminder()
end)

BNR:whenFree(function()
    if UI.loginListWaiting then
        UI:loginList()
    end
end)
