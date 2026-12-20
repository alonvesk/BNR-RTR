local _, BNR = ...

-- /rtr            open / close the raid planner
-- /rtr test       test mode on / off (fake guild members, nothing is sent)
-- /rtr vi | en    language
-- /rtr sync       ask the guild for the newest raids again
-- /rtr net        what BNR RTR sent and what waits (to look into "messages are limited")
-- /rtr gear       show your own item level / GearScore
-- /rtr talents    show what the addon reads of your talents

SLASH_BNRRAID1 = "/rtr"
SLASH_BNRRAID2 = "/bnrrtr"

SlashCmdList.BNRRAID = function(message)
    local command = strtrim((message or ""):lower())
    if command == "" or command == "show" then
        BNR.UI:toggleMain()
    elseif command == "test" and BNR.setTestMode then
        BNR:setTestMode(not BNR.testMode)
    elseif command == "remind" and BNR.showLoginListNow then
        BNR:showLoginListNow() -- beta: open the small after-login raid list now
    elseif command == "vi" or command == "en" then
        BNR:setLanguage(command)
    elseif command == "sync" then
        BNR:requestSync()
        BNR:print("Asked the guild for the newest raids.")
    elseif command == "net" then
        -- what BNR RTR sent since logging in, and what is waiting
        local net = BNR.net
        BNR:print(BNR.T("Sent %d, slowed down by the game %d, refused %d, answers to others %d. Waiting: %d mine, %d answers."):format(
            net.sent, net.throttled, net.refused or 0, net.answers or 0, #BNR.outbox, #BNR.outboxLow))
    elseif command == "gear" then
        local ilvl, gs = BNR:updateMyGear(false)
        local gear = BNR:myGear()
        BNR:print(BNR.T("Your average iLvl: %d, GearScore: %d"):format(gear and gear.ilvl or ilvl or 0, gear and gear.gs or gs or 0))
    elseif command:match("^letter") and BNR.setTestMode then
        BNR.UI:previewNotice(command:match("^letter%s+(%a+)")) -- beta: the pop-up for the selected raid (invite / bench / soon / yes / no)
    elseif command == "talents" then
        BNR:talentReport()
    else
        if BNR.setTestMode then
            BNR:print("/rtr - open the raid planner,  /rtr test - test mode,  /rtr remind - raid list after login,  /rtr vi | en - language,  /rtr sync,  /rtr gear,  /rtr net")
        else
            BNR:print("/rtr - open the raid planner,  /rtr vi | en - language,  /rtr sync,  /rtr gear,  /rtr net")
        end
    end
end
