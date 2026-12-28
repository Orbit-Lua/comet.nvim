<!-- Generated from the annotations in `lua/` by `just reference`. Do not edit. -->

# API reference

## Options

| Option | Default | Description |
| --- | --- | --- |
| `session_id` | `"Comet"` | Namespace for remembered UI state, output and tasks. |
| `root_title` | unset | Title of the root page. Without it, the title is `session_id`. |
| `insert_mode` | `true` | Start in insert mode when the palette opens. |
| `block_while_running` | `true` | Block a new action on a page while its task runs. |
| `remember_page` | `true` | Restore the page stack, selection and query on reopen. A nested page returns only when the command names are the same, in the same order. |
| `show_icons` | `true` | Show item icons. |
| `default_icon` | unset | Icon for an item without its own icon. |
| `output_rules` | `{}` | Color rules for output lines. Comet tries them before the built-in rules. |

## Output rules

| Field | Description |
| --- | --- |
| `pattern` | Vim regular expression. It matches case, unless it holds `\c`. |
| `highlight` | Highlight group of a line that matches. |

## Commands

| Field | Description |
| --- | --- |
| `name` | Required. Name in the list. |
| `icon` | Icon before the name. |
| `icon_hl` | Highlight group of the icon. Default `String`. |
| `desc` | Text that the filter also searches. |
| `action(ctx)` | Required. Runs when the user selects the command. |

## Context methods

| Method | Description |
| --- | --- |
| `ctx:write(lines)` | Append a string or a list of lines to this page's output. |
| `ctx:clear()` | Clear this page's output. |
| `ctx:done(job_id?)` | Set the task result to done. Pass the job ID when a stopped job can finish after a newer one. |
| `ctx:error(job_id?)` | Set the task result to error. The job ID works as in `ctx:done()`. |
| `ctx:append(line)` | Append a line to this page's output. An empty string appends an empty line. |
| `ctx:writer()` | Return a function for the `on_stdout` or `on_stderr` data of one job. It joins a line that chunks split. |
| `ctx:start_async_task(job_id, abort_fn?)` | Track a running Neovim job. Comet stops it with `jobstop`, or with `abort_fn(job_id, ctx)`. |
| `ctx:terminal(job_id, opts?)` | Accept line input for that job from the output panel, and focus the panel. |
| `ctx:update(items)` | Replace the active list. Return `false` when this context's page is no longer visible. |
| `ctx:set_status(status)` | Set the status in the output title. |
| `ctx:select(items, opts)` | Open a nested selection page. An item is a string, or a table with `name` and optional `desc`, `icon` and `icon_hl`. |
| `ctx:command(opts)` | Open a command-entry page. |

## Selection options

| Field | Description |
| --- | --- |
| `title` | Page title. Default `Select`. |
| `multi_select` | Let `<Tab>` mark items. |
| `on_select(item_or_items, ctx)` | Receives the selected item, or the list of marked items with `multi_select`. |
| `on_cancel()` | Runs when the user closes the page. |

## Terminal options

| Field | Description |
| --- | --- |
| `on_input(text)` | Send a line by another transport than `chansend`. |
| `prompt` | Input prompt. Default `stdin> `. |
| `abort_fn(job_id, ctx)` | Stop function, when no `ctx:start_async_task()` tracks the job yet. |

## Command-entry options

| Field | Description |
| --- | --- |
| `complete(request, reply)` | Required. Compute suggestions and call `reply(items, error)`. Return a function to cancel obsolete work. |
| `submit(text, ctx)` | Required. Run the submitted input. |
| `title` | Page title. Default `Command`. |
| `initial` | Transient initial input, such as a command prefix. |

## Completion requests

| Field | Description |
| --- | --- |
| `text` | Input text after the prompt. |
| `cursor` | Zero-based UTF-8 byte offset in `text`. |

## Completion items

| Field | Description |
| --- | --- |
| `label` | Text shown in the list. |
| `text` | Replacement text. |
| `start` | Zero-based start byte of the replaced range. |
| `finish` | Zero-based, end-exclusive byte of the replaced range. |
