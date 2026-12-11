# Record the demo

[record.lua](record.lua) records `docs/images/demo.gif` in a disposable session.
The session cannot read your Neovim configuration, your data or your home directory.

| Asset | Tape | Story |
| --- | --- | --- |
| `docs/images/demo.gif` | [demo.tape](demo.tape) | A palette of Git tasks runs a job, filters, stages two marked files on a nested page, closes and opens again. The shell then shows the staged files. |

## Record

The host needs Linux with user namespaces, Nix and Git.
It also needs Bash, `script` and `unshare` from util-linux, and `fc-match` and `fc-query` from fontconfig.
One nixpkgs revision pins [VHS](https://github.com/charmbracelet/vhs), ffmpeg, Neovim and the font.

1. Commit the recorder, the tape and the fixture. Push the commit to `main`.
2. Run the recorder from the repository root:

   ```sh
   nix shell github:NixOS/nixpkgs/9166c1c574e359658c018c4a8a852ded7e553a18#{vhs,ffmpeg,neovim} -c nvim -l docs/demo/record.lua
   ```

3. Inspect the first, the middle and the last frame of the GIF, and the frame of each beat.
4. Commit the GIF. Write `Recorded from commit <sha>.` in the commit body, with the commit that the recorder printed.

Never run the recorder automatically. A run needs no network.

| Option | Effect |
| --- | --- |
| `--out DIR` | Also copy the GIF, the tape, the transcript and the status file to `DIR`. |
| `--rehearse` | Record a commit that is not on `origin/main` into `--out`. Publish nothing. |

## What a run does

1. It stops unless the worktree is clean and `HEAD` is an ancestor of `origin/main`.
2. It builds the pinned font and writes a fontconfig file that knows no other font.
3. It creates the session home in a new temporary directory under `/var/tmp`.
4. It runs the hidden setup in the session.
5. It runs the tape in VHS. ffmpeg reduces the GIF to 15 frames each second and 256 colors.
6. It runs the gates. Then it creates `docs/images/` and replaces `docs/images/demo.gif`.
7. It removes the temporary directory.

## The session

Each command runs in new user, mount, UTS, network and PID namespaces, as the mapped root.
There, `/home` holds only the account `demo`, `/tmp` is empty, and the host name is `demo`.
The network namespace has no interface but loopback.
The environment holds only `HOME`, `USER`, `LOGNAME`, `SHELL`, `PATH`, `TERM`, `COLORTERM`, `LANG` and the status file path.
`PATH` keeps your entries that resolve outside `/home`. Neovim must come from the pinned revision.

The session home holds these parts:

- `~/.local/share/nvim/site/pack/demo/start/comet.nvim` is a clone of the recorded commit, without its remote.
- `~/.config/nvim/init.lua` is a copy of [fixture/init.lua](fixture/init.lua). It defines the `:Tasks` command, which opens a palette of three Git commands.
- `~/project` is a copy of [fixture/project](fixture/project).

The hidden setup makes `~/project` a Git repository on `main`, with one commit that holds `README.md`.
`notes.md` and `todo.md` stay untracked.
The tape starts in `~/project`.

These are the limits of the session:

- The session has no network and no plugin manager. It loads comet.nvim as a package, with the default color scheme.
- Neovim, VHS, ffmpeg and the font come from the pinned nixpkgs revision. Git and Bash come from the host.
- The hidden setup creates the Git repository and its first commit.
- The palette commands come from `fixture/init.lua`. comet.nvim itself has no commands.
- The speed factor is 1. No stand-in exists.

## Gates

A gate that fails publishes nothing.

- **Source.** The worktree is clean, and `HEAD` is on `origin/main`. `--rehearse` skips the second check.
- **Tape.** The first typed line of the tape is hidden and enters the session.
- **Font.** `fc-match` resolves the regular and the bold font to the pinned package.
- **Tools.** In the session, `nvim` comes from `/nix/store`, and `nvim --version` reports the pinned version.
- **Plugin.** The plugin clone is at the recorded commit.
- **Clean trees.** The plugin clone has no change before and after the tape.
- **Fixture.** The session `init.lua` equals the fixture. `fixture/project/README.md`, the file on screen, holds no text that a wait seeks.
- **Project.** Before the tape, `~/project` holds only the three fixture files and `.git`, with `notes.md` and `todo.md` untracked. After it, the three files equal the fixture.
- **Beats.** Each `Wait+Screen` of the tape matches. A beat that fails stops VHS.
- **Statuses.** The shell ran only `nvim README.md` and `git status --short`, each with status 0.
- **Story.** After the tape, `notes.md` and `todo.md` are staged, and the project has one commit. The transcript shows the `git add` command, the two marks and the staged files after the last command.
- **Startup.** The transcript holds no `E1568`. Neovim prints it when the terminal does not answer a status request, and only the first frame can show it.
- **Glyphs.** Each character of the transcript above U+007E is in the pinned regular font. The font has no fallback, so a missing glyph shows as a box.
- **Identifiers.** The transcript, without terminal controls, holds none of the patterns below.
- **Budget.** The GIF is 1280x720, 35 s or shorter, and 2 000 000 bytes or smaller.

The identifier gate searches for these patterns, with your account and host name:

- `-dirty`
- `/home/<account>` and `C:\Users\<account>`
- `<account>@` and `@<hostname>`
- An email address other than `git@<host>`
