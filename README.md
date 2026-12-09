# Balut Hub

Smart AFK automation for **Roll and Throw a Balut**.

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/choimintang/BalutHub/main/source.lua"))()
```

## v2.3 changes
- **Bench**: more reliable 2x boost clicking when the button appears
- **Roll**: faster auto-roll cycle
- **Night Vendor**: true one-time stock buy (no more buy back-and-forth loop), never buys Robux-only items
- **Throw**: always perfect + faster skip of pet reveal / animations
- **Pets**: fuse **first**, then sell, then equip best
- **Money input**: use suffixes (`5K`, `10M`, `500Sp`, `1e24`) — no need to type all zeros
- **Configs**: Save / Load / Delete / Auto-load
- **Full AFK**: improved phase handling for 24/7 farming

After uploading the full `source.lua`, the loadstring above will always get the latest version.
