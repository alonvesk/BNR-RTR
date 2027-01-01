local _, BNR = ...

-- Addon messages to the whole guild. Fields are separated by a tab.
--   EV   id rev host time raid title teams minGS status leader cancelledBy note editedBy    a raid event
--        (editedBy: who made this change; older versions don't send it, and ignore it)
--   SU   id t name status role class spec ilvl gs answer answerT note one member's sign-up (and answer)
--   NT   id rev part count text                                    a raid's note that didn't fit in EV (1.1.9 beta)
--   SN   id t name note                                            a sign-up's note that didn't fit in SU (1.1.9 beta)
--        A note that doesn't fit is cut at a whole letter and ends in ".." in EV / SU (what older versions
--        show); the whole note follows in NT / SN.
--   AS   id t name team                                                 team / bench place (from the leader)
--   GR   name t ilvl gs half items                                 a member's gear (half 1 / 2)
--   REQ  digest                                                    "I just logged in, what did I miss?"
--   EOD  id rev maxT count                                         end of one event's data in a sync
--   GREQ name                                                      "who has this member's gear?"
-- Everyone keeps a copy, so anyone online can bring a member who just logged in up to date.

local SEP = "\t"
local MAX_MESSAGE = 254 -- bytes in one addon message
local NOTE_PART = 200   -- bytes of a long note in one NT / SN message
BNR.comm = {}

local function clean(value)
    value = tostring(value == nil and "" or value)
    return (value:gsub("[\t\n\r|]", " "))
end
BNR.cleanText = clean

---------------------------------------------------------------------------
-- Sending: one message every 0.2 s so the game never drops any
---------------------------------------------------------------------------
-- Two queues: what I change myself (sign-up, answer, raid) goes first; answers to others
-- (raid dumps for someone who logged in, gear, talents) go after it, never twice the same.
BNR.outbox = {}
BNR.outboxLow = {}
local lowQueued = {}
local LOW_MAX = 200     -- answers waiting beyond this: the oldest go (others in the guild answer too)
BNR.ANSWER_BUSY = 30    -- this many answers already waiting: don't take on more raid dumps

-- someone else sent this raid's data: our queued copy of it can go
function BNR:dropQueuedAnswers(id)
    local kept = {}
    for _, message in ipairs(self.outboxLow) do
        local kind, messageID = strsplit(SEP, message)
        if messageID == id and (kind == "EV" or kind == "LD" or kind == "SU" or kind == "AS" or kind == "EOD"
            or kind == "NT" or kind == "SN") then
            lowQueued[message] = nil
        else
            kept[#kept + 1] = message
        end
    end
    self.outboxLow = kept
end

-- whatever fn sends is an answer to someone else (low priority)
function BNR:answering(fn)
    local was = self.lowPriority
    self.lowPriority = true
    local ok, err = pcall(fn)
    self.lowPriority = was
    if not ok then
        error(err, 0)
    end
end

-- Our own pace, a little under the game's: a few at once, then about one a second.
-- Staying under it means the game never has to slow us down (and print its yellow warning).
local BURST, PER_SECOND = 6, 0.9
local tokens, tokensAt = BURST, 0
local function clock()
    return GetTime and GetTime() or time()
end
local function takeToken()
    if not GetTime then
        return true -- (no clock to pace with)
    end
    local now = clock()
    tokens = math.min(BURST, tokens + (now - tokensAt) * PER_SECOND)
    tokensAt = now
    if tokens < 1 then
        return false
    end
    tokens = tokens - 1
    return true
end

-- /rtr net: what went out, how often the game said "too many"
BNR.net = { sent = 0, throttled = 0, refused = 0, dropped = 0, answers = 0, times = {} } -- (times: the last 20 sent)

-- "sent", "retry" (the game can't take it right now) or "drop" (it never will)
local function sendNow(message)
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, BNR.prefix, message, "GUILD")
    if not ok then
        return "drop" -- broken message
    end
    -- older clients return nothing / true / false; newer ones a result code (0 = sent)
    if result == nil or result == true or result == 0 then
        return "sent"
    end
    local codes = Enum and Enum.SendAddonMessageResult
    if codes and (result == codes.InvalidPrefix or result == codes.InvalidMessage) then
        return "drop"
    end
    if not codes and (result == 1 or result == 2) then
        return "drop"
    end
    -- too many messages: the game lets about one a second through after a short burst
    if result == 3 or (codes and (result == codes.AddonMessageThrottle or result == codes.ChannelThrottle)) then
        BNR.net.throttled = BNR.net.throttled + 1
        BNR.lastThrottleAt = clock()
        tokens = 0 -- start again slowly
        return "throttle"
    end
    -- too many messages, or refused for now (in a dungeon, a raid, a fight...): keep it and try again
    BNR.lastSendRefused = result
    BNR.net.refused = BNR.net.refused + 1
    return "retry"
end

local pump
local function startPump()
    if not BNR.outboxTicker and not BNR.outboxWaiting then
        BNR.outboxTicker = C_Timer.NewTicker(0.2, pump)
        pump()
    end
end

local function stopTicker()
    if BNR.outboxTicker then
        BNR.outboxTicker:Cancel()
        BNR.outboxTicker = nil
    end
end

function pump()
    local queue = (#BNR.outbox > 0 and BNR.outbox) or BNR.outboxLow
    local message = queue[1]
    if message and not takeToken() then
        return -- wait for our own pace
    end
    if message then
        local result = sendNow(message)
        if result == "sent" then
            BNR.net.sent = BNR.net.sent + 1
            table.insert(BNR.net.times, clock())
            if #BNR.net.times > 20 then
                table.remove(BNR.net.times, 1)
            end
        elseif result == "drop" then
            BNR.net.dropped = BNR.net.dropped + 1
        end
        if result == "throttle" then
            -- wait a second instead of knocking 5 times a second
            stopTicker()
            BNR.outboxWaiting = true
            C_Timer.After(2, function()
                BNR.outboxWaiting = nil
                startPump()
            end)
            return
        end
        if result == "retry" then
            BNR.outboxFails = (BNR.outboxFails or 0) + 1
            if BNR.outboxFails > 10 then
                -- refused again and again: stop trying every 0.2 s, try every 10 s.
                -- (25 Dec: also in a raid. It used to wait until I left it, and the boss kills after it never got out)
                if BNR.outboxTicker then
                    BNR.outboxTicker:Cancel()
                    BNR.outboxTicker = nil
                end
                BNR.outboxWaiting = true
                C_Timer.After(10, function()
                    BNR.outboxWaiting = nil
                    startPump()
                end)
                -- refused for 10 minutes outside of any instance or fight: something else is wrong, say so once
                if not BNR:isBusy() and (BNR.outboxFails or 0) > 70 and not BNR.warnedSend then
                    BNR.warnedSend = true
                    BNR:print(BNR.T("The game refuses to send BNR RTR messages to the guild (code %s). Try /reload."):format(tostring(BNR.lastSendRefused)))
                end
                return
            end
            return
        end
        BNR.outboxFails = 0
        table.remove(queue, 1)
        if queue == BNR.outboxLow then
            lowQueued[message] = nil
        end
    end
    if #BNR.outbox == 0 and #BNR.outboxLow == 0 then
        stopTicker()
    end
end

-- the game's yellow "messages are limited" line, when BNR RTR caused it just now: not shown
-- (from your own chat or another addon it still shows)
local function isThrottleLine(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then
        return false
    end
    return (ERR_CHAT_THROTTLED and text == ERR_CHAT_THROTTLED)
        or text:find("number of messages that can be sent is limited", 1, true) ~= nil
end
-- (28 Dec: three of them at login, and no way to tell whose) Noted: what we had sent by then. Whoever caused it,
-- the game is full: we keep still for about 4 seconds.
BNR:on("CHAT_MSG_SYSTEM", function(text)
    if not isThrottleLine(text) then
        return
    end
    tokens, tokensAt = math.min(tokens, -3), clock()
    if BNR.db then
        local recent = 0
        for _, at in ipairs(BNR.net.times) do
            recent = recent + (clock() - at <= 10 and 1 or 0)
        end
        local noted = BNR.db.chatLimit or {}
        BNR.db.chatLimit = noted
        table.insert(noted, { t = BNR:now(), recent = recent, sent = BNR.net.sent, throttled = BNR.net.throttled,
            waiting = #BNR.outbox + #BNR.outboxLow })
        while #noted > 10 do
            table.remove(noted, 1)
        end
    end
end)
if ChatFrame_AddMessageEventFilter then
    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, text)
        if BNR.lastThrottleAt and clock() - BNR.lastThrottleAt < 1.5 and isThrottleLine(text) then
            return true
        end
    end)
end

-- out of the dungeon / fight: whatever waited goes out now, in order
BNR:whenFree(function()
    if BNR.outboxWaiting then
        BNR.outboxWaiting = nil
        BNR.outboxFails = 0
        startPump()
    end
end)

-- my own messages that begin with this and still wait: how many (drop: taken out, they are out of date)
function BNR:waitingToSend(prefix, drop)
    local count = 0
    for index = #self.outbox, 1, -1 do
        if self.outbox[index]:sub(1, #prefix) == prefix then
            count = count + 1
            if drop then
                table.remove(self.outbox, index)
            end
        end
    end
    return count
end

-- a message as it is (packed data: nothing in it is cleaned or cut; Sync.lua)
-- (answer: before the old-way answers that wait - it is a few messages, they can be hundreds)
function BNR:sendRaw(message, answer)
    if self.testMode or not IsInGuild() or #message > MAX_MESSAGE then
        return false
    end
    if answer then
        local at = 1
        while self.outboxLow[at] and self.outboxLow[at]:sub(1, 3) == "ZD\t" do
            at = at + 1
        end
        table.insert(self.outboxLow, at, message)
    else
        table.insert(self.outbox, message)
    end
    startPump()
    return true
end

function BNR:send(kind, ...)
    if not self.capturing and (self.testMode or not IsInGuild()) then
        return false
    end
    local fields = { kind }
    for index = 1, select("#", ...) do
        fields[#fields + 1] = clean((select(index, ...)))
    end
    local message = table.concat(fields, SEP)
    if #message > MAX_MESSAGE then
        -- (should not happen any more: notes are fitted before. Never cut inside a letter.)
        message = BNR.cutBytes(message, MAX_MESSAGE)
    end
    if self.capturing then -- (only collected, not sent: BNR:captureMessages)
        table.insert(self.capturing, message)
        return true
    end
    if self.lowPriority then
        if lowQueued[message] then
            return true -- already waiting
        end
        if #self.outboxLow >= LOW_MAX then
            local at = 1
            while at < #self.outboxLow and self.outboxLow[at]:sub(1, 3) == "ZD\t" do
                at = at + 1 -- (not a part of a packed answer)
            end
            lowQueued[table.remove(self.outboxLow, at)] = nil
        end
        table.insert(self.outboxLow, message)
        lowQueued[message] = true
    else
        table.insert(self.outbox, message)
    end
    startPump()
    return true
end

BNR:whenLoaded(function()
    C_ChatInfo.RegisterAddonMessagePrefix(BNR.prefix)
end)

BNR:on("CHAT_MSG_ADDON", function(prefix, message, channel, sender)
    if prefix ~= BNR.prefix or type(message) ~= "string" or channel ~= "GUILD" then
        return
    end
    local who = BNR:normalizeName(sender)
    if not who then
        return
    end
    if BNR:sameName(who, BNR:me()) then
        if message:sub(1, 1) == "Z" then
            BNR:syncMessage(who, message, true) -- (my own came back: it is out)
        end
        return
    end
    BNR:setOnline(who, true)
    BNR:sawAddon(who)
    if message:sub(1, 1) == "Z" then
        BNR:syncMessage(who, message) -- packed: not split at tabs (Sync.lua)
        return
    end
    local fields = { strsplit(SEP, message) }
    local kind = table.remove(fields, 1)
    local handler = BNR.comm[kind]
    if handler then
        handler(who, unpack(fields))
    end
end)

---------------------------------------------------------------------------
-- Packing the data
---------------------------------------------------------------------------
-- how many bytes a message takes ("KIND\tfield\tfield...")
local function messageLength(kind, fields, count)
    local length = #kind
    for index = 1, count do
        length = length + 1 + #clean(fields[index])
    end
    return length
end

-- a note in the room a message has left: whole, or cut at a letter and ending in ".." (true: it was cut)
local function fitNote(note, room)
    if #note <= room then
        return note, false
    end
    if room < 2 then
        return "", true
    end
    return BNR.cutBytes(note, room - 2) .. "..", true
end

-- the whole note of a raid, in parts that each fit in a message
function BNR:sendLongNote(event)
    local rest = clean(event.note or "")
    local parts = {}
    while #rest > 0 and #parts < 4 do
        local piece = BNR.cutBytes(rest, NOTE_PART)
        if piece == "" then
            break
        end
        parts[#parts + 1] = piece
        rest = rest:sub(#piece + 1)
    end
    for index, piece in ipairs(parts) do
        self:send("NT", event.id, event.rev, index, #parts, piece)
    end
end

function BNR:sendEvent(event)
    local fields = { event.id, event.rev, event.host, event.time, event.raid or "", event.title or "",
        event.teams or 1, event.minGS or 0, event.status or "open", event.leader or event.host or "", event.cancelledBy or "",
        "", event.editedBy or "",
        -- 1.1.11: ended ("End raid", played) and by whom; older versions ignore these, their status is unchanged
        event.endedAt or 0, event.endedBy or "" }
    local note = clean(event.note or "")
    local cut
    fields[12], cut = fitNote(note, MAX_MESSAGE - messageLength("EV", fields, 15))
    self:send("EV", unpack(fields, 1, 15))
    -- the rest of the note (not when all we have is the cut one ourselves, nor for a cancelled raid)
    if cut and not event.noteCut and event.status ~= "deleted" then
        self:sendLongNote(event)
    end
    -- the leaders of teams 2..5 (raids of several teams)
    local extra = {}
    for team = 2, self:teamCount(event) do
        extra[#extra + 1] = self:leaderOf(event, team) or ""
    end
    -- (+ the raid it continues, in this short message so it is never cut off; older versions ignore it)
    if event.status ~= "deleted" then -- (a cancelled raid: who leads it doesn't matter any more)
        self:send("LD", event.id, event.rev, table.concat(extra, ","), event.continues or "", event.lasts or "") -- (+ 1.2.1: the expected length)
    end
end

function BNR:sendSignup(event, entry)
    local fields = { event.id, entry.t, entry.name, entry.status, entry.role or "", entry.class or "",
        entry.spec or "", entry.ilvl or 0, entry.gs or 0, entry.answer or "", entry.answerT or 0, "",
        (entry.guest and "g" or "") .. (entry.fromGroup and "l" or "") .. (entry.autoLeader and "a" or "") .. (entry.asked and "k" or ""),
        entry.offRole or "", entry.offSpec or "", -- offspec (1.1.4): older addons ignore these
        entry.asked and entry.askedBy or "", -- who asked them (1.1.8, with the "k" flag)
        entry.firstSure and entry.t - entry.first or "" } -- 1.2.5: signed up that many seconds before entry.t
    -- the note sits in the middle: it gets the room the other fields leave (they are never cut any more)
    local note = clean(entry.note or "")
    local cut
    fields[12], cut = fitNote(note, MAX_MESSAGE - messageLength("SU", fields, 17))
    self:send("SU", unpack(fields, 1, 17))
    if cut and not entry.noteCut then
        self:send("SN", event.id, entry.t, entry.name, (BNR.cutBytes(note, 180)))
    end
end

-- (who took someone off the list and their note ride at the end: older versions ignore them)
function BNR:sendAssign(event, name, place)
    if place.team == self.REJECTED or place.team == self.REMOVED then
        self:send("AS", event.id, place.t, name, place.team, 0, place.by or "", place.note or "")
    else
        self:send("AS", event.id, place.t, name, place.team or 0, place.inv or 0)
    end
end

function BNR:sendGear(name)
    local gear = self.db.gear[self:nameKey(name) or ""]
    if not gear or not gear.items then
        return
    end
    for half = 1, 2 do
        self:send("GR", name, gear.t, gear.ilvl or 0, gear.gs or 0, half, self:packGear(gear.items, half))
    end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
-- Raids must be made by an officer: a raid whose maker isn't an officer is ignored.
-- Anyone online may pass raids, sign-ups and team places on to a member who just logged in.
BNR.comm.EV = function(sender, id, rev, host, t, raid, title, teams, minGS, status, leader, cancelledBy, note, editedBy, endedAt, endedBy)
    -- Who made this change may (an officer, or a raid leader on their own raid), or the raid's maker still may.
    -- Older versions don't say who changed it: then who cancelled it, else the maker (as before).
    local hostName = BNR:normalizeName(host) or sender
    local editor = BNR:normalizeName(editedBy)
        or (status == "deleted" and BNR:normalizeName(cancelledBy)) or hostName
    if not (BNR:mayChangeRaid(editor, hostName) or BNR:mayChangeRaid(hostName, hostName)) then
        return
    end
    -- a raid from before the weekly reset (an addon that hasn't cleaned up yet): not brought back
    if not BNR.db.events[id or ""] and BNR:isExpired({ time = tonumber(t) or 0 }) then
        return
    end
    BNR:mergeEvent({
        id = id, rev = tonumber(rev) or 0, host = BNR:normalizeName(host) or sender, time = tonumber(t) or 0,
        raid = raid ~= "" and raid or nil, title = title, teams = tonumber(teams) or 0, minGS = tonumber(minGS) or 0,
        status = status ~= "" and status or "open", note = note or "",
        leader = BNR:normalizeName(leader) or BNR:normalizeName(host) or sender,
        cancelledBy = BNR:normalizeName(cancelledBy),
        editedBy = editor,
        -- cut to fit (".." at the end): the whole note comes in NT. (false, not nil: a newer copy clears it)
        noteCut = (note or ""):sub(-2) == "..",
        -- (nil when not ended: an ended raid never opens again, so a copy without it doesn't undo it)
        endedAt = (tonumber(endedAt) or 0) > 0 and tonumber(endedAt) or nil,
        endedBy = (tonumber(endedAt) or 0) > 0 and (BNR:normalizeName(endedBy) or editor) or nil,
    })
    -- someone else is already sending this event to a newcomer: don't send it a second time
    local event = BNR:getEvent(id, true)
    if event and not BNR.unpacking and (tonumber(rev) or 0) >= (event.rev or 0) then
        BNR:cancelPending("EV" .. id)
        -- we were already sending it too: one of us goes on (the host, else the first name A-Z)
        local me = BNR:me()
        local senderName = BNR:normalizeName(sender) or ""
        local iAmHost = BNR:sameName(event.host, me)
        local theyAreHost = BNR:sameName(event.host, senderName)
        if not iAmHost and (theyAreHost or (BNR:nameKey(senderName) or "") < (BNR:nameKey(me) or "")) then
            BNR:dropQueuedAnswers(id)
        end
    end
end

BNR.comm.SU = function(sender, id, t, name, status, role, class, spec, ilvl, gs, answer, answerT, note, flags, offRole, offSpec, askedBy, since)
    flags = flags or ""
    since = tonumber(since)
    since = since and since >= 0 and since or nil
    BNR:mergeSignup(id, {
        t = tonumber(t) or 0, name = BNR:normalizeName(name) or sender, status = status, role = role ~= "" and role or nil,
        class = class ~= "" and class or nil, spec = spec ~= "" and spec or nil,
        ilvl = tonumber(ilvl) or 0, gs = tonumber(gs) or 0, note = note or "",
        answer = (answer == "yes" or answer == "no") and answer or nil, answerT = tonumber(answerT) ~= 0 and tonumber(answerT) or nil,
        guest = flags:find("g", 1, true) and true or nil, fromGroup = flags:find("l", 1, true) and true or nil,
        autoLeader = flags:find("a", 1, true) and true or nil,
        offRole = BNR.ROLE_NAMES[offRole or ""] and offRole or nil, offSpec = offSpec ~= "" and offSpec or nil,
        asked = flags:find("k", 1, true) and true or nil,
        askedBy = flags:find("k", 1, true) and askedBy and askedBy ~= "" and BNR:normalizeName(askedBy) or nil,
        noteCut = (note or ""):sub(-2) == ".." or nil, -- the whole note comes in SN
        first = since and (tonumber(t) or 0) - since, firstSure = since and true or nil,
    })
end

---------------------------------------------------------------------------
-- Long notes: the whole note, after the EV / SU that carried it cut
---------------------------------------------------------------------------
BNR.noteWait = {}       -- [eventID] = { rev, count, parts }
BNR.signupNoteWait = {} -- ["eventID|nameKey"] = { t, note }

-- the raid's whole note, once all its parts are here and the raid is at that rev
function BNR:applyLongNote(id)
    local wait = id and self.noteWait[id]
    local event = wait and self.db.events[id]
    if not event then
        return
    end
    if (event.rev or 0) > wait.rev then
        self.noteWait[id] = nil -- the raid changed again since: that note is old
        return
    end
    if event.rev ~= wait.rev then
        return -- the raid's own message hasn't come yet
    end
    for index = 1, wait.count do
        if not wait.parts[index] then
            return
        end
    end
    event.note = table.concat(wait.parts, "", 1, wait.count)
    event.noteCut = false
    self.noteWait[id] = nil
    self:refreshAll()
end

BNR.comm.NT = function(sender, id, rev, index, count, text)
    rev, index, count = tonumber(rev), tonumber(index), tonumber(count)
    if not (id and id ~= "" and rev and index and count) or count < 1 or count > 4 or index < 1 or index > count then
        return
    end
    local wait = BNR.noteWait[id]
    if not wait or wait.rev ~= rev or wait.count ~= count then
        if wait and wait.rev > rev then
            return
        end
        wait = { rev = rev, count = count, parts = {} }
        BNR.noteWait[id] = wait
    end
    wait.parts[index] = text or ""
    BNR:applyLongNote(id)
end

-- a sign-up's whole note, once that very copy of the sign-up is here
function BNR:applySignupNote(id, key)
    local wait = self.signupNoteWait[id .. "|" .. key]
    local event = wait and self.db.events[id]
    local entry = event and event.signups and event.signups[key]
    if not entry then
        return
    end
    if (entry.t or 0) > wait.t then
        self.signupNoteWait[id .. "|" .. key] = nil -- changed again since
    elseif entry.t == wait.t then
        entry.note, entry.noteCut = wait.note, nil
        self.signupNoteWait[id .. "|" .. key] = nil
        self:refreshAll()
    end
end

BNR.comm.SN = function(sender, id, t, name, note)
    t = tonumber(t)
    local key = BNR:nameKey(name)
    if not (id and id ~= "" and t and key) then
        return
    end
    BNR.signupNoteWait[id .. "|" .. key] = { t = t, note = note or "" }
    BNR:applySignupNote(id, key)
end

BNR.comm.AS = function(sender, id, t, name, team, inv, by, note)
    inv = tonumber(inv)
    team = tonumber(team) or 0
    local place = { t = tonumber(t) or 0, team = team, inv = (inv and inv > 0) and inv or nil }
    if team == BNR.REJECTED or team == BNR.REMOVED then
        -- only an officer / raid leader, or the raid's leader, takes someone off the list
        local event = BNR:getEvent(id, true)
        if not (BNR:canPlan(sender) or (event and BNR:isLeaderOf(event, sender))) then
            return
        end
        place.by = BNR:normalizeName(by) or BNR:normalizeName(sender)
        place.note = (note and note ~= "") and note or nil
    end
    BNR:mergeAssign(id, BNR:normalizeName(name), place)
end

BNR.comm.GR = function(sender, name, t, ilvl, gs, half, items)
    name = BNR:normalizeName(name)
    local key = BNR:nameKey(name)
    t = tonumber(t) or 0
    if not key then
        return
    end
    local gear = BNR.db.gear[key]
    if gear and (gear.t or 0) > t then
        return -- we have a newer record
    end
    if not gear or gear.t ~= t then
        gear = { t = t, items = {} }
        BNR.db.gear[key] = gear
    end
    gear.ilvl, gear.gs = tonumber(ilvl) or 0, tonumber(gs) or 0
    BNR:unpackGear(items, gear.items)
    BNR:cancelPending("GR" .. key)
    BNR:refreshAll()
end


BNR.comm.GREQ = function(sender, name)
    local key = BNR:nameKey(name)
    if not key or not BNR.db.gear[key] then
        return
    end
    -- the player answers for themselves right away, others only if nobody else did
    local mine = BNR:sameName(name, BNR:me())
    BNR:schedule("GR" .. key, mine and 0.1 or (1 + math.random() * 3), function()
        if mine then
            BNR:updateMyGear(false)
            BNR:sendGear(BNR.db.gear[key] and name)
        else
            BNR:answering(function()
                BNR:sendGear(BNR.db.gear[key] and name)
            end)
        end
    end)
end

---------------------------------------------------------------------------
-- Catching up after logging in.
-- The newcomer sends a short summary of what it has; whoever has more answers with that event's data.
-- The host answers first, others wait a little and stay quiet if someone already answered.
---------------------------------------------------------------------------
BNR.pending = {}

function BNR:schedule(key, delay, fn)
    if self.pending[key] then
        return
    end
    self.pending[key] = C_Timer.NewTimer(delay, function()
        BNR.pending[key] = nil
        fn()
    end)
end

function BNR:cancelPending(key)
    if self.pending[key] then
        self.pending[key]:Cancel()
        self.pending[key] = nil
    end
end

-- rev, newest sign-up / team change time, number of sign-ups + team places
function BNR:eventDigest(event)
    local maxT, count = 0, 0
    for _, entry in pairs(event.signups or {}) do
        maxT, count = math.max(maxT, entry.t or 0), count + 1
    end
    for _, place in pairs(event.assign or {}) do
        maxT, count = math.max(maxT, place.t or 0), count + 1
    end
    -- (1.1.12) copies dropped because they came after the raid ended: counted as if kept (see BNR:noteLate)
    for id, t in pairs(event.late or {}) do
        local kind, key = id:sub(1, 1), id:sub(3)
        local list = (kind == "s" and event.signups) or (kind == "a" and event.assign) or nil
        local have = list and list[key]
        maxT = math.max(maxT, t or 0)
        if not have then
            count = count + 1
        end
    end
    return event.rev or 0, maxT, count
end

---------------------------------------------------------------------------
-- Loading state (the title bar's "Loading data" / "Up to date"): from my own catching up (login, /rtr sync,
-- the click) until nothing new has come for a while: only messages that changed my data count.
-- Not a promise that everything came (nobody can know how much the others have): "up to date" means
-- "nothing more is coming". Seconds are counted by a 1-second tick (no clock needed).
---------------------------------------------------------------------------
-- (loading from the start: the first catching up runs a few seconds after login, and a letter from this
-- computer's old copy must not come before it. If it never runs - not in a guild, test mode - it ends by itself.)
BNR.sync = { state = "loading", raidCount = 0, raids = {}, quiet = 0 }
BNR:on("PLAYER_LOGIN", function()
    BNR:after(20, function()
        if BNR.sync.state == "loading" and not BNR.sync.round then
            BNR.sync.state = "idle"
            if BNR.UI and BNR.UI.showNextNotice then
                BNR.UI:showNextNotice()
            end
        end
    end)
end)
BNR.SYNC_MIN, BNR.SYNC_QUIET, BNR.SYNC_MAX, BNR.SYNC_AGAIN = 5, 8, 90, 30

function BNR:syncState()
    if not IsInGuild() then
        return "noguild"
    end
    if self.testMode then
        return "idle"
    end
    return self.sync.state
end

function BNR:isSyncing()
    return self.sync.state == "loading"
end

-- seconds before the title bar's click may ask the guild again
function BNR:syncWait()
    local since = self:now() - (self.sync.askedAt or 0)
    return math.max(0, self.SYNC_AGAIN - since)
end

function BNR:syncStarted()
    local sync = self.sync
    sync.state, sync.elapsed, sync.quiet, sync.raidCount, sync.raids = "loading", 0, 0, 0, {}
    sync.askedAt = self:now()
    sync.round = (sync.round or 0) + 1
    local round = sync.round
    local function tick()
        if sync.round ~= round or sync.state ~= "loading" then
            return
        end
        sync.elapsed, sync.quiet = sync.elapsed + 1, sync.quiet + 1
        if BNR:isAsking() then
            sync.quiet = 0 -- (the new way: an answer may still come)
        end
        if sync.elapsed >= BNR.SYNC_MAX or (sync.elapsed >= BNR.SYNC_MIN and sync.quiet >= BNR.SYNC_QUIET) then
            sync.state, sync.doneAt = "done", (time and time()) or BNR:now()
            if BNR.UI and BNR.UI.refreshSyncTag then
                BNR.UI:refreshSyncTag()
            end
            if BNR.UI and BNR.UI.showNextNotice then
                BNR.UI:showNextNotice() -- the letters waited for this (no letter from an old copy)
            end
            return
        end
        BNR:after(1, tick)
    end
    self:after(1, tick)
    if self.UI and self.UI.refreshSyncTag then
        self.UI:refreshSyncTag()
    end
end

-- Something that changed my data (a newer raid, sign-up, place, history entry): the loading goes on.
-- (Not every message: when someone else logs in, what the guild sends them passes by me too - most of it I
-- have already, and it must not keep me "loading". Seen on 19 Dec: always the 90 s maximum.)
function BNR:syncHeard(id)
    local sync = self.sync
    if sync.state ~= "loading" then
        return
    end
    sync.quiet = 0
    sync.raids = sync.raids or {}
    if id and not sync.raids[id] then
        sync.raids[id] = true
        sync.raidCount = (sync.raidCount or 0) + 1
    end
end

-- the title bar's click: ask again (true when it did)
function BNR:syncAgain()
    if not IsInGuild() or self.testMode or self:isSyncing() or self:syncWait() > 0 then
        return false
    end
    self:requestSync()
    self:requestHistory()
    return true
end

function BNR:requestSync()
    if not IsInGuild() or self.testMode then
        if not self.sync.round and self.sync.state == "loading" then
            self.sync.state = "idle" -- (nothing to wait for)
        end
        return
    end
    self:syncStarted()
    if not self:askNew(1) then
        self.lastSync.way, self.lastSync.why = "old", "off"
        self:askOld()
    end
    self:sendMine()
end

-- the old way (before 1.2.0; every version answers it)
function BNR:askOld()
    -- only the raids still kept (not the old ones that are going anyway), soonest first: the message holds
    -- about 8; the ones left out are simply sent in full by whoever has them
    local list = {}
    for id, event in pairs(self.db.events) do
        if not ((event.time or 0) > 0 and self:isExpired(event)) then -- (long cancelled ones too: BNR:longCancelled)
            table.insert(list, event)
        end
    end
    local now = self:now()
    -- the raids still on first, then the cancelled ones (only space left over: the message holds about 6.
    -- A raid left out is sent in full by whoever has it - a cancelled one is a single message now)
    table.sort(list, function(a, b)
        local ca, cb = a.status == "deleted", b.status == "deleted"
        if ca ~= cb then
            return cb
        end
        local da, db = math.abs((a.time or 0) - now), math.abs((b.time or 0) - now)
        if da ~= db then
            return da < db
        end
        return tostring(a.id) < tostring(b.id)
    end)
    local parts, size = {}, 0
    for _, event in ipairs(list) do
        local rev, maxT, count = self:eventDigest(event)
        local part = ("%s,%d,%d,%d"):format(event.id, rev, maxT, count)
        if size + #part + 1 > 240 then
            break
        end
        table.insert(parts, part)
        size = size + #part + 1
    end
    local digest = table.concat(parts, ";")
    self:send("REQ", digest)
end

-- what you changed while the others were offline
function BNR:sendMine()
    for _, event in pairs(self.db.events) do
        if self:sameName(event.host, self:me()) and event.time > self:now() then
            self:sendEvent(event)
        end
        local mine = event.signups and event.signups[self:nameKey(self:me()) or ""]
        if mine and event.status ~= "deleted" and event.time > self:now() then
            self:sendSignup(event, mine)
        end
    end
end

function BNR:sendEventDump(event)
    self:sendEvent(event)
    if event.status == "deleted" then
        -- a cancelled raid: that it's cancelled is all anyone needs (its sign-ups and teams were sent in full
        -- before: 20-40 messages for nothing, at each login of each member)
        local rev, maxT, count = self:eventDigest(event)
        self:send("EOD", event.id, rev, maxT, count)
        return
    end
    for _, entry in pairs(event.signups or {}) do
        self:sendSignup(event, entry)
    end
    for key, place in pairs(event.assign or {}) do
        self:sendAssign(event, place.name or key, place)
    end
    local rev, maxT, count = self:eventDigest(event)
    self:send("EOD", event.id, rev, maxT, count)
end

-- One raid after the other: while the answers before it still wait, this one waits too. (Until 1.1.12 all raids
-- went into the queue at once; over LOW_MAX messages the first ones were dropped and never came.) Meanwhile
-- someone else may send it: then ours is cancelled (EV / EOD).
local DUMP_AGAIN, DUMP_TRIES = 3, 200 -- (seconds; about 10 minutes, e.g. in a dungeon: then given up)
function BNR:scheduleDump(id, delay, tries)
    self:schedule("EV" .. id, delay, function()
        local event = BNR:getEvent(id, true)
        if not event then
            return
        end
        if #BNR.outboxLow >= BNR.ANSWER_BUSY then
            if tries < DUMP_TRIES then
                BNR:scheduleDump(id, DUMP_AGAIN, tries + 1)
            end
            return
        end
        BNR:answering(function()
            BNR:sendEventDump(event)
        end)
    end)
end

BNR.comm.REQ = function(sender, digest)
    local theirs = {}
    for part in (digest or ""):gmatch("[^;]+") do
        local id, rev, maxT, count = strsplit(",", part)
        theirs[id] = { tonumber(rev) or 0, tonumber(maxT) or 0, tonumber(count) or 0 }
    end
    for id, event in pairs(BNR.db.events) do
        local rev, maxT, count = BNR:eventDigest(event)
        local other = theirs[id]
        local stale = (not other and BNR:longCancelled(event)) or ((event.time or 0) > 0 and BNR:isExpired(event))
        local behind = not other or rev > other[1] or maxT > other[2] or count > other[3]
        if event.status == "deleted" then
            -- a cancelled raid: only whether they know it's cancelled matters (the cancelling raised rev;
            -- its sign-ups aren't sent any more, so the counts would never match)
            behind = not other or rev > other[1]
        end
        if not stale and behind and #BNR.outboxLow < BNR.ANSWER_BUSY then
            BNR.net.answers = BNR.net.answers + 1
            local host = BNR:sameName(event.host, BNR:me())
            -- the raid's host answers first; the others wait longer and step back as soon as someone starts
            BNR:scheduleDump(id, host and (0.3 + math.random() * 0.7) or (3 + math.random() * 7), 0)
        end
    end
end

-- Someone else answered: stay quiet unless we still have more
BNR.comm.EOD = function(sender, id, rev, maxT, count)
    local event = BNR:getEvent(id, true)
    if not event then
        return
    end
    local myRev, myMaxT, myCount = BNR:eventDigest(event)
    if (tonumber(rev) or 0) >= myRev and (tonumber(maxT) or 0) >= myMaxT and (tonumber(count) or 0) >= myCount then
        BNR:cancelPending("EV" .. id)
        BNR:dropQueuedAnswers(id) -- someone else already sent it all
    end
end

---------------------------------------------------------------------------
-- Who has BNR RTR: everyone who ever sent us something. "PING name" asks one player right now;
-- their addon answers "PONG". (A raid's leader must have the addon.)
---------------------------------------------------------------------------
function BNR:sawAddon(name)
    local key = self:nameKey(name)
    if key then
        self.db.addonUsers = self.db.addonUsers or {}
        self.db.addonUsers[key] = self:now()
    end
end

-- when their addon was last heard (anything they sent, or gear their addon worked out); nil = never
function BNR:addonLastSeen(name)
    local key = self:nameKey(name)
    if not key then
        return nil
    end
    local seen = self.db.addonUsers and self.db.addonUsers[key]
    local gear = self.db.gear[key]
    local gearT = gear and gear.items and next(gear.items) and gear.t or nil
    if gearT and (not seen or gearT > seen) then
        seen = gearT
    end
    return seen
end

function BNR:hasAddon(name)
    local key = self:nameKey(name)
    if not key then
        return false
    end
    if self:sameName(name, self:me()) or self.testMode then
        return true
    end
    return (self.db.addonUsers and self.db.addonUsers[key]) ~= nil
        or (self.db.gear[key] and self.db.gear[key].items) ~= nil -- their addon sent their gear once
end

function BNR:pingAddon(name)
    local member = self:guildMember(name)
    if member and member.online and not self:hasAddon(name) then
        self:send("PING", name)
    end
end

BNR.comm.PING = function(sender, name)
    if BNR:sameName(BNR:normalizeName(name), BNR:me()) then
        BNR:send("PONG")
    end
end

BNR.comm.PONG = function()
    -- sawAddon already noted the sender; the editor shows the leader as fine now, the gear window "working"
    if BNR.UI.refreshEditor then
        BNR.UI:refreshEditor()
    end
    if BNR.UI.refreshGear then
        BNR.UI:refreshGear()
    end
end

BNR.comm.LD = function(sender, id, rev, list, continues, lasts)
    local event = BNR:getEvent(id, true)
    rev = tonumber(rev) or 0
    if not event or rev < (event.leadersRev or 0) then
        return
    end
    event.leadersRev = rev
    if continues and continues ~= "" then
        event.continues = continues
    end
    lasts = tonumber(lasts) -- (none from an older version or when not known there: what I have stays)
    if lasts and (lasts == 0 or (lasts >= 60 and lasts <= 360)) then
        event.lasts = math.floor(lasts)
    end
    event.leaders2 = {}
    local index = 0
    for name in ((list or "") .. ","):gmatch("([^,]*),") do
        index = index + 1
        event.leaders2[index] = BNR:normalizeName(name)
    end
    BNR:refreshAll()
end

---------------------------------------------------------------------------
-- New version: every addon says its version when it logs in ("VER 1.1.0"). Someone with an older one is
-- told once (chat line and a pop-up) that a new BNR RTR is out. Newer addons answer an older one, so a
-- member who logs in later still hears about it. Test builds ("-beta") never count.
---------------------------------------------------------------------------
local function versionParts(text)
    if type(text) ~= "string" or text:find("-", 1, true) then
        return nil -- a test build
    end
    local a, b, c = text:match("^(%d+)%.(%d+)%.?(%d*)$")
    if not a then
        return nil
    end
    return { tonumber(a), tonumber(b), tonumber(c) or 0 }
end

-- 1 when a is newer than b, -1 when older, 0 the same (nil: can't tell)
function BNR:compareVersions(a, b)
    local x, y = versionParts(a), versionParts(b)
    if not x or not y then
        return nil
    end
    for index = 1, 3 do
        if x[index] ~= y[index] then
            return x[index] > y[index] and 1 or -1
        end
    end
    return 0
end

function BNR:sendVersion()
    self.lastVersionSent = self:now()
    self:send("VER", self.version)
end

BNR.comm.VER = function(sender, version)
    -- who runs which version (to know when nobody needs the old way of catching up any more)
    local key = BNR:nameKey(sender)
    if key and type(version) == "string" and #version < 20 then
        BNR.db.versions = BNR.db.versions or {}
        BNR.db.versions[key] = version
    end
    local compare = BNR:compareVersions(version, BNR.version)
    if compare == 1 then
        -- the newest one heard of (shown next to my version, bottom right of the window)
        if not BNR.newestVersion or BNR:compareVersions(version, BNR.newestVersion) == 1 then
            BNR.newestVersion = version
            if BNR.UI and BNR.UI.refreshVersionTag then
                BNR.UI:refreshVersionTag()
            end
        end
        -- someone has a newer version: one line in the chat, at most once per session, however many
        -- newer versions are around (no pop-up)
        if not BNR.toldThisSession then
            BNR.toldThisSession = version
            BNR:print(BNR.T("|cffffd040A new version of BNR RTR is out: %s|r (you have %s). Update it in the CurseForge app."):format(version, BNR.version))
        end
        BNR:cancelPending("VER")
    elseif compare == -1 then
        -- an older one: answer it (one of us, a little later, not every minute)
        if BNR:now() - (BNR.lastVersionSent or 0) > 60 then
            BNR:schedule("VER", 2 + math.random() * 6, function()
                BNR:sendVersion()
            end)
        end
    elseif compare == 0 then
        BNR:cancelPending("VER") -- someone with my version already answered
    end
end

