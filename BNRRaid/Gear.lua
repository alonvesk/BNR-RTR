local _, BNR = ...

-- Your own gear: average item level, GearScore and the item list the raid host can look at.
-- The game doesn't let addons read another player's bags or talents from afar, so every
-- BNR RTR user reads their own gear and sends it with their sign-up.

BNR.SLOTS = {
    { id = 1, name = "Head" }, { id = 2, name = "Neck" }, { id = 3, name = "Shoulder" },
    { id = 15, name = "Back", enchant = true }, { id = 5, name = "Chest", enchant = true },
    { id = 9, name = "Wrist", enchant = true }, { id = 10, name = "Hands", enchant = true },
    { id = 6, name = "Waist" }, { id = 7, name = "Legs" }, { id = 8, name = "Feet", enchant = true },
    { id = 11, name = "Finger" }, { id = 12, name = "Finger" }, { id = 13, name = "Trinket" },
    { id = 14, name = "Trinket" }, { id = 16, name = "Main Hand", enchant = true },
    { id = 17, name = "Off Hand" }, { id = 18, name = "Ranged" },
    { id = 4, name = "Shirt" }, { id = 19, name = "Tabard" }, -- only for the look of the gear window
}

local rawItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

-- Item info from "item:id:enchant:..." strings: looked up by the item ID (the game answers that
-- reliably), and the game is asked to load items it doesn't know yet (GET_ITEM_INFO_RECEIVED follows).
local function getItemInfo(item)
    local id = type(item) == "number" and item or tonumber(tostring(item or ""):match("item:(%d+)"))
    if not id then
        return nil
    end
    local suffix = type(item) == "string" and tonumber(item:match("item:%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:%-?%d+:(%-?%d+)")) or 0
    local results = { rawItemInfo(suffix ~= 0 and item or id) }
    if results[1] == nil and suffix ~= 0 then
        results = { rawItemInfo(id) }
    end
    if results[1] == nil and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return unpack(results)
end
BNR.getItemInfo = getItemInfo

-- the link of an item known by its name only: the game knows those it has seen since it was started
function BNR.itemLinkNamed(name)
    local ok, found, link = pcall(rawItemInfo, name)
    return ok and found == name and link or nil
end

---------------------------------------------------------------------------
-- GearScore: the same formula as the "GearScore (Forever)" addon most players use
-- (GearScoreLite / TacoTip), so BNR RTR shows the same number they see there.
---------------------------------------------------------------------------
local floor = math.floor
local SLOT_MOD = {
    INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2, INVTYPE_WEAPONMAINHAND = 1,
    INVTYPE_WEAPONOFFHAND = 1, INVTYPE_RANGED = 0.3164, INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164,
    INVTYPE_SHIELD = 1, INVTYPE_WEAPON = 1, INVTYPE_HOLDABLE = 1, INVTYPE_HEAD = 1, INVTYPE_NECK = 0.5625,
    INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1, INVTYPE_ROBE = 1, INVTYPE_WAIST = 0.75, INVTYPE_LEGS = 1,
    INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75, INVTYPE_FINGER = 0.5625, INVTYPE_CLOAK = 0.5625,
    INVTYPE_BODY = 0,
}
local FORMULA_A = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73, 1 } }
local FORMULA_B = { [4] = { 26, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8, 2 }, [1] = { 0, 2.25 } }
local FORMULA_C = { [4] = { 0.25, 1.6275 } } -- epics under item level 100 (all level 60 content)

local getDetailedLevel = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo

-- Item level as the game counts it (items with a changing level included)
function BNR:effectiveItemLevel(item, baseLevel)
    if getDetailedLevel and type(item) == "string" then
        local ok, level = pcall(getDetailedLevel, item)
        if ok and type(level) == "number" and level > 0 then
            return level
        end
    end
    return baseLevel
end

-- score, item level, equip slot of one item; nil while the item is still loading
function BNR:itemScore(item)
    local _, _, quality, baseLevel, _, _, _, _, equipLoc = getItemInfo(item)
    if not quality or not baseLevel then
        return nil
    end
    local itemLevel = self:effectiveItemLevel(item, baseLevel)
    local mod = SLOT_MOD[equipLoc or ""]
    if not mod then
        return 0, itemLevel, equipLoc
    end
    local qualityScale = 1
    if quality == 5 or quality == 6 then
        qualityScale, quality = 1.3, 4
    elseif quality == 7 then
        quality = 3
    elseif quality <= 1 then
        qualityScale, quality = 0.005, 2
    end
    local formula
    if itemLevel < 100 and quality == 4 then
        formula = FORMULA_C
    elseif (itemLevel < 168 and quality == 4) or (itemLevel < 148 and quality == 3) or (itemLevel < 138 and quality == 2) or itemLevel <= 120 then
        formula = FORMULA_B
    else
        formula = FORMULA_A
    end
    local f = formula[quality] or FORMULA_B[quality]
    if not f then
        return 0, itemLevel, equipLoc
    end
    local score = floor((itemLevel - f[1]) / f[2] * 1.8618 * mod * qualityScale)
    return math.max(0, score), itemLevel, equipLoc
end

local HUNTER_MELEE = { [16] = true, [17] = true }

-- GearScore + average item level of a set of items ([slot] = item link or item string), like
-- Gearscore_Forever: slots 1 - 18 without the shirt, hunters' melee weapons count less and their
-- bow / gun more, two two-handers (titan's grip) count half. missing = some items still loading.
function BNR:scoreLinks(links, class)
    local total, count, levelTotal, missing = 0, 0, 0, false
    local mainLoc = links[16] and select(9, getItemInfo(links[16]))
    local offLoc = links[17] and select(9, getItemInfo(links[17]))
    local titanGrip = (links[16] and links[17] and (mainLoc == "INVTYPE_2HWEAPON" or offLoc == "INVTYPE_2HWEAPON")) and 0.5 or 1
    for slot = 1, 18 do
        if slot ~= 4 and links[slot] then
            local score, itemLevel = self:itemScore(links[slot])
            if score then
                if class == "HUNTER" then
                    if HUNTER_MELEE[slot] then
                        score = score * 0.3164
                    elseif slot == 18 then
                        score = score * 5.3224
                    end
                end
                if slot == 16 or slot == 17 then
                    score = score * titanGrip
                end
                total, count, levelTotal = total + score, count + 1, levelTotal + itemLevel
            else
                missing = true
            end
        end
    end
    return count > 0 and floor(levelTotal / count) or 0, floor(total), missing
end

-- GearScore color, the same scale as Gearscore_Forever (grey, white, green, blue, purple, orange, pink above 2000).
-- The scale grows with the best score seen, like theirs (and reads theirs when that addon is installed).
local GS_QUALITY = {
    [6] = { { 0.94, 5, 0.00006, 1 }, { 0, 0, 0, 0 }, { 0.47, 5, 0.00047, -1 } },
    [5] = { { 0.69, 4, 0.00025, 1 }, { 0.97, 4, 0.00096, -1 }, { 0.28, 4, 0.00019, 1 } },
    [4] = { { 0.0, 3, 0.00069, 1 }, { 1, 3, 0.00003, -1 }, { 0.5, 3, 0.00022, -1 } },
    [3] = { { 0.12, 2, 0.00012, -1 }, { 0, 2, 0.001, 1 }, { 1, 2, 0.00050, -1 } },
    [2] = { { 1, 1, 0.00088, -1 }, { 1, 1, 0.001, -1 }, { 1, 0, 0, 0 } },
    [1] = { { 0.55, 0, 0.00045, 1 }, { 0.55, 0, 0.00045, 1 }, { 0.55, 0, 0.00045, 1 } },
}

function BNR:gsBracket()
    local best = 0
    local theirs = type(_G.GearscoreForeverDB) == "table" and tonumber(_G.GearscoreForeverDB.maxScoreSeen)
    best = math.max(best, theirs or 0)
    for _, gear in pairs(self.db and self.db.gear or {}) do
        best = math.max(best, gear.gs or 0)
    end
    local size = math.ceil(best / 5.5 / 25) * 25
    return math.min(floor(2000 / 6 / 25) * 25, math.max(200, size))
end

function BNR:gsColor(score)
    score = tonumber(score) or 0
    if score <= 0 then
        return "ff8c8c8c"
    end
    if score > 2000 then
        return "ffff69b4"
    end
    local bracket = self:gsBracket()
    score = math.min(score, bracket * 6 - 1)
    local q = GS_QUALITY[math.ceil(score / bracket)]
    local function channel(c)
        return math.max(0, math.min(1, c[1] + (score - c[2] * bracket) * c[3] * c[4]))
    end
    -- the original table has its "green" and "blue" rows swapped: kept that way so the colors match
    local r, g, b = channel(q[1]), channel(q[3]), channel(q[2])
    return ("ff%02x%02x%02x"):format(floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

function BNR:gsText(score)
    return ("|c%s%d|r"):format(self:gsColor(score), tonumber(score) or 0)
end

---------------------------------------------------------------------------
-- Reading your own gear
---------------------------------------------------------------------------
-- "item:19019:1900:0:0:0:0:0:0" -> "19019:1900:0" (id : enchant : random suffix)
local function packLink(link)
    if not link then
        return nil
    end
    local itemString = link:match("item:([%-%d:]+)")
    if not itemString then
        return nil
    end
    local fields = { strsplit(":", itemString) }
    local id = tonumber(fields[1])
    if not id then
        return nil
    end
    return ("%d:%d:%d"):format(id, tonumber(fields[2]) or 0, tonumber(fields[7]) or 0)
end

function BNR:unpackItem(packed)
    if type(packed) ~= "string" then
        return nil
    end
    local id, enchant, suffix = strsplit(":", packed)
    id, enchant, suffix = tonumber(id), tonumber(enchant) or 0, tonumber(suffix) or 0
    if not id then
        return nil
    end
    return id, enchant, suffix, ("item:%d:%d:0:0:0:0:%d"):format(id, enchant, suffix)
end

-- Average item level + GearScore of a set of packed items (someone else's gear)
function BNR:scoreItems(items, class)
    local links = {}
    for slot, packed in pairs(items or {}) do
        local _, _, _, itemString = self:unpackItem(packed)
        links[slot] = itemString
    end
    return self:scoreLinks(links, class)
end

-- Your own gear, scored from the real item links (exactly what Gearscore_Forever sees)
function BNR:readMyGear()
    local items, links = {}, {}
    local missing = false
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            links[slot] = link
            items[slot] = packLink(link)
        elseif GetInventoryItemID and GetInventoryItemID("player", slot) then
            missing = true -- equipped, but the game hasn't given us the link yet
        end
    end
    local _, class = UnitClass("player")
    local ilvl, gs, loading = self:scoreLinks(links, class)
    return items, ilvl, gs, missing or loading
end

-- Keep your own gear record fresh; send it to the guild when it changed and you are signed up somewhere
function BNR:updateMyGear(send)
    local me = self:me()
    if not me or self.testMode then
        return
    end
    local items, ilvl, gs, missing = self:readMyGear()
    if missing then
        -- item info still loading: try again in a moment
        if not self.gearRetry then
            self.gearRetry = self:after(2, function()
                BNR.gearRetry = nil
                BNR:updateMyGear(send)
            end)
        end
        return
    end
    local key = me:lower()
    local old = self.db.gear[key]
    local signature = ilvl .. "|" .. gs .. "|" .. self:packGear(items)
    local changed = not old or old.signature ~= signature
    if changed then
        self.db.gear[key] = { t = self:now(), ilvl = ilvl, gs = gs, items = items, signature = signature }
        self:refreshAll()
    end
    if send and (changed or send == "force") then
        self.db.gear[key].t = self:now() -- "Updated just now" for whoever looks at it
        self:sendGear(me)
        -- your sign-ups carry your iLvl / GS too: bring them up to date (once caught up with the guild)
        self:refreshMySignups()
    end
    return ilvl, gs
end

function BNR:myGear()
    local me = self:me()
    return me and self.db.gear[me:lower()]
end

-- slot=packed,slot=packed  (two halves so each fits in one addon message)
function BNR:packGear(items, half)
    local out = {}
    for index, slot in ipairs(self.SLOTS) do
        if not half or (half == 1 and index <= 9) or (half == 2 and index > 9) then
            if items[slot.id] then
                table.insert(out, slot.id .. "=" .. items[slot.id])
            end
        end
    end
    return table.concat(out, ",")
end

function BNR:unpackGear(text, into)
    into = into or {}
    for pair in (text or ""):gmatch("[^,]+") do
        local slot, packed = pair:match("^(%d+)=(.+)$")
        if slot then
            into[tonumber(slot)] = packed
        end
    end
    return into
end

-- Enchantable slots that have no enchant (back, chest, wrist, hands, feet, main hand, shield)
function BNR:missingEnchants(items)
    local list = {}
    for _, slot in ipairs(self.SLOTS) do
        local packed = items and items[slot.id]
        if packed and slot.enchant then
            local _, enchant = self:unpackItem(packed)
            if enchant == 0 then
                table.insert(list, slot.name)
            end
        end
    end
    -- an off hand shield can be enchanted too
    local offHand = items and items[17]
    if offHand then
        local _, enchant, _, itemString = self:unpackItem(offHand)
        local equipLoc = select(9, getItemInfo(itemString or 0))
        if equipLoc == "INVTYPE_SHIELD" and enchant == 0 then
            table.insert(list, "Off Hand")
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Spec and role from your own talents
---------------------------------------------------------------------------
local TAB_ROLES = {
    WARRIOR = { "DAMAGER", "DAMAGER", "TANK" },
    PALADIN = { "HEALER", "TANK", "DAMAGER" },
    PRIEST = { "HEALER", "HEALER", "DAMAGER" },
    SHAMAN = { "DAMAGER", "DAMAGER", "HEALER" },
    DRUID = { "DAMAGER", "TANK", "HEALER" },
}
BNR.TAB_ROLES = TAB_ROLES -- the role of each talent tree (classes not listed: all DPS)

local function tabInfo(tab)
    local ok, a, b, c, d, e = pcall(GetTalentTabInfo, tab)
    if not ok then
        return nil, 0
    end
    -- Classic: name, icon, pointsSpent, fileName   Modern: id, name, description, icon, pointsSpent
    if type(a) == "string" then
        return a, tonumber(c) or 0
    end
    return b, tonumber(e) or 0
end

function BNR:mySpec()
    local _, class = UnitClass("player")
    local bestTab, bestPoints, bestName = nil, 0, nil
    if GetTalentTabInfo then
        for tab = 1, 3 do
            local name, points = tabInfo(tab)
            if points > bestPoints then
                bestTab, bestPoints, bestName = tab, points, name
            end
        end
    end
    if not bestTab and BNR.talentStore and BNR:me() then
        -- Forever: the old talent tabs say nothing; the trees read from the modern talents (Talents.lua) do
        local data = BNR:talentStore()[BNR:nameKey(BNR:me()) or ""]
        local spec = data and data[data.active or 1]
        if spec and spec.points then
            for tree = 1, 3 do
                if (spec.points[tree] or 0) > bestPoints then
                    bestTab, bestPoints = tree, spec.points[tree]
                end
            end
            bestName = bestTab and BNR:mainTree(spec.points, class) or nil
        end
    end
    local roles = TAB_ROLES[class]
    local role = "DAMAGER"
    if bestTab and roles then
        role = roles[bestTab] or "DAMAGER"
    end
    return class, bestName, role
end

---------------------------------------------------------------------------
-- Gear changes: update the record (and tell the guild if you are signed up)
---------------------------------------------------------------------------
BNR:on("PLAYER_EQUIPMENT_CHANGED", function()
    if BNR.gearTimer then
        BNR.gearTimer:Cancel()
    end
    BNR.gearTimer = BNR:after(5, function()
        BNR.gearTimer = nil
        BNR:updateMyGear(BNR:hasActiveSignup())
    end)
end)
