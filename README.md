# Balut Hub

Lightweight automation hub for **Roll and Throw a Balut** (Duwende).

Rayfield UI with one-click Full AFK cycles, bench / buy / throw automation, night vendor, pets equip, event helpers, rewards, and config save/load.

| | |
|---|---|
| **Script** | [`source.lua`](./source.lua) |
| **UI** | [Rayfield](https://sirius.menu/rayfield) |
| **Theme** | Ocean |

---

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/BalutHub/refs/heads/main/source.lua"))()
```

**Requirements**
- Roblox executor with `HttpGet`
- Rayfield loads automatically (sirius.menu, with GitHub fallback)
- Optional: executor file API for configs (`readfile` / `writefile` / `isfile` / `delfile`)

Toggle UI with **K**. Configs auto-save via Rayfield to the `BalutHub` folder (`BalutHub_Config`).

---

## Tabs

| Tab | What it covers |
|-----|----------------|
| **Main** | Live Status, One-Click Full AFK, AFK phase timers, Auto Equip Pets, Auto Daily Rewards, Auto Offline Earnings |
| **Farm** | Auto Throw, Auto Throw When Night, Day Max Rarity, Use Best Balut at Night, Auto Go Back, Instant Skip Animation, Auto Bench |
| **Shop & Vendors** | Auto Buy Baluts (min rarity), Auto Upgrade Roll Machine, Auto Night Vendor (min rarity) |
| **Events** | Auto Present, Auto Balut Rain, Auto Event Games, Auto Santa Wish (+ Skip Favorite / Allow Base Pets), Auto Simbang Gabi, Auto Aguinaldo |
| **Settings** | Anti-AFK, Reset Config, Destroy UI |

---

## Feature overview

### Main — Full AFK, Pets & Rewards

**Live Status** shows current time of day, target rarity, and active action.

**One-Click Full AFK** runs a timed cycle:

1. **Bench** → train + auto 2x when available  
2. **Buy** → roll & buy baluts at the shop  
3. **Throw** → equip & throw allowed baluts  

Timers (Bench / Buy Balut / Throw seconds) control each phase length. Defaults: 45s / 20s / 30s.

While Full AFK is on it also:
- Keeps Anti-AFK enabled
- Pings AFK activity
- Claims available **Playtime Rewards** tiers

**Auto Equip Pets** periodically equips your best animals (every ~30s while enabled).

**Auto Daily Rewards** and **Auto Offline Earnings** claim those systems when available.

### Farm — Throw & Bench

- **Auto Throw** — walks to pad, equips, throws
- **Auto Throw When Night** — enable throw automation specifically during night
- **Day Max Rarity** — only throw baluts at or below this rarity during the day
- **Use Best Balut at Night** — prefer highest-rarity allowed balut at night (default on)
- **Auto Go Back** — return after throw / reveal
- **Instant Skip Animation** — skips throw anim / reveal flow when possible
- **Auto Bench** — walk to pull-up bar, train, click 2x when the button appears, shift unlock support

> Official AutoClick / AutoRoll gamepasses are **not** required or unlocked by this hub. It uses normal button / remote flows.

### Shop & Vendors

- **Auto Buy Baluts** — roll + buy at the food roll station  
  - **Min Rarity** filter (buys that rarity and above when affordable)
- **Auto Upgrade Roll Machine** — upgrades the roll station when possible
- **Auto Night Vendor** — night market stock  
  - **Night Min Rarity** filter  
  - Buys each qualifying cash stock item once per night session  
  - Skips Robux-only items

### Events

- **Auto Present** — collect Santa presents / Christmas world gifts via proximity
- **Auto Balut Rain** — catch Ulan Ng Balut drops while the event is active
- **Auto Event Games** — participate in active event minigames
- **Auto Santa Wish** — fulfill Santa wishes  
  - **Skip Favorite Pets** (default on)  
  - **Allow Base Pets**
- **Auto Simbang Gabi** — Paskong Pinoy event helper
- **Auto Aguinaldo** — collect Aguinaldo rewards

Full AFK pauses its cycle while Balut Rain, Christmas collection, Santa Wish, or the night vendor is actively busy.

### Settings

- **Anti-AFK** — VirtualUser idle clicks (default on)
- **Reset Config** — reset saved Rayfield flags / hub state (with confirm)
- **Destroy UI** — clean unload (disconnects, restores skip settings, destroys Rayfield)

---

## Live game data

Rarities, balut lists, mutations, areas, throw/vendor configs, playtime tiers, and related tables are built at runtime from game modules (e.g. Food / Animals / Mutations / Areas / Throw / NightMarket / AFK / PlaytimeRewards configs and Net remotes).

After a game update, **re-run the loadstring** so lists and remotes refresh. No hardcoded rarity/balut tables are required for new items.

**Canonical rarities used by dropdowns:**  
Common → UnCommon → Rare → Epic → Legendary → Mythic → Divine → Cosmic → Secret → Eternal → Admin → Event → Limited

---

## Disclaimer

Use at your own risk. Automation may violate Roblox or game Terms of Service and can result in moderation action. This project does not bypass gamepasses or grant paid/restricted items.

---

## Repo layout

```
BalutHub/
├── README.md
└── source.lua          # main hub script
```
