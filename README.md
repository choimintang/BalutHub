# Balut Hub

Smart AFK automation hub for **Roll and Throw a Balut** (Duwende).

**Current version:** `v2.10` (`source.lua`)

---

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/BalutHub/main/source.lua"))()
```

Requires a Roblox executor with `HttpGet`. File APIs (`readfile` / `writefile`) optional for config save/load.

> Upload the latest `source.lua` from the chat if the repo file is behind.

---

## What’s new in v2.10

- **Area power targeting** — auto-set throw power for a chosen area (`ThrowConfig.AREA_POWER`) so throws can reach that zone’s pets (Index farming).
- **Holiday / update events** — Santa presents, Ulan Ng Balut (rain catch by drop id), Free Gifts spin, Simbang Gabi.
- **Rewards QoL** — daily rewards, offline earnings, animal index claim-all, group rewards, code redeem.
- **Lucky Throw** — keep ON when you have charges (`SetLuckyThrow`).
- **Live configs** — rarities / baluts from game modules at runtime (re-run loadstring after game updates).
- **Extra tab** — events, rewards, QoL, unload.
- Official AutoClick / AutoRoll are **gamepass-only**; hub keeps custom bench 2x + roll/buy without a pass.

---

## Features by tab

### AFK & Overview
- Full AFK loop: Bench → Roll → Throw (timed)
- Auto claim **playtime** rewards (ready tiers only)
- Live cash / level / status

### Bench
- Auto bench press + auto **2x** button
- Auto upgrade bench
- Shift unlock while training

### Roll & Vendor
- Auto roll & buy (min rarity / specific balut / all affordable)
- Custom roll loop (no gamepass required)
- Night vendor: one-time cash buy per stock (no Robux-only)

### Throw
- Auto Throw + separate **Skip animations / reveal**
- **Auto set power for target area** + area dropdown (`Max Power` or zone name)
- Day: max rarity **and below**
- Night: respects **Reserve**; optional prefer-best within reserve
- Bench fallback when out of balut

### Pets
- Auto equip best
- Fuse **before** sell
- Sell by **$/s** threshold (suffixes: `5K`, `10M`, `1B`, …)
- Protect mutations · keep rarity · max fuse rarity

### Extra
- Santa presents · Ulan balut rain · Free Gifts spin
- Daily rewards · Offline earnings · Simbang Gabi
- Auto claim **Animal Index** rewards
- Keep **Lucky Throw** on (if you have charges)
- Group rewards · Redeem codes
- Live events (UFO / Disco) · Auto rebirth
- No level-up / throw shake · Anti-AFK
- Print loaded rarities / balut counts · Unload hub

### Configs
- Save / Load / Delete / Auto-load (`BalutHub_Config.json`)

---

## Area power (Index tips)

1. Enable Auto Throw.
2. Enable **Auto Set Power for Target Area**.
3. Pick the area whose pets you still need.
4. Hub sets `ThrowPowerChoice` to that area’s power requirement (or max if you don’t have enough yet).
5. Perfect timing still improves distance.

This does **not** spawn pets — it aims throws so you can reach the zone and earn them normally.

---

## Notes

- Use at your own risk. Automation may violate Roblox or game ToS.
- Gamepass features (official AutoClick / AutoRoll) are not unlocked by this script.
- UI library: [Rayfield](https://sirius.menu/rayfield).
