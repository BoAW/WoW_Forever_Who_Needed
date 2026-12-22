# Who Needed

A World of Warcraft addon that shows who chose Need, Greed or Pass on each item rolled on in your group, and keeps a history of the rolls.

## Features

- **Roll window** - opens by itself when an item is rolled on. Each item is shown with the date and time the roll started, its icon and link, and under it Need, Greed and Pass with the names of the players who chose each, listed under each other, with the number each player rolled beside the name, highest first. The winner's name is green. New items are added at the top. Closing the window with X empties the list; the rolls stay in the history.
- **History** - every roll is saved with the date and time, the character who saw it, the item, the choices, the numbers rolled and the winner. The rolls are shown 20 to a page, newest first; < and > turn the pages. Delete one roll with the X by it, or all of them with Clear history.
- **Share a roll** - the Share button by each item, in the roll window and the history, opens a small window to send the roll to a whisper, your target, Say, a chat channel such as General, the party, the raid or the guild, or to show it as text to copy (Copy & Paste). Lines sets how many names are sent under Need, Greed and Pass, highest number first; Reverse sends the lowest first. A chat channel such as General takes only one message at a time, so there the whole roll goes in one message, leaving out a choice no one made and names that do not fit. The choice, Lines and Reverse are remembered. Closing the window it was opened from closes the share window too. The share window has its own look on the Options tab, which the Copy & Paste window shares.
- **Times** - follow the game clock's settings: 24 hours or AM/PM after 24 Hour Mode, and the server's time when Use Local Time is off.
- **Old rolls deleted automatically** - rolls older than a number of days are deleted by themselves. On from the start, with 30 days.
- **The look of each window** - background texture, background colour, opacity, scale and layer strata, chosen for each window on its own. Share roll has no layer strata, as it always lies above the other windows. Hold the mouse over a setting to see what it does and its default.
- **Windows** - the windows can be dragged, stay on the screen and remember where they were left.
- **Languages** - English, German, French, Korean, Brazilian Portuguese, Russian and Chinese (simplified and traditional).

## Installation

1. Download the latest release zip.
2. Unpack it into the game's `Interface\AddOns` folder, so the addon ends up in `Interface\AddOns\who_needed`.
3. Start the game, or type `/reload` if it is already running.

## How to use

1. Join a group. When an item is rolled on, the roll window opens and fills in as the players choose.
2. Type `/whoneeded` to see the history and the options.
3. On the Options tab, choose how each window looks and how many days the history is kept.
4. Click Share by an item to send the roll to the chat or copy it.

## Commands

| Command | What it does |
| --- | --- |
| `/whoneeded` | Opens and closes the window with the History and Options tabs. |
| `/whoneeded rolls` | Opens and closes the roll window. |

## Other addons

Who Needed works on its own and does not need any of the other addons.

## Files

| File | What it does |
| --- | --- |
| `who_needed.toc` | The addon's name, version and the files it loads. |
| `locales/` | The texts in each language. `enUS.lua` holds the English texts in groups, such as `L.Options.Opacity`; the file for the game's language replaces the ones it translates, and a text without a translation is shown in English. |
| `who_needed.lua` | The saved settings and history, the deleting of old rolls and the `/whoneeded` command. |
| `widgets.lua` | The windows' own look and the controls: slider, dropdown, checkbox, text and number boxes, colour swatch, button and scroll area. |
| `rolls.lua` | Reads the rolls, the choices, the numbers rolled and the winner from the chat, and the roll window. |
| `main_window.lua` | The window with the History and Options tabs. |
| `share.lua` | The share window that sends a roll to the chat, and the window with the text to copy. |

## Changelog

See [CHANGELOG.md](CHANGELOG.md).
