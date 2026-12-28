local _, BNR = ...

-- (user, 25 Dec: SPEC-DANH-SACH-BOSS.md, part 2) What the bosses dropped, who got it, who it was traded to: the data.
-- Look only: nothing is rolled, handed out or traded by us, and nobody types anything in.
--
-- Where it comes from, on every computer of the raid that has this version:
--   h  group loot: the game's own loot history (the boss, the winner, the roll). Every roll has a number of its own,
--      so two of the same item from one boss are two rolls and two rows. NEVER matched by the item alone.
--   m  master loot: the items on the corpse, when it is opened. One row per item on it, the same one after reopening.
--   c  the chat line "X receives loot: Y": who got an item of the two above without a known winner; else a row of its own
--      (looted without a roll).
--   A completed trade between two players: "given to", up to 4 hours after the drop (the game's own limit).
--
-- Kept by leader + raid + lockout week, not by the plan: a Barrow Deeps plan whose group goes to Hyjal shows nothing
-- of it, and the leader's Hyjal plan of the same week does.
--   loot["leader|HYJAL|week"] = { leader, raid, week, items = { [key] = {
--       i = "item:..", q = quality, b = boss (0 = trash, 101.. = hidden boss), t = when it dropped, w = winner, r = roll,
--       p = everyone passed, h = given to, ht = when it was given (h nil, ht set: it went back to the winner) } } }
--
--   LT  leader raid week key item quality boss t winner roll passed givenTo givenAt        one row
--   LTQ leader raid week count sum                       "the tab is open: does anyone have more than this?"
--   LTP leader raid week count sum part parts data       the answer: all rows, packed
-- Older versions ignore these.

local WEEK = 7 * 86400
local EARLY = 1800            -- a group may start half an hour before the planned time
local LATE = 1800             -- ... and the last rolls end after "End raid"
local TRADE_TIME = 4 * 3600   -- the game lets a bound item be traded this long ...
local TRADE_SLACK = 600       -- ... counted from getting it, we know when it dropped
local MOST_ROWS = 250
local ROLL_TIME = 360         -- a roll without an end after this: nobody known
local ASK_AGAIN = 1800
local LINE = 250              -- bytes in one message
local TRASH, HIDDEN = 0, 100
BNR.LOOT_TRASH, BNR.LOOT_HIDDEN = TRASH, HIDDEN
BNR.LOOT_MIN_QUALITY = 3      -- blue and better

-- the game's number of each fight -> the boss in our order (3343, 3347, 3348 seen in the guild's raid of 24 Dec)
local FIGHTS = {
    HYJAL = { [3337] = 1, [3338] = 2, [3339] = 3, [3340] = 4, [3341] = 5, [3342] = 6, [3343] = 7, [3344] = 8, [3345] = 9,
        [3346] = 10, [3347] = 11, [3348] = 12, [3349] = 13 },
    BARROW = { [3491] = 1, [3483] = 2, [3484] = 3, [3489] = 4, [3486] = 5, [3485] = 6, [3487] = 7, [3490] = 8, [3488] = HIDDEN + 1 },
    ONYXIA = { [1084] = 1 },
}
-- the corpses (master loot)
local CORPSES = {
    [249790] = 1, [250070] = 2, [257638] = 4, [249787] = 5, [253861] = 6, [250074] = 7, [250076] = 8, [250075] = 9, [250077] = 10, [250082] = 11, [250078] = 12, [250079] = 13,
    [259867] = 1, [259866] = 2, [259907] = 3, [259902] = 4, [259904] = 5, [259905] = 6, [259911] = 7, [259912] = 8,
    [259913] = HIDDEN + 1, [10184] = 1,
}

local claims = setmetatable({}, { __mode = "k" }) -- [item] = { [who told me] = true }: this session
local got = setmetatable({}, { __mode = "k" })    -- [item] = true: the chat line of its looting was used
local seenAt = {}                                 -- [key] = when the game first told me of this roll
local rolling = {}                                -- [key] = a drop of my loot history nobody has won yet
local waiting = {}                                -- rows to send once the fight is over
local lastWin                                     -- { id, name, t }: the last boss killed, until the next fight
local asked, parts = {}, {}

-- (the beta's Lab keeps a log of what happens here)
function BNR:lootNote()
end

local function safe(value)
    if value == nil or (issecretvalue and issecretvalue(value)) then
        return nil
    end
    return value
end

local function fighting()
    return InCombatLockdown and InCombatLockdown() and true or false
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
-- "item:278461::::::::60:1490::::1:28:181" of a link
local function itemOf(link)
    link = safe(link)
    local item = type(link) == "string" and link:match("(item:%d[%-%d:]*)")
    if not item then
        return nil
    end
    item = item:gsub(":+$", "")
    return #item <= 60 and item or item:match("^item:%d+")
end

-- the same item: its id and its random suffix ("of the Eagle")
local function kindOf(item)
    local id = item:match("^item:(%d+)")
    local suffix = item:match("^item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:]*)")
    return id .. "/" .. ((suffix == nil or suffix == "0") and "" or suffix)
end

local function qualityOf(link, item)
    local quality = type(link) == "string" and tonumber(link:match("|cnIQ(%d)"))
    return quality or safe((select(3, BNR.getItemInfo(item))))
end

-- worth a row: purple and orange always, blue only when it doesn't stack (materials, potions).
-- A blue one the game hasn't loaded yet: not now (it is asked for here, and read again a little later)
local function counts(item, quality)
    if not quality or quality < BNR.LOOT_MIN_QUALITY or quality > 5 then
        return false
    end
    if quality >= 4 then
        return true
    end
    local stack = tonumber(safe((select(8, BNR.getItemInfo(item)))))
    return stack ~= nil and stack <= 1
end

local function hash(text)
    local value = 7
    for index = 1, #text do
        value = (value * 31 + text:byte(index)) % 2147483647
    end
    return value
end

---------------------------------------------------------------------------
-- Where we are, and for whose raid
---------------------------------------------------------------------------
-- the raid the game says I am in (never the plan's); (the Lab changes this one)
function BNR:lootPlace()
    local ok, inInstance, kind = pcall(IsInInstance)
    if not ok or not safe(inInstance) or safe(kind) ~= "raid" or not GetInstanceInfo then
        return nil
    end
    local okInfo, name, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    name = okInfo and safe(name)
    return name and self:raidKeyOf(name, safe(id)) or nil, name or nil
end

function BNR:lootBoss(raidKey, fight, name)
    fight = tonumber(fight) or 0
    if fight == 0 then
        return TRASH
    end
    local index = FIGHTS[raidKey] and FIGHTS[raidKey][fight]
    if index then
        return index
    end
    if type(name) == "string" then
        for _, names in ipairs({ self.db.bossNames[raidKey] or {}, self.BOSSES[raidKey] or {} }) do
            for at, known in pairs(names) do
                if known == name then
                    return at
                end
            end
        end
        for at, known in ipairs(self.HIDDEN_BOSSES[raidKey] or {}) do
            if known == name then
                return HIDDEN + at
            end
        end
    end
    return TRASH -- (not sure: never given to a boss)
end

-- the planned raid going on now whose leader is me or in my group: a plan of this raid first, then the newest
local function raidGoing(raidKey)
    local now, me = BNR:now(), BNR:me()
    local best, bestScore, bestLeader
    for _, event in pairs(BNR.db.events) do
        if type(event) == "table" and event.status ~= "deleted" and (event.rev or 0) > 0 and (event.time or 0) > 0
            and now >= event.time - EARLY and now <= (BNR:endMoment(event) or 0) + LATE then
            for team = 1, BNR:teamCount(event) do
                local leader = BNR:leaderOf(event, team)
                if leader and (BNR:sameName(leader, me) or BNR.groupKeys[BNR:nameKey(leader) or ""]) then
                    local score = event.time + (BNR:raidInfo(event.raid).key == raidKey and 1e11 or 0) + (BNR:isEnded(event) and 0 or 1e10)
                    if not bestScore or score > bestScore then
                        best, bestScore, bestLeader = event, score, leader
                    end
                end
            end
        end
    end
    return best, bestLeader
end

-- { raid, leader, week, mine }: where a drop belongs now; nil = nothing is written down
local function here()
    if BNR.testMode or not BNR.db then
        return nil
    end
    local raidKey = BNR:lootPlace()
    if not raidKey then
        return nil
    end
    local event, leader = raidGoing(raidKey)
    if not event then
        return nil
    end
    if raidKey == "ANY" then
        raidKey = BNR:raidInfo(event.raid).key -- (the Lab: any dungeon)
    end
    return BNR.BOSSES[raidKey] and { raid = raidKey, leader = leader, week = BNR:lastWeeklyReset(), mine = BNR:sameName(leader, BNR:me()),
        from = event.time - EARLY } or nil
end

-- since when I am in this raid: the loot history still has what dropped in the dungeon before it
local function enteredAt()
    local raidKey, name = BNR:lootPlace()
    local zone = BNR.db.lootZone
    local now = BNR:now()
    if not raidKey then
        return nil
    end
    if type(zone) ~= "table" or zone.name ~= name or now - (zone.seen or 0) > 6 * 3600 then
        zone = { name = name, since = now }
        BNR.db.lootZone = zone
    end
    zone.seen = now
    return zone.since
end

---------------------------------------------------------------------------
-- The rows
---------------------------------------------------------------------------
local function groupKey(leader, raidKey, week)
    local key = BNR:nameKey(leader)
    return key and key .. "|" .. raidKey .. "|" .. week or nil
end

local function groupOf(place, create)
    local id = groupKey(place.leader, place.raid, place.week)
    local group = id and BNR.db.loot[id]
    if id and not group and create then
        group = { leader = BNR:normalizeName(place.leader), raid = place.raid, week = place.week, items = {} }
        BNR.db.loot[id] = group
    end
    return group, id
end

local function claim(item, who)
    claims[item] = claims[item] or {}
    claims[item][who] = true
end

-- The row this one is about, when it came under another key. Never by the item alone, and one teller's rows are
-- always different items: two of the same item told by one computer stay two.
local function twinOf(items, key, row, who)
    local kind, now = key:sub(1, 1), kindOf(row.i)
    local best, bestKey, bestGap
    for otherKey, item in pairs(items) do
        local other = otherKey:sub(1, 1)
        local gap = math.abs((item.t or 0) - (row.t or 0))
        local told = claims[item] and claims[item][who]
        local match = false
        if kindOf(item.i) == now then
            local sameWinner = row.w ~= nil and item.w ~= nil and BNR:sameName(row.w, item.w)
            if kind == "h" and other == "h" then
                -- (should the game number the rolls differently on another computer: only against one I saw myself.
                -- Two told by two others under two numbers are two items.)
                match = claims[item] ~= nil and claims[item].me and who ~= "me" and not told and sameWinner and row.r ~= nil and row.r == item.r and gap <= 300
            elseif kind == "c" and other == "c" then
                match = not told and sameWinner and gap <= 20
            elseif other == "c" then
                match = (sameWinner or row.w == nil) and gap <= 3600 -- (the better source came later, also my own)
            elseif kind == "c" then
                match = not told and (sameWinner or item.w == nil) and gap <= 3600
            end
        end
        if match and (not best or gap < bestGap or (gap == bestGap and otherKey < bestKey)) then
            best, bestKey, bestGap = item, otherKey, gap
        end
    end
    return best, bestKey
end

local function size(items)
    local count = 0
    for _ in pairs(items) do
        count = count + 1
    end
    return count
end

-- one row, mine or told by someone: the item it became, its key, whether something changed
local function putRow(place, key, row, who)
    local group = groupOf(place, true)
    if not group then
        return nil
    end
    local items = group.items
    if items[key] and kindOf(items[key].i) ~= kindOf(row.i) then
        key = key .. ":" .. (kindOf(row.i):match("%d+")) -- (the game used a number again)
    end
    local item, at = items[key], key
    if not item then
        item, at = twinOf(items, key, row, who)
    end
    if not item then
        if size(items) >= MOST_ROWS then
            return nil
        end
        items[key] = row
        claim(row, who)
        return row, key, true
    end
    claim(item, who)
    local changed = false
    if at:sub(1, 1) == "c" and key:sub(1, 1) ~= "c" then
        items[at], items[key] = nil, item -- the game's own number, and the boss it says
        item.b, at, changed = row.b, key, true
    end
    if row.w and not item.w then
        item.w, item.r, item.p, changed = row.w, row.r, nil, true
    elseif row.r and not item.r and BNR:sameName(row.w, item.w) then
        item.r, changed = row.r, true
    elseif row.p and not item.p and not item.w then
        item.p, changed = true, true
    end
    if (row.ht or 0) > (item.ht or 0) then
        item.h, item.ht, changed = row.h, row.ht, true
    end
    return item, at, changed
end

---------------------------------------------------------------------------
-- Telling the guild: the leader's computer first, another one of the raid only when nobody did
---------------------------------------------------------------------------
local function rowText(key, item)
    return table.concat({ key, item.i, item.q, item.b, item.t, item.w or "", item.r or "", item.p and 1 or "", item.h or "", item.ht or "" }, "\t")
end

-- rows packed together, cut into messages; count 0: only a few of what I have
local function sendPacked(group, rows, count, sum)
    local data = BNR:packText(table.concat(rows, "\n"))
    local head = table.concat({ "LTP", group.leader, group.raid, group.week, count, sum }, "\t")
    local size = LINE - #head - 9
    local total = data and math.ceil(#data / size) or 0
    for part = 1, total do
        BNR:sendRaw(table.concat({ head, part, total, data:sub((part - 1) * size + 1, part * size) }, "\t"), true)
    end
end

local function sendRow(group, key)
    local item = group.items[key]
    if not item then
        return
    end
    local text = rowText(key, item)
    if #text + #group.leader + 40 <= LINE then
        BNR:send("LT", group.leader, group.raid, group.week, strsplit("\t", text))
    else
        sendPacked(group, { text }, 0, hash(text)) -- (long names: never cut)
    end
end

local function tell(place, key, delay)
    local group, id = groupOf(place)
    if not group then
        return
    end
    BNR:schedule("LT" .. id .. key, delay, function()
        if fighting() then
            waiting[#waiting + 1] = { place, key, delay }
        else
            sendRow(group, key)
        end
    end)
end

local function tellDrop(place, key)
    tell(place, key, place.mine and 1 or 6 + BNR.crowdWait() * 2)
end

-- this very roll is in another leader's list: an hour ago I was in their group
local function elsewhere(place, key)
    local _, id = groupOf(place)
    for otherID, group in pairs(BNR.db.loot) do
        if otherID ~= id and group.items[key] then
            return true
        end
    end
    return false
end

local function found(place, key, row)
    local item, at, changed = putRow(place, key, row, "me")
    if changed then
        BNR:lootNote("mine", at, item)
        tellDrop(place, at)
        BNR:refreshAll()
    end
    return item, at
end

---------------------------------------------------------------------------
-- Group loot: the game's loot history
---------------------------------------------------------------------------
local function historyDrop(fight, number, place, since)
    local ok, info = pcall(C_LootHistory.GetSortedInfoForDrop, fight, number)
    info = ok and safe(info)
    if type(info) ~= "table" then
        return
    end
    local link = safe(info.itemHyperlink)
    local item = itemOf(link)
    local quality = item and qualityOf(link, item)
    if not item or not counts(item, quality) then
        return
    end
    -- when the roll began: when I saw it; else by the game's own clock (thousandths of a second)
    local t = seenAt["h" .. number]
    if not t then
        local start = tonumber(safe(info.startTime))
        local okClock, clock = pcall(C_LootHistory.GetLootHistoryTime)
        clock = okClock and tonumber(safe(clock))
        if not start or not clock then
            return
        end
        t = math.floor(BNR:now() - math.max(0, (clock - start) / 1000) + 0.5)
    end
    local age = BNR:now() - t
    if t < math.max(since - 5, place.from) or elsewhere(place, "h" .. number) then
        return -- (from before this raid)
    end
    local winner = type(info.winner) == "table" and BNR:normalizeName(safe(info.winner.playerName)) or nil
    local passed = safe(info.allPassed) == true and not winner
    local name
    if fight ~= 0 and C_LootHistory.GetInfoForEncounter then
        local okFight, encounter = pcall(C_LootHistory.GetInfoForEncounter, fight)
        name = okFight and type(encounter) == "table" and safe(encounter.encounterName) or nil
    end
    local key = "h" .. number
    local row = { i = item, q = quality, b = BNR:lootBoss(place.raid, fight, name), t = t, w = winner,
        r = winner and tonumber(safe(info.winner.roll)) or nil, p = passed or nil }
    if not winner and not passed and age <= ROLL_TIME then
        rolling[key] = row -- (the chat line may tell the winner: far away, the history never gets the end)
        return
    end
    rolling[key] = nil
    found(place, key, row)
end

-- everything the history has: what a fight hid, what came before a /reload
local function readHistory()
    if not C_LootHistory or not C_LootHistory.GetSortedInfoForDrop or not C_LootHistory.GetSortedDropsForEncounter or fighting() then
        return
    end
    local place = here()
    local since = place and enteredAt()
    if not since then
        return
    end
    local fights = { 0 }
    local ok, list = pcall(C_LootHistory.GetAllEncounterInfos)
    for _, info in ipairs(ok and type(list) == "table" and list or {}) do
        local id = tonumber(safe(info.encounterID))
        if id and id ~= 0 then
            fights[#fights + 1] = id
        end
    end
    for _, fight in ipairs(fights) do
        local okDrops, drops = pcall(C_LootHistory.GetSortedDropsForEncounter, fight)
        for _, drop in ipairs(okDrops and type(drops) == "table" and drops or {}) do
            local number = safe(drop.lootListID)
            if number then
                historyDrop(fight, number, place, since)
            end
        end
    end
end

BNR:on("LOOT_HISTORY_UPDATE_DROP", function(fight, number)
    if number then
        seenAt["h" .. number] = seenAt["h" .. number] or BNR:now()
    end
    if fighting() or not C_LootHistory or not C_LootHistory.GetSortedInfoForDrop then
        return -- (read once the fight is over)
    end
    local place = here()
    local since = place and enteredAt()
    if since and number then
        historyDrop(tonumber(fight) or 0, number, place, since)
    end
end)

---------------------------------------------------------------------------
-- Master loot: what lies on the corpse
---------------------------------------------------------------------------
local METHODS = { [0] = "freeforall", [1] = "roundrobin", [2] = "master", [3] = "group", [4] = "needbeforegreed" }
local function lootMethod()
    local get = GetLootMethod or (C_PartyInfo and C_PartyInfo.GetLootMethod)
    local ok, method = pcall(get or function() end)
    method = ok and safe(method)
    return METHODS[method or ""] or method
end

local function justKilled(raidKey, within)
    if lastWin and BNR:now() - lastWin.t <= within then
        return BNR:lootBoss(raidKey, lastWin.id, lastWin.name)
    end
    return TRASH
end

BNR:on("LOOT_OPENED", function()
    if not GetNumLootItems or not GetLootSourceInfo or lootMethod() ~= "master" then
        return
    end
    local place = here()
    if not place then
        return
    end
    local seen = {}
    for slot = 1, tonumber(safe(GetNumLootItems())) or 0 do
        local link = safe(GetLootSlotLink(slot))
        local item = itemOf(link)
        local quality = item and qualityOf(link, item)
        local ok, guid = pcall(GetLootSourceInfo, slot)
        guid = ok and safe(guid)
        if item and counts(item, quality) and type(guid) == "string" then
            local npc, spawn = guid:match("%-(%d+)%-(%x+)$")
            local corpse = npc and npc .. "-" .. spawn or guid:sub(-20)
            local kind = kindOf(item)
            -- the 1st, 2nd ... of this item on this corpse
            local at = corpse .. ":" .. kind
            seen[at] = (seen[at] or 0) + 1
            -- (a chest after the boss is the boss's; a corpse that isn't a known boss is trash)
            local boss = CORPSES[tonumber(npc) or 0] or (guid:find("^GameObject") and justKilled(place.raid, 180)) or TRASH
            found(place, "m" .. at .. ":" .. seen[at], { i = item, q = quality, b = boss, t = BNR:now() })
        end
    end
end)

BNR:on("ENCOUNTER_START", function()
    lastWin = nil
end)
BNR:on("ENCOUNTER_END", function(id, name, _, _, success)
    if success == 1 or success == true then
        lastWin = { id = id, name = name, t = BNR:now() }
    end
end)

---------------------------------------------------------------------------
-- Chat: "X receives loot: [Y]."
---------------------------------------------------------------------------
-- the game's own sentence in any language -> a pattern, and which capture is the name (nil: mine)
local function sentence(text)
    if type(text) ~= "string" then
        return nil
    end
    local order, at = {}, 0
    text = text:gsub("[%^%(%)%.%[%]%*%+%-%?]", "%%%0")
    text = text:gsub("%%(%d?)%$?([sd])", function(place, kind)
        at = at + 1
        order[at] = tonumber(place) or at
        return kind == "s" and "(.+)" or "(%d+)"
    end)
    return { pattern = "^" .. text .. "$", order = order }
end

local lines
local function whoLooted(message)
    if not lines then
        lines = { { sentence(LOOT_ITEM_SELF or "You receive loot: %s."), true }, { sentence(LOOT_ITEM or "%s receives loot: %s."), false } }
    end
    for _, line in ipairs(lines) do
        local caught = { message:match(line[1].pattern) }
        if #caught > 0 then
            local values = {}
            for index, value in ipairs(caught) do
                values[line[1].order[index]] = value
            end
            if line[2] then
                return BNR:me(), values[1]
            end
            local name = (values[1] or ""):gsub("|H.-|h%[?(.-)%]?|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            return BNR:normalizeName(name), values[2]
        end
    end
end

local function chatLoot(place, item, quality, name, t)
    readHistory() -- (the roll itself goes first)
    local group = groupOf(place, true)
    if not group then
        return
    end
    local kind = kindOf(item)
    local mine, open, openKey, openT
    for key, row in pairs(group.items) do
        if kindOf(row.i) == kind and not got[row] and math.abs(t - (row.t or 0)) <= 3600 then
            if row.w and BNR:sameName(row.w, name) then
                mine = mine or row
            elseif not row.w and (not open or row.t < openT or (row.t == openT and key < openKey)) then
                open, openKey, openT = row, key, row.t
            end
        end
    end
    if mine then
        got[mine] = true
        return
    end
    if open then
        got[open] = true
        open.w, open.p = name, nil
        BNR:lootNote("chat", openKey, open)
        tellDrop(place, openKey)
        BNR:refreshAll()
        return
    end
    -- a roll whose end I didn't get: the boss is known from it
    local rollKey
    for key, row in pairs(rolling) do
        if group.items[key] then
            rolling[key] = nil
        elseif kindOf(row.i) == kind and t - row.t >= 0 and t - row.t <= 3600
            and (not rollKey or row.t < rolling[rollKey].t or (row.t == rolling[rollKey].t and key < rollKey)) then
            rollKey = key
        end
    end
    if rollKey then
        local row = rolling[rollKey]
        rolling[rollKey] = nil
        row.w = name
        local made = found(place, rollKey, row)
        if made then
            got[made] = true
        end
        return
    end
    -- (the line doesn't say from whom: under "Trash" until a roll or a corpse tells the boss)
    local row = { i = item, q = quality, b = TRASH, t = t, w = name }
    local base = "c" .. kind .. ":" .. t .. ":" .. hash(BNR:nameKey(name) or "")
    local key, count = base, 1
    while group.items[key] do
        count = count + 1
        key = base .. ":" .. count
    end
    local made = found(place, key, row)
    if made then
        got[made] = true
    end
end

BNR:on("CHAT_MSG_LOOT", function(message)
    if BNR.testMode or type(message) ~= "string" or not message:find("|Hitem:", 1, true) then
        return
    end
    local name, link = whoLooted(message)
    local item = name and itemOf(link)
    if not item then
        return
    end
    local place = here()
    local quality = place and qualityOf(link, item)
    if place and (quality == nil or quality >= BNR.LOOT_MIN_QUALITY) then
        counts(item, quality) -- (asks the game for the item)
        local t = BNR:now()
        local function later()
            if fighting() then
                BNR:after(10, later)
                return
            end
            quality = quality or qualityOf(link, item)
            if counts(item, quality) then
                chatLoot(place, item, quality, name, t)
            end
        end
        BNR:after(4, later)
    end
end)

---------------------------------------------------------------------------
-- Trades: only an item of the list, only from the one who has it, only when completed
---------------------------------------------------------------------------
local function holderOf(item)
    return item.h or item.w
end

-- `count` of an item go from one player to another
local function handOver(kind, from, to, t, count)
    for _ = 1, count do
        local best, bestKey, bestGroup
        for _, group in pairs(BNR.db.loot) do
            for key, item in pairs(group.items) do
                if kindOf(item.i) == kind and holderOf(item) and BNR:sameName(holderOf(item), from)
                    and t - (item.t or 0) <= TRADE_TIME + TRADE_SLACK and t >= (item.t or 0) and t > (item.ht or 0) then
                    -- two of the same: the one not given away yet, then the older one (the same on both computers)
                    local better = not best or (not item.h and best.h ~= nil)
                        or ((item.h == nil) == (best.h == nil) and (item.t < best.t or (item.t == best.t and key < bestKey)))
                    if better then
                        best, bestKey, bestGroup = item, key, group
                    end
                end
            end
        end
        if not best then
            return
        end
        best.h = not BNR:sameName(best.w, to) and to or nil -- (back to the winner: as if never given)
        best.ht = t
        BNR:lootNote("trade", bestKey, best)
        tell(bestGroup, bestKey, 0.5)
        BNR:refreshAll()
    end
end

local function kindsIn(list)
    local kinds = {}
    for _, item in ipairs(list) do
        kinds[kindOf(item)] = (kinds[kindOf(item)] or 0) + 1
    end
    return kinds
end

local function traded(partner, given, received)
    local me, t = BNR:me(), BNR:now()
    for kind, count in pairs(kindsIn(given)) do
        handOver(kind, me, partner, t, count)
    end
    -- what I got: the other one's addon tells it; mine only when it hasn't
    BNR:after(8, function()
        for kind, count in pairs(kindsIn(received)) do
            for _, group in pairs(BNR.db.loot) do
                for _, item in pairs(group.items) do
                    if kindOf(item.i) == kind and item.ht and math.abs(item.ht - t) <= 30 and BNR:sameName(holderOf(item), me) then
                        count = count - 1
                    end
                end
            end
            handOver(kind, partner, me, t, count)
        end
    end)
end

local trade
local function readTrade()
    if not trade or trade.closed or not GetTradePlayerItemLink then
        return
    end
    local ok, partner = pcall(BNR.unitFullName, BNR, "NPC")
    trade.partner = ok and safe(partner) and BNR:normalizeName(partner) or trade.partner
    trade.given, trade.received = {}, {}
    for slot = 1, 6 do -- (the 7th isn't traded: it is for an enchant)
        table.insert(trade.given, itemOf(GetTradePlayerItemLink(slot)))
        table.insert(trade.received, itemOf(GetTradeTargetItemLink(slot)))
    end
end

BNR:on("TRADE_SHOW", function()
    trade = { given = {}, received = {} }
    readTrade()
end)
for _, event in ipairs({ "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE" }) do
    BNR:on(event, readTrade)
end
BNR:on("TRADE_CLOSED", function()
    if trade then
        trade.closed = true -- (the game empties the window; "Trade complete" comes before or after this)
    end
end)
BNR:on("UI_INFO_MESSAGE", function(_, message)
    if trade and message == (ERR_TRADE_COMPLETE or "Trade complete.") then
        local done = trade
        trade = nil
        if done.partner and not BNR.testMode and BNR.db then
            traded(done.partner, done.given, done.received)
        end
    end
end)

---------------------------------------------------------------------------
-- From the others
---------------------------------------------------------------------------
local function number(value)
    return value ~= "" and tonumber(value) or nil
end

local function readRow(key, item, quality, boss, t, winner, roll, passed, given, givenAt)
    quality, boss, t = tonumber(quality) or 0, tonumber(boss) or 0, tonumber(t) or 0
    if type(key) ~= "string" or not key:match("^[hmc][%w%-/:]+$") or #key > 60 or not (item or ""):match("^item:%d+[%-%d:]*$")
        or quality < BNR.LOOT_MIN_QUALITY or quality > 5 or boss < 0 or boss > HIDDEN + 9 or t > BNR:now() + 600 then
        return nil
    end
    givenAt = number(givenAt)
    if givenAt and (givenAt > BNR:now() + 600 or givenAt - t > TRADE_TIME + TRADE_SLACK + 60) then
        given, givenAt = nil, nil
    end
    return { i = item, q = quality, b = boss, t = t, w = BNR:normalizeName(winner or ""), r = number(roll), p = passed == "1" or nil,
        h = givenAt and BNR:normalizeName(given or "") or nil, ht = givenAt }
end

local function placeOf(leader, raidKey, week)
    week = tonumber(week) or 0
    if not BNR.db or BNR.testMode or not BNR.BOSSES[raidKey or ""] or not BNR:nameKey(leader or "")
        or math.abs(week - BNR:lastWeeklyReset()) > 600 then
        return nil
    end
    return { leader = leader, raid = raidKey, week = BNR:lastWeeklyReset() }
end

-- (28 Dec) Is the game's number of a roll the same on every computer? Counted whenever someone tells a roll I saw
-- myself, once each: db.rollCheck = { same, other, who, mine, theirs }. Only written down, nobody is told.
local compared = setmetatable({}, { __mode = "k" })
local function compareNumbers(sender, item, at, key)
    if compared[item] or key:sub(1, 1) ~= "h" or at:sub(1, 1) ~= "h" then
        return
    end
    compared[item] = true
    local check = BNR.db.rollCheck
    if at:match("^h%d+") == key:match("^h%d+") then
        check.same = (check.same or 0) + 1
    else
        check.other = (check.other or 0) + 1
        check.who, check.mine, check.theirs, check.t = sender, at, key, BNR:now()
    end
end

local function told(sender, place, key, ...)
    local row = readRow(key, ...)
    if not row or elsewhere(place, key) then
        return
    end
    local theirW, theirHt = row.w, row.ht or 0
    local item, at, changed = putRow(place, key, row, BNR:nameKey(sender))
    if not item then
        return
    end
    if claims[item] and claims[item].me then
        compareNumbers(sender, item, at, key)
    end
    if changed then
        BNR:lootNote("from " .. sender, at, item)
        BNR:refreshAll()
    end
    if (theirW ~= nil or item.w == nil) and theirHt >= (item.ht or 0) then
        local _, id = groupOf(place)
        BNR:cancelPending("LT" .. id .. at) -- they said all I know
        BNR:cancelPending("LT" .. id .. key)
    end
end

BNR.comm.LT = function(sender, leader, raidKey, week, key, item, quality, boss, t, winner, roll, passed, given, givenAt)
    local place = placeOf(leader, raidKey, week)
    if not place then
        return
    end
    local group = groupOf(place)
    local known = group and group.items[key or ""]
    if known and (number(givenAt or "") or 0) > (known.ht or 0) then
        -- a new trade: only one of its two players can tell it
        local ok = BNR:sameName(sender, given ~= "" and given or winner)
        ok = ok or (holderOf(known) ~= nil and BNR:sameName(sender, holderOf(known)))
        if not ok then
            given, givenAt = nil, nil
        end
    end
    told(sender, place, key, item, quality, boss, t, winner, roll, passed, given, givenAt)
end

-- how much a list has: the same number for the same items, whatever their keys
local function digest(group)
    local count, sum = 0, 0
    for _, item in pairs(group and group.items or {}) do
        count = count + 1
        sum = (sum + hash((kindOf(item.i) .. "/" .. (item.w or "") .. "/" .. (item.h or "")):lower())) % 2147483647
    end
    return count, sum
end

BNR.comm.LTQ = function(_, leader, raidKey, week, count, sum)
    local place = placeOf(leader, raidKey, week)
    if not place or fighting() or not BNR:canPack() then
        return
    end
    local group, id = groupOf(place)
    local mine, mySum = digest(group)
    count = tonumber(count) or 0
    if mine == 0 or mine < count or (mine == count and mySum == tonumber(sum)) then
        return
    end
    BNR:schedule("LTA" .. id, 0.3 + BNR.crowdWait(), function()
        if fighting() then
            return
        end
        local rows = {}
        for key, item in pairs(group.items) do
            rows[#rows + 1] = rowText(key, item)
        end
        sendPacked(group, rows, digest(group))
    end)
end

BNR.comm.LTP = function(sender, leader, raidKey, week, count, sum, part, total, ...)
    local place = placeOf(leader, raidKey, week)
    part, total = tonumber(part) or 0, tonumber(total) or 0
    if not place or part < 1 or part > total or total > 80 then
        return
    end
    local group, id = groupOf(place)
    if (tonumber(count) or 0) >= digest(group) then
        BNR:cancelPending("LTA" .. id) -- someone with as much answers
    end
    local from = BNR:nameKey(sender) .. id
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
        return
    end
    parts[from] = nil
    local text = BNR:unpackText(table.concat(open, "", 1, total))
    for line in (text or ""):gmatch("[^\n]+") do
        told(sender, place, strsplit("\t", line))
    end
end

---------------------------------------------------------------------------
-- For the raid page
---------------------------------------------------------------------------
-- whose loot a raid shows: its leader's, and the days it continues in this week when another one led them
local function groupsFor(event)
    local list = {}
    local last = BNR:lastWeeklyReset()
    local raidKey = BNR:raidInfo(event.raid).key
    if (event.time or 0) >= BNR:nextWeeklyReset() then
        return list
    end
    local week = (event.time or 0) >= last and last or last - WEEK
    for _, source in ipairs(BNR.progressSources(event)) do
        local day = source.day or event
        if source.name then
            list[#list + 1] = { place = { leader = source.name, raid = raidKey, week = week },
                -- an ended raid keeps what it had: the leader may go on with another day
                before = BNR:isEnded(day) and (BNR:endMoment(day) or 0) + LATE or nil }
        end
    end
    return list
end

-- { [boss] = { rows } } (0 = trash), how many in all. Purple and orange first.
function BNR:lootOf(event)
    local bosses, total = {}, 0
    local function add(key, item)
        bosses[item.b] = bosses[item.b] or {}
        table.insert(bosses[item.b], { key = key, item = item })
        total = total + 1
    end
    if self.testMode then
        for key, item in pairs(self.testLoot and self.testLoot[event.id] or {}) do
            add(key, item)
        end
    else
        for _, from in ipairs(groupsFor(event)) do
            local group = groupOf(from.place)
            for key, item in pairs(group and group.items or {}) do
                if not from.before or (item.t or 0) <= from.before then
                    add(key, item)
                end
            end
        end
    end
    for _, rows in pairs(bosses) do
        table.sort(rows, function(a, b)
            if a.item.q ~= b.item.q then
                return a.item.q > b.item.q
            elseif a.item.t ~= b.item.t then
                return a.item.t < b.item.t
            end
            return a.key < b.key
        end)
    end
    return bosses, total
end

-- the tab is open: does someone have more than I do? (once in half an hour for a leader's raid)
function BNR:askLoot(event)
    if self.testMode or not IsInGuild() or fighting() or not self:canPack() then
        return
    end
    for _, from in ipairs(groupsFor(event)) do
        local group, id = groupOf(from.place)
        if id and from.place.week == self:lastWeeklyReset() and (not asked[id] or self:now() - asked[id] >= ASK_AGAIN) then
            asked[id] = self:now()
            self:send("LTQ", from.place.leader, from.place.raid, from.place.week, digest(group))
        end
    end
end

---------------------------------------------------------------------------
-- When to read, and cleaning up: a week's loot goes with its raid cards
---------------------------------------------------------------------------
local function flush()
    local list = waiting
    waiting = {}
    for _, row in ipairs(list) do
        tell(row[1], row[2], row[3])
    end
    readHistory()
end
BNR:on("PLAYER_REGEN_ENABLED", function()
    BNR:after(1.5, function()
        if not fighting() then
            flush()
        end
    end)
end)
BNR:on("PLAYER_ENTERING_WORLD", function()
    BNR:after(5, function()
        if BNR.db then
            enteredAt()
            readHistory()
        end
    end)
end)

function BNR:pruneLoot()
    local last, now = self:lastWeeklyReset(), self:now()
    for id, group in pairs(self.db.loot) do
        if type(group) ~= "table" or type(group.items) ~= "table" or (group.week or 0) < last - WEEK
            or ((group.week or 0) < last - 600 and now > last + 6 * 3600) then
            self.db.loot[id] = nil
        end
    end
end

BNR:whenLoaded(function()
    BNR:pruneLoot()
    C_Timer.NewTicker(60, function()
        if not BNR.testMode then
            BNR:pruneLoot()
            readHistory()
        end
    end)
end)
