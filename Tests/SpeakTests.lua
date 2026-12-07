-- Run from the addon folder: lua Tests\SpeakTests.lua
local passed = 0
local function Expect(message, condition)
    assert(condition, message)
    passed = passed + 1
end
local frames, timers, chat, notices = {}, {}, {}, {}
local now, combat, restricted, chatLocked, grouped, raid = 100, false, false, false, false, false
local dead, ghost, inside, secret = false, false, false, {}
local auraReads, auras = 0, {}
local Widget = {}
Widget.__index = Widget
local function NewWidget() return setmetatable({ scripts = {}, events = {} }, Widget) end
for _, method in ipairs({
    "SetPoint", "SetSize", "SetWidth", "SetHeight", "SetJustifyH", "SetFontObject", "SetAutoFocus",
    "SetNumeric", "SetMaxLetters", "SetMultiLine", "SetBackdrop", "SetBackdropColor",
    "HighlightText", "ClearFocus", "UpdateScrollChildRect",
}) do Widget[method] = function() end end
function Widget:SetText(value)
    self.text = value
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function Widget:GetText() return self.text or "" end
function Widget:SetChecked(value) self.checked = value end
function Widget:GetChecked() return self.checked end
function Widget:SetScrollChild(child) self.child = child end
function Widget:SetScript(key, callback) self.scripts[key] = callback end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:CreateFontString() return NewWidget() end
function CreateFrame(kind)
    local frame = NewWidget()
    if kind == "CheckButton" then frame.Text = NewWidget() end
    frames[#frames + 1] = frame
    return frame
end
function UIDropDownMenu_SetWidth() end
function UIDropDownMenu_SetText(frame, text) frame.text = text end
function UIDropDownMenu_Initialize(frame, callback) frame.menu = callback; callback() end
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton() end
Settings = {
    RegisterCanvasLayoutCategory = function() return { GetID = function() return 99 end } end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function() end,
}
SlashCmdList = {}
function GetTime() return now end
function InCombatLockdown() return combat end
function issecretvalue(value) return value == secret end
function UnitRace() return "Human", "Human" end
function UnitClass() return "Paladin", "PALADIN" end
function UnitLevel() return 30 end
function GetZoneText() return "Westfall" end
function GetNormalizedRealmName() return "Realm" end
function IsInGroup() return grouped end
function IsInRaid() return raid end
function UnitIsDeadOrGhost() return dead or ghost end
function IsInInstance() return inside, inside and "party" or "none" end
function GetInstanceInfo() return "The Deadmines", "party", nil, nil, nil, nil, nil, 36 end
local units = {
    player = { guid = "player-guid", name = "Tester-Realm", player = true },
    party1 = { guid = "friend-guid", name = "Friend-Realm", player = true },
}
function UnitExists(unit) return units[unit] ~= nil end
function UnitGUID(unit) return units[unit] and units[unit].guid end
function GetUnitName(unit) return units[unit] and units[unit].name end
function UnitIsPlayer(unit) return units[unit] and units[unit].player end
function UnitIsUnit(a, b) return UnitGUID(a) == UnitGUID(b) end
function UnitClassification(unit) return units[unit] and units[unit].classification end
C_Secrets = {
    ShouldAurasBeSecret = function() return restricted end,
    ShouldUnitIdentityBeSecret = function() return combat or restricted end,
}
AuraUtil = { ForEachAura = function(unit, filter, _, callback)
    assert(not combat and not restricted, "forbidden aura read")
    assert(unit == "player" and filter == "HELPFUL", "unexpected native aura scan")
    auraReads = auraReads + 1
    for _, aura in ipairs(auras) do callback(aura) end
end }
local spellNames = { [635] = "Holy Light", [20271] = "Judgement", [19740] = "Blessing of Might", [133] = "Fireball", [1126] = "Mark of the Wild" }
C_Spell = { GetSpellInfo = function(id)
    assert(id ~= secret, "secret spell lookup")
    return { name = spellNames[id] or ("Spell " .. tostring(id)) }
end }
C_QuestLog = { GetTitleForQuestID = function() return "The People's Militia" end }
C_ChatInfo = {
    InChatMessagingLockdown = function() return chatLocked end,
    SendChatMessage = function(text, channel)
        assert(not chatLocked, "blocked public chat attempt")
        chat[#chat + 1] = { text = text, channel = channel }
    end,
}
C_Timer = { After = function(delay, callback) timers[#timers + 1] = { time = now + delay, callback = callback } end }
local function Advance(seconds)
    now = now + seconds
    local pending = timers
    timers = {}
    for _, timer in ipairs(pending) do
        if timer.time <= now then timer.callback() else timers[#timers + 1] = timer end
    end
end
local function Fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

local ns = {}
for _, file in ipairs({ "Core.lua", "Profiles.lua", "DefaultProfiles.lua", "Engine.lua", "Native.lua", "Options.lua" }) do
    assert(loadfile(file))("UPATheyDoSpeakWithWords", ns)
end
local S, N = ns.Speak, ns.Native
function S:Print(message) notices[#notices + 1] = message end
Fire("ADDON_LOADED", "UPATheyDoSpeakWithWords")
Expect("standalone initialization exposes the global API and settings", UPA_Speak == S and S.db and ns.Options.category)
Expect("initialization and standard profiles report no errors", #notices == 0)
Expect("thank-yous start enabled without a cooldown setting", S.db.thanks and S.db.thanksCooldown == nil)
Expect("combat speech defaults off and ordinary speech defaults to 60 seconds", not S.db.combat and S.db.cooldown == 60)

local registered, opened = {}, 0
Expect("without the compartment yet, registration waits", S.pendingCompartment and not S.compartment)
AddonCompartmentFrame = { RegisterAddon = function(_, entry) registered[#registered + 1] = entry end }
Settings.OpenToCategory = function() opened = opened + 1 end
Fire("PLAYER_ENTERING_WORLD")
Fire("PLAYER_ENTERING_WORLD")
Expect("the minimap addon list gets one entry once it exists", #registered == 1 and registered[1].text == S.title
    and registered[1].icon:find("UPATheyDoSpeakWithWords\\assets\\Logo.png", 1, true) and not S.pendingCompartment)
registered[1].func()
Expect("clicking the entry opens the speech options", opened == 1)
Settings.OpenToCategory = function() end
AddonCompartmentFrame = nil

local function Reset()
    S.db = S:Copy(S.defaults)
    S.db.channel = "SAY"
    S.db.channels = {}
    S.pending, S.recent, S.lastEvents, S.bags, S.reported = {}, {}, {}, {}, {}
    S.lastSpeech = nil
    S.player, S.character, S.race, S.class = "Tester-Realm", "Tester-Realm", "Human", "PALADIN"
    chat, notices, timers, auras, auraReads = {}, {}, {}, {}, 0
    combat, restricted, chatLocked, grouped, raid, dead, ghost, inside = false, false, false, false, false, false, false, false
    N.initialized, N.seen, N.rares, N.wasDead, N.inGroup, N.instance = true, {}, {}, false, false, nil
    N.resurrectSource = nil
    units.target = nil
end

Reset()
local ok, err = S:RegisterProvider("TestPack", {
    TestVoice = { Parent = "HumanPaladin", Categories = { Thanks = { "A kindness, {source}." } } },
    TestChild = { Parent = "TestVoice", Events = { GREETING = { "Welcome, {target}." } } },
})
Expect("provider packs register inheritable profiles", ok and S.profiles.TestChild)
S.db.profile = "TestChild"
local lines = S:ResolveLines("BUFF_RECEIVED", S.events.BUFF_RECEIVED)
Expect("a character profile inherits its parent's category override", #lines == 1 and lines[1] == "A kindness, {source}.")
lines = S:ResolveLines("GREETING", S.events.GREETING)
Expect("character event overrides beat category lists", lines[1] == "Welcome, {target}.")
S.db.profile = "Default"
lines = S:ResolveLines("BUFF_RECEIVED", S.events.BUFF_RECEIVED)
Expect("class flavor precedes race flavor", lines[1]:find("Light", 1, true))
S.class = "WARRIOR"
lines = S:ResolveLines("BUFF_RECEIVED", S.events.BUFF_RECEIVED)
Expect("race flavor supplies a category the class does not override", lines[1] == "You have my thanks.")
S.race = "UnknownRace"
lines = S:ResolveLines("BUFF_RECEIVED", S.events.BUFF_RECEIVED)
Expect("default flavor supplies missing race/class categories", lines[1] == "My thanks, {source}.")
S:RegisterProfile("CharacterVoice", { Character = "Tester-Realm", Categories = { Thanks = { "A personal kindness." } } }, "TestPack")
units.player.name = "Tester"
S:UpdateIdentity()
lines = S:ResolveLines("BUFF_RECEIVED", S.events.BUFF_RECEIVED)
Expect("realm-qualified character profiles precede class/race even when the client returns a local name",
    S.character == "Tester-Realm" and lines[1] == "A personal kindness.")
S.db.profile = "TestVoice"
lines = S:ResolveLines("BUFF_RECEIVED", S.events.BUFF_RECEIVED)
Expect("an explicitly selected voice replaces the automatically matched character voice",
    lines[1] == "A kindness, {source}.")
S.profiles.CharacterVoice, S.owners.CharacterVoice = nil, nil
units.player.name = "Tester-Realm"
S:RegisterProfile("EventParent", { Events = { BUFF_RECEIVED = { "Parent event." } } }, "TestPack")
S:RegisterProfile("CategoryChild", { Parent = "EventParent", Categories = { Thanks = { "Child category." } } }, "TestPack")
S.db.profile = "CategoryChild"
lines = S:ResolveLines("BUFF_RECEIVED", S.events.BUFF_RECEIVED)
Expect("higher-priority character categories override lower-priority parent events", lines[1] == "Child category.")
ok = S:RegisterProvider("BadPack", { CycleA = { Parent = "CycleB" }, CycleB = { Parent = "CycleA" } })
Expect("inheritance cycles reject the entire provider transaction", not ok and not S.profiles.CycleA and not S.profiles.CycleB)
ok = S:RegisterProvider("Collision", { Default = { Name = "Replacement" } })
Expect("packs cannot overwrite profiles owned by another provider", not ok and S.profiles.Default.Name == "Warcraft RP")

Reset()
local exported = assert(S:ExportProfile("TestChild"))
local id, profile = S:ParseProfile(exported)
Expect("profile text round-trips inheritance and event overrides", id == "TestChild" and profile.Parent == "TestVoice" and profile.Events.GREETING[1] == "Welcome, {target}.")
id = S:ParseProfile("return { Parent = 'Default' }")
Expect("imports reject executable Lua", id == nil)
id = S:ParseProfile("UPA-SPEAK-PROFILE:1\nID: Bad\n[Categories:Thanks]\n> Hello\n[Categories:Thanks]\n> Again")
Expect("imports reject duplicate sections", id == nil)
ok = S:SaveProfile("SavedVoice", { Parent = "HumanPaladin", Events = { BUFF_RECEIVED = { "The winds favor {source}." } } })
Expect("custom personalities persist as SavedVariables data", ok and S.account.profiles.SavedVoice.Parent == "HumanPaladin")
Expect("malformed profile save requests report an error instead of throwing", not S:SaveProfile("Bad", nil))
Expect("saved profiles cannot inherit a missing profile", not S:SaveProfile("Bad", { Parent = "Missing" }))
S.db.profile = "SavedVoice"
S:SpeakEvent("BUFF_RECEIVED", { source = "Friend" })
Expect("saved character event text is used", chat[1].text == "The winds favor Friend.")
Expect("provider profiles cannot be deleted from the editor", not S:DeleteProfile("Default"))
Expect("custom profile deletion restores the default selection", S:DeleteProfile("SavedVoice") and S.db.profile == "Default" and not S.account.profiles.SavedVoice)

Reset()
S.db.profile = "TestVoice"
S.lastSpeech, S.lastEvents.BUFF_RECEIVED, S.lastEvents.RESURRECTED = now, now, now
S:SpeakEvent("BUFF_RECEIVED", { source = "One" })
S:SpeakEvent("BUFF_RECEIVED", { source = "Two" })
S:SpeakEvent("RESURRECTED", { source = "Three" })
Expect("every gratitude event bypasses global and per-event cooldowns", #chat == 3)
S.db.thanks = false
S:SpeakEvent("BUFF_RECEIVED", { source = "Four" })
Expect("the thanks toggle still disables gratitude", #chat == 3)
S.db.thanks, S.db.enabled = true, false
S:SpeakEvent("RESURRECTED", {})
Expect("the master enable disables even gratitude", #chat == 3)

Reset()
S.db.profile = "Silent"
S:SpeakEvent("QUEST_COMPLETED", {})
S:SpeakEvent("BUFF_RECEIVED", { source = "Friend" })
Expect("Silent suppresses ordinary events but keeps thank-yous", #chat == 1)
Reset()
S:SpeakEvent("QUEST_ACCEPTED", { quest = "A task" })
now = now + 59
S:SpeakEvent("LEVEL_UP", { level = 31 })
Expect("ordinary speech remains silent before the global cooldown boundary", #chat == 1)
now = now + 1
S:SpeakEvent("LEVEL_UP", { level = 31 })
Expect("ordinary speech becomes eligible at the exact global cooldown", #chat == 2)
now = now + 239
S:SpeakEvent("QUEST_ACCEPTED", {})
Expect("an event remains silent before its own cooldown boundary", #chat == 2)
now = now + 1
S:SpeakEvent("QUEST_ACCEPTED", {})
Expect("an event becomes eligible at its exact per-event cooldown", #chat == 3)
S.db.cooldown, S.db.eventCooldowns.QUEST_ACCEPTED = 0, 0
S:SpeakEvent("QUEST_ACCEPTED", {})
Expect("zero is a valid configured event/global cooldown", #chat == 4)

Reset()
S:SpeakEvent("QUEST_ACCEPTED", {})
now = now + 59.8
local queued, suppression = S:Trigger("LEVEL_UP", { level = 31 })
Advance(0.35)
Expect("integrations arriving during cooldown are discarded, not deferred across its expiry",
    not queued and suppression == "global cooldown" and #chat == 1)

Reset()
local pool, cycle = { "One", "Two", "Three" }, {}
for _ = 1, 3 do local line = S:NextLine(pool); cycle[line] = (cycle[line] or 0) + 1 end
Expect("shuffle bags exhaust every distinct line before repetition", cycle.One == 1 and cycle.Two == 1 and cycle.Three == 1)
local last = S.bags[table.concat(pool, "\030")].last
Expect("the next shuffle cycle avoids immediately repeating its last line", S:NextLine(pool) ~= last)
Expect("duplicate phrase text does not break randomization", S:NextLine({ "Only", "Only", "Only" }) == "Only" and S:NextLine({ "Only", "Only", "Only" }) == "Only")
Expect("variables use context and character values", S:Render("{source}, {player} greets you in {zone} at level {level}.", { source = "Friend" }) == "Friend, Tester-Realm greets you in Westfall at level 30.")
S:RegisterVariable("guild", function(context) return context.guild end)
Expect("providers can extend variables", S:Render("For {guild}.", { guild = "The Authority" }) == "For The Authority.")
Expect("unknown phrase variables report an error", not S:Render("{missing}", {}))
Expect("secret integration values are rejected before use", not S:Trigger("BUFF_RECEIVED", { source = secret }))
local longContext = S:NormalizeContext({ source = string.rep("a", 239) .. string.char(195, 169) })
Expect("context byte limits never split a UTF-8 character", longContext.source == string.rep("a", 239))
local rendered = S:Render("{source}.", { source = string.rep("a", 239) .. string.char(195, 169) })
Expect("rendered speech respects its 240-byte limit without splitting UTF-8", rendered == string.rep("a", 239))

Reset()
local context = { source = "Friend-Realm", sourceGUID = "friend-guid", spellId = 1126 }
S.db.profile = "TestVoice"
S:Trigger("BUFF_RECEIVED", context)
Expect("integration speech waits for native precedence", #chat == 0)
S:TriggerNative("BUFF_RECEIVED", context)
Advance(0.35)
Expect("native events cancel equivalent pending integrations", #chat == 1 and chat[1].text == "A kindness, Friend-Realm.")
S:Trigger("BUFF_RECEIVED", context)
Advance(0.35)
Expect("integrations arriving after the native event do not duplicate it", #chat == 1)
S:TriggerNative("BUFF_RECEIVED", context)
Expect("a genuinely new native event is not suppressed as a thank cooldown", #chat == 2)
now = now + 2
S:Trigger("BUFF_RECEIVED", { source = "Another", sourceGUID = "another-guid", spellId = 1126 })
Advance(0.35)
Expect("integration-only events still speak", #chat == 3)
ok = S:RegisterEventType("TREASURE_FOUND", { categories = { "RareFound" }, cooldown = 180 })
Expect("new events can be registered without modifying the engine", ok)

Reset()
S.db.channels.Thanks = "SELF"
S:SpeakEvent("BUFF_RECEIVED", { source = "Friend" })
Expect("SELF ONLY never sends a chat message", #chat == 0 and #notices == 1 and notices[1]:find("[Self]", 1, true))
S.db.channels.Thanks = "EMOTE"
S:SpeakEvent("BUFF_RECEIVED", { source = "Friend" })
Expect("EMOTE expresses the selected spoken line naturally", #chat == 1 and chat[1].channel == "EMOTE" and chat[1].text:find('says, "', 1, true) == 1)
chatLocked = true
S:SpeakEvent("BUFF_RECEIVED", { source = "Friend" })
Expect("restricted public chat is explicitly routed locally without a blocked call", #chat == 1 and #notices == 3)
chatLocked = false
S.db.channels.Thanks = "PARTY"
S:SpeakEvent("BUFF_RECEIVED", {})
Expect("party output without a party is explicitly local", #chat == 1)
grouped = true
S:SpeakEvent("BUFF_RECEIVED", {})
Expect("party output works in an actual party", #chat == 2 and chat[2].channel == "PARTY")

Reset()
auras = { { name = "Mark of the Wild", spellId = 1126, sourceUnit = "party1", auraInstanceID = 1, expirationTime = 500 } }
Fire("PLAYER_ENTERING_WORLD")
Expect("login buffs never trigger native thanks", #chat == 0 and auraReads == 1)
auras = {}
Fire("UNIT_AURA", "player")
auras = { { name = "Mark of the Wild", spellId = 1126, sourceUnit = "party1", auraInstanceID = 2, expirationTime = 600 } }
Fire("UNIT_AURA", "player")
Fire("UNIT_AURA", "player")
Expect("new observed buffs thank once despite repeated aura notifications", #chat == 1)
auras[1].expirationTime = 700
Fire("UNIT_AURA", "player")
Expect("an observed buff refresh is a new native event with no cooldown", #chat == 2)
auras[2] = { name = "Spell 1459", spellId = 1459, sourceUnit = "player", auraInstanceID = 3 }
Fire("UNIT_AURA", "player")
Expect("native detection never thanks for self-buffs", #chat == 2)
local reads = auraReads
combat = true
Fire("PLAYER_REGEN_DISABLED")
Fire("UNIT_AURA", "player")
Expect("native combat handling never reads protected auras", auraReads == reads and #chat == 2)
combat, restricted = false, true
Fire("PLAYER_REGEN_ENABLED")
Fire("UNIT_AURA", "player")
Expect("aura restrictions remain respected after combat ends", auraReads == reads)
restricted = false
auras[1].expirationTime = 900
Fire("UNIT_AURA", "player")
Expect("the first permitted snapshot is re-primed without replaying thanks", auraReads > reads and #chat == 2)

Reset()
N:BuildSpellMap()
Fire("PLAYER_DEAD")
ghost = true
Fire("PLAYER_ALIVE")
Expect("releasing as a ghost is not a resurrection", #chat == 1)
Fire("RESURRECT_REQUEST", "Healer-Realm")
ghost = false
Fire("PLAYER_UNGHOST")
Fire("PLAYER_ALIVE")
Expect("a genuine resurrection thanks once without the global cooldown blocking it", #chat == 2)
Reset()
S.db.cooldown, S.db.eventCooldowns.QUEST_ACCEPTED, S.db.eventCooldowns.QUEST_COMPLETED = 0, 0, 0
S.db.profile = "TestChild"
Fire("QUEST_ACCEPTED", 123)
Fire("QUEST_TURNED_IN", 123)
Fire("PLAYER_LEVEL_UP", 31)
Expect("native quests and level-up work without other addons", #chat == 3)
Reset()
S.db.combat = true
S.db.cooldown = 0
N:BuildSpellMap()
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 20271)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast2", 635)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast3", 133)
Expect("native spell classification emits one semantic event per cast", #chat == 3 and S.lastEvents.JUDGEMENT_CAST and S.lastEvents.HEAL_CAST and S.lastEvents.SPELL_CAST)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast4", secret)
Expect("restricted spell identifiers are not inspected", #chat == 3)
Reset()
S.db.cooldown = 0
grouped = true
Fire("GROUP_ROSTER_UPDATE")
Fire("GROUP_ROSTER_UPDATE")
grouped = false
Fire("GROUP_ROSTER_UPDATE")
inside = true
Fire("ZONE_CHANGED_NEW_AREA")
Fire("ZONE_CHANGED_NEW_AREA")
units.target = { guid = "rare-guid", name = "Old Murk-Eye", classification = "rare" }
Fire("PLAYER_TARGET_CHANGED")
Fire("PLAYER_TARGET_CHANGED")
Expect("party, dungeon and rare transitions do not repeat on unchanged native notifications", #chat == 4)

Reset()
ns.Options:Refresh()
ns.Options.checks.thanks:SetChecked(false)
ns.Options.checks.thanks.scripts.OnClick(ns.Options.checks.thanks)
Expect("native settings controls save the thank-you toggle", not S.db.thanks)
ns.Options.editor:SetText("UPA-SPEAK-PROFILE:1\nID: EditorVoice\nParent: HumanPaladin\n[Categories:Thanks]\n> My thanks, {source}.")
for _, frame in ipairs(frames) do
    if frame.text == "Save and Select" then frame.scripts.OnClick() end
end
Expect("the profile editor imports, persists and selects a character voice", S.db.profile == "EditorVoice" and S.account.profiles.EditorVoice)
for _, dropdown in ipairs(ns.Options.dropdowns) do dropdown.menu() end
print("UPA Speak tests passed: " .. passed)
