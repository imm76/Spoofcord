# Spoofcord

A simple Windows tool to spoof Discord game activity without actually installing or running the games. Made with PowerShell + WPF, so you don't need Python or any extra runtimes.

![preview](assets/preview.PNG)

## What it does
- Pulls the verified game list straight from Discord's API (caches it locally for 24h so it opens fast)
- Builds a tiny dummy `.exe` on first launch and runs it with the selected game's filename
- Lets you search games or pick 100 random ones
- Cleans up temp folders when you stop or close it
- Supports 8 languages (TR, EN, DE, RO, ES, FR, RU, PT)

## How to use
1. Download the repo
2. Make sure the Discord desktop app is open and game activity is enabled in settings
3. Double click `start.bat`
4. Pick your games, set the seconds per game, and hit **Start**

## Notes
- Only works on Windows with the Discord desktop app (won't work on browser).
- If Discord isn't picking up the games, make sure you're not set to Invisible.

## Disclaimer
Built for educational purposes. This project is not affiliated with Discord.
