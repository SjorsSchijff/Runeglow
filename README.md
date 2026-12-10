# Runeglow

**Never miss a proc.** Runeglow puts a glowing icon on your screen the moment an enchant or trinket
procs, with the time it has left counting down right inside the icon. Drag each icon wherever your eyes
already are.

Made for **World of Warcraft: Forever**.

## What's new in 1.4.0

- **One setting per proc.** Each built-in proc or debuff now has a single dropdown: **Standalone icon**
  (its own large, movable icon), **Shared row** (a small icon in the row) or **Off**. It replaces the
  separate track and "Own icon" checkboxes, and your existing choices carry over.
- **Pick your colour.** Change the border and name colour of every icon with the **Frame color** swatch
  in Options or with `/runeglow color`. Choose a preset (violet, gold, white, red, green, blue, cyan,
  orange, pink) or any `#RRGGBB` hex code. Runeglow violet stays the default, and **Reset frame color**
  or `/runeglow color reset` brings it back.
- **A tidier options page.** Settings are grouped into clear sections, every setting has a tooltip, and
  a short guide explains how to track your own buffs and debuffs.

## What it tracks

| Proc | From | What it does |
| --- | --- | --- |
| **Revelation** | Weapon enchant | Your next non-periodic spell gets 100% more crit chance (15 sec) |
| **Insight** | Weapon enchant | +100% Spirit for 10 seconds |
| **Molten Fury** | Molten Heart of the Mountain (trinket) | +55 attack power, doubled in volcanic areas |
| **Chthonic Power** | Frozen Heart of the Mountain (trinket) | Up to +29 Frost and Shadow spell damage, doubled in snowy areas |
| **Eternal Power** | Dormant Heart of the Mountain (trinket) | Up to +40 healing and +13 damage |
| **Holy Strength** | Crusader | +100 Strength for 15 seconds |
| **Clearcasting** | Arcane Concentration (Mage) | Your next damage spell costs 0 mana (15 sec) |
| **Arcane Blast** | Mage self-debuff | Stacks up to 4 times for 18 sec (+12% Intellect as spell damage and +100% Arcane Blast mana cost per stack) |

Every icon is the aura's own icon from the game. Mage-only entries only appear in Options and Preview when
logged in on a Mage. **Recovery** (weapon enchant) is in the options too, but it is an instant heal that
leaves no buff, so it is off by default and has nothing to show.

Track any other buff or debuff with `/runeglow add <name or spellID>`.

## Features

- **One standalone icon per proc**: a dark frame with a coloured border and the countdown in the
  middle. It pulses while the proc is up and disappears when it ends. Tick **Show proc names** to put
  each proc's name above its icon.
- **Put each icon anywhere**: toggle **Preview icons** in Options (or run `/runeglow preview`) to show
  them all at once, drag them into place, then lock them with **Lock positions** or `/runeglow lock`.
- **Or keep them together**: set any built-in proc to **Shared row** and it joins a compact row of
  smaller icons, along with any buffs or debuffs you add yourself.
- **Your colour**: the border and proc names use one colour you choose. Runeglow violet by default.
- **High-contrast icons**: dims bright icon artwork slightly and adds thicker outlines and shadows to timers and stack counts so bright icons (like Arcane Blast and Clearcasting) stay easy to read. Off by default; turn it on in Options or with `/runeglow contrast on`.
- **Stack counts** in gold on any aura that stacks, such as Arcane Blast, so they stand apart from the white countdown timer.
- **Scale and sizes**: one overall scale, plus separate sizes for standalone icons, row icons and the
  row timer. Changing the scale keeps every icon where you put it.

## Options

Open *Options > AddOns > Runeglow*, or type `/runeglow`.

| Section | Settings |
| --- | --- |
| *(top)* | **Enable Runeglow**, **Lock positions**, **Preview icons**, **Reset positions** |
| **Built-in procs & debuffs** | One dropdown per proc: **Standalone icon**, **Shared row** or **Off** |
| **Custom spells** | A short guide to `/runeglow add`, `remove`, `list` and `scan` |
| **Appearance** | **Frame color**, **Reset frame color**, **High-contrast icons**, **Overall scale** |
| **Standalone icons** | **Show proc names**, **Standalone icon size** |
| **Shared row** | **Row icon size**, **Row timer size** |

Buffs and debuffs you add yourself always go in the shared row.

## Commands

| Command | What it does |
| --- | --- |
| `/runeglow` | Open the options |
| `/runeglow preview` | Show every icon with a looping timer, for positioning |
| `/runeglow lock` / `unlock` | Stop or allow dragging |
| `/runeglow scale <0.5-2.0>` | Set the scale of every icon and the row |
| `/runeglow color <#RRGGBB/name/reset>` | Set the border and name colour: a hex code, a preset name, or `reset` for violet. With nothing after it, shows the current colour |
| `/runeglow contrast [on/off]` | Toggle high-contrast icon dimming and thick text outlines |
| `/runeglow reset` | Put every icon back at its default position |
| `/runeglow add <name or ID>` / `remove <name or ID>` | Track another buff or debuff, or stop tracking one |
| `/runeglow list` | The buffs and debuffs being tracked |
| `/runeglow scan` | List the buffs and debuffs on you by name and spell ID |
| `/runeglow status` | What each tracked aura is currently using |
| `/runeglow probe [proc]` | Show how Runeglow is tracking a proc or debuff right now (Insight by default), for bug reports |

`/rglow` works as a shorter alias.

## Good to know

- **Built-in procs are found by spell ID**, so they work in any client language. Buffs you add yourself
  are matched by name, or by spell ID if you add them by ID: run `/runeglow scan` while one is active
  to see both. Adding the name of a built-in proc just turns that proc on.
- **In combat the game may hide buffs from addons.** When that happens, an icon that is already showing
  keeps counting down on its last known timer, and everything is checked again when combat ends.
  Arcane Blast is followed through your casts there. Changes you make mid-fight, such as a new colour
  or size, reach some icons only once combat ends.

## CurseForge page

The project page text lives in `CURSEFORGE.md`, and its logo is `icon.png` (512×512). Neither goes into
the addon package.

## Releasing

Releases are built by [BigWigsMods/packager](https://github.com/BigWigsMods/packager) in
`.github/workflows/release.yml`. Add the new version to `CHANGELOG.md`, then tag and push:

```bash
git tag v1.0.1
git push origin v1.0.1
```

The tag becomes the version in the TOC. Every tag makes a GitHub release with the zip; it also goes to
CurseForge once `## X-Curse-Project-ID` is set in `Runeglow.toc` and the repository has a `CF_API_KEY`
secret.

## License

MIT, see `LICENSE`.
