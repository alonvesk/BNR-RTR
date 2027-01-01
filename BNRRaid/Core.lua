-- BNR Ready to Raid: raid sign-ups and teams for the Blades N Roses guild (WoW Forever)
local ADDON_NAME, BNR = ...
_G.BNRRaidPlanner = BNR

BNR.version = "1.2.5"
BNR.prefix = "BNRRaid"
BNR.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
BNR.EMBLEM = BNR.MEDIA .. "Emblem"
BNR.toc = select(4, GetBuildInfo()) or 0
-- Forever runs vanilla rules on the modern client: interface 16xxx
BNR.isForever = BNR.toc >= 16000 and BNR.toc < 17000

BNR.defaults = {
    settings = {
        language = nil,
        scales = {},
        minimapAngle = 200,
        startWarnMinutes = 30,
        loginList = true,      -- small raid list after logging in, once every 12 hours
        lastLoginList = 0,  -- "raid starts in 30 min" for confirmed members and the leader
        sound = true,
    },
    gear = {},       -- [nameKey] = { t, ilvl, gs, items = { [slot] = "id:enchant:suffix" } } (any guild)
    bossNames = {},  -- [raidKey] = the bosses' names as this game gives them (Bosses.lua)
    guilds = {},     -- ["Guild-Realm"] = that guild's data (below): an alt in another guild sees none of it
}

-- Each guild's own data. BNR.db.events etc. point to the guild of the character that is logged in;
-- without a guild they are empty (and nothing is kept).
BNR.GUILD_DEFAULTS = {
    events = {},     -- [eventID] = event (see Events.lua)
    history = {},    -- [eventID] = a raid that took place, and who came (History.lua)
    tracking = {},   -- [eventID] = who the leader saw in the raid group, while it runs
    lockouts = {},   -- [nameKey] = the bosses they killed this week (Lockouts.lua), gone at the weekly reset
    asked = {},      -- [eventID] = time the confirm popup was shown
    warned = {},     -- [eventID] = true once the "starts soon" warning was shown
    addonUsers = {}, -- [nameKey] = last time their addon was heard
    versions = {},   -- [nameKey] = the BNR RTR version they last logged in with
    chatLimit = {},  -- the game's last "messages are limited" lines: how many we had just sent (Comm.lua)
    syncStale = {},  -- the last answer that brought nothing new: from whom, a few lines of it (Sync.lua)
    myTrouble = {},  -- my own last trouble catching up (SyncReport.lua), kept 7 days
    teamKills = {},  -- [leaderKey][raid][boss] = when I saw it killed with that leader (Bosses.lua), until the weekly reset
    myWeeks = {},    -- [nameKey] = { now, before }: my own characters' kills of this lockout week and the last (Lockouts.lua)
    bossEnds = {},   -- [eventID] = the bosses down when that raid ended (Bosses.lua), as long as its card
    loot = {},       -- [leader|raid|week] = what dropped, who got it (Loot.lua), gone at the weekly reset (officers: after 30 days)
    rollCheck = {},  -- were the game's roll numbers the same on another computer? (Loot.lua)
    troubles = {},   -- [nameKey] = trouble others reported (officers only)
    bigDrafts = {},  -- [id] = who was there when a 40-man boss died, until an officer loads it (Points.lua), kept 30 days
    bigRaids = {},   -- [ONYXIA][id] = a loaded raid: who came, who won what (PointsLoad.lua); the scores are counted from these
    bigSwitch = {},  -- { on, t, by }: the guild master turned "Big Raids" on or off (PointsSync.lua)
    bigLeader = {},  -- [ONYXIA] = { name, t, by }: who leads the guild's raid, picked by the guild master (PointsSync.lua)
}

local function copyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            copyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

-- Chat lines: translated, without accents (chat uses the players' own font)
local function chatArgs(...)
    local out = {}
    for index = 1, select("#", ...) do
        local value = select(index, ...)
        out[index] = type(value) == "string" and BNR.TC(value) or value
    end
    return unpack(out, 1, select("#", ...))
end

function BNR:print(...)
    print("|cff967FD2BNR RTR|r:", chatArgs(...))
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local EventFrame = CreateFrame("Frame")
BNR.handlers = {}

function BNR:on(event, fn)
    if not self.handlers[event] then
        self.handlers[event] = {}
        pcall(EventFrame.RegisterEvent, EventFrame, event) -- Forever errors on events it doesn't have
    end
    table.insert(self.handlers[event], fn)
end

-- In combat (dungeons, raids) the game can hand addons "secret" values (chat text, names) that can't
-- be read or compared. Events carrying one are skipped: nothing of ours needs them in combat.
local function hasSecret(...)
    if not issecretvalue then
        return false
    end
    for index = 1, select("#", ...) do
        if issecretvalue((select(index, ...))) then
            return true
        end
    end
    return false
end
BNR.hasSecret = hasSecret

EventFrame:SetScript("OnEvent", function(_, event, ...)
    if hasSecret(...) then
        if event == "CHAT_MSG_ADDON" then
            BNR.missedComm = true -- a guild message we couldn't read: catch up once out of combat
        end
        return
    end
    for _, fn in ipairs(BNR.handlers[event] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then
            geterrorhandler()(err)
        end
    end
end)

BNR.onLoad = {}
function BNR:whenLoaded(fn)
    table.insert(self.onLoad, fn)
end

function BNR:after(seconds, fn)
    return C_Timer.NewTimer(seconds, fn)
end

-- Every window that shows data redraws itself here
BNR.refreshers = {}
function BNR:onRefresh(fn)
    table.insert(self.refreshers, fn)
end

function BNR:refreshAll()
    if self.refreshPending then
        return
    end
    self.refreshPending = true
    C_Timer.After(0.05, function()
        BNR.refreshPending = false
        for _, fn in ipairs(BNR.refreshers) do
            local ok, err = pcall(fn)
            if not ok then
                geterrorhandler()(err)
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Time: every time is stored as server time (same number for everyone),
-- and shown in each player's own clock.
---------------------------------------------------------------------------
function BNR:now()
    return GetServerTime and GetServerTime() or time()
end

local DAY_NAMES = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONTH_NAMES = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

-- Times are shown in each computer's own clock. (The server and PC clocks can differ by a few
-- seconds; mixing them turned 20:00 into 19:59, so we don't.)
function BNR:clockShift()
    return 0
end

-- "Sun 14 Dec"
function BNR:dayText(t)
    local d = date("*t", t + 30 - self:clockShift())
    return ("%s %d %s"):format(BNR.T(DAY_NAMES[d.wday]), d.day, BNR.T(MONTH_NAMES[d.month]))
end

-- "Thursday 17 Dec, 20:00" (tooltips: the whole day, not just "Today" / "Tomorrow")
local FULL_DAY_NAMES = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
function BNR:fullDateText(t)
    local d = date("*t", t + 30 - self:clockShift())
    return ("%s %d %s, %s"):format(BNR.T(FULL_DAY_NAMES[d.wday]), d.day, BNR.T(MONTH_NAMES[d.month]), self:clockText(t))
end

-- "20:30"
function BNR:clockText(t)
    return date("%H:%M", t + 30 - self:clockShift()) -- to the nearest minute
end

-- "Today", "Tomorrow" or "Sun 14 Dec"
function BNR:whenText(t)
    local shift = self:clockShift()
    local today = date("%Y-%m-%d", time())
    local tomorrow = date("%Y-%m-%d", time() + 86400)
    local day = date("%Y-%m-%d", t + 30 - shift)
    local prefix
    if day == today then
        prefix = BNR.T("Today")
    elseif day == tomorrow then
        prefix = BNR.T("Tomorrow")
    else
        prefix = self:dayText(t)
    end
    return prefix .. " " .. self:clockText(t)
end

-- "in 2h 15m", "started 10m ago"
function BNR:countdown(t)
    local diff = t - self:now()
    local ago = diff < 0
    diff = math.abs(diff)
    local text
    if diff >= 86400 then
        text = ("%dd %dh"):format(math.floor(diff / 86400), math.floor(diff % 86400 / 3600))
    elseif diff >= 3600 then
        text = ("%dh %dm"):format(math.floor(diff / 3600), math.floor(diff % 3600 / 60))
    else
        text = ("%dm"):format(math.max(1, math.floor(diff / 60)))
    end
    if ago then
        return BNR.T("started %s ago"):format(text)
    end
    return BNR.T("in %s"):format(text)
end

-- Server time of a day (0 = today) at hour:minute in the player's own clock
function BNR:makeTime(dayOffset, hour, minute)
    local d = date("*t", time() + dayOffset * 86400)
    local localTime = time({ year = d.year, month = d.month, day = d.day, hour = hour, min = minute, sec = 0 })
    return localTime + self:clockShift()
end

-- Day offset (from today), hour and minute of a server time, in the player's own clock
function BNR:splitTime(t)
    local localTime = t - self:clockShift()
    local d = date("*t", localTime)
    local today = date("*t", time())
    local midnight = time({ year = today.year, month = today.month, day = today.day, hour = 12 })
    local thatNoon = time({ year = d.year, month = d.month, day = d.day, hour = 12 })
    return math.floor((thatNoon - midnight) / 86400 + 0.5), d.hour, d.min
end

---------------------------------------------------------------------------
-- Names. WoW Forever has no realms: every character has a last name ("Kael Ashford").
-- UnitName returns the last name where the realm normally goes. We store "First Last".
---------------------------------------------------------------------------
local function stripSpaces(value)
    return (value or ""):gsub("[%s%-]", ""):lower()
end

function BNR:isServerLabel(value)
    if type(value) ~= "string" or value == "" then
        return false
    end
    local realm = stripSpaces(GetRealmName())
    return realm ~= "" and stripSpaces(value) == realm
end

-- "First-Last", "First-Last-Server", "first last" -> "First Last"
function BNR:normalizeName(name)
    if type(name) ~= "string" then
        return nil
    end
    name = strtrim(name)
    if name == "" then
        return nil
    end
    local parts = { strsplit("-", (name:gsub("%s+", "-"))) }
    if #parts > 1 and self:isServerLabel(parts[#parts]) then
        table.remove(parts)
    end
    if not self.isForever then
        return parts[1]
    end
    for i, part in ipairs(parts) do
        parts[i] = part:gsub("^%l", string.upper)
    end
    return table.concat(parts, " ")
end

function BNR:nameKey(name)
    local normalized = self:normalizeName(name)
    return normalized and normalized:lower() or nil
end

-- a text cut to at most `most` bytes, never in the middle of a letter (UTF-8: a Vietnamese letter is 2-3 bytes).
-- Returns the text and true when it was cut.
function BNR.cutBytes(text, most)
    text = text or ""
    if #text <= most then
        return text, false
    end
    local cut = math.max(0, most)
    -- the byte after the cut must start a letter (not be the 2nd / 3rd byte of one)
    while cut > 0 do
        local nextByte = text:byte(cut + 1)
        if not nextByte or nextByte < 128 or nextByte >= 192 then
            break
        end
        cut = cut - 1
    end
    return text:sub(1, cut), true
end

-- the first n letters of a text (UTF-8: Vietnamese letters count as one), ".." when cut
function BNR:shortText(text, n)
    text = text or ""
    local count = 0
    for _ in text:gmatch("[^\128-\191]") do
        count = count + 1
    end
    if count <= n then
        return text, false
    end
    local cut, seen = #text, 0
    for at in text:gmatch("()[^\128-\191]") do
        seen = seen + 1
        if seen > n - 2 then
            cut = at - 1
            break
        end
    end
    return strtrim(text:sub(1, cut)) .. "..", true
end

function BNR:sameName(a, b)
    local keyA, keyB = self:nameKey(a), self:nameKey(b)
    return keyA ~= nil and keyA == keyB
end

function BNR:unitFullName(unit)
    local first, last = UnitName(unit)
    if not first or first == "" or first == UNKNOWNOBJECT then
        return nil
    end
    if self.isForever and last and last ~= "" and not self:isServerLabel(last) and not first:find(" ", 1, true) then
        return first .. " " .. last
    end
    return first
end

function BNR:me()
    return self:unitFullName("player")
end

function BNR:classColor(class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return color and (color.colorStr or "ffffffff") or "ffffffff"
end

function BNR:colorName(name, class)
    return ("|c%s%s|r"):format(self:classColor(class), name or "?")
end

---------------------------------------------------------------------------
-- Guild roster: who is online, their rank and the name to /invite them with
---------------------------------------------------------------------------
BNR.guild = {}   -- nameKey -> { name, raw, rankIndex, class, level, online }

function BNR:requestGuildRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

function BNR:scanGuild()
    if not IsInGuild() then
        wipe(self.guild)
        return
    end
    local count = GetNumGuildMembers() or 0
    if count == 0 then
        return
    end
    wipe(self.guild)
    local whole = true
    for index = 1, count do
        local raw, rankName, rankIndex, level, _, _, _, _, online, _, class = GetGuildRosterInfo(index)
        local name = self:normalizeName(raw)
        if name then
            self.guild[name:lower()] = { name = name, raw = raw, rankIndex = rankIndex, rankName = rankName, level = level, class = class, online = online and true or false }
        else
            whole = false
        end
    end
    self.guildWhole = whole -- (every name known: who isn't in it isn't in the guild)
end

function BNR:guildMember(name)
    return self.guild[self:nameKey(name) or ""]
end

function BNR:isOnline(name)
    if self:sameName(name, self:me()) then
        return true
    end
    if self.testMode and self.testOnline then
        return self.testOnline[self:nameKey(name) or ""] or false
    end
    local member = self:guildMember(name)
    return member and member.online or false
end

-- Online / offline right away, without waiting for the next guild roster update
function BNR:setOnline(name, online)
    local member = self:guildMember(name)
    if member and member.online ~= online then
        member.online = online
        self:refreshAll()
    end
end

-- "[Gimli Wildwulf] has come online." / "Gimli Wildwulf has gone offline." in the player's game language
local function systemPattern(text)
    if type(text) ~= "string" then
        return nil
    end
    local escaped = text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$|])", "%%%1")
    return "^" .. escaped:gsub("%%%%s", "(.-)") .. "$"
end

BNR:on("CHAT_MSG_SYSTEM", function(message)
    if type(message) ~= "string" or hasSecret(message) then
        return
    end
    BNR.onlinePattern = BNR.onlinePattern or systemPattern(ERR_FRIEND_ONLINE_SS)
    BNR.offlinePattern = BNR.offlinePattern or systemPattern(ERR_FRIEND_OFFLINE_S)
    if BNR.onlinePattern then
        local name = message:match(BNR.onlinePattern)
        if name then
            return BNR:setOnline(name, true)
        end
    end
    if BNR.offlinePattern then
        local name = message:match(BNR.offlinePattern)
        if name then
            return BNR:setOnline(name, false)
        end
    end
end)

-- While a BNR RTR window is open, ask the game for a fresh guild list every 15 seconds
C_Timer.NewTicker(15, function()
    local UI = BNR.UI
    if UI and ((UI.main and UI.main:IsShown()) or (UI.teams and UI.teams:IsShown())) then
        BNR:requestGuildRoster()
    end
end)

function BNR:myRankIndex()
    local _, _, rankIndex = GetGuildInfo("player")
    return rankIndex
end

-- Two kinds of planners:
--  * Officers: the guild master (rank 0), the rank under it (rank 1), every rank whose name says
--    "Officer".
--    They make, edit and cancel any raid, pick any leader and build any team.
--  * Raid leaders: ranks whose name says "Leader" (Raid Leader). They make raids that they lead
--    themselves (the leader can't be changed) and edit / cancel / build only their own raids.
local function rankHas(rankName, word)
    return type(rankName) == "string" and rankName:lower():find(word, 1, true) ~= nil
end

-- "officer", "raidleader" or nil
function BNR:rankTier(name)
    local rank, rankName
    if self:sameName(name, self:me()) then
        if IsGuildLeader and IsGuildLeader() then
            return "officer"
        end
        local _
        _, rankName, rank = GetGuildInfo("player")
    else
        local member = self:guildMember(name)
        if not member then
            return nil
        end
        rank, rankName = member.rankIndex, member.rankName
    end
    if (rank ~= nil and rank <= self:officerRankLimit()) or rankHas(rankName, "officer") then
        return "officer"
    end
    if rankHas(rankName, "leader") then
        return "raidleader"
    end
    return nil
end
-- Officers by rank number: the guild master (0) and the rank under it (1).
-- (Reading the Guild Information text is blocked for addons in this game, so there is no "rtr:N" any more.)
function BNR:officerRankLimit()
    return 1
end

-- may this player change (edit / cancel) a raid made by host: officers any raid, raid leaders only their own.
-- (Checked on the person who made the change, not only on the raid's maker: a raid whose maker lost their rank
-- or left the guild can still be changed and cancelled by an officer.)
function BNR:mayChangeRaid(editor, host)
    local tier = editor and self:rankTier(editor)
    return tier == "officer" or (tier == "raidleader" and self:sameName(editor, host))
end

function BNR:isOfficer(name)
    return self:rankTier(name) == "officer"
end

-- officers and raid leaders: their raids are accepted by everyone's addon
function BNR:canPlan(name)
    return self:rankTier(name) ~= nil
end

-- me: an officer (everything)
function BNR:amOfficer()
    if self.testMode then
        return true
    end
    return IsInGuild() and self:isOfficer(self:me())
end

-- me: may make raids (officers and raid leaders)
function BNR:canCreate()
    if self.testMode then
        return true
    end
    return IsInGuild() and self:canPlan(self:me())
end

-- me: may edit / cancel this raid (officers: any; raid leaders: the ones they made)
function BNR:canEditEvent(event)
    if not event then
        return false
    end
    return self:amOfficer() or (self:sameName(event.host, self:me()) and self:canCreate())
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
-- The saved data (a build of its own may keep it elsewhere)
function BNR:loadSaved()
    BNRRaidDB = BNRRaidDB or {}
    return BNRRaidDB
end
BNR:on("ADDON_LOADED", function(name)
    if name ~= ADDON_NAME then
        return
    end
    local saved = BNR:loadSaved()
    copyDefaults(saved, BNR.defaults)
    BNR:setupGuildData(saved, copyDefaults)
    BNR:pruneCache()
    if BNR.db.settings.startWarnMinutes == 15 then
        BNR.db.settings.startWarnMinutes = 30
    end
    for _, fn in ipairs(BNR.onLoad) do
        local ok, err = pcall(fn)
        if not ok then
            geterrorhandler()(err)
        end
    end
end)

BNR:on("GUILD_ROSTER_UPDATE", function()
    BNR:scanGuild()
    BNR:updateGuild()
    BNR:refreshAll()
end)

BNR:on("PLAYER_GUILD_UPDATE", function()
    BNR:updateGuild()
end)

---------------------------------------------------------------------------
-- Data per guild
---------------------------------------------------------------------------
local root
local current -- the bucket in use
local currentKey
local noGuild -- empty and thrown away: no guild, nothing kept

local function emptyBucket(fill)
    local bucket = {}
    fill(bucket, BNR.GUILD_DEFAULTS)
    return bucket
end

-- "Blades N Roses-Forever"; nil when not in a guild (or the game doesn't know it yet)
function BNR:guildKey()
    if not IsInGuild or not IsInGuild() then
        return nil
    end
    local ok, name, _, _, realm = pcall(GetGuildInfo, "player")
    if not ok or type(name) ~= "string" or (issecretvalue and issecretvalue(name)) or name == "" then
        return nil
    end
    if type(realm) ~= "string" or realm == "" then
        realm = GetRealmName and GetRealmName() or ""
    end
    return name .. "-" .. realm
end

function BNR:inGuild()
    return currentKey ~= nil
end

local fillDefaults
-- data from before 1.1.1 (one set for the whole account) goes to the first guild it belongs to:
-- one of its raids was made by a member of that guild (or it holds no raid at all)
local function claimLegacy(key, bucket)
    local legacy = root.legacy
    if not legacy then
        return
    end
    local belongs = next(legacy.events or {}) == nil
    if not belongs then
        for _, event in pairs(legacy.events) do
            if event.host and BNR:guildMember(event.host) then
                belongs = true
                break
            end
        end
    end
    if belongs then
        -- merged in: what the guild already sent us since logging in stays (it is as new or newer)
        fillDefaults(bucket, BNR.GUILD_DEFAULTS)
        for field in pairs(BNR.GUILD_DEFAULTS) do
            for id, value in pairs(type(legacy[field]) == "table" and legacy[field] or {}) do
                if bucket[field][id] == nil then
                    bucket[field][id] = value
                end
            end
        end
        root.legacy = nil
        if BNR.refreshAll then
            BNR:refreshAll()
        end
    end
end

function BNR:updateGuild()
    if not root then
        return
    end
    local key = self:guildKey()
    if key == currentKey and current then
        if key and root.legacy then
            claimLegacy(key, current) -- the roster may have come in since
        end
        return
    end
    currentKey = key
    if key then
        root.guilds[key] = root.guilds[key] or emptyBucket(fillDefaults)
        fillDefaults(root.guilds[key], BNR.GUILD_DEFAULTS)
        current = root.guilds[key]
        claimLegacy(key, current)
    else
        noGuild = emptyBucket(fillDefaults)
        current = noGuild
    end
    if self.refreshAll then
        self:refreshAll()
    end
end

function BNR:setupGuildData(saved, fill)
    root = saved
    fillDefaults = fill
    -- before 1.1.1 the guild data sat at the top: keep it aside until we know whose it is
    if root.events or root.history then
        root.legacy = root.legacy or {}
        for field in pairs(BNR.GUILD_DEFAULTS) do
            if root[field] ~= nil then
                root.legacy[field] = root.legacy[field] or root[field]
                root[field] = nil
            end
        end
    end
    noGuild = emptyBucket(fill)
    current = noGuild
    BNR.db = setmetatable({}, {
        __index = function(_, field)
            if BNR.GUILD_DEFAULTS[field] ~= nil then
                return current[field]
            end
            return root[field]
        end,
        __newindex = function(_, field, value)
            if BNR.GUILD_DEFAULTS[field] ~= nil then
                current[field] = value
            else
                root[field] = value
            end
        end,
    })
    self:updateGuild()
end

---------------------------------------------------------------------------
-- What we keep of other players (their gear, talents, when their addon was last heard) goes once it is old:
-- the gear window asks for it again when it is opened. Without this the saved file only grew (639 KB, most of it
-- talent lists of people nobody looked at for weeks), and the game reads all of it at every login.
---------------------------------------------------------------------------
BNR.KEEP_PEOPLE_DAYS = 30  -- gear and talents
BNR.KEEP_ADDON_DAYS = 60   -- "has BNR RTR" marks

function BNR:pruneCache()
    if not root then
        return
    end
    local now = self:now()
    local cutoff = now - self.KEEP_PEOPLE_DAYS * 86400
    if type(root.gear) == "table" then
        for key, gear in pairs(root.gear) do
            if type(gear) ~= "table" or (gear.t or 0) < cutoff then
                root.gear[key] = nil
            end
        end
    end
    if type(root.talents) == "table" then
        for key, data in pairs(root.talents) do
            local newest = 0
            if type(data) == "table" then
                for slot = 1, 2 do
                    if type(data[slot]) == "table" then
                        newest = math.max(newest, data[slot].t or 0)
                    end
                end
            end
            -- my own characters keep theirs (the other spec is only known from the last time it was in use)
            if type(data) ~= "table" or (newest < cutoff and not data.own) then
                root.talents[key] = nil
            end
        end
    end
    local usersCutoff = now - self.KEEP_ADDON_DAYS * 86400
    for _, bucket in pairs(type(root.guilds) == "table" and root.guilds or {}) do
        local users = type(bucket) == "table" and bucket.addonUsers
        if type(users) == "table" then
            for key, seen in pairs(users) do
                if (tonumber(seen) or 0) < usersCutoff then
                    users[key] = nil
                end
            end
        end
    end
end

BNR:on("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    BNR:updateGuild()
    BNR:requestGuildRoster()
    if BNR.started then
        return
    end
    BNR.started = true
    BNR.startedAt = GetTime and GetTime() or 0
    -- give the game a moment to load the guild roster, then catch up with the guild
    BNR:after(6, function()
        BNR:scanGuild()
        BNR:updateGuild()
        BNR:pruneOld(true)
        BNR:pruneHistory()
        BNR:requestSync()
        BNR:sendVersion()
        BNR:requestHistory()
        BNR:finishRaids()
        -- signed up somewhere: send your gear as it is now, so leaders always see what you wear
        BNR:updateMyGear(BNR:hasActiveSignup() and "force" or false)
    end)
    BNR:after(12, function()
        BNR:checkReminders(true)
    end)
    if isLogin then
        -- after the guild sent the newest raids
        BNR:after(16, function()
            BNR.UI:loginList()
        end)
    end
end)

function BNR:itemIDFromLink(link)
    if type(link) ~= "string" then
        return nil
    end
    return tonumber(link:match("item:(%d+)"))
end

---------------------------------------------------------------------------
-- Quiet times: no pop-ups, bells or warnings in combat, in a dungeon, a raid, a battleground or an arena.
-- What comes meanwhile waits and shows once none of that is true any more.
---------------------------------------------------------------------------
local QUIET_INSTANCES = { party = true, raid = true, pvp = true, arena = true, scenario = true }

function BNR:inQuietInstance()
    local ok, inInstance, kind = pcall(IsInInstance)
    if not ok or (issecretvalue and (issecretvalue(inInstance) or issecretvalue(kind))) then
        return false
    end
    return inInstance and QUIET_INSTANCES[kind or ""] or false
end

function BNR:isBusy()
    if InCombatLockdown and InCombatLockdown() then
        return true
    end
    return self:inQuietInstance() and true or false
end

BNR.freeHandlers = {}
-- fn runs every time the player is free again (out of combat and out of instances)
function BNR:whenFree(fn)
    table.insert(self.freeHandlers, fn)
end

-- catch up with the guild (what an instance or a fight may have hidden), at most every 2 minutes
function BNR:catchUp()
    if self.testMode or (InCombatLockdown and InCombatLockdown()) then
        return
    end
    if self:now() - (self.lastCatchUp or 0) < 120 then
        return
    end
    self.lastCatchUp = self:now()
    self.missedComm = false
    self:requestSync()
end

local function checkFree()
    local inside = BNR:inQuietInstance()
    if BNR.wasInside and not inside then
        BNR:catchUp() -- just came out of a dungeon / raid / battleground
    elseif BNR.missedComm then
        BNR:catchUp() -- out of combat after messages were hidden
    end
    BNR.wasInside = inside
    if BNR:isBusy() then
        return
    end
    for _, fn in ipairs(BNR.freeHandlers) do
        local ok, err = pcall(fn)
        if not ok then
            geterrorhandler()(err)
        end
    end
end

for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    BNR:on(event, function()
        -- a moment later: the game settles the zone (and the end of combat) first
        BNR:after(2, checkFree)
    end)
end
