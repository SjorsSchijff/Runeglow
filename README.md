# Runeglow

**Never miss a proc.** Runeglow puts a glowing icon on your screen the moment an enchant or trinket
procs, with the time it has left counting down right inside the icon. Drag each icon wherever your eyes
already are.

Made for **World of Warcraft: Forever**.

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

- **One standalone icon per proc**: a dark frame with a customizable border (Runeglow violet by default)
  and the countdown in the middle. It pulses while the proc is up and disappears when it ends. Tick
  **Show proc names** to put each proc's name above its standalone icon.
- **Put each icon anywhere**: toggle **Preview icons** in Options (or run `/runeglow preview`) to show
  them all at once, drag them into place, then lock them with **Lock positions** or `/runeglow lock`.
- **Or keep them together**: set any built-in proc to **Shared row** in Options and it joins a compact
  horizontal row of smaller icons, along with any custom buffs or debuffs you add via `/runeglow add`.
- **Options** under *Options > AddOns > Runeglow*: enable, lock, preview, reset positions, display mode
  per proc (`Standalone icon`, `Shared row`, or `Off`), frame color picker, icon sizes, and scale.

## Commands

| Command | What it does |
| --- | --- |
| `/runeglow` | Open the options |
| `/runeglow preview` | Show every icon with a looping timer, for positioning |
| `/runeglow lock` / `unlock` | Stop or allow dragging |
| `/runeglow scale <0.5-2.0>` | Set the scale of every icon and the row |
| `/runeglow color <#RRGGBB\|name\|reset>` | Set the icon border color, or reset to default violet |
| `/runeglow reset` | Put every icon back at its default position |
| `/runeglow add <name or ID>` / `remove <name or ID>` | Track another buff or debuff, or stop tracking one |
| `/runeglow list` | The buffs and debuffs being tracked |
| `/runeglow scan` | List the buffs and debuffs on you by name and spell ID |
| `/runeglow status` | What each tracked aura is currently using |

`/rglow` works as a shorter alias.

## Good to know

- **Built-in procs are found by spell ID**, so they work in any client language. Buffs you add yourself
  are matched by name: run `/runeglow scan` while one is active, then `/runeglow add` the exact name.
- **In combat the game may hide buffs from addons.** When that happens, an icon that is already showing
  keeps counting down on its last known timer, and everything is checked again when combat ends.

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
