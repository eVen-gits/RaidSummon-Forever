# RaidSummon Forever

A summon list for Warlocks on **WoW Forever** (interface 16001).

RaidSummon Forever is based on [RaidSummon](https://github.com/isitLoVe/RaidSummon)
([CurseForge](https://www.curseforge.com/wow/addons/raidsummon)) by
Tyche-Wild Growth (isitLoVe), and is released under the same licence, GPL-3.0.
See [CHANGES.md](CHANGES.md) for what was modified.

## Based on RaidSummon

- Original addon: https://github.com/isitLoVe/RaidSummon
- Original on CurseForge: https://www.curseforge.com/wow/addons/raidsummon

The addon folder is `RaidSummonForever` and its saved variables are
`RaidSummonForeverDB`, so it can be installed beside the original.
Both versions use the same addon message prefixes and can sync with each other.

## Usage

Raid members type a keyword in chat (`123`, or a word starting with `sum` or `port`).
Their names are added to the raid board and synced to every Warlock using the addon.

The raid board shows:

- **Waiting**: who asked and how long ago. Tanks are listed first,
  then warlocks, then healers, then everyone else, in the order they asked. Tanks and
  healers are the roles set in the raid; with no roles set, warlocks come first.
  Left-click a row to target that player and cast Ritual of Summoning in one click, right-click to
  only target the player, Alt+left-click or Ctrl+left-click to remove the player from every
  user's list. A short tip under the list names these clicks.
- **Also away**: raid members in another zone. Click a row to add them to the list.
- **Here**: everyone else in the raid.

Summoning announces the player and zone by whisper and in raid chat (configurable)
and removes the player from the list for everybody. Drag the raid board by its title bar, or the legacy window with Shift held.
Commands: `/rs` or `/raidsummon` (`config`, `toggle`, `show`, `list`, `clear`, `add`, `addall`,
`remove`, `skin`, `kwlist`, `kwadd`, `kwremove`). In a raid, the raid frame menu has Add and Remove entries.

## Window styles

Two window styles are built at load; only the chosen one is drawn.

- **Raid board** (default): the window described above.
- **Legacy**: RaidSummon 5.4.0's plain black list of up to ten waiting players,
  in the same order as the raid board, in class colours. Left-click targets, right-click casts Ritual of
  Summoning on the current target when it is the player on the row, Ctrl+left-click
  removes the player. Hold Shift and drag to move it. It keeps its own position and
  is never skinned by EllesmereUI.

Choose the style with **Window style** in the AddOns settings, or `/rs skin legacy`
and `/rs skin board`. The choice is saved per profile and applies at once, but not
in combat. `/script RaidSummonForever:DummyFill()` fills the active style with
sample players. Other languages show the English text for the new setting until
translated.

## Settings

Open them from the raid board's Options button, `/rs config`, or Game Menu > Options > AddOns.

## Limits on Forever

- Inside dungeons, raids and boss fights the game hides chat text from addons.
  Keywords are not heard there; add players with the raid frame menu or `/rs add`.
- Inside dungeons and raids, your own adds and removals show at once but reach other warlocks only after you leave.
- With EllesmereUI installed, the raid board uses its theme.
- The window list changes only out of combat. It is redrawn when combat ends.
- Meeting stones do not summon on Forever, so the Summoning Stone option is gone.

## Development

Tests run without the game client:

```
lua5.1 tests/run.lua
```

Tagging a commit `vX.Y.Z` runs `.github/workflows/release.yml`, which attaches
`RaidSummonForever-vX.Y.Z.zip` to the GitHub release and uploads it to
[CurseForge](https://www.curseforge.com/wow/addons/raidsummon-forever).

## Bugs

Please report bugs at https://github.com/eVen-gits/RaidSummon-Forever/issues.
For the original addon, see https://github.com/isitLoVe/RaidSummon/issues.
