local _, BNR = ...

-- Raid lockouts: which bosses each member already killed this week.
-- The game only tells an addon about its own player's lockouts, so every addon reads its own
-- (after logging in, after a boss kill) and sends them to the guild. Officers and leaders see them
-- in the tooltip of a name: "Barrow Deeps 1/8: Chillhowl".
-- Everything ends at the weekly reset: a lockout is kept only until the next reset (the sooner of the
-- game's own end and the reset), is checked again every time it is shown, and old ones are thrown away.
--   lockouts[nameKey] = { t, name, raids = { [raidID] = { name, raid, expires, total, killed = { [index] = boss } } } }
--
--   LK0 t count                                         "my lockouts as of t" (count 0 = none)
--   LK  t raidID expires total raidKey gameName bosses kills   (kills: 1.2.1, how many in all) one raid; bosses "2=Chillhowl~5=..." (long lists: several LK)
--   LKQ                                                  "I just logged in": everyone sends theirs

local WEEK = 7 * 86400
local BOSS_SEP = "~"

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

-- "The Barrow Deeps" / "Onyxia’s Lair" -> "barrow deeps" / "onyxias lair" (the game may use a curly apostrophe)
local function raidID(name)
    name = tostring(name or ""):lower():gsub("\226\128\153", "'"):gsub("^the%s+", ""):gsub("'", ""):gsub("%s+", " ")
    return strtrim and strtrim(name) or name
end

local ONYXIA_INSTANCE = 249

-- the Forever Dungeon Journal addon, when installed: raid names in the game's language, boss lists
local function journal()
    local fdj = _G.ForeverDungeonJournal_NS
    return type(fdj) == "table" and fdj or nil
end

-- the planner's raid key for a raid name from the game (nil when it isn't one of ours)
function BNR:raidKeyOf(gameName, instanceID)
    if tonumber(instanceID) == ONYXIA_INSTANCE then
        return "ONYXIA"
    end
    local id = raidID(gameName)
    if id == "" then
        return nil
    end
    local fdj = journal()
    for _, raid in ipairs(self.RAIDS) do
        local names = { raid.name }
        if fdj and type(fdj.RaidName) == "function" then
            local ok, translated = pcall(fdj.RaidName, raid.key) -- the raid's name in the game's language
            if ok and type(translated) == "string" then
                table.insert(names, translated)
            end
        end
        for _, name in ipairs(names) do
            local ours = raidID(name)
            if id == ours or (#ours >= 6 and id:find(ours, 1, true)) or (#id >= 6 and ours:find(id, 1, true)) then
                return raid.key
            end
        end
    end
end

-- how many bosses a raid has (the game says it; the Dungeon Journal as a fallback)
function BNR:bossCount(raidKey)
    local fdj = journal()
    for _, raid in ipairs(fdj and type(fdj.RAIDS) == "table" and fdj.RAIDS or {}) do
        if raid.key == raidKey and type(raid.bosses) == "table" then
            return #raid.bosses
        end
    end
    return 0
end

function BNR:lockoutStore()
    if self.testMode then
        return self.testLockouts or {}
    end
    return self.db.lockouts
end

---------------------------------------------------------------------------
-- Mine
---------------------------------------------------------------------------
function BNR:readMyLockouts()
    if not GetNumSavedInstances or not GetSavedInstanceInfo then
        return nil
    end
    local okCount, count = pcall(GetNumSavedInstances)
    if not okCount or type(count) ~= "number" or secret(count) then
        return nil
    end
    local now = self:now()
    local reset = self:nextWeeklyReset()
    local raids = {}
    for index = 1, count do
        local ok, name, _, seconds, _, locked, _, _, isRaid, _, _, encounters, _, _, instanceID = pcall(GetSavedInstanceInfo, index)
        if ok and not secret(name) and not secret(seconds) and not secret(isRaid) and not secret(locked)
            and not secret(encounters) and type(name) == "string" and isRaid and locked
            and type(seconds) == "number" and seconds > 0 then
            local key = self:raidKeyOf(name, not secret(instanceID) and instanceID or nil)
            local entry = { name = name, raid = key, total = type(encounters) == "number" and encounters or 0,
                -- never past the weekly reset, even if the game says longer (an extended lockout)
                expires = math.min(now + seconds, reset), killed = {} }
            local any = false
            for boss = 1, entry.total do
                local okBoss, bossName, _, killed = pcall(GetSavedInstanceEncounterInfo, index, boss)
                if okBoss and not secret(bossName) then
                    self:learnBossName(key, boss, bossName) -- (every boss, killed or not: the Boss list tab)
                end
                if okBoss and not secret(bossName) and not secret(killed) and type(bossName) == "string" and killed then
                    entry.killed[boss] = bossName
                    any = true
                end
            end
            if any then
                raids[raidID(name)] = entry
            end
        end
    end
    return raids
end

local function signature(raids)
    local parts = {}
    for id, entry in pairs(raids or {}) do
        local bosses = {}
        for index in pairs(entry.killed) do
            table.insert(bosses, index)
        end
        table.sort(bosses)
        table.insert(parts, id .. ":" .. table.concat(bosses, ","))
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

-- reads my lockouts; sends them when they changed (or always with force)
function BNR:checkMyLockouts(force)
    if self.testMode or not self.db then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        self.lockoutsAfterCombat = true -- the game may hide values in combat: read them afterwards
        return
    end
    local raids = self:readMyLockouts()
    if not raids then
        return
    end
    local me = self:me()
    local key = me and self:nameKey(me)
    if not key then
        return
    end
    local sig = signature(raids)
    local changed = sig ~= self.lockoutSig
    self.lockoutSig = sig
    self.db.lockouts[key] = { t = self:now(), name = me, raids = raids }
    self:noteMyWeek(key, raids)
    if changed or force then
        self:sendMyLockouts()
    end
end

-- (user, 30 Dec) A raid going on over the weekly reset: the game forgets its bosses then. What I had killed is kept
-- here through the week after. myWeeks[nameKey] = { now = { week, t, raids = { [raidKey] = { [index] = true } } }, before = the same }
function BNR:noteMyWeek(key, raids)
    local week = self:lastWeeklyReset()
    local mine = self.db.myWeeks[key] or {}
    if mine.now and (mine.now.week or 0) < week - 600 then
        mine.before = mine.now
    end
    mine.now = { week = week, t = self:now(), raids = {} }
    for _, raid in pairs(raids) do
        if raid.raid then
            local killed = {}
            for index in pairs(raid.killed) do
                killed[index] = true
            end
            mine.now.raids[raid.raid] = killed
        end
    end
    self.db.myWeeks[key] = mine
end

-- mine of the lockout week that began then; nil: not read in that week
function BNR:myWeekOf(name, week)
    local mine = self.db.myWeeks[self:nameKey(name or "") or ""]
    for _, one in pairs(mine or {}) do
        if math.abs((one.week or 0) - week) < 600 then
            return one
        end
    end
end

function BNR:sendMyLockouts()
    local me = self:me()
    local mine = me and self.db.lockouts[self:nameKey(me) or ""]
    if not mine then
        return
    end
    mine.t = self:now()
    self:sendLockoutsOf(mine, "LK")
end

-- kind "LK": my own; "LR" + about: someone else's, passed on (Bosses.lua)
function BNR:sendLockoutsOf(whose, kind, about)
    local t = whose.t
    local count = 0
    for _ in pairs(whose.raids) do
        count = count + 1
    end
    local function post(name, ...)
        if about then
            self:send(name, about, ...)
        else
            self:send(name, ...)
        end
    end
    local most = about and 100 or 140 -- (the name takes room)
    post(kind .. "0", t, count)
    for id, entry in pairs(whose.raids) do
        local bosses = {}
        for index, boss in pairs(entry.killed) do
            table.insert(bosses, index .. "=" .. boss:gsub("[~=\t]", " "))
        end
        table.sort(bosses, function(a, b) return tonumber(a:match("^%d+")) < tonumber(b:match("^%d+")) end)
        -- long lists go in several messages
        local chunk = {}
        local length = 0
        local function flush()
            post(kind, t, id, entry.expires, entry.total, entry.raid or "", entry.name, table.concat(chunk, BOSS_SEP), #bosses)
            chunk, length = {}, 0
        end
        for _, part in ipairs(bosses) do
            if length + #part > most and #chunk > 0 then
                flush()
            end
            table.insert(chunk, part)
            length = length + #part + 1
        end
        if #chunk > 0 then
            flush()
        end
    end
end

-- 1.1.11: only who sees lockouts (in the tooltips of names: GM, officers, raid-leader ranks, the leader of a
-- raid) asks for them and keeps the others'. Before, every login made every online member send theirs to
-- everyone, and every member kept all of them (~21 KB) without ever seeing them. Members still send their own.
function BNR:wantsLockouts()
    if self.testMode then
        return true
    end
    local me = self:me()
    if not me or not self.db then
        return false
    end
    if self:canPlan(me) then
        return true
    end
    for _, event in pairs(self:store()) do
        if type(event) == "table" and event.status ~= "deleted" and not self:isExpired(event) and self:isLeaderOf(event, me) then
            return true
        end
    end
    return false
end

-- "send me your lockouts" (once a session: after logging in, or when a leader opens their raid)
function BNR:askLockouts()
    if self.lockoutsAsked or self.testMode or not self:wantsLockouts() then
        return
    end
    self.lockoutsAsked = true
    self:send("LKQ")
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
-- (1.1.11) a member doesn't keep the others' lockouts; (1.2.1) but the leaders' of the raids planned, for the
-- Boss list tab
function BNR:keepsLockoutsOf(name)
    return self:sameName(name, self:me()) or self:wantsLockouts() or self:leadsAnyRaid(name)
end

BNR.comm.LK0 = function(sender, t, count)
    t = tonumber(t) or 0
    local key = BNR:nameKey(sender)
    if not key then
        return
    end
    if not BNR:keepsLockoutsOf(sender) then
        return
    end
    local old = BNR.db.lockouts[key]
    if old and (old.t or 0) > t then
        return
    end
    BNR:cancelPending("LR" .. key) -- (they are here themself: nobody needs to pass it on)
    -- a fresh list: what came before is replaced (none = no lockouts any more)
    BNR.db.lockouts[key] = { t = t, name = sender, raids = {}, count = tonumber(count) }
    BNR:refreshAll()
end

-- the same, passed on by someone else (Bosses.lua): only when it is newer
function BNR:lockoutHead(name, t, count)
    local key = self:nameKey(name)
    local old = key and self.db.lockouts[key]
    if key and not (old and (old.t or 0) >= t) then
        self.db.lockouts[key] = { t = t, name = name, raids = {}, count = tonumber(count) }
        self:refreshAll()
    end
end

BNR.comm.LK = function(sender, ...)
    BNR:lockoutRaid(sender, ...)
end

function BNR:lockoutRaid(sender, t, id, expires, total, raidKey, gameName, bosses, kills)
    t = tonumber(t) or 0
    expires = tonumber(expires) or 0
    local entry = BNR.db.lockouts[BNR:nameKey(sender) or ""]
    if not entry or entry.t ~= t or not id or id == "" then
        return
    end
    local now = BNR:now()
    -- ended, or from before the last weekly reset: thrown away; never kept past the next reset
    expires = math.min(expires, BNR:nextWeeklyReset())
    if expires <= now or t < BNR:lastWeeklyReset() then
        entry.gone = entry.gone or {}
        entry.gone[id] = true -- (it came, it just doesn't count any more)
        return
    end
    local raid = entry.raids[id]
    if not raid then
        raid = { name = gameName or id, raid = (raidKey ~= "" and raidKey) or BNR:raidKeyOf(gameName), expires = expires,
            total = tonumber(total) or 0, killed = {} }
        entry.raids[id] = raid
    end
    raid.kills = tonumber(kills) or raid.kills
    for part in (bosses or ""):gmatch("[^" .. BOSS_SEP .. "]+") do
        local index, boss = part:match("^(%d+)=(.+)$")
        if index then
            raid.killed[tonumber(index)] = boss
        end
    end
    BNR:refreshAll()
end

-- someone logged in: send mine (once, a few seconds later)
BNR.comm.LKQ = function()
    BNR:schedule("LKME", 2 + math.random() * 6, function()
        local me = BNR:me()
        local mine = me and BNR.db.lockouts[BNR:nameKey(me) or ""]
        if mine and next(mine.raids) then
            BNR:answering(function()
                BNR:sendMyLockouts()
            end)
        end
    end)
end

---------------------------------------------------------------------------
-- Cleaning up: ended lockouts go, and everything from before the last weekly reset
---------------------------------------------------------------------------
function BNR:pruneLockouts()
    if not self.db then
        return
    end
    local now = self:now()
    local last = self:lastWeeklyReset()
    local nextReset = self:nextWeeklyReset()
    for key, entry in pairs(self.db.lockouts) do
        for id, raid in pairs(entry.raids or {}) do
            if (raid.expires or 0) <= now or (raid.expires or 0) > nextReset + 300 then
                entry.raids[id] = nil
                entry.gone = entry.gone or {}
                entry.gone[id] = true
            end
        end
        if (entry.t or 0) < last then
            self.db.lockouts[key] = nil -- sent before the reset: nothing of it counts any more
        end
    end
    for key, mine in pairs(self.db.myWeeks) do
        for part, one in pairs(mine) do
            if (one.week or 0) < last - WEEK - 600 then
                mine[part] = nil
            end
        end
        if not next(mine) then
            self.db.myWeeks[key] = nil
        end
    end
    for key, raids in pairs(self.db.teamKills) do
        for raid, bosses in pairs(raids) do
            for index, t in pairs(bosses) do
                if t < last then
                    bosses[index] = nil
                end
            end
            if not next(bosses) then
                raids[raid] = nil
            end
        end
        if not next(raids) then
            self.db.teamKills[key] = nil
        end
    end
end

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------
-- someone's lockout for a raid of ours (checked again here: never shows anything past its end)
function BNR:lockoutOf(name, raidKey)
    local entry = self:lockoutStore()[self:nameKey(name) or ""]
    if not entry then
        return nil, false
    end
    local now = self:now()
    if (entry.t or 0) < self:lastWeeklyReset() then
        return nil, false -- from before the reset: as if we knew nothing
    end
    for _, raid in pairs(entry.raids or {}) do
        if raid.raid == raidKey and (raid.expires or 0) > now and (raid.expires or 0) <= self:nextWeeklyReset() + 300 then
            return raid, true
        end
    end
    return nil, true -- known: no kill in this raid this week
end

local function killedCount(raid)
    local count = 0
    for _ in pairs(raid.killed) do
        count = count + 1
    end
    return count
end

local function bossList(raid)
    local order = {}
    for index in pairs(raid.killed) do
        table.insert(order, index)
    end
    table.sort(order)
    local names = {}
    for _, index in ipairs(order) do
        table.insert(names, raid.killed[index])
    end
    return names
end

-- Tooltip lines for officers / leaders: this raid's bosses the member killed this week, and in red the
-- ones the team's leader hasn't killed (the member would be locked out of them with this team)
function BNR:lockoutLines(event, name, team)
    if not event then
        return {}
    end
    local me = self:me()
    if not (self:canManage(event) or self:isLeaderOf(event, me)) then
        return {}
    end
    local raidName = self:raidInfo(event.raid).name
    local raid, known = self:lockoutOf(name, event.raid)
    if not known then
        return { { BNR.T("Lockout: unknown (needs BNR RTR)"), 0.55, 0.55, 0.55 } }
    end
    if not raid then
        return { { BNR.T("%s: no boss killed this week"):format(raidName), 0.4, 1, 0.4 } }
    end
    local lines = {
        { ("%s %d/%d: %s"):format(raidName, killedCount(raid), (raid.total or 0) > 0 and raid.total or self:bossCount(event.raid),
            table.concat(bossList(raid), ", ")), 1, 0.6, 0.2, true },
    }
    -- against the team's leader (the team's progress)
    local leader = team and self:isTeam(event, team) and self:leaderOf(event, team) or nil
    if leader and not self:sameName(leader, name) then
        local theirs, leaderKnown = self:lockoutOf(leader, event.raid)
        if leaderKnown then
            local extra = {}
            for index, boss in pairs(raid.killed) do
                if not (theirs and theirs.killed[index]) then
                    table.insert(extra, { index, boss })
                end
            end
            table.sort(extra, function(a, b) return a[1] < b[1] end)
            if #extra > 0 then
                local names = {}
                for _, item in ipairs(extra) do
                    table.insert(names, item[2])
                end
                table.insert(lines, { BNR.T("Killed bosses team %d hasn't: %s"):format(team, table.concat(names, ", ")), 1, 0.25, 0.25, true })
            end
        end
    end
    return lines
end

---------------------------------------------------------------------------
-- When to read
---------------------------------------------------------------------------
local function askGame()
    if RequestRaidInfo then
        pcall(RequestRaidInfo)
    end
end

BNR:on("UPDATE_INSTANCE_INFO", function()
    BNR:checkMyLockouts(BNR.lockoutsForce)
    BNR.lockoutsForce = nil
end)

-- a boss died: ask the game for the new lockout
local function afterKill()
    BNR:after(3, askGame)
end
BNR:on("BOSS_KILL", afterKill)
BNR:on("ENCOUNTER_END", function(_, _, _, _, success)
    if success == 1 or success == true then
        afterKill()
    end
end)

BNR:on("PLAYER_REGEN_ENABLED", function()
    if BNR.lockoutsAfterCombat then
        BNR.lockoutsAfterCombat = nil
        BNR:after(2, askGame)
    end
    -- in a raid the kill event may have been hidden in combat: look again
    local ok, inInstance, kind = pcall(IsInInstance)
    if ok and inInstance and kind == "raid" then
        BNR:after(3, askGame)
    end
end)

BNR:whenLoaded(function()
    BNR:pruneLockouts()
    BNR:after(8, function()
        if BNR.testMode then
            return
        end
        BNR.lockoutsForce = true -- the first read after login is always sent
        askGame()
        BNR:askLockouts() -- (1.1.11: only GM / officers / leaders ask)
    end)
    C_Timer.NewTicker(60, function()
        local last = BNR:lastWeeklyReset()
        if BNR.lockoutWeek and BNR.lockoutWeek ~= last then
            BNR.lockoutSig = nil -- the weekly reset just passed: read and send again (now empty)
            BNR.lockoutsForce = true
            askGame()
        end
        BNR.lockoutWeek = last
        BNR:pruneLockouts()
        -- (1.1.11) a member (rank known, leading no raid) drops the others' lockouts kept from before
        local _, rankName = GetGuildInfo("player")
        if rankName and not BNR.testMode and not BNR.lockoutsAsked then
            BNR:askLockouts() -- (an officer whose rank wasn't known yet 8 s after logging in: asks now)
        end
        if rankName and not BNR.testMode and not BNR:wantsLockouts() then
            for key, entry in pairs(BNR.db.lockouts) do
                if not BNR:keepsLockoutsOf(entry.name or key) then
                    BNR.db.lockouts[key] = nil
                end
            end
        end
    end)
end)
