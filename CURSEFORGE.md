<!-- The CurseForge project page. Summary (one line):
A glowing countdown icon for every enchant and trinket proc in WoW Forever: Revelation, Insight, Crusader, the Heart of the Mountain trinkets and Mage Clearcasting & Arcane Blast, each placed wherever you want, in the colour you choose.
-->

# Runeglow

**Never miss a proc again.** Runeglow puts a glowing icon on your screen the moment an enchant or trinket procs, with the time it has left counting down right inside the icon. Drag each icon to wherever your eyes already are: next to your character, under your target frame, beside your action bars.

Made for **World of Warcraft: Forever**.

## What's new in 1.4.0

- **One setting per proc.** Each proc now has a single choice: *Standalone icon*, *Shared row* or *Off*. No more separate "Own icon" checkboxes, and your existing choices carry over.
- **Pick your colour.** Recolour the border and proc names with the *Frame color* swatch in the options, or type `/runeglow color gold` (or any `#RRGGBB` hex code). `/runeglow color reset` brings back Runeglow violet.
- **A tidier options page.** Clear sections, a tooltip on every setting, and a short guide to tracking your own buffs and debuffs.

## Tracked procs

| Buff | Comes from | Effect |
| --- | --- | --- |
| **Revelation** | Enchant Weapon - Revelation | Next non-periodic spell gets +100% crit chance (15 sec) |
| **Insight** | Enchant Weapon - Insight | Spirit +100% for 10 sec |
| **Holy Strength** | Enchant Weapon - Crusader | +100 Strength for 15 sec |
| **Molten Fury** | Molten Heart of the Mountain | +55 attack power, doubled in volcanic areas |
| **Chthonic Power** | Frozen Heart of the Mountain | Up to +29 Frost and Shadow spell damage, doubled in snowy areas |
| **Eternal Power** | Dormant Heart of the Mountain | Up to +40 healing and +13 damage |
| **Clearcasting** | Arcane Concentration (Mage) | Your next damage spell costs no mana (15 sec) |
| **Arcane Blast** | Arcane Blast (Mage self-debuff) | Up to 4 stacks for 18 sec, shown with its stack count |

Every icon is the aura's own icon from the game. The Mage entries only show up on a Mage. Want something else? `/runeglow add <name or spell ID>` tracks any buff or debuff.

## Features

- **One icon per proc**, with a big countdown in the middle. It pulses while the proc is up and vanishes when it ends.
- **Place every icon anywhere.** Turn on *Preview icons*, drag them into place, then lock them.
- **Or keep them together.** Set any proc to *Shared row* and it joins a compact row of smaller icons, next to any buffs you add yourself.
- **Your colour.** Violet, gold, white, red, green, blue, cyan, orange, pink, or any colour from the picker. Runeglow violet by default.
- **Clean by default.** Just the icon and the countdown; tick *Show proc names* if you want each name above its icon.
- **Easy to read on bright icons.** *High-contrast icons* (off by default) dims icon art slightly and adds thicker outlines and shadows to timers and stack counts.
- **Gold stack counts** shown when a buff or debuff stacks, separating stacks from the white countdown timer.
- **Scale and sizes** adjustable: one overall scale, plus separate sizes for standalone icons, row icons and the row timer. Changing the scale keeps every icon exactly where you put it.
- **Works in any client language.** Built-in procs are found by spell ID, not by name.
- **Safe in combat.** If the game hides buff details from addons mid-fight, a showing icon keeps counting down and everything is checked again when combat ends.
- **Lightweight.** No libraries, no combat log, just a few event handlers.

## Setup

Open **Options > AddOns > Runeglow**, or type `/runeglow`. There you can:

- set each proc to *Standalone icon*, *Shared row* or *Off*
- pick the *Frame color*, reset it to violet, or toggle *High-contrast icons*
- set the overall scale, the standalone icon size, and the row icon and timer sizes
- turn on *Preview icons* to drag everything into place, then *Lock positions*

Then turn off *Preview icons*. Icons only show up when a proc is active.

## Commands

| Command | What it does |
| --- | --- |
| `/runeglow` | Open the options |
| `/runeglow preview` | Show every icon with a looping timer, for positioning |
| `/runeglow lock` / `unlock` | Stop or allow dragging |
| `/runeglow scale <0.5-2.0>` | Scale every icon and the row |
| `/runeglow color <#RRGGBB/name/reset>` | Set the border and name colour (presets: violet, gold, white, red, green, blue, cyan, orange, pink). On its own, shows the current colour |
| `/runeglow contrast [on/off]` | Toggle high-contrast icon dimming and thick text outlines |
| `/runeglow reset` | Put every icon back at its default position |
| `/runeglow add <name or ID>` / `remove <name or ID>` | Track another buff or debuff, or stop tracking one |
| `/runeglow list` | Show what is being tracked |
| `/runeglow scan` | List the buffs and debuffs on you by name and spell ID (handy for `add`) |
| `/runeglow status` | What each tracked buff was last seen as |
| `/runeglow probe [proc]` | How Runeglow is tracking a proc right now (handy for bug reports) |

`/rglow` works as a shorter alias.

## Good to know

- **Recovery** (Enchant Weapon - Recovery) is an instant heal and leaves no buff, so there is nothing to show. It is listed in the options but off by default.
- Buffs you add yourself are matched by name, or by spell ID if you add them by ID; use `/runeglow scan` while one is active to see both. They always go in the shared row.
- The game hides debuffs from addons in combat. Arcane Blast is followed through your casts there; other debuffs you add keep their last known timer until combat ends.

## Feedback

Found a bug or want another proc tracked? Open an issue on [GitHub](https://github.com/SjorsSchijff/Runeglow/issues).
