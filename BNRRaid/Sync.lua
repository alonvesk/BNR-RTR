local _, BNR = ...

-- 1.2.0, the new way to catch up (SPEC-1.2.0.md; further down) and what it is built on:
--   packing: the same messages as before, joined, compressed by the game itself (C_EncodingUtil)
--   /rtr synctest: packs the biggest raid, sends it through the guild channel and reads it back
--     ZB id half bytes          every byte value there is: does the channel carry them all?
--     ZT id part count data     the packed raid in parts
--   Only the sender reads these (your own messages come back to you); every other version ignores them.

local T = function(text) return BNR.T(text) end

---------------------------------------------------------------------------
-- Packing
---------------------------------------------------------------------------
function BNR:canPack()
    local util = C_EncodingUtil
    return type(util) == "table" and type(util.CompressString) == "function" and type(util.DecompressString) == "function"
end

-- a message can't hold the byte 0: it is written 1 2, and 1 is written 1 1
local function escape(data)
    return (data:gsub("%c", { ["\0"] = "\1\2", ["\1"] = "\1\1" })) -- (other control characters stay)
end

-- nil: not something escape() wrote
local function unescape(data)
    local broken
    local out = data:gsub("\1(.?)", function(c)
        if c == "\1" then
            return "\1"
        elseif c == "\2" then
            return "\0"
        end
        broken = true
        return ""
    end)
    return not broken and out or nil
end

local function method()
    return Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate or 0
end

-- text -> what goes into messages (nil: this game can't)
function BNR:packText(text)
    if not self:canPack() then
        return nil
    end
    local ok, data = pcall(C_EncodingUtil.CompressString, text, method())
    if not ok or type(data) ~= "string" or data == "" then
        return nil
    end
    return escape(data)
end

-- and back (nil: broken)
function BNR:unpackText(data)
    if not self:canPack() or type(data) ~= "string" then
        return nil
    end
    local plain = unescape(data)
    if not plain then
        return nil
    end
    local ok, text = pcall(C_EncodingUtil.DecompressString, plain, method())
    return ok and type(text) == "string" and text or nil
end

-- the messages fn would send, without sending them
function BNR:captureMessages(fn)
    local list, was = {}, self.capturing
    self.capturing = list
    local ok, err = pcall(fn)
    self.capturing = was
    if not ok then
        error(err, 0)
    end
    return list
end

---------------------------------------------------------------------------
-- /rtr synctest
---------------------------------------------------------------------------
local PART = 225       -- bytes of data in one message (254 less the words in front)
local TEST_WAIT = 40   -- seconds before it gives up
local TEST_AGAIN = 30  -- seconds between two tests
local test

local function allBytes(half)
    local bytes = {}
    for value = half == 1 and 1 or 129, half == 1 and 128 or 255 do
        bytes[#bytes + 1] = string.char(value)
    end
    return table.concat(bytes)
end

-- the raid with the most messages: the hardest one
local function biggestRaid()
    local best, most
    for _, event in pairs(BNR.db.events or {}) do
        if event.status ~= "deleted" and (event.rev or 0) > 0 then
            local list = BNR:captureMessages(function() BNR:sendEventDump(event) end)
            if not most or #list > #most then
                best, most = event, list
            end
        end
    end
    return best, most
end

local function finish(text)
    test.done = true
    if test.timer then
        test.timer:Cancel()
    end
    BNR:print(text)
end

local function judge(timeUp)
    local came = 0
    for index = 1, test.count do
        came = came + (test.parts[index] and 1 or 0)
    end
    local bytesCame = test.bytes[1] and test.bytes[2]
    if not timeUp and not (bytesCame and came == test.count) then
        return -- more to come
    end
    -- which byte values didn't make it
    local bad = {}
    for half = 1, 2 do
        local sent, got = allBytes(half), test.bytes[half]
        if got and got ~= sent then
            for index = 1, #sent do
                if got:byte(index) ~= sent:byte(index) then
                    bad[#bad + 1] = tostring(sent:byte(index))
                    break -- (the first one: all after it may only be shifted)
                end
            end
            if #got ~= #sent then
                bad[#bad + 1] = #got .. "/" .. #sent
            end
        end
    end
    if came < test.count or not bytesCame then
        local total = test.count + 2
        local all = came + (test.bytes[1] and 1 or 0) + (test.bytes[2] and 1 or 0)
        return finish(T("|cffff6060Sync test: FAILED.|r Only %d of %d messages came back."):format(all, total))
    end
    if BNR:unpackText(table.concat(test.parts, "", 1, test.count)) ~= test.text then
        return finish(T("|cffff6060Sync test: FAILED.|r The data was changed on the way (%s)."):format(#bad > 0 and table.concat(bad, ", ") or "?"))
    end
    local seconds = math.max(0, (GetTime and GetTime() or 0) - test.started)
    finish(T("|cff40ff40Sync test: OK.|r %s: %d messages became %d (%d -> %d bytes), all came back right in %d seconds."):format(
        test.title, test.messages, test.count, #test.text, test.size, math.ceil(seconds))
        .. (#bad > 0 and (" [" .. table.concat(bad, ", ") .. "]") or ""))
end

-- my own message came back
function BNR:syncTestHeard(message)
    if not test or test.done then
        return
    end
    local id, half, bytes = message:match("^ZB\t(%d+)\t([12])\t(.*)$")
    if id then
        if tonumber(id) == test.id then
            test.bytes[tonumber(half)] = bytes
            judge()
        end
        return
    end
    local part, count, data
    id, part, count, data = message:match("^ZT\t(%d+)\t(%d+)\t(%d+)\t(.*)$")
    if id and tonumber(id) == test.id and tonumber(count) == test.count then
        test.parts[tonumber(part)] = data
        judge()
    end
end

function BNR:syncTest()
    if self.testMode or not IsInGuild() then
        return self:print(T("Sync test: join a guild and turn test mode off first (/rtr test)."))
    end
    if self:isBusy() then
        return self:print(T("Sync test: not in a fight or an instance. Try again outside."))
    end
    local now = GetTime and GetTime() or 0
    if test and (not test.done or now - test.started < TEST_AGAIN) then
        return self:print(T("Sync test: wait a little before the next one."))
    end
    if not self:canPack() then
        return self:print(T("|cffff6060Sync test: FAILED.|r This game has no built-in compression."))
    end
    local event, list = biggestRaid()
    if not event then
        return self:print(T("Sync test: there is no raid to try it with."))
    end
    local text = table.concat(list, "\n")
    local data = self:packText(text)
    if not data or self:unpackText(data) ~= text then
        return self:print(T("|cffff6060Sync test: FAILED.|r The game's compression doesn't give the same data back."))
    end
    local title = (event.title and event.title ~= "") and event.title or self:raidInfo(event.raid).name
    test = { id = math.random(1, 999999), started = now, text = text, size = #data, title = title, messages = #list,
        count = math.ceil(#data / PART), parts = {}, bytes = {} }
    self:print(T("Sync test: sending %d messages to the guild channel, please wait..."):format(test.count + 2))
    test.timer = C_Timer.NewTimer(TEST_WAIT, function()
        if not test.done then
            judge(true)
        end
    end)
    for half = 1, 2 do
        self:sendRaw(("ZB\t%d\t%d\t%s"):format(test.id, half, allBytes(half)))
    end
    for part = 1, test.count do
        self:sendRaw(("ZT\t%d\t%d\t%d\t"):format(test.id, part, test.count) .. data:sub((part - 1) * PART + 1, part * PART))
    end
end

---------------------------------------------------------------------------
-- Catching up the new way (1.2.0). All of these start with Z: older versions ignore them.
--   ZQ rid round part count data   "I just logged in": a packed summary of ALL my raids
--   ZA rid count                   "I answer that", in count messages (the others step back)
--   ZD rid part count data         the answer: only what is missing, packed
--   ZN rid                         "you have everything I have"
--   ZM rid who part,part           "these parts of who's answer got lost"
-- Nobody answers within a few seconds, or it goes wrong: the old way (REQ), as before 1.2.0.
-- An older version that asks gets the old answer; small live changes are always sent the old way.
---------------------------------------------------------------------------
local ROUNDS = 4       -- (up to 1.2.1 an asker stops at this round: then no list that is only "different" is sent)
local MOST_ROUNDS = 10 -- asked again as long as the answers bring something new, at most up to this round
local MOST_STALE = 2   -- ... and after this many answers that brought nothing (someone who is behind themself): done
local WAIT_ANSWER = 7  -- seconds after my question went out (over 8: a busy 1.1.12 ignores the old question)
local SPREAD = 2.8     -- those who could answer wait up to this long (crowdWait)
local WAIT_ECHO = 20   -- ... and for it to go out at all
local WAIT_OUT = 100   -- ... when my own messages in front of it, or the game, hold it back
local WAIT_FIRST, WAIT_PART = 20, 8
local MAX_PARTS = 60
local PACKED = { EV = true, LD = true, NT = true, SU = true, SN = true, AS = true } -- all an answer may hold

local ask          -- my own question going on
local asks = {}    -- [rid] = someone else's question

function BNR:newSyncOn()
    return self:canPack() and self.db ~= nil and self.db.settings.newSync ~= false -- (/rtr newsync off)
end

local function gone(event) -- not kept much longer
    return (event.time or 0) > 0 and BNR:isExpired(event)
end

-- cancelled, and its time is more than a day ago: nobody needs to hear of it, except who still has it open.
-- (28 Dec) It must stay in my question: left out, everyone who had missed the cancelling sent me the whole raid
-- at each login until the weekly reset ("still different"), and never learned it themself.
function BNR:longCancelled(event)
    return event.status == "deleted" and (event.rev or 0) > 0 and (event.time or 0) < self:now() - 86400
end

-- a number from a text; summed up over a raid it says "exactly these sign-ups and places"
local SIZE = 16777213
local function hash(text)
    local h = 5381
    for index = 1, #text do
        h = (h * 33 + text:byte(index)) % SIZE
    end
    return (h * h + h * 7 + 1) % SIZE
end

-- when a sign-up last changed (an answer comes without a new t)
local function signupStamp(entry)
    local t = entry.t or 0
    if entry.status ~= "cancelled" and (entry.answerT or 0) > t then
        t = entry.answerT
    end
    return t
end

-- everything in a raid: { stamp, hash, send }. Two lists: places "taken off the list" are apart, since
-- only an officer or the raid's leader may pass those on.
local function contents(event)
    local list, off = {}, {}
    for key, entry in pairs(event.signups or {}) do
        if not BNR:changedAfterEnd(event, entry.t) then
            local stamp = signupStamp(entry)
            list[#list + 1] = { stamp, hash("s" .. key .. ":" .. stamp), function() BNR:sendSignup(event, entry) end }
        end
    end
    for key, place in pairs(event.assign or {}) do
        if not BNR:changedAfterEnd(event, place.t) then
            local stamp = place.t or 0
            local to = (place.team == BNR.REJECTED or place.team == BNR.REMOVED) and off or list
            to[#to + 1] = { stamp, hash("a" .. key .. ":" .. stamp), function() BNR:sendAssign(event, place.name or key, place) end }
        end
    end
    return list, off
end

-- newest stamp, how many, sum of the hashes (upTo: only those not newer than that)
local function summary(list, upTo)
    local newest, count, sum = 0, 0, 0
    for _, item in ipairs(list) do
        if not upTo or item[1] <= upTo then
            newest, count, sum = math.max(newest, item[1]), count + 1, (sum + item[2]) % SIZE
        end
    end
    return newest, count, sum
end

-- one line per raid: id,rev (cancelled) or id,rev,newest,count,sum,newest,count,sum
function BNR:syncSummary()
    local lines = {}
    for id, event in pairs(self.db.events) do
        if not gone(event) then
            if event.status == "deleted" and (event.rev or 0) > 0 then
                lines[#lines + 1] = ("%s,%d"):format(id, event.rev)
            else
                local list, off = contents(event)
                local t, n, s = summary(list)
                local ot, on, os = summary(off)
                lines[#lines + 1] = ("%s,%d,%d,%d,%x,%d,%d,%x"):format(id, event.rev or 0, t, n, s, ot, on, os)
            end
        end
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end

local function readSummary(text)
    local theirs = {}
    for line in text:gmatch("[^\n]+") do
        local id, rev, t, n, s, ot, on, os = strsplit(",", line)
        if id and id ~= "" and tonumber(rev) then
            theirs[id] = { rev = tonumber(rev), cancelled = not t, t = tonumber(t) or 0, n = tonumber(n) or 0,
                s = tonumber(s or "0", 16) or 0, ot = tonumber(ot) or 0, on = tonumber(on) or 0, os = tonumber(os or "0", 16) or 0 }
        end
    end
    return theirs
end

-- the messages someone with that summary is missing
function BNR:syncMissing(theirs, round)
    local me = self:me()
    return self:captureMessages(function()
        for id, event in pairs(BNR.db.events) do
            local other = theirs[id] or { rev = -1, t = -1, n = -1, s = -1, ot = -1, on = -1, os = -1 }
            local rev = event.rev or 0
            if rev > 0 and not gone(event) and (theirs[id] or not BNR:longCancelled(event)) then
                if rev > other.rev then
                    BNR:sendEvent(event)
                end
                if event.status ~= "deleted" and not (other.cancelled and rev <= other.rev) then
                    local list, off = contents(event)
                    local t, n, s = summary(list)
                    if t ~= other.t or n ~= other.n or s ~= other.s then
                        -- first only what is newer than anything they have. When they ask again and it still isn't
                        -- the same, they miss something older: then this raid's whole list.
                        local newer = t > other.t
                        if newer or n > other.n or (t == other.t and n == other.n and round ~= ROUNDS) then
                            for _, item in ipairs(list) do
                                if not newer or item[1] > other.t then
                                    item[3]()
                                end
                            end
                        end
                    end
                    local ot, on, os = summary(off)
                    if on > 0 and os ~= other.os and (ot > other.ot or on > other.on)
                        and (BNR:canPlan(me) or BNR:isLeaderOf(event, me)) then
                        for _, item in ipairs(off) do
                            item[3]()
                        end
                    end
                end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Asking
---------------------------------------------------------------------------
local function wait(seconds, fn)
    if ask.timer then
        ask.timer:Cancel()
    end
    local mine = ask
    mine.timer = C_Timer.NewTimer(seconds, function()
        if ask == mine then
            fn()
        end
    end)
end

local function endAsk()
    if ask and ask.timer then
        ask.timer:Cancel()
    end
    ask = nil
    BNR.sync.quiet = 0
end

function BNR:isAsking()
    return ask ~= nil
end

local function oldWay(why)
    endAsk()
    BNR.lastSync.way, BNR.lastSync.why = "old", why
    BNR:askOld()
    BNR:syncTrouble(why) -- (tells the officers, unless nobody could answer: SyncReport.lua)
end

BNR.lastSync = { way = "none", messages = 0, changes = 0 }

-- (1.2.1; the guild's first real report, 24 Dec) My question didn't come back in time. In a dungeon or a fight the
-- game holds addon messages back, or hides them: no trouble, asked again as soon as I am out (checkFree, Core.lua).
local function notOut()
    local waiting = BNR:waitingToSend("ZQ\t")
    if BNR:isBusy() then
        BNR:waitingToSend("ZQ\t", true)
        endAsk()
        BNR.lastSync.way, BNR.lastSync.why = "none", "busy"
        BNR.missedComm = true
        if waiting > 0 then
            BNR.lastCatchUp = nil -- (it never went out: no need to keep 2 minutes between two questions)
        end
    elseif ask.waited < WAIT_OUT and (waiting > 0 or ask.waited == 0) then
        ask.waited = ask.waited + WAIT_ECHO -- it still waits in line; or it is just out (a loading screen...)
        wait(WAIT_ECHO, notOut)
    else
        BNR:waitingToSend("ZQ\t", true)
        oldWay("not sent")
    end
end

-- false: can't (the caller asks the old way)
function BNR:askNew(round, stale)
    if not self:newSyncOn() then
        return false
    end
    local data = self:packText(self:syncSummary() .. "\n")
    local count = data and math.ceil(#data / PART)
    if not data or count > MAX_PARTS then
        return false
    end
    if ask then
        endAsk()
    end
    if round == 1 then
        self.lastSync = { way = "asking", messages = 0, changes = 0 }
    end
    ask = { rid = tostring(math.random(1, 999999)), round = round, echoed = {}, count = count, packs = {}, again = 0, waited = 0, stale = stale or 0 }
    self:waitingToSend("ZQ\t", true) -- (one that never went out)
    wait(WAIT_ECHO, notOut)
    for part = 1, count do
        self:sendRaw(("ZQ\t%s\t%d\t%d\t%d\t"):format(ask.rid, round, part, count) .. data:sub((part - 1) * PART + 1, part * PART))
    end
    return true
end

-- my question came back to me: it is out, the others have it now
local function heardMyself(message)
    local rid, part = message:match("^ZQ\t(%d+)\t%d+\t(%d+)\t")
    if ask and rid == ask.rid and not ask.out then
        ask.echoed[tonumber(part)] = true
        for index = 1, ask.count do
            if not ask.echoed[index] then
                return
            end
        end
        ask.out = true
        if not next(ask.packs) then
            wait(WAIT_ANSWER, function() oldWay("no answer") end)
        end
    end
end

-- (31 Dec, the guild's reports of 30 Dec: 13 "parts lost" in one evening, six within 16 seconds while two teams were raiding)
-- The rest of the answer didn't come because I went into a dungeon or a fight, or the game hid messages meanwhile: no
-- trouble. Asked again once I am free (checkFree, Core.lua), still at most every 2 minutes.
local function heldBack()
    endAsk()
    BNR.lastSync.way, BNR.lastSync.why = "none", "busy"
    BNR.missedComm = true
    BNR:schedule("CATCHUP", math.max(5, 121 - (BNR:now() - (BNR.lastCatchUp or 0))), function()
        if BNR.missedComm and not ask and not BNR:isBusy() then
            BNR:catchUp()
        end
    end)
end

-- too long without a new part: ask for the lost ones (twice), then the old way
local function partsLate()
    local best, name, lost
    for who, pack in pairs(ask.packs) do
        local missing = {}
        for index = 1, pack.count do
            if not pack.parts[index] then
                missing[#missing + 1] = index
            end
        end
        if not best or #missing < #lost then
            best, name, lost = pack, who, missing
        end
    end
    if not best or ask.again >= 2 then
        if BNR:isBusy() or BNR.missedComm then
            return heldBack()
        end
        return oldWay("parts lost")
    end
    ask.again = ask.again + 1
    while #lost > 40 do
        table.remove(lost) -- (one message)
    end
    BNR:sendRaw(("ZM\t%s\t%s\t%s"):format(ask.rid, name, table.concat(lost, ",")))
    wait(WAIT_FIRST, partsLate)
end

local function take(who, pack)
    local text = BNR:unpackText(table.concat(pack.parts, "", 1, pack.count))
    if not text then
        return oldWay("broken")
    end
    local round, stale = ask.round, ask.stale
    endAsk()
    local last = BNR.lastSync
    last.way, last.from, last.messages = "new", who, last.messages + pack.count
    local before = BNR:syncSummary()
    local sample = {}
    BNR.unpacking = true -- (nobody else heard this in the old way: it cancels no answer to an older version)
    for line in text:gmatch("[^\n]+") do
        local fields = { strsplit("\t", line) }
        local kind = table.remove(fields, 1)
        if PACKED[kind] then
            last.changes = last.changes + 1
            if #sample < 5 then
                sample[#sample + 1] = kind .. " " .. table.concat(fields, " ", 1, math.min(#fields, 4))
            end
            local ok, err = pcall(BNR.comm[kind], who, unpack(fields))
            if not ok and geterrorhandler then
                geterrorhandler()(err)
            end
        end
    end
    BNR.unpacking = nil
    -- (26 Dec, the guild after a raid night: 34 people "still different") After an evening in raids everyone has
    -- missed something else, and four answers weren't enough: go on while they bring something. An answer that changes
    -- nothing comes from someone who is behind: no trouble of mine. What it was is kept, to look into.
    if BNR:syncSummary() == before then
        stale = stale + 1
        BNR.db.syncStale = { t = BNR:now(), who = who, round = round, lines = sample }
    end
    if stale >= MOST_STALE then
        return
    end
    if round < MOST_ROUNDS then
        BNR:askNew(round + (round == ROUNDS - 1 and 2 or 1), stale) -- (not round 4: 1.2.1 holds back then)
    else
        BNR:syncTrouble("still different")
    end
end

local function packOf(who, count)
    count = tonumber(count)
    if not count or count < 1 or count > MAX_PARTS then
        return nil
    end
    local pack = ask.packs[who]
    if not pack or pack.count ~= count then
        pack = { count = count, parts = {} }
        ask.packs[who] = pack
    end
    return pack
end

---------------------------------------------------------------------------
-- Answering
---------------------------------------------------------------------------
-- only someone who caught up themself, and hears everything now
function BNR:maySyncOthers()
    return self:newSyncOn() and not self.testMode and self.sync.state == "done" and not ask
        and not self.missedComm and not self:isBusy()
end

local function later(question, key, seconds, fn)
    if question[key] then
        question[key]:Cancel()
    end
    question[key] = C_Timer.NewTimer(seconds, function()
        question[key] = nil
        fn()
    end)
end

local function stepBack(question, key)
    if question[key] then
        question[key]:Cancel()
        question[key] = nil
    end
end

local function sendParts(rid, question, list)
    local data, count = question.data, question.dataCount
    for _, part in ipairs(list) do
        if data and part >= 1 and part <= count then
            BNR:sendRaw(("ZD\t%s\t%d\t%d\t"):format(rid, part, count) .. data:sub((part - 1) * PART + 1, part * PART), true)
        end
    end
end

-- 50-100 of us may be online: with an even random wait some 20 speak up before they hear the first one. Here
-- most wait long and only a few get a short wait, whatever the number online: the others hear them and keep still.
local function crowdWait()
    return SPREAD * math.log(1 + 147 * math.random()) / 5 -- (147 = e^5 - 1: 0 to SPREAD)
end
BNR.crowdWait = crowdWait -- (Bosses.lua too)

local function answer(rid, question)
    if not BNR:maySyncOthers() then
        return
    end
    local missing = BNR:syncMissing(question.theirs, question.round)
    if #missing == 0 then
        return
    end
    local data = BNR:packText(table.concat(missing, "\n"))
    local count = data and math.ceil(#data / PART)
    if not data or count > MAX_PARTS then
        return
    end
    question.data, question.dataCount = data, count
    BNR.net.answers = BNR.net.answers + 1
    BNR:sendRaw(("ZA\t%s\t%d"):format(rid, count))
    -- (a second: when two of us said so at once, one steps back)
    later(question, "sending", 1, function()
        local all = {}
        for part = 1, count do
            all[part] = part
        end
        sendParts(rid, question, all)
    end)
end

local function asked(rid, question)
    local text = BNR:unpackText(table.concat(question.parts, "", 1, question.count))
    if not text or not BNR:maySyncOthers() then
        return
    end
    question.theirs = readSummary(text)
    if #BNR:syncMissing(question.theirs, question.round) > 0 then
        later(question, "answer", 0.2 + crowdWait(), function() answer(rid, question) end)
    else
        later(question, "nothing", 2 + crowdWait(), function()
            if BNR:maySyncOthers() then
                BNR:sendRaw(("ZN\t%s"):format(rid))
            end
        end)
    end
end

---------------------------------------------------------------------------
-- Every message starting with Z comes here as it is (packed data may hold tabs)
---------------------------------------------------------------------------
function BNR:syncMessage(who, message, mine)
    if mine then
        heardMyself(message)
        self:syncTestHeard(message)
        return
    end
    if self.testMode or self:syncReportHeard(who, message) or not self:newSyncOn() then
        return
    end
    local kind, rid, rest = message:match("^(Z%u)\t(%d+)\t?(.*)$")
    if not kind then
        return
    end
    if kind == "ZQ" then
        local round, part, count, data = rest:match("^(%d+)\t(%d+)\t(%d+)\t(.*)$")
        round, part, count = tonumber(round), tonumber(part), tonumber(count)
        if not part or count < 1 or count > MAX_PARTS or part < 1 or part > count then
            return
        end
        local question = asks[rid]
        if not question or question.who ~= who then
            question = { who = who, round = round, count = count, parts = {} }
            asks[rid] = question
            C_Timer.NewTimer(180, function()
                if asks[rid] == question then
                    asks[rid] = nil
                end
            end)
        end
        question.parts[part] = data
        for index = 1, question.count do
            if not question.parts[index] then
                return
            end
        end
        if not question.theirs then
            asked(rid, question)
        end
        return
    end
    -- about my own question
    if ask and rid == ask.rid then
        if kind == "ZA" then
            if packOf(who, rest) then
                wait(WAIT_FIRST, partsLate)
            end
        elseif kind == "ZD" then
            local part, count, data = rest:match("^(%d+)\t(%d+)\t(.*)$")
            local pack = part and packOf(who, count)
            part = tonumber(part)
            if not pack or part < 1 or part > pack.count then
                return
            end
            pack.parts[part] = data
            for index = 1, pack.count do
                if not pack.parts[index] then
                    return wait(WAIT_PART, partsLate)
                end
            end
            take(who, pack)
        elseif kind == "ZN" and not next(ask.packs) then
            -- (a little longer: someone with more may be about to say so)
            wait(3, function()
                endAsk()
                BNR.lastSync.way = "new"
            end)
        end
        return
    end
    -- about someone else's question
    local question = asks[rid]
    if not question then
        return
    end
    if kind == "ZA" or kind == "ZD" then
        stepBack(question, "nothing")
        stepBack(question, "answer")
        if kind == "ZA" and (self:nameKey(who) or "") < (self:nameKey(self:me()) or "") then
            stepBack(question, "sending") -- both at once: the first name A-Z goes on
        end
    elseif kind == "ZN" then
        stepBack(question, "nothing")
    elseif kind == "ZM" then
        local name, list = rest:match("^([^\t]*)\t([%d,]+)$")
        if name and question.data and question.who == who and self:sameName(name, self:me()) then
            local parts = {}
            for part in list:gmatch("%d+") do
                parts[#parts + 1] = tonumber(part)
            end
            sendParts(rid, question, parts)
        end
    end
end
