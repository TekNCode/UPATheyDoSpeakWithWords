local _, ns = ...
local S = ns.Speak
local fields = { Name = true, Parent = true, Race = true, Class = true, Character = true, Mode = true, Events = true, Categories = true }

local function Identifier(value)
    return type(value) == "string" and #value > 0 and #value <= 80 and value:match("^[%w_%-%.]+$") ~= nil
end

function S:ValidateProfile(id, profile)
    if not Identifier(id) or type(profile) ~= "table" then return false, "A profile needs a valid ID and a table." end
    for key, value in pairs(profile) do
        if not fields[key] then return false, "Unknown profile field: " .. tostring(key) end
        if key == "Events" or key == "Categories" then
            if type(value) ~= "table" then return false, key .. " must be a table." end
            for category, lines in pairs(value) do
                if not Identifier(category) or type(lines) ~= "table" or #lines == 0 or #lines > 100 then
                    return false, "Each event/category needs 1-100 lines and a valid name."
                end
                local count = 0
                for index, line in pairs(lines) do
                    count = count + 1
                    if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #lines
                        or type(line) ~= "string" or #line == 0 or #line > 220 or not line:find("%S")
                        or line:find("[%c|]") then
                        return false, "Phrases must be plain text, 1-220 bytes, in a contiguous list."
                    end
                end
                if count ~= #lines then return false, "Phrase lists must not have gaps." end
            end
        elseif type(value) ~= "string" or #value == 0 or #value > 120 or value:find("[%c|]") then
            return false, key .. " must be plain text (1-120 bytes)."
        end
    end
    if profile.Parent and not Identifier(profile.Parent) then return false, "Invalid parent ID." end
    if profile.Mode and profile.Mode ~= "Silent" then return false, "The only special Mode is Silent." end
    return true
end

function S:RegisterProfile(id, profile, owner)
    local ok, err = self:ValidateProfile(id, profile)
    if not ok then return false, err end
    owner = owner or "API"
    if self.owners[id] and self.owners[id] ~= owner then return false, "Profile ID already belongs to another provider: " .. id end
    local visited = { [id] = true }
    local parent = profile.Parent
    while parent do
        if visited[parent] then return false, "Profile inheritance cycle: " .. id end
        visited[parent] = true
        parent = self.profiles[parent] and self.profiles[parent].Parent
    end
    self.profiles[id], self.owners[id] = self:Copy(profile), owner
    self.bags = {}
    return true
end

function S:RegisterProvider(id, profiles)
    if not Identifier(id) or type(profiles) ~= "table" then return self:Report("Invalid profile provider.") end
    local previous, owners = self:Copy(self.profiles), self:Copy(self.owners)
    for profileID, profile in pairs(profiles) do
        local ok, err = self:RegisterProfile(profileID, profile, id)
        if not ok then
            self.profiles, self.owners = previous, owners
            return self:Report("Provider " .. id .. ": " .. err)
        end
    end
    self.providers[id] = true
    return true
end

function S:SaveProfile(id, profile)
    if not self.db then return self:Report("Profile settings are not ready.") end
    local valid, validationError = self:ValidateProfile(id, profile)
    if not valid then return self:Report(validationError) end
    if profile.Parent and not self.profiles[profile.Parent] then return self:Report("Unknown parent profile: " .. profile.Parent) end
    local ok, err = self:RegisterProfile(id, profile, "SavedVariables")
    if not ok then return self:Report(err) end
    self.account.profiles[id] = self:Copy(profile)
    return true
end

function S:DeleteProfile(id)
    if self.owners[id] ~= "SavedVariables" then return self:Report("Only your saved profiles can be deleted.") end
    for otherID, profile in pairs(self.profiles) do
        if profile.Parent == id then return self:Report(otherID .. " still inherits from this profile.") end
    end
    self.profiles[id], self.owners[id], self.account.profiles[id] = nil, nil, nil
    if self.db.profile == id then self.db.profile = "Default" end
    self.bags = {}
    return true
end

function S:ProfileIDs()
    local result = {}
    for id in pairs(self.profiles) do result[#result + 1] = id end
    table.sort(result)
    return result
end

function S:ProfileLayers()
    local layers, visited = {}, {}
    local function Add(id)
        if id == "Default" or visited[id] then return end
        visited[id] = true
        local profile = self.profiles[id]
        if not profile then self:Report("Unknown profile: " .. id); return end
        layers[#layers + 1] = profile
        if profile.Parent then Add(profile.Parent) end
    end
    if self.db.profile ~= "Default" then Add(self.db.profile) end
    local ids = self:ProfileIDs()
    if self.db.profile == "Default" then
        for _, id in ipairs(ids) do
            local p = self.profiles[id]
            if p.Character == self.character or p.Character == self.player then Add(id); break end
        end
    end
    for _, id in ipairs(ids) do
        local p = self.profiles[id]
        if not p.Character and p.Race == self.race and p.Class == self.class then Add(id) end
    end
    for _, id in ipairs(ids) do
        local p = self.profiles[id]
        if not p.Character and not p.Race and p.Class == self.class then Add(id) end
    end
    for _, id in ipairs(ids) do
        local p = self.profiles[id]
        if not p.Character and not p.Class and p.Race == self.race then Add(id) end
    end
    layers[#layers + 1] = self.profiles.Default
    return layers
end

function S:ResolveLines(eventType, definition)
    local layers = self:ProfileLayers()
    for _, profile in ipairs(layers) do
        if profile.Mode == "Silent" and not definition.thanks then return nil, nil, "silent" end
    end
    for _, profile in ipairs(layers) do
        if profile.Events and profile.Events[eventType] then
            return profile.Events[eventType], definition.categories[1]
        end
        local overridesCategory = false
        for _, category in ipairs(definition.categories) do
            if profile.Categories and profile.Categories[category] then overridesCategory = true; break end
        end
        if overridesCategory then break end
    end
    local lines, seen, channelCategory = {}, {}
    for _, category in ipairs(definition.categories) do
        for _, profile in ipairs(layers) do
            local choices = profile.Categories and profile.Categories[category]
            if choices then
                channelCategory = channelCategory or category
                for _, line in ipairs(choices) do
                    if not seen[line] then lines[#lines + 1], seen[line] = line, true end
                end
                break
            end
        end
    end
    return lines, channelCategory
end

local function SortedKeys(map)
    local result = {}
    for key in pairs(map or {}) do result[#result + 1] = key end
    table.sort(result)
    return result
end

function S:ExportProfile(id)
    local profile = self.profiles[id]
    if not profile then return nil, "Unknown profile: " .. tostring(id) end
    local lines = { "UPA-SPEAK-PROFILE:1", "ID: " .. id }
    for _, field in ipairs({ "Name", "Parent", "Race", "Class", "Character", "Mode" }) do
        if profile[field] then lines[#lines + 1] = field .. ": " .. profile[field] end
    end
    for _, kind in ipairs({ "Events", "Categories" }) do
        for _, key in ipairs(SortedKeys(profile[kind])) do
            lines[#lines + 1] = "[" .. kind .. ":" .. key .. "]"
            for _, line in ipairs(profile[kind][key]) do lines[#lines + 1] = "> " .. line end
        end
    end
    local text = table.concat(lines, "\n")
    if #text > 65536 then return nil, "Profile exceeds the 64 KB editor/export limit." end
    return text
end

function S:ParseProfile(text)
    if type(text) ~= "string" or #text > 65536 then return nil, nil, "Profile text is missing or exceeds 64 KB." end
    text = text:gsub("\r\n", "\n")
    local profile, id, section, header, assigned = {}, nil, nil, false, {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if not header then
            if line ~= "UPA-SPEAK-PROFILE:1" then return nil, nil, "Expected UPA-SPEAK-PROFILE:1 header." end
            header = true
        elseif line ~= "" then
            local kind, key = line:match("^%[(%a+):([%w_%.%-]+)%]$")
            if kind then
                if kind ~= "Events" and kind ~= "Categories" then return nil, nil, "Unknown section: " .. kind end
                profile[kind] = profile[kind] or {}
                if profile[kind][key] then return nil, nil, "Duplicate section: " .. key end
                section = {}
                profile[kind][key] = section
            elseif line:sub(1, 2) == "> " then
                if not section then return nil, nil, "A phrase needs an Events or Categories section." end
                section[#section + 1] = line:sub(3)
            else
                local field, value = line:match("^(%a+): (.+)$")
                if section or not field or assigned[field] or (field ~= "ID" and (not fields[field] or field == "Events" or field == "Categories")) then
                    return nil, nil, "Invalid or duplicate profile header: " .. line
                end
                assigned[field] = true
                if field == "ID" then id = value else profile[field] = value end
            end
        end
    end
    local ok, err = self:ValidateProfile(id, profile)
    if not ok then return nil, nil, err end
    return id, profile
end
