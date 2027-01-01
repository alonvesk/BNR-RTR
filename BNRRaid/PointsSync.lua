local _, BNR = ...

-- (part 3 of SPEC-TAB-DIEM-ONYXIA.md) The loaded raids of "Big Raids", the same on every computer of the guild; what was
-- changed in them; who has the window open; the guild master's switch. Officers send and answer, everybody listens; what
-- comes from somebody who isn't an officer is not taken.
--   BRP  key week at sum part total data     a loaded raid, packed (also an answer)
--   BRQ  count sum switchT                   "I just logged in": what I have, in one number
--   BRS  count sum                           "the same as mine" (to an officer: they may load now)
--   BRL  on switchT by sum part total data   what I have: a line per raid (key, week, at, by), and the switch
--   BRG  key week,week,...                   please send these
--   BRV  key week open                       I have the window of that week open (1) / closed it (0)
--   BRO  on t                                the guild master's switch
--   BRT  key t name                          who leads that raid, from the guild master ("": themselves again)
--   BRDQ key since                           an officer without a noted kill: has anybody one after that moment?
--   BRDP key week at sum part total data     ... the people noted at the kill (from a raid's leader or an officer)
-- Of two versions of a week the one loaded last stays; in the same second the names decide, the same way everywhere.
-- The other one stays in the log. raid.log = { { t, by, "what", "what"... } }, a "what" being:
--   n;people;items (first loaded)  a;name / d;name (ticked / unticked)  i;item;winner;kind (added)  x;item;winner (taken off)
--   r (the week was taken off)
--   w;item;winner;kind;before;kind before (another winner or kind)  o;number (more changes than are kept)

local LINE = 254
local DAY, WEEK = 86400, 7 * 86400
local LATE = 600          -- a computer's clock may be this far ahead
local LOG_MOST, WHAT_MOST = 20, 14
local READY_AFTER = 30    -- nobody answers: an officer may load anyway
local BEAT, GONE = 240, 600
local KINDS = { MS = true, OS = true, SOLO = true, NONE = true }
local ROLES = { TANK = true, HEALER = true, DAMAGER = true }

local function hash(text)
    local h = 5381
    for index = 1, #text do
        h = (h * 33 + text:byte(index)) % 2147483647
    end
    return h
end

local function word(value) -- (as in the log and the packed lines: nothing that would break them, or colour the text)
    return (tostring(value == nil and "" or value):gsub("[%c|]", " "):gsub(";", ","))
end

local function active()
    return BNR.BIG_RAIDS and BNR.db ~= nil and BNR.db.bigRaids ~= nil
end

local function known(key)
    for _, big in ipairs(BNR.BIG_LIST) do
        if big.key == key then
            return true
        end
    end
end

-- which version of a raid
local function stamp(raid)
    return (raid.at or 0) .. "/" .. (BNR:nameKey(raid.by) or "")
end
BNR.bigStamp = stamp

local function newer(a, b)
    if (a.at or 0) ~= (b.at or 0) then
        return (a.at or 0) > (b.at or 0)
    end
    return (BNR:nameKey(a.by) or "") > (BNR:nameKey(b.by) or "")
end

local function weekNumber(raid)
    return tonumber(tostring(raid.id):match("%-(%d+)$"))
end

local function each(fn)
    for key, raids in pairs(BNR.db.bigRaids) do
        for _, raid in pairs(raids) do
            if weekNumber(raid) then
                fn(key, raid)
            end
        end
    end
end

local function digest()
    local count, sum = 0, 0
    each(function(key, raid)
        count = count + 1
        sum = (sum + hash(raid.id .. ":" .. stamp(raid))) % 2147483647
    end)
    return count, sum
end

---------------------------------------------------------------------------
-- The log
---------------------------------------------------------------------------
local function count(raid)
    local people = 0
    for _, person in pairs(raid.people or {}) do
        people = people + (person.here and 1 or 0)
    end
    return people, #(raid.loot or {})
end

-- (a raid loaded before there was a log)
local function logOf(raid)
    if raid.log and #raid.log > 0 then
        return raid.log
    end
    return { { t = raid.at or raid.time, by = raid.by or raid.leader or "?", ("n;%d;%d"):format(count(raid)) } }
end

local function mergeLogs(a, b)
    local list, have = {}, {}
    for _, log in ipairs({ logOf(a), logOf(b) }) do
        for _, entry in ipairs(log) do
            local id = entry.t .. "/" .. (BNR:nameKey(entry.by) or "")
            if not have[id] then
                have[id] = true
                list[#list + 1] = entry
            end
        end
    end
    table.sort(list, function(x, y)
        if x.t ~= y.t then
            return x.t < y.t
        end
        return x.by < y.by
    end)
    while #list > LOG_MOST do
        table.remove(list, 1)
    end
    return list
end

-- what a new version changed in the old one
local function changes(old, new)
    local list = {}
    if new.gone then
        return { "r" }
    elseif not old or old.gone then
        return { ("n;%d;%d"):format(count(new)) }
    end
    local names = {}
    for id, person in pairs(new.people) do
        local was = old.people[id]
        if (person.here or false) ~= (was and was.here or false) then
            names[#names + 1] = (person.here and "a;" or "d;") .. word(person.name)
        end
    end
    for id, was in pairs(old.people) do
        if was.here and not new.people[id] then
            names[#names + 1] = "d;" .. word(was.name)
        end
    end
    table.sort(names)
    local function winner(raid, item)
        local person = item.who and raid.people[item.who]
        return word(person and person.name or "")
    end
    -- the same item, winner and kind in both: nothing to say
    local gone = {}
    for _, item in ipairs(old.loot or {}) do
        gone[#gone + 1] = item
    end
    local added = {}
    for _, item in ipairs(new.loot or {}) do
        local found
        for index, was in ipairs(gone) do
            if was.n == item.n and was.who == item.who and was.kind == item.kind then
                found = index
                break
            end
        end
        if found then
            table.remove(gone, found)
        else
            added[#added + 1] = item
        end
    end
    for _, item in ipairs(added) do
        local text
        for index, was in ipairs(gone) do
            if was.n == item.n then
                text = table.concat({ "w", word(item.n), winner(new, item), item.kind or "", winner(old, was), was.kind or "" }, ";")
                table.remove(gone, index)
                break
            end
        end
        list[#list + 1] = text or table.concat({ "i", word(item.n), winner(new, item), item.kind or "" }, ";")
    end
    for _, item in ipairs(gone) do
        list[#list + 1] = table.concat({ "x", word(item.n), winner(old, item) }, ";")
    end
    for _, name in ipairs(names) do
        list[#list + 1] = name
    end
    if #list > WHAT_MOST then
        local more = #list - WHAT_MOST + 1
        for index = #list, WHAT_MOST, -1 do
            list[index] = nil
        end
        list[WHAT_MOST] = "o;" .. more
    end
    return list
end

-- a new version made here: its place in the log (old: the version it takes the place of)
function BNR:bigNote(raid, old)
    local entry = changes(old, raid)
    entry.t, entry.by = raid.at, raid.by
    raid.log = old and mergeLogs(old, { log = { entry } }) or { entry }
end

-- everything loaded and changed on a board, newest first: { t, by, week (nil: taken off), time, "what"... }
function BNR:bigLog(key)
    local list, weeks = {}, {}
    for week, raid in ipairs(self:bigRaids(key)) do
        weeks[raid] = week
    end
    for _, raid in pairs(self:bigStore(key)) do
        for _, entry in ipairs(logOf(raid)) do
            local line = { t = entry.t, by = entry.by, week = weeks[raid], time = raid.time }
            for index, what in ipairs(entry) do
                line[index] = what
            end
            list[#list + 1] = line
        end
    end
    table.sort(list, function(a, b)
        if a.t ~= b.t then
            return a.t > b.t
        end
        return a.time > b.time
    end)
    return list
end

---------------------------------------------------------------------------
-- A raid as text, and back. A noted kill goes the same way.
---------------------------------------------------------------------------
local function write(raid)
    local lines = { table.concat({ "R", raid.time, word(raid.leader), word(raid.by), raid.at or 0, raid.rev or 1, raid.size or "", raid.missing or "",
                                   word(raid.looter), raid.gone and 1 or "" }, "\t") }
    local ids, place = {}, {}
    for id in pairs(raid.people) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for index, id in ipairs(ids) do
        local person = raid.people[id]
        place[id] = index
        lines[#lines + 1] = table.concat({ "P", word(person.name), person.class or "", person.role or "", person.unsure and 2 or person.here and 1 or 0 }, "\t")
    end
    for _, item in ipairs(raid.loot or {}) do
        lines[#lines + 1] = table.concat({ "I", word(item.n), word(item.i), item.q or 4, item.kind or "", item.who and place[item.who] or "" }, "\t")
    end
    for _, entry in ipairs(raid.log or {}) do
        lines[#lines + 1] = table.concat({ "L", entry.t, word(entry.by), table.concat(entry, "\t") }, "\t")
    end
    return table.concat(lines, "\n")
end

local function filled(text)
    return text ~= nil and text ~= "" and text or nil
end

local function read(text)
    local raid, order = nil, {}
    for line in (text or ""):gmatch("[^\n]+") do
        local field = { strsplit("\t", (line:gsub("|", ""))) }
        if field[1] == "R" and not raid then
            raid = { time = tonumber(field[2]), leader = filled(field[3]), by = filled(field[4]), at = tonumber(field[5]), rev = tonumber(field[6]) or 1,
                     size = tonumber(field[7]), missing = tonumber(field[8]), looter = filled(field[9]), gone = field[10] == "1" or nil, people = {}, loot = {}, log = {} }
        elseif not raid then
            return nil
        elseif field[1] == "P" and #order < 100 then
            local id = BNR:nameKey(field[2])
            order[#order + 1] = id or false
            if id then
                raid.people[id] = { name = field[2], class = field[3] and field[3]:match("^%u+$"), role = ROLES[field[4]] and field[4] or nil,
                                    here = field[5] ~= "0" or nil, unsure = field[5] == "2" or nil }
            end
        elseif field[1] == "I" and #raid.loot < 60 then
            raid.loot[#raid.loot + 1] = { n = filled(field[2]) or "?", i = field[3] and field[3]:match("^item:[%d:%-]+$"), q = tonumber(field[4]) or 4,
                                          kind = KINDS[field[5]] and field[5] or nil, who = order[tonumber(field[6]) or 0] or nil }
        elseif field[1] == "L" and tonumber(field[2]) and field[3] and #raid.log < LOG_MOST then
            local entry = { t = tonumber(field[2]), by = field[3] }
            for index = 4, math.min(#field, 3 + WHAT_MOST) do
                entry[#entry + 1] = field[index]
            end
            table.insert(raid.log, entry)
        end
    end
    return raid and raid.time and raid.time > 0 and raid or nil
end
BNR.bigWrite, BNR.bigRead = write, read -- (for the tests)

-- data cut into messages of one kind (own: what I just did, before all answers)
local function sendPacked(head, text, own)
    local data = BNR:packText(text)
    if not data then
        return false
    end
    head = head .. "\t" .. hash(text)
    local size = LINE - #head - 9
    local total = math.ceil(#data / size)
    for part = 1, total do
        BNR:sendRaw(table.concat({ head, part, total, data:sub((part - 1) * size + 1, part * size) }, "\t"), not own)
    end
    return true
end

local parts = {}
-- the text, once all its parts are here and it is the one that was sent
local function collect(from, sum, part, total, ...)
    part, total = tonumber(part) or 0, tonumber(total) or 0
    if part < 1 or part > total or total > 60 then
        return nil
    end
    local open = parts[from]
    if not open or open.sum ~= sum or open.total ~= total then
        open = { sum = sum, total = total, have = 0 }
        parts[from] = open
    end
    if not open[part] then
        open[part] = table.concat({ ... }, "\t") -- (packed data may hold a tab)
        open.have = open.have + 1
    end
    if open.have < total then
        return nil
    end
    parts[from] = nil
    local text = BNR:unpackText(table.concat(open, "", 1, total))
    return text and tostring(hash(text)) == sum and text or nil
end

---------------------------------------------------------------------------
-- Sending and taking a raid
---------------------------------------------------------------------------
local function idOf(key, week)
    return key .. "-" .. week
end

local function sendRaid(key, raid, own)
    local head = table.concat({ "BRP", key, weekNumber(raid), raid.at or 0 }, "\t")
    if own then
        BNR:waitingToSend(table.concat({ "BRP", key, weekNumber(raid), "" }, "\t"), true) -- (an older version still waiting)
    end
    sendPacked(head, write({ time = raid.time, leader = raid.leader, by = raid.by, at = raid.at, rev = raid.rev, people = raid.people, loot = raid.loot, gone = raid.gone,
                             log = logOf(raid) }), own)
end

-- I loaded it: to everybody
function BNR:bigTell(key, raid)
    if active() and not self.testMode and weekNumber(raid) then
        sendRaid(key, raid, true)
    end
end

local function answerRaid(key, id, wait)
    BNR:schedule("BRA" .. id, wait + BNR.crowdWait(), function()
        local raid = BNR.db.bigRaids[key] and BNR.db.bigRaids[key][id]
        if raid then
            sendRaid(key, raid)
        end
    end)
end

local asked = {}  -- [id] = when somebody asked for it last
local wanted = {} -- [id] = at: on its way to me

local function have(key, id, at)
    local raid = BNR.db.bigRaids[key] and BNR.db.bigRaids[key][id]
    return raid ~= nil and (raid.at or 0) >= at
end

-- (1 Jan: of more than 18 weeks the rest was never asked for) The newest weeks first, 18 in one message, the rest a little later
local function askFor(key, ids)
    table.sort(ids, function(a, b) return (tonumber(a:match("%-(%d+)$")) or 0) > (tonumber(b:match("%-(%d+)$")) or 0) end)
    local weeks, rest = {}, {}
    for _, id in ipairs(ids) do
        if GetTime() - (asked[id] or -100) > 40 then
            if #weeks < 18 then
                asked[id] = GetTime()
                weeks[#weeks + 1] = id:match("%-(%d+)$")
            else
                rest[#rest + 1] = id
            end
        end
    end
    if #weeks > 0 then
        BNR:send("BRG", key, table.concat(weeks, ","))
    end
    if #rest > 0 then
        BNR:after(10, function()
            local still = {}
            for _, id in ipairs(rest) do
                if wanted[id] and not have(key, id, wanted[id]) then
                    still[#still + 1] = id
                end
            end
            askFor(key, still)
        end)
    end
end

-- a version came: it takes the place of mine when it was loaded later. True: it did
function BNR:bigTake(key, raid)
    local store = self.db.bigRaids
    store[key] = store[key] or {}
    local old = store[key][raid.id]
    if not old then -- (the same lockout week under another number: a clock change in between)
        for _, one in pairs(store[key]) do
            if math.abs((weekNumber(one) or 0) - weekNumber(raid)) < DAY then
                old = one
            end
        end
    end
    if old then
        local log = mergeLogs(old, raid)
        if not newer(raid, old) then
            old.log = log
            return false
        end
        raid.log = log
        store[key][old.id] = nil
    end
    store[key][raid.id] = raid
    return true
end

local function arrived()
    if next(wanted) == nil and BNR.bigSync == "wait" then
        BNR.bigSync = "done"
    end
    BNR:refreshAll()
end

BNR.comm.BRP = function(sender, key, week, at, sum, ...)
    week, at = tonumber(week), tonumber(at)
    if not active() or not known(key) or not week or not at or at > BNR:now() + LATE or not BNR:isOfficer(sender) then
        return
    end
    local id = idOf(key, week)
    local mine = BNR.db.bigRaids[key] and BNR.db.bigRaids[key][id]
    if mine and at >= (mine.at or 0) then
        BNR:cancelPending("BRA" .. id) -- (as good as mine: I needn't)
    end
    local from = "BRP" .. BNR:nameKey(sender) .. id
    if not have(key, id, at) then
        -- a part gets lost: ask for it
        BNR:schedule("BRW" .. id, 25 + (tonumber((select(2, ...))) or 0) * 1.5 + BNR.crowdWait(), function()
            parts[from] = nil
            if not have(key, id, at) then
                askFor(key, { id })
            end
        end)
    end
    local raid = read(collect(from, sum, ...))
    if not raid or raid.at ~= at or math.abs(raid.time - week) > WEEK + DAY or raid.time > BNR:now() + DAY then
        return
    end
    raid.id, raid.size, raid.missing, raid.looter = id, nil, nil, nil
    if wanted[id] and at >= wanted[id] then
        wanted[id] = nil
    end
    BNR:bigTake(key, raid)
    BNR:cancelPending("BRW" .. id)
    arrived()
end

BNR.comm.BRG = function(_, key, weeks)
    if not active() or not known(key) then
        return
    end
    local mayAnswer = BNR:isOfficer(BNR:me()) and BNR:canPack()
    for week in (weeks or ""):gmatch("%d+") do
        local id = idOf(key, week)
        asked[id] = GetTime()
        if mayAnswer and have(key, id, 0) then
            answerRaid(key, id, 0.3)
        end
    end
end

---------------------------------------------------------------------------
-- Logged in: what did I miss?
---------------------------------------------------------------------------
-- who leads the raid: taken when it is newer than mine (after the guild master's own message, or passed on by an officer)
local function leaderIn(key, t, name, by)
    t = tonumber(t) or 0
    local mine = BNR.db.bigLeader[key or ""]
    if known(key) and t > (mine and mine.t or 0) and t <= BNR:now() + LATE then
        BNR.db.bigLeader[key] = { name = filled(name) and BNR:normalizeName(name), t = t, by = by }
        BNR:refreshAll()
    end
end

local function leadersAt() -- the newest choice I know of
    local t = 0
    for _, one in pairs(BNR.db.bigLeader) do
        t = math.max(t, one.t or 0)
    end
    return t
end

local askedAt
local viewers = {} -- [nameKey] = { name, key, week, t }: who has the window of a week open (below)

local function otherOfficer()
    local me = BNR:nameKey(BNR:me())
    for id, member in pairs(BNR.guild) do
        if id ~= me and member.online and BNR:isOfficer(member.name) then
            return true
        end
    end
    return false
end

function BNR:bigAsk()
    if not active() or self.testMode or not IsInGuild() or not self:canPack() then
        return
    end
    askedAt = GetTime()
    if self.bigSync ~= "done" then
        self.bigSync = "wait"
        self:after(READY_AFTER + 1, function() BNR:refreshAll() end)
    end
    local many, sum = digest()
    self:send("BRQ", many, sum, self.db.bigSwitch.t or 0, leadersAt())
end

-- an officer has the guild's newest data (or there is nobody to get it from)
function BNR:bigReady()
    if self.testMode or self.bigSync == "done" or not self:canPack() or not IsInGuild() then
        return true
    end
    if askedAt then
        return GetTime() - askedAt > READY_AFTER or not otherOfficer()
    end
    return not otherOfficer()
end

local function switchIn(on, t, by)
    t = tonumber(t) or 0
    if t > (BNR.db.bigSwitch.t or 0) and t <= BNR:now() + LATE then
        BNR.db.bigSwitch = { on = on == "1", t = t, by = by }
        BNR:refreshAll()
    end
end

BNR.comm.BRQ = function(sender, many, sum, switchT, leaderT)
    viewers[BNR:nameKey(sender) or ""] = nil -- (logged in, or /reload: no window open)
    if not active() or not BNR:isOfficer(BNR:me()) or not BNR:canPack() or BNR.testMode then
        return
    end
    local mine, mySum = digest()
    local switch = BNR.db.bigSwitch
    if mine == tonumber(many) and mySum == tonumber(sum) and (switch.t or 0) <= (tonumber(switchT) or 0)
        and leadersAt() <= (tonumber(leaderT) or 0) then
        if BNR:isOfficer(sender) then
            BNR:schedule("BRS", 0.3 + BNR.crowdWait(), function() BNR:send("BRS", digest()) end)
        end
        return
    end
    BNR:schedule("BRL", 0.3 + BNR.crowdWait(), function()
        local lines = { "1" }
        each(function(key, raid)
            lines[#lines + 1] = table.concat({ key, weekNumber(raid), raid.at or 0, BNR:nameKey(raid.by) or "" }, "\t")
        end)
        for key, one in pairs(BNR.db.bigLeader) do -- (no week in it: earlier versions skip the line)
            lines[#lines + 1] = table.concat({ "#L", key, one.t or 0, word(one.name), word(one.by) }, "\t")
        end
        local now = BNR.db.bigSwitch
        sendPacked(table.concat({ "BRL", now.on and 1 or 0, now.t or 0, word(now.by) }, "\t"), table.concat(lines, "\n"))
    end)
end

BNR.comm.BRS = function(sender, many, sum)
    if not active() or not BNR:isOfficer(sender) then
        return
    end
    local mine, mySum = digest()
    if mine == tonumber(many) and mySum == tonumber(sum) then
        BNR:cancelPending("BRS")
        if BNR.bigSync == "wait" then
            arrived()
        end
    end
end

BNR.comm.BRL = function(sender, on, switchT, by, sum, ...)
    if not active() or not BNR:isOfficer(sender) then
        return
    end
    BNR:cancelPending("BRL") -- (what I have and they don't goes out below)
    local text = collect("BRL" .. BNR:nameKey(sender), sum, ...)
    if not text then
        return
    end
    switchIn(on, switchT, filled(by))
    local theirs, missing = {}, {}
    for line in text:gmatch("[^\n]+") do
        local key, week, at, who, by = strsplit("\t", line)
        if key == "#L" then
            leaderIn(week, at, who, by)
        end
        week, at = tonumber(week), tonumber(at)
        if known(key) and week and at and at <= BNR:now() + LATE then
            local id = idOf(key, week)
            local raid = { at = at, by = who }
            theirs[id] = raid
            local mine = BNR.db.bigRaids[key] and BNR.db.bigRaids[key][id]
            if not mine or newer(raid, mine) then
                missing[key] = missing[key] or {}
                table.insert(missing[key], id)
                wanted[id] = at
            end
        end
    end
    for key, ids in pairs(missing) do
        BNR:schedule("BRG" .. key, 0.3 + BNR.crowdWait(), function()
            local still = {}
            for _, id in ipairs(ids) do
                if wanted[id] and not have(key, id, wanted[id]) then
                    still[#still + 1] = id
                end
            end
            askFor(key, still)
        end)
    end
    if BNR:isOfficer(BNR:me()) and BNR:canPack() and not BNR.testMode then
        each(function(key, raid)
            if not theirs[raid.id] or newer(raid, theirs[raid.id]) then
                answerRaid(key, raid.id, 2)
            end
        end)
    end
    if next(missing) == nil then
        arrived()
    end
end

local started
local function begin(tries)
    if not active() then
        return
    end
    if next(BNR.guild) == nil and tries > 0 then -- (who is an officer isn't known yet)
        BNR:after(10, function() begin(tries - 1) end)
        return
    end
    if not BNR.testMode and BNR:isGuildMaster() then -- (nobody may have been there when I picked)
        for key, one in pairs(BNR.db.bigLeader) do
            if BNR:sameName(one.by, BNR:me()) then
                BNR:send("BRT", key, one.t, one.name or "")
            end
        end
    end
    BNR:bigAsk()
end
BNR:on("PLAYER_ENTERING_WORLD", function()
    if BNR.BIG_RAIDS and not started then
        started = true
        BNR:after(12 + math.random() * 6, function() begin(6) end)
    end
end)

-- the tab is opened: again, at most every 10 minutes (something may have been lost); for the first time when the tab was
-- turned on after I logged in
function BNR:bigOpened()
    if not askedAt or GetTime() - askedAt > 600 then
        self:bigAsk()
    end
    self:bigAskDraft()
end

---------------------------------------------------------------------------
-- The guild master's switch: off until they turn it on. In the beta the tab is always there (BIG_ALWAYS).
---------------------------------------------------------------------------
function BNR:isGuildMaster(name)
    if name == nil or self:sameName(name, self:me()) then
        return self.testMode or IsInGuild() and IsGuildLeader and IsGuildLeader() and true or false
    end
    local member = self:guildMember(name)
    return member ~= nil and member.rankIndex == 0
end

function BNR:bigIsOn()
    if self.testMode then
        return self.testBigOn and true or false
    end
    return self.db and self.db.bigSwitch and self.db.bigSwitch.on and true or false
end

-- is the tab there for me?
function BNR:bigShown()
    return self.BIG_RAIDS and (self.BIG_ALWAYS or self.testMode or self:bigIsOn() or self:isGuildMaster()) and true or false
end

function BNR:bigSwitch(on)
    if not self:isGuildMaster() then
        return
    end
    if self.testMode then
        self.testBigOn = on and true or false
    else
        self.db.bigSwitch = { on = on and true or false, t = math.max(self:now(), (self.db.bigSwitch.t or 0) + 1), by = self:me() }
        self:send("BRO", on and 1 or 0, self.db.bigSwitch.t)
    end
    self:refreshAll()
end

BNR.comm.BRO = function(sender, on, t)
    if active() and BNR:isGuildMaster(sender) then
        switchIn(on, t, sender)
    end
end

---------------------------------------------------------------------------
-- Who leads the guild's raid (user, 1 Jan): only a name for everybody to see, it changes nothing else. The guild master,
-- or whom they pick.
---------------------------------------------------------------------------
function BNR:bigLeader(key)
    local one = (self.testMode and (self.testBigLeader or {}) or self.db.bigLeader)[key]
    if one and one.name and (self.testMode or next(self.guild) == nil or self:guildMember(one.name)) then
        return one.name
    end
    for _, member in pairs(self.guild) do
        if member.rankIndex == 0 then
            return member.name
        end
    end
    return IsInGuild() and IsGuildLeader and IsGuildLeader() and self:me() or nil
end

-- name nil: the guild master again
function BNR:bigSetLeader(key, name)
    if not self:isGuildMaster() or not known(key) then
        return
    end
    if self.testMode then
        self.testBigLeader = { [key] = { name = name } }
    else
        local mine = self.db.bigLeader[key]
        self.db.bigLeader[key] = { name = name, t = math.max(self:now(), (mine and mine.t or 0) + 1), by = self:me() }
        self:send("BRT", key, self.db.bigLeader[key].t, name or "")
    end
    self:refreshAll()
end

BNR.comm.BRT = function(sender, key, t, name)
    if active() and BNR:isGuildMaster(sender) then
        leaderIn(key, t, name, sender)
    end
end

---------------------------------------------------------------------------
-- Who has the window of a week open
---------------------------------------------------------------------------
local mine, told   -- what I have open; what I last said

local function same(a, b)
    return a ~= nil and b ~= nil and a.key == b.key and math.abs(a.week - b.week) < DAY
end

local function sayOpen()
    BNR:schedule("BRV", 1, function()
        if mine then
            BNR:send("BRV", mine.key, mine.week, 1)
        elseif told then
            BNR:send("BRV", told.key, told.week, 0)
        end
        told = mine
    end)
end

-- draft nil: closed
function BNR:bigViewing(draft)
    if not active() or self.testMode then
        mine = nil
        return
    end
    local now = draft and { key = draft.key, week = self:bigWeekOf(draft.time) } or nil
    if now == nil and mine == nil or same(now, mine) then
        return
    end
    mine = now
    sayOpen()
end

BNR:whenLoaded(function()
    C_Timer.NewTicker(BEAT, function()
        if mine then
            sayOpen()
        end
    end)
end)

BNR.comm.BRV = function(sender, key, week, open)
    if not active() or not BNR:isOfficer(sender) then
        return
    end
    local id = BNR:nameKey(sender)
    local new = open == "1" and tonumber(week) and { name = sender, key = key, week = tonumber(week), t = BNR:now() } or nil
    if new and same(new, mine) and not same(new, viewers[id]) then
        sayOpen() -- (they don't know of me yet)
    end
    viewers[id] = new
    if mine then
        BNR:refreshAll()
    end
end

-- the names of the others who have the same week open
function BNR:bigOthers(draft)
    local list = {}
    if self.testMode then
        return list
    end
    local now = { key = draft.key, week = self:bigWeekOf(draft.time) }
    for _, one in pairs(viewers) do
        local member = self:guildMember(one.name)
        if same(one, now) and self:now() - one.t < GONE and (not member or member.online) then
            list[#list + 1] = one.name
        end
    end
    table.sort(list)
    return list
end

---------------------------------------------------------------------------
-- An officer who wasn't in the raid: the people noted at the kill, from the computer of its leader or of another officer
---------------------------------------------------------------------------
local askedDraft

function BNR:bigAskDraft()
    if not active() or self.testMode or not IsInGuild() or not self:canPack() or not self:isOfficer(self:me())
        or askedDraft and GetTime() - askedDraft < 120 then
        return
    end
    for _, big in ipairs(self.BIG_LIST) do
        if not self:bigDraft(big.key) then
            askedDraft = GetTime()
            local raids = self:bigRaids(big.key)
            self:send("BRDQ", big.key, #raids > 0 and raids[#raids].time or 0)
        end
    end
end

BNR.comm.BRDQ = function(sender, key, since)
    if not active() or BNR.testMode or not known(key) or not BNR:isOfficer(sender) or not BNR:canPack() then
        return
    end
    local draft = BNR:bigDraft(key)
    if not draft or draft.open or draft.from or draft.time <= (tonumber(since) or 0) or draft.time < BNR:now() - 2 * WEEK then
        return
    end
    BNR:schedule("BRD" .. key, BNR:sameName(draft.leader, BNR:me()) and 0.2 or 1.5 + BNR.crowdWait(), function()
        if BNR.db.bigDrafts[draft.id] == draft then
            sendPacked(table.concat({ "BRDP", key, BNR:bigWeekOf(draft.time), draft.time }, "\t"), write({ time = draft.time, leader = draft.leader, by = draft.by,
                size = draft.size, missing = draft.missing, looter = draft.looter, people = draft.people }))
        end
    end)
end

BNR.comm.BRDP = function(sender, key, week, at, sum, ...)
    if not active() or not known(key) or not (BNR:canPlan(sender) or BNR:leadsAnyRaid(sender)) then
        return
    end
    BNR:cancelPending("BRD" .. key)
    local text = collect("BRDP" .. BNR:nameKey(sender), sum, ...)
    if not text or not BNR:isOfficer(BNR:me()) or BNR.testMode or BNR:bigDraft(key) then
        return
    end
    local draft, now = read(text), BNR:now()
    if not draft or draft.time > now + LATE or draft.time < now - 2 * WEEK or next(draft.people) == nil then
        return
    end
    for id, person in pairs(draft.people) do
        person.guest = not BNR:guildMember(person.name) or nil
    end
    draft.id, draft.key, draft.week, draft.from = key .. "-" .. draft.time, key, BNR:bigWeekOf(draft.time), sender
    draft.loot, draft.log, draft.at, draft.rev = nil, nil, nil, nil
    BNR.db.bigDrafts[draft.id] = draft
    if BNR.UI.bigDraftCame then
        BNR.UI:bigDraftCame()
    end
    BNR:refreshAll()
end
