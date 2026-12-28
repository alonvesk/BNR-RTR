local _, BNR = ...

-- /rtr            open / close the raid planner
-- /rtr test       test mode on / off (fake guild members, nothing is sent)
-- /rtr vi | en    language
-- /rtr sync       ask the guild for the newest raids again
-- /rtr synctest   does the new, packed way to send raids work on this computer? (Sync.lua)
-- /rtr newsync on | off   the new way to catch up (1.2.0); off: as before
-- /rtr net        what BNR RTR sent and what waits (to look into "messages are limited")
-- /rtr netalert on | off  a chat line when someone in the guild had trouble catching up (SyncReport.lua)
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
    elseif command == "synctest" then
        BNR:syncTest()
    elseif command == "newsync on" or command == "newsync off" then
        BNR.db.settings.newSync = command == "newsync on"
        BNR:print(command == "newsync on" and "The new way to catch up is on." or "The new way to catch up is off: raids come the old way.")
    elseif command == "net" then
        -- what BNR RTR sent since logging in, and what is waiting
        local net = BNR.net
        BNR:print(BNR.T("Sent %d, slowed down by the game %d, refused %d, answers to others %d. Waiting: %d mine, %d answers."):format(
            net.sent, net.throttled, net.refused or 0, net.answers or 0, #BNR.outbox, #BNR.outboxLow))
        local last = BNR.lastSync
        if last.way == "new" then
            BNR:print(BNR.T("Last catch-up: the new way, %d changes in %d messages."):format(last.changes, last.messages))
        elseif last.way == "old" then
            BNR:print(BNR.T("Last catch-up: the old way (%s)."):format(BNR.T(last.why or "?")))
        end
        BNR:printSyncTroubles()
    elseif command == "netalert on" or command == "netalert off" then
        BNR.db.settings.syncAlert = command == "netalert on"
        BNR:print(command == "netalert on" and "A chat line will tell you when someone in the guild has trouble catching up."
            or "No more chat lines about trouble catching up.")
    elseif command == "nettest" and BNR.setTestMode then
        BNR:syncTrouble("test") -- beta: a pretend trouble, sent like a real one, gone after an hour
        BNR:print("Sent a pretend trouble report.")
    elseif command:match("^bosstest") and BNR.bossTest then
        BNR:bossTest(command) -- beta, in the Lab only: pretend kills (Lab.lua)
    elseif command:match("^loottest") and BNR.lootTest then
        BNR:lootTest(command) -- beta, in the Lab only: loot of any dungeon (Lab.lua)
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
            BNR:print("/rtr - open the raid planner,  /rtr test - test mode,  /rtr remind - raid list after login,  /rtr vi | en - language,  /rtr sync,  /rtr synctest,  /rtr gear,  /rtr net")
        else
            BNR:print("/rtr - open the raid planner,  /rtr vi | en - language,  /rtr sync,  /rtr synctest,  /rtr gear,  /rtr net")
        end
    end
end
