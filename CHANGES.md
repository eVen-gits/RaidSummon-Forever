# Changes

RaidSummon Forever is a modified version of RaidSummon 5.4.0 by Tyche-Wild Growth
(isitLoVe), licensed under the GNU General Public License v3.0. These notes are
the dated statement of changes the licence asks for (section 5a).

## 1.4.1 (2026-12-26)

- Summoning now takes the targeted player off the list and announces it when your
  Ritual of Summoning starts, however you started the cast: a raid board click,
  the action bar, a key binding or a macro. Other warlocks see the removal at once,
  so they do not start a second summon. A cast that is then interrupted leaves the
  player off the list.

## 1.4.0 (2026-12-25)

- The raid board's left-click now targets the row's player and casts Ritual of
  Summoning in one secure click, so the summon always goes to the player on the
  row. Right-click only targets. Both work whatever the game's key-down setting.
- The summon announcement and the removal from the list now wait until the cast
  starts. A cast that cannot start announces nothing and keeps the player listed.
- The raid frame menu's Add Player and Remove Player entries appear only in a raid
  and send the player's full name, including the surname.
- Added `/raidsummon show`, which shows the summoning window and keeps it open.
- The legacy window's clicks work whatever the game's key-down setting; its
  right-click still checks that the target is the player on the row.

## 1.3.0 (2026-12-23)

- The raid board's waiting rows no longer have a Summon button. Left-click a row
  to cast Ritual of Summoning on that player directly, right-click to target
  them, and Alt+left-click or Ctrl+left-click to remove them. A short tip under
  the list names these clicks.
- The legacy window keeps the original clicks.

## 1.2.1 (2026-12-23)

- Fixed right-click summoning aborting with "Summoning aborted. Your target ...
  does not match" for players with a surname. Forever returns the surname where
  retail returns a realm, so the target's name never equalled the waiting-list
  name. The row now checks that the target is the row's raid unit
  (`UnitIsUnit`) instead of comparing names.

## 1.2.0 (2026-12-23)

- The waiting list puts tanks first, then warlocks, then healers, then everyone
  else, each group in the order they asked. Tanks and healers come from the
  roles set in the raid (`UnitGroupRolesAssigned`); a warlock set as tank goes
  with the tanks. With no roles set, warlocks come first as before.
- Both window styles show the new order, and a role change redraws the list.

## 1.1.0 (2026-12-23)

- Added a legacy window style, rebuilt from RaidSummon 5.4.0: a plain black list
  of up to ten waiting players, warlocks first. It keeps the original clicks and
  moves with Shift+drag. It is not skinned by EllesmereUI.
- Added the profile setting Window style (AddOns settings, or `/rs skin legacy`
  and `/rs skin board`). The raid board stays the default. Switching applies at
  once out of combat and is refused in combat.
- `DummyFill` fills the active style. The new strings are English only.

## 1.0.0 (2026-12-22)

Port to WoW Forever 1.60.1 (interface 16001).

- Renamed the addon folder to `RaidSummonForever` and saved variables to
  `RaidSummonForeverDB`, so it can sit beside the original. Options of the
  original addon are not imported.
- Replaced the 100-pixel name list with a raid board window: waiting players
  with wait time and a Summon button, players in other zones with a button to
  add them, and everyone else in the raid. The window is dragged by its title bar
  and remembers its position.
- Chat lines whose text or sender is a secret value (inside instances) are
  skipped instead of raising an error.
- Uses `C_AddOns.GetAddOnMetadata` and `C_ChatInfo.SendChatMessage`.
- Addon messages refused during the chat messaging lockdown are held and sent
  when it ends.
- The window list changes only out of combat and is redrawn when combat ends,
  replacing the 10-second timer.
- Removed the Summoning Stone option; meeting stones do not summon on Forever.
- Fixed names being skipped when several players left the raid together.
- Skins the window with EllesmereUI when it is installed.
- Updated the bundled Ace3 libraries.
- Added Lua tests that run without the game client.
