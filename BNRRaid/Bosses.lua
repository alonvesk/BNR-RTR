local _, BNR = ...

-- (1.2.1, user, 23 Dec: SPEC-DANH-SACH-BOSS.md) The raid page's "Boss list" tab: the data.
-- The team's progress = its leader's lockout (Lockouts.lua), compared boss by boss with the viewer's own.
-- Only a warning: nobody is kept from signing up. No data = "unknown", never "not killed".
--
-- Since 1.1.11 a member dropped everyone else's lockouts. Now they keep the leaders' of the raids planned, and
-- pass them on: a leader is often offline when someone looks.
--   LRQ leader t eventID   "the tab is open: who has this leader's lockouts newer than t (0 = I have none)?"
--                          eventID: an ended raid whose result I lack ("" = none)
--   LR0 leader t count     passed on: like LK0 / LK, about someone else
--   LR  leader t raidID expires total raidKey gameName bosses kills
--   BE  eventID t 1,2,5    the bosses down when that raid ended (from its leader, or passed on)
-- Older versions ignore all of these; their own LK0 / LK (every login, every kill) are heard as before.

-- The bosses in the GAME's own order (what GetSavedInstanceEncounterInfo counts by; not the Dungeon Journal
-- addon's). Seen in real lockouts of the guild, 24 Dec: Barrow 1-7, Hyjal 1-10, Onyxia. Hyjal 11-13: from the
-- encounter ids (3337-3349, the same order as 1-10 seen). Barrow 8: Sonya; Umbrinoth is a hidden boss, not in the
-- lockout (user, 24 Dec). The name the game gives always goes first.
BNR.BOSSES = {
    BARROW = { "Chillhowl", "Well of Sorrow", "Amethrax", "Khalith the Dreadspinner", "Elder Tangleclaw",
        "Torment of the Sayaad", "Del'lynar Songwood", "Sonya Darkhallow" },
    HYJAL = { "Bandalar, Summit Guardian", "Old Gloomlurker", "Time-Lost Battalion", "Sylvestris and Stormwraith",
        "Priestess of the Eclipse", "The Restoration of Ala'ro", "Tracker Stillwind", "Ancient of Decay",
        "Gharalis the Abyssal", "Kathris the Haunted", "Council of Thorns", "Nythus the Dreambound", "The Wild King" },
    ONYXIA = { "Onyxia" },
}
-- Hidden bosses: no lockout has them, so nobody can tell who killed them. A dimmed row after the others, not counted.
BNR.HIDDEN_BOSSES = {
    BARROW = { "Umbrinoth" },
}
-- Their looks (creature display ids, the same order): the game draws the portraits, no picture of ours.
BNR.BOSS_FACES = {
    BARROW = { 141938, 144287, 144670, 144154, 145087, 105317, 142070, 142071 },
    HYJAL = { 136071, 140148, 136165, 140306, 136065, 138023, 136167, 137771, 138177, 136184, 136168, 137726, 136172 },
    ONYXIA = { 8570 },
    Umbrinoth = 144614,
}

local ASK_AGAIN = 300  -- seconds before the same leader is asked about again
local ASK_LATER = 1800 -- ... when I have something of this week already
local ASK_WAIT = 10    -- ... and until "nobody knows" is said
local SNAP_LATE = 1800 -- the leader's addon writes down the result up to this long after the end
local SEEN_FIRST = 600 -- what a leader sends soon after a kill may have been read before it: what I saw goes first

local WEEK = 7 * 86400

local asked = {}       -- [leaderKey .. eventID] = when
local loadedAt = 0

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------
-- a lockout of mine lists every boss of the raid, killed or not, in the game's language: kept
function BNR:learnBossName(raidKey, index, name)
    if not raidKey or not self.BOSSES[raidKey] or type(name) ~= "string" or name == "" or self.testMode then
        return
    end
    local names = self.db.bossNames
    names[raidKey] = names[raidKey] or {}
    names[raidKey][index] = name
end

---------------------------------------------------------------------------
-- Whose lockouts are kept (Lockouts.lua asks)
---------------------------------------------------------------------------
function BNR:leadsAnyRaid(name)
    for _, event in pairs(self:store()) do
        if type(event) == "table" and event.status ~= "deleted" and (event.rev or 0) > 0 and not self:isExpired(event)
            and self:isLeaderOf(event, name) then
            return true
        end
    end
    return false
end

-- where the team's progress comes from: this raid's leader, and the days it continues in this lockout week when
-- another one led them. { name, day (nil: this raid) }
local function sourcesFor(event, team)
    local now = BNR:leaderOf(event, team)
    local list, seen = { { name = now } }, { [BNR:nameKey(now or "") or ""] = true }
    local last = BNR:lastWeeklyReset()
    for _, day in ipairs(BNR:chainOf(event)) do
        if day.id == event.id then
            break
        end
        local name = (day.time or 0) >= last and day.status ~= "deleted" and BNR:leaderOf(day, BNR:isTeam(day, team) and team or 1)
        local key = name and BNR:nameKey(name)
        if key and not seen[key] then
            seen[key] = true
            list[#list + 1] = { name = name, day = day }
        end
    end
    return list
end

-- the bosses down when a raid ended (one team only: its leader writes it)
local function resultOf(event)
    return not BNR.testMode and BNR:teamCount(event) == 1 and BNR:isEnded(event) and BNR.db.bossEnds[event.id] or nil
end

-- all of it came (a message can get lost: then it is "unknown", never "not killed")
local function whole(entry)
    if not entry then
        return false
    end
    local got = 0
    for _, raid in pairs(entry.raids or {}) do
        got = got + 1
        local kills = 0
        for _ in pairs(raid.killed or {}) do
            kills = kills + 1
        end
        if kills < (raid.kills or 0) then
            return false
        end
    end
    for id in pairs(entry.gone or {}) do
        if not entry.raids[id] then
            got = got + 1
        end
    end
    return got >= (entry.count or 0)
end

---------------------------------------------------------------------------
-- (25 Dec) A boss killed while the leader stood next to me: it is in their lockout too, whether their addon could
-- tell the guild yet or not (the game refuses messages during fights). What they send later (SEEN_FIRST) goes first.
---------------------------------------------------------------------------
local function seenWith(leader, raidKey, since, upTo)
    local raids = not BNR.testMode and BNR.db.teamKills[BNR:nameKey(leader or "") or ""]
    local list, last, newest = {}, BNR:lastWeeklyReset(), 0
    for index, t in pairs(raids and raids[raidKey] or {}) do
        if t >= last and t + SEEN_FIRST > (since or 0) and t <= (upTo or t) then
            list[index] = true
            newest = math.max(newest, t)
        end
    end
    return list, newest
end

local function plain(ok, value)
    return ok and not (issecretvalue and issecretvalue(value)) and value or nil
end

BNR:on("ENCOUNTER_END", function(id, name, _, _, success)
    if BNR.testMode or not BNR.db or not (success == 1 or success == true) or not UnitIsVisible or not IsInRaid or not IsInGroup() then
        return
    end
    local raidKey = BNR:lootPlace()
    local index = raidKey and BNR.BOSSES[raidKey] and BNR:lootBoss(raidKey, id, name) or 0
    if index < 1 or index >= BNR.LOOT_HIDDEN then
        return
    end
    for at = 1, GetNumGroupMembers() do
        local unit = (IsInRaid() and "raid" or "party") .. at
        local who = plain(pcall(BNR.unitFullName, BNR, unit))
        if who and not BNR:sameName(who, BNR:me()) and plain(pcall(UnitIsVisible, unit)) and BNR:leadsAnyRaid(who) then
            local key = BNR:nameKey(who)
            local raids = BNR.db.teamKills[key] or {}
            BNR.db.teamKills[key] = raids
            raids[raidKey] = raids[raidKey] or {}
            raids[raidKey][index] = BNR:now()
        end
    end
    BNR:refreshAll()
end)

-- (user, 28 Dec: Hyjal of 23 Dec, before results were kept, showed the 12/13 of the days after it) Has the team raided
-- on since this raid ended? Then the leader's lockout of now says nothing about it.
local function raidedOn(event, leader)
    local key, now = BNR:raidInfo(event.raid).key, BNR:now()
    for _, other in pairs(BNR:store()) do
        if type(other) == "table" and other.id ~= event.id and other.status ~= "deleted" and (other.rev or 0) > 0
            and BNR:raidInfo(other.raid).key == key and (other.time or 0) > (event.time or 0) and other.time <= now
            and (other.continues == event.id or BNR:isLeaderOf(other, leader)) then
            return true
        end
    end
    return false
end

local function myTeam(event)
    local place = event.assign and event.assign[BNR:nameKey(BNR:me() or "") or ""]
    return place and BNR:isTeam(event, place.team) and place.team or 1
end

-- (for the loot too: whose raid group this raid is)
function BNR.progressSources(event)
    return sourcesFor(event, myTeam(event))
end

---------------------------------------------------------------------------
-- The team's progress for a raid
--   total, names[i], team[i], mine[i] (true = killed), mineKnown, at (when the leader's data was sent)
--   teamKnown, teamPart (one of the leaders isn't known: a boss that isn't down for the others is "unknown")
--   past (ended, no result, and the team raided on since: only what I saw myself is known)
--   leader, iLead, ended (the result when it ended), nextWeek (after the weekly reset: every boss is back)
--   lastWeek (before the last reset: my lockout has nothing to do with it any more)
--   more = bosses I killed and the team didn't, less = the other way round, down = the team's count
---------------------------------------------------------------------------
function BNR:bossProgress(event)
    local raidKey = self:raidInfo(event.raid).key
    local known = self.BOSSES[raidKey] or {}
    local out = { total = #known, names = {}, team = {}, mine = {}, more = 0, less = 0, down = 0 }
    local heard = {}
    local function take(raid, to)
        for index, name in pairs(raid and raid.killed or {}) do
            to[index] = true
            heard[index] = heard[index] or (type(name) == "string" and name or nil)
            out.total = math.max(out.total, index)
        end
        out.total = math.max(out.total, raid and raid.total or 0)
    end

    local me = self:me()
    local team = myTeam(event)
    out.leader = self:leaderOf(event, team)
    out.iLead = self:sameName(out.leader, me)
    out.nextWeek = (event.time or 0) >= self:nextWeeklyReset()
    out.lastWeek = (event.time or 0) < self:lastWeeklyReset()
    local result = resultOf(event)
    if out.nextWeek then
        out.teamKnown, out.mineKnown = true, true
    else
        if not out.lastWeek then
            local raid, mineKnown = self:lockoutOf(me or "", event.raid)
            take(raid, out.mine)
            out.mineKnown = mineKnown
        end
        if result then
            out.ended, out.teamKnown, out.at = true, true, result.t
            take(result, out.team)
        elseif not out.lastWeek then
            out.ended = self.testMode and self:isEnded(event)
            local over = not self.testMode and self:isEnded(event) and self:endMoment(event) or nil
            out.past = over ~= nil and raidedOn(event, out.leader or "") or nil
            for _, source in ipairs(sourcesFor(event, team)) do
                local before = source.day and resultOf(source.day)
                local raid, leaderKnown = self:lockoutOf(source.name or "", event.raid)
                local entry = self:lockoutStore()[self:nameKey(source.name or "") or ""]
                if before then
                    take(before, out.team)
                    out.at = math.max(out.at or 0, before.t or 0)
                elseif leaderKnown and whole(entry) and not out.past then
                    take(raid, out.team)
                    out.at = math.max(out.at or 0, entry.t or 0)
                else
                    out.teamPart = true
                end
                if not before then
                    local seen, t = seenWith(source.name, raidKey,
                        not out.past and leaderKnown and whole(entry) and entry.t or 0, out.past and over or nil)
                    take({ killed = seen }, out.team)
                    if t > 0 then
                        out.at = math.max(out.at or 0, t)
                    end
                end
            end
            out.teamKnown = not out.teamPart
        end
    end
    local learned = self.db.bossNames[raidKey] or {}
    for index = 1, out.total do
        out.names[index] = learned[index] or heard[index] or known[index] or (BNR.T("Boss %d"):format(index))
        if out.team[index] then
            out.down = out.down + 1
        end
        if out.mineKnown then
            if out.teamKnown and out.mine[index] and not out.team[index] then
                out.more = out.more + 1
            elseif out.team[index] and not out.mine[index] then
                out.less = out.less + 1
            end
        end
    end
    -- (one the game does list after all, by that name: not twice)
    out.faces = self.BOSS_FACES[raidKey] or {}
    out.hidden = {}
    for _, name in ipairs(self.HIDDEN_BOSSES[raidKey] or {}) do
        local listed = false
        for _, other in ipairs(out.names) do
            listed = listed or other == name
        end
        if not listed then
            table.insert(out.hidden, name)
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Asking (the tab is open)
---------------------------------------------------------------------------
-- true while an answer may still come
function BNR:askBossProgress(event)
    if self.testMode or not IsInGuild() or not event or (event.time or 0) >= self:nextWeeklyReset() then
        return false
    end
    local now, waiting = self:now(), false
    local fighting = InCombatLockdown and InCombatLockdown()
    for _, source in ipairs(sourcesFor(event, myTeam(event))) do
        local day = source.day or event
        local key = self:nameKey(source.name or "")
        local entry = key and self.db.lockouts[key]
        local fresh = whole(entry) and entry.t >= self:lastWeeklyReset()
        local needEnd = self:teamCount(day) == 1 and self:isEnded(day) and not self.db.bossEnds[day.id]
        -- the leader sends every kill: what came since I logged in is up to date
        local need = needEnd or not (fresh and entry.t >= loadedAt)
        if key and need and not self:sameName(source.name, self:me()) then
            local id = key .. (needEnd and day.id or "")
            if not fighting and (not asked[id] or now - asked[id] >= (fresh and ASK_LATER or ASK_AGAIN)) then
                asked[id] = now
                self:send("LRQ", source.name, fresh and entry.t or 0, needEnd and day.id or "")
                self:after(ASK_WAIT + 1, function() BNR:refreshAll() end) -- ("nobody knows" is said then)
            end
            waiting = waiting or (asked[id] ~= nil and now - asked[id] < ASK_WAIT)
        end
    end
    return waiting
end

local function sendEnd(id)
    local result = BNR.db.bossEnds[id]
    if not result then
        return
    end
    local list = {}
    for index in pairs(result.killed) do
        list[#list + 1] = index
    end
    table.sort(list)
    BNR:send("BE", id, result.t, table.concat(list, ","))
end

local function free()
    return not BNR.testMode and not (InCombatLockdown and InCombatLockdown())
end

BNR.comm.LRQ = function(_, leader, t, eventID)
    if not free() then
        return
    end
    t = tonumber(t) or 0
    local key = BNR:nameKey(leader)
    if not key then
        return
    end
    if BNR:sameName(leader, BNR:me()) then
        BNR:schedule("LR" .. key, 0.1, function() -- (the leader: first, and the newest)
            BNR:answering(function() BNR:sendMyLockouts() end)
        end)
    else
        local entry = BNR.db.lockouts[key]
        if entry and whole(entry) and (entry.t or 0) > t and entry.t >= BNR:lastWeeklyReset() then
            BNR:schedule("LR" .. key, 0.6 + BNR.crowdWait(), function()
                if free() and BNR.db.lockouts[key] then
                    BNR:answering(function() BNR:sendLockoutsOf(BNR.db.lockouts[key], "LR", BNR.db.lockouts[key].name) end)
                end
            end)
        end
    end
    if eventID and eventID ~= "" and BNR.db.bossEnds[eventID] then
        BNR:schedule("BE" .. eventID, 0.6 + BNR.crowdWait(), function()
            if free() then
                BNR:answering(function() sendEnd(eventID) end)
            end
        end)
    end
end

BNR.comm.LR0 = function(_, leader, t, count)
    local key = BNR:nameKey(leader)
    t = tonumber(t) or 0
    if not key or BNR:sameName(leader, BNR:me()) or t > BNR:now() + 600 then
        return -- (nobody tells me about myself)
    end
    local mine = BNR.db.lockouts[key]
    if mine and (mine.t or 0) <= t then
        BNR:cancelPending("LR" .. key) -- someone answers with at least as much
    end
    if BNR:keepsLockoutsOf(leader) then
        BNR:lockoutHead(BNR:normalizeName(leader), t, count)
    end
end

BNR.comm.LR = function(_, leader, t, ...)
    if leader and not BNR:sameName(leader, BNR:me()) then
        BNR:lockoutRaid(leader, t, ...)
    end
end

---------------------------------------------------------------------------
-- A raid that ended: what was down then (its leader may go on with another day later)
---------------------------------------------------------------------------
BNR.comm.BE = function(sender, id, t, bosses)
    local event = id and BNR:getEvent(id)
    t = tonumber(t) or 0
    if not event or t > BNR:now() + 600 or not BNR:isEnded(event) then
        return
    end
    BNR:cancelPending("BE" .. id)
    if BNR:emptyOverReset(event.time, t, not (bosses or ""):find("%d")) then
        return -- (1.2.3 and older)
    end
    local old = BNR.db.bossEnds[id]
    if old and not (BNR:isLeaderOf(event, sender) and t > (old.t or 0)) then
        return -- (only its leader changes what is known)
    end
    local killed = {}
    for digits in (bosses or ""):gmatch("%d+") do
        local index = tonumber(digits)
        if index >= 1 and index <= 30 then
            killed[index] = true
        end
    end
    BNR.db.bossEnds[id] = { t = t, killed = killed }
    BNR:bossesToHistory(id)
    BNR:refreshAll()
end

-- (user, 25 Dec) The result goes into the raid's history entry too (60 days; bossEnds goes with the raid's card):
-- entry.bosses = one number, 1 + 2 + 4 ... for boss 1, 2, 3 ...; nil = not known.
-- It travels in the history's own message (AH), so nothing more is sent.
function BNR:bossesToHistory(id)
    local result, entry = self.db.bossEnds[id], self.db.history[id]
    if not result or not entry or entry.deleted or entry.cancelledBy then
        return false
    end
    local mask = 0
    for index = 1, 30 do
        if result.killed[index] then
            mask = mask + math.floor(2 ^ (index - 1) + 0.5)
        end
    end
    if entry.bosses == mask then
        return false
    end
    entry.bosses = mask
    return true
end

-- a raid of the history: bosses down, how many there are, { { name, killed }, ... }; nil when not known
function BNR:historyBosses(entry)
    local known = entry and not entry.cancelledBy and entry.bosses and self.BOSSES[self:raidInfo(entry.raid).key]
    if not known then
        return nil
    end
    local learned = self.db.bossNames[self:raidInfo(entry.raid).key] or {}
    local down, list = 0, {}
    for index = 1, math.max(#known, #learned) do
        local killed = math.floor(entry.bosses / 2 ^ (index - 1)) % 2 == 1
        down = down + (killed and 1 or 0)
        list[index] = { learned[index] or known[index] or BNR.T("Boss %d"):format(index), killed }
    end
    return down, #list, list
end

-- (user, 25 Dec) A leader on 1.2.0 writes no result: each member of the team then writes it for themselves, from
-- the leader's lockout they have already (nothing is sent; who asks gets it, see LRQ). Only when it is sure:
--   my own lockout has the same bosses (I was there, and no message of the leader's got lost),
--   the leader's was sent during the raid, up to SNAP_LATE after its end (or nothing changed while I was online),
--   and it is still the same lockout week. Hours later is fine: the same data. The leader's own result goes first.
local function resultFromTeam(self, event, me)
    local key = self:nameKey(me or "")
    local start, over = event.time or 0, self:endMoment(event)
    if not key or not over or start < self:lastWeeklyReset() or not (event.assign and event.assign[key])
        or not self:isTeam(event, event.assign[key].team) then
        return nil
    end
    local leader = self:leaderOf(event) or ""
    local entry = self.db.lockouts[self:nameKey(leader) or ""]
    if not whole(entry) or (entry.t or 0) > over + SNAP_LATE or ((entry.t or 0) < start and loadedAt > start) then
        return nil
    end
    local theirs, leaderKnown = self:lockoutOf(leader, event.raid)
    local mine, mineKnown = self:lockoutOf(me, event.raid)
    if not leaderKnown or not mineKnown then
        return nil
    end
    local killed = {}
    for index in pairs(theirs and theirs.killed or {}) do
        if not (mine and mine.killed[index]) then
            return nil
        end
        killed[index] = true
    end
    for index in pairs(seenWith(leader, self:raidInfo(event.raid).key, entry.t, over)) do
        killed[index] = true
    end
    for index in pairs(mine and mine.killed or {}) do
        if not killed[index] then
            return nil
        end
    end
    return { t = math.min(entry.t, over), killed = killed }
end

-- (user, 30 Dec) "No boss killed", written after a weekly reset about a raid from before it: up to 1.2.3 the leader's
-- addon read its lockout when the reset had already emptied it. That is "not known".
function BNR:emptyOverReset(start, written, empty)
    start, written = tonumber(start) or 0, tonumber(written) or 0
    if not empty or start <= 0 then
        return false
    end
    local last = self:lastWeeklyReset()
    return math.floor((start - last) / WEEK) < math.floor((written - last) / WEEK)
end

-- A raid that went on into the weekly reset: its leader's addon takes the bosses from what it had read before the reset,
-- and those killed since. Never sure: no result (not "0").
function BNR:endOverReset(event)
    local me, last, start = self:me(), self:lastWeeklyReset(), event.time or 0
    local over = self:endMoment(event)
    if self.testMode or self.db.bossEnds[event.id] or event.status == "deleted" or start >= last or not over
        or over < last - SNAP_LATE or self:teamCount(event) ~= 1 or not self:isEnded(event)
        or not self:sameName(self:leaderOf(event), me) then
        return
    end
    local before = self:myWeekOf(me, last - WEEK)
    if not before or (before.t or 0) < start then
        return -- (not read while this raid ran: I wasn't there, or played on another computer)
    end
    local raidKey, now = self:raidInfo(event.raid).key, self:now()
    local killed = {}
    for index in pairs(before.raids[raidKey] or {}) do
        killed[index] = true
    end
    local since = over > last and now - over <= SNAP_LATE and self:myWeekOf(me, last)
    for index in pairs(since and since.raids[raidKey] or {}) do
        killed[index] = true
    end
    if next(killed) then
        self.db.bossEnds[event.id] = { t = now, killed = killed }
        if not self:isExpired(event) then
            sendEnd(event.id)
        end
    end
end

-- once a minute: the leader's addon (and tells the guild), else the team's
function BNR:writeBossEnds()
    if not self.db or not free() then
        return
    end
    local me, now = self:me(), self:now()
    local last = self:lastWeeklyReset()
    for id, event in pairs(self:store()) do
        if type(event) == "table" and (event.rev or 0) > 0 and (event.time or 0) > 0 and event.time < last then
            self:endOverReset(event) -- (my lockout of now has nothing to do with it)
        elseif type(event) == "table" and not self.db.bossEnds[id] and event.status ~= "deleted" and self:teamCount(event) == 1
            and self:raidState(event) == "ended" and not self:isExpired(event) then
            local leads = self:sameName(self:leaderOf(event), me)
            if not leads then
                self.db.bossEnds[id] = resultFromTeam(self, event, me)
            end
            local late = now - (self:endMoment(event) or 0)
            local raid, known = self:lockoutOf(me, event.raid)
            if leads and known and late >= 0 and late <= SNAP_LATE then
                local killed = {}
                for index in pairs(raid and raid.killed or {}) do
                    killed[index] = true
                end
                self.db.bossEnds[id] = { t = now, killed = killed }
                sendEnd(id)
            end
        end
    end
    local news = false
    for id in pairs(self.db.bossEnds) do
        news = self:bossesToHistory(id) or news
        local event = self:getEvent(id, true)
        if not event or event.status == "deleted" or self:isExpired(event) then
            self.db.bossEnds[id] = nil
        end
    end
    if news then
        self:refreshAll()
    end
end

BNR:whenLoaded(function()
    loadedAt = BNR:now()
    C_Timer.NewTicker(60, function() BNR:writeBossEnds() end)
end)
