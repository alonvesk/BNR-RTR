local _, BNR = ...

-- (1.2.0, user, 24 Dec) Trouble while catching up tells the officers by itself: nobody would type /rtr net.
--   db.myTrouble = { t, why, n }                                my own last trouble, kept 7 days
--   db.troubles[nameKey] = { name, t, why, n, version, told, read }   what I heard (officers, or /rtr netalert on)
--   ZR t why n version    "I had trouble"   (older versions ignore everything starting with Z)
--   ZW t                  "did anyone have trouble?" (an officer logged in): who did says so again
-- An officer sees a small ! next to "Up to date"; one chat line per login only with /rtr netalert on.
-- Nobody else sees anything, and a computer without trouble sends nothing.

local KEEP, KEEP_TEST = 7 * 86400, 3600
local WHY = { P = "parts lost", B = "broken", S = "not sent", D = "still different", T = "test" }
local CODE = {}
for code, why in pairs(WHY) do
    CODE[why] = code
end

local function fresh(entry)
    local age = BNR:now() - (entry.t or 0)
    return age <= (entry.why == "T" and KEEP_TEST or KEEP) and age > -600
end

-- keeps what the others report
function BNR:watchesSync()
    return not self.testMode and self.db ~= nil and (self.db.settings.syncAlert == true or self:amOfficer())
end

-- the reports still worth showing, newest first
function BNR:syncTroubles(unreadOnly)
    local list = {}
    if not self:watchesSync() then
        return list
    end
    for key, entry in pairs(self.db.troubles) do
        if type(entry) ~= "table" or not fresh(entry) then
            self.db.troubles[key] = nil
        elseif not (unreadOnly and entry.read) then
            list[#list + 1] = entry
        end
    end
    table.sort(list, function(a, b)
        if a.t ~= b.t then
            return a.t > b.t
        end
        return a.name < b.name
    end)
    return list
end

function BNR:syncTroubleLine(entry)
    return ("%s - %s - %s (%d)"):format(entry.name, date("%d/%m %H:%M", entry.t), BNR.T(WHY[entry.why] or "?"), entry.n or 1)
end

---------------------------------------------------------------------------
-- The chat line: once per login, everyone in one line, never in a fight
---------------------------------------------------------------------------
local told, telling

local function tell()
    telling = nil
    if told or BNR.testMode or BNR.db.settings.syncAlert ~= true then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        telling = BNR:after(10, tell)
        return
    end
    local names, more = {}, 0
    for _, entry in ipairs(BNR:syncTroubles(true)) do
        if not entry.told then
            entry.told = true
            if #names < 5 then
                names[#names + 1] = entry.name
            else
                more = more + 1
            end
        end
    end
    if #names > 0 then
        told = true
        BNR:print(BNR.T("%d with trouble catching up (%s). Type /rtr net to see."):format(#names + more,
            table.concat(names, ", ") .. (more > 0 and ", ..." or "")))
    end
end

local function keep(name, t, why, n, version)
    local key = BNR:nameKey(name)
    if not key or not WHY[why] or not BNR:watchesSync() then
        return
    end
    local entry = { name = name, t = t, why = why, n = n, version = version }
    local old = BNR.db.troubles[key]
    if not fresh(entry) or (old and (old.t or 0) >= t) then
        return
    end
    BNR.db.troubles[key] = entry
    if not telling and not told then
        telling = BNR:after(20, tell) -- (others may answer too: all in one line)
    end
    if BNR.UI and BNR.UI.refreshSyncTag then
        BNR.UI:refreshSyncTag()
    end
end

---------------------------------------------------------------------------
-- Mine
---------------------------------------------------------------------------
local answered

local function sendMine()
    local mine = BNR.db.myTrouble
    if mine.t and WHY[mine.why] and fresh(mine) then
        answered = BNR:now()
        BNR:sendRaw(("ZR\t%d\t%s\t%d\t%s"):format(mine.t, mine.why, mine.n or 1, BNR.version))
    end
end

-- why: one of WHY's texts ("no answer" isn't trouble: nobody with this version was online)
function BNR:syncTrouble(why)
    local code = CODE[why]
    if not code or self.testMode or not self.db then
        return
    end
    local old = self.db.myTrouble
    local n = old.t and fresh(old) and old.why ~= "T" and code ~= "T" and (old.n or 1) + 1 or 1
    self.db.myTrouble = { t = self:now(), why = code, n = n }
    keep(self:me() or "?", self.db.myTrouble.t, code, n, self.version)
    self:after(5, function()
        if not BNR.testMode then
            sendMine()
        end
    end)
end

-- a ZR / ZW from someone else (true: it was one)
function BNR:syncReportHeard(who, message)
    local kind, t, rest = message:match("^(Z[RW])\t(%d+)\t?(.*)$")
    if not kind then
        return false
    end
    t = tonumber(t)
    if kind == "ZR" then
        local why, n, version = rest:match("^(%u)\t(%d+)\t([^\t]*)$")
        if why then
            keep(who, t, why, math.min(tonumber(n), 999), version)
        end
    elseif self.db.myTrouble.t and fresh(self.db.myTrouble) and (not answered or self:now() - answered > 60) then
        self:schedule("ZR", 2 + math.random() * 8, sendMine)
    end
    return true
end

---------------------------------------------------------------------------
-- After logging in: ask whether anyone had trouble while I was away
---------------------------------------------------------------------------
BNR:whenLoaded(function()
    local function ask()
        if IsInGuild() and BNR:watchesSync() then
            BNR:sendRaw(("ZW\t%d"):format(BNR:now()))
            for _, entry in ipairs(BNR:syncTroubles(true)) do
                if not entry.told and not telling then
                    telling = BNR:after(20, tell) -- heard after last time's line
                end
            end
            return true
        end
    end
    BNR:after(40, function()
        if not ask() then
            BNR:after(60, ask) -- (the rank may not have been known yet)
        end
    end)
end)

-- /rtr net: the list (and the ! goes away)
function BNR:printSyncTroubles()
    if not self:watchesSync() then
        return
    end
    local list = self:syncTroubles()
    if #list == 0 then
        self:print("Trouble catching up in the guild, last 7 days: none.")
        return
    end
    self:print(BNR.T("Trouble catching up in the guild, last 7 days: %d"):format(#list))
    for index, entry in ipairs(list) do
        entry.read, entry.told = true, true
        if index <= 15 then
            self:print("  " .. self:syncTroubleLine(entry))
        end
    end
    if self.UI and self.UI.refreshSyncTag then
        self.UI:refreshSyncTag()
    end
end
