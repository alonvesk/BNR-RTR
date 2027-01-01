local _, BNR = ...

-- Raid events, sign-ups and the raid's team. One raid = one team of the raid's size, led by its leader.
--   event = { id, rev, host, leader, time, raid, title, minGS, status ("open" / "deleted"), note,
--             signups = { [nameKey] = { name, t, status, role, class, spec, ilvl, gs, note, answer, answerT } },
--             assign  = { [nameKey] = { name, t, team } } }
-- Sign-up status (the member's own choice): "signed" or "cancelled".
-- Place (the host's / leader's choice): team 0 = not placed, 1 = in the team, 9 = bench.
-- Added to the team, the member answers: answer "yes" / "no", answerT = the t of the place it answers.

BNR.BENCH = 9
BNR.TEAM = 1
BNR.INVITED = 20 -- asked to come (the "+" in the sign-up list); after a yes they show on the team page
-- Taken off the sign-up list by a leader / officer (older versions read these as "signed up"):
BNR.REJECTED = 30 -- was signed up: not taken (with the leader's name and a note); can't sign up again
BNR.REMOVED = 31  -- had cancelled / said no: just cleared away; signing up again brings them back
BNR.MAX_TEAMS = 5 -- a raid can run as up to 5 teams (team 1..5), each with its own leader

-- The raids of WoW Forever. Each has a fixed size. The art is the raid's picture from the
-- Forever Dungeon Journal addon when it is installed (a square cut of it), else a game icon.
local FDJ = "Interface\\AddOns\\ForeverDungeonJournal\\Media\\"
BNR.RAIDS = {
    { key = "BARROW", name = "Barrow Deeps", size = 10, art = FDJ .. "BarrowDeepsHome", crop = { 0.30, 0.80, 0, 1 },
      icon = "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01", card = "CardBarrow", head = "HeadBarrow" },
    { key = "HYJAL", name = "Hyjal Summit", size = 20, art = FDJ .. "HyjalSummitHome", crop = { 0.28, 0.78, 0, 1 },
      icon = "Interface\\Icons\\Spell_Nature_Tranquility", card = "CardHyjal", head = "HeadHyjal" },
    { key = "ONYXIA", name = "Onyxia's Lair", size = 40, art = FDJ .. "OnyxiasLairHome", crop = { 0.48, 0.98, 0, 1 },
      icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", card = "CardOnyxia", head = "HeadOnyxia" },
}
-- card: the background of its raid cards (256x64 in our Media: its colour + its first boss, 1.1.11)
-- raids planned with older versions
local OLD_KEYS = { ONY = "ONYXIA" }

function BNR:raidInfo(key)
    key = OLD_KEYS[key or ""] or key
    for _, raid in ipairs(self.RAIDS) do
        if raid.key == key then
            return raid
        end
    end
    return { key = key or "OTHER", name = "Raid", size = 40, icon = "Interface\\Icons\\INV_Misc_Book_09" }
end

-- Shows a raid's picture in a square texture: its art when that loads, its icon otherwise
function BNR:setRaidIcon(texture, key)
    local raid = self:raidInfo(key)
    if raid.art and texture:SetTexture(raid.art) ~= false then
        texture:SetTexCoord(unpack(raid.crop))
        return
    end
    texture:SetTexture(raid.icon)
    texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
end

-- The square picture of a raid's first boss (1.1.11: the raid page's header and the letters): our picture, else
-- the raid's usual picture
function BNR:setRaidHead(texture, key)
    local raid = self:raidInfo(key)
    if raid.head and texture:SetTexture(self.MEDIA .. raid.head) ~= false then
        texture:SetTexCoord(0, 1, 0, 1)
        return
    end
    self:setRaidIcon(texture, key)
end

-- The background of a raid card (1.1.11): the raid's colour with its first boss faded in on the right; false
-- for a raid without one (the card keeps its plain dark background)
function BNR:setCardArt(texture, key)
    local raid = self:raidInfo(key)
    if raid.card and texture:SetTexture(self.MEDIA .. raid.card) ~= false then
        texture:SetTexCoord(0, 1, 0.06, 0.94) -- (the picture is 4:1, the card a bit wider: a thin band less)
        texture:Show()
        return true
    end
    texture:Hide()
    return false
end


-- Roles each class can play
BNR.CLASS_ROLES = {
    WARRIOR = { TANK = true, DAMAGER = true },
    PALADIN = { TANK = true, HEALER = true, DAMAGER = true },
    DRUID = { TANK = true, HEALER = true, DAMAGER = true },
    PRIEST = { HEALER = true, DAMAGER = true },
    SHAMAN = { HEALER = true, DAMAGER = true },
    MAGE = { DAMAGER = true }, WARLOCK = { DAMAGER = true }, HUNTER = { DAMAGER = true }, ROGUE = { DAMAGER = true },
}

function BNR:canPlay(class, role)
    local roles = self.CLASS_ROLES[class or ""]
    return roles == nil or roles[role] == true
end

-- How a full team is usually made up (auto-fill aims for this): tanks, healers, DPS
BNR.ROLE_TARGETS = { BARROW = { 2, 3, 5 }, HYJAL = { 3, 5, 12 }, ONYXIA = { 4, 10, 26 } }

-- What every member's line shows, worked out from their sign-up and their place
--   key: "signed", "pending", "confirmed", "declined", "bench", "cancelled"
BNR.STATES = {
    team = { text = "In team", color = "40e0ff", order = 1 },
    confirmed = { text = "Confirmed", color = "40ff40", order = 2 },
    bench = { text = "Bench", color = "ffffff", order = 3 },
    pending = { text = "Waiting to confirm", color = "ff9933", order = 4 },
    signed = { text = "Signed up", color = "80c0ff", order = 5 },
    declined = { text = "Declined", color = "ff4040", order = 6 },
    cancelled = { text = "Cancelled", color = "808080", order = 7 },
    rejected = { text = "Not taken", color = "c05050", order = 8 },
    removed = { text = "Removed", color = "707070", order = 9 },
}
-- old statuses from earlier versions
local OLD_STATUS = { tentative = "signed", confirmed = "signed", declined = "cancelled" }

BNR.ROLES = { "TANK", "HEALER", "DAMAGER" }
BNR.ROLE_NAMES = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }

---------------------------------------------------------------------------
-- Where the data lives (test mode has its own copy, so nothing real gets mixed in)
---------------------------------------------------------------------------
function BNR:store()
    if self.testMode then
        self.testStore = self.testStore or {}
        return self.testStore
    end
    return self.db.events
end

-- includeDeleted: also return an event that was cancelled
function BNR:getEvent(id, includeDeleted)
    local event = id and self:store()[id]
    if event and (includeDeleted or event.status ~= "deleted") then
        return event
    end
end

---------------------------------------------------------------------------
-- Weekly reset (raid lockouts). A raid's card stays until the next weekly reset, so a team that needs
-- several evenings can invite the same people again; at the reset the card goes away by itself.
---------------------------------------------------------------------------
local WEEK = 7 * 86400
local ONGOING = 6 * 3600 -- a raid that started less than 6 hours ago still counts as running
-- if the game can't tell: the region's usual reset (1970-01-06 was a Tuesday)
local RESET_BASE = {
    [1] = 5 * 86400 + 15 * 3600, -- Americas / Oceania: Tuesday 15:00 UTC
    [2] = 6 * 86400 + 23 * 3600, -- Korea: Wednesday 23:00 UTC
    [3] = 6 * 86400 + 4 * 3600, -- Europe: Wednesday 04:00 UTC
    [4] = 6 * 86400 + 23 * 3600, -- Taiwan
    [5] = 6 * 86400 + 23 * 3600, -- China
}

function BNR:nextWeeklyReset()
    local now = self:now()
    if C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset then
        local ok, seconds = pcall(C_DateAndTime.GetSecondsUntilWeeklyReset)
        if ok and type(seconds) == "number" and not (issecretvalue and issecretvalue(seconds))
            and seconds > 0 and seconds <= WEEK then
            -- rounded to 5 minutes: every addon in the guild gets the same moment
            return math.floor((now + seconds) / 300 + 0.5) * 300
        end
    end
    local region = GetCurrentRegion and GetCurrentRegion() or 1
    local base = RESET_BASE[region] or RESET_BASE[1]
    return base + (math.floor((now - base) / WEEK) + 1) * WEEK
end

function BNR:lastWeeklyReset()
    return self:nextWeeklyReset() - WEEK
end

-- started before the last weekly reset (and not running any more): its card is gone
function BNR:isExpired(event, now, last)
    now = now or self:now()
    last = last or self:lastWeeklyReset()
    local t = event.time or 0
    return t < last and t < now - ONGOING
end

function BNR:hasStarted(event)
    return (event.time or 0) <= self:now()
end

-- running: started less than 6 hours ago
function BNR:isOngoing(event)
    local now = self:now()
    return (event.time or 0) <= now and (event.time or 0) > now - ONGOING
end

-- when this raid was continued after it started: the moment the first "Continue" day was made, a cancelled one too
-- (user, 24 Dec: the new day cancelled, this raid is back in Ended; it never opens again). nil: never
function BNR:continuedAt(event)
    local start, first = event.time or 0, nil
    for _, other in pairs(self:store()) do
        if type(other) == "table" and event.id and other.continues == event.id and other.id ~= event.id then
            local made = self:createdAt(other)
            if made and made > start and (not first or made < first) then
                first = made
            end
        end
    end
    return first
end

-- 1.1.11: three states. Ended = "End raid" (played), or 6 hours after the start, or a later day made with
-- "Continue" after it started (the old day ends when the new one is saved).
function BNR:isEnded(event)
    if not event or (event.time or 0) > self:now() then
        return false
    end
    if event.endedAt or not self:isOngoing(event) then
        return true
    end
    return self:continuedAt(event) ~= nil
end

-- 1.1.12: an ended raid is read-only for everyone (GM / officers / leaders too): no sign-up, spec, note, team,
-- take-off. Only "Continue" is left. (History is taken when the raid ends: a change after it would only make the
-- raid page disagree with History, or leak into it when a leader's addon writes it late.)
function BNR:isLocked(event)
    return event ~= nil and self:raidState(event) == "ended"
end

-- when the raid ended: "End raid", else 6 hours after the start, else when a later day was made with "Continue"
-- after it started (the earliest of these). nil: no start time.
function BNR:endMoment(event)
    local start = event and event.time or 0
    if start <= 0 then
        return nil
    end
    local moment = start + ONGOING
    if event.endedAt and event.endedAt < moment then
        moment = event.endedAt
    end
    local made = self:continuedAt(event)
    if made and made < moment then
        moment = made
    end
    return moment
end

-- a copy (sign-up / team place) stamped after the raid ended: dropped (an older version still lets people change
-- an ended raid). A change made before the end that arrives late is still taken.
function BNR:changedAfterEnd(event, t)
    if not event or (event.rev or 0) == 0 then
        return false -- (a shell waiting for its raid: nothing known yet)
    end
    local moment = self:endMoment(event)
    return moment ~= nil and moment <= self:now() and (tonumber(t) or 0) > moment
end

-- A copy dropped above is remembered (key and stamp), and counted in this raid's digest (eventDigest): whoever
-- kept it (1.1.11) then doesn't see me as missing something and doesn't send the whole raid at every login.
-- kind: "s" sign-up, "a" team place. Small, and goes with the raid.
function BNR:noteLate(event, kind, key, t)
    event.late = event.late or {}
    local id = kind .. ":" .. key
    t = tonumber(t) or 0
    if (event.late[id] or 0) < t then
        event.late[id] = t
    end
end

-- (1.2.1, user, 24 Dec) about how long the leader expects it to take: event.lasts, in minutes, 60..360 by 30.
-- Shown only: nothing ends or opens because of it. 0: the leader set none; nil: not known here (came from 1.2.0)
function BNR:expectedEnd(event)
    local lasts = event and tonumber(event.lasts) or 0
    return lasts > 0 and (event.time or 0) > 0 and event.time + lasts * 60 or nil
end

-- "3h", "3h 30m"
function BNR:lengthText(minutes)
    local hours, rest = math.floor(minutes / 60), minutes % 60
    return rest == 0 and ("%dh"):format(hours) or ("%dh %dm"):format(hours, rest)
end

-- "upcoming" / "ongoing" / "ended" ("cancelled" for a cancelled raid)
function BNR:raidState(event)
    if not event or event.status == "deleted" or event.status == "cancelled" then
        return "cancelled"
    end
    if (event.time or 0) > self:now() then
        return "upcoming"
    end
    return self:isEnded(event) and "ended" or "ongoing"
end

-- End raid ("played"): the raid moves to Ended for everyone; the team leaders' addons write the history
function BNR:endRaid(event)
    if not event or event.endedAt or event.status == "deleted" then
        return
    end
    event.rev = math.max((event.rev or 0) + 1, self:now()) -- (as nextStamp, further down the file)
    event.endedAt = self:now()
    event.endedBy = self:me()
    event.editedBy = self:me()
    self:sendEvent(event)
    if self.finishRaids then
        self:finishRaids() -- my team's history now, if I lead it
    end
    self:refreshAll()
end

-- who may end / cancel it: the same people who may edit it (officers, the raid's leader)
function BNR:canEnd(event)
    return event ~= nil and self:raidState(event) == "ongoing" and self:canEditEvent(event)
end

-- "Not played" only in the first 4 hours (the user's choice): a leader on 1.1.10 or older writes the history as
-- played at 4 hours (and played is never turned into cancelled), so a raid that ran 4 hours ends as played
BNR.NOT_PLAYED_UNTIL = 4 * 3600
function BNR:canEndNotPlayed(event)
    return self:canEnd(event) and self:now() < (event.time or 0) + self.NOT_PLAYED_UNTIL
end

-- Upcoming raids first (soonest on top), then the raids of this week that already started (newest on top).
-- Returns the list and how many of it are upcoming.
function BNR:eventList()
    local upcoming, started = {}, {}
    local now = self:now()
    local last = self:lastWeeklyReset()
    for _, event in pairs(self:store()) do
        if event.status ~= "deleted" and (event.time or 0) > 0 and not self:isExpired(event, now, last) then
            table.insert(event.time > now and upcoming or started, event)
        end
    end
    table.sort(upcoming, function(a, b)
        if a.time ~= b.time then
            return a.time < b.time
        end
        return a.id < b.id
    end)
    table.sort(started, function(a, b)
        if a.time ~= b.time then
            return a.time > b.time
        end
        return a.id < b.id
    end)
    local count = #upcoming
    for _, event in ipairs(started) do
        table.insert(upcoming, event)
    end
    return upcoming, count
end

-- the raid made with "Continue" from this one (the newest, not cancelled), or nil
function BNR:continuedBy(event)
    if not event or not event.id then
        return nil
    end
    local found
    for _, other in pairs(self:store()) do
        if type(other) == "table" and other.continues == event.id and other.status ~= "cancelled" and other.status ~= "deleted"
            and (other.time or 0) > 0 and (not found or (other.time or 0) > (found.time or 0)) then
            found = other
        end
    end
    return found
end

-- the days of a raid over several days ("Several days" in the raid page, or "Continue"), first to last
function BNR:chainOf(event, includeDeleted)
    if not event or not event.id then
        return {}
    end
    local root, steps = event, 0
    while root.continues and steps < 20 do
        local before = self:getEvent(root.continues, true)
        if not before then
            break
        end
        root, steps = before, steps + 1
    end
    local days, day = {}, root
    steps = 0
    while day and steps < 20 do
        if includeDeleted or day.status ~= "deleted" then
            table.insert(days, day)
        end
        local nextDay
        for _, other in pairs(self:store()) do
            if type(other) == "table" and other.continues == day.id and other.id ~= day.id then
                -- (a day still on comes before a cancelled one)
                local better = not nextDay or (nextDay.status == "deleted" and other.status ~= "deleted")
                    or ((nextDay.status == "deleted") == (other.status == "deleted") and (other.time or 0) < (nextDay.time or 0))
                if better then
                    nextDay = other
                end
            end
        end
        day, steps = nextDay, steps + 1
    end
    return days
end

-- the day a chain shows as (one card in the raid list): the running one or the next to come, else the last;
-- its newest days cancelled: the last one before them (1.2.1, user, 24 Dec; before, the whole chain left the list)
-- when a raid was made: its id starts with the time it was made (hex), in every version
function BNR:createdAt(event)
    local id = event and event.id
    if type(id) ~= "string" or #id < 4 then
        return nil
    end
    return tonumber(id:sub(1, #id - 3), 16)
end

function BNR:chainCurrent(event)
    local all = self:chainOf(event, true)
    if #all <= 1 then
        return event
    end
    local inChain = false
    for _, day in ipairs(all) do
        if day.id == event.id then
            inChain = true
        end
    end
    if not inChain then
        -- a second "continue" of the same day (two leaders pressed it at the same time): shown on its own,
        -- not hidden behind the other one
        return event
    end
    while #all > 0 and all[#all].status == "deleted" do
        table.remove(all)
    end
    if #all == 0 then
        return nil
    end
    local now = self:now()
    for index, day in ipairs(all) do
        if day.status ~= "deleted" and (day.time or 0) > now - ONGOING then
            -- running now (started less than 6 h ago) and the next day isn't due yet: this one.
            -- Unless the leader already continued it after it started (Continue): then it's over and the
            -- new day is what everyone looks for. (Seen 19 Dec: the new day didn't show in Upcoming raids.)
            local later = all[index + 1]
            local made = later and later.status ~= "deleted" and self:createdAt(later)
            local finished = (day.time or 0) <= now and made and made > (day.time or 0)
            if not finished then
                return day
            end
        end
    end
    return all[#all]
end

function BNR:shownInList(event)
    local current = self:chainCurrent(event)
    return current ~= nil and current.id == event.id
end

-- "day 2 of 3" (nil for a raid of one day)
function BNR:chainPosition(event)
    local days = self:chainOf(event)
    if #days <= 1 then
        return nil
    end
    for index, day in ipairs(days) do
        if day.id == event.id then
            return index, #days
        end
    end
    return nil
end

-- the days after this one still to come (a sign-up / a cancel on one day goes on to them)
function BNR:laterDays(event)
    local later, after = {}, false
    local now = self:now()
    for _, day in ipairs(self:chainOf(event)) do
        if after and (day.time or 0) > now and day.status ~= "cancelled" then
            table.insert(later, day)
        end
        after = after or day.id == event.id
    end
    return later
end

-- cancel this day and every day after it (the day before it shows again: see chainCurrent)
function BNR:deleteFrom(event)
    local after = false
    for _, day in ipairs(self:chainOf(event)) do
        after = after or day.id == event.id
        if after then
            self:deleteEvent(day)
        end
    end
end

-- the raids still to come and the ones running now (the login list, the minimap tooltip)
function BNR:upcomingList()
    local list = {}
    for _, event in ipairs(self:eventList()) do
        if event.time > self:now() - ONGOING and self:shownInList(event) then -- (a raid over several days: the day it shows as)
            table.insert(list, event)
        end
    end
    table.sort(list, function(a, b)
        if a.time ~= b.time then
            return a.time < b.time
        end
        return a.id < b.id
    end)
    return list
end

-- 1.1.11: the after-login reminder ("Upcoming raids (N)"): only raids that haven't started yet (no running or
-- ended ones), soonest first; a raid over several days: the day its card shows
function BNR:remindList()
    local list = {}
    for _, event in ipairs(self:upcomingList()) do
        if self:raidState(event) == "upcoming" then
            table.insert(list, event)
        end
    end
    return list
end

function BNR:raidSize(event)
    return self:raidInfo(event and event.raid).size or 40
end

-- how many teams the raid runs as (1..5)
function BNR:teamCount(event)
    local n = tonumber(event and event.teams) or 1
    return math.max(1, math.min(self.MAX_TEAMS, math.floor(n)))
end

-- the leader of a team (team 1 when no team is given)
function BNR:leaderOf(event, team)
    if not event then
        return nil
    end
    team = team or 1
    if team == 1 then
        return event.leader or event.host
    end
    return event.leaders2 and event.leaders2[team - 1] or nil
end

-- every team's leader, team 1 first
function BNR:leadersOf(event)
    local list = {}
    for team = 1, self:teamCount(event) do
        list[team] = self:leaderOf(event, team)
    end
    return list
end

-- the team this player leads (nil: none)
function BNR:leaderTeam(event, name)
    if not event or not name then
        return nil
    end
    for team = 1, self:teamCount(event) do
        local leader = self:leaderOf(event, team)
        if leader and self:sameName(leader, name) then
            return team
        end
    end
    return nil
end

-- may invite this team into the group and give its leader the lead: who arranges, and that team's leader
function BNR:canLeadTeam(event, team)
    if self:isLocked(event) then
        return false
    end
    if self:canManage(event) then
        return true
    end
    local leader = event and self:leaderOf(event, team or 1)
    return leader ~= nil and self:sameName(leader, self:me())
end

-- Leaders of a raid of several teams work on the shared lists (ask to confirm, bench) and on their own
-- team; the other teams are their leaders' (and the officers').
function BNR:canArrange(event)
    if self:isLocked(event) then
        return false
    end
    return self:canManage(event) or (event ~= nil and self:leaderTeam(event, self:me()) ~= nil)
end

-- canManage, but not on an ended raid (what the team window and the sign-up list may change)
function BNR:canManageNow(event)
    return self:canManage(event) and not self:isLocked(event)
end

-- may move this person: who arranges, or a team's leader when the person isn't in another team (nor a leader)
function BNR:canMovePerson(event, name)
    if self:isLocked(event) then
        return false
    end
    if self:canManage(event) then
        return true
    end
    local mine = event and self:leaderTeam(event, self:me())
    if not mine or self:isLeaderOf(event, name) then
        return false
    end
    local team = self:teamOf(event, name)
    return not self:isTeam(event, team) or team == mine
end

-- may move this person there: a team's leader only to their own team or the shared lists
function BNR:canMoveTo(event, name, team)
    if self:isLocked(event) then
        return false
    end
    if self:canManage(event) then
        return true
    end
    if not self:canMovePerson(event, name) then
        return false
    end
    return not self:isTeam(event, team) or team == self:leaderTeam(event, self:me())
end

-- a team number of this raid (1..teams)
function BNR:isTeam(event, team)
    return type(team) == "number" and team >= 1 and team <= self:teamCount(event)
end

-- Who may arrange the teams (invite, place, bench, auto-fill): officers; in a one-team raid also its
-- maker and its leader. Raids of several teams are set up by officers only: their leaders invite their team.
function BNR:canManage(event)
    if not event then
        return false
    end
    if self:teamCount(event) > 1 then
        return self:amOfficer()
    end
    local me = self:me()
    if self:sameName(event.host, me) or self:sameName(self:leaderOf(event), me) then
        return true
    end
    if self.testMode then
        return false
    end
    return self:amOfficer() -- raid leaders only build the teams of their own raids
end

local function nextStamp(old)
    return math.max((old or 0) + 1, BNR:now())
end

-- (user, 1 Jan) When somebody signed up. entry.t is the time of the last change (new gear moves it), so the first one is kept beside it:
--   first = that time; firstSure = it comes from a version that writes it down. Not sure (signed up with an older version): the
--   earliest time this computer knows; it isn't sent on.
local function stampSignup(entry)
    if entry.t then
        entry.first = entry.first or entry.t
        entry.t = nextStamp(entry.t)
    else
        entry.t = nextStamp(nil)
        entry.first, entry.firstSure = entry.t, true
    end
end

function BNR:signedAt(entry)
    return entry.first or entry.t or 0
end

---------------------------------------------------------------------------
-- Officer: create / change / cancel
---------------------------------------------------------------------------
function BNR:saveEvent(fields)
    local store = self:store()
    local event = fields.id and store[fields.id]
    if not event then
        local id = ("%x%03x"):format(self:now(), math.random(0, 4095))
        event = { id = id, host = self:me() or "?", signups = {}, assign = {}, created = self:now() }
        store[id] = event
    end
    event.rev = nextStamp(event.rev)
    event.time = fields.time or event.time
    event.raid = fields.raid or event.raid
    event.title = fields.title or event.title or self:raidInfo(event.raid).name
    event.leader = fields.leader or event.leader or event.host
    event.minGS = fields.minGS or event.minGS or 0
    if fields.lasts ~= nil then
        event.lasts = fields.lasts
    end
    event.note = fields.note or event.note or ""
    event.noteCut = false -- saved from here: the note is whole (sent in full, NT when long)
    event.editedBy = self:me() -- who made this change: checked by everyone's addon (see BNR.comm.EV)
    event.continues = fields.continues or event.continues -- "Continue": the raid it goes on from (same lockout)
    local before = self:teamCount(event)
    event.teams = math.max(1, math.min(self.MAX_TEAMS, fields.teams or event.teams or 1))
    if fields.leaders then
        -- leaders of teams 2..5 travel in their own message ("LD")
        event.leaders2 = {}
        for team = 2, event.teams do
            event.leaders2[team - 1] = fields.leaders[team]
        end
        event.leadersRev = event.rev
    end
    event.status = "open"
    self:sendEvent(event)
    if event.teams < before then
        -- fewer teams now: the members of the removed teams go back to the confirmed list
        for _, place in pairs(event.assign or {}) do
            if type(place.team) == "number" and place.team > event.teams and place.team <= self.MAX_TEAMS then
                BNR.setPlace(event, place.name, self.INVITED)
            end
        end
    end
    pcall(self.ensureLeader, self, event) -- every leader is in their team, as confirmed
    self:refreshAll()
    return event
end

-- leads one of the raid's teams
function BNR:isLeaderOf(event, name)
    return self:leaderTeam(event, name) ~= nil
end

-- The raid's leader goes into the team as confirmed (signed up for them if they aren't yet).
-- Made by someone else: role from their class for now; the leader's own addon puts their real spec in.
function BNR:ensureLeader(event)
    for team = 1, self:teamCount(event) do
        self:ensureTeamLeader(event, team)
    end
end

function BNR:ensureTeamLeader(event, team)
    local leader = self:leaderOf(event, team)
    local key = leader and self:nameKey(leader)
    if not key then
        return
    end
    event.signups = event.signups or {}
    local entry = event.signups[key]
    local isMe = self:sameName(leader, self:me())
    if entry and entry.status ~= "cancelled" and self:teamOf(event, leader) == team
        and self:stateOf(event, entry) == "team" then
        return
    end
    if not entry or entry.status == "cancelled" then
        local member = self:guildMember(leader)
        local gear = self.db.gear[key]
        entry = { name = leader, note = "", ilvl = gear and gear.ilvl or 0, gs = gear and gear.gs or 0 }
        if isMe then
            local class, spec, role = self:mySpec()
            entry.class, entry.spec, entry.role = class, spec, role
        else
            entry.class = (member and member.class) or (gear and gear.class)
            entry.role = (entry.class == "PRIEST") and "HEALER" or "DAMAGER"
            entry.autoLeader = true
        end
        event.signups[key] = entry
    end
    entry.status = "signed"
    if self:teamOf(event, leader) ~= team then
        if self:teamFull(event, team) then
            -- the leader needs a place: the lowest GearScore (not a player from the group) goes back to the confirmed list
            local lowest
            for _, other in ipairs(self:membersOf(event, team)) do
                if not other.guest and not self:isLeaderOf(event, other.name) and (not lowest or (other.gs or 0) < (lowest.gs or 0)) then
                    lowest = other
                end
            end
            if lowest then
                BNR.setPlace(event, lowest.name, self.INVITED)
            end
        end
        BNR.setPlace(event, leader, team)
    end
    entry.answer = "yes"
    entry.answerT = self:placeOf(event, leader).t
    stampSignup(entry)
    self:sendSignup(event, entry)
end

-- My sign-ups carry my iLvl / GS and the spec of each role: bring them up to date when they change.
-- Not in the first two minutes after logging in: this computer's copy of my sign-ups can be old (I
-- answered on another computer, or on this one before an earlier version...); rewriting it then would
-- send that old copy as the newest one and undo my answer for the whole guild. Waiting lets the guild's
-- copy arrive first; the update is then made on it.
BNR.SETTLE = 120
function BNR:refreshMySignups()
    local since = GetTime and self.startedAt and (GetTime() - self.startedAt) or self.SETTLE
    if since < self.SETTLE then
        if not self.mineLater then
            self.mineLater = true
            self:after(self.SETTLE - since + 1, function()
                BNR.mineLater = nil
                BNR:refreshMySignups()
            end)
        end
        return
    end
    local gear = self:myGear()
    local now = self:now()
    for _, event in ipairs(self:eventList()) do
        local entry = self:mySignup(event)
        if entry and entry.status ~= "cancelled" and (event.time or 0) > now then
            local changed = false
            -- 1.1.12: the highest GS since signing up stays (gear for another spec, a fishing pole...: no drop)
            if gear and (gear.gs or 0) > (entry.gs or 0) then
                entry.ilvl, entry.gs = gear.ilvl, gear.gs
                changed = true
            end
            if self.specForRole then
                -- Since 1.1.8 the spec is picked when signing up: it stays. The talents only fill in a spec
                -- that's missing or doesn't go with the role (signed up by a leader, or an older version).
                -- (They used to set both: a warlock with Affliction as mainspec and Destruction as offspec,
                -- both DPS, came back Affliction / Affliction after logging in again.)
                local _, class = UnitClass("player")
                local function fits(spec, role)
                    return self:specFits(class, spec, role)
                end
                local spec, offSpec = entry.spec, entry.offSpec
                if not fits(spec, entry.role) then
                    spec = self:specForRole(entry.role) or spec
                end
                if entry.offRole and not fits(offSpec, entry.offRole) then
                    offSpec = self:specForRole(entry.offRole)
                    if offSpec == spec and entry.offRole == entry.role then
                        offSpec = nil -- (the offspec isn't the mainspec again)
                    end
                end
                if spec ~= entry.spec or offSpec ~= entry.offSpec then
                    entry.spec, entry.offSpec = spec, offSpec
                    changed = true
                end
            end
            if changed then
                stampSignup(entry)
                self:sendSignup(event, entry)
            end
        end
    end
    self:refreshAll()
end

-- My addon: raids I lead where someone else signed me up get my real spec and gear
function BNR:checkMyLeads()
    local me = self:me()
    for _, event in ipairs(self:eventList()) do
        local entry = self:mySignup(event)
        if entry and entry.autoLeader and self:isLeaderOf(event, me) and not self:isLocked(event) then
            local class, spec, role = self:mySpec()
            local gear = self.db.gear[self:nameKey(me) or ""]
            entry.autoLeader = nil
            entry.class, entry.spec = class or entry.class, spec
            if role and self:canPlay(class, role) then
                entry.role = role
            end
            if gear then
                entry.ilvl, entry.gs = gear.ilvl or entry.ilvl, gear.gs or entry.gs
            end
            stampSignup(entry)
            self:sendSignup(event, entry)
            self:sendGear(me)
        end
    end
end

function BNR:deleteEvent(event)
    event.rev = nextStamp(event.rev)
    event.status = "deleted"
    event.cancelledBy = self:me()
    event.editedBy = self:me()
    self:sendEvent(event)
    -- the history keeps it: who made it, who cancelled it
    self:writeHistory(event, true)
    self:slimCancelled(event)
    self:refreshAll()
end

-- 1.1.11: a cancelled raid keeps only what says which raid it was and who cancelled it: no sign-ups, no team
-- places, no note (they were most of the saved file: 42 of 49 raids, 58 of 93 KB). Sign-ups and places that
-- still come for it are ignored. (rev 0: a shell waiting for its raid, see shell(): not one of these)
function BNR:slimCancelled(event)
    if type(event) ~= "table" or event.status ~= "deleted" or (event.rev or 0) == 0 then
        return
    end
    event.signups, event.assign = {}, {}
    event.note, event.noteCut = nil, nil
    event.late = nil
end

local function slimmed(event)
    return event.status == "deleted" and (event.rev or 0) > 0
end

---------------------------------------------------------------------------
-- Member: sign up / cancel / answer an invite to the team
---------------------------------------------------------------------------
function BNR:mySignup(event)
    return event and event.signups and event.signups[self:nameKey(self:me()) or ""]
end

local function updateMine(event, change)
    local me = BNR:me()
    if not me or not event or BNR:isLocked(event) then
        return
    end
    local key = me:lower()
    local entry = event.signups[key] or { name = me }
    local class, spec = BNR:mySpec()
    local gear = BNR:myGear()
    if not gear then
        BNR:updateMyGear(false)
        gear = BNR:myGear()
    end
    stampSignup(entry)
    local keptSpec, keptOffSpec, keptRole, keptOffRole = entry.spec, entry.offSpec, entry.role, entry.offRole
    local keptStatus, keptGS, keptIlvl = entry.status, entry.gs or 0, entry.ilvl or 0
    entry.class, entry.spec = class, spec
    entry.ilvl, entry.gs = gear and gear.ilvl or 0, gear and gear.gs or 0
    change(entry)
    -- the spec that plays each picked role (from my two specs); none: the role's icon shows
    if BNR.specForRole then
        local known = BNR:specForRole(entry.role)
        if known then
            entry.spec = known
        elseif entry.spec and BNR.TREE_NAMES[class or ""] then
            -- the spec in use plays another role than the one picked: don't show it
            for tree, name in ipairs(BNR.TREE_NAMES[class]) do
                if name == entry.spec and BNR:treeRole(class, tree) ~= entry.role then
                    entry.spec = nil
                end
            end
        end
        entry.offSpec = entry.offRole and BNR:specForRole(entry.offRole) or nil
    end
    -- the spec picked when signing up wins (a druid's Feral Combat as DPS or as tank...), and stays on later
    -- changes (an answer, a note) as long as the role is the same
    if entry.pickedSpec then
        entry.spec, entry.specPicked = entry.pickedSpec, true
        entry.offSpec = entry.pickedOffSpec
    else
        -- (not only when picked on this computer: the flag isn't sent, a copy from the guild doesn't have it.
        -- A spec that goes with the role was picked, or is right anyway)
        if entry.role == keptRole and BNR:specFits(class, keptSpec, keptRole) then
            entry.spec = keptSpec
        end
        if entry.offRole and entry.offRole == keptOffRole and BNR:specFits(class, keptOffSpec, keptOffRole) then
            entry.offSpec = keptOffSpec
        end
    end
    entry.pickedSpec, entry.pickedOffSpec = nil, nil
    -- 1.1.12: the highest GS since signing up stays, unless this starts over: a new sign-up (first, or after
    -- cancelling) or another role / spec (other gear then)
    local fresh = keptStatus == nil or keptStatus == "cancelled" or entry.status == "cancelled"
    local otherSpec = entry.role ~= keptRole or (keptSpec ~= nil and entry.spec ~= keptSpec)
    if not fresh and not otherSpec and keptGS > (entry.gs or 0) then
        entry.gs, entry.ilvl = keptGS, keptIlvl
    end
    if fresh then
        entry.first, entry.firstSure = entry.t, true -- (again after cancelling: at the end of the line)
    end
    event.signups[key] = entry
    BNR:sendSignup(event, entry)
    BNR:refreshAll()
    return entry
end

-- offRole: the offspec's role (nil: none). A sign-up again after cancelling starts over: no answer, out of the team.
-- spec / offSpec: the spec picked with each role ("Feral Combat"); nil: the one of my talents that plays it
-- Change my spec (and role, offspec, note) after signing up: only before the raid starts. Where I stand
-- stays (team, bench, confirmed, my answer): the leader sees the new spec in the list.
function BNR:canChangeSignup(event)
    local mine = self:mySignup(event)
    local state = mine and self:stateOf(event, mine)
    return mine ~= nil and event.status ~= "deleted" and (event.time or 0) > self:now()
        and state ~= "cancelled" and state ~= "removed" and state ~= "rejected"
end

-- In a team, a member can't change: the team was built around that spec and role. The leader moves them
-- back to "Confirmed" first (a leader can always change theirs).
function BNR:changeBlockedByTeam(event)
    local mine = self:mySignup(event)
    return mine ~= nil and self:stateOf(event, mine) == "team" and not self:isLeaderOf(event, self:me())
end

function BNR:changeSignup(event, role, note, offRole, spec, offSpec)
    if not self:canChangeSignup(event) or self:changeBlockedByTeam(event) then
        return false
    end
    updateMine(event, function(entry)
        local _, class = UnitClass("player")
        entry.role = role or entry.role
        entry.offRole = (offRole and (offRole ~= entry.role or (offSpec and offSpec ~= spec)) and self:canPlay(class, offRole)) and offRole or nil
        entry.pickedSpec, entry.pickedOffSpec = spec, entry.offRole and offSpec or nil
        if note ~= nil then
            entry.note, entry.noteCut = note, nil -- typed here: whole
        end
    end)
    return true
end

function BNR:signUp(event, role, note, offRole, spec, offSpec)
    if self:isLocked(event) then
        return -- (1.1.12) ended: read-only
    end
    local old = self:mySignup(event)
    local place = self:placeOf(event, self:me())
    if place and place.team == self.REJECTED then
        if not self.signingLater then
            self:print(BNR.T("%s didn't take you for %s: you can't sign up for it again."):format(place.by or "?", event.title))
        end
        return
    end
    if place and place.team == self.REMOVED then
        -- cleared away after cancelling / saying no: signing up again starts over
        BNR.setPlace(event, self:me(), 0)
        old = old or {}
        old.status = "cancelled"
    end
    local again = old and old.status == "cancelled"
    if again and self:teamOf(event, self:me()) ~= 0 then
        BNR.setPlace(event, self:me(), 0)
    end
    updateMine(event, function(entry)
        if again then
            entry.answer, entry.answerT = nil, nil
        end
        entry.status = "signed"
        entry.role = role or entry.role
        local _, class = UnitClass("player")
        entry.offRole = (offRole and (offRole ~= entry.role or (offSpec and offSpec ~= spec)) and self:canPlay(class, offRole)) and offRole or nil
        entry.pickedSpec, entry.pickedOffSpec = spec, entry.offRole and offSpec or nil -- (used just below, not sent)
        entry.fromGroup = nil -- signed up by themselves now: their own role counts
        entry.asked, entry.askedBy = nil, nil
        if note ~= nil then
            entry.note, entry.noteCut = note, nil -- typed here: whole
        end
    end)
    self:sendGear(self:me())
    -- a raid over several days: the days after this one too (quietly: one line is enough)
    if not self.signingLater then
        self.signingLater = true
        for _, day in ipairs(self:laterDays(event)) do
            local dayPlace = self:placeOf(day, self:me())
            if not (dayPlace and dayPlace.team == self.REJECTED) then
                pcall(self.signUp, self, day, role, note, offRole, spec, offSpec)
            end
        end
        self.signingLater = nil
    end
end

---------------------------------------------------------------------------
-- Leader / officer: take someone off the sign-up list
--   signed up      -> "not taken" (with a note); they see who and why, and can't sign up again
--   cancelled / no -> cleared away (they may sign up again)
---------------------------------------------------------------------------
function BNR:canTakeOff(event, entry)
    if not (event and entry) or self:sameName(entry.name, self:me()) or self:isLeaderOf(event, entry.name) then
        return nil
    end
    if not (self:canArrange(event) and self:canMovePerson(event, entry.name)) then
        return nil
    end
    local state = self:stateOf(event, entry)
    if state == "signed" then
        return "reject"
    elseif state == "cancelled" or state == "declined" then
        return "remove"
    end
    return nil
end

local function takeOff(event, name, team, note)
    local key = BNR:nameKey(name)
    if not key or BNR:isLocked(event) then
        return
    end
    event.assign = event.assign or {}
    local place = event.assign[key] or { name = name }
    place.name = name
    place.t = nextStamp(place.t)
    place.team = team
    place.inv = nil
    place.by = BNR:me()
    place.note = note
    event.assign[key] = place
    BNR:sendAssign(event, name, place)
    BNR:refreshAll()
end

function BNR:rejectSignup(event, name, note)
    note = (BNR.cutBytes(strtrim(((note or ""):gsub("[\t\n|]", " "))), 120)) -- (never inside a letter)
    takeOff(event, name, self.REJECTED, note ~= "" and note or nil)
end

function BNR:removeSignup(event, name)
    takeOff(event, name, self.REMOVED, nil)
end

---------------------------------------------------------------------------
-- The same raid twice in one week (one lockout a week: Tuesday's reset), or two raids at the same time
---------------------------------------------------------------------------
local CLASH = 3 * 3600 -- starts less than 3 hours apart: can't do both

local function stillGoing(state)
    return type(state) == "string" and state ~= "cancelled" and state ~= "declined" and state ~= "rejected" and state ~= "removed"
end

-- which weekly lockout a raid time falls in (0 = this week, 1 = after the next reset...)
function BNR:lockoutPeriod(t)
    return math.floor(((t or 0) - self:lastWeeklyReset()) / WEEK)
end

-- a raid and the one it continues (and further continuations) are one lockout: never "the same raid twice"
-- the first day of a raid over several days (a day 3 continues day 2, which continues day 1...)
local function rootOf(event)
    local root, steps = event, 0
    while root.continues and steps < 20 do
        local before = BNR:getEvent(root.continues, true)
        if not before then
            return root.continues
        end
        root, steps = before, steps + 1
    end
    return root.id
end

-- name's other sign-ups (still going) for the same raid in the same lockout week, and those at about the same time
function BNR:otherSignups(event, name)
    local key = self:nameKey(name)
    local sameRaid, sameTime = {}, {}
    if not (event and key) then
        return sameRaid, sameTime
    end
    local week = self:lockoutPeriod(event.time)
    for _, other in ipairs(self:eventList()) do
        local entry = other.id ~= event.id and rootOf(other) ~= rootOf(event) and other.signups and other.signups[key] or nil
        local state = entry and self:stateOf(other, entry) or nil
        if entry and stillGoing(state) then
            local item = { event = other, state = state }
            if event.raid and other.raid == event.raid and self:lockoutPeriod(other.time) == week then
                table.insert(sameRaid, item)
            end
            if math.abs((other.time or 0) - (event.time or 0)) < CLASH then
                table.insert(sameTime, item)
            end
        end
    end
    return sameRaid, sameTime
end

-- one short line per raid: its title, when, its leader (crown, class colour), the state there
function BNR:otherSignupLine(item)
    local other = item.event
    local leader = self:leaderOf(other) or "?"
    local member = self:guildMember(leader)
    return ("%s  |cffc0c0c0%s|r  |TInterface\\GroupFrame\\UI-Group-LeaderIcon:11:11|t%s  %s"):format(other.title or "?",
        self:whenText(other.time), self:colorName(leader, member and member.class), self:stateText(item.state))
end

---------------------------------------------------------------------------
-- "Continue" a started raid another day: who was in it is signed up again (their role and offspec as before)
-- and asked to confirm, each straight into their old place (team / bench / confirmed): a Yes puts them back
-- there. They get the invitation letter as usual and may say No.
---------------------------------------------------------------------------
function BNR:canContinue(event)
    if not event or event.status == "cancelled" or (event.time or 0) > self:now() then
        return false -- only a raid that has started
    end
    if self:continuedBy(event) then
        return false -- it goes on already: continue from the newest one
    end
    local me = self:me()
    -- officers, or the raid's leader; the new raid must come from someone who may plan raids
    return self:canPlan(me) and (self:amOfficer() or self:isLeaderOf(event, me))
end

-- Continue by an officer who doesn't lead the raid: the raid's leader's name, online or not
-- (the officer is always asked first, so two people don't both make the next day); nil: go ahead
function BNR:continueLeaderOnline(event)
    local me = self:me()
    if not event or self:isLeaderOf(event, me) then
        return nil
    end
    for _, leader in ipairs(self:leadersOf(event)) do
        if leader and not self:sameName(leader, me) then
            return leader
        end
    end
    return nil
end

-- who would be asked: team members always when withTeam, the bench and the confirmed ones when withOthers
function BNR:continueList(source, withTeam, withOthers)
    local list = {}
    for _, entry in pairs(source.signups or {}) do
        local state = self:stateOf(source, entry)
        local wanted = (withTeam and state == "team") or (withOthers and (state == "bench" or state == "confirmed"))
        -- guild members only: a guest (added from the group) has no addon to answer with
        if wanted and not entry.guest and entry.name then
            table.insert(list, entry)
        end
    end
    return self:sortEntries(list)
end

function BNR:inviteBack(event, source, withTeam, withOthers)
    local asked = 0
    for _, old in ipairs(self:continueList(source, withTeam, withOthers)) do
        local name = old.name
        if not self:isLeaderOf(event, name) then -- the leaders are put in by the raid itself
            local key = self:nameKey(name)
            local gear = self.db.gear[key]
            local entry = event.signups[key]
            if not entry or entry.status == "cancelled" then
                entry = { name = name, class = old.class, role = old.role, spec = old.spec,
                    offRole = old.offRole, offSpec = old.offSpec, note = "",
                    ilvl = (gear and gear.ilvl) or old.ilvl or 0, gs = (gear and gear.gs) or old.gs or 0 }
                event.signups[key] = entry
            end
            entry.status = "signed"
            entry.answer, entry.answerT = nil, nil
            stampSignup(entry)
            self:sendSignup(event, entry)
            -- straight into the old place, as a question: a Yes puts them back there
            local before = self:teamOf(source, name)
            local team = (self:isTeam(event, before) or before == self.BENCH) and before or self.INVITED
            BNR.setPlace(event, name, team) -- (defined further down the file)
            asked = asked + 1
        end
    end
    self:refreshAll()
    return asked
end

---------------------------------------------------------------------------
-- Ask: a leader asks someone who hasn't signed up. They are signed up for it and get the letter;
-- a Yes puts them with the confirmed ones (as the "+"), a No is as if nothing happened.
---------------------------------------------------------------------------
-- the role (and spec) someone plays: talents their addon sent first, then their latest own sign-up; else DPS
function BNR:knownRole(name, class)
    local key = self:nameKey(name)
    if not key then
        return "DAMAGER"
    end
    local data = self.talentStore and self:talentStore()[key]
    local spec = data and data[data.active or 1]
    if not (spec and spec.points) and data then
        spec = (data[1] and data[1].points and data[1]) or (data[2] and data[2].points and data[2]) or nil
    end
    if spec and spec.points then
        local best, bestPoints = nil, 0
        for tree = 1, 3 do
            if (spec.points[tree] or 0) > bestPoints then
                best, bestPoints = tree, spec.points[tree]
            end
        end
        class = class or spec.class
        if best and class then
            return self:treeRole(class, best), self.TREE_NAMES[class] and self.TREE_NAMES[class][best] or nil
        end
    end
    local latest
    for _, event in pairs(self:store()) do
        local entry = event.signups and event.signups[key]
        if type(entry) == "table" and entry.role and not entry.fromGroup and not entry.asked and not entry.guest
            and (not latest or (entry.t or 0) > (latest.t or 0)) then
            latest = entry
        end
    end
    if latest then
        return latest.role, latest.spec, latest.offRole, latest.offSpec
    end
    return "DAMAGER"
end

-- may I ask people to this raid (who may put someone in "+" may)
function BNR:canAsk(event)
    -- not once it started: the letter only asks about raids still to come
    return event ~= nil and event.status ~= "cancelled" and (event.time or 0) > self:now() and self:canArrange(event)
end

-- not in this raid yet (or taken back / cancelled by themselves); not who said no to being asked, nor who wasn't taken
function BNR:askable(event, name)
    local key = self:nameKey(name)
    if not key or self:sameName(name, self:me()) or self:isLeaderOf(event, name) then
        return false
    end
    local entry = event.signups and event.signups[key]
    if not entry then
        local place = self:placeOf(event, name)
        return not (place and place.team == self.REJECTED)
    end
    if entry.guest then
        return false
    end
    local state = self:stateOf(event, entry)
    if state == "removed" then
        return true
    end
    return state == "cancelled" and not entry.asked
end

-- who can be asked: guild members with BNR RTR (online or not)
function BNR:askCandidates(event)
    local list, seen = {}, {}
    local function add(name, class, online)
        local key = self:nameKey(name)
        if not key or seen[key] or not self:hasAddon(name) or not self:askable(event, name) then
            return
        end
        seen[key] = true
        local gear = self.db.gear[key]
        local role, spec = self:knownRole(name, class)
        table.insert(list, { name = name, class = class, online = online and true or false, role = role, spec = spec,
            gs = gear and gear.gs or 0, ilvl = gear and gear.ilvl or 0 })
    end
    for _, member in pairs(self.guild) do
        add(member.name, member.class, member.online)
    end
    if self.testMode then
        for _, other in pairs(self:store()) do
            for _, entry in pairs(other.signups or {}) do
                if type(entry) == "table" and entry.name and not entry.guest then
                    add(entry.name, entry.class, self:isOnline(entry.name))
                end
            end
        end
    end
    return list
end

function BNR:askToRaid(event, name)
    if not (event and self:canAsk(event) and self:askable(event, name)) then
        return false
    end
    local key = self:nameKey(name)
    local member = self:guildMember(name)
    local old = event.signups[key]
    local class = (member and member.class) or (old and old.class)
    local role, spec, offRole, offSpec = self:knownRole(name, class)
    local gear = self.db.gear[key]
    local entry = { name = (member and member.name) or (old and old.name) or name, class = class, role = role, spec = spec,
        offRole = offRole, offSpec = offSpec, note = "", status = "signed", asked = true, askedBy = self:me(),
        ilvl = (gear and gear.ilvl) or 0, gs = (gear and gear.gs) or 0, t = nextStamp(old and old.t) }
    entry.first, entry.firstSure = entry.t, true
    event.signups[key] = entry
    self:sendSignup(event, entry)
    BNR.setPlace(event, entry.name, self.INVITED) -- the letter (setPlace is defined further down the file)
    self:refreshAll()
    return true
end

-- the "-" on someone asked who hasn't answered: gone again, as if never asked (they can be asked again)
function BNR:takeBackAsk(event, name)
    if self:isLocked(event) then
        return
    end
    local entry = event.signups[self:nameKey(name) or ""]
    if entry then
        entry.status = "cancelled"
        stampSignup(entry)
        self:sendSignup(event, entry)
    end
    takeOff(event, name, self.REMOVED, nil)
end

-- asked by a leader and said no: not shown anywhere (older versions show them as cancelled)
function BNR:askDeclined(entry)
    return type(entry) == "table" and entry.asked and entry.status == "cancelled" or false
end

local function leaderStays(event)
    if BNR:isLeaderOf(event, BNR:me()) then
        BNR:print("You lead this raid. To step out, ask an officer to pick another leader.")
        return true
    end
end

function BNR:cancelSignup(event)
    if self:isLocked(event) or leaderStays(event) then
        return
    end
    updateMine(event, function(entry)
        entry.status = "cancelled"
    end)
    -- a raid over several days: from this day on
    if not self.signingLater then
        self.signingLater = true
        for _, day in ipairs(self:laterDays(event)) do
            local mine = self:mySignup(day)
            if mine and mine.status ~= "cancelled" and not self:isLeaderOf(day, self:me()) then
                pcall(self.cancelSignup, self, day)
            end
        end
        self.signingLater = nil
    end
end

-- answer: "yes" or "no" to being added to the team
function BNR:answerInvite(event, answer)
    if answer == "no" and leaderStays(event) then
        return
    end
    local place = self:placeOf(event, self:me())
    if not place or self:teamOf(event, self:me()) == 0 then
        return
    end
    updateMine(event, function(entry)
        entry.answer = answer
        entry.answerT = place.t
        if entry.asked then
            if answer == "no" then
                entry.status = "cancelled" -- asked by a leader, didn't want to: as if nothing happened
            else
                entry.asked, entry.askedBy = nil, nil -- coming: an ordinary sign-up from now on
            end
        end
    end)
end

function BNR:hasActiveSignup()
    for _, event in ipairs(self:eventList()) do
        local entry = self:mySignup(event)
        if entry and entry.status ~= "cancelled" then
            return true
        end
    end
    return false
end

---------------------------------------------------------------------------
-- States
---------------------------------------------------------------------------
function BNR:placeOf(event, name)
    return event and event.assign and event.assign[self:nameKey(name) or ""]
end

function BNR:teamOf(event, name)
    local place = self:placeOf(event, name)
    local team = place and place.team or 0
    if team == 3 and self:teamCount(event) < 3 then
        team = self.INVITED -- test builds used 3 for "invited"
    end
    if not self:isTeam(event, team) and team ~= self.BENCH and team ~= self.INVITED then
        team = 0 -- old team numbers from earlier versions
    end
    return team
end

-- Their answer counts for this invite: given after they were invited (moving between the team page's
-- columns keeps it; taken back to the sign-up list and invited again asks again)
function BNR:answered(entry, place)
    if not (entry and place and entry.answerT) then
        return false
    end
    if not place.inv then
        -- a place without its invite time came from a 1.0.x copy (they don't send it): moving
        -- someone keeps their answer, so their last answer is the best guess
        return true
    end
    return entry.answerT >= place.inv
end

-- state key of a sign-up (see BNR.STATES)
function BNR:stateOf(event, entry)
    if not entry then
        return nil
    end
    local place = self:placeOf(event, entry.name)
    if place and place.team == self.REJECTED then
        return "rejected"
    elseif place and place.team == self.REMOVED then
        return "removed"
    end
    local status = OLD_STATUS[entry.status] or entry.status
    if status == "cancelled" then
        return "cancelled"
    end
    local team = self:teamOf(event, entry.name)
    if team == 0 then
        return "signed"
    end
    if self:answered(entry, place) then
        if entry.answer ~= "yes" then
            return "declined"
        end
        return self:isTeam(event, team) and "team" or team == self.BENCH and "bench" or "confirmed"
    end
    return "pending" -- no answer yet: it waits, it is never taken as a no
end

-- said yes (in the team, on the bench or waiting on the team page)
function BNR:saidYes(event, entry)
    local state = self:stateOf(event, entry)
    return state == "team" or state == "bench" or state == "confirmed"
end

function BNR:stateText(state)
    local info = self.STATES[state or ""]
    if not info then
        return "|cff909090" .. BNR.T("Not signed up") .. "|r"
    end
    return ("|cff%s%s|r"):format(info.color, BNR.T(info.text))
end

-- an invite to the team that still waits for my answer
function BNR:myPendingInvite(event)
    return self:stateOf(event, self:mySignup(event)) == "pending"
end

-- the leader asked me and I haven't answered yet (also in the last hour, when the list already shows "declined"):
-- the question can still be shown and answered until the start
function BNR:myOpenQuestion(event)
    local entry = self:mySignup(event)
    local place = self:placeOf(event, self:me())
    if not entry or not place or (OLD_STATUS[entry.status] or entry.status) == "cancelled" then
        return false
    end
    local team = self:teamOf(event, self:me())
    return team ~= 0 and not self:answered(entry, place) and (event.time or 0) > self:now()
end

---------------------------------------------------------------------------
-- The team
---------------------------------------------------------------------------
local function setPlace(event, name, team)
    local key = BNR:nameKey(name)
    if not key or BNR:isLocked(event) then
        return -- (1.1.12) an ended raid's team stays as it was
    end
    event.assign = event.assign or {}
    local place = event.assign[key] or { name = name }
    local before = place.team or 0
    place.name = name
    place.t = nextStamp(place.t)
    place.team = team
    if team == 0 then
        place.inv = nil
    elseif before == 0 or not place.inv then
        place.inv = place.t -- invited now: an answer from before doesn't count
    end
    event.assign[key] = place
    BNR:sendAssign(event, name, place)
    if BNR:sameName(name, BNR:me()) then
        -- I moved myself (asked myself to confirm...): the same notice as when someone else does it
        local id = event.id
        BNR:after(0.3, function()
            BNR:notifyPlace(id)
        end)
    end
end
BNR.setPlace = setPlace

function BNR:sortEntries(list)
    table.sort(list, function(a, b)
        local ra, rb = ROLE_ORDER[a.role or "DAMAGER"] or 3, ROLE_ORDER[b.role or "DAMAGER"] or 3
        if ra ~= rb then
            return ra < rb
        end
        if (a.gs or 0) ~= (b.gs or 0) then
            return (a.gs or 0) > (b.gs or 0)
        end
        return (a.name or "") < (b.name or "")
    end)
    return list
end

-- sign-ups in the team (1), on the bench (9), invited (3) or not placed (0); cancelled sign-ups are never listed
-- Who is in one place of a raid: a team (1, 2...), the bench (BENCH), asked (INVITED) or nowhere yet (0).
-- For 0 / INVITED it keeps who said no ("Declined": the sign-up list shows them); for a team / the bench it
-- doesn't. Players from outside the guild are only ever in a team / on the bench.
-- (Not placed yet, without who said no: BNR:unplacedMembers.)
function BNR:membersOf(event, team)
    local list = {}
    for _, entry in pairs(event.signups or {}) do
        -- players from outside the guild (added from the group) are only ever in the team / on the bench
        local state = self:stateOf(event, entry)
        -- who said no doesn't count in the team / on the bench (they show in the sign-up list as Declined)
        local out = state == "cancelled" or state == "rejected" or state == "removed"
            or (state == "declined" and team ~= 0 and team ~= self.INVITED)
        if not out and self:teamOf(event, entry.name) == team and not (entry.guest and team == 0) then
            table.insert(list, entry)
        end
    end
    return self:sortEntries(list)
end

-- Signed up and not placed yet (not in a team, not on the bench): signed up, asked and waiting, or said yes.
-- Without who said no, cancelled, was turned down or taken off, and without players from outside the guild.
function BNR:unplacedMembers(event)
    local list = {}
    for _, entry in pairs(event and event.signups or {}) do
        local place = self:teamOf(event, entry.name)
        if not entry.guest and (place == 0 or place == self.INVITED) then
            local state = self:stateOf(event, entry)
            if state == "signed" or state == "pending" or state == "confirmed" then
                table.insert(list, entry)
            end
        end
    end
    return self:sortEntries(list)
end

-- the team page's first column: invited and said yes, not placed in the team or on the bench yet
function BNR:confirmedPool(event)
    local list = {}
    for _, entry in ipairs(self:membersOf(event, self.INVITED)) do
        if self:stateOf(event, entry) == "confirmed" then
            table.insert(list, entry)
        end
    end
    return list
end

function BNR:teamFull(event, team)
    return #self:membersOf(event, team or self.TEAM) >= self:raidSize(event)
end

-- everyone in any of the raid's teams
function BNR:teamMembers(event)
    local list = {}
    for team = 1, self:teamCount(event) do
        for _, entry in ipairs(self:membersOf(event, team)) do
            table.insert(list, entry)
        end
    end
    return list
end

local function teamFullError(event)
    local text = BNR.TC(BNR.T("The team is full (%d players)."):format(BNR:raidSize(event)))
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(text, 1, 0.15, 0.15, 1)
    else
        BNR:print(text)
    end
end

-- Move a member: 0 = not placed, 1 = the team, 9 = bench. Returns false when the team is full.
function BNR:assign(event, name, team)
    if self:isLocked(event) then
        return false
    end
    local leads = self:leaderTeam(event, name)
    if leads and team ~= leads and self:teamOf(event, name) == leads then
        local text = BNR.TC(BNR.T("The leader stays in the team."))
        if UIErrorsFrame and UIErrorsFrame.AddMessage then
            UIErrorsFrame:AddMessage(text, 1, 0.15, 0.15, 1)
        else
            BNR:print(text)
        end
        return false
    end
    if self:isTeam(event, team) and self:teamOf(event, name) ~= team and self:teamFull(event, team) then
        teamFullError(event)
        return false
    end
    if self:teamOf(event, name) == team then
        return true
    end
    setPlace(event, name, team)
    local entry = event.signups[self:nameKey(name) or ""]
    if entry and entry.guest and (team == 0 or team == self.INVITED) then
        -- not in the guild: out of the team means out of the raid
        entry.status = "cancelled"
        stampSignup(entry)
        self:sendSignup(event, entry)
    end
    self:refreshAll()
    return true
end

function BNR:roleCounts(list)
    local counts = { TANK = 0, HEALER = 0, DAMAGER = 0, gs = 0 }
    for _, entry in ipairs(list) do
        counts[entry.role or "DAMAGER"] = (counts[entry.role or "DAMAGER"] or 0) + 1
        if (entry.gs or 0) > 0 then -- unknown gear doesn't pull the average down
            counts.gs = counts.gs + entry.gs
            counts.withGS = (counts.withGS or 0) + 1
        end
    end
    counts.avgGS = (counts.withGS or 0) > 0 and math.floor(counts.gs / counts.withGS + 0.5) or 0
    return counts
end

function BNR:stateCounts(event)
    local counts = { total = 0 }
    for key in pairs(self.STATES) do
        counts[key] = 0
    end
    for _, entry in pairs(event.signups or {}) do
        local state = self:stateOf(event, entry)
        if not entry.guest and not self:askDeclined(entry) then -- players from outside the guild didn't sign up
            counts[state] = counts[state] + 1
            if state ~= "cancelled" and state ~= "declined" and state ~= "rejected" and state ~= "removed" then -- who said no isn't counted
                counts.total = counts.total + 1
            end
        end
    end
    return counts
end

-- Auto-fill: build the team from the team and "not placed" (bench stays bench).
-- Each role gets its usual number of places (2 tanks, 3 healers, 5 DPS for 10 players...), strongest
-- GearScore first; free places go to the strongest left. Whoever doesn't fit goes back to "not placed"
-- (the lowest GearScore of a role that has too many). The raid leader always stays in.
-- Returns how many were added and how many were taken out.
-- How many tanks / healers / DPS auto-fill takes: what the leader chose last time for this raid,
-- else the usual numbers. Never more than the raid's size in total.
function BNR:fillTargets(event)
    local size = self:raidSize(event)
    local key = self:raidInfo(event.raid).key or event.raid
    local saved = self.db.settings.fillTargets and self.db.settings.fillTargets[key]
    local base = saved or self.ROLE_TARGETS[key] or { math.floor(size / 10), math.floor(size / 4), size - math.floor(size / 10) - math.floor(size / 4) }
    local targets = { base[1], base[2], base[3] }
    while targets[1] + targets[2] + targets[3] > size do
        local biggest = (targets[3] >= targets[2] and targets[3] >= targets[1]) and 3 or (targets[2] >= targets[1] and 2 or 1)
        targets[biggest] = targets[biggest] - 1
    end
    return targets
end

function BNR:saveFillTargets(event, targets)
    local key = self:raidInfo(event.raid).key or event.raid
    self.db.settings.fillTargets = self.db.settings.fillTargets or {}
    self.db.settings.fillTargets[key] = { targets[1], targets[2], targets[3] }
end

-- targets: { tanks, healers, dps } from the Auto-fill window. Each role gets exactly up to its number
-- (highest GearScore first); places nobody fits stay open.
function BNR:autoFill(event, targets)
    if self:isLocked(event) then
        return 0, 0, 0
    end
    local size = self:raidSize(event)
    local teams = self:teamCount(event)
    local chosenTargets = targets ~= nil
    targets = targets or self:fillTargets(event)
    local limit = { TANK = targets[1], HEALER = targets[2], DAMAGER = targets[3] }
    -- from the teams and the confirmed members (bench stays bench; only who said yes is on the team page)
    local candidates = {}
    for _, entry in ipairs(self:teamMembers(event)) do
        table.insert(candidates, entry)
    end
    for _, entry in ipairs(self:confirmedPool(event)) do
        if self:isOnline(entry.name) or self:isLeaderOf(event, entry.name) then
            -- offline members aren't added by auto-fill (they can still be dragged in by hand)
            table.insert(candidates, entry)
        end
    end
    self:sortEntries(candidates) -- by role, strongest first
    -- each team: how many, how many of each role, the GearScore sum (to keep the teams even)
    local box = {}
    for team = 1, teams do
        box[team] = { count = 0, gs = 0, TANK = 0, HEALER = 0, DAMAGER = 0 }
    end
    local target = {}
    local function put(entry, team)
        target[entry] = team
        local b = box[team]
        b.count = b.count + 1
        b.gs = b.gs + (entry.gs or 0)
        b[entry.role or "DAMAGER"] = b[entry.role or "DAMAGER"] + 1
    end
    -- leaders stay in their team, players from outside the guild stay where they are
    for _, entry in ipairs(candidates) do
        local leads = self:leaderTeam(event, entry.name)
        local now = self:teamOf(event, entry.name)
        if leads then
            put(entry, leads)
        elseif entry.guest and self:isTeam(event, now) then
            put(entry, now)
        end
    end
    -- the best team for the next player: room for their role, fewest of that role, then the weakest team
    local function pick(role, anyRole)
        local best
        for team = 1, teams do
            local b = box[team]
            if b.count < size and (anyRole or b[role] < limit[role]) then
                local avg = b.count > 0 and b.gs / b.count or 0
                local bestAvg = best and (box[best].count > 0 and box[best].gs / box[best].count or 0)
                if not best or b[role] < box[best][role] or (b[role] == box[best][role] and avg < bestAvg) then
                    best = team
                end
            end
        end
        return best
    end
    for _, entry in ipairs(candidates) do -- strongest first within each role
        if not target[entry] then
            local team = pick(entry.role or "DAMAGER")
            if team then
                put(entry, team)
            end
        end
    end
    if not chosenTargets then
        local rest = {}
        for _, entry in ipairs(candidates) do
            if not target[entry] then
                table.insert(rest, entry)
            end
        end
        table.sort(rest, function(x, y) return (x.gs or 0) > (y.gs or 0) end)
        for _, entry in ipairs(rest) do
            local team = pick(entry.role or "DAMAGER", true)
            if team then
                put(entry, team)
            end
        end
    end
    local added, removed, placed = 0, 0, 0
    for _, entry in ipairs(candidates) do
        local now = self:teamOf(event, entry.name)
        local want = target[entry]
        if want then
            placed = placed + 1
            if now ~= want then
                setPlace(event, entry.name, want)
                if not self:isTeam(event, now) then
                    added = added + 1
                end
            end
        elseif self:isTeam(event, now) then
            setPlace(event, entry.name, self.INVITED) -- back to the confirmed members
            removed = removed + 1
        end
    end
    self:refreshAll()
    return added, removed, size * teams - placed
end

function BNR:clearTeams(event)
    if self:isLocked(event) then
        return
    end
    for _, place in pairs(event.assign or {}) do
        -- every team goes back to the confirmed members (they keep their yes; the bench keeps its mark)
        if self:isTeam(event, place.team) and not self:isLeaderOf(event, place.name) then
            setPlace(event, place.name, self.INVITED)
        end
    end
    self:refreshAll()
end

---------------------------------------------------------------------------
-- Merging what other players send (newest wins)
---------------------------------------------------------------------------
function BNR:mergeEvent(incoming)
    if not incoming.id or incoming.id == "" then
        return
    end
    local store = self.db.events
    local event = store[incoming.id]
    if event and (event.rev or 0) >= incoming.rev then
        return
    end
    if not event then
        event = { id = incoming.id, signups = {}, assign = {} }
        store[incoming.id] = event
    end
    for key, value in pairs(incoming) do
        event[key] = value
    end
    self:slimCancelled(event) -- (1.1.11: cancelled: only the raid itself is kept)
    if self.applyLongNote and self.noteWait[incoming.id] then
        self:applyLongNote(incoming.id) -- its whole note may have come first
    end
    self:syncHeard(incoming.id)
    self:refreshAll()
end

-- A sign-up or a place can arrive before its event: keep it in a shell until the event shows up
local shellsNow = {} -- [id] = made since this login: the clean-up at login leaves it (its raid may be on the way)
local function shell(id)
    local store = BNR.db.events
    if not store[id] then
        shellsNow[id] = true
        store[id] = { id = id, rev = 0, time = 0, status = "deleted", signups = {}, assign = {} }
    end
    return store[id]
end

local VALID = { signed = true, cancelled = true, tentative = true, confirmed = true, declined = true }

-- An answer is never undone by an older copy of the sign-up: the newest answer (the highest answerT) stays,
-- whichever copy is newer. (A member answered on one computer, then logged in on another one that still had
-- the sign-up from before: that copy came out as the newest and took the answer away from everyone.)
-- An answer only counts for the invite it answers (see BNR:answered), so a kept old answer never says yes to
-- a newer invite. Cancelling and signing up again starts over: no answer is kept across a cancellation.
local function keepAnswer(into, from)
    if not (from and into and from.answerT) or (into.answerT or 0) >= from.answerT then
        return false
    end
    if from.status == "cancelled" or into.status == "cancelled" then
        return false
    end
    into.answer, into.answerT = from.answer, from.answerT
    if not from.asked then
        into.asked, into.askedBy = nil, nil -- (said yes to a letter: an ordinary sign-up from then on)
    end
    return true
end
BNR.keepAnswer = keepAnswer

function BNR:mergeSignup(id, incoming)
    local key = self:nameKey(incoming.name)
    if not id or id == "" or not key or not VALID[incoming.status or ""] then
        return
    end
    local event = shell(id)
    if slimmed(event) then
        return -- (1.1.11) a cancelled raid keeps no sign-ups
    end
    if self:changedAfterEnd(event, incoming.t) then
        self:noteLate(event, "s", key, incoming.t)
        return -- (1.1.12) changed after the raid ended (an older version): the ended raid stays as it was
    end
    local old = event.signups[key]
    if old and old.t == incoming.t and incoming.firstSure and not old.firstSure then
        old.first, old.firstSure = incoming.first, true -- (the same copy had come through an older version)
        self:refreshAll()
    end
    if old and (old.t or 0) >= incoming.t then
        -- older copy: only its answer can be newer
        if keepAnswer(old, incoming) then
            self:syncHeard(id)
            self:refreshAll()
        end
        return
    end
    keepAnswer(incoming, old)
    if old and not incoming.firstSure and old.status ~= "cancelled" and incoming.status ~= "cancelled" then
        incoming.first, incoming.firstSure = self:signedAt(old), old.firstSure -- (changed with an older version)
    end
    -- 1.1.12: the highest GS since signing up stays, also when the sender's version (1.1.11 or older) sends a
    -- lower one (other gear, a fishing pole). Starts over after cancelling, or with another role / spec.
    if old and old.status ~= "cancelled" and incoming.status ~= "cancelled"
        and old.role == incoming.role and (old.spec == nil or incoming.spec == nil or old.spec == incoming.spec)
        and (old.gs or 0) > (incoming.gs or 0) then
        incoming.gs, incoming.ilvl = old.gs, old.ilvl
    end
    event.signups[key] = incoming
    self:syncHeard(id)
    if self.applySignupNote and self.signupNoteWait[id .. "|" .. key] then
        self:applySignupNote(id, key) -- its whole note may have come first
    end
    self:refreshAll()
end

function BNR:mergeAssign(id, name, incoming)
    local key = self:nameKey(name)
    if not id or id == "" or not key then
        return
    end
    local event = shell(id)
    if slimmed(event) then
        return -- (1.1.11) a cancelled raid keeps no team places
    end
    if self:changedAfterEnd(event, incoming.t) then
        self:noteLate(event, "a", key, incoming.t)
        return -- (1.1.12) as mergeSignup
    end
    local old = event.assign[key]
    if old and (old.t or 0) == incoming.t and old.team == incoming.team and not old.inv and incoming.inv then
        -- the same move, but this copy knows when they were invited (1.0.x never sends that, and a
        -- copy relayed by one of them may have come first): keep the fuller one
        old.inv = incoming.inv
        self:syncHeard(id)
        self:refreshAll()
        return
    end
    if old and (old.t or 0) >= incoming.t then
        return
    end
    incoming.name = name
    event.assign[key] = incoming
    self:syncHeard(id)
    self:refreshAll()
    if self:sameName(name, self:me()) and (not old or old.team ~= incoming.team) then
        -- tell me (a moment later, when the event itself has surely arrived)
        self:cancelPending("NOTE" .. id)
        self:schedule("NOTE" .. id, 2, function()
            BNR:notifyPlace(id)
        end)
    end
end

-- At the weekly reset the old raids go away (cards of raids that never got an "Event" message only at login).
-- Their history entries get a note "removed at the weekly reset"; a team leader writes theirs first if missing.
function BNR:pruneOld(login)
    if self.testMode or not self.db then
        return
    end
    local now = self:now()
    local last = self:lastWeeklyReset()
    local removed = false
    for id, event in pairs(self.db.events) do
        local shellOnly = (event.time or 0) == 0
        if (shellOnly and login and not shellsNow[id]) or (not shellOnly and self:isExpired(event, now, last)) then
            if not shellOnly and event.status ~= "deleted" then
                local myTeam = self:me() and self:leaderTeam(event, self:me())
                if myTeam and not self.db.history[self:historyID(event, myTeam)] then
                    self:writeHistory(event, false, myTeam)
                end
                for team = 1, self:teamCount(event) do
                    local entry = self.db.history[self:historyID(event, team)]
                    if entry then
                        entry.autoRemoved = true
                    end
                end
            end
            self.db.events[id] = nil
            self.db.asked[id] = nil
            self.db.warned[id] = nil
            removed = true
        end
    end
    if removed and not login then
        self:refreshAll()
    end
end

---------------------------------------------------------------------------
-- Notices to me: added to the team (answer Yes / No / Later), put on the bench (just a notice)
---------------------------------------------------------------------------
function BNR:notifyPlace(id)
    local event = self:getEvent(id)
    if not event then
        return
    end
    local place = self:placeOf(event, self:me())
    if place and place.team == self.REJECTED then
        self:print(BNR.T("|cffff6060%s didn't take you for %s.|r"):format(place.by or "?", event.title)
            .. ((place.note and place.note ~= "") and (" \"" .. place.note .. "\"") or ""))
        return
    end
    local team = self:teamOf(event, self:me())
    if team ~= 0 and self:myOpenQuestion(event) then
        self.UI:showNotice(event, "invite")
    elseif team == self.BENCH then
        self.UI:showNotice(event, "bench")
    elseif self:isTeam(event, team) and self:stateOf(event, self:mySignup(event)) == "team"
        and not self:isLeaderOf(event, self:me()) then -- (a leader is in their own team: nothing to say, once a day of several)
        if self:teamCount(event) > 1 then
            self:print(BNR.T("You are in team %d of %s. Leader: %s."):format(team, event.title, self:leaderOf(event, team) or "?"))
        else
            self:print(BNR.T("You are in the team of %s."):format(event.title))
        end
    end
end

-- Runs every minute (and once after login)
function BNR:checkReminders(login)
    if self.testMode then
        return
    end
    local now = self:now()
    local warn = (self.db.settings.startWarnMinutes or 30) * 60
    for _, event in ipairs(self:eventList()) do
        local entry = self:mySignup(event)
        local place = self:placeOf(event, self:me())
        local untilStart = event.time - now
        if entry and place and (place.team or 0) ~= 0 and untilStart > -1800 then
            local answered = self:answered(entry, place)
            -- was the question really shown for this invite (not hidden by a fight or an instance)?
            local asked = self.db.asked[event.id]
            local shown = type(asked) == "table" and asked.inv == (place.inv or place.t or 0)
            -- no answer is never taken as a no: the question waits (and the leader sees "Waiting to confirm")
            if not answered and untilStart > 0 and (login or not shown) and self:myOpenQuestion(event) then
                -- never shown yet (missed while busy, or it came while we couldn't read it): show it now
                self.UI:showNotice(event, "invite")
            end
        end
        -- 30 minutes before the start: everyone who said yes, and the leader
        local coming = self:stateOf(event, entry) == "team" or self:sameName(self:leaderOf(event), self:me())
        if coming and untilStart <= warn and untilStart > 0 and not self.db.warned[event.id] and not self:isBusy() then
            self.db.warned[event.id] = true
            self:print(BNR.T("|cffffd040%s starts %s!|r"):format(event.title, self:countdown(event.time)))
            if RaidNotice_AddMessage and RaidWarningFrame then
                RaidNotice_AddMessage(RaidWarningFrame, BNR.TC(BNR.T("%s starts %s!"):format(event.title, self:countdown(event.time))), ChatTypeInfo.RAID_WARNING)
            end
            self.UI:showNotice(event, "soon") -- pop-up, bell and the blinking WoW icon on the taskbar
        end
    end
end

-- A bell, and the WoW icon on the Windows taskbar blinks (like a whisper) when the game isn't in front
function BNR:alert(sound)
    if self.db.settings.sound ~= false and PlaySound then
        sound = sound or (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960
        pcall(PlaySound, sound, "Master") -- "Master" so it rings even with sound effects off
    end
    if FlashClientIcon then
        pcall(FlashClientIcon)
    end
end

BNR:whenLoaded(function()
    -- (1.1.11) the cancelled raids saved by older versions: slimmed once
    for _, event in pairs(BNR.db and BNR.db.events or {}) do
        BNR:slimCancelled(event)
    end
    C_Timer.NewTicker(60, function()
        BNR:checkReminders(false)
        BNR:refreshAll() -- pending turns into declined one hour before the start
    end)
end)

---------------------------------------------------------------------------
-- Leader: invite the team into the group, give the lead away
---------------------------------------------------------------------------
-- Invite All: first everyone already in your group goes into the team (as confirmed), then the rest
-- of the team who is online gets an invite.
function BNR:inviteTeam(event, team)
    team = team or self:leaderTeam(event, self:me()) or 1
    if self.testMode then
        return self:print("Test mode: no invites are sent.")
    end
    local ok, added, full = true, 0, 0
    if self:canManage(event) or team == self:leaderTeam(event, self:me()) then
        -- who arranges the teams, and a leader for their own team, put players from the group into it
        ok, added, full = pcall(self.addGroupToTeam, self, event, true, team)
    end
    if ok and (added or 0) > 0 then
        self:print(BNR.T("Added from the group: %d."):format(added)
            .. ((full or 0) > 0 and ("  " .. BNR.T("The team is full: %d left out."):format(full)) or ""))
    elseif not ok then
        self:print("Could not add your group to the team.")
    end
    -- who is already in your group (no second invite for them)
    local inGroup = {}
    if IsInGroup() then
        for index = 1, GetNumGroupMembers() do
            local unit = IsInRaid() and ("raid" .. index) or ("party" .. index)
            local name = UnitExists(unit) and self:unitFullName(unit)
            if name then
                inGroup[self:nameKey(name)] = true
            end
        end
    end
    local queue, already = {}, 0
    for _, entry in ipairs(self:membersOf(event, team)) do
        if not self:sameName(entry.name, self:me()) and self:stateOf(event, entry) ~= "declined" then
            local member = self:guildMember(entry.name)
            if inGroup[self:nameKey(entry.name) or ""] then
                already = already + 1
            elseif member and member.online then
                -- the name exactly as the guild list has it ("First-Last"): what the game's own invite uses.
                -- Without it: "First-Last" built from the stored "First Last".
                table.insert(queue, member.raw or (entry.name:gsub(" ", "-")))
            end
        end
    end
    if #queue == 0 then
        return self:print(already > 0 and "Everyone of this team who is online is already in your group." or "Nobody from this team is online.")
    end
    self.inviteQueue = queue
    self:print(BNR.T("Inviting %d member(s)..."):format(#queue))
    self:pumpInvites()
end

local function invite(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(name)
    elseif InviteUnit then
        InviteUnit(name)
    end
end

-- open the chat box to whisper someone (right-click "Whisper")
function BNR:whisper(name)
    local member = self:guildMember(name)
    local target = (member and member.raw) or (name:gsub(" ", "-"))
    if ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(target)
    elseif ChatFrame_SendTell then
        ChatFrame_SendTell(target)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat("/w " .. target .. " ")
    end
end

-- one player into my group (right-click "Invite to Party")
function BNR:invitePlayer(name)
    local member = self:guildMember(name)
    self.inviteQueue = self.inviteQueue or {}
    table.insert(self.inviteQueue, (member and member.raw) or (name:gsub(" ", "-")))
    self:pumpInvites()
end

-- A party holds 5: invite 4, turn it into a raid when the first one joins, then invite the rest
function BNR:pumpInvites()
    local queue = self.inviteQueue
    if not queue or #queue == 0 then
        self.inviteQueue = nil
        return
    end
    local room = 4 - (IsInGroup() and GetNumSubgroupMembers() or 0)
    if IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") and #queue > room then
        -- more than the party holds: make it a raid
        if C_PartyInfo and C_PartyInfo.ConvertToRaid then
            C_PartyInfo.ConvertToRaid()
        elseif ConvertToRaid then
            ConvertToRaid()
        end
    end
    local limit = IsInRaid() and #queue or math.min(#queue, 4 - (IsInGroup() and GetNumSubgroupMembers() or 0))
    for _ = 1, math.max(0, limit) do
        invite(table.remove(queue, 1))
    end
    if #queue > 0 then
        self.invitesWaiting = true -- the rest go out once the group became a raid
    else
        self.inviteQueue = nil
    end
end

BNR:on("GROUP_ROSTER_UPDATE", function()
    if BNR.invitesWaiting and IsInGroup() then
        BNR.invitesWaiting = false
        C_Timer.After(0.5, function()
            BNR:pumpInvites()
        end)
    end
end)

function BNR:promoteLeader(event, team)
    local leader = self:leaderOf(event, team or self:leaderTeam(event, self:me()) or 1)
    if not leader then
        return
    end
    if not IsInGroup() or not UnitIsGroupLeader("player") then
        return self:print("You need to be the group leader to give the lead away.")
    end
    for index = 1, GetNumGroupMembers() do
        local unit = IsInRaid() and ("raid" .. index) or ("party" .. index)
        if UnitExists(unit) and self:sameName(self:unitFullName(unit), leader) then
            PromoteToLeader(unit)
            return self:print(BNR.T("%s is now the group leader."):format(leader))
        end
    end
    self:print(BNR.T("%s is not in your group yet."):format(leader))
end

---------------------------------------------------------------------------
-- Who is in your group right now (a green check next to their name on the team page and in the list)
---------------------------------------------------------------------------
BNR.groupKeys = {}

function BNR:updateGroupKeys()
    wipe(self.groupKeys)
    if not IsInGroup() then
        return
    end
    for index = 1, GetNumGroupMembers() do
        local unit = IsInRaid() and ("raid" .. index) or ("party" .. index)
        local ok, name = pcall(self.unitFullName, self, unit)
        if ok and name and not (issecretvalue and issecretvalue(name)) then
            self.groupKeys[self:nameKey(name) or ""] = true
        end
    end
end

function BNR:inMyGroup(name)
    local key = self:nameKey(name)
    return key ~= nil and self.groupKeys[key] == true and not self:sameName(name, self:me())
end

BNR:onRefresh(function()
    if BNR.db and not BNR.testMode then
        BNR:checkMyLeads()
    end
end)

BNR:on("GROUP_ROSTER_UPDATE", function()
    BNR:updateGroupKeys()
    if not BNR.groupRefreshPending then
        BNR.groupRefreshPending = true
        C_Timer.After(0.5, function()
            BNR.groupRefreshPending = nil
            BNR:refreshAll()
        end)
    end
end)
BNR:on("PLAYER_ENTERING_WORLD", function()
    BNR:updateGroupKeys()
end)

---------------------------------------------------------------------------
-- Leader: put everyone who is in your group into the team, as confirmed.
-- Not signed up yet: a sign-up is made for them (role from the group, else their class; gear if their
-- addon sent it). Players from outside the guild only go into the team, marked "not in the guild".
---------------------------------------------------------------------------
local function roleFor(unit, class)
    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    if ok and (role == "TANK" or role == "HEALER" or role == "DAMAGER") then
        return role
    end
    if class == "PRIEST" then
        return "HEALER"
    end
    local roles = BNR.CLASS_ROLES[class or ""]
    if roles and not roles.DAMAGER then
        return roles.HEALER and "HEALER" or "TANK"
    end
    return "DAMAGER"
end
BNR.roleFor = roleFor

-- Leader: change the role of someone they added from the group (the others pick their own role)
function BNR:setRole(event, name, role)
    local entry = event.signups[self:nameKey(name) or ""]
    if self:isLocked(event) or not entry or entry.role == role or not (entry.fromGroup or entry.autoLeader or self:sameName(entry.name, self:me())) then
        return
    end
    entry.role = role
    stampSignup(entry)
    self:sendSignup(event, entry)
    self:refreshAll()
end

function BNR:addGroupToTeam(event, quiet, team)
    team = team or 1
    if not IsInGroup() or not event or not event.signups or self:isLocked(event) then
        return 0, 0
    end
    local size = self:raidSize(event)
    local added, full = 0, 0
    for index = 1, GetNumGroupMembers() do
        local unit = IsInRaid() and ("raid" .. index) or (index == 1 and "player" or ("party" .. (index - 1)))
        local ok, name = pcall(self.unitFullName, self, unit)
        if ok and name and not (issecretvalue and issecretvalue(name)) then
            local key = self:nameKey(name)
            local entry = event.signups[key]
            local now = self:teamOf(event, name)
            local placed = self:isTeam(event, now) -- already in a team (this one or another): stays there
            local confirmed = entry and entry.status ~= "cancelled" and self:stateOf(event, entry) == "team"
            if not (placed and confirmed) then
                if not placed and #self:membersOf(event, team) >= size then
                    full = full + 1
                else
                    if not entry or entry.status == "cancelled" then
                        local _, _, class = pcall(UnitClass, unit)
                        if BNR.hasSecret(class) then
                            class = nil
                        end
                        local member = self:guildMember(name)
                        class = (type(class) == "string" and class) or (member and member.class)
                        local gear = self.db.gear[key]
                        entry = { name = name, class = class, role = roleFor(unit, class), note = "",
                            ilvl = gear and gear.ilvl or 0, gs = gear and gear.gs or 0, fromGroup = true,
                            guest = (member == nil and IsInGuild()) or nil }
                        event.signups[key] = entry
                    end
                    entry.status = "signed"
                    if not placed then
                        setPlace(event, name, team)
                    end
                    -- in the group already: counts as a yes
                    entry.answer = "yes"
                    entry.answerT = self:placeOf(event, name).t
                    stampSignup(entry)
                    self:sendSignup(event, entry)
                    added = added + 1
                end
            end
        end
    end
    self:refreshAll()
    if not quiet then
        self:print(BNR.T("Added from the group: %d."):format(added)
            .. (full > 0 and ("  " .. BNR.T("The team is full: %d left out."):format(full)) or ""))
    end
    return added, full
end
