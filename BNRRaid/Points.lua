local _, BNR = ...

-- (user, 30 Dec) "Big Raids": the 40-man raids, who was there when the boss died, what they won, and the score -1 / +0 / +1.
-- Rules: LUAT-LOOT-ONYXIA.md section 2. Spec: SPEC-TAB-DIEM-ONYXIA.md. The window: UI_Points.lua.
-- A raid is kept as it was; the scores are counted again from the first raid each time, never stored.
--   raid = { id, time, leader, people = { [nameKey] = { name, class, role, here = true } }, loot = { { n, i, q, who = nameKey, kind } } }
--   gone = true: taken off again (PointsSync.lua keeps it, so the others take it off too); not on the board
--   kind: "MS" (Mainspec, wanted by 2 or more), "OS" (Offspec), "SOLO" (nobody else wanted it), "NONE" (nobody took it)
-- Here: counting, reading, and (below) the draft of a raid. Filling it in and loading it: PointsLoad.lua. The guild: PointsSync.lua.

-- the tab: off in the official version until 1.2.5 (build.py turns it on in the beta)
BNR.BIG_RAIDS = true
BNR.BIG_ALWAYS = false -- the beta: the tab is there whatever the guild master's switch says (build.py)
BNR.BIG_LIST = { { key = "ONYXIA", name = "Onyxia 40", title = "Onyxia's Lair" } }

local COOLDOWN, SAFE = 1, -4 -- the state after a raid: 1 = +1; 0 to -3 = +0 with that many raids without a win; -4 = -1
local AWAY_MARK = 3          -- "!" from this many raids missed in a row
BNR.BIG_AWAY_MARK = AWAY_MARK

function BNR.pointsAfter(state, here, wonMain)
    if wonMain then
        return COOLDOWN
    elseif here then
        return math.max(SAFE, state - 1)
    end
    return state
end

function BNR.pointsShown(state)
    return state == COOLDOWN and 1 or state == SAFE and -1 or 0
end

-- raids until the score changes by itself, coming and winning nothing (nil: it stays)
function BNR.pointsLeft(state)
    if state == COOLDOWN then
        return 1
    elseif state > SAFE then
        return state - SAFE
    end
end

-- [id] = raid, those taken off too (toWrite: something will be put in it)
function BNR:bigStore(key, toWrite)
    local store = self.db and self.db.bigRaids or {}
    if self.testMode then
        self.testBig = self.testBig or {}
        store = self.testBig
    end
    if toWrite then
        store[key] = store[key] or {}
    end
    return store[key] or {}
end

-- the raids of one board, oldest first: week 1, 2, 3...
function BNR:bigRaids(key)
    local list = {}
    for _, raid in pairs(self:bigStore(key)) do
        if not raid.gone then
            list[#list + 1] = raid
        end
    end
    table.sort(list, function(a, b)
        if a.time ~= b.time then
            return a.time < b.time
        end
        return tostring(a.id) < tostring(b.id)
    end)
    return list
end

local function wins(raid)
    local won = {}
    for _, item in ipairs(raid.loot or {}) do
        if item.who and item.kind ~= "NONE" then
            won[item.who] = won[item.who] or {}
            table.insert(won[item.who], item)
        end
    end
    return won
end

-- the kind shown for somebody's items: Mainspec before Offspec before Solo
local ORDER = { MS = 1, OS = 2, SOLO = 3 }
local function bestKind(items)
    local best
    for _, item in ipairs(items or {}) do
        if ORDER[item.kind] and (not best or ORDER[item.kind] < ORDER[best]) then
            best = item.kind
        end
    end
    return best
end

-- Everybody who has come up to this week. week = #raids + 1: the coming raid (nobody is "here" yet).
-- Per person: name, class, role, here, items, kind, before (last raid's score), now (walking in), after (the next raid),
-- away (raids missed in a row up to this one), came (how many raids), state (after it).
-- Second result: the raids.
function BNR:bigBoard(key, week)
    local raids = self:bigRaids(key)
    local people = {}
    for index = 1, math.min(week, #raids) do
        local raid = raids[index]
        local won = wins(raid)
        for id, person in pairs(raid.people or {}) do
            local row = people[id]
            if not row then
                row = { key = id, state = 0, now = 0, after = 0, away = 0, came = 0, got = 0 }
                people[id] = row
            end
            row.name, row.class, row.role = person.name or row.name, person.class or row.class, person.role or row.role
        end
        for id, row in pairs(people) do
            local person = raid.people and raid.people[id]
            local here = person and person.here and true or false
            local items = won[id]
            row.before = index > 1 and row.now or nil
            row.now = BNR.pointsShown(row.state)
            row.state = BNR.pointsAfter(row.state, here, bestKind(items) == "MS")
            row.after = BNR.pointsShown(row.state)
            row.here, row.items, row.kind = here, items, bestKind(items)
            row.away = here and 0 or row.away + 1
            row.came = row.came + (here and 1 or 0)
            row.got = row.got + #(items or {})
        end
    end
    if week > #raids then
        for _, row in pairs(people) do
            row.before, row.now = #raids > 0 and row.now or nil, row.after
            row.here, row.items, row.kind, row.after = nil, nil, nil, nil
        end
    end
    local list = {}
    for _, row in pairs(people) do
        list[#list + 1] = row
    end
    table.sort(list, function(a, b)
        if (a.here or false) ~= (b.here or false) then
            return a.here or false
        end
        return (a.name or "") < (b.name or "")
    end)
    return list, raids
end

-- (spec 9.3) who isn't in the guild (any more) isn't on the board; back in the guild: there again, with their score.
-- Results: the list without them; their names
function BNR:bigInGuild(list)
    local kept, out = {}, {}
    if self.testMode or not self.guildWhole or next(self.guild) == nil then
        return list, out
    end
    for _, row in ipairs(list) do
        if self:guildMember(row.name) or self:sameName(row.name, self:me()) then
            kept[#kept + 1] = row
        else
            out[#out + 1] = row.name
        end
    end
    return kept, out
end

-- an item entered by its name (no number, so no stats): the one of that name in the raids, the noted loot, or the game itself
local named = {}
function BNR:bigItemNamed(name)
    if not name or named[name] then
        return name and named[name]
    end
    local function look(list)
        for _, item in pairs(list or {}) do
            if item.i and (item.n or self.getItemInfo(item.i)) == name then
                named[name] = item.i
                return true
            end
        end
    end
    for _, big in ipairs(self.BIG_LIST) do
        for _, raid in pairs(self:bigStore(big.key)) do
            if look(raid.loot) then
                return named[name]
            end
        end
    end
    for _, group in pairs(self.db.loot or {}) do
        if look(group.items) then
            return named[name]
        end
    end
    named[name] = BNR.itemOf(BNR.itemLinkNamed(name))
    return named[name]
end

-- one person: a line per raid since their first, newest first, and where they stand now
function BNR:bigPerson(key, id)
    local raids = self:bigRaids(key)
    local lines, last = {}, nil
    for week = 1, #raids do
        for _, row in ipairs((self:bigBoard(key, week))) do
            if row.key == id then
                last = row
                table.insert(lines, 1, { week = week, time = raids[week].time, here = row.here, items = row.items, kind = row.kind,
                                         now = row.now, after = row.after })
            end
        end
    end
    return last, lines, #raids
end

-- every item of the board, newest raid first
function BNR:bigLoot(key)
    local raids, list = self:bigRaids(key), {}
    for week = #raids, 1, -1 do
        for _, item in ipairs(raids[week].loot or {}) do
            local person = item.who and raids[week].people[item.who]
            list[#list + 1] = { week = week, time = raids[week].time, item = item, person = person, kind = item.kind }
        end
    end
    return list
end

-- names that fit what was typed, accents and capitals aside; those that start with it (a first or a last name) first
function BNR:bigSearch(list, text, most)
    local function bare(name)
        return (BNR.plain(name or "") or ""):lower()
    end
    local want = bare(strtrim(text or ""))
    local first, rest = {}, {}
    if want == "" then
        return first
    end
    for _, row in ipairs(list) do
        local name = bare(row.name)
        local at = name:find(want, 1, true)
        if at then
            table.insert((at == 1 or name:sub(at - 1, at - 1) == " ") and first or rest, row)
        end
    end
    for _, row in ipairs(rest) do
        first[#first + 1] = row
    end
    for index = #first, (most or 8) + 1, -1 do
        first[index] = nil
    end
    return first
end

---------------------------------------------------------------------------
-- (part 2) Who is there when the boss dies: the whole raid group at that moment, so whoever leaves early counts too.
-- Kept as a draft on the computers of the group's leader and of the officers in it; an officer confirms it later.
--   draft = { id, key, time, week, leader, by, size, people = { [nameKey] = { name, class, role, here, unsure, guest } },
--             open = true while the game still hides names, missing = how many never got a name, test = made by the Lab }
-- During a fight the game may hide the names. So the group is remembered whenever it can be read (`roster`): nobody came or
-- went since: that is the answer. Else the group is read again after the fight, and whoever is in only one of the two
-- lists is marked "unsure".
---------------------------------------------------------------------------
local FIGHT = { [1084] = "ONYXIA" }
local SAME_KILL = 600          -- the game tells a kill by two events
local TRY_EVERY, TRY_FOR = 2, 300
local KEEP_DRAFTS = 30 * 86400
local roster                   -- the raid group as last read whole: { people, size, leader, changed }

-- pcall's answer, nil when it failed or the game hides it
local function open(ok, value)
    if not ok or BNR.hasSecret(value) then
        return nil
    end
    return value
end

local function readGroup()
    local grouped, raid = open(pcall(IsInGroup)), open(pcall(IsInRaid))
    local size = grouped and tonumber(open(pcall(GetNumGroupMembers))) or 1
    local group, got = { people = {}, size = size }, 0
    for index = 1, size do
        local unit = grouped and raid and "raid" .. index or index == 1 and "player" or "party" .. (index - 1)
        local name = open(pcall(BNR.unitFullName, BNR, unit))
        local key = name and BNR:nameKey(name)
        if key then
            got = got + 1
            local _, _, class = pcall(UnitClass, unit)
            class = not BNR.hasSecret(class) and class or nil
            local role = open(pcall(UnitGroupRolesAssigned, unit))
            group.people[key] = { name = name, class = class, role = role ~= "NONE" and role or nil, unit = unit }
            if open(pcall(UnitIsGroupLeader, unit)) then
                group.leader = name
            end
            if raid and GetRaidRosterInfo and open(pcall(function() return (select(11, GetRaidRosterInfo(index))) end)) then
                group.looter = name -- (the master looter)
            end
        end
    end
    group.whole = got >= size
    return group
end

local function remember()
    if not BNR.BIG_RAIDS then
        return
    end
    if not open(pcall(IsInRaid)) then
        roster = nil
        return
    end
    local group = readGroup()
    if group.whole then
        roster = group
    elseif roster and group.size ~= roster.size then
        roster.changed = true
    end
end

-- who leads the raid group I am in, for a raid of the list; only a group of our guild (Loot.lua: no plan for it)
function BNR:bigGroupLeader(raidKey)
    local listed
    for _, big in ipairs(self.BIG_LIST) do
        listed = listed or big.key == raidKey
    end
    if not listed or not self:bigShown() or not open(pcall(IsInRaid)) then
        return nil
    end
    local leader = readGroup().leader or roster and roster.leader
    return leader and (self:guildMember(leader) or self:sameName(leader, self:me())) and leader or nil
end

-- the role: the group's, else the one they signed up with for this raid, else their class's
local function signedRole(draft, id)
    local best, gap
    for _, event in pairs(BNR.db.events) do
        local entry = type(event) == "table" and event.status ~= "deleted" and event.signups and event.signups[id]
        if entry and entry.role and BNR:raidInfo(event.raid).key == draft.key then
            local far = math.abs((event.time or 0) - draft.time)
            if far <= 86400 and (not gap or far < gap) then
                best, gap = entry.role, far
            end
        end
    end
    return best
end

local function put(draft, id, person, unsure)
    local member = BNR:guildMember(person.name)
    local class = person.class or member and member.class
    draft.people[id] = { name = person.name, class = class, here = true, unsure = unsure or nil, guest = not member or nil,
                         role = person.role or signedRole(draft, id) or BNR.roleFor(person.unit, class) }
end

BNR.bigPut = put

-- how many are noted, and how many of them to look at
function BNR:bigDraftCount(draft)
    local count, unsure = 0, 0
    for _, person in pairs(draft.people) do
        count = count + 1
        unsure = unsure + (person.unsure and 1 or 0)
    end
    return count, unsure
end

local function close(draft)
    draft.open = nil
    local count, unsure = BNR:bigDraftCount(draft)
    draft.missing = draft.size > count and draft.size - count or nil
    local text = BNR.T("%s: %d people noted as present."):format(BNR.BIG_LIST[1].name, count)
    if unsure > 0 or draft.missing then
        text = text .. " " .. BNR.T("%d to check."):format(unsure + (draft.missing or 0))
    end
    BNR:print(text)
    BNR:refreshAll()
end

-- the fight is over: the names again
local function settle(draft)
    if not draft.open then
        return
    end
    local group = readGroup()
    local late = BNR:now() - draft.time > TRY_FOR
    if not group.whole and not late then
        BNR:after(TRY_EVERY, function() settle(draft) end)
        return
    end
    draft.leader, draft.looter = draft.leader or group.leader, draft.looter or group.looter
    if group.whole and group.size == draft.size then
        draft.people = {} -- as many as at the kill: these are the ones
        for id, person in pairs(group.people) do
            put(draft, id, person)
        end
    else
        local known = next(draft.people) ~= nil
        for id, person in pairs(group.people) do
            put(draft, id, person, known and not draft.people[id])
        end
    end
    close(draft)
end

local function prune()
    local now = BNR:now()
    for id, draft in pairs(BNR.db.bigDrafts) do
        if type(draft) ~= "table" or not draft.people or math.max(draft.time or 0, draft.touched or 0) < now - KEEP_DRAFTS then
            BNR.db.bigDrafts[id] = nil
        end
    end
end

-- the boss is dead. test: from the Lab's command, whoever I am
function BNR:bigKill(key, test)
    if not self.db or not self:bigShown() then
        return
    end
    local me = self:me()
    if not test and not (self:amOfficer() or open(pcall(UnitIsGroupLeader, "player")) or me and self:leadsAnyRaid(me)) then
        return
    end
    prune()
    local now, drafts = self:now(), self.db.bigDrafts
    for id, old in pairs(drafts) do
        if test and old.test then
            drafts[id] = nil
        elseif not test and not old.test and not old.edit and not old.manual and old.key == key and math.abs(now - old.time) < SAME_KILL then
            return
        end
    end
    local group = readGroup()
    local size = group.size
    local before = roster
    if not group.whole and before and not before.changed and before.size == size then
        group = before
    end
    local draft = { id = key .. "-" .. now .. (test and "-test" or ""), key = key, time = now, week = self:lastWeeklyReset(),
                    leader = group.leader or before and before.leader, looter = group.looter or before and before.looter, by = me, size = size, people = {}, test = test or nil }
    drafts[draft.id] = draft
    if group.whole then
        for id, person in pairs(group.people) do
            put(draft, id, person)
        end
        close(draft)
        return draft
    end
    draft.open = true
    for id, person in pairs(before and before.people or {}) do
        put(draft, id, person, true)
    end
    self:after(TRY_EVERY, function() settle(draft) end)
    return draft
end

BNR:on("GROUP_ROSTER_UPDATE", remember)
BNR:on("ENCOUNTER_START", remember)
BNR:on("PLAYER_REGEN_ENABLED", remember)

-- by the fight's number; and the lair has one boss only: another number there is still Onyxia (1084 not seen in Forever yet)
local function killed(id)
    if not BNR.BIG_RAIDS or not open(pcall(IsInRaid)) then
        return
    end
    local key = FIGHT[id] or open(pcall(BNR.lootPlace, BNR))
    if key == "ONYXIA" then
        BNR:bigKill(key)
    end
end
BNR:on("ENCOUNTER_END", function(id, _, _, _, success)
    if success == 1 or success == true then
        killed(id)
    end
end)
BNR:on("BOSS_KILL", killed)

-- logged in or /reload: a draft still waiting for its names
BNR:on("PLAYER_ENTERING_WORLD", function()
    remember()
    if not BNR.BIG_RAIDS then
        return
    end
    BNR:after(5, function()
        prune()
        for _, draft in pairs(BNR.db.bigDrafts) do
            if draft.open and BNR:now() - draft.time > TRY_FOR then
                close(draft) -- (too late to read the group: what was known)
            elseif draft.open then
                settle(draft)
            end
        end
    end)
end)
