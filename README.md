# Warlock HUD

A configurable HUD for Warlocks in **World of Warcraft: Forever**. It keeps
target effects, cooldowns, buffs, procs, and Soul Shards visible without opening
other panels.

## First-run setup

Getting Started opens after login when combat is over while setup is incomplete.
Choose **Basic** for the essential combat HUD with secondary windows initially
hidden, or **Advanced** for Multi-Target DoTs, predicted damage, personal threat,
and the summon request queue. Both choices are presets for the current profile:
every feature remains available in Settings. The completion screen points to
`/whud`, Edit Mode, and profile sharing.

Reopen the choices from **General → Getting Started → Reopen Welcome & Setup**.
On an existing profile or a manual reopen, applying a preset asks for
confirmation and changes only its listed settings in the current profile.
Other profiles and saved positions remain in place. Existing installations
see Getting Started on their first 1.0.0 launch. Showing or closing the window
does not change their settings; the welcome returns on a later login until
setup is completed.

![Getting Started setup choices](screenshots/whud_options_0_welcome.png)

### HUD in play

![Warlock HUD with its live icon rows](screenshots/whud-ui-1-slim.jpg)

The live HUD shows only slots that are enabled and relevant to your character.
Target DoTs and buffs use their normal in-game colors and countdowns.

### All bars demo

![Warlock HUD with all bars shown in demo mode](screenshots/whud-ui-2-demo-all.jpg)

The demo labels **Consumes**, **Buffs**, **Procs**, **Target DoTs**, **Utility**, and **Soul
Shards** at their on-screen positions. It shows inactive and disabled icon slots
so you can see the full layout before choosing what to track. Open it from
**Overview → Test all HUD bars** and close it with **End HUD test**.

## Features

| Display | What it tracks |
| --- | --- |
| Main row | Corruption, Immolate, Siphon Life, Banes, Curses, Drain spells, and Demonic Brand when talented. Banes, Curses, and Drains each share an icon slot. Active target effects show a native countdown, with optional decimals near expiration. Brand also shows Blizzard's native application count. |
| Multi-Target DoTs (optional) | Up to 16 view-only rows drawn from available nameplates, your current target, and group target tokens, plus grey last-seen rows for mobs with readable GUIDs and active estimated DoTs. Live rows have native slots for your tracked effects, including Demonic Brand when talented and enabled in Target DoTs settings. Brand shows a native countdown and application count. Mobs with confirmed group threat, mobs targeting someone in your group, or a safely verified player effect appear; a group member selecting an idle mob is not enough, and matching tokens are deduplicated by identity. Each live row has the mob's portrait, any assigned raid marker, a name with threat beneath it, right-aligned DoT icons, and a separate health bar with current HP and percent. A 20% health tick appears when the execute marker is enabled, with a slim gold accent when selected. Target through world nameplates or Tab. New standalone profiles enable the window by default; the first-run Basic preset hides it, and an existing off choice stays off. Use `/whud mtd` to open or close it outside combat. Outside combat, drag the title to move it or the lower-right grip to resize it. Shorter windows keep fixed row spacing and show a scroll bar when needed. Settings can hide it outside combat, adjust transparency, and set its scale on the Multi-Target DoTs page. Moving and resizing are unavailable during combat. |
| Cooldown row | Healthstone, Soulstone, Fear, Banish, Death Coil, Shadow Ward, Conflagrate when learned, available racial abilities, pet abilities, and an optional flashing Sense Demons reminder when no demon or active Demonic Sacrifice is confirmed. Cooldowns show Blizzard-native countdown text in whole seconds and minute:second format. Conflagrate pulses while your Immolate is active on the current target. |
| Consumes row | Well Fed plus optional Flask of Supreme Power, Arcane Elixir family, Shadow Power, Greater Firepower, Mageblood family, and Wizard Oil or Firestone tracking. Aura effects use native countdowns. Firestone shows remaining time when the client exposes it; Wizard Oil has no HUD timer. The missing-enchant reminder is labeled Weapon Buff. Each category has its own tracking and reminder choice. The row has its own position, icon size, visibility, and color settings. |
| Buff row | Demon Armor / Demon Skin, Fortitude, Mark or Gift of the Wild, Intellect, Spirit, Kings, Salvation, Thorns, Demonic Sacrifice, Soul Link, and Unending Breath. Active buffs show colored icons with native countdowns when available; a setting reverses active and missing colors. Soul Link reminds when known, a demon is present, and its buff is confirmed missing. Thorns follows the same Druid-aware missing-buff reminder and active-buff formatting as Mark of the Wild. Unending Breath appears at the right end only while active. Visible buffs pack left to right. |
| Proc row | Power Infusion, Nightfall, Decimation, and Soul Harvest appear only while active, with a pulsing glow and native countdown. |
| Soul Shards | A separate icon near the Player Frame shows your shard count. It flashes red at or below the low warning threshold (default 4), or yellow at or above the high threshold (default 24) or when shards occupy regular bags alongside an equipped Soul Bag. Clicking the icon permanently destroys one shard from a regular bag; it does not run automatically. Each click stops if the total shard count is at your configured minimum (8 by default), the only shards left are in Soul Bags, or deletion is unavailable. Shards cannot be destroyed in combat, and you must clear your cursor first. |
| Nameplates | Copper ticks mark 20% and 35% health on attackable enemies' health bars. Each marker can be enabled independently; the same settings also control the target health bar and Multi-Target rows. |
| Stones | A Soulstone recipient label centered below the Utility row only while the aura is confirmed active; details and a Healthstone distribution list are on the Stones settings page. |

### How Warlock HUD differs from WarlockToolsForever

Both addons are for Warlocks in WoW: Forever and cover DoT tracking, Soul Shards,
stones, and announcements. Warlock HUD centers on a configurable, Blizzard-native
combat HUD, with multi-target health, threat, and estimated DoT damage, plus group
assignments, a summon request queue, profile sharing, and Edit Mode positioning.

[WarlockToolsForever](https://github.com/jbedworth/WarlockToolsForever) offers
clickable Soulstone and Healthstone tools, configurable announcement messages,
and a Fear/Banish control bar. Its README says its multi-mob DoT tracker,
nameplate dots, control bar, and predictive DoT damage use Dyre's Toolkit's
shared engines; its Soul Shards, Stones, and announcements still work without
that toolkit. The addons have different shard cleanup behavior: Warlock HUD
destroys one regular-bag shard per deliberate icon click, while
WarlockToolsForever describes automatic deletion of newly created shards above
its limit when the game permits it. Choose based on the workflow and features
you want; this comparison describes documented features, not an in-game test.

Live Multi-Target rows show an approximate remaining DoT total next to HP and
percent. Colored segments compare Corruption, Bane of Agony, Siphon Life, and
Immolate against the mob's full health bar. The portrait pulses red when the
estimate exceeds current health. A grey last-seen row retains the last available
HP, health-bar fill, portrait, and estimated active DoT icons while its remaining
damage estimate continues to decrease.

Live rows can also show your personal threat as a small dot and LOW (green),
MED (yellow), or HIGH (red). A grey dash means the client did not provide a
readable status; it does not mean low threat. This is a category, not a threat
percentage. Use **Multi-Target DoTs → Show Threat Indicator** to turn it off for
the current profile. The choice is included in profile sharing. Last-seen rows
always show a grey dash, and confirmed dead mobs clear promptly.
Predicted damage can be turned off independently under **Multi-Target DoTs → Show
predicted DoT damage**.

![Multi-Target DoTs tracking three mobs](screenshots/warlock_hud_mtd_overview.png)

![Multi-Target DoTs with a portrait warning](screenshots/warlock_hud_mtd.png)

Main row icons fade when there is no attackable target and turn red when the target
is out of range. Demon Armor / Demon Skin and Well Fed have missing-buff reminders.
The Buffs row keeps its left edge where you placed it as icons appear or disappear.
The HUD checks known spells and talents when deciding which icons to show.
On Tracked Auras, the Target DoT color toggle reverses the main row's active
and missing colors. The default is colored when active and grey when missing.
The Buffs page has its own color toggle. Missing-buff reminders still pulse red.
General has separate out-of-combat visibility switches for Target DoTs, Utility,
Consumes, Buffs, Procs, and Soul Shards. Hidden rows appear in combat and Edit Mode.
The Sharing page exports or imports selected profile sections as a copyable code.
Import previews the selected sections and asks for confirmation. The About page
can reset addon settings to defaults after confirmation.

### Multi-Target tracker limitations

- The window cannot be toggled, moved, or resized during combat. Its native DoT
  aura widgets make the window protected; the Forever client confirmed this in
  the copyable trace. Open it with `/whud mtd` and set its position and size
  before a pull.
- The window is view-only. Select enemies with world nameplates or Tab.
- It shows at most 16 mobs that the client exposes through nameplates or
  player, party, and raid target tokens, plus last-seen rows for previously
  tracked mobs. A new mob needs a live token before it can be listed.
- A grey row's HP, health-bar fill, and portrait are snapshots. It has no
  native aura countdowns, raid marker, or lethal portrait pulse until a live
  token returns. Unreadable snapshots fall back to a DoT estimate and generic
  portrait.
  It clears at combat end, when its estimated DoTs expire, or when the client
  confirms the mob died.
- Forever returned readable personal threat statuses for target and nameplate
  tokens in solo combat testing. Other token types can return unavailable or
  restricted data, which the indicator shows as a grey dash. Group combat
  token behavior still needs in-game testing.
- Last-seen tracking requires a readable GUID before the token disappears.
  Client restrictions can prevent that. Live and grey rows share the 16-row
  limit. An evade clears a DoT estimate only if reported for a tracked unit.
- DoT damage is approximate. It can differ because of critical hits, resists,
  damage modifiers, early aura removal, and Immolate's separate direct hit.

### Known Forever issue: Soul Link below level 30

Extra talent points can make Soul Link castable before level 30. At level 25,
casting it consumed mana but applied no detectable buff to the player or pet,
with both a Voidwalker and a Succubus tested. The HUD therefore continues to
flash the missing Soul Link reminder. Active Soul Link behavior still needs an
in-game check at level 30; the addon should clear the reminder when the aura
actually appears.

Grimoire has its own cast bar (settings page Cast Bar): size, texture, colours,
border, spell icon, spell name and timer text, spark and latency, placed with
`/grim move` or Edit Mode. It can hide the game's and EllesmereUI's player cast
bars. Channel tick marks and the Wrack guide draw on it (on EllesmereUI's or the
game's cast bar when it is off); [docs/WRACK.md](docs/WRACK.md) explains every
Wrack mark. With a wand equipped, Shift+Right-click
a living enemy in the game world to target it and start Shoot. Ordinary
right-click keeps its usual behavior. `/whwand` reports the wand binding state.

After training, the addon warns in your chat window when a direct spell button
on an action bar uses a lower rank than the highest rank you know. It checks
again when your spells or action buttons change, and warns after every
successful lower-rank cast from a macro or the spellbook too.
The addon also remembers the spells and ranks of each demon you summon. At a
demon trainer's merchant window, grimoires already known by the relevant demon
show a red outline around their icons. Missing grimoires that are available
show green. A lower unlearned rank shows yellow when a higher usable rank is
also for sale. Grimoires for a pet that has not been scanned show grey when you
meet their level requirement. The tooltip
also explains known or unscanned status. Summon each demon once to build its
record. Records are saved per character.

The addon can announce Ritual of Summoning, a Soulstone cast, and a completed
Healthstone trade. Soulstone announcements go to party, raid, or instance chat
when grouped. Summon and trade notices can be sent to group chat or shown only
in your own chat window.

The **Summons** page configures the summon request queue and its window scale. A current group member
can type `123`, `sum`, or `summ` by default in party, raid, instance chat, or a
whisper to open the separate queue window. Each row shows its wait time, a
Summon button, and an X to remove the request. The window can be moved, resized,
scaled from 50% to 100%, or opened with `/whub summons` (also `/whub summonqueue`). **Announce** invites requests in the
current group channel. A request stays queued after clicking Summon and clears
when the player arrives nearby. The summon and availability announcements show
your current Soul Shard count when the client provides it. **Test requests**
on the Summons page, or `/whub summonqueue demo`, opens a sample list for layout
checks and screenshots without sending chat or casting a summon.

The **General** settings page has **Demo all HUD bars**, which temporarily
overlays every icon slot at its on-screen HUD position, including disabled or
inactive buffs and procs. Each bar is labeled. Use **End HUD test** to close it. The demo does not
change live aura tracking.

Warlock HUD runs by default on Warlocks and can be turned on or off per character
under **General**. The **Stones** page controls Soulstone status, Healthstone
distribution tracking, and optional automatic placement in an empty trade with
a current group member. You must press Accept yourself. A supplied entry means
a completed trade was recorded; it does not establish current possession.
Soulstone details appear on the Stones page only when a safe aura observation
confirms the buff is active. Countdowns may be stale during combat.
`/whub stones` lists supplied players. `/whub trace` opens a copyable debug
window with Trade, Soulstone, and Summon recording buttons.
The trace window also has an Assignments recording button and a Sync State
button for investigating group assignment messages on each client.

## Install

Place the files in this folder, keeping the folder name **`Warlock_Hud`** so it
matches `Warlock_Hud.toc`:

```text
World of Warcraft/_classic_beta_/Interface/AddOns/Warlock_Hud/
```

Enable **Warlock HUD** in the game's AddOns list, then enter the game or use
`/reload` after updating the files. There is no build step.
If you use `/reload` during combat, the HUD waits until combat ends before it
loads, because its native aura frames cannot be built safely in combat.

For a packaged download, use the ZIP attached to the latest GitHub Release.
It already contains the `Warlock_Hud` folder. Pushes to `main` also produce a
downloadable ZIP in the repository's Actions artifacts.

## Configure

Open the AddOns settings or type **`/whub`** (also **`/whud`**). Settings include
icon-size sliders with one-pixel step buttons, icon visibility, drag-to-reorder controls, notification choices,
lower-rank warning toggles, independent 20% and 35% health markers,
Soul Shard minimum and warning thresholds, and profiles. Move each row and the Soul Shards icon in Edit
Mode; they snap to the grid. Profiles save the layout and can switch with your
active talent spec. The Profiles page validates names as you type and confirms
deletion of a profile.

Settings save as soon as they change. Layout changes update the HUD immediately
when the client allows a rebuild; otherwise the HUD updates after combat or can
be retried from the settings footer when safe.
Row and page reset actions restore the current profile's settings while keeping
its Edit Mode positions. Page resets ask for confirmation.

### Settings pages

The screenshots below show the available controls. **About** shows the loaded
addon and interface versions.

<details>
<summary>About</summary>

Quick links open Getting started, Edit Mode, the full HUD test, and Share
Settings. Your Setup summarizes the current profile and feature state.

![About page and quick actions](screenshots/whud_options_1_main.png)

</details>

<details>
<summary>General</summary>

Enable Warlock HUD for this character, reopen Getting Started, and start the
temporary on-screen demo of every HUD bar. Choose whether each HUD row shows
out of combat.

![General settings](screenshots/whud_options_2_general.png)

</details>

<details>
<summary>Rows & Layout</summary>

Set Target DoT and Utility icon sizes, reorder or hide slots, and toggle the
nameplate 20% marker.

![Rows and Layout settings](screenshots/whud_options_3_rows_and_layouts.png)

</details>

<details>
<summary>Tracked Auras</summary>

Choose eligible Corruption, Immolate, Siphon Life, Bane, Curse, Drain, and Fear
auras. Set whether active Target DoTs appear in color or grey. The milliseconds
toggle controls native countdowns in both Target DoTs and Multi-Target DoTs and
is saved per profile.

![Tracked Auras settings](screenshots/whud_options_4_tracked_auras.png)

</details>

<details>
<summary>Assignments</summary>

Use the **Assignments** settings page to set the window scale and open Group
Assignments. The movable, resizable window offers Curse, Bane, Fear/Banish raid
marker, and Soulstone target choices for each Warlock in your group, or yourself
while solo. `/whud assignments` opens the same window. Drag the lower-right
corner to resize it, or press **Compact** for a roster-sized list of names and
assignment icons. Press **Expand** to edit the choices again. Group assignments
survive `/reload` for the current roster; solo login starts with assignments
unset. Group assignments clear when the group disbands. **Clear Assignments**
resets Curse, Bane, Fear/Banish, and Soulstone choices for every Warlock shown.
Multiple Warlocks may choose the same Soulstone target. Anyone using the addon
can assign spells. The chosen Curse or Bane appears as your idle HUD image and
sets its range check. A different successful Curse or Bane cast gives a short
local warning. The window never casts spells. The Announce button shows its
party, raid, or instance destination and sends the current assignments there
only when clicked. You can also use `/whud announceassignments`.

Choose one raid marker, such as **Star**, for a Warlock's Fear/Banish target.
Compact view shows the marker. This records who handles a marked target; it does
not place the raid marker for you. The Assignments page controls the window
scale from 50% to 100%.

When your assigned Soulstone target is confirmed missing the buff and your
Soulstone is ready, its Utility icon pulses red. An unknown aura state does not
trigger the reminder.

![Curse and Bane assignments](screenshots/assigned_main_screen.png)

The compact view keeps the roster and assigned spell icons visible during play.

![Compact assignments](screenshots/assigned_mini_screen.png)

A wrong cast highlights its HUD slot until the assigned spell is cast, the
target changes, or the assignment changes.

![Wrong Curse and Bane highlights on the HUD](screenshots/assigned_hud_wrong_curse_cast.png)

</details>

<details>
<summary>Raid Tools</summary>

The **Raid Tools** settings page (Group section) picks your raid curse. It is
the same choice as the Curse column in Group Assignments. While your assigned
curse is missing on an enemy target, the HUD's Curse slot turns red and pulses.
Your own curse covers the warning. When another Warlock already has the same
curse on the target, the slot shows it with a teal border and **OTHER**. By
default the warning shows only in combat and in a group.

Banish and Fear timers show a bar for your current Banish and Fear target with
its raid marker. The bar turns red, pulses, and plays a local warning before it
ends. Timers use your spell rank's duration. When the client lets addons read
the combat log, resists and early breaks are shown too. Otherwise the bar shows
when the effect should end. **Test timers** or `/whud cctest` shows sample bars;
`/whud ccstatus` reports what the tools can see.
</details>

<details>
<summary>Multi-Target DoTs</summary>

Enable the view-only tracker, set its out-of-combat visibility, choose threat,
damage, and DoT icon visibility, and adjust its size, position, transparency,
and window scale.

![Multi-Target DoTs settings](screenshots/whud_options_5_multi_target_dots.png)

</details>

<details>
<summary>Consumes</summary>

Choose tracked consumables, reorder and hide their icons, set missing reminders,
and adjust active and missing colors. Weapon enchant reminders use the general
**Weapon Buff** label.

![Consumes settings](screenshots/whud_options_6_consumes.png)

</details>

<details>
<summary>Buffs</summary>

Size, reorder, or hide buff slots. Choose active versus missing icon colors.
The page also explains group buff reminders.

![Buff settings](screenshots/whud_options_7_buffs.png)

</details>

<details>
<summary>Procs</summary>

Size and arrange the Power Infusion, Nightfall, Decimation, and Soul Harvest
slots. These icons appear in the live HUD only while their procs are active.
Decimation tracks the 10-second player buff (spell 440873), triggered by the
Decimation talent (spell 440870). Soul Harvest tracks the active 10-second buff
(spell 1242853) granted when a target dies under your Drain Soul.

![Proc settings](screenshots/whud_options_8_procs.png)

</details>

<details>
<summary>Soul Shards</summary>

Set the shard icon size, deletion reserve, red and yellow warning thresholds,
and optional Soul Bag overflow warning.

![Soul Shards settings](screenshots/whud_options_9_soul_shards.png)

</details>

<details>
<summary>Stones</summary>

Configure the Soulstone tracker, Healthstone trade records, automatic placement
for group members, and the supplied-player list.

![Stones settings](screenshots/whud_options_10_stones.png)

</details>

<details>
<summary>Summons</summary>

Set request keywords and accepted chat sources, enable nearby removal, and
open or preview the summon queue window.

![Summons settings](screenshots/whud_options_11_summons.png)

![Summon request window](screenshots/whud_summon_window.png)

</details>

<details>
<summary>Notifications</summary>

Choose summon, Soulstone, and completed Healthstone trade notices and where
eligible notices are sent.

![Notification settings](screenshots/whud_options_12_notifications.png)

</details>

<details>
<summary>Fonts</summary>

Choose the built-in HUD and Multi-Target fonts, then adjust text and timer
sizes.

![Fonts settings](screenshots/whud_options_13_fonts.png)

</details>

<details>
<summary>Profiles</summary>

Choose, copy, rename, or delete profiles, and optionally assign them to dual
specs. The summary shows enabled slots and row sizes. **Copy** starts with the
current profile name and adds a duplicate suffix when clicked.

![Profile settings](screenshots/whud_options_14_profiles.png)

</details>

<details>
<summary>Share Settings</summary>

Select profile sections to export, preview an import, and confirm which
sections to merge or which profiles to add.

![Share Settings page](screenshots/whud_options_15_share_settings.png)

</details>

The addon prints its version and the settings command in chat when it loads.
For a one-time diagnostic snapshot, use `/whub debug`. It prints the active
profile, configured rows and tracked spell IDs, target/range status when safe,
and aura-tracker initialization without reading aura data.
Live Multi-Target rows show each mob's current HP, health percent, and remaining
DoT estimate on their top line. Grey rows show last-seen HP and percent.
`/whub dotdebug` hides or restores the live DoT number. The header
keeps the target count.
`/whub dotsnapshot` writes the per-spell estimates to the copyable trace.
The trace window also has **DoT Ratios** and **DoT Snapshot** buttons.
Protected combat health remains visible in each mob row but is omitted from
trace text.

## Development

The `.toc` file defines the addon version and Lua load order. Edit the Lua files
directly and use `/reload` in game to test changes. The game stores profiles in
`WarlockHudDB` as a SavedVariable.

### CurseForge releases

The tag workflow builds `Warlock_Hud-vX.Y.Z.zip`, publishes the GitHub Release,
then uploads that exact ZIP to CurseForge project `1727219` for Warcraft Forever
`1.60.1`. This keeps the filename and contents consistent across both sites.
The upload uses the matching file in `releases/` as its changelog, or
`CHANGELOG.md` if no release note exists.

Before publishing a new tag, create a CurseForge API token and store it in the
repository's GitHub Actions secret named `CF_API_TOKEN`. Disable the old
CurseForge packaging webhook in GitHub **Settings > Webhooks**; otherwise the
tag push can create a second CurseForge file before the workflow finishes.
Do not commit or share the token. The workflow fails visibly if the secret is
missing.

`.pkgmeta` remains available for repository packaging, but the GitHub Actions
upload uses the ZIP built by `.github/workflows/package.yml`.

To retry a release after a cancelled or failed tag run, open **Actions > Package
Warlock HUD > Run workflow** on `main` and enter the existing tag in
`release_tag`. The workflow checks out that tag, confirms its `.toc` version,
reuses an existing GitHub Release if present, and then uploads the ZIP to
CurseForge. Check CurseForge first so a retry does not create a duplicate file.

See [LICENSE](LICENSE) for the license.
