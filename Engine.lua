local _, ns = ...
local S = ns.Speak
local DEDUP_WINDOW, INTEGRATION_DELAY = 1, 0.35

function S:RegisterEventType(name, definition)
    if type(name) ~= "string" or not name:match("^[A-Z][A-Z_]+$") or type(definition) ~= "table"
        or type(definition.categories) ~= "table" or #definition.categories == 0
        or type(definition.cooldown) ~= "number" or definition.cooldown ~= definition.cooldown or definition.cooldown < 0
        or definition.cooldown > 86400 then return self:Report("Invalid speech event definition.") end
    if (definition.thanks ~= nil and type(definition.thanks) ~= "boolean")
        or (definition.contextCategory ~= nil and type(definition.contextCategory) ~= "boolean") then
        return self:Report("Speech event flags must be booleans.")
    end
    if self.events[name] then return self:Report("Speech event already registered: " .. name) end
    for _, category in ipairs(definition.categories) do
        if type(category) ~= "string" or not category:match("^[%w_]+$") then return self:Report("Invalid speech category.") end
    end
    if definition.group and definition.group ~= "combat" and definition.group ~= "quest" and definition.group ~= "dungeon" then
        return self:Report("Invalid speech event group.")
    end
    self.events[name] = self:Copy(definition)
    return true
end

local definitions = {
    BUFF_RECEIVED = { categories = { "Thanks" }, thanks = true, cooldown = 0 },
    BUFF_CAST = { categories = { "Holy" }, group = "combat", cooldown = 180, contextCategory = true },
    RESURRECTED = { categories = { "Thanks" }, thanks = true, cooldown = 0 },
    QUEST_ACCEPTED = { categories = { "QuestAccepted" }, group = "quest", cooldown = 300 },
    QUEST_COMPLETED = { categories = { "QuestComplete" }, group = "quest", cooldown = 300 },
    LEVEL_UP = { categories = { "LevelUp" }, cooldown = 300 },
    PLAYER_DIED = { categories = { "Death" }, cooldown = 600 },
    RARE_FOUND = { categories = { "RareFound" }, cooldown = 180 },
    DUNGEON_ENTERED = { categories = { "Dungeon" }, group = "dungeon", cooldown = 300 },
    COMBAT_START = { categories = { "Combat" }, group = "combat", cooldown = 120 },
    COMBAT_END = { categories = { "Combat" }, group = "combat", cooldown = 120 },
    SPELL_CAST = { categories = { "Arcane" }, group = "combat", cooldown = 120, contextCategory = true },
    BLESSING_CAST = { categories = { "Holy" }, group = "combat", cooldown = 180 },
    JUDGEMENT_CAST = { categories = { "Holy", "Combat" }, group = "combat", cooldown = 120 },
    HEAL_CAST = { categories = { "Holy" }, group = "combat", cooldown = 180, contextCategory = true },
    GREETING = { categories = { "Greeting" }, cooldown = 120 },
    FAREWELL = { categories = { "Farewell" }, cooldown = 120 },
    PARTY_JOINED = { categories = { "Greeting" }, cooldown = 120 },
    PARTY_LEFT = { categories = { "Farewell" }, cooldown = 120 },
}
for event, definition in pairs(definitions) do S:RegisterEventType(event, definition) end

function S:RegisterVariable(name, resolver)
    if type(name) ~= "string" or not name:match("^[%a][%w_]*$") or type(resolver) ~= "function" then
        return self:Report("A variable requires a name and a resolver function.")
    end
    if self.variables[name] then return self:Report("Variable already registered: " .. name) end
    self.variables[name] = resolver
    return true
end

S:RegisterVariable("source", function(context) return context.source or "friend" end)
S:RegisterVariable("target", function(context) return context.target or "friend" end)
S:RegisterVariable("player", function() return S.player end)
S:RegisterVariable("spell", function(context)
    if context.spell then return context.spell end
    local info = context.spellId and C_Spell.GetSpellInfo(context.spellId)
    return info and info.name or "this spell"
end)
S:RegisterVariable("zone", function(context) return context.zone or GetZoneText() end)
S:RegisterVariable("quest", function(context) return context.quest or "our task" end)
S:RegisterVariable("level", function(context) return context.level or UnitLevel("player") end)

function S:NormalizeContext(context)
    if context == nil then return {} end
    if self:IsSecret(context) or type(context) ~= "table" then return nil, "Event context must be a non-secret table." end
    local clean, count = {}, 0
    for key, value in pairs(context) do
        count = count + 1
        if count > 32 then return nil, "Event context is limited to 32 fields." end
        if self:IsSecret(key) or self:IsSecret(value) then return nil, "Restricted event context cannot be used." end
        if type(key) ~= "string" or not key:match("^[%a][%w_]*$") then return nil, "Invalid context field name." end
        if type(value) == "string" then clean[key] = self:LimitText(self:CleanText(value), 240)
        elseif type(value) == "number" and value == value and math.abs(value) < math.huge then clean[key] = value
        elseif type(value) == "boolean" then clean[key] = value
        else return nil, "Context fields must be plain strings, finite numbers or booleans." end
    end
    return clean
end

local function Equivalent(a, b)
    for _, key in ipairs({ "eventId", "sourceGUID", "source", "targetGUID", "target", "spellId", "questId", "level", "unitGUID", "instanceID", "auraInstanceID" }) do
        if a[key] ~= nil and b[key] ~= nil and a[key] ~= b[key] then return false end
    end
    return true
end

function S:PruneRecent()
    local keep = {}
    for _, record in ipairs(self.recent) do
        if GetTime() - record.time < DEDUP_WINDOW then keep[#keep + 1] = record end
    end
    self.recent = keep
end

function S:Trigger(eventType, context)
    if self:IsSecret(eventType) or type(eventType) ~= "string" or not self.events[eventType] then
        return self:Report("Unknown or restricted speech event.")
    end
    local clean, err = self:NormalizeContext(context)
    if not clean then return self:Report(err) end
    local eligible, reason = self:CanSpeak(eventType)
    if not eligible then return false, reason end
    local _, _, profileReason = self:ResolveLines(eventType, self.events[eventType])
    if profileReason then return false, profileReason end
    self:PruneRecent()
    for _, record in ipairs(self.recent) do
        if record.event == eventType and Equivalent(record.context, clean) then return false, "duplicate" end
    end
    for _, record in pairs(self.pending) do
        if record.event == eventType and Equivalent(record.context, clean) then return false, "duplicate" end
    end
    local pending = { event = eventType, context = clean }
    self.pending[pending] = pending
    C_Timer.After(INTEGRATION_DELAY, function()
        if not self.pending[pending] then return end
        self.pending[pending] = nil
        self.recent[#self.recent + 1] = { event = eventType, context = clean, time = GetTime() }
        self:SpeakEvent(eventType, clean)
    end)
    return true, "queued"
end

function S:TriggerNative(eventType, context)
    local clean, err = self:NormalizeContext(context)
    if not clean then return self:Report(err) end
    if not self.events[eventType] then return self:Report("Unknown native speech event.") end
    self:PruneRecent()
    for pending, record in pairs(self.pending) do
        if record.event == eventType and Equivalent(record.context, clean) then self.pending[pending] = nil end
    end
    for _, record in ipairs(self.recent) do
        if not record.native and record.event == eventType and Equivalent(record.context, clean) then
            record.native, record.context = true, clean
            return false, "duplicate"
        end
    end
    self.recent[#self.recent + 1] = { event = eventType, context = clean, time = GetTime(), native = true }
    return self:SpeakEvent(eventType, clean)
end

function S:NextLine(lines)
    local unique, seen = {}, {}
    for _, line in ipairs(lines) do
        if not seen[line] then unique[#unique + 1], seen[line] = line, true end
    end
    lines = unique
    local key = table.concat(lines, "\030")
    local bag = self.bags[key] or { remaining = {} }
    self.bags[key] = bag
    if #bag.remaining == 0 then
        for _, line in ipairs(lines) do bag.remaining[#bag.remaining + 1] = line end
    end
    local choices = {}
    for index, line in ipairs(bag.remaining) do
        if #bag.remaining == 1 or line ~= bag.last then choices[#choices + 1] = index end
    end
    local index = choices[math.random(#choices)]
    bag.last = table.remove(bag.remaining, index)
    return bag.last
end

function S:Render(line, context)
    local failure
    local text = line:gsub("{([%w_]+)}", function(name)
        local resolver = self.variables[name]
        if not resolver then failure = "Unknown phrase variable: " .. name; return "" end
        local ok, value = pcall(resolver, context)
        if not ok then failure = "Variable resolver failed: " .. name; return "" end
        value = self:CleanText(value)
        if not value or value == "" then failure = "Variable is unavailable: " .. name; return "" end
        return value
    end)
    if failure then self:Report(failure); return nil end
    return self:LimitText(text, 240)
end

function S:Output(text, channel)
    if channel ~= "SELF" and channel ~= "SAY" and channel ~= "PARTY" and channel ~= "EMOTE" then
        return self:Report("Invalid chat channel: " .. tostring(channel))
    end
    if channel ~= "SELF" and C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        self:Report("Public speech is restricted here; showing reactions locally.")
        channel = "SELF"
    end
    if channel == "PARTY" and (not IsInGroup() or IsInRaid()) then
        self:Report("Party speech requires a non-raid party; showing reactions locally.")
        channel = "SELF"
    end
    if channel == "SELF" then
        self:Print("[Self] " .. text)
    else
        local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
        if not send then return self:Report("The chat API is unavailable.") end
        if channel == "EMOTE" then text = 'says, "' .. text .. '"' end
        send(text, channel)
    end
    return true
end

function S:CanSpeak(eventType)
    local definition, db = self.events[eventType], self.db
    if not db or not db.enabled then return false, "disabled" end
    if not definition then return self:Report("Unknown speech event.") end
    if definition.thanks and not db.thanks then return false, "thanks disabled" end
    if not definition.thanks and definition.group and not db[definition.group] then return false, "category disabled" end
    if not definition.thanks then
        local cooldown = db.eventCooldowns[eventType]
        if cooldown == nil then cooldown = definition.cooldown end
        if type(db.cooldown) ~= "number" or db.cooldown ~= db.cooldown or db.cooldown < 0 or db.cooldown > 86400
            or type(cooldown) ~= "number" or cooldown ~= cooldown or cooldown < 0 or cooldown > 86400 then
            return self:Report("Speech cooldowns must be between 0 and 86400 seconds.")
        end
        if self.lastSpeech and GetTime() - self.lastSpeech < db.cooldown then return false, "global cooldown" end
        if self.lastEvents[eventType] and GetTime() - self.lastEvents[eventType] < cooldown then return false, "event cooldown" end
    end
    return true
end

function S:SpeakEvent(eventType, context)
    local eligible, reason = self:CanSpeak(eventType)
    if not eligible then return false, reason end
    local definition, db = self.events[eventType], self.db
    if definition.contextCategory and type(context.category) == "string" and context.category:match("^[%w_]+$") then
        definition = self:Copy(definition)
        definition.categories = { context.category }
    end
    local lines, category, reason = self:ResolveLines(eventType, definition)
    if reason then return false, reason end
    if not lines or #lines == 0 then return self:Report("No profile lines for " .. eventType) end
    local text = self:Render(self:NextLine(lines), context)
    if not text then return false, "invalid phrase" end
    local channel = db.channels[category] or db.channel
    if not self:Output(text, channel) then return false, "output failed" end
    self.lastSpeech, self.lastEvents[eventType] = GetTime(), GetTime()
    return true, text
end
