# Balut Hub

Smart AFK automation hub for **Roll and Throw a Balut** (Duwende).

**Current version:** `v2.8` (`source.lua`)

---

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/BalutHub/main/source.lua"))()
```

Requires a Roblox executor with `HttpGet`. File APIs (`readfile` / `writefile`) optional for config save/load.

---

## What’s new in v2.8

- **Live configs** — rarities and balut lists are built at runtime from `FoodConfig` / `AnimalsConfig` / `MutationsConfig` (not hardcoded). After a game update, re-run the loadstring to pick up new items.
- **Official AutoClick** — uses `SetAutoClick` when you own the gamepass (`AutoClickOwned`).
- **Official AutoRoll** — can call `AutoRollStart` / `AutoRollStop` while still using roll+buy logic.
- **Extra tab** — live events, rebirth, anti-AFK, no-shake, unload, and live-data debug moved here.

---

## Features by tab

### AFK & Overview
- Full AFK loop: Bench → Roll → Throw (timed)
- Auto claim playtime rewards (only ready tiers)
- Live cash / level / status

### Bench
- Auto bench + auto **2x**
- **Use Official AutoClick (if owned)**
- Auto upgrade bench / shift unlock

### Roll & Vendor
- Auto roll & buy (min rarity / specific / all affordable)
- **Try Official AutoRoll Remote**
- Night vendor: one-time cash buy per stock (no Robux-only)

### Throw
- Auto Throw + separate **Skip animations/reveal**
- Day: max rarity **and below**
- Night: respects **Reserve**; optional prefer-best within reserve
- Bench fallback when out of balut

### Pets
- Equip best · fuse **before** sell · sell by **$/s** (suffixes: `5K`, `10M`, …)
- Protect mutations · keep rarity · max fuse rarity

### Extra
- Live events (UFO / Disco)
- Auto rebirth
- No level-up / throw shake
- Anti-AFK
- Print loaded rarities/balut counts
- Unload hub

### Configs
- Save / Load / Delete / Auto-load (`BalutHub_Config.json`)

---

## Notes

- Use at your own risk. Automation may violate Roblox or game ToS.
- Upload the latest `source.lua` from the chat if the repo copy is behind.
- UI: [Rayfield](https://sirius.menu/rayfield).
