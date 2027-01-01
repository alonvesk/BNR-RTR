local _, BNR = ...

-- (user, 25 Dec: SPEC-DANH-SACH-BOSS.md, part 2) What the bosses dropped, who got it, who it was traded to: the data.
-- Look only: nothing is rolled, handed out or traded by us, and nobody types anything in.
--
-- Where it comes from, on every computer of the raid that has this version:
--   h  group loot: the game's own loot history (the boss, the winner, the roll). Every roll has a number of its own,
--      so two of the same item from one boss are two rolls and two rows. NEVER matched by the item alone.
--   m  master loot: the items on the corpse, when it is opened. One row per item on it, the same one after reopening.
--      (29 Dec) The corpse has another number on every computer: a boss (once a lockout) goes without it, other corpses
--      are matched by creature + item + time (twinOf); group.alias = { [their key] = the key of the row here }.
--   c  the chat line "X receives loot: Y": who got an item of the two above without a known winner; else a row of its own
--      (looted without a roll).
--   A completed trade between two players: one more step on the item's way, up to 4 hours after the drop (the game's own
--   limit); an item that binds when equipped: 30 days.
--
-- Kept by leader + raid + lockout week, not by the plan: a Barrow Deeps plan whose group goes to Hyjal shows nothing
-- of it, and the leader's Hyjal plan of the same week does.
--   loot["leader|HYJAL|week"] = { leader, raid, week, items = { [key] = {
--       i = "item:..", q = quality, b = boss (0 = trash, 101.. = hidden boss), t = when it dropped, w = winner, r = roll,
--       p = everyone passed, own = I hold it, wait = when I last told a trade no officer has confirmed yet,
--       path = { { from, to, t, gold, n, giver, fromOut, toOut }, ... } } } }   every trade, the oldest first
--         from nil: told by 1.2.2; gold: copper paid by "to" (below 0: by "from"); n: items in that trade when several;
--         giver: told by the one who gave it; fromOut / toOut: not in the guild at that moment
--
-- (user, 29 Dec: SPEC-THEO-DOI-LOOT.md) Who got an item and its way: shown to the guild master and officers only
-- (BNR:seesReceivers), kept by them for 30 days (the "Loot log" of the history). The others keep this week's, so nothing
-- is lost while no officer is online, and after it only what they hold themselves or still have to tell.
--
--   LT  leader raid week key item quality boss t winner roll passed - -        one row (1.2.2 also: givenTo givenAt)
--   LTQ leader raid week count sum hops hopSum          "does anyone have more than this?" (the tab is open; an officer logged in)
--   LTP leader raid week count sum part parts data      the answer: all rows, packed
--   LH  leader raid week (the row as in LT) path ask    a trade; ask: an officer's computer confirms it with LHK
--   LHP leader raid week count sum part parts data      rows with their way, packed (count 0: one trade, too long for LH)
--   LHQ leader raid week count sum hops hopSum          an officer asks the officers about an earlier week
--   LHK leader raid week key t                          an officer has the trade of t
-- Older versions ignore what they don't know: 1.2.2 never sees LH.

local WEEK = 7 * 86400
local EARLY = 1800            -- a group may start half an hour before the planned time
local LATE = 1800             -- ... and the last rolls end after "End raid"
local TRADE_TIME = 4 * 3600   -- the game lets a bound item be traded this long ...
local TRADE_SLACK = 600       -- ... counted from getting it, we know when it dropped
local KEEP = 30 * 86400       -- officers keep the lists, everyone the unbound items they hold
BNR.LOOT_KEEP = KEEP
local SAME_TRADE = 30         -- the two players of a trade tell it with times this close
local MOST_HOPS = 40
local WAIT_AGAIN = 600        -- no officer confirmed my trade: told again after this, then ever more rarely
local MOST_ROWS = 250
local CORPSE_TIME = 600       -- everyone looks into a corpse within this time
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

BNR.itemOf, BNR.qualityOf = itemOf, qualityOf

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

-- a bound item can't be traded after its 4 hours, one that binds when equipped always can
local function bindsOnEquip(item)
    return tonumber(safe((select(14, BNR.getItemInfo(item))))) == 2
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

-- the same for the attendance (the Lab changes this one too, but a known raid is never taken for another)
function BNR:raidPlace()
    return self:lootPlace()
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
        -- (30 Dec) a raid of "Big Raids" without a plan: its leader may not have the addon. Kept for whoever leads the group.
        leader = BNR:bigGroupLeader(raidKey)
        return leader and { raid = raidKey, leader = leader, week = BNR:lastWeeklyReset(), mine = BNR:sameName(leader, BNR:me()),
            from = BNR:now() - 3 * 3600 } or nil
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

-- the lists of this guild, put right once (saved by an older version). The guild may be known only a while after login.
local tidied = setmetatable({}, { __mode = "k" })
local function lists()
    local loot = BNR.db.loot
    if not tidied[loot] then
        tidied[loot] = true
        BNR:tidyLoot(loot)
    end
    return loot
end

local function groupOf(place, create)
    local id = groupKey(place.leader, place.raid, place.week)
    local group = id and lists()[id]
    if id and not group and create then
        group = { leader = BNR:normalizeName(place.leader), raid = place.raid, week = place.week, items = {} }
        lists()[id] = group
    end
    return group, id
end

---------------------------------------------------------------------------
-- The way of an item from hand to hand
---------------------------------------------------------------------------
local function holderOf(item)
    local path = item.path
    return path and path[#path] and path[#path].to or item.w
end

local function lastTrade(item)
    local path = item.path
    return path and path[#path] and path[#path].t or 0
end

local function sameHop(one, other)
    return math.abs(one.t - other.t) <= SAME_TRADE and BNR:sameName(one.to, other.to)
        and (not one.from or not other.from or BNR:sameName(one.from, other.from))
end

local function hasHop(item, hop)
    for _, known in ipairs(item.path or {}) do
        if sameHop(known, hop) then
            return true
        end
    end
    return false
end

-- one trade, mine or told: put in by its time; the same one told by both players is one. True: something is new
local function addHop(item, hop)
    local path = item.path or {}
    for _, known in ipairs(path) do
        if sameHop(known, hop) then
            local changed = false
            if hop.from and not known.from then
                known.from, changed = hop.from, true
            end
            for _, field in ipairs({ "fromOut", "toOut" }) do
                if hop[field] and not known[field] then
                    known[field], changed = true, true
                end
            end
            -- the money: the giver's word goes first
            if (hop.giver and not known.giver) or (hop.gold and not known.gold and not known.giver) then
                changed = changed or hop.gold ~= known.gold or hop.n ~= known.n
                known.gold, known.n, known.giver = hop.gold, hop.n, hop.giver
            end
            return changed
        end
    end
    if #path >= MOST_HOPS then
        return false
    end
    local at = #path + 1
    while at > 1 and path[at - 1].t > hop.t do
        at = at - 1
    end
    table.insert(path, at, hop)
    item.path = path
    return true
end

local function packPath(item)
    local hops = {}
    for index, hop in ipairs(item.path or {}) do
        hops[index] = table.concat({ hop.from or "", hop.to, hop.t, hop.gold or "", hop.n or "",
            (hop.giver and "g" or "") .. (hop.fromOut and "f" or "") .. (hop.toOut and "t" or "") }, "~")
    end
    return table.concat(hops, ";")
end

local function readPath(text, row)
    local hops = {}
    for part in (text or ""):gmatch("[^;]+") do
        local from, to, t, gold, n, flags = strsplit("~", part)
        to, t, gold, n, flags = BNR:normalizeName(to or ""), tonumber(t), tonumber(gold), tonumber(n), flags or ""
        if to and t and #hops < MOST_HOPS and t <= BNR:now() + 600 and t >= row.t - 600 and t <= row.t + KEEP + 86400 then
            hops[#hops + 1] = { from = BNR:normalizeName(from or ""), to = to, t = t, gold = gold ~= 0 and gold or nil,
                n = n and n > 1 and n or nil, giver = flags:find("g", 1, true) and true or nil,
                fromOut = flags:find("f", 1, true) and true or nil, toOut = flags:find("t", 1, true) and true or nil }
        end
    end
    table.sort(hops, function(a, b)
        return a.t < b.t
    end)
    return hops
end

-- (29 Dec, a Hyjal raid: 8 people looked into one boss, 2 items became 16 rows) A boss's corpse: without its number.
-- Older versions still send it, and older saved lists have it.
local function plainKey(key)
    local npc, rest = (key or ""):match("^m(%d+)%-%x+:(.+)$")
    return npc and CORPSES[tonumber(npc)] and "m" .. npc .. ":" .. rest or key
end

-- the key a row has in this list, when it came under another one
local function keyIn(group, key)
    key = plainKey(key)
    return group and group.alias and group.alias[key] or key
end

local function claim(item, who)
    claims[item] = claims[item] or {}
    claims[item][who] = true
end

-- The row this one is about, when it came under another key. Never by the item alone, and one teller's rows are
-- always different items: two of the same item told by one computer stay two.
local function twinOf(items, key, row, who)
    local kind, now = key:sub(1, 1), kindOf(row.i)
    local npc, nth = key:match("^m(%d+)%-%x+:.*:(%d+)$")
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
            elseif kind == "m" and other == "m" then
                local otherNpc, otherNth = otherKey:match("^m(%d+)%-%x+:.*:(%d+)$")
                match = npc ~= nil and npc == otherNpc and nth == otherNth and not told and gap <= CORPSE_TIME
                    and (sameWinner or row.w == nil or item.w == nil)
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
    key = keyIn(group, key)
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
    if at ~= key and at:sub(1, 1) == "m" and key:sub(1, 1) == "m" then
        group.alias = group.alias or {}
        group.alias[key] = at
    end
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
    return item, at, changed
end

---------------------------------------------------------------------------
-- Telling the guild: the leader's computer first, another one of the raid only when nobody did
---------------------------------------------------------------------------
local function rowText(key, item)
    return table.concat({ key, item.i, item.q, item.b, item.t, item.w or "", item.r or "", item.p and 1 or "", "", "" }, "\t")
end

-- the row and its way (ask: an officer should say that they have it)
local function tradeText(key, item, ask)
    return rowText(key, item) .. "\t" .. packPath(item) .. "\t" .. (ask and 1 or "")
end

-- rows packed together, cut into messages; count 0: only a few of what I have
local function sendPacked(group, rows, count, sum, kind)
    local data = BNR:packText(table.concat(rows, "\n"))
    local head = table.concat({ kind or "LTP", group.leader, group.raid, group.week, count, sum }, "\t")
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

local function sendTrade(group, key)
    local item = group.items[key]
    if not item or not item.path then
        return
    end
    local text = tradeText(key, item, item.wait)
    if #text + #group.leader + 40 <= LINE then
        BNR:send("LH", group.leader, group.raid, group.week, strsplit("\t", text))
    else
        sendPacked(group, { text }, 0, hash(text), "LHP")
    end
end

local function tellTrade(group, key)
    local _, id = groupOf(group)
    BNR:schedule("LH" .. id .. key, 0.5, function()
        if fighting() then
            waiting[#waiting + 1] = { group, key }
        else
            sendTrade(group, key)
        end
    end)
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
-- t: when it dropped. (30 Dec) After the weekly reset the game's history still has the rolls from before it: they are in
-- the list of the week before
local function elsewhere(place, key, t)
    local before = groupOf({ leader = place.leader, raid = place.raid, week = place.week - WEEK })
    local old = before and t and before.items[keyIn(before, key)]
    if old and (t < place.week or math.abs(t - (old.t or 0)) < 3600) then
        return true
    end
    if key:find("^m%d+:") then
        return false -- (a boss's corpse has the same key for every team)
    end
    local _, id = groupOf(place)
    for otherID, group in pairs(lists()) do
        -- (this week's only: officers keep earlier ones, and the game may use a number again)
        if otherID ~= id and group.week == place.week and group.items[key] then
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
    if t < math.max(since - 5, place.from) or elsewhere(place, "h" .. number, t) then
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
            local key = plainKey("m" .. at .. ":" .. seen[at])
            if not elsewhere(place, key, BNR:now()) then
                found(place, key, { i = item, q = quality, b = boss, t = BNR:now() })
            end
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
-- not in the guild (nil: the guild's list isn't here yet)
local function outsider(name)
    return next(BNR.guild) ~= nil and not BNR:sameName(name, BNR:me()) and not BNR:guildMember(name) or nil
end

-- `count` of an item go from one player to another
local function handOver(kind, from, to, t, count, deal)
    for _ = 1, count do
        local best, bestKey, bestGroup
        local lone, loneKey, loneGroup, others = nil, nil, nil, 0
        for _, group in pairs(lists()) do
            for key, item in pairs(group.items) do
                if kindOf(item.i) == kind and t >= (item.t or 0) and t > lastTrade(item) then
                    local holder, age = holderOf(item), t - (item.t or 0)
                    local free = age <= TRADE_TIME + TRADE_SLACK
                    if holder and BNR:sameName(holder, from) then
                        if free or (age <= KEEP and bindsOnEquip(item.i)) then
                            -- two of the same: the one not given away yet, then the older one (the same on both computers)
                            local kept = item.w ~= nil and BNR:sameName(holder, item.w)
                            local bestKept = best and best.w ~= nil and BNR:sameName(holderOf(best), best.w) or false
                            local better = not best or (kept and not bestKept)
                                or (kept == bestKept and (item.t < best.t or (item.t == best.t and key < bestKey)))
                            if better then
                                best, bestKey, bestGroup = item, key, group
                            end
                        end
                    elseif free and t > lastTrade(item) + SAME_TRADE and not (holder and BNR:sameName(holder, to)) then
                        others, lone, loneKey, loneGroup = others + 1, item, key, group
                    end
                end
            end
        end
        -- A trade before this one that nobody saw: only when there is a single item it can be. Never for an item that
        -- binds when equipped: anyone may have one from elsewhere.
        if not best and others == 1 and not bindsOnEquip(lone.i) then
            best, bestKey, bestGroup = lone, loneKey, loneGroup
        end
        if not best then
            return
        end
        addHop(best, { from = from, to = to, t = t, gold = deal.gold, n = deal.n, giver = deal.giver,
            fromOut = outsider(from), toOut = outsider(to) })
        best.wait, best.waits = nil, nil
        if not BNR:isOfficer(BNR:me()) then
            best.wait = t
        end
        BNR:lootNote("trade", bestKey, best)
        tellTrade(bestGroup, bestKey)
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

local function traded(done)
    local me, partner, t = BNR:me(), done.partner, BNR:now()
    local paid = done.theirMoney - done.myMoney -- (to me)
    local function deal(list, gold, giver)
        return { gold = gold ~= 0 and gold or nil, n = #list > 1 and #list or nil, giver = giver }
    end
    for kind, count in pairs(kindsIn(done.given)) do
        handOver(kind, me, partner, t, count, deal(done.given, paid, true))
    end
    -- what I got: the other one's addon tells it; mine only when it hasn't
    BNR:after(8, function()
        for kind, count in pairs(kindsIn(done.received)) do
            for _, group in pairs(lists()) do
                for _, item in pairs(group.items) do
                    if kindOf(item.i) == kind and item.path and math.abs(lastTrade(item) - t) <= SAME_TRADE and BNR:sameName(holderOf(item), me) then
                        count = count - 1
                    end
                end
            end
            handOver(kind, partner, me, t, count, deal(done.received, -paid))
        end
    end)
end

local function money(get)
    local ok, amount = pcall(get or function() end)
    return ok and tonumber(safe(amount)) or 0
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
    trade.myMoney, trade.theirMoney = money(GetPlayerTradeMoney), money(GetTargetTradeMoney)
end

BNR:on("TRADE_SHOW", function()
    trade = { given = {}, received = {}, myMoney = 0, theirMoney = 0 }
    readTrade()
end)
for _, event in ipairs({ "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE" }) do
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
            traded(done)
        end
    end
end)

---------------------------------------------------------------------------
-- From the others
---------------------------------------------------------------------------
local function number(value)
    return value ~= "" and tonumber(value) or nil
end

-- the row; and the trade 1.2.2 tells with it (the last one only)
local function readRow(key, item, quality, boss, t, winner, roll, passed, given, givenAt)
    quality, boss, t = tonumber(quality) or 0, tonumber(boss) or 0, tonumber(t) or 0
    if type(key) ~= "string" or not key:match("^[hmc][%w%-/:]+$") or #key > 60 or not (item or ""):match("^item:%d+[%-%d:]*$")
        or quality < BNR.LOOT_MIN_QUALITY or quality > 5 or boss < 0 or boss > HIDDEN + 9 or t > BNR:now() + 600 then
        return nil
    end
    local row = { i = item, q = quality, b = boss, t = t, w = BNR:normalizeName(winner or ""), r = number(roll), p = passed == "1" or nil }
    givenAt = number(givenAt or "")
    local to = BNR:normalizeName(given or "") or row.w -- (none: it went back to the winner)
    if givenAt and to and givenAt <= BNR:now() + 600 and givenAt - t <= TRADE_TIME + TRADE_SLACK + 60 then
        return row, { to = to, t = givenAt }
    end
    return row
end

-- earlier: also a week before this one (what the officers keep, and trades of unbound items)
local function placeOf(leader, raidKey, week, earlier)
    week = tonumber(week) or 0
    if not BNR.db or BNR.testMode or not BNR.BOSSES[raidKey or ""] or not BNR:nameKey(leader or "") then
        return nil
    end
    local last = BNR:lastWeeklyReset()
    local back = math.floor((last - week) / WEEK + 0.5)
    local mine = last - back * WEEK
    if math.abs(week - mine) > 600 or back < 0 or (back > 0 and not earlier) or mine + WEEK < BNR:now() - KEEP then
        return nil
    end
    return { leader = leader, raid = raidKey, week = mine, old = back > 0 }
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
    key = plainKey(key)
    local row, hop = readRow(key, ...)
    if not row or elsewhere(place, key, row.t) then
        return
    end
    local theirW = row.w
    local item, at, changed = putRow(place, key, row, BNR:nameKey(sender))
    if not item then
        return
    end
    changed = hop and addHop(item, hop) or changed
    if claims[item] and claims[item].me then
        compareNumbers(sender, item, at, key)
    end
    if changed then
        BNR:lootNote("from " .. sender, at, item)
        BNR:refreshAll()
    end
    if theirW ~= nil or item.w == nil then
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
    local known = group and group.items[keyIn(group, key or "")]
    local at = number(givenAt or "")
    if known and at then
        -- a new trade: only one of its two players can tell it
        local to = BNR:normalizeName(given ~= "" and given or winner or "")
        if to and not hasHop(known, { to = to, t = at }) and not BNR:sameName(sender, to)
            and not (holderOf(known) ~= nil and BNR:sameName(sender, holderOf(known))) then
            given, givenAt = nil, nil
        end
    end
    told(sender, place, key, item, quality, boss, t, winner, roll, passed, given, givenAt)
end

-- A row with its way. single: one trade just made, told by one of its two players; else a whole list
local function toldTrade(sender, place, single, key, item, quality, boss, t, winner, roll, passed, _, _, path, ask)
    local theirKey = key
    key = plainKey(key)
    local row = readRow(key, item, quality, boss, t, winner, roll, passed)
    if not row or elsewhere(place, key, row.t) then
        return
    end
    local hops = readPath(path, row)
    local last = hops[#hops]
    if single and not (last and (BNR:sameName(sender, last.to) or (last.from and BNR:sameName(sender, last.from)))) then
        return
    end
    local officer = BNR:isOfficer(BNR:me())
    local group, id = groupOf(place)
    if place.old and not (officer and (single or BNR:isOfficer(sender))) then
        -- an earlier week: for the others only what they hold now, or had
        if not single or not (BNR:sameName(last.to, BNR:me()) or (group and group.items[keyIn(group, key)])) then
            return
        end
    end
    local mine, at, changed = putRow(place, key, row, BNR:nameKey(sender))
    if not mine then
        return
    end
    for _, hop in ipairs(hops) do
        changed = addHop(mine, hop) or changed
    end
    if changed then
        BNR:lootNote("trade from " .. sender, at, mine)
        BNR:refreshAll()
    end
    if ask == "1" and officer and last then
        BNR:schedule("LHK" .. id .. theirKey, 0.5 + BNR.crowdWait(), function()
            if not fighting() then -- (else it is told again)
                BNR:send("LHK", place.leader, place.raid, place.week, theirKey, last.t)
            end
        end)
    end
end

BNR.comm.LH = function(sender, leader, raidKey, week, key, ...)
    local place = placeOf(leader, raidKey, week, true)
    if place and key then
        toldTrade(sender, place, true, key, ...)
    end
end

BNR.comm.LHK = function(sender, leader, raidKey, week, key, t)
    local place = placeOf(leader, raidKey, week, true)
    if not place or not key or not BNR:isOfficer(sender) then
        return
    end
    local group, id = groupOf(place)
    BNR:cancelPending("LHK" .. id .. key)
    local item = group and group.items[keyIn(group, key)]
    if item and item.wait and math.abs(lastTrade(item) - (tonumber(t) or 0)) <= SAME_TRADE then
        item.wait, item.waits = nil, nil
    end
end

-- my trades no officer has confirmed (none was online, or only with an older version): told again while one is online
local function tellWaiting()
    if fighting() or BNR:isOfficer(BNR:me()) then
        return
    end
    local online = false
    for _, member in pairs(BNR.guild) do
        online = online or (member.online and BNR:isOfficer(member.name))
    end
    if not online then
        return
    end
    for _, group in pairs(lists()) do
        for key, item in pairs(group.items) do
            local waits = item.waits or 0
            if item.wait and BNR:now() - item.wait >= WAIT_AGAIN * 2 ^ math.min(waits, 5) then
                item.wait, item.waits = BNR:now(), waits + 1
                tellTrade(group, key)
            end
        end
    end
end

-- how much a list has: the same number for the same items, whatever their keys
local function digest(group)
    local count, sum = 0, 0
    for _, item in pairs(group and group.items or {}) do
        count = count + 1
        sum = (sum + hash((kindOf(item.i) .. "/" .. (item.w or "") .. "/"):lower())) % 2147483647
    end
    return count, sum
end

-- ... and how many trades
local function pathDigest(group)
    local count, sum = 0, 0
    for _, item in pairs(group and group.items or {}) do
        for index, hop in ipairs(item.path or {}) do
            count = count + 1
            sum = (sum + hash((kindOf(item.i) .. "/" .. index .. "/" .. hop.to):lower())) % 2147483647
        end
    end
    return count, sum
end

-- mine has more than theirs, or as much but not the same
local function more(mine, mySum, count, sum)
    count = tonumber(count) or 0
    return mine > 0 and (mine > count or (mine == count and mySum ~= tonumber(sum)))
end

-- rows with their way: only the traded ones, or all
local function answerTrades(group, id, all)
    BNR:schedule("LHA" .. id, 0.6 + BNR.crowdWait(), function()
        if fighting() then
            return
        end
        local rows = {}
        for key, item in pairs(group.items) do
            if all or item.path then
                rows[#rows + 1] = tradeText(key, item)
            end
        end
        local hops, hopSum = pathDigest(group)
        if #rows > 0 then
            sendPacked(group, rows, hops + (all and size(group.items) or 0), hopSum, "LHP")
        end
    end)
end

BNR.comm.LTQ = function(_, leader, raidKey, week, count, sum, hops, hopSum)
    local place = placeOf(leader, raidKey, week)
    if not place or fighting() or not BNR:canPack() then
        return
    end
    local group, id = groupOf(place)
    if tonumber(hops) then -- (1.2.2 doesn't ask for it)
        local mine, mySum = pathDigest(group)
        if more(mine, mySum, hops, hopSum) then
            answerTrades(group, id)
        end
    end
    local mine, mySum = digest(group)
    if not more(mine, mySum, count, sum) then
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

-- an earlier week: between officers only
BNR.comm.LHQ = function(sender, leader, raidKey, week, count, sum, hops, hopSum)
    local place = placeOf(leader, raidKey, week, true)
    if not place or fighting() or not BNR:canPack() or not BNR:isOfficer(BNR:me()) or not BNR:isOfficer(sender) then
        return
    end
    local group, id = groupOf(place)
    local mine, mySum = digest(group)
    local myHops, myHopSum = pathDigest(group)
    if more(mine, mySum, count, sum) or more(myHops, myHopSum, hops, hopSum) then
        answerTrades(group, id, true)
    end
end

-- the parts of a packed answer: its text once all are here
local function collect(from, sum, part, total, ...)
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
    return BNR:unpackText(table.concat(open, "", 1, total))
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
    for line in (collect(BNR:nameKey(sender) .. id, sum, part, total, ...) or ""):gmatch("[^\n]+") do
        told(sender, place, strsplit("\t", line))
    end
end

BNR.comm.LHP = function(sender, leader, raidKey, week, count, sum, part, total, ...)
    local place = placeOf(leader, raidKey, week, true)
    part, total, count = tonumber(part) or 0, tonumber(total) or 0, tonumber(count) or 0
    if not place or part < 1 or part > total or total > 80 then
        return
    end
    local group, id = groupOf(place)
    if count > 0 and count >= pathDigest(group) + (place.old and digest(group) or 0) then
        BNR:cancelPending("LHA" .. id)
    end
    for line in (collect(BNR:nameKey(sender) .. id .. "/LH", sum, part, total, ...) or ""):gmatch("[^\n]+") do
        toldTrade(sender, place, count == 0, strsplit("\t", line))
    end
end

---------------------------------------------------------------------------
-- For the raid page
---------------------------------------------------------------------------
-- (30 Dec) A raid that went on over the weekly reset: what dropped after it is in the next week's list (kept by the week
-- of the drop). That list, up to the raid's end; nil: no reset came while it ran.
local function overReset(place, over)
    local after = place.week + WEEK
    if over <= after or after > BNR:lastWeeklyReset() + 600 then
        return nil
    end
    return { place = { leader = place.leader, raid = place.raid, week = after }, before = over + LATE }
end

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
            list[#list + 1] = overReset(list[#list].place, BNR:endMoment(day) or 0)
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

-- does someone have more than I do? (once in half an hour for a leader's raid)
local function ask(place, kind)
    local group, id = groupOf(place)
    if id and (not asked[id] or BNR:now() - asked[id] >= ASK_AGAIN) then
        asked[id] = BNR:now()
        local count, sum = digest(group)
        BNR:send(kind, place.leader, place.raid, place.week, count, sum, pathDigest(group))
    end
end

-- the tab is open
function BNR:askLoot(event)
    if self.testMode or not IsInGuild() or fighting() or not self:canPack() then
        return
    end
    for _, from in ipairs(groupsFor(event)) do
        if from.place.week == self:lastWeeklyReset() then
            ask(from.place, "LTQ")
        end
    end
end

---------------------------------------------------------------------------
-- For the guild master and the officers
---------------------------------------------------------------------------
-- may I see who got an item and where it went (a rank not known yet: no)
function BNR:seesReceivers()
    return self:amOfficer()
end

-- the way of an item, ready to show: { { name (nil: not known), gap, out, t, roll }, ... }, { { who, gold, n }, ... }
function BNR:lootChain(item)
    local nodes, deals = { { name = item.w, roll = item.r, first = true } }, {}
    local holder = item.w
    for _, hop in ipairs(item.path or {}) do
        if hop.from and not (holder and self:sameName(holder, hop.from)) then
            if holder then
                nodes[#nodes + 1] = { gap = true }
            end
            nodes[#nodes + 1] = { name = hop.from }
        elseif not hop.from and holder and self:sameName(holder, hop.to) then
            nodes[#nodes + 1] = { gap = true } -- (1.2.2: it came back, from whom wasn't kept)
        end
        nodes[#nodes].out = nodes[#nodes].out or hop.fromOut
        nodes[#nodes + 1] = { name = hop.to, t = hop.t, out = hop.toOut }
        if hop.gold then
            deals[#deals + 1] = { who = hop.gold > 0 and hop.to or hop.from or holder, gold = math.abs(hop.gold), n = hop.n }
        end
        holder = hop.to
    end
    return nodes, deals
end

-- the list a raid of the history belongs to: its leader's, of that week
local function logPlace(entry)
    local last, time = BNR:lastWeeklyReset(), entry.time or 0
    local week = time >= last and last or last - math.ceil((last - time) / WEEK) * WEEK
    return entry.leader and { leader = entry.leader, raid = BNR:raidInfo(entry.raid).key, week = week } or nil
end

-- { { key, item }, ... }, the newest first
function BNR:lootLog(entry)
    local rows = {}
    if not entry or not self:seesReceivers() then
        return rows
    end
    local items
    if self.testMode then
        items = self.testLoot and self.testLoot[entry.id]
    else
        local place = logPlace(entry)
        local group = place and groupOf(place)
        local after = place and overReset(place, math.min(entry.t or 0, (entry.time or 0) + 6 * 3600))
        local later = after and groupOf(after.place)
        items = group and group.items
        for key, item in pairs(later and later.items or {}) do
            if (item.t or 0) <= after.before then
                rows[#rows + 1] = { key = key, item = item }
            end
        end
    end
    for key, item in pairs(items or {}) do
        rows[#rows + 1] = { key = key, item = item }
    end
    table.sort(rows, function(a, b)
        if a.item.t ~= b.item.t then
            return a.item.t > b.item.t
        end
        return a.key < b.key
    end)
    return rows
end

function BNR:askLootLog(entry)
    local place = entry and logPlace(entry)
    if self.testMode or not place or not IsInGuild() or fighting() or not self:canPack() or not self:isOfficer(self:me())
        or place.week + WEEK < self:now() - KEEP then
        return
    end
    ask(place, place.week == self:lastWeeklyReset() and "LTQ" or "LHQ")
    local after = overReset(place, math.min(entry.t or 0, (entry.time or 0) + 6 * 3600))
    if after then
        ask(after.place, after.place.week == self:lastWeeklyReset() and "LTQ" or "LHQ")
    end
end

-- an officer logged in: this week's raids that began without them (once a session)
local function catchUp()
    if BNR.lootCaughtUp or fighting() or not BNR:canPack() or not BNR:isOfficer(BNR:me()) then
        return
    end
    BNR.lootCaughtUp = true
    local last, now = BNR:lastWeeklyReset(), BNR:now()
    for _, event in pairs(BNR.db.events) do
        if type(event) == "table" and event.status ~= "deleted" and (event.time or 0) >= last and event.time <= now then
            BNR:askLoot(event)
        end
    end
end

---------------------------------------------------------------------------
-- When to read, and cleaning up
---------------------------------------------------------------------------
local function flush()
    local list = waiting
    waiting = {}
    for _, row in ipairs(list) do
        if row[3] then
            tell(row[1], row[2], row[3])
        else
            tellTrade(row[1], row[2])
        end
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

-- (29 Dec) officers: 30 days; the others: also what they hold and can still trade, and what no officer has yet
function BNR:pruneLoot()
    local last, now, me = self:lastWeeklyReset(), self:now(), self:me()
    local known = GetGuildInfo and select(3, GetGuildInfo("player")) ~= nil
    local others = known and not self:isOfficer(me) -- (a rank not known yet: nothing goes)
    local loot = lists()
    for id, group in pairs(loot) do
        if type(group) ~= "table" or type(group.items) ~= "table" then
            loot[id] = nil
        else
            local week = group.week or 0
            local over = week < last - WEEK or (week < last - 600 and now > last + 6 * 3600)
            for key, item in pairs(group.items) do
                local holder = holderOf(item)
                if holder and self:sameName(holder, me) then
                    item.own = holder
                elseif item.own and not (holder and self:sameName(holder, item.own)) then
                    item.own = nil -- (own of another character of mine stays)
                end
                local mine = item.own and (self.getItemInfo(item.i) == nil or bindsOnEquip(item.i))
                if (item.t or 0) < now - KEEP or (over and others and not item.wait and not mine) then
                    group.items[key] = nil
                end
            end
            if over and next(group.items) == nil then
                loot[id] = nil
            end
        end
    end
end

-- Lists saved by an older version: "given to" becomes the first step of the item's way (1.2.2), and the rows of one
-- boss's corpse become one again (before 29 Dec)
function BNR:tidyLoot(loot)
    for _, group in pairs(loot) do
        local old = {}
        for key, item in pairs(type(group) == "table" and type(group.items) == "table" and group.items or {}) do
            if item.ht then
                local to = item.h or item.w
                if to then
                    addHop(item, { to = to, t = item.ht })
                end
                item.h, item.ht = nil, nil
            end
            if plainKey(key) ~= key then
                old[#old + 1] = { key = key, item = item }
            end
        end
        table.sort(old, function(a, b)
            if a.item.t ~= b.item.t then
                return a.item.t < b.item.t
            end
            return a.key < b.key
        end)
        for _, row in ipairs(old) do
            local key = plainKey(row.key)
            local kept = group.items[key]
            group.items[row.key] = nil
            if not kept then
                group.items[key] = row.item
            else
                kept.w = kept.w or row.item.w
                for _, hop in ipairs(row.item.path or {}) do
                    addHop(kept, hop)
                end
            end
        end
    end
end

local saw
BNR:whenLoaded(function()
    C_Timer.NewTicker(60, function()
        if not BNR.testMode then
            BNR:pruneLoot()
            readHistory()
            tellWaiting()
            catchUp()
            local sees = BNR:seesReceivers()
            if saw ~= nil and saw ~= sees then
                BNR:refreshAll() -- (my rank changed)
            end
            saw = sees
        end
    end)
end)
