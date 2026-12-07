UPA THEY DO SPEAK WITH WORDS
==========================

A shared character voice for UPA addons. Warcraft roleplay is the default;
UPA Park Authority is an explicitly selected alternative. No other addon is
required. This addon does not modify the WoW client.

INSTALLATION AND SETTINGS
-------------------------

Keep this folder named UPATheyDoSpeakWithWords under Interface\AddOns.
Restart WoW to discover a newly installed addon, enable it in the AddOns list,
then open /upaspeak, Options > AddOns > UPA They Do Speak With Words, or its
entry in the addon list under the minimap.

Speech and thank-yous start enabled. Combat/spell speech starts disabled.
Quest and dungeon speech start enabled. The general cooldown is 60 seconds.
Thank-you events (BUFF_RECEIVED and RESURRECTED) bypass EVERY speech cooldown;
there is deliberately no Thanks Cooldown setting. The master enable and
thank-you toggle still apply. A thank-you also postpones ordinary chatter.
Equivalent duplicate notifications are not separate thank-you events.

Channels are configurable per speech category: SAY, PARTY, EMOTE or SELF ONLY.
Thanks defaults to SAY, greetings/farewells to SAY, dungeon entry to PARTY,
and other categories to SELF ONLY. EMOTE expresses the selected spoken line as
an emote: says, "Your line." Party output requires a non-raid party. Public
chat restrictions or an unavailable party channel produce an explicit notice
and display the reaction locally, rather than attempting a blocked chat call.

The Silent profile permits only thank-you events. Warcraft RP automatically
uses your race and class. The profile selector chooses a character override;
it does not lock you out of race/class fallbacks.

NATIVE EVENTS AND CLIENT LIMITS
-------------------------------

Installed alone, the addon detects newly received player buffs, your successful
spell casts, resurrection, quest acceptance/turn-in, level-up, death, rare
targets/nameplates, dungeon/raid entry, combat transitions and party changes.
GREETING and FAREWELL are integration/manual events: it does not greet every
player who passes by. Try /upaspeak event GREETING to request a normal,
cooldown-governed greeting.

The addon never reads combat auras or auras marked secret. Existing login
buffs and the first snapshot after restrictions end are baselines, not new
buffs. Consequently it cannot thank for buffs the client never permits it to
observe. It does not guess a source, inspect protected combat data, or replay
those buffs after combat. Non-secret cast events can still provide spell
flavor when Combat Speech is enabled. A resurrection without an observable
caster uses a generic expression of thanks.

Native buff detection accepts helpful auras from other identifiable players,
not self-buffs, NPC buffs or unknown sources. An unchanged aura snapshot never
creates a duplicate; an observed reapplication/refresh can be a new event.
Several genuinely different buffs can produce several thank-yous: this is
intentional under the no-cooldown thank-you policy.

Supported events and default per-event cooldowns (seconds):
  BUFF_RECEIVED       0 (always exempt)
  BUFF_CAST         180
  RESURRECTED          0 (always exempt)
  QUEST_ACCEPTED    300
  QUEST_COMPLETED   300
  LEVEL_UP          300
  PLAYER_DIED       600
  RARE_FOUND        180
  DUNGEON_ENTERED   300
  COMBAT_START      120
  COMBAT_END        120
  SPELL_CAST       120
  BLESSING_CAST     180
  JUDGEMENT_CAST    120
  HEAL_CAST        180
  GREETING         120
  FAREWELL         120
  PARTY_JOINED     120
  PARTY_LEFT       120

Specific spell events replace, rather than accompany, generic SPELL_CAST.
Cooldown-suppressed events are discarded, never queued for later chatter.

PROFILES
--------

Resolution order:
  Selected character profile and its explicit parents
  Matching Character = "Name-Realm" profile (when no override is selected)
  Matching race/class combination
  Class
  Race
  Default

The Default profile is always last, including when named as a parent.
At the same profile priority, an Events entry overrides category lists. A
higher-priority category override still beats a lower-priority event override.
Otherwise each mapped
category inherits its most specific available list. Multiple categories may
contribute lines. Phrase pools use shuffle bags: every distinct line is used
before the pool repeats, and consecutive cycles avoid an immediate repeat.

If multiple packs match the same character automatically, the first profile ID
alphabetically wins; select a profile explicitly to choose a different one.
Standard profiles cover Classic races/classes, HumanPaladin and DwarfHunter,
plus Warcraft RP (Default), Silent and UPA Park Authority (ParkAuthority).
Packs can add races/classes, character identities and profiles without changing
the engine. Conflicting IDs and inheritance cycles are rejected.

Create/edit/import/export profiles in the settings editor. Profiles are stored
account-wide in UPASpeakDB; selections and settings are per-character in
UPASpeakCharDB. Built-in/provider profiles are read-only in the editor: export
one, change its ID, and Save and Select to create your own copy.

Portable profile text is DATA, never executable Lua:

UPA-SPEAK-PROFILE:1
ID: StevenSkyborne
Name: Steven Skyborne
Parent: HumanPaladin
[Events:BUFF_RECEIVED]
> The winds favor you, {source}.
> You have my thanks.
> May the skies remember this kindness.
[Events:JUDGEMENT_CAST]
> The horizon bears witness.
> Judgment descends.
> The skies deliver their verdict.

Use [Categories:Thanks] to override a category instead of a specific event.
Optional headers before the sections: Race, Class (uppercase class token),
Character (full Name-Realm), and Mode: Silent. Each phrase starts with "> ".
Limits: 64 KB imported text, 100 lines per list, 220 bytes per phrase.
Imports reject unknown fields, duplicate sections and executable syntax.
Provider profiles use the equivalent Lua data tables described below.

Variables: {source}, {target}, {player}, {spell}, {zone}, {quest}, {level}.
Missing optional source/target use "friend"; a missing spell/quest uses
"this spell"/"our task". Unknown variables or failed extension resolvers are
reported rather than sent as broken text. Context strips chat control markup.
Rendered speech is limited to 240 bytes without splitting UTF-8 characters.

PROFILE PACK ADDONS
-------------------

WoW cannot scan arbitrary directories at runtime. A profile pack is a regular
standalone addon that declares this addon as a dependency.

Example MyUPAVoicePack.toc:
  ## Interface: 16001
  ## Title: My UPA Voice Pack
  ## Dependencies: UPATheyDoSpeakWithWords
  ## AllowLoadGameType: camelot
  Profiles.lua

Example Profiles.lua:
  UPA_Speak:RegisterProvider("MyVoicePack", {
      StevenSkyborne = {
          Name = "Steven Skyborne",
          Parent = "HumanPaladin",
          Events = {
              BUFF_RECEIVED = {
                  "The winds favor you, {source}.",
                  "You have my thanks.",
              },
          },
      },
  })

Profile parents may be supplied by another loaded pack. Include that pack in
your own Dependencies when required. Missing parents are reported at use.
The engine does not execute imported text or load arbitrary files.

INTEGRATION API
---------------

  UPA_Speak:Trigger("BUFF_RECEIVED", {
      source = "Caster-Realm",
      sourceGUID = casterGUID,
      spellId = spellID,
      spell = spellName,
      auraInstanceID = auraInstanceID,
  })

Context is optional, with at most 32 scalar fields. source/target are display
names, NOT unit tokens; include sourceGUID/targetGUID and stable IDs when
available. questId, unitGUID, instanceID, level and optional eventId can
distinguish equivalent notifications. Never supply secret values.

Native notifications take precedence over equivalent integrations arriving
in the same event burst. Integrations wait 0.35 seconds for a native event;
equivalent notifications are deduplicated within a one-second window. Native
events use their own aura/transition identity tracking, not a thank cooldown.
Trigger returns true,"queued" or false,reason. Do not send a fallback because
the engine deliberately suppresses a reaction; only fall back if it is absent:

  if UPA_Speak then
      UPA_Speak:Trigger("BUFF_RECEIVED", context)
  else
      DoEmote("THANK", casterName)
  end

UPA Magic Word is integrated this way and has an OptionalDeps entry. Its old
thank checkbox/rate limit only controls the fallback without this addon.
It contains no personality phrases. UPA Speak owns all dialogue decisions.

Extensions can register new semantic events and variables:
  UPA_Speak:RegisterEventType("TREASURE_FOUND", {
      categories = { "RareFound" }, cooldown = 180,
  })
  UPA_Speak:RegisterVariable("guild", function(context)
      return context.guild
  end)

Event groups may be combat, quest or dungeon to honor the corresponding
toggle. thanks=true is reserved for intentional always-on gratitude events.
Native detection and the integration API use the same profile/output engine.

VALIDATION
----------

Tests are not loaded by the addon. Run from this directory:
  lua Tests\SpeakTests.lua

They use mocked WoW APIs; actual client UI and public-channel behavior still
require an in-game check. No test sends a real chat message.
