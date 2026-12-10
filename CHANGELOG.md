# Runeglow

## Unreleased

- **High-contrast icons**: dims icon artwork slightly inside the border and uses thicker text outlines
  with drop shadows so countdown timers and stack counts stay legible on bright icons such as Arcane
  Blast and Clearcasting. Off by default; turn it on in **Appearance** or with `/runeglow contrast [on/off]`.
- **Gold stack counts**: stack numbers are now drawn in gold (`#FFD100`) to distinguish them cleanly
  from the white countdown timer.

## 1.4.0

- **Simpler options**: each built-in proc has one setting, *Standalone icon*, *Shared row* or *Off*,
  instead of separate track and "Own icon" checkboxes. Sections are renamed to match, and every
  setting has a tooltip.
- **Frame colour**: pick the border and name colour of every icon in the options, or with
  `/runeglow color <#RRGGBB/name/reset>`. Runeglow violet stays the default.
- The options show how to track custom buffs and debuffs with `/runeglow add`, `remove` and `scan`.

## 1.3.0

- **Mage Clearcasting**: Arcane Concentration's Clearcasting gets its own icon with a countdown, in and
  out of combat.
- **Mage Arcane Blast**: the Arcane Blast self-debuff shows its stacks (up to 4) and the time left of its
  18-second window. The game hides debuffs from addons in combat, so Runeglow follows your Arcane Blast
  casts there and corrects the stacks and timer from the real debuff whenever it can read it.
- Mage-only entries only appear in the options, preview and `/runeglow list` when you are on a Mage.
- `/runeglow add` and `remove` work for **debuffs** too, and `/runeglow scan` lists your debuffs.
- **Fixed**: a Clearcasting or Arcane Blast you added yourself before this version no longer gets in the
  way of the new built-in icon; `/runeglow remove` cleans it up.
- **Fixed**: Druids, Shamans and other classes can add their own Clearcasting again instead of it being
  taken for the Mage one.
- **Fixed**: icons Runeglow draws itself in the row (such as Arcane Blast) no longer sit on top of the
  other row icons; they go on a line below.

## 1.2.1

- **Fixed**: Revelation no longer scans nearby spell IDs at login (which could match the hidden enchant driver
  next to Mage's buff), and `/runeglow probe`, `add`, and `remove` now recognize every Revelation class spell ID
  directly.

## 1.2.0

- **Fixed**: Revelation didn't show for Mages and Paladins (and for other classes if Runeglow failed to find
  their buff at login), because each class gets its own Revelation buff. Runeglow now knows all seven:
  Mage, Priest, Warlock, Druid, Hunter, Shaman and Paladin.

## 1.1.0

- **Procs now show up in combat.** The game hides buff details from addons during combat, so a proc
  that started mid-fight used to stay invisible until combat ended. Runeglow now shows its icons with
  Blizzard's own secure aura frames: procs appear, refresh, count down and disappear in combat as
  they happen, stack counts and pulse included.
- Built-in procs work in and out of combat in any client language. Revelation's per-class buff is
  found automatically.
- `/runeglow add` and `remove` accept a **spell ID** as well as a buff name. A buff added by name is
  tracked in combat once Runeglow has seen it on you outside combat (or can look it up by name).
- New `/runeglow probe [proc]` shows how Runeglow is tracking a proc right now (Insight by default).
- `/runeglow status` shows what each tracked buff is currently using.
- Moving icons and *Preview icons* work as before. Icon size and scale changes made in combat
  apply when combat ends.

## 1.0.1

- **Fixed**: opening Runeglow's options could break the search bar in Blizzard's *Options* window
  (an "action blocked" / tainted Settings error). Runeglow's options are now registered the way the
  game expects, so the Settings search keeps working.

## 1.0.0

First release.

- **One icon per proc**, with the countdown inside it (and, with *Show proc names*, its name above): Revelation and Insight
  (weapon enchants), Molten Fury, Chthonic Power and Eternal Power (the Heart of the Mountain trinkets)
  and Holy Strength (Crusader). Every icon is the buff's own icon from the game. Icons pulse while the
  proc is up and show a stack count when there is one.
- Built-in procs are found by spell ID, so they work in any client language. Recovery is listed but off
  by default: it is an instant heal with no buff to show.
- **A shared row** of smaller icons, with the timer on the icon, for procs you take off their own icon
  and for any buff you add with `/runeglow add <name>`.
- **Options** under *Options > AddOns > Runeglow*: enable, lock, preview, reset positions, which procs to
  track and which get their own icon, icon sizes and scale.
- **Positioning**: drag icons while unlocked; *Preview icons* (or `/runeglow preview`) shows them all with
  a looping countdown. Changing the scale keeps every icon where you put it.
- **Commands**: `/runeglow` (or `/rglow`) with `preview`, `lock`, `unlock`, `scale <0.5-2.0>`, `reset`,
  `add`, `remove`, `list`, `scan`, `status` and `help`.
- `/runeglow scan` lists the buffs on you by name, to find a proc's exact name.
- Buffs the game hides from addons in combat are handled safely: an icon already showing keeps counting
  down, and everything is checked again when combat ends.
