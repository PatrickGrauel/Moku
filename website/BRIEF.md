# Brief: add Moku to my website

You are updating my personal website. Add Moku, a Mac app I made. Everything you need is in this folder.

## What to do

1. Look at how the site already presents projects, and follow its layout, tone and language. Don't redesign the site.
2. If Moku is already there under its old name, **Thor**, update that entry instead of adding a second one.
3. Use the texts below as a starting point and shorten them to fit.
4. Resize and compress the images for the web. They are twice their display size, so they stay sharp on Retina screens.
5. Show me the result before publishing.

## What Moku is

**One line:** Moku is a Mac menu bar app that protects your study time: one task, a real deadline, and only the apps you need.

**Short text:**
Pick a task, start the timer, and Moku keeps everything else out of the way. Open a distracting app and it is hidden again, with a calm reminder of what you were doing. Every session grows a tree that changes with the seasons.

**Name and icon:** 木 is the Japanese character for "tree". It can be read *moku*, and *mokumoku* (黙々) means working away silently, with full concentration.

## Features

- **Plan the day.** A short task list with a time for each task. Moku shows when you'll be done. Typing "Mock exam 75m" sets the time too.
- **One task, one deadline.** The remaining time is a single brush stroke that gets shorter, and it stays visible in the menu bar.
- **Only the apps you allow.** Other apps are hidden, never quit, so unsaved work is safe.
- **A calm reminder.** Opening a blocked app brings up a full-screen reminder of your task. You can note a thought for later and go back to work.
- **Stopping takes a moment.** Ending a session without finishing means waiting 60 seconds and writing down why. Finishing early is always possible.
- **A tree that grows.** It starts as a seed and grows with every session. It never shrinks, even after a bad day. It blossoms in spring, turns golden in autumn and carries snow in winter.
- **A seal for finished work.** Finished tasks get a red stamp. The large one reads 済, "done".
- **Your day and week.** See when you focused, which apps pulled you away, and where the time between sessions went.
- **Private.** No account and no analytics. Your history stays on your Mac. Noting which apps you use between sessions can be switched off.

## Facts

- Needs macOS 14 or later. Mac only.
- Written in Swift and SwiftUI.
- Light and dark mode, plus white, black and glass themes.
- Source code: https://github.com/PatrickGrauel/Moku
- Free and open source under the MIT licence.
- Moku can allow single websites in one browser, Zen. Any other browser is allowed or blocked as a whole.

## Install

Show this as a copyable code block:

```bash
git clone https://github.com/PatrickGrauel/Moku.git && cd Moku && scripts/build-app.sh && open build/Moku.app
```

Below it: "Needs macOS 14 or later and Apple's free developer tools. If they're missing, run `xcode-select --install` first. Moku then appears in your menu bar as 木."

## Please don't claim

- **No ready-made download.** There is no installer or App Store page, so don't add a download button. People install Moku with the command above. "View source" is fine too.
- No prices, release dates, user numbers, reviews or quotes. None exist.
- Don't say it blocks websites in every browser, or that it can't be bypassed.
- If you mention "no internet connection needed", leave out study videos: those play from YouTube.

## Images

The tasks and numbers in them are made up. Each of the first six also has a `-dark` version, e.g. `hero-dark.png`. If the site has a dark mode, use them there.

| File | Shows | Suggested alt text |
|---|---|---|
| `hero.png` | Three screens on the landscape, 16:9. Best as the main or preview image | Moku's task list, timer and finish screen in front of misty mountains |
| `today.png` | Task list and tree | Moku's task list for today, below a blossoming tree |
| `timer.png` | Running session | A timer drawn as a brush stroke, with 34 minutes left |
| `finished.png` | After a session | The tree after a finished session, with a red seal reading 済 |
| `week.png` | Week overview | Focus time per day, and the apps that pulled you away |
| `reminder.png` | Full-screen reminder, 16:10 | A full-screen message: "Messages can wait." |
| `seasons.png` | Four seasons | The same tree in spring, summer, autumn and winter |
| `growth.png` | From seed to large tree | Six stages of the tree, from seed to full crown |
| `icon.png` | App icon, 1024 px, transparent corners | Moku's icon: 木 in white on a red seal |

`today`, `timer`, `finished` and `week` have transparent corners and no shadow, so add a soft shadow on light pages.

## Colours, if you need them

Indigo `#274267`, seal red `#C73E2B`, paper `#F8F5EE`, night `#161921`, spring green `#9AB187`.
Headings in the app use Hiragino Mincho, which comes with Apple devices. Keep the website's own fonts.
