local _, BNR = ...

-- (user, 30 Dec: SPEC-TAB-DIEM-ONYXIA.md section 2) From the draft of a raid to a loaded raid: who came, what dropped, who
-- won it and how (Mainspec / Offspec / Solo). Only the guild master and officers. The window: UI_PointsLoad.lua.
-- What is filled in stays in the draft (db.bigDrafts), so it is still there after closing the window or the game.
--   draft.loot = { { key (of the row in Loot.lua; nil: added by hand), n, i, q, who = nameKey, kind, byHand = the winner was
--                    picked by hand, unhanded = still with the leader, gone = taken off the list } }
--   draft.manual: made here, no kill was noted (auto = its people come from the raid history, not touched yet)
--   draft.edit = the id of a loaded raid: a copy of it being changed; base = which version of it
--   draft.since: (by hand) when its day was picked: a raid loaded after that is somebody else's, not a day picked wrong
-- Loaded raids: db.bigRaids[key][id], as in Points.lua, and { by, at, rev }. To the guild: PointsSync.lua.

local WEEK, DAY = 7 * 86400, 86400
local BEFORE, AFTER = 6 * 3600, 6 * 3600 -- what dropped this close to the kill belongs to it (before: from trash)
local ROLES = { TANK = "HEALER", HEALER = "DAMAGER", DAMAGER = "TANK" }

local function drafts()
    if BNR.testMode then
        BNR.testBigDrafts = BNR.testBigDrafts or {}
        return BNR.testBigDrafts
    end
    return BNR.db and BNR.db.bigDrafts or {}
end

local function touch(draft)
    draft.touched, draft.auto = BNR:now(), nil
end

-- the weekly reset before a moment: one raid a week
function BNR:bigWeekOf(t)
    local last = self:lastWeeklyReset()
    return last + math.floor((t - last) / WEEK) * WEEK
end

-- the loaded raid of that lockout week, another one than `except`
local function raidOfWeek(key, t, except)
    local week = BNR:bigWeekOf(t)
    for _, raid in ipairs(BNR:bigRaids(key)) do
        if raid.id ~= except and BNR:bigWeekOf(raid.time) == week then
            return raid
        end
    end
end

-- the same, a raid that was taken off too
local function keptOfWeek(key, t)
    local week = BNR:bigWeekOf(t)
    for _, raid in pairs(BNR:bigStore(key)) do
        if BNR:bigWeekOf(raid.time) == week then
            return raid
        end
    end
end

-- the newest kill noted here and not loaded yet
function BNR:bigDraft(key)
    local best
    for _, draft in pairs(drafts()) do
        if draft.key == key and not draft.edit and not draft.manual and (not best or draft.time > best.time)
            and not raidOfWeek(key, draft.time) then
            best = draft
        end
    end
    return best
end

function BNR:bigMayLoad()
    return self:amOfficer() and true or false
end

function BNR:bigDraftKept(draft)
    return draft ~= nil and drafts()[draft.id] == draft
end

-- which week it is (or becomes, once loaded)
function BNR:bigDraftWeek(draft)
    local week = 1
    for _, raid in ipairs(self:bigRaids(draft.key)) do
        if raid.id ~= draft.edit and raid.time < draft.time and self:bigWeekOf(raid.time) ~= self:bigWeekOf(draft.time) then
            week = week + 1
        end
    end
    return week
end

---------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------
-- a raid of the history on that day: who came. Who left early: to check
local function fromHistory(draft)
    local best
    for _, entry in pairs(BNR.db.history or {}) do
        if type(entry) == "table" and entry.members and not entry.cancelledBy and BNR:raidInfo(entry.raid).key == draft.key
            and math.abs((entry.time or 0) - draft.time) < DAY / 2 then
            best = entry
        end
    end
    draft.people = {}
    if best then
        draft.leader = best.leader
        for id, member in pairs(best.members) do
            if member.attended and member.name then
                BNR.bigPut(draft, BNR:nameKey(member.name) or id, member, member.left ~= nil)
            end
        end
    end
end

function BNR:bigTick(draft, id)
    local person = draft.people[id]
    if person then
        -- a "to check": the first click says yes
        if person.unsure and person.here then
            person.unsure = nil
        else
            person.here, person.unsure = not person.here, nil
        end
        touch(draft)
    end
end

function BNR:bigTurnRole(draft, id)
    local person = draft.people[id]
    if person then
        person.role = ROLES[person.role or "DAMAGER"]
        touch(draft)
    end
end

-- one name, or several with commas between them. How many were added
function BNR:bigAddPeople(draft, text)
    local added = 0
    for part in (text or ""):gmatch("[^,;\n]+") do
        local name = self:normalizeName(part)
        local id = name and self:nameKey(name)
        if id then
            local person = draft.people[id]
            if person then
                person.here, person.unsure = true, nil
            else
                local member = self:guildMember(name)
                BNR.bigPut(draft, id, { name = member and member.name or name })
            end
            added = added + 1
        end
    end
    if added > 0 then
        touch(draft)
    end
    return added
end

-- names to offer: the guild and whoever has been in a raid here, not those ticked already
function BNR:bigPeopleFor(draft, text)
    local list, known = {}, {}
    local function add(id, name, class)
        local person = draft.people[id]
        if name and not known[id] and not (person and person.here) then
            known[id] = true
            list[#list + 1] = { key = id, name = name, class = class }
        end
    end
    for id, member in pairs(self.guild) do
        add(id, member.name, member.class)
    end
    for _, raid in ipairs(self:bigRaids(draft.key)) do
        for id, person in pairs(raid.people) do
            add(id, person.name, person.class)
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return self:bigSearch(list, text, 8)
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
-- The winner: whoever the leader (or the master looter) handed it to first. Brought back to the leader: that one doesn't
-- count, the next one does. Won by a roll of the game, or given straight to somebody: that one.
-- Results: who (nil: nobody known), still with the leader
function BNR.bigWinner(item, key, leader, looter)
    local chief = item.w and (BNR:sameName(item.w, leader) or BNR:sameName(item.w, looter))
    if item.w and (not chief or item.r or key:sub(1, 1) == "h") then
        return item.w, false
    end
    local holder = item.w or leader
    local winner
    for _, hop in ipairs(item.path or {}) do
        if BNR:sameName(hop.to, holder) then
            if winner and (not hop.from or BNR:sameName(hop.from, winner)) then
                winner = nil
            end
        elseif not winner and (not hop.from or BNR:sameName(hop.from, holder)) then
            winner = hop.to
        end
    end
    return winner or holder, winner == nil
end

-- (user, 1 Jan) Only what was seen on a corpse (m: a boss or trash) or in the game's own rolls (h). What only the chat
-- told (c) may be anything: on 31 Dec the blade of somebody's quest, purple, in the middle of the raid.
local function onlyChat(key)
    return key:sub(1, 1) == "c"
end

-- what dropped into the draft; a winner picked by hand stays, another winner than before: the kind is asked again
function BNR:bigFill(draft)
    if self.testMode or draft.edit then
        return
    end
    draft.loot = draft.loot or {}
    for index = #draft.loot, 1, -1 do
        if draft.loot[index].key and draft.loot[index].key:find("/c%d+/") then
            table.remove(draft.loot, index) -- (filled in before this rule; added by hand: stays)
        end
    end
    local have = {}
    for _, item in ipairs(draft.loot) do
        if item.key then
            have[item.key] = item
        end
    end
    local new = {}
    for id, group in pairs(self.db.loot or {}) do
        if group.raid == draft.key and math.abs((group.week or 0) - self:bigWeekOf(draft.time)) < DAY
            and (self:sameName(group.leader, draft.leader) or draft.people[self:nameKey(group.leader) or ""]) then
            for key, found in pairs(group.items) do
                if (found.q or 0) >= 4 and not onlyChat(key) and found.t >= draft.time - BEFORE and found.t <= draft.time + AFTER then
                    local at = id .. "/" .. key
                    local item = have[at]
                    if not item then
                        item = { key = at, i = found.i, q = found.q, t = found.t }
                        new[#new + 1] = item
                    end
                    item.n = item.n or BNR.getItemInfo(found.i)
                    if not item.byHand then
                        local winner, unhanded
                        if not found.p then
                            winner, unhanded = BNR.bigWinner(found, key, draft.leader, draft.looter)
                        end
                        local who = winner and self:nameKey(winner)
                        if who ~= item.who or (found.p and not item.kind) then
                            item.who, item.kind = who, found.p and "NONE" or nil
                        end
                        item.unhanded = unhanded and true or nil
                        if who and not draft.people[who] then
                            BNR.bigPut(draft, who, { name = winner }, true)
                        end
                    end
                end
            end
        end
    end
    table.sort(new, function(a, b)
        if a.t ~= b.t then
            return a.t < b.t
        end
        return a.key < b.key
    end)
    for _, item in ipairs(new) do
        draft.loot[#draft.loot + 1] = item
    end
end

function BNR:bigItems(draft)
    local list = {}
    for _, item in ipairs(draft.loot or {}) do
        if not item.gone then
            list[#list + 1] = item
        end
    end
    return list
end

-- items seen before that fit what was typed: { n, i, q }
function BNR:bigItemsFor(key, text)
    local list, known = {}, {}
    local function add(name, item, quality)
        if name and name ~= "" and (not known[name] or item and not known[name].i) then
            if known[name] then
                known[name].i, known[name].q = item, quality or known[name].q
            else
                known[name] = { name = name, n = name, i = item, q = quality or 4 }
                list[#list + 1] = known[name]
            end
        end
    end
    for _, raid in ipairs(self:bigRaids(key)) do
        for _, item in ipairs(raid.loot or {}) do
            add(item.n, item.i, item.q)
        end
    end
    for _, group in pairs(self.db.loot or {}) do
        for _, item in pairs(group.items or {}) do
            if (item.q or 0) >= 4 then
                add((BNR.getItemInfo(item.i)), item.i, item.q)
            end
        end
    end
    table.sort(list, function(a, b) return a.n < b.n end)
    return self:bigSearch(list, text, 8)
end

-- a link, or { n, i, q }, or only a name
function BNR:bigAddItem(draft, what)
    local item
    if type(what) == "table" then
        item = { n = what.n, i = what.i, q = what.q }
    else
        local text = strtrim(what or "")
        local id = BNR.itemOf(text)
        if id then
            item = { i = id, q = BNR.qualityOf(text, id), n = text:match("|h%[(.-)%]|h") or BNR.getItemInfo(id) }
        elseif text ~= "" then
            item = { n = BNR.cutBytes(text:gsub("|", ""), 60) }
        end
    end
    if not item then
        return nil
    end
    item.q, item.byHand = item.q or 4, true
    draft.loot = draft.loot or {}
    table.insert(draft.loot, item)
    touch(draft)
    return item
end

function BNR:bigDropItem(draft, item)
    item.gone = true
    if not item.key then
        for index, one in ipairs(draft.loot) do
            if one == item then
                table.remove(draft.loot, index)
                break
            end
        end
    end
    touch(draft)
end

-- id nil: nobody took it
function BNR:bigSetWinner(draft, item, id)
    item.byHand, item.unhanded = true, nil
    if id then
        item.who = id
        if item.kind == "NONE" then
            item.kind = nil
        end
    else
        item.who, item.kind = nil, "NONE"
    end
    touch(draft)
end

function BNR:bigSetKind(draft, item, kind)
    item.kind = item.kind ~= kind and kind or nil
    touch(draft)
end

---------------------------------------------------------------------------
-- Opening, checking, loading
---------------------------------------------------------------------------
-- the draft to work on: of a loaded week a copy; of the coming one what was noted, else one to fill in by hand
function BNR:bigOpenDraft(key, week)
    if not self:bigMayLoad() then
        return nil
    end
    local raid = self:bigRaids(key)[week]
    if raid then
        local id = raid.id .. "-edit"
        local copy = drafts()[id]
        if not copy or copy.base ~= BNR.bigStamp(raid) then
            copy = { id = id, key = key, edit = raid.id, base = BNR.bigStamp(raid), time = raid.time, leader = raid.leader, people = {}, loot = {} }
            for who, person in pairs(raid.people) do
                copy.people[who] = { name = person.name, class = person.class, role = person.role, here = person.here }
            end
            for index, item in ipairs(raid.loot or {}) do
                copy.loot[index] = { n = item.n, i = item.i, q = item.q, who = item.who, kind = item.kind, byHand = true }
            end
            drafts()[id] = copy
        end
        return copy
    end
    local draft = self:bigDraft(key)
    if draft then
        self:bigFill(draft)
        return draft
    end
    local id = key .. "-hand"
    draft = drafts()[id]
    if not draft or raidOfWeek(key, draft.time) then
        -- the newest raid of the history, if it is newer than all that is loaded (older ones: with the days' arrows); else today
        local raids = self:bigRaids(key)
        local newest = #raids > 0 and raids[#raids].time or 0
        local time
        for _, entry in pairs(not self.testMode and self.db.history or {}) do
            if type(entry) == "table" and entry.members and not entry.cancelledBy and self:raidInfo(entry.raid).key == key
                and (entry.time or 0) <= self:now() and (entry.time or 0) > newest and not raidOfWeek(key, entry.time or 0) and (not time or entry.time > time) then
                time = entry.time
            end
        end
        if not time then
            time = self:makeTime(0, 21, 0)
            time = time > self:now() and time - DAY or time
        end
        draft = { id = id, key = key, manual = true, auto = true, since = self:now(), time = time, leader = self:me(), people = {}, loot = {} }
        fromHistory(draft)
        drafts()[id] = draft
    end
    self:bigFill(draft)
    return draft
end

-- by hand only: another day; people nobody touched yet come from that day's raid
function BNR:bigMoveDay(draft, days)
    local time = draft.time + days * DAY
    if not draft.manual or time > self:now() then
        return false
    end
    draft.time, draft.since = time, self:now()
    if draft.auto then
        fromHistory(draft)
        draft.loot = {}
        self:bigFill(draft)
    end
    return true
end

function BNR:bigForget(draft)
    if draft.edit or draft.manual then
        drafts()[draft.id] = nil
    end
end

-- another version of this week, loaded by somebody else since this draft was opened (nil: none)
function BNR:bigClash(draft)
    if draft.edit then
        local raid = self:bigStore(draft.key)[draft.edit] or raidOfWeek(draft.key, draft.time)
        return raid and BNR.bigStamp(raid) ~= draft.base and raid or nil
    end
    local raid = raidOfWeek(draft.key, draft.time)
    return raid and (not draft.manual or (raid.at or 0) >= (draft.since or 0)) and raid or nil
end

-- clash: the version of somebody else it would take the place of
-- { people, unsure, items, open, waiting = { names of items nobody got yet }, up = { names going to +1 }, why = text }
function BNR:bigCheck(draft)
    local state = { people = 0, unsure = 0, items = 0, open = 0, waiting = {}, up = {} }
    for _, person in pairs(draft.people) do
        if person.here then
            state.people = state.people + 1
            state.unsure = state.unsure + (person.unsure and 1 or 0)
        end
    end
    local seen = {}
    for _, item in ipairs(self:bigItems(draft)) do
        state.items = state.items + 1
        if not item.kind or (item.kind ~= "NONE" and not item.who) then
            state.open = state.open + 1
        end
        if item.unhanded and item.kind ~= "MS" and item.kind ~= "OS" and item.kind ~= "SOLO" and item.kind ~= "NONE" then
            state.waiting[#state.waiting + 1] = item.n or "?"
        end
        if item.kind == "MS" and item.who and not seen[item.who] then
            seen[item.who] = true
            local person = draft.people[item.who]
            state.up[#state.up + 1] = person and BNR:colorName(person.name, person.class) or item.who
        end
    end
    if draft.open then
        state.why = BNR.T("The names are still being read: wait until the fight is over.")
    elseif state.people == 0 then
        state.why = BNR.T("Nobody is ticked yet.")
    elseif state.open > 0 then
        state.why = BNR.T("Items not finished: %d. Pick who won and Mainspec, Offspec or Solo."):format(state.open)
    elseif not self:bigReady() then
        state.why = BNR.T("Getting the guild's newest data: a moment.")
    end
    state.clash = self:bigClash(draft)
    if not state.why and not state.clash and raidOfWeek(draft.key, draft.time, draft.edit) then
        state.why = BNR.T("This lockout week has a loaded raid already: edit that one.")
    end
    return state
end

-- asked "load it?" with this on the screen: a version that comes in between isn't overwritten unseen
function BNR:bigAgree(draft)
    local clash = self:bigClash(draft)
    draft.agreed = clash and BNR.bigStamp(clash) or nil
end

function BNR:bigAgreed(draft)
    local clash = self:bigClash(draft)
    return not clash or draft.agreed == BNR.bigStamp(clash)
end

-- into the board, and to the guild. The week it became, or nil
function BNR:bigLoad(draft)
    if not self:bigMayLoad() or not self:bigDraftKept(draft) or self:bigCheck(draft).why or not self:bigAgreed(draft) then
        return nil
    end
    local clash = self:bigClash(draft)
    local store = self:bigStore(draft.key, true)
    local old = clash or store[draft.edit or ""] or keptOfWeek(draft.key, draft.time)
    local id = old and old.id or draft.key .. "-" .. self:bigWeekOf(draft.time)
    local raid = { id = id, time = draft.time, leader = draft.leader, by = self:me(), at = math.max(self:now(), (old and old.at or 0) + 1), rev = (old and old.rev or 0) + 1,
                   people = {}, loot = {} }
    for who, person in pairs(draft.people) do
        if person.here then
            raid.people[who] = { name = person.name, class = person.class, role = person.role, here = true }
        end
    end
    for index, item in ipairs(self:bigItems(draft)) do
        raid.loot[index] = { n = item.n or BNR.getItemInfo(item.i or "") or "?", i = item.i, q = item.q, who = item.who, kind = item.kind }
        -- (won something without being ticked: still somebody of the board)
        local person = item.who and not raid.people[item.who] and draft.people[item.who]
        if person then
            raid.people[item.who] = { name = person.name, class = person.class, role = person.role }
        end
    end
    self:bigNote(raid, old)
    store[id] = raid
    drafts()[draft.id] = nil
    self:bigTell(draft.key, raid)
    for week, one in ipairs(self:bigRaids(draft.key)) do
        if one == raid then
            return week
        end
    end
end

-- A week loaded by mistake: off the board, for everybody. What was in it stays here to load again (the day can be changed),
-- unless something else is being filled in by hand.
function BNR:bigRemove(draft)
    local store = self:bigStore(draft.key, true)
    local old = draft.edit and store[draft.edit]
    if not self:bigMayLoad() or not self:bigDraftKept(draft) or not old or old.gone or self:bigClash(draft) or not self:bigReady() then
        return false
    end
    local raid = { id = old.id, time = old.time, leader = old.leader, by = self:me(), at = math.max(self:now(), (old.at or 0) + 1), rev = (old.rev or 0) + 1,
                   people = {}, loot = {}, gone = true }
    self:bigNote(raid, old)
    store[old.id] = raid
    drafts()[draft.id] = nil
    local id = draft.key .. "-hand"
    local hand = drafts()[id]
    if not hand or hand.auto or raidOfWeek(draft.key, hand.time) then
        local again = { id = id, key = draft.key, manual = true, since = self:now(), time = old.time, leader = old.leader, people = {}, loot = {} }
        for who, person in pairs(old.people) do
            again.people[who] = { name = person.name, class = person.class, role = person.role, here = person.here }
        end
        for index, item in ipairs(old.loot or {}) do
            again.loot[index] = { n = item.n, i = item.i, q = item.q, who = item.who, kind = item.kind, byHand = true }
        end
        drafts()[id] = again
    end
    self:bigTell(draft.key, raid)
    return true
end

---------------------------------------------------------------------------
-- (user, 30 Dec) A raid as plain text, to copy from here and paste somewhere else (or written outside the game):
--   BNR;ONYXIA;27/12/2026 20:00;Leader Name          (the day also as the game's number of seconds)
--   P;Name;WARRIOR;TANK                              who came (class and role may be left out)
--   I;Item name;Winner Name;MS;item:18422;4          MS / OS / SOLO, or NONE; the item's number and quality may be left out
---------------------------------------------------------------------------
local KIND_WORDS = { MS = "MS", MAINSPEC = "MS", OS = "OS", OFFSPEC = "OS", SOLO = "SOLO", NONE = "NONE" }
local ROLE_WORDS = { TANK = "TANK", HEALER = "HEALER", HEAL = "HEALER", DAMAGER = "DAMAGER", DPS = "DAMAGER" }

local function plain(text)
    return (tostring(text or ""):gsub("[%c|]", " "):gsub(";", ","))
end

function BNR:bigExport(draft)
    local lines, names = { ("BNR;%s;%d;%s"):format(draft.key, draft.time, plain(draft.leader)) }, {}
    for _, person in pairs(draft.people) do
        if person.here then
            names[#names + 1] = ("P;%s;%s;%s"):format(plain(person.name), person.class or "", person.role or "")
        end
    end
    table.sort(names)
    for _, line in ipairs(names) do
        lines[#lines + 1] = line
    end
    for _, item in ipairs(self:bigItems(draft)) do
        local person = item.who and draft.people[item.who]
        lines[#lines + 1] = ("I;%s;%s;%s;%s;%d"):format(plain(item.n), plain(person and person.name), item.kind or "", plain(item.i), item.q or 4)
    end
    return table.concat(lines, "\n")
end

local function readDay(text)
    if tonumber(text) then
        return tonumber(text)
    end
    local day, month, year, rest = (text or ""):match("^%s*(%d+)/(%d+)/(%d%d%d%d)(.*)$")
    if not day then
        return nil
    end
    local hour, minute = rest:match("(%d+):(%d+)")
    return time({ year = tonumber(year), month = tonumber(month), day = tonumber(day), hour = tonumber(hour) or 20, min = tonumber(minute) or 0, sec = 0 })
        + BNR:clockShift()
end

-- { key, time, leader, people, loot }, or nil and what is wrong
function BNR:bigReadText(text)
    local data, number = nil, 0
    for raw in ((text or ""):gsub("\r", "\n") .. "\n"):gmatch("([^\n]*)\n") do
        local line = strtrim((raw:gsub("|", "")))
        if line ~= "" then
            number = number + 1
            local field = { strsplit(";", line) }
            for index = 1, #field do
                field[index] = strtrim(field[index])
            end
            local kind = field[1]:upper()
            if not data then
                local at = kind == "BNR" and readDay(field[3])
                local key = (field[2] or ""):upper()
                local found
                for _, big in ipairs(self.BIG_LIST) do
                    found = found or big.key == key
                end
                if not at or not found then
                    return nil, BNR.T("This isn't raid data: the first line must be like %s"):format("BNR;ONYXIA;27/12/2026 20:00;Leader")
                elseif at > self:now() then
                    return nil, BNR.T("The day is in the future.")
                end
                data = { key = key, time = at, leader = self:normalizeName(field[4] or ""), people = {}, loot = {} }
            elseif kind == "P" and self:nameKey(field[2] or "") then
                local name = self:normalizeName(field[2])
                local member = self:guildMember(name)
                BNR.bigPut(data, self:nameKey(name), { name = member and member.name or name, class = (field[3] or ""):upper():match("^%u+$"),
                    role = ROLE_WORDS[(field[4] or ""):upper()] })
            elseif kind == "I" and (field[2] or "") ~= "" then
                local loot = KIND_WORDS[(field[4] or ""):upper()]
                local item = (field[5] or ""):match("^item:[%d:%-]+$")
                table.insert(data.loot, { n = BNR.cutBytes(field[2], 60), i = item, q = math.min(5, math.max(0, tonumber(field[6]) or 4)), kind = loot,
                    winner = loot ~= "NONE" and self:normalizeName(field[3] or "") or nil, byHand = true })
            else
                return nil, BNR.T("Line %d isn't understood: %s"):format(number, BNR.cutBytes(line, 60))
            end
        end
    end
    if not data then
        return nil, BNR.T("Nothing pasted yet.")
    end
    for _, item in ipairs(data.loot) do
        if item.winner then
            item.who = self:nameKey(item.winner)
            if not data.people[item.who] then -- (won something: to check)
                BNR.bigPut(data, item.who, { name = item.winner }, true)
            end
            item.winner = nil
        end
    end
    return data
end

-- Pasted text into the window: a loaded week is edited, a kill noted here that week gets the people and items, else by hand.
-- Nothing is loaded yet. The draft it is in now, or nil and what is wrong
function BNR:bigPaste(text)
    if not self:bigMayLoad() then
        return nil
    end
    local data, why = self:bigReadText(text)
    if not data then
        return nil, why
    end
    local key = data.key
    local draft
    local raid = raidOfWeek(key, data.time)
    if raid then
        for week, one in ipairs(self:bigRaids(key)) do
            if one == raid then
                draft = self:bigOpenDraft(key, week)
            end
        end
    else
        draft = self:bigDraft(key)
        if not draft or draft.open or self:bigWeekOf(draft.time) ~= self:bigWeekOf(data.time) then
            draft = { id = key .. "-hand", key = key, manual = true, time = data.time }
            drafts()[draft.id] = draft
        end
    end
    draft.leader = data.leader or draft.leader
    draft.people, draft.missing = data.people, nil
    -- (what this computer noted itself stays known, or it would come back)
    local loot = {}
    for _, item in ipairs(draft.loot or {}) do
        if item.key then
            item.gone = true
            loot[#loot + 1] = item
        end
    end
    for _, item in ipairs(data.loot) do
        loot[#loot + 1] = item
    end
    draft.loot = loot
    touch(draft)
    draft.since = self:now()
    return draft
end
