local _, ns = ...
local S = ns.Speak
local Native = { rares = {}, spellEvents = {} }
ns.Native = Native

local classCategory = {
    WARRIOR = "Combat", ROGUE = "Combat", HUNTER = "Nature", PALADIN = "Holy",
    PRIEST = "Holy", DRUID = "Nature", SHAMAN = "Nature", MAGE = "Arcane", WARLOCK = "Shadow",
}
local spellGroups = {
    { "BLESSING_CAST", { 19740, 19742, 20217, 1038, 19977, 20911, 25894, 25898, 25782, 25895, 25890, 25899 } },
    { "JUDGEMENT_CAST", { 20271 } },
    { "HEAL_CAST", { 635, 19750, 2050, 2060, 2061, 139, 5185, 774, 8936, 331, 8004, 1064 } },
    { "BUFF_CAST", { 1243, 14752, 1126, 1459, 6673, 21562, 27681, 21849, 23028 } },
}
local spellFlavors = {
    Fire = { 133, 2136, 2120, 2948, 348, 5740, 6353 },
    Shadow = { 686, 172, 589, 8092, 15407 },
    Nature = { 5176, 403, 8042, 8921 },
}

function Native:BuildSpellMap()
    self.spellEvents, self.spellFlavors = {}, {}
    for _, group in ipairs(spellGroups) do
        for _, id in ipairs(group[2]) do
            local info = C_Spell.GetSpellInfo(id)
            if info and not S:IsSecret(info.name) then self.spellEvents[info.name] = group[1] end
        end
    end
    for category, spells in pairs(spellFlavors) do
        for _, id in ipairs(spells) do
            local info = C_Spell.GetSpellInfo(id)
            if info and not S:IsSecret(info.name) then self.spellFlavors[info.name] = category end
        end
    end
end

function Native:ObserveBuffs(prime)
    if not self.initialized then return end
    if not S:CanReadAuras() then self.seen = nil; return end
    prime = prime or not self.seen
    local previous, seen = self.seen or {}, {}
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(aura)
        if S:IsSecret(aura) or type(aura) ~= "table" then return end
        for _, key in ipairs({ "name", "sourceUnit", "spellId", "auraInstanceID", "expirationTime" }) do
            if S:IsSecret(aura[key]) then return end
        end
        local source = aura.sourceUnit
        if not source or not S:CanReadIdentity(source) then return end
        local isPlayer, isSelf = UnitIsPlayer(source), UnitIsUnit(source, "player")
        if S:IsSecret(isPlayer) or S:IsSecret(isSelf) or not isPlayer or isSelf then return end
        local guid, name = S:CleanText(UnitGUID(source)), S:CleanText(GetUnitName(source, true))
        if not guid or not name or not aura.spellId or not aura.name then return end
        local key = tostring(aura.auraInstanceID or aura.spellId) .. ":" .. guid
        local signature = tostring(aura.spellId) .. ":" .. tostring(aura.expirationTime or 0)
        seen[key] = signature
        if not prime and previous[key] ~= signature then
            S:TriggerNative("BUFF_RECEIVED", {
                source = name, sourceGUID = guid, spellId = aura.spellId, spell = aura.name,
                auraInstanceID = aura.auraInstanceID,
            })
        end
    end, true)
    self.seen = seen
end

function Native:CheckResurrection()
    if self.wasDead and not UnitIsDeadOrGhost("player") then
        self.wasDead = false
        S:TriggerNative("RESURRECTED", { source = self.resurrectSource })
        self.resurrectSource = nil
    end
end

function Native:CheckDungeon()
    local inside, kind = IsInInstance()
    if not inside or (kind ~= "party" and kind ~= "raid") then self.instance = nil; return end
    local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    if S:IsSecret(instanceID) or S:IsSecret(name) then return end
    local key = tostring(instanceID) .. ":" .. tostring(name)
    if key ~= self.instance then
        self.instance = key
        S:TriggerNative("DUNGEON_ENTERED", { instanceID = instanceID, zone = name })
    end
end

function Native:CheckRare(unit)
    if not unit or not S:CanReadIdentity(unit) or not UnitExists(unit) then return end
    local classification = UnitClassification(unit)
    if S:IsSecret(classification) or (classification ~= "rare" and classification ~= "rareelite") then return end
    local guid, name = S:CleanText(UnitGUID(unit)), S:CleanText(GetUnitName(unit, true))
    if not guid or not name or self.rares[guid] then return end
    self.rares[guid] = true
    S:TriggerNative("RARE_FOUND", { target = name, unitGUID = guid })
end

function Native:OnEvent(event, a, b, c)
    if not S.db then return end
    if event == "PLAYER_ENTERING_WORLD" then
        S:UpdateIdentity()
        self.initialized = true
        self.wasDead = UnitIsDeadOrGhost("player")
        self.inGroup = IsInGroup()
        self:BuildSpellMap()
        self:ObserveBuffs(true)
        self:CheckDungeon()
        return
    end
    if not self.initialized then return end
    if event == "UNIT_AURA" then
        if not S:IsSecret(a) and a == "player" then self:ObserveBuffs(false) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        self.seen = nil
        S:TriggerNative("COMBAT_START")
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:ObserveBuffs(true)
        S:TriggerNative("COMBAT_END")
    elseif event == "SPELLS_CHANGED" then
        if not InCombatLockdown() then self:BuildSpellMap() end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if S:IsSecret(a) or a ~= "player" or S:IsSecret(c) or type(c) ~= "number" then return end
        local info = C_Spell.GetSpellInfo(c)
        if not info or S:IsSecret(info.name) then return end
        S:TriggerNative(self.spellEvents[info.name] or "SPELL_CAST", {
            spellId = c, spell = info.name, category = self.spellFlavors[info.name] or classCategory[S.class] or "Arcane",
        })
    elseif event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
        if S:IsSecret(a) or type(a) ~= "number" then return end
        local title = C_QuestLog.GetTitleForQuestID(a)
        if S:IsSecret(title) then title = nil end
        S:TriggerNative(event == "QUEST_ACCEPTED" and "QUEST_ACCEPTED" or "QUEST_COMPLETED", { questId = a, quest = title })
    elseif event == "PLAYER_LEVEL_UP" then
        if not S:IsSecret(a) then S:TriggerNative("LEVEL_UP", { level = a }) end
    elseif event == "PLAYER_DEAD" then
        self.wasDead, self.resurrectSource = true, nil
        S:TriggerNative("PLAYER_DIED")
    elseif event == "RESURRECT_REQUEST" then
        self.resurrectSource = S:CleanText(a)
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        self:CheckResurrection()
    elseif event == "GROUP_ROSTER_UPDATE" then
        local grouped = IsInGroup()
        if grouped ~= self.inGroup then
            self.inGroup = grouped
            S:TriggerNative(grouped and "PARTY_JOINED" or "PARTY_LEFT")
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        self:CheckDungeon()
    elseif event == "PLAYER_TARGET_CHANGED" then
        self:CheckRare("target")
    elseif event == "NAME_PLATE_UNIT_ADDED" and not S:IsSecret(a) then
        self:CheckRare(a)
    end
end

local frame = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "UNIT_AURA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED",
    "UNIT_SPELLCAST_SUCCEEDED", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "PLAYER_DEAD",
    "RESURRECT_REQUEST", "PLAYER_ALIVE", "PLAYER_UNGHOST", "GROUP_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED",
}) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(_, ...) Native:OnEvent(...) end)
