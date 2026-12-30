local _, BNR = ...

-- Raid history and who really came.
-- While a raid runs (30 minutes before its start until 6 hours after: 1.1.11, was 4), the raid leader's addon looks at the
-- raid group once a minute, but only while it is in this raid's dungeon (30 Dec: a leader with two raids at 20:00 had
-- the Hyjal group noted for Barrow too). Whoever is in it for 5 minutes or more after the start counts as there.
-- A dungeon the team never entered: nobody "didn't come", it is "not tracked".
-- 6 hours after the start (when the raid's card moves to Ended), or at "End raid", the leader's addon writes the raid into the history and sends it to the guild:
-- everyone of the team (came / didn't come) and anyone else who joined the group.
--   history[id] = { id, t, raid, title, time, leader, members = { [nameKey] = { name, class, role, planned, attended, minutes } } }
--   attended: true / false, or nil when nobody tracked the group (the leader wasn't online)
--   from / left: (1.2.2) when they joined a raid already going / left before it broke up; nil: neither, or not known

local WINDOW_BEFORE = 30 * 60
local WINDOW_AFTER = 6 * 3600 -- (1.1.11: as long as the raid counts as running; 1.1.10 and older: 4 hours)
local MIN_MINUTES = 5 -- minutes seen in the group (once a minute; a fight counts for who was there before and after it)
local EDGE = 10 * 60  -- joined / left by less than this: not worth a word
local KEEP_DAYS = 60 -- the guild looks at who stays with it: two months

local LEFT_AFTER = 10 * 60 -- after the weekly reset: out of the raid this long = the team is done (a wipe's run back is shorter)
local STILL_IN = 3 -- so many of the group still in the raid: it goes on, even with the leader outside

local loadedAt = 0

local function nextStamp(old)
    return math.max((old or 0) + 1, BNR:now())
end

---------------------------------------------------------------------------
-- Watching the raid group (leader only)
---------------------------------------------------------------------------
-- (user, 30 Dec) is my raid group in this raid's dungeon now?
local function groupInside(event, track)
    if not IsInRaid() then
        return false
    end
    local place, name = BNR:raidPlace()
    if not place and name and GetLocale and not (GetLocale() or "en"):find("^en") then
        place = "ANY" -- (a raid's name in another language: can't tell which)
    elseif not place and not name and track.lastIn and BNR:now() - track.lastIn <= 150
        and InCombatLockdown and InCombatLockdown() then
        return true -- (the game may hide where we are during a fight)
    end
    if place and (place == "ANY" or place == BNR:raidInfo(event.raid).key) then
        local ok, zone = pcall(GetRealZoneText)
        track.zone = ok and not BNR.hasSecret(zone) and zone or track.zone
        return true
    end
    local inside = 0
    for index = 1, track.zone and GetRaidRosterInfo and GetNumGroupMembers() or 0 do
        local ok, _, _, _, _, _, _, zone = pcall(GetRaidRosterInfo, index)
        if ok and not BNR.hasSecret(zone) and zone == track.zone then
            inside = inside + 1
        end
    end
    return inside >= STILL_IN
end

function BNR:trackRaids()
    if self.testMode then
        return
    end
    local now = self:now()
    local me = self:me()
    local last, done = self:lastWeeklyReset(), {}
    for _, event in pairs(self.db.events) do
        local myTeam = self:leaderTeam(event, me)
        if event.status ~= "deleted" and myTeam and not self:isEnded(event) -- (in Ended: not watched any more)
            and now >= event.time - WINDOW_BEFORE and now <= event.time + WINDOW_AFTER then
            local id = self:historyID(event, myTeam)
            local track = self.db.tracking[id] or { seen = {} }
            self.db.tracking[id] = track
            local inside = now >= event.time and groupInside(event, track)
            -- (user, 30 Dec) the weekly reset came while it ran: it ends by itself once the team has left the dungeon.
            -- Never seen inside (still inviting, or not there): 6 hours, as always
            if now >= event.time then
                if inside then
                    track.lastIn = now
                    track.watched = true
                elseif event.time < last and track.lastIn and self:teamCount(event) == 1
                    and now - math.max(track.lastIn, loadedAt) >= LEFT_AFTER then
                    table.insert(done, event)
                end
            end
            -- out of combat only: in combat the game may hide unit names from addons
            local inCombat = InCombatLockdown and InCombatLockdown()
            if inside and inCombat then
                track.fight = (track.fight or 0) + 1
            elseif inside then
                local fight, calm = track.fight or 0, track.calm
                track.fight, track.calm = 0, now
                track.sizes = track.sizes or {} -- how big the group was, minute by minute
                table.insert(track.sizes, { now, GetNumGroupMembers() })
                for index = 1, GetNumGroupMembers() do
                    local unit = "raid" .. index
                    local ok, name = pcall(self.unitFullName, self, unit)
                    if ok and name and issecretvalue and issecretvalue(name) then
                        name = nil
                    end
                    if name then
                        local key = name:lower()
                        local _, _, class = pcall(UnitClass, unit)
                        local seen = track.seen[key] or { name = name, class = class, minutes = 0, first = now }
                        seen.minutes = seen.minutes + 1 + (calm and seen.last == calm and fight or 0)
                        seen.last = now
                        track.seen[key] = seen
                    end
                end
            end
        end
    end
    for _, event in ipairs(done) do
        self:endRaid(event)
        self:print(BNR.T("%s ended by itself: the weekly reset has passed and the team has left the raid."):format(event.title))
    end
    self:finishRaids()
end

-- one history entry per team: the raid's id, and "#2".. for the other teams of a raid of several teams
function BNR:historyID(event, team)
    if not team or team == 1 or self:teamCount(event) == 1 then
        return event.id
    end
    return event.id .. "#" .. team
end

-- Raids that ended (6 hours after the start, or earlier with "End raid") go into the history: done by each
-- team's leader's addon
function BNR:finishRaids()
    local now = self:now()
    local me = self:me()
    for _, event in pairs(self.db.events) do
        local myTeam = self:leaderTeam(event, me)
        -- (1.1.11: as soon as the raid is in Ended - End raid, 6 hours, or continued on another day after it started)
        local over = (event.time or 0) > 0 and (now > event.time + WINDOW_AFTER or (event.endedAt and now >= event.time)
            or self:isEnded(event))
        if event.status ~= "deleted" and over
            and myTeam and not self.db.history[self:historyID(event, myTeam)] then
            self:writeHistory(event, false, myTeam)
        end
    end
end

-- (user, 28 Dec: who came for whom) When someone joined a raid already going, and when they left before it broke up.
-- "Going": from the first minute the group was nearly full (not the planned time: while inviting everyone is
-- "late"), to the last minute half of it was still there (after the last boss everyone leaves, and "End raid" may
-- come much later). Whole minutes, the same on every computer.
local function groupTimes(track, start)
    local most = 0
    for _, size in ipairs(track and track.sizes or {}) do
        most = math.max(most, size[2])
    end
    local formed, over
    for _, size in ipairs(most > 0 and track.sizes or {}) do
        if not formed and size[2] >= most * 0.8 then
            formed = size[1]
        end
        if size[2] >= most * 0.5 then
            over = size[1]
        end
    end
    local function whole(t)
        return start + math.floor((t - start) / 60 + 0.5) * 60
    end
    return function(seen)
        if not seen or not formed then
            return nil, nil
        end
        return seen.first and seen.first > formed + EDGE and whole(seen.first) or nil,
            seen.last and seen.last < over - EDGE and whole(seen.last) or nil
    end
end

-- cancelled: the raid was called off (by event.cancelledBy); its teams go in without came / didn't come.
-- team: the team this entry is for (a raid of several teams gets one entry per team); nil = every team
-- 1.1.11: a cancelled raid is only "Cancelled by X" (no member list), and a raid already in the history as
-- played is never turned into a cancelled one (an older version cancelling a raid that ended).
function BNR:playedEntry(entry)
    return type(entry) == "table" and not entry.deleted and not entry.cancelledBy and next(entry.members or {}) ~= nil
end

function BNR:writeHistory(event, cancelled, team)
    local id = self:historyID(event, team)
    if cancelled and not self.testMode then
        local old = self.db.history[id]
        if self:playedEntry(old) then
            return old
        end
        if team == nil and self:teamCount(event) > 1 then
            for other = 2, self:teamCount(event) do
                if self:playedEntry(self.db.history[self:historyID(event, other)]) then
                    return old -- (a raid of several teams: one team played, the others keep theirs)
                end
            end
        end
    end
    local track = not cancelled and self.db.tracking[id] or nil
    local several = self:teamCount(event) > 1
    local entry = { id = id, t = self:now(), raid = event.raid,
        title = (several and team) and BNR.T("%s - Team %d"):format(event.title, team) or event.title, time = event.time,
        leader = self:leaderOf(event, team or 1), host = event.host, members = {},
        cancelledBy = cancelled and (event.cancelledBy or self:me()) or nil, cancelledAt = cancelled and self:now() or nil }
    local timesOf = groupTimes(track, event.time or 0)
    local anyone = false -- (went in and out again, nobody long enough: not a raid)
    for _, seen in pairs(track and track.seen or {}) do
        anyone = anyone or seen.minutes >= MIN_MINUTES
    end
    -- the team: came or not (a cancelled raid: nobody, "Cancelled by X" says it all)
    for key, signup in pairs(cancelled and {} or event.signups or {}) do
        local inTeam = self:teamOf(event, signup.name)
        if (team and inTeam == team or (not team and self:isTeam(event, inTeam))) and self:stateOf(event, signup) ~= "declined" then
            local seen = track and track.seen[key]
            local attended = nil -- unknown: nobody watched the group
            if track and track.watched and anyone then
                attended = seen ~= nil and seen.minutes >= MIN_MINUTES
            end
            entry.members[key] = { name = signup.name, class = signup.class, role = signup.role, planned = true,
                attended = attended, minutes = attended ~= nil and seen and seen.minutes or 0 }
            if attended then
                entry.members[key].from, entry.members[key].left = timesOf(seen)
            end
        end
    end
    -- anyone else who was in the group long enough (a member came instead of someone)
    if track then
        for key, seen in pairs(track.seen) do
            if not entry.members[key] and seen.minutes >= MIN_MINUTES then
                local signup = event.signups and event.signups[key]
                entry.members[key] = { name = seen.name, class = seen.class, role = signup and signup.role or nil,
                    planned = false, attended = true, minutes = seen.minutes }
                entry.members[key].from, entry.members[key].left = timesOf(seen)
            end
        end
    end
    if self.testMode then
        self.testHistory = self.testHistory or {}
        self.testHistory[id] = entry
        return entry
    end
    self.db.history[id] = entry
    self.db.tracking[id] = nil
    if not cancelled then
        self:endOverReset(event)
        self:writeBossEnds() -- (what was killed, into the entry before it is sent)
        self:bossesToHistory(id)
    end
    self:sendHistory(entry)
    self:refreshAll()
    return entry
end

-- GM / officers: take a raid out of the history, for the whole guild (test raids made by mistake...).
-- What stays is a small mark { id, t, time, deleted, deletedBy } so a copy sent again later (by an
-- older version, or someone who was offline) is turned away; it goes with the rest after 60 days.
function BNR:canDeleteHistory(entry)
    return entry ~= nil and not entry.deleted and self:amOfficer()
end

function BNR:deleteHistory(entry)
    if not self:canDeleteHistory(entry) then
        return false
    end
    if self.testMode then
        (self.testHistory or {})[entry.id] = nil
        self:refreshAll()
        return true
    end
    local mark = { id = entry.id, t = nextStamp(entry.t), time = entry.time, deleted = true, deletedBy = self:me(), members = {} }
    self.db.history[entry.id] = mark
    self.historyWanted[entry.id] = nil
    self:send("HD", self:packGone({ mark }))
    self:refreshAll()
    return true
end

-- "id:t:time:by,id:t:time:by"
function BNR:packGone(list)
    local parts = {}
    for _, mark in ipairs(list) do
        table.insert(parts, ("%s:%d:%d:%s"):format(mark.id, mark.t or 0, mark.time or 0, mark.deletedBy or ""))
    end
    return table.concat(parts, ",")
end

function BNR:goneList()
    local list = {}
    for _, entry in pairs(self.db.history) do
        if entry.deleted then
            table.insert(list, entry)
        end
    end
    table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)
    return list
end

-- newest first
function BNR:historyList()
    local list = {}
    for _, entry in pairs(self:historyStore()) do
        if not entry.deleted then
            table.insert(list, entry)
        end
    end
    table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)
    return list
end

function BNR:historyStore()
    if self.testMode then
        return self.testHistory or {}
    end
    return self.db.history
end

function BNR:historyCounts(entry)
    local planned, came, unknown = 0, 0, false
    for _, member in pairs(entry.members) do
        if member.planned then
            planned = planned + 1
        end
        if member.attended then
            came = came + 1
        elseif member.attended == nil then
            unknown = true
        end
    end
    return planned, came, unknown
end

-- How often someone came when they were in the team (last 60 days: as long as the history is kept): came, of how many
function BNR:attendanceOf(name)
    local key = self:nameKey(name)
    local since = self:now() - KEEP_DAYS * 86400
    local came, total = 0, 0
    for _, entry in pairs(self:historyStore()) do
        local member = key and not entry.deleted and entry.members[key]
        if member and (entry.time or 0) >= since and member.attended ~= nil and (member.planned or member.attended) then
            total = total + 1
            if member.attended then
                came = came + 1
            end
        end
    end
    return came, total
end

-- (1.2.1) Until 1.2.0 "didn't come" arrived as "unknown" (and was stored and passed on like that): the whole raid
-- then read "nobody tracked", and absences weren't counted. Someone's minutes = the group was watched, so whoever
-- is still "unknown" didn't come (or an officer said so).
local function settleAbsent(entry)
    local watched = false
    for _, member in pairs(entry.members or {}) do
        watched = watched or (member.minutes or 0) > 0
    end
    if watched then
        for _, member in pairs(entry.members) do
            if member.attended == nil then
                member.attended = false
            end
        end
    end
end

function BNR:pruneHistory()
    for _, entry in pairs(self.db.history) do
        settleAbsent(entry)
    end
    local cutoff = self:now() - KEEP_DAYS * 86400
    for id, entry in pairs(self.db.history) do
        if (entry.time or 0) < cutoff then
            self.db.history[id] = nil
        end
    end
end

---------------------------------------------------------------------------
-- Sending / receiving
--   AH id t raid time leader host cancelledBy cancelledAt title autoRemoved bosses      the raid
--   AN id t name/class/role/planned/attended/minutes[/from/left];... its members (several messages)
--   HAVE id,id,...                                       "I have these" (after login)
---------------------------------------------------------------------------
-- (1.2.2) from / left: minutes after the raid's start; older versions ignore them
local function packMember(member, start)
    local attended = member.attended == nil and "-" or (member.attended and "1" or "0")
    return table.concat({ member.name, member.class or "", member.role or "", member.planned and "1" or "0", attended, member.minutes or 0 }, "/")
        .. ((member.from or member.left) and ("/%s/%s"):format(member.from and math.floor((member.from - start) / 60) or "",
            member.left and math.floor((member.left - start) / 60) or "") or "")
end

function BNR:sendHistory(entry)
    self:send("AH", entry.id, entry.t, entry.raid or "", entry.time or 0, entry.leader or "", entry.host or "",
        entry.cancelledBy or "", entry.cancelledAt or 0, entry.title or "", entry.autoRemoved and "1" or "",
        entry.bosses and ("%d"):format(entry.bosses) or "")
    local chunk = {}
    local length = 0
    local function flush()
        if #chunk > 0 then
            self:send("AN", entry.id, entry.t, table.concat(chunk, ";"))
            chunk, length = {}, 0
        end
    end
    for _, member in pairs(entry.members) do
        local packed = packMember(member, entry.time or 0)
        if length + #packed + 1 > 200 then
            flush()
        end
        table.insert(chunk, packed)
        length = length + #packed + 1
    end
    flush()
end

BNR.comm.AH = function(sender, id, t, raid, time, leader, host, cancelledBy, cancelledAt, title, autoRemoved, bosses)
    t = tonumber(t) or 0
    bosses = tonumber(bosses) -- (1.2.1; nil: not known, or from an older version)
    if bosses and (bosses < 0 or bosses >= 2 ^ 30 or bosses ~= math.floor(bosses)) then
        bosses = nil
    end
    if BNR:emptyOverReset(time, t, bosses == 0) then
        bosses = nil
    end
    leader = BNR:normalizeName(leader)
    if not id or id == "" then
        return
    end
    local entry = BNR.db.history[id]
    if entry and entry.deleted then
        BNR.historyWanted[id] = nil
        return -- taken out of the history by an officer: never comes back
    end
    if entry and autoRemoved == "1" then
        entry.autoRemoved = true -- the raid's card went away at the weekly reset
    end
    if entry and (entry.t or 0) >= t then
        if (entry.t or 0) == t then
            if bosses and not entry.bosses and not entry.cancelledBy then
                entry.bosses = bosses
                BNR:refreshAll()
            end
            if bosses or not entry.bosses then -- (theirs lacks the bosses: mine is still worth sending)
                BNR.historyWanted[id] = nil -- (someone else is sending this very one)
            end
        end
        return
    end
    if cancelledBy and cancelledBy ~= "" and BNR:playedEntry(entry) then
        return -- played stays played (an older version cancelled the raid after it ended)
    end
    BNR:syncHeard() -- (news for the loading state)
    BNR.db.history[id] = { id = id, t = t, raid = raid ~= "" and raid or nil, time = tonumber(time) or 0,
        leader = leader, title = title, members = {}, from = BNR:nameKey(sender), host = BNR:normalizeName(host),
        cancelledBy = BNR:normalizeName(cancelledBy), cancelledAt = tonumber(cancelledAt) ~= 0 and tonumber(cancelledAt) or nil,
        autoRemoved = autoRemoved == "1" or (entry and entry.autoRemoved) or nil, bosses = bosses or (entry and entry.bosses) or nil }
    BNR:bossesToHistory(id)
    BNR:cancelPending("H" .. id)
    BNR.historyWanted[id] = nil -- someone else sent it: not again from here
    BNR:refreshAll()
end

BNR.comm.AN = function(sender, id, t, data)
    local entry = BNR.db.history[id or ""]
    if not entry or entry.deleted or entry.t ~= tonumber(t) then
        return
    end
    -- (the same list from someone else: only the times mine lacks, it may have come through an older version)
    local again = entry.from ~= BNR:nameKey(sender)
    if entry.cancelledBy then
        return -- 1.1.11: a cancelled raid keeps no member list (older versions still send it)
    end
    for packed in (data or ""):gmatch("[^;]+") do
        local name, class, role, planned, attended, minutes, from, left = strsplit("/", packed)
        from, left = tonumber(from), tonumber(left)
        from = from and from >= 0 and from <= 400 and (entry.time or 0) + from * 60 or nil
        left = left and left >= 0 and left <= 400 and (entry.time or 0) + left * 60 or nil
        local key = BNR:nameKey(name)
        local came -- (nil: nobody watched the group)
        if attended == "1" or attended == "0" then
            came = attended == "1"
        end
        if key and again then
            local member = entry.members[key]
            if member and member.attended then
                member.from, member.left = member.from or from, member.left or left
            end
        elseif key then
            entry.members[key] = { name = BNR:normalizeName(name), class = class ~= "" and class or nil, role = role ~= "" and role or nil,
                planned = planned == "1", attended = came,
                minutes = tonumber(minutes) or 0, from = from, left = left }
        end
    end
    settleAbsent(entry) -- (from an older version)
    BNR:refreshAll()
end

--   HD id:t:time:by,...      raids taken out of the history (by a GM / officer)
BNR.comm.HD = function(sender, text)
    local changed = false
    for item in (text or ""):gmatch("[^,]+") do
        local id, t, time, by = strsplit(":", item)
        t, time = tonumber(t) or 0, tonumber(time) or 0
        local entry = id and id ~= "" and BNR.db.history[id]
        by = BNR:normalizeName(by)
        if id and id ~= "" and by and BNR:isOfficer(by) and not (entry and entry.deleted)
            and time >= BNR:now() - KEEP_DAYS * 86400 then
            BNR.db.history[id] = { id = id, t = t, time = time, deleted = true, deletedBy = by, members = {} }
            changed = true
        end
    end
    BNR.goneWanted = nil -- (someone else told them)
    if changed then
        BNR:syncHeard()
        BNR:refreshAll()
    end
end

function BNR:requestHistory()
    local list = {}
    local since = self:now() - KEEP_DAYS * 86400
    for id, entry in pairs(self.db.history) do
        if (entry.time or 0) >= since then
            table.insert(list, entry)
        end
    end
    -- newest first: if the list is too long for one message, the oldest are left out (and simply sent again)
    table.sort(list, function(a, b) return (a.time or 0) > (b.time or 0) end)
    local ids = {}
    for _, entry in ipairs(list) do
        table.insert(ids, entry.id)
    end
    -- Too many for one message: the newest are listed, and "<time" says "and all I have before that".
    -- (Before 1.1.9 the ones left out were sent again at each login, by someone, every time. An older
    -- version reads "<time" as one more raid it doesn't know: no harm.)
    local parts, size = {}, 0
    for index, entry in ipairs(list) do
        if size + #entry.id + 1 > 225 then
            local last = list[index - 1]
            if last then
                table.insert(parts, "<" .. math.floor(last.time or 0))
            end
            break
        end
        table.insert(parts, entry.id)
        size = size + #entry.id + 1
    end
    -- "~N": how many raids I know were taken out of the history (older versions read it as one more
    -- raid they don't know: no harm). Someone who knows more tells me which.
    -- (always sent, also "~0": it says "I know about deleted raids", so only such versions are told)
    table.insert(parts, "~" .. #self:goneList())
    self:send("HAVE", table.concat(parts, ","))
end

-- a newcomer lacks some raids of the last 60 days: officers / their leader send them (once, whoever is first)
BNR.comm.HAVE = function(sender, text)
    local have, before, gone = {}, nil, nil
    for id in (text or ""):gmatch("[^,]+") do
        local mark = id:match("^<(%d+)$")
        if id:match("^~(%d+)$") then
            gone = tonumber(id:sub(2)) or 0
        elseif mark then
            before = tonumber(mark) -- they have all of theirs older than this (it didn't fit in the message)
        else
            have[id] = true
        end
    end
    local since = BNR:now() - KEEP_DAYS * 86400
    for id, entry in pairs(BNR.db.history) do
        if not entry.deleted and not have[id] and (entry.time or 0) >= since and not (before and (entry.time or 0) < before) then
            BNR.historyWanted[id] = true
        end
    end
    -- they know fewer taken-out raids than I do: tell them (a few seconds later; whoever is first)
    local mine = BNR:goneList()
    -- (no "~N": an older version, which can't take them anyway: nothing sent)
    if gone and #mine > gone then
        local token = {}
        BNR.goneWanted = token
        BNR:after(3 + math.random() * 6, function()
            if BNR.goneWanted ~= token then
                return
            end
            BNR.goneWanted = nil
            local chunk = {}
            for _, mark in ipairs(BNR:goneList()) do
                table.insert(chunk, mark)
                if #BNR:packGone(chunk) > 190 then
                    table.remove(chunk)
                    local send = chunk
                    BNR:answering(function() BNR:send("HD", BNR:packGone(send)) end)
                    chunk = { mark }
                end
            end
            if #chunk > 0 then
                BNR:answering(function() BNR:send("HD", BNR:packGone(chunk)) end)
            end
        end)
    end
    BNR:startHistoryAnswers()
end

-- Answering a newcomer's history (could be 100+ raids, 4-5 messages each): one raid at a time, newest first,
-- as an answer (behind your own messages: your sign-ups and answers never wait for it), only when the
-- answers before it are out. Everyone online with the history answers like this: a raid someone else
-- already sent is skipped, so the raids get shared out instead of sent again by each of them.
-- (Before 1.1.9 each of them queued all of it at once, ahead of their own messages, and it was mostly
-- sent several times.)
BNR.historyWanted = {}
function BNR:startHistoryAnswers()
    if self.historyAnswering then
        return
    end
    self.historyAnswering = true
    self:after(2 + math.random() * 4, function()
        BNR:nextHistoryAnswer()
    end)
end

function BNR:nextHistoryAnswer()
    if #self.outboxLow >= 4 then
        self:after(1, function() BNR:nextHistoryAnswer() end) -- (the previous answers are still going out)
        return
    end
    local best
    for id in pairs(self.historyWanted) do
        local entry = self.db.history[id]
        if not entry or entry.deleted then
            self.historyWanted[id] = nil
        elseif not best or (entry.time or 0) > (best.time or 0) then
            best = entry
        end
    end
    if not best then
        self.historyAnswering = nil
        return
    end
    self.historyWanted[best.id] = nil
    self:answering(function()
        BNR:sendHistory(best)
    end)
    self:after(0.5 + math.random(), function() BNR:nextHistoryAnswer() end)
end

BNR:whenLoaded(function()
    loadedAt = BNR:now()
    C_Timer.NewTicker(60, function()
        BNR:trackRaids()
        BNR:pruneOld() -- the weekly reset: old raid cards go away
    end)
end)
