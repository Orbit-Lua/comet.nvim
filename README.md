# comet.nvim

A two-panel command palette for Neovim: search actions on the left, keep each action's output on the right.

[![Validate](https://github.com/Orbit-Lua/comet.nvim/actions/workflows/validate.yml/badge.svg?branch=main)](https://github.com/Orbit-Lua/comet.nvim/actions/workflows/validate.yml?query=branch%3Amain) [![Neovim 0.10+](https://img.shields.io/badge/Neovim-0.10%2B-57A143?logo=neovim&logoColor=white)](https://neovim.io/) [![License: GPL-3.0-or-later](https://img.shields.io/badge/License-GPL--3.0--or--later-blue.svg)](LICENSE)

![The palette runs git status, stages two marked files and keeps its query and output when it opens again; the shell then shows the staged files](docs/images/demo.gif)

comet.nvim suits project commands and interactive local jobs that need a small UI and persistent output.
It has no runtime plugin dependencies.
It registers no user command; your configuration opens it.

## Install

Requirements:

- Neovim 0.10 or newer. CI tests Neovim 0.10, 0.12 and 0.13 on Linux, and Neovim 0.13 on Windows.
- Optional: a font with the glyphs that you use as icons.

Install with [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{ "Orbit-Lua/comet.nvim" }
```

## Usage

Map a key that opens a list of commands:

```lua
vim.keymap.set("n", "<leader>tt", function()
  require("comet").open({
    {
      name = "Say hello",
      desc = "Write a line in the output panel",
      action = function(ctx)
        ctx:clear()
        ctx:append("Hello from Comet")
      end,
    },
  }, {
    session_id = "Project Tasks",
    default_icon = "󰈚 ",
  })
end, { desc = "Open project tasks" })
```

Press `<leader>tt`, then `<CR>` on **Say hello**.
The right panel shows `Hello from Comet`.
A call to `open()` with the `session_id` of the open palette closes it.
The palette starts in insert mode, so press `<C-l>` first: `<leader>tt` then closes the palette from the output panel.
Give each workspace its own `session_id` to keep its pages, tasks and output apart.

## Features

- A filter without case on the names and descriptions of root actions and submenu items. It matches the typed text as a substring.
- Nested selection pages with optional `<Tab>` multi-select.
- One output buffer for each page, and a remembered page, selection and query for each session. A reopen lists the commands of that call.
- Async job status, `<C-c>` cancellation, and line input for interactive jobs.
- List updates through `ctx:update(items)`. Comet ignores an update from a page that is no longer visible.
- Icons for each item, and an optional session `default_icon` for items without one.

![Ctrl-C stops a running job, the output panel answers the question of a second job, and a command-entry page completes a Git command](docs/images/jobs.gif)

## Commands and context

Each root command has a `name` and an `action(ctx)` callback.
`icon`, `icon_hl` and `desc` are optional:

```lua
{
  name = "Build",
  icon = "󰒓 ",
  desc = "Build the selected project",
  action = function(ctx)
    ctx:select({ "Debug", "Release" }, {
      title = "Build configuration",
      on_select = function(configuration, child)
        child:append("Selected " .. configuration)
      end,
    })
  end,
}
```

| Context method | Use |
| --- | --- |
| `ctx:append(line)` / `ctx:write(lines)` | Append a line, or a string or list of lines, to this page's output. `ctx:append("")` appends an empty line. |
| `ctx:writer()` | Return a function for the `on_stdout` or `on_stderr` data of one job. It joins a line that chunks split. See below. |
| `ctx:clear()` | Clear this page's output. |
| `ctx:select(items, opts)` | Open a nested selection page. `opts` holds `title`, `on_select`, `multi_select` and `on_cancel`. |
| `ctx:update(items)` | Replace the active list. Returns `false` when this context's page is no longer visible. |
| `ctx:start_async_task(job_id, abort_fn?)` | Track a running Neovim job. Comet stops it with `jobstop` by default. |
| `ctx:terminal(job_id, opts?)` | Accept line input for that job from the output panel, and focus the panel. See the options below. |
| `ctx:done(job_id?)` / `ctx:error(job_id?)` | Set the task result. Pass the job ID when a stopped job can finish after a newer one. |
| `ctx:set_status(status)` | Set the status in the output title. |
| `ctx:command(opts)` | Open a command-entry page. See below. |

Submenu items are strings, or tables with `name` and optional `desc` and `icon`.
`ctx:select()` calls `on_select(item, child_ctx)`.
With `multi_select = true`, `<Tab>` marks items, and `<CR>` calls `on_select(items, child_ctx)` with the marked items.
`<Esc>` or `q` on the page calls `on_cancel()`.

| `ctx:terminal` option | Use |
| --- | --- |
| `on_input(text)` | Send a line by another transport than `chansend`. |
| `prompt` | Input prompt. Default `stdin> `. |
| `abort_fn(job_id, ctx)` | Stop function, when no `ctx:start_async_task()` tracks the job yet. |

For an interactive job:

1. Start the job with `vim.fn.jobstart`.
2. Call `ctx:start_async_task(job_id)`, then `ctx:terminal(job_id)`.
3. Focus the output panel and press `i` or `a` to send a line to the job.

Create one writer for each stream of a job:

```lua
local out, err = ctx:writer(), ctx:writer()
local job_id = vim.fn.jobstart({ "make" }, {
  on_stdout = function(_, data)
    out(data)
  end,
  on_stderr = function(_, data)
    err(data)
  end,
})
ctx:start_async_task(job_id)
```

- A line without a line end shows at once, and the next chunk of that writer continues it.
- Another writer, `ctx:append()` or `ctx:write()` starts a new line.
- Text after a carriage return replaces the line.

### Command-entry pages

`ctx:command(opts)` opens a transient page with free text input and completion.

| Option | Use |
| --- | --- |
| `complete(request, reply)` | Required. Compute suggestions and call `reply(items, error)`. Return a function to cancel obsolete work. |
| `submit(text, ctx)` | Required. Run the submitted input. |
| `title` | Page title. Default `Command`. |
| `initial` | Transient initial input, such as a command prefix. |

- The request holds `text` and a zero-based UTF-8 byte `cursor`.
- Each suggestion holds `label`, replacement `text`, and optional `start` and `finish`.
- `start` and `finish` are zero-based, end-exclusive UTF-8 byte offsets. Without them, the suggestion inserts at the request cursor.
- Comet ignores a reply from an older input, cursor, page or session.
- `<Tab>` accepts the selected suggestion. `<CR>` submits the input as typed.
- Comet clears the input after a submission, and does not restore it after the palette closes.
- When a command page closes, the next open shows its parent page.
- Your callbacks own command parsing, provider errors, execution and credential handling.

## Keymaps

The input panel has these keys:

| Key | Mode | Action |
| --- | --- | --- |
| `<CR>` | Insert, normal | Run the selected action. |
| `<C-j>`, `<C-n>` / `<C-k>`, `<C-p>` | Insert, normal | Move down / up through the results. |
| `<Down>` / `<Up>` | Insert | Move down / up through the results. |
| `j` / `k` | Normal | Move down / up through the results. |
| `gg`, `G` | Normal | Jump to the first or last result. |
| `<Tab>` | Insert, normal | Mark an item on a multi-select page. |
| `<C-l>` / `<C-h>` | Insert, normal | Focus the output panel / return to the input panel. |
| `<C-c>` | Insert, normal | Stop the running job of the current page. |
| `<Esc>` | Insert, normal | Close a submenu, or close the palette. |
| `q` | Normal | Close a submenu, or close the palette. |

The output panel has these keys, in normal mode:

| Key | Action |
| --- | --- |
| `i`, `a` | Send a line of input to the active terminal job. |
| `<C-c>` | Stop the running job of the current page. |
| `<Esc>`, `q`, `<C-h>` | Return to the input panel. |

## Output colors

Comet colors each output line by the first rule that matches it.
It tries the rules of the `output_rules` option first, then these built-in rules:

| A line that holds | Color |
| --- | --- |
| `$` and a space at its start | `Comment` |
| `✓` or `` | `DiagnosticOk` |
| `✗` or `` | `DiagnosticError` |
| `Warning` or `warning`, then white space | `DiagnosticWarn` |
| `Abort` or `abort`, then white space | `DiagnosticWarn` |
| `[Process Terminated by User]` | `DiagnosticWarn` |
| `Error` or `error`, then white space | `DiagnosticError` |

`✓` is U+2713 and `✗` is U+2717. Nerd Fonts lack U+2717, so the rules also match the Nerd Font icons U+F00C and U+F00D.

The built-in rules know no text of a specific tool. Supply such rules in `output_rules`:

```lua
require("comet").setup({
  output_rules = {
    { pattern = "^Build succeeded", highlight = "DiagnosticOk" },
    { pattern = [[\<FAILED\>]], highlight = "DiagnosticError" },
  },
})
```

- `pattern` is a [Vim regular expression](https://neovim.io/doc/user/pattern.html). It matches case, unless it holds `\c`.
- `highlight` is the highlight group of the line.
- Rules passed to `open()` replace the rules of `setup()`.

## Configuration

`setup(opts)` sets the global defaults.
Options passed to `open(commands, opts)` override them for that call.
`setup()` is optional.

| Option | Default | Effect |
| --- | --- | --- |
| `session_id` | `"Comet"` | Namespace for remembered UI state, output and tasks. |
| `root_title` | `session_id` | Title of the root page. |
| `insert_mode` | `true` | Start in insert mode when the palette opens. |
| `block_while_running` | `true` | Block a new action on a page while its task runs. |
| `remember_page` | `true` | Restore the page stack, selection and query on reopen. A nested page returns only when the command names are the same, in the same order. |
| `show_icons` | `true` | Show item icons. |
| `default_icon` | unset | Icon for an item without its own icon. |
| `output_rules` | `{}` | Color rules for output lines. See [Output colors](#output-colors). |

`setup()` and `open()` raise an error for an unknown option or a value of the wrong type.
The error names the option, such as `comet: opts.show_icon: unknown option`.
A bad output rule raises an error that names the rule and its field, such as `opts.output_rules[2].pattern`.
After a rejected `setup()`, the previous defaults stay.
A rejected `open()` changes no window.

Run `:checkhealth comet` to check Neovim compatibility.

## License

Copyright (C) 2026 abner.

comet.nvim is free software under the GNU General Public License, version 3 or (at your option) any later version (GPL-3.0-or-later). See [LICENSE](LICENSE).

To contribute, read [AGENTS.md](AGENTS.md) for the development workflow and the checks.
