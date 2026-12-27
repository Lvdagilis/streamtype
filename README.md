# streamtype

A minimal stream-of-consciousness writing app. Only the word you're typing is shown — once you hit space, it disappears. Keeps you moving forward instead of editing what's already there.

Installable on desktop and phone. No build step, no account, works offline. Your writing stays in your browser.

## Use it

Live: https://lvdagilis.github.io/streamtype

### Mac app

A small native window with its own Dock icon. No server, no browser. In a copy of this repository, run:

```bash
./mac/build.sh
```

It builds the app on your Mac and puts it in Applications. It needs macOS 11 or later and Apple's command line tools (the script offers to install them). Entries are written to `Documents/streamtype`; change the folder under **options**. **View → Keep on Top** makes it float above other windows. Run the script again after updating.

### From the browser

- **Chrome / Edge:** install icon in the address bar
- **iPhone / iPad:** Safari → Share → Add to Home Screen
- **Android:** Chrome menu → Add to Home screen
- **Mac Safari:** File → Add to Dock

Or download [`index.html`](index.html) and open it in any browser. It works on its own.

An update to the site shows up the second time you open the app.

## Features

- **Word-at-a-time display** — your current word is the only thing visible, then fades on space/enter
- **Sentence mode** — optional dim line above the word showing the sentence you're building
- **Backspace recovery** — erase the current word, then keep going back to bring previous words back
- **Peek mode** — hold the peek button (or `Tab`) to reveal the full text rendered as markdown
- **Markdown support** — headings, bold, italic, with live preview in peek
- **Autosave** — every word is kept in the browser. Reopen within 8 hours to continue where you left off; after that you get a blank page
- **Entries** — reopen, delete or download everything you've written. Clearing site data erases entries, so download copies of what matters
- **Writing goals** — word targets (250 / 500 / 750 — the last is roughly Julia Cameron's three morning pages) or timed sessions (5–30 min)
- **Save as `.md`** — with the time you started, optional location, and optional tags in YAML frontmatter. Or copy the text to the clipboard
- **Text size** — `A−` / `A+`, from 30% to 300%, remembered between visits
- **Folder** — keep every entry as a Markdown file in a folder you choose, such as one in your Obsidian vault (Mac app, Chrome and Edge on desktop). Files you've edited elsewhere are never overwritten; a new copy is written next to them
- **Private entries** — encrypt single entries with a password, or Touch ID in the Mac app ([details](#private-entries))
- **Guides** — a morning check-in, an evening reflection, or your own questions, one at a time
- **Pace** — 15, 25 or 40 words a minute. Six words are free, then each word waits its turn and new letters are ignored until it goes through
- **Daily total and streak** — at the top of entries

## Private entries

Under **options**, switch **private** on. The entry is encrypted in the app and in your folder, where it becomes a `.streamtype` file. New entries stay private until you switch it off. Private entries lock when you close the app, after five idle minutes, or with **lock now**.

- **There is no password reset.** Forget it and the entries are gone.
- **Use a longer password if files leave your computer**, for example through iCloud. Someone who has a file can keep guessing, and a short PIN won't last long.
- **Switch private on before you write.** Marking an existing entry removes its readable file from your folder, but backups, sync history and copies you made may still have it.
- **Still visible:** when an entry was written and roughly how long it is.
- **Touch ID** keeps a copy of the key in your Mac's login keychain, so it is as safe as your Mac login. The password always works too.
- **On another device,** use **entries → open private file** and the password.

Encryption is AES-256-GCM with a random key, wrapped by a key derived from your password (PBKDF2-SHA-256, 600,000 rounds).

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| `Space` / `Enter` | commit word / new line |
| `Backspace` | erase character, or recover previous word |
| `Tab` (hold) | peek at the full document |
| `Cmd`/`Ctrl` + `1` / `2` / `3` | heading 1 / 2 / 3 |
| `Cmd`/`Ctrl` + `B` | toggle **bold** |
| `Cmd`/`Ctrl` + `I` | toggle *italic* |
| `Cmd`/`Ctrl` + `S` | open save dialog |
| `Cmd`/`Ctrl` + `+` / `-` / `0` | bigger / smaller / reset text |
| `Cmd`/`Ctrl` + `Enter` | next question in a guide |
| `Cmd`/`Ctrl` + `N` | new entry (in the installed app) |

## Saved file format

```yaml
---
created: 2026-05-17T09:42:11.000Z
location: 54.68916, 25.27975
tags: [morning-pages, train]
---

your words here…
```

Location is only included if you tick the box when saving and grant permission. Tags are optional.
