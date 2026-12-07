local addonName, ns = ...
local Speak = {
    name = addonName, title = "UPA They Do Speak With Words",
    profiles = {}, owners = {}, providers = {}, events = {}, variables = {},
    bags = {}, reported = {}, pending = {}, recent = {}, lastEvents = {},
}
ns.Speak = Speak
UPA_Speak = Speak

Speak.channels = { "SELF", "SAY", "PARTY", "EMOTE" }
Speak.defaults = {
    enabled = true, thanks = true, combat = false, quest = true, dungeon = true,
    cooldown = 60, profile = "Default", channel = "SELF", eventCooldowns = {},
    channels = {
        Thanks = "SAY", Greeting = "SAY", Farewell = "SAY", Dungeon = "PARTY",
    },
}

function Speak:IsSecret(value)
    return issecretvalue and issecretvalue(value) or false
end

function Speak:Print(message)
    print("|cffd8bb78UPA Speak:|r " .. message)
end

function Speak:Report(message)
    if not self.reported[message] then
        self.reported[message] = true
        self:Print(message)
    end
    return false, message
end

function Speak:Copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = self:Copy(item) end
    return result
end

function Speak:CanReadAuras()
    return not InCombatLockdown()
        and not (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret())
end

function Speak:CanReadIdentity(unit)
    return not (C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret and C_Secrets.ShouldUnitIdentityBeSecret(unit))
end

function Speak:CleanText(value)
    if self:IsSecret(value) or (type(value) ~= "string" and type(value) ~= "number") then return nil end
    return tostring(value):gsub("|", ""):gsub("[%c]", " "):gsub("^%s+", ""):gsub("%s+$", "")
end

function Speak:LimitText(text, limit)
    if #text <= limit then return text end
    local cut = limit + 1
    while text:byte(cut) and text:byte(cut) >= 128 and text:byte(cut) < 192 do cut = cut - 1 end
    return text:sub(1, cut - 1)
end

function Speak:UpdateIdentity()
    self.player = self:CleanText(GetUnitName("player", true)) or self.player or "adventurer"
    self.race = self:CleanText(select(2, UnitRace("player")))
    self.class = self:CleanText(select(2, UnitClass("player")))
    self.character = self.player
    if not self.character:find("-", 1, true) and GetNormalizedRealmName then
        local realm = self:CleanText(GetNormalizedRealmName())
        if realm and realm ~= "" then self.character = self.character .. "-" .. realm end
    end
end

local function Defaults(target, defaults)
    for key, value in pairs(defaults) do
        if target[key] == nil then target[key] = Speak:Copy(value)
        elseif type(target[key]) ~= type(value) then
            Speak:Report("Invalid saved setting '" .. key .. "' was reset.")
            target[key] = Speak:Copy(value)
        elseif type(value) == "table" then Defaults(target[key], value) end
    end
end

-- The drop-down under the minimap that lists every addon. A client without it simply has no entry;
-- one that builds it late gets the entry at PLAYER_ENTERING_WORLD.
Speak.icon = "Interface\\AddOns\\" .. addonName .. "\\assets\\Logo.png"

function Speak:RegisterCompartment()
    local compartment = _G.AddonCompartmentFrame
    if self.compartment then return end
    if type(compartment) ~= "table" or type(compartment.RegisterAddon) ~= "function" then
        self.pendingCompartment = true
        return
    end
    self.pendingCompartment = nil
    self.compartment = {
        text = self.title,
        icon = self.icon,
        notCheckable = true,
        func = function() ns.Options:Open() end,
        funcOnEnter = function(owner)
            GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
            GameTooltip:SetText(self.title)
            GameTooltip:AddLine("Click to open UPA They Do Speak With Words options.", 1, 1, 1, true)
            GameTooltip:Show()
        end,
        funcOnLeave = function() GameTooltip:Hide() end,
    }
    compartment:RegisterAddon(self.compartment)
end

function Speak:Initialize()
    if self.db then return end
    -- First, so nothing that fails later can keep the addon out of the minimap's addon list.
    self:RegisterCompartment()
    if type(UPASpeakDB) ~= "table" then UPASpeakDB = {} end
    if type(UPASpeakCharDB) ~= "table" then UPASpeakCharDB = {} end
    Defaults(UPASpeakDB, { profiles = {} })
    Defaults(UPASpeakCharDB, self.defaults)
    self.account, self.db = UPASpeakDB, UPASpeakCharDB
    for id, profile in pairs(self.account.profiles) do
        local ok, err = self:RegisterProfile(id, profile, "SavedVariables")
        if not ok then self:Report("Saved profile " .. tostring(id) .. ": " .. err) end
    end
    self:UpdateIdentity()
    ns.Options:Initialize()
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        Speak:Initialize()
    elseif event == "PLAYER_ENTERING_WORLD" then
        if Speak.pendingCompartment then Speak:RegisterCompartment() end
    elseif event == "PLAYER_REGEN_ENABLED" and Speak.openAfterCombat then
        Speak.openAfterCombat = nil
        ns.Options:Open()
    end
end)

SLASH_UPASPEAK1 = "/upaspeak"
SlashCmdList.UPASPEAK = function(command)
    local event = command:match("^event%s+([A-Z_]+)$")
    if event then Speak:Trigger(event)
    elseif command == "" or command == "options" then ns.Options:Open()
    else Speak:Print("Use /upaspeak to open settings, or /upaspeak event GREETING.") end
end
