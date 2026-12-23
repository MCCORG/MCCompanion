# MCCompanion

**The Minecraft companion app**

MCCompanion lets you connect to external Minecraft servers from PlayStation, Xbox, Nintendo Switch and other consoles and comes packed with tools for skins, player lookup, server tracking, a built-in wiki, and more.

---

## Features

### Connector
Bridge any external server to your local network so consoles can join as if it's a LAN game. Supports EU and US relay servers for low-latency connections.

### Skins
Browse, save, Minecraft skins via Geyser. Import custom skin files, preview full 3D renders, and manage your skin library all from the app.

### Player Lookup
Search any Minecraft player by gamertag, Minecraft username or x'uuid' to view their profile, skin, and stats.

### Server Tracker
Add servers to your watchlist and monitor their status, player count and uptime in real time.

### Partner Servers
Browse featured community servers and connect directly with one tap.

### Wiki
Quick reference for mobs, blocks, items, biomes, enchantments, structures, potions and more no browser needed.

### Profile & Social
Sign in with Xbox, Apple or Google. Manage your Bedrock account, view your public profile, and chat with other MCCompanion users.

---

## Platform Support

- Windows
- Linux
- macOS
- Android
- iOS

---

## Translations

The app's text does not live in this repo. It is in [MCCORG/translations](https://github.com/MCCORG/translations), pulled in as the `translations` submodule. Flutter turns `translations/app` into the Dart code in `lib/l10n`.

Clone with the submodule:

```
git clone --recurse-submodules https://github.com/MCCORG/MCCompanion.git
```

If you already have the repo without it: `git submodule update --init`.

### New translations

That happens on its own. Every night the "Update translations" workflow checks whether anything changed in `app/` of the translations repo. If it did, it opens a pull request with the generated code included. Merge it and you're done. To run it right away: Actions → Update translations → Run workflow.

### New text in your own change

1. Add the key to the translations repo first, in `app/app_en.arb` and in every other language, and merge it there.
2. In your branch here:

```
git submodule update --remote translations
flutter gen-l10n
```

3. Commit `translations` and `lib/l10n` along with your code.

CI checks that `lib/l10n` matches the translations and that no language is missing a key. If you forget a step, CI fails and nothing broken lands on main.

Never edit `lib/l10n` by hand. `flutter gen-l10n` overwrites it.

---

## Links

- Website: https://mccompanion.net
- Discord: https://discord.gg/xvaNzE35Rs  
[GitHub](https://github.com/MCCORG/MCCompanion)\
[GitLab](https://gitlab.com/mccorg/MCCompanion)\
[Codeberg](https://codeberg.org/mccorg/MCCompanion)
