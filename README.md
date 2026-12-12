# Balut Hub

Smart AFK automation hub for **[Roll and Throw a Balut](https://www.roblox.com/games)** (Duwende).

**Current version:** `v2.7` (`source.lua`)

---

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/BalutHub/main/source.lua"))()
```

Requires a Roblox executor with `HttpGet`, file APIs (`readfile` / `writefile`) optional for config save/load.

---

## Features

### AFK & Overview
- **Full AFK Loop** — timed cycle: Bench → Roll → Throw
- Adjustable phase durations (bench / roll / throw)
- Auto claim **playtime rewards** (status-aware: only ready tiers)
- Auto farm live events (UFO / Disco)
- Auto rebirth
- Disable level-up & throw camera shake
- Anti-AFK (idle kick prevention)
- Live cash / level / rebirth / world status

### Bench
- Auto bench press + **auto 2x** boost when the button appears
- Auto upgrade bench
- Unlock shift-lock while on the bench

### Roll & Night Vendor
- Auto roll & buy (minimum rarity / specific balut / all affordable)
- Auto upgrade roll stats
- Night vendor: **one-time cash buy per stock** (no buy loops, no Robux-only items)
- Vendor filters: all affordable / min rarity / specific balut

### Throw
- **Auto Throw** (separate from skip)
- **Skip Throw Animations / Reveal** (independent toggle)
- Auto throw at night (after vendor)
- **Day:** max rarity to throw = selected rarity **and below**
- **Night:** respects **Reserve** (max rarity allowed); optional “prefer best” within that limit
- Reserve rarity applies day & night
- Bench fallback when out of balut
- Always aims for perfect timing when auto-throw is on

### Pets
- Auto equip best pets (interval slider)
- Auto **fuse first**, then sell
- Auto sell by **$/s** threshold (suffixes: `5K`, `10M`, `1B`, `500Sp`, …)
- Protect mutated pets
- Minimum rarity to keep
- Max rarity to fuse
- Mutation-aware name parsing (e.g. `Gold Diwata`)

### Configs
- Save / Load / Delete config (`BalutHub_Config.json`)
- Auto-load on start
- Reset to defaults

---

## v2.7 highlights

- Verified module / remote / attribute layout against the live game
- Fixed **mutation detection** and **playtime elapsed** (`ElapsedSeconds` when present)
- Cached hot lookups; guarded per-tick UI / reveal scans
- Clearer structure (table of contents in `source.lua`)
- Separate skip-throw toggle; night throw respects reserve

---

## Tabs

| Tab | Purpose |
|-----|---------|
| AFK & Overview | Full AFK, rewards, events, rebirth, anti-AFK |
| Bench | Train + 2x + upgrade |
| Roll & Vendor | Roll/buy balut + night vendor |
| Throw | Auto throw, skip, day/night rarity rules |
| Pets | Equip, fuse, sell |
| Configs | Profiles |

---

## Notes

- Use at your own risk. Automation may violate Roblox or game ToS.
- Config file name: `BalutHub_Config.json` (executor workspace).
- UI library: [Rayfield](https://sirius.menu/rayfield).
