# Balut Hub

Automation hub for **Roll and Throw a Balut** (Duwende).

Built around a Rayfield UI with Full AFK cycles, bench / roll / throw / pets automation, event helpers, and config save/load.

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
- Optional: `readfile` / `writefile` / `isfile` / `delfile` for configs

If the GitHub file is outdated, replace `source.lua` with the latest build from chat, then use the loadstring above.

---

## Tabs

| Tab | What it covers |
|-----|----------------|
| **AFK & Overview** | Full AFK loop, playtime claims, live status |
| **Bench** | Train, 2x boost clicks, upgrade, shift unlock |
| **Roll & Vendor** | Auto roll/buy, night vendor (one-time cash stock) |
| **Throw** | Auto throw, skip anims, area power, day/night rarity rules |
| **Pets** | Equip best, fuse-before-sell, sell by $/s |
| **Extra** | Events, rewards, index, codes, QoL |
| **Configs** | Save / load / delete / auto-load |

---

## Feature overview

### Full AFK
Timed cycle: **Bench → Roll → Throw**. Night and live events can override the cycle. Playtime rewards claim only when tiers are ready (`GetPlaytimeRewardsStatus` → `ClaimPlaytimeReward`).

### Bench
- Walk to bar and train
- Click **2x** when the button appears
- Optional auto upgrade
- Shift unlock while on the bench

> Official **AutoClick** is a gamepass. This hub does **not** unlock passes; it uses the normal 2x button flow.

### Roll & Night Vendor
- Roll + buy with min rarity / specific balut / all affordable
- Custom roll loop (no gamepass)
- Night vendor: buy each stock **once**, cash only (no Robux-only items)

> Official **AutoRoll** is also gamepass-gated. Leave that toggle off unless you own it.

### Throw
- Auto throw with perfect timing hooks
- **Skip throw animations / reveal** (separate toggle)
- **Area power targeting** — set power for a zone so throws can reach that area’s pets
- Day: throw selected rarity **and below**
- Night: respects **reserve** (max rarity allowed); optional prefer-best within reserve
- Fallback to bench when out of balut

### Pets
- Auto equip best (interval slider)
- **Fuse first**, then sell
- Sell threshold in **$/s** (suffixes work: `5K`, `10M`, `1B`, `500Sp`, …)
- Protect mutated pets, minimum keep rarity, max fuse rarity

### Extra
- **Santa** present collection (proximity hold)
- **Ulan Ng Balut** rain catch (`UlanGetDrops` → `UlanCatch(id)`)
- **Free Gifts** spin when ready
- Daily rewards · Offline earnings · Simbang Gabi
- **Animal Index** claim (`ClaimAllAnimalRewards` / per-entry claim)
- **Lucky Throw** keep-on when you have charges
- Group rewards · Code redeem
- Live events (UFO / Disco) · Auto rebirth
- No shake · Anti-AFK · Unload

### Configs
Saved as `BalutHub_Config.json` in the executor workspace.

---

## Area power (Index farming)

Each zone has a minimum power in `ThrowConfig.AREA_POWER`. The hub can set `ThrowPowerChoice` before throws:

1. Enable **Auto Throw**
2. Enable **Auto Set Power for Target Area**
3. Choose the area (or **Max Power**)
4. Farm that zone; switch area when you’re done

This aims distance for the zone. It does **not** grant pets or complete the Index for free — you still earn pets by throwing.

---

## Live game data

Rarities, balut lists, and mutation order are built at runtime from:

- `FoodConfig`
- `AnimalsConfig`
- `MutationsConfig`
- `AreasConfig` / `ThrowConfig` (areas & power)

After a game update, **re-run the loadstring** so lists refresh. No hardcoded rarity/balut tables required for new items.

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
