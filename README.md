# Balut Hub

Automation hub for **Roll and Throw a Balut** (Duwende).

Built around a Rayfield UI with Full AFK cycles, bench / roll / vendor / throw / pets automation, event helpers, rewards, and config save/load.

| | |
|---|---|
| **Version** | `v2.10` |
| **Script** | [`source.lua`](./source.lua) |
| **UI** | [Rayfield](https://sirius.menu/rayfield) |

---

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/BalutHub/main/source.lua"))()
```

**Requirements**
- Roblox executor with `HttpGet`
- Rayfield loads automatically (sirius.menu or GitHub fallback)
- Optional: executor file API for configs (`readfile` / `writefile` / `isfile` / `delfile`)

Toggle UI with **K**. Configs auto-save via Rayfield to the `BalutHub` folder (`BalutHub_Config`).

---

## Tabs

| Tab | What it covers |
|-----|----------------|
| **Main** | Full AFK cycle timers, auto rebirth, lucky throw, live status |
| **Bench** | Auto train, 2x clicks, upgrade, shift unlock |
| **Roll** | Auto roll + buy (min rarity / target / all affordable), roll upgrade |
| **Vendor** | Night vendor — one-time cash stock buys |
| **Throw** | Auto throw, night mode, skip anims, day/night rarity filters, bench fallback |
| **Pets** | Equip best, fuse, sell by value, protect mutated, cleanup |
| **Events** | Santa presents, Christmas claims, Balut rain (Ulan), live events |
| **Rewards** | Free gifts, daily, offline cash, playtime, index, group, code redeem |
| **Settings** | Anti-AFK, disable shake, refresh data, unload |

---

## Feature overview

### Main — Full AFK & Progression
Timed cycle: **Bench → Roll → Throw** (configurable durations).  
- **Full AFK Loop** drives the cycle  
- **Auto Rebirth**  
- **Lucky Throw** (keeps it on when charges exist)

### Bench
- Walk to bar and train
- Click **2x** when the button appears
- Optional auto upgrade
- Shift unlock while on the bench

> Official **AutoClick** is a gamepass. This hub does **not** unlock passes; it uses the normal 2x button flow.

### Roll
- Auto roll + buy with modes: minimum rarity, specific balut, or all affordable
- Optional roll upgrade
- Custom loop (no gamepass required for the hub’s own roll logic)

> Official **AutoRoll** is gamepass-gated. Leave related toggles off unless you own it.

### Vendor (Night)
- Buys each cash stock item **once** per night session
- Modes: min rarity / target balut / all affordable
- Skips Robux-only items

### Throw
- Auto throw with timing hooks
- **Skip Animations** (skip throw anim / reveal)
- **Night Throw** + **Night Best** (prefer best within reserve)
- **Day Min Rarity** — throw that rarity and below
- **Reserve Rarity** — max rarity allowed at night (`None` = throw all)
- **Bench Fallback** when out of balut
- **Auto Return** after throw

### Pets
- **Auto Equip** best (interval slider)
- **Auto Fuse** (max fuse rarity)
- **Auto Sell** by max value (`$/s` style thresholds; suffixes like `5K`, `10M` work)
- Protect mutated pets + minimum keep rarity
- **Run Pet Cleanup** button

### Events
- **Santa Presents** (proximity collection)
- **Event Rewards** / **Claim Christmas**
- **Balut Rain** (Ulan Ng Balut catch)
- **Live Events** (active world events)

### Rewards
- Free Gifts · Daily Rewards · Offline Cash · Playtime Rewards
- Index Rewards · Group Rewards
- Code redeem input

### Settings
- **Anti AFK**
- **Disable Shake**
- **Refresh Data** (rebuilds live lists from game configs)
- **Unload Hub**

---

## Live game data

Rarities, balut lists, mutations, areas, and related tables are built at runtime from game modules such as:

- `FoodConfig`
- `AnimalsConfig`
- `MutationsConfig`
- `AreasConfig` / `ThrowConfig`
- `NightMarketConfig`, `AFKConfig`, `PlaytimeRewardsConfig`, etc.

After a game update, **re-run the loadstring** (or use **Refresh Data**) so lists refresh. No hardcoded rarity/balut tables are required for new items.

---

## Disclaimer

Use at your own risk. Automation may violate Roblox or game Terms of Service and can result in moderation action. This project does not bypass gamepasses or grant paid/restricted items.

---

## Repo layout

```
BalutHub/
├── README.md
└── source.lua    # main hub script
```
