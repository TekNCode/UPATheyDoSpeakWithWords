local _, ns = ...
local S = ns.Speak
local Options = { dropdowns = {}, checks = {}, categoryName = "Thanks", eventName = "QUEST_ACCEPTED" }
ns.Options = Options

local function Label(parent, text, x, y, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    return label
end

local function Button(parent, text, x, y, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", x, y)
    button:SetSize(width, 24)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function Checkbox(parent, text, key, y)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetPoint("TOPLEFT", 12, y)
    box.Text:SetText(text)
    box:SetScript("OnClick", function(self)
        S.db[key] = self:GetChecked() and true or false
    end)
    Options.checks[key] = box
end

local function Dropdown(parent, title, x, y, choices, get, set)
    Label(parent, title, x, y)
    local dropdown = CreateFrame("Frame", "UPASpeakDropdown" .. (#Options.dropdowns + 1), parent, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPLEFT", x - 16, y - 18)
    UIDropDownMenu_SetWidth(dropdown, 235)
    dropdown.refresh = function()
        local current = get()
        for _, item in ipairs(choices()) do
            if item.value == current then UIDropDownMenu_SetText(dropdown, item.text); return end
        end
        UIDropDownMenu_SetText(dropdown, tostring(current))
    end
    UIDropDownMenu_Initialize(dropdown, function()
        for _, item in ipairs(choices()) do
            local info = UIDropDownMenu_CreateInfo()
            info.text, info.value, info.checked = item.text, item.value, get() == item.value
            info.func = function() set(item.value); Options:Refresh() end
            UIDropDownMenu_AddButton(info)
        end
    end)
    Options.dropdowns[#Options.dropdowns + 1] = dropdown
    return dropdown
end

local function NumberBox(parent, title, x, y, get, set)
    Label(parent, title, x, y)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x + 4, y - 25)
    box:SetSize(100, 22)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(5)
    box.refresh = function() box:SetText(tostring(get())) end
    box:SetScript("OnEditFocusLost", function(self)
        local number = tonumber(self:GetText())
        if not number or number < 0 or number > 86400 or number % 1 ~= 0 then
            S:Print("Enter a whole number from 0 to 86400 seconds.")
            self.refresh()
            return
        end
        set(number)
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self.refresh(); self:ClearFocus() end)
    return box
end

local function ChannelChoices(includeDefault)
    local result = includeDefault and { { value = "DEFAULT", text = "Use default channel" } } or {}
    for _, channel in ipairs(S.channels) do
        result[#result + 1] = { value = channel, text = channel == "SELF" and "SELF ONLY" or channel }
    end
    return result
end

function Options:Refresh()
    for key, box in pairs(self.checks) do box:SetChecked(S.db[key]) end
    for _, dropdown in ipairs(self.dropdowns) do dropdown.refresh() end
    if self.globalCooldown then self.globalCooldown.refresh() end
    if self.eventCooldown then self.eventCooldown.refresh() end
end

function Options:LoadEditor(id)
    local text, err = S:ExportProfile(id)
    if not text then self.status:SetText(err); return end
    self.editor:SetText(text)
    self.editor:HighlightText()
    self.status:SetText("Copy this text to export. Change the ID to save a copy of a provider profile.")
end

function Options:Initialize()
    local viewport = CreateFrame("Frame")
    local scroll = CreateFrame("ScrollFrame", nil, viewport, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -26, 0)
    local panel = CreateFrame("Frame", nil, scroll)
    panel:SetSize(620, 1090)
    scroll:SetScrollChild(panel)
    self.panel = panel
    scroll:SetScript("OnSizeChanged", function(_, width) panel:SetWidth(math.max(1, width)) end)

    Label(panel, S.title, 16, -16, "GameFontNormalHuge")
    local description = Label(panel, "A character voice, not a running commentary. Native events take priority.", 16, -50, "GameFontHighlightSmall")
    description:SetWidth(560)
    description:SetJustifyH("LEFT")
    Checkbox(panel, "Enable Speech", "enabled", -76)
    Checkbox(panel, "Enable Thank Yous (no cooldown)", "thanks", -104)
    Checkbox(panel, "Enable Combat / Spell Speech", "combat", -132)
    Checkbox(panel, "Enable Quest Speech", "quest", -160)
    Checkbox(panel, "Enable Dungeon Speech", "dungeon", -188)

    Dropdown(panel, "Character profile", 16, -232, function()
        local choices = {}
        for _, id in ipairs(S:ProfileIDs()) do
            choices[#choices + 1] = { value = id, text = (S.profiles[id].Name or id) .. " [" .. id .. "]" }
        end
        return choices
    end, function() return S.db.profile end, function(id) S.db.profile = id; S.bags = {} end)
    Dropdown(panel, "Default chat channel", 310, -232, function() return ChannelChoices(false) end,
        function() return S.db.channel end, function(value) S.db.channel = value end)

    self.globalCooldown = NumberBox(panel, "Global speech cooldown (seconds)", 16, -302,
        function() return S.db.cooldown end, function(value) S.db.cooldown = value end)
    Label(panel, "Thank-you events bypass all speech cooldowns.", 16, -359, "GameFontHighlightSmall")
    Dropdown(panel, "Per-event cooldown", 16, -394, function()
        local names, choices = {}, {}
        for name, definition in pairs(S.events) do
            if not definition.thanks then names[#names + 1] = name end
        end
        table.sort(names)
        for _, name in ipairs(names) do choices[#choices + 1] = { value = name, text = name } end
        return choices
    end, function() return self.eventName end, function(value) self.eventName = value end)
    self.eventCooldown = NumberBox(panel, "Event cooldown (seconds)", 310, -394,
        function() return S.db.eventCooldowns[self.eventName] or S.events[self.eventName].cooldown end,
        function(value) S.db.eventCooldowns[self.eventName] = value end)
    Dropdown(panel, "Speech category", 16, -467, function()
        local categories, names, choices = {}, {}, {}
        for _, definition in pairs(S.events) do
            for _, name in ipairs(definition.categories) do categories[name] = true end
        end
        for _, profile in pairs(S.profiles) do
            for name in pairs(profile.Categories or {}) do categories[name] = true end
        end
        for name in pairs(categories) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do choices[#choices + 1] = { value = name, text = name } end
        return choices
    end, function() return self.categoryName end, function(value) self.categoryName = value end)
    Dropdown(panel, "Category channel", 310, -467, function() return ChannelChoices(true) end,
        function() return S.db.channels[self.categoryName] or "DEFAULT" end,
        function(value) S.db.channels[self.categoryName] = value ~= "DEFAULT" and value or nil end)

    Label(panel, "Character profiles: create, edit, import and export", 16, -542, "GameFontNormalLarge")
    Label(panel, "Plain text only. Profile packs can also register profiles as separate addons.", 16, -569, "GameFontHighlightSmall")
    local border = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    border:SetPoint("TOPLEFT", 16, -602)
    border:SetPoint("RIGHT", panel, "RIGHT", -22, 0)
    border:SetHeight(340)
    border:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    border:SetBackdropColor(0.05, 0.05, 0.05, 0.85)
    local editorScroll = CreateFrame("ScrollFrame", nil, border, "UIPanelScrollFrameTemplate")
    editorScroll:SetPoint("TOPLEFT", 10, -10)
    editorScroll:SetPoint("BOTTOMRIGHT", -30, 10)
    local editor = CreateFrame("EditBox", nil, editorScroll)
    editor:SetMultiLine(true)
    editor:SetAutoFocus(false)
    editor:SetFontObject("ChatFontNormal")
    editor:SetSize(530, 320)
    editor:SetMaxLetters(65536)
    editorScroll:SetScrollChild(editor)
    editorScroll:SetScript("OnSizeChanged", function(_, width) editor:SetWidth(math.max(1, width)) end)
    editor:SetScript("OnTextChanged", function(self)
        local lines = 1
        for line in (self:GetText() .. "\n"):gmatch("(.-)\n") do lines = lines + math.max(1, math.ceil(#line / 65)) end
        self:SetHeight(math.max(320, lines * 18))
        editorScroll:UpdateScrollChildRect()
    end)
    editor:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    self.editor = editor
    self.status = Label(panel, "", 16, -990, "GameFontHighlightSmall")
    self.status:SetWidth(560)
    self.status:SetJustifyH("LEFT")
    Button(panel, "New profile", 16, -952, 120, function()
        editor:SetText("UPA-SPEAK-PROFILE:1\nID: MyCharacter\nName: My character\nParent: " .. S.db.profile
            .. "\nCharacter: " .. S.character .. "\n[Categories:Thanks]\n> You have my gratitude, {source}.")
        self.status:SetText("Choose a unique ID, edit the lines, then Save and Select.")
    end)
    Button(panel, "Edit / Export", 144, -952, 120, function() self:LoadEditor(S.db.profile) end)
    Button(panel, "Save and Select", 272, -952, 140, function()
        local id, profile, err = S:ParseProfile(editor:GetText())
        if not id then self.status:SetText(err); return end
        local ok, saveError = S:SaveProfile(id, profile)
        if not ok then self.status:SetText(saveError); return end
        S.db.profile = id
        self:Refresh()
        editor:ClearFocus()
        self.status:SetText("Saved " .. id .. " and selected it for this character.")
    end)
    Button(panel, "Delete saved", 420, -952, 130, function()
        local id = S.db.profile
        local ok, err = S:DeleteProfile(id)
        self.status:SetText(ok and ("Deleted " .. id .. ".") or err)
        self:Refresh()
    end)
    Label(panel, "Restricted public speech is shown locally. Hidden combat auras are never inspected.", 16, -1040, "GameFontDisableSmall")
    viewport:SetScript("OnShow", function() self:Refresh() end)
    self.category = Settings.RegisterCanvasLayoutCategory(viewport, S.title)
    Settings.RegisterAddOnCategory(self.category)
    self:Refresh()
    self:LoadEditor(S.db.profile)
end

function Options:Open()
    if InCombatLockdown() then
        S.openAfterCombat = true
        S:Print("Speech options will open after combat.")
        return
    end
    if not self.category then S:Print("Speech options are not ready yet."); return end
    Settings.OpenToCategory(self.category:GetID())
end
