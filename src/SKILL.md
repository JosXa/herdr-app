# herdr-app: drive the person's window

Herdr shows spaces, tabs and panes. herdr-core (`hc`) runs their terminals
and keeps them alive when the window closes. Use `herdr-app` only to change
what the person sees. For starting, reading, messaging, waiting on or cleaning
up agents and programs, read `hc --skill` and use hc.
Your terminal address is `$HC_TERMINAL_ID`; it is not a pane ID.

Move existing work with `tab.move {id, space, index?}` or `pane.move {pane, space}`
(the pane becomes a new tab), or `pane.move {pane, tab}` and `tab.move {id, tab}`
to split a pane or a whole tab into a tab.
Moves preserve running processes and IDs and require the same machine, including
between spaces on one remote machine. Empty source tabs and spaces close.

Focus growth changes this screen's proportions without changing shared sizes.
`tab.focus_grow {id?, enabled?, suspended?, force?}` and global `settings.json`
`focus_grow` default on. Suspension overrides force. Manual proportions hold until
another pane is selected or growth is explicitly enabled or forced.
Use `pane.resize {direction}` to move a divider left, right, up or down.
Like dragging a divider, this leaves focus growth on if it was already on.
Cooperating TUIs use the completed-frame protocol in the home guide.

On Linux with `chromium_sidebar` enabled, open a browser with
`herdr-app do pane.sidebar.open --mod chromium --terminal t7`.
Opening it starts Chromium even on a background tab without shifting focus.
The terminal's `browser` in `herdr-app ls` is its Playwright CDP endpoint.
Closing the sidebar hides it. Closing its chromium tab discards its profile.
On Hyprland, Herdr and Chromium use the focused monitor's scale at startup.
If scale detection fails, Herdr stays on Wayland without the sidebar.

## Inspect before acting

```sh
herdr-app ls          # spaces > tabs > terminals, including pane IDs
herdr-app status      # current layout, focus, overlays, zoom and file/mod errors
herdr-app commands    # available commands, arguments and descriptions
```

`ls` and `status` talk to the running window, not a new app. `commands`
prints the built-in command list even without an open window. Do not launch bare
`herdr-app` to inspect it: that opens or raises the window. Do not stop,
signal or restart the person's app or core. A window closing does not kill
its terminals.

`app.check_updates` checks for newer releases. Settings reports "Up to date"
only after a successful check; on failure, check the connection and retry.

## Show something when asked

New spaces and tabs are shown immediately: only create them when asked.
Pick an explicit, useful name for every new space and tab; don't rely on
default names. Use IDs from `ls` rather than guessing or acting on the wrong
focused pane.

```sh
herdr-app do space.new --name api --folder /path/to/api
herdr-app do tab.new --name "fix login" --argv '["claude"]' --task "Look at the login bug"
herdr-app do pane.split --direction right --pane p12
herdr-app do agent.focus --terminal t7
```

For a remote space:

```sh
herdr-app do space.new --name "remote api" --machine vps --folder /srv/api
```

The folder is on that machine; tabs and splits in the space stay there.
New-space keys and clicks follow the focused space's machine. Script commands
without `--machine` still use this computer; `--machine ''` explicitly chooses it.
The agent menu checks and starts agents in the remote Unix user's
login/interactive shell (sh, bash, zsh, dash, ksh or fish), including its
configured PATH. Other shells keep the sh launcher.
`terminal.open --folder /path --place down` starts the split in that folder,
including when `--argv` supplies a program. Without `--folder`, it follows the
focused terminal's folder.
`hc machine ls` lists machines. Use `hc run --on vps ...`, `hc exec --on vps ...`
and `hc file ... --on vps ...` for remote work, not your local file tools.

`do` accepts `--key value` arguments (JSON for arrays/objects) or one JSON
object. Unknown argument names fail and list valid names. Target IDs (`id`,
`pane`, `space`, `terminal`) must be strings; other non-null types fail before
the current-target default can apply. Null keeps its omitted-argument meaning.
Use `commands` to confirm the command's exact shape:

```sh
herdr-app do pane.split '{"direction":"right","pane":"p12"}'
```

`terminal.search` opens a find bar in the focused terminal. It searches that
terminal's screen and scrollback; Enter and Shift-Enter move between matches,
Escape closes the bar while its find field has focus, and each terminal keeps its own query (reopening selects it, so typing replaces it).
Clicking the terminal while the bar is open puts typing, including Escape, back in the program; the bar and its matches stay.

It prints the created IDs (for example `{ "pane": "...", "terminal": "..." }`)
or `{ "error": "..." }` and exits 1. Read the result, then inspect `ls` or
`status` to confirm. Commands invoked by an agent never open a missing-argument
dialog: supply all required arguments. A successful launch reply means the
terminal was created, not that its program started correctly. If it exits
with a nonzero code within two seconds, the window shows an error toast with
the exit code and last output lines.

A terminal started with hc opts into the window with `herdr.space=<id>`.
`herdr.tab=<id>` chooses its tab; without it, Herdr creates a tab in that space.
Unlabeled workers stay hidden. Do not add labels just to run a background
worker. Use app commands when the
user wants to see a new tab or split, hc for orchestration that need not change
the screen.

## Customize layouts, keys, or mods

First read `~/.config/herdr-app/AGENTS.md` (or `$HERDR_APP_HOME/AGENTS.md` if
set). It is the installed guide to settings, layouts, commands and mods.
Read the generated `.d.ts` files beside it for full API details; do not edit
those files or the generated guide. The app rewrites them on start.

- Home defaults to `~/.config/herdr-app`; `HERDR_APP_HOME` selects another.
- Set `terminal_context_menu: false` in `settings.json` to pass all right-clicks
  to panes, including Shift+right-click. See the installed guide for mouse tracking.
- Set `file_link_command` to an argv to open clicked file links with your own
  program (it gets the path, then the line). Use `HERDR_TERMINAL` to resolve
  `file:///` paths that exist only on a remote host. Set
  `file_link_plain_click: true` to include plain clicks on program hyperlinks.
- Set `new_spaces: "top"` to put new spaces first among their machine's spaces
  instead of last; commands with an explicit `index` keep it.
- Mods live in `mods/<name>/` with `main.js` and optional `mod.json`.
  They are trusted JavaScript with command and network access.
  `"focusable": true` in `mod.json` lets `pane.go` move onto a copy; it receives
  `"focus"` from `nextCommand()` and focuses its own keyboard handle.
- Shipped mods belong to Herdr: duplicate with `mod.clone` before editing.
  Shipped layouts likewise use `layout.clone` for a personal copy.
  Discover required arguments with `herdr-app commands`.
- Saving reloads config; errors appear in `status` and retain the previous version.
  For root-image or looping MP4 changes, run `herdr-app do layout.refresh_background`.
  MP4 rotation can show the clip's full-brightness `.first.jpg` during decoder startup or reduced motion. The matching dimmed JPEG is the fallback.
  On Linux and macOS a complete `.scene.json` wallpaper beside the resolved clip uses a GPU shader. A particle list uses a wind map; an object with `particles` and `cutouts` uses pivoted layers. Refresh after changing its layers.
  The `program` field selects a shader built into Herdr. For `WallpaperPainting` files see the wallpaper instructions in `AGENTS.md`.
  On Linux an object with `opaque` (solid vertex count) and `period` (loop seconds) selects a 3D scene with `.mesh`, `.surface.jpg` and `.plate.jpg` beside the clip. macOS plays the MP4 for these meshes.
  A `program` of `warm-reboot`, `soundings` or `midnight-koi` uses shared textures from `ultrawide/` with an `anchor` from 0 (left) to 1 (right).
- Make only the requested change. Don't touch unrelated mods or settings.
- Use theme colors. Do not retain a mod's `cx` across callbacks; each
  callback receives its own. Native animations, not redraw timers, keep
  the window cheap to run. Root `on_size_change((size, cx) => …)` reports
  logical pixels after layout, including resizes without pointer movement.
  Optional `View.close(cx)` gets one bounded final call; start cleanup there,
  not in an earlier task. The installed guide explains its 250 ms quit budget
  and which cleanup commands go out before shutdown.

After every mod change:

```sh
herdr-app check ~/.config/herdr-app/mods/<name>
herdr-app status
herdr-app shot /tmp/mod.png   # then look at the picture
```

`check` loads the mod and renders it once. It exits nonzero with the exact
error. Never call a mod done without a passing check. Then confirm it is
shown correctly in the running window with `shot`; don't claim a visual
check you haven't made.

`herdr-app shot [file.png]` saves the window's last frame and prints its
absolute path (default: `herdr-shot.png` in your current folder). It is the
app's own rendering at full pixel size: terminals, images, overlays and
floats included, even when the window is covered or minimized. No screen
capture or permissions. It needs a running window that has drawn a frame;
`HERDR_APP_HOME` selects the window, as for `status`.

## Problems and safety

If Herdr misbehaves, `herdr-app feedback "<what happened>"` drafts a report.
The person reviews and sends it; it does not silently send feedback.

Never experiment with pointer/key automation on the person's real display.
When developing the app on Linux, its `scripts/sandbox` provides an isolated
home, core and display: `up`, `do`, `status`, `shot`, then `down` when done.
Never stop a server or session you didn't start.
