local _, BNR = ...

-- Talents of both specs (dual spec), seen in the gear window.
-- Forever keeps the three Classic trees side by side in one modern talent tree (C_Traits). Every addon reads
-- its own player's talents (the game only shows the spec in use, so each spec is kept from the last time it
-- was active), splits them into the three trees by their position, and sends them to the guild like the gear.
--   talents[nameKey] = { [1] = spec, [2] = spec, active = 1 or 2 }
--   spec = { t, class, nodes = { { spell, rank, max, tree, row, col }, ... }, points = { a, b, c } }
--   Saved as packed = "spell.rank.max.tree.row.col,..." instead of nodes (7x smaller to load); BNR:specNodes(spec)
--   unpacks it the first time it is needed. Always read the nodes through BNR:specNodes.
--
--   TL0 name t slot active class count        "these are <name>'s talents of spec <slot> as of t" (count nodes follow)
--   TL  name t slot nodes                     "spell.rank.max.tree.row.col,..." (several messages)
--   TREQ name                                  "who has this member's talents?" (they answer, or someone who has them)

local Talents = {}
BNR.Talents = Talents

-- The trees from left to right (Forever doesn't name them)
BNR.TREE_NAMES = {
    WARRIOR = { "Arms", "Fury", "Protection" },
    PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
    ROGUE = { "Assassination", "Combat", "Subtlety" },
    PRIEST = { "Discipline", "Holy", "Shadow" },
    SHAMAN = { "Elemental", "Enhancement", "Restoration" },
    MAGE = { "Arcane", "Fire", "Frost" },
    WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID = { "Balance", "Feral Combat", "Restoration" },
}

-- Each tree's icon (the Classic talent tab icons, all in the game)
local ICON = "Interface\\Icons\\"
BNR.SPEC_ICONS = {
    WARRIOR = { Arms = "Ability_Rogue_Eviscerate", Fury = "Ability_Warrior_InnerRage", Protection = "INV_Shield_06" },
    PALADIN = { Holy = "Spell_Holy_HolyBolt", Protection = "Spell_Holy_DevotionAura", Retribution = "Spell_Holy_AuraOfLight" },
    HUNTER = { ["Beast Mastery"] = "Ability_Hunter_BeastTaming", Marksmanship = "Ability_Marksmanship", Survival = "Ability_Hunter_SwiftStrike" },
    ROGUE = { Assassination = "Ability_Rogue_Eviscerate", Combat = "Ability_BackStab", Subtlety = "Ability_Stealth" },
    PRIEST = { Discipline = "Spell_Holy_WordFortitude", Holy = "Spell_Holy_GuardianSpirit", Shadow = "Spell_Shadow_ShadowWordPain" },
    SHAMAN = { Elemental = "Spell_Nature_Lightning", Enhancement = "Spell_Nature_LightningShield", Restoration = "Spell_Nature_MagicImmunity" },
    MAGE = { Arcane = "Spell_Holy_MagicalSentry", Fire = "Spell_Fire_FireBolt02", Frost = "Spell_Frost_FrostBolt02" },
    WARLOCK = { Affliction = "Spell_Shadow_DeathCoil", Demonology = "Spell_Shadow_Metamorphosis", Destruction = "Spell_Shadow_RainOfFire" },
    DRUID = { Balance = "Spell_Nature_StarFall", ["Feral Combat"] = "Ability_Racial_BearForm", Restoration = "Spell_Nature_HealingTouch" },
}

function BNR:specIcon(class, spec, role)
    if class == "DRUID" and spec == "Feral Combat" and role == "DAMAGER" then
        return ICON .. "Ability_Druid_CatForm" -- Feral as DPS: the cat (as tank: the bear)
    end
    local name = self.SPEC_ICONS[class or ""] and self.SPEC_ICONS[class or ""][spec or ""]
    return name and (ICON .. name) or nil
end

-- What a class can sign up as: a spec with its role, one per talent tree; a druid's Feral Combat twice
-- (cat: DPS, bear: tank). { role = "HEALER", spec = "Holy" } ...
function BNR:specOptions(class)
    local trees = self.TREE_NAMES[class or ""]
    if not trees then
        return { { role = "DAMAGER" } }
    end
    local list = {}
    for tree, spec in ipairs(trees) do
        if class == "DRUID" and tree == 2 then
            table.insert(list, { role = "DAMAGER", spec = spec })
            table.insert(list, { role = "TANK", spec = spec })
        else
            table.insert(list, { role = self:treeRole(class, tree), spec = spec })
        end
    end
    return list
end

-- a spec of the class that plays that role ("Destruction" as DPS for a warlock: yes; "Holy" as DPS: no)
function BNR:specFits(class, spec, role)
    if not spec or not role then
        return false
    end
    for _, option in ipairs(self:specOptions(class)) do
        if option.spec == spec and option.role == role then
            return true
        end
    end
    return false
end

-- "DPS (Feral Combat)"
function BNR:specOptionText(option)
    local role = BNR.T(self.ROLE_NAMES[option and option.role or "DAMAGER"] or "DPS")
    return option and option.spec and ("%s (%s)"):format(role, BNR.T(option.spec)) or role
end

-- the role a tree plays ("Protection" of a paladin: TANK)
function BNR:treeRole(class, tree)
    local roles = self.TAB_ROLES and self.TAB_ROLES[class or ""]
    return roles and roles[tree] or "DAMAGER"
end

-- which of my two specs plays this role: its main tree ("Holy"), or nil when none does
-- (the spec in use first; none known: nil, the list shows the role's icon)
function BNR:specForRole(role)
    local key = self:nameKey(self:me() or "")
    local data = key and self:talentStore()[key]
    if not data or not role then
        return nil
    end
    local _, class = UnitClass("player")
    local order = { data.active or 1, (data.active or 1) == 1 and 2 or 1 }
    for _, slot in ipairs(order) do
        local spec = data[slot]
        if spec and spec.points then
            local best, bestPoints = nil, 0
            for tree = 1, 3 do
                if (spec.points[tree] or 0) > bestPoints then
                    best, bestPoints = tree, spec.points[tree]
                end
            end
            if best and self:treeRole(class, best) == role then
                return self.TREE_NAMES[class or ""] and self.TREE_NAMES[class][best] or nil
            end
        end
    end
    return nil
end

-- both specs known? (else the sign-up asks to switch to the other one once)
function BNR:haveBothSpecs()
    local key = self:nameKey(self:me() or "")
    local data = key and self:talentStore()[key]
    return data and data[1] and #self:specNodes(data[1]) > 0 and data[2] and #self:specNodes(data[2]) > 0 or false
end

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function call(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn, ...)
    if ok and not secret(value) then
        return value
    end
end

local function num(value)
    return (type(value) == "number" and not secret(value)) and value or 0
end

function BNR:talentStore()
    if self.testMode then
        return self.testTalents or {}
    end
    self.db.talents = self.db.talents or {}
    return self.db.talents
end

---------------------------------------------------------------------------
-- Which spec is in use (1 or 2)
---------------------------------------------------------------------------
function Talents.activeSlot()
    local group = call(GetActiveTalentGroup)
    if type(group) == "number" and group >= 1 and group <= 2 then
        return group, "GetActiveTalentGroup"
    end
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        group = call(C_SpecializationInfo.GetActiveSpecGroup)
        if type(group) == "number" and group >= 1 and group <= 2 then
            return group, "C_SpecializationInfo.GetActiveSpecGroup"
        end
    end
    group = call(GetActiveSpecGroup)
    if type(group) == "number" and group >= 1 and group <= 2 then
        return group, "GetActiveSpecGroup"
    end
    -- otherwise: by the talent setup in use, in the order we first saw them
    local configID = C_ClassTalents and call(C_ClassTalents.GetActiveConfigID)
    if not configID then
        return 1, "default"
    end
    local me = BNR:nameKey(BNR:me()) or "?"
    BNR.db.talentConfigs = BNR.db.talentConfigs or {}
    local known = BNR.db.talentConfigs[me] or {}
    BNR.db.talentConfigs[me] = known
    if not known[configID] then
        local used = 0
        for _ in pairs(known) do
            used = used + 1
        end
        known[configID] = math.min(used + 1, 2)
    end
    return known[configID], "configID " .. tostring(configID)
end

---------------------------------------------------------------------------
-- Reading my talents
---------------------------------------------------------------------------
local function readNode(configID, nodeID)
    local info = call(C_Traits.GetNodeInfo, configID, nodeID)
    if type(info) ~= "table" then
        return nil
    end
    if info.isVisible == false then
        return nil
    end
    local x, y, max = info.posX, info.posY, num(info.maxRanks)
    if type(x) ~= "number" or type(y) ~= "number" or secret(x) or secret(y) or max <= 0 then
        return nil
    end
    local entryID = type(info.activeEntry) == "table" and info.activeEntry.entryID
    if not entryID and type(info.entryIDs) == "table" then
        entryID = info.entryIDs[1]
    end
    if not entryID or secret(entryID) then
        return nil
    end
    local entry = call(C_Traits.GetEntryInfo, configID, entryID)
    local definition = type(entry) == "table" and entry.definitionID and call(C_Traits.GetDefinitionInfo, entry.definitionID)
    local spell = type(definition) == "table" and definition.spellID
    if type(spell) ~= "number" or secret(spell) then
        return nil
    end
    return { x = x, y = y, max = max, spell = spell, purchased = num(info.ranksPurchased),
        active = math.max(num(info.activeRank), num(info.currentRank)) }
end

-- centers of groups of close values (a column, a row)
local function groups(values, gap)
    table.sort(values)
    local list = {}
    for _, value in ipairs(values) do
        local last = list[#list]
        if last and value - last.last <= gap then
            last.sum, last.count, last.last = last.sum + value, last.count + 1, value
        else
            table.insert(list, { sum = value, count = 1, last = value })
        end
    end
    local centers = {}
    for index, group in ipairs(list) do
        centers[index] = group.sum / group.count
    end
    return centers
end

local function nearest(centers, value)
    local best, bestDiff = 1, math.huge
    for index, center in ipairs(centers) do
        local diff = math.abs(center - value)
        if diff < bestDiff then
            best, bestDiff = index, diff
        end
    end
    return best
end

-- usual distance between neighbours (the grid step)
local function step(values)
    local sorted = {}
    for _, value in ipairs(values) do
        table.insert(sorted, value)
    end
    table.sort(sorted)
    -- small shifts between talents of the same row / column are not steps
    local least = math.max(1, ((sorted[#sorted] or 0) - (sorted[1] or 0)) * 0.03)
    local diffs = {}
    for index = 2, #sorted do
        local diff = sorted[index] - sorted[index - 1]
        if diff > least then
            table.insert(diffs, diff)
        end
    end
    if #diffs == 0 then
        return 100
    end
    table.sort(diffs)
    return diffs[math.ceil(#diffs / 2)]
end

-- the talents in three trees, each in rows and columns (Classic layout)
function Talents.layout(nodes)
    -- hidden helper talents far away from the trees would spoil the grid: drop them
    local function range(field)
        local values = {}
        for _, node in ipairs(nodes) do
            table.insert(values, node[field])
        end
        table.sort(values)
        local q1 = values[math.max(1, math.ceil(#values * 0.25))]
        local q3 = values[math.max(1, math.ceil(#values * 0.75))]
        local middle = values[math.max(1, math.ceil(#values * 0.5))]
        local spread = math.max(q3 - q1, 1)
        return middle - spread * 3, middle + spread * 3
    end
    if #nodes == 0 then
        return {}
    end
    local x0, x1 = range("x")
    local y0, y1 = range("y")
    local kept = {}
    for _, node in ipairs(nodes) do
        if node.x >= x0 and node.x <= x1 and node.y >= y0 and node.y <= y1 then
            table.insert(kept, node)
        end
    end
    local xs, ys = {}, {}
    for _, node in ipairs(kept) do
        table.insert(xs, node.x)
        table.insert(ys, node.y)
    end
    local columns = groups(xs, step(xs) * 0.4)
    local rows = groups(ys, step(ys) * 0.4)
    -- the trees: split the columns at the two widest gaps
    local cuts = {}
    if #columns >= 3 then
        local gaps = {}
        for index = 1, #columns - 1 do
            table.insert(gaps, { index = index, size = columns[index + 1] - columns[index] })
        end
        table.sort(gaps, function(a, b) return a.size > b.size end)
        cuts = { gaps[1].index, gaps[2].index }
        table.sort(cuts)
    end
    local function treeOf(column)
        if #cuts < 2 then
            return 1
        end
        return column <= cuts[1] and 1 or column <= cuts[2] and 2 or 3
    end
    local firstColumn = { 1, (cuts[1] or 0) + 1, (cuts[2] or 0) + 1 }
    local rank = 0
    for _, node in ipairs(kept) do
        rank = rank + node.purchased
    end
    local result = {}
    for _, node in ipairs(kept) do
        local column = nearest(columns, node.x)
        local tree = treeOf(column)
        table.insert(result, {
            spell = node.spell, max = node.max,
            rank = math.min(node.max, rank > 0 and node.purchased or node.active),
            tree = tree, row = nearest(rows, node.y) - 1, col = column - firstColumn[tree],
        })
    end
    table.sort(result, function(a, b)
        if a.tree ~= b.tree then return a.tree < b.tree end
        if a.row ~= b.row then return a.row < b.row end
        return a.col < b.col
    end)
    return result
end

function Talents.points(nodes)
    local points = { 0, 0, 0 }
    for _, node in ipairs(nodes) do
        points[node.tree] = (points[node.tree] or 0) + node.rank
    end
    return points
end

-- my talents of the spec in use, or nil when the game can't tell (yet)
function Talents.readMine()
    if not (C_ClassTalents and C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes) then
        return nil, "no talent API"
    end
    local configID = call(C_ClassTalents.GetActiveConfigID)
    if not configID then
        return nil, "no talent setup"
    end
    local config = call(C_Traits.GetConfigInfo, configID)
    local treeIDs = type(config) == "table" and config.treeIDs
    if type(treeIDs) ~= "table" or not treeIDs[1] then
        return nil, "no tree"
    end
    local nodes = {}
    for _, treeID in ipairs(treeIDs) do
        local ids = call(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(type(ids) == "table" and ids or {}) do
            local node = readNode(configID, nodeID)
            if node then
                table.insert(nodes, node)
            end
        end
    end
    if #nodes == 0 then
        return nil, "no talents read"
    end
    return Talents.layout(nodes), configID
end

local function pack(nodes)
    local parts = {}
    for _, node in ipairs(nodes) do
        table.insert(parts, table.concat({ node.spell, node.rank, node.max, node.tree, node.row, node.col }, "."))
    end
    return parts
end

local function unpackInto(text, nodes)
    local seen = {}
    for _, node in ipairs(nodes) do
        seen[node.tree .. ":" .. node.row .. ":" .. node.col .. ":" .. node.spell] = true
    end
    for part in (text or ""):gmatch("[^,]+") do
        local spell, rank, max, tree, row, col = part:match("^(%d+)%.(%d+)%.(%d+)%.(%d)%.(%d+)%.(%d+)$")
        local id = spell and (tree .. ":" .. row .. ":" .. col .. ":" .. spell)
        if id and not seen[id] then -- the same part twice (two members answered at once): once
            seen[id] = true
            table.insert(nodes, { spell = tonumber(spell), rank = tonumber(rank), max = tonumber(max),
                tree = tonumber(tree), row = tonumber(row), col = tonumber(col) })
        end
    end
end

-- a spec's talent list (unpacked from the saved text the first time)
function BNR:specNodes(spec)
    if type(spec) ~= "table" then
        return {}
    end
    if type(spec.nodes) ~= "table" then
        spec.nodes = {}
        if type(spec.packed) == "string" and spec.packed ~= "" then
            unpackInto(spec.packed, spec.nodes)
        end
        spec.packed = nil
    end
    return spec.nodes
end

-- Logging out (or /reload): the talent lists are saved as short text. (A list of tables is ~110 bytes a talent
-- in the saved file; the text ~15.)
BNR:on("PLAYER_LOGOUT", function()
    local store = BNR.db and BNR.db.talents
    if type(store) ~= "table" then
        return
    end
    for _, data in pairs(store) do
        if type(data) == "table" then
            for slot = 1, 2 do
                local spec = data[slot]
                if type(spec) == "table" and type(spec.nodes) == "table" then
                    spec.packed = table.concat(pack(spec.nodes), ",")
                    spec.nodes, spec.signature = nil, nil
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Keeping mine, and sending it
---------------------------------------------------------------------------
function BNR:checkMyTalents(force)
    if self.testMode or not self.db or not self:me() then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        self.talentsAfterCombat = true
        return
    end
    local nodes = Talents.readMine()
    if not nodes then
        return
    end
    local slot = Talents.activeSlot()
    local _, class = UnitClass("player")
    local key = self:nameKey(self:me())
    local store = self:talentStore()
    local mine = store[key] or {}
    store[key] = mine
    mine.own = true -- one of my characters: never cleaned away (see BNR:pruneCache)
    local signature = table.concat(pack(nodes), ",")
    local old = mine[slot]
    local changed = not old or (old.signature or old.packed) ~= signature or mine.active ~= slot
    if changed then
        mine[slot] = { t = self:now(), class = class, nodes = nodes, points = Talents.points(nodes), signature = signature }
        mine.active = slot
        self:refreshAll()
        -- my sign-ups show the spec of each role I picked ("Holy" for Healer): bring them up to date
        -- (once caught up with the guild)
        self:refreshMySignups()
    end
    if changed or force then
        self:sendTalents(self:me())
    end
end

-- sends what we have of someone (both specs)
function BNR:sendTalents(name)
    local key = self:nameKey(name)
    local data = key and self:talentStore()[key]
    if not data then
        return
    end
    for slot = 1, 2 do
        local spec = data[slot]
        local nodes = spec and self:specNodes(spec)
        if nodes and #nodes > 0 then
            local parts = pack(nodes)
            self:send("TL0", name, spec.t, slot, data.active == slot and 1 or 0, spec.class or "", #parts)
            local chunk, length = {}, 0
            for _, part in ipairs(parts) do
                if length + #part > 200 and #chunk > 0 then
                    self:send("TL", name, spec.t, slot, table.concat(chunk, ","))
                    chunk, length = {}, 0
                end
                table.insert(chunk, part)
                length = length + #part + 1
            end
            if #chunk > 0 then
                self:send("TL", name, spec.t, slot, table.concat(chunk, ","))
            end
        end
    end
end

BNR.comm.TL0 = function(sender, name, t, slot, active, class, count)
    name = BNR:normalizeName(name)
    local key = BNR:nameKey(name)
    t, slot = tonumber(t) or 0, tonumber(slot)
    if not key or (slot ~= 1 and slot ~= 2) or BNR:sameName(name, BNR:me()) then
        return
    end
    local store = BNR:talentStore()
    local data = store[key] or {}
    store[key] = data
    local old = data[slot]
    if old and (old.t or 0) > t then
        return -- we have a newer one
    end
    if not old or old.t ~= t then
        data[slot] = { t = t, class = class ~= "" and class or nil, nodes = {}, count = tonumber(count) or 0 }
    end
    -- "in use" goes with the newest spec we heard of
    if active == "1" and (not data.activeT or t >= data.activeT) then
        data.active, data.activeT = slot, t
    end
    BNR:cancelPending("TL" .. key)
end

BNR.comm.TL = function(sender, name, t, slot, nodes)
    name = BNR:normalizeName(name)
    local key = BNR:nameKey(name)
    t, slot = tonumber(t) or 0, tonumber(slot)
    local data = key and BNR:talentStore()[key]
    local spec = data and data[slot]
    if not spec or spec.t ~= t or BNR:sameName(name, BNR:me()) then
        return
    end
    local have = BNR:specNodes(spec)
    if #have >= (spec.count or 0) and (spec.count or 0) > 0 then
        return -- already complete (someone else sent the same)
    end
    unpackInto(nodes, have)
    spec.points = Talents.points(have)
    BNR:refreshAll()
end

BNR.comm.TREQ = function(sender, name)
    local key = BNR:nameKey(name)
    if not key then
        return
    end
    local mine = BNR:sameName(name, BNR:me())
    if not mine and not BNR:talentStore()[key] then
        return
    end
    -- the player answers for themselves right away, others only if nobody else did
    BNR:schedule("TL" .. key, mine and 0.2 or (1.5 + math.random() * 3), function()
        if mine then
            BNR:checkMyTalents(false)
            BNR:sendTalents(name)
        else
            BNR:answering(function()
                BNR:sendTalents(name)
            end)
        end
    end)
end

---------------------------------------------------------------------------
-- When to read: after logging in, when talents change, when the spec changes
---------------------------------------------------------------------------
local function soon()
    if BNR.talentTimer then
        BNR.talentTimer:Cancel()
    end
    BNR.talentTimer = BNR:after(3, function()
        BNR.talentTimer = nil
        BNR:checkMyTalents(false)
    end)
end

for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "CHARACTER_POINTS_CHANGED", "SPELLS_CHANGED" }) do
    BNR:on(event, soon)
end

BNR:on("PLAYER_REGEN_ENABLED", function()
    if BNR.talentsAfterCombat then
        BNR.talentsAfterCombat = nil
        soon()
    end
end)

BNR:whenLoaded(function()
    BNR:after(10, function()
        BNR:checkMyTalents(false)
    end)
end)

-- the tree with the most points: "Affliction" (for the sign-up's spec)
function BNR:mainTree(points, class)
    local names = self.TREE_NAMES[class or ""]
    if not names or not points then
        return nil
    end
    local best, bestPoints = nil, 0
    for tree = 1, 3 do
        if (points[tree] or 0) > bestPoints then
            best, bestPoints = tree, points[tree]
        end
    end
    return best and names[best] or nil
end

-- /rtr talents: what the addon sees (to check it in the game)
function BNR:talentReport()
    local slot, how = Talents.activeSlot()
    local nodes, info = Talents.readMine()
    self:print(("Talents: spec %s (%s), %s"):format(tostring(slot), how, nodes and (#nodes .. " talents") or tostring(info)))
    if nodes then
        local _, class = UnitClass("player")
        local points = Talents.points(nodes)
        local names = self.TREE_NAMES[class or ""] or { "1", "2", "3" }
        local rows = { 0, 0, 0 }
        local cols = { 0, 0, 0 }
        for _, node in ipairs(nodes) do
            rows[node.tree] = math.max(rows[node.tree], node.row + 1)
            cols[node.tree] = math.max(cols[node.tree], node.col + 1)
        end
        for tree = 1, 3 do
            self:print(("  %s: %d points, %d rows x %d columns"):format(names[tree], points[tree], rows[tree], cols[tree]))
        end
    end
end
