-- Centralized state management and type definitions for Comet.nvim

---@class CometCommand
---@field name string Required. Name in the list.
---@field icon? string Icon before the name.
---@field icon_hl? string Highlight group of the icon. Default `String`.
---@field desc? string Text that the filter also searches.
---@field action fun(ctx: CometCtx) Required. Runs when the user selects the command.

---@class CometMenuItem
---@field name string Display name of the item
---@field desc? string Text that the filter also searches
---@field icon? string Icon to display
---@field icon_hl? string Highlight group for the icon
---@field _idx? integer Position in the original list, set by Comet
---@field completion? CometCompletionItem Set on command-page suggestions

---@alias CometItem string|CometMenuItem|CometCommand

---@class CometOutputRule
---@field pattern string Vim regular expression. It matches case, unless it holds `\c`.
---@field highlight string Highlight group of a line that matches.

---@class CometOpts
---@field session_id? string Namespace for remembered UI state, output and tasks.
---@field root_title? string Title of the root page. Without it, the title is `session_id`.
---@field insert_mode? boolean Start in insert mode when the palette opens.
---@field block_while_running? boolean Block a new action on a page while its task runs.
---@field remember_page? boolean Restore the page stack, selection and query on reopen. A nested page returns only when the command names are the same, in the same order.
---@field show_icons? boolean Show item icons.
---@field default_icon? string Icon for an item without its own icon.
---@field output_rules? CometOutputRule[] Color rules for output lines. Comet tries them before the built-in rules.

---@class RunningTaskInfo
---@field abort_fn fun()|nil Function to call to signal the task to stop
---@field status "running"|"done"|"abort"|"error"|nil Current status of the task for UI display
---@field id integer|nil Job ID if applicable
---@field input_fn? fun(text: string) Sends a line of input to an interactive task
---@field input_prompt? string Prompt for that input

---@class CometOpenLine
---@field writer table Identity of the output stream that owns the line
---@field text string Text of the line so far
---@field returned boolean True when a carriage return ended the last chunk

---@class SubMenuState
---@field all_items CometItem[]
---@field items CometItem[]
---@field selected integer
---@field title string
---@field page_key string
---@field saved_query string
---@field multi_select boolean
---@field marked table<integer|CometItem, boolean> Marked items by `_idx`, or the string item
---@field on_select? fun(item_or_items: CometItem|CometItem[], ctx: CometCtx)
---@field kind? "command" Set on a command-entry page
---@field revision? integer Completion revision of a command page
---@field cancel_completion? fun()
---@field completion_input? CometCompletionRequest
---@field completion_error? boolean
---@field undo_levels? integer Input 'undolevels' before the command page opened
---@field on_cancel? fun()

---@class CometCommandPage: SubMenuState
---@field kind "command"
---@field command CometCommandOpts
---@field command_ctx CometCtx

---@class CometState
---@field commands CometCommand[]
---@field filtered CometCommand[]
---@field selected integer
---@field sub_stack SubMenuState[]
---@field last_query string
---@field prompt string
---@field list_h integer
---@field root_title string
---@field insert_mode boolean
---@field block_while_running boolean
---@field remember_page boolean
---@field show_icons boolean
---@field default_icon? string
---@field output_rules { regex: vim.regex, highlight: string }[]
---@field call_names string[] Names of the commands of the `open` call
---@field current_page_key string
---@field session_id string
---@field ns integer
---@field out_ns integer
---@field default_abort_fn fun(job_id: integer, ctx: CometCtx)
---@field input_buf? integer
---@field list_buf? integer
---@field output_buf? integer
---@field input_win? integer
---@field list_win? integer
---@field output_win? integer
---@field layout? boolean True after the windows are created

local config = require("comet.config")
local M = {}

-- ── Persistent Session State ──────────────────────────────────────────────────

--- Cache output buffers by page title to persist them across opens and depths
---@type table<string, integer>
M.output_buf_cache = {}

--- Mark the output buffers that hold output. An empty buffer and a buffer with
--- one empty line have the same content.
---@type table<integer, true?>
M.written = {}

--- Track the last output line of a buffer while its job has not ended it
---@type table<integer, CometOpenLine>
M.open_lines = {}

--- Track running tasks by page key to manage their lifecycle and UI state
---@type table<string, RunningTaskInfo>
M.running_tasks = {}

--- Store the UI state across closing and reopening
---@type table|nil
M.persisted_states = {}

---@type CometState|nil
local S = nil

--- Return an unambiguous identity for a page within a session.
---@param session_id string
---@param page_key string
---@return string
M.page_id = function(session_id, page_key)
  return tostring(#session_id)
    .. ":"
    .. session_id
    .. tostring(#page_key)
    .. ":"
    .. page_key
end

---@return string?
M.current_page_id = function()
  if not S then
    return nil
  end
  return M.page_id(S.session_id, S.current_page_key)
end

-- ── Active UI State ───────────────────────────────────────────────────────────

--- Check if the UI is currently open
---@return boolean
M.is_open = function()
  return S ~= nil and S.ns ~= nil
end

--- Get the current state object (Read/Write reference)
---@return CometState
M.get = function()
  if not S then
    error("Comet UI is closed. Cannot access active UI state.", 2)
  end

  return S
end

--- Clear current state (used when closing the UI)
M.clear = function()
  S = nil
end

--- Restore the remembered UI state of a session.
---
--- A nested page holds the items and callbacks of the call that opened it. It
--- returns only for a call with the same command names in the same order. Any
--- other call starts at the root page with the root query.
---@param session CometState
---@param remembered table
local function restore(session, remembered)
  session.selected = remembered.selected
  if vim.deep_equal(session.call_names, remembered.call_names) then
    session.sub_stack = vim.deepcopy(remembered.sub_stack)
    session.last_query = remembered.last_query
    session.current_page_key = remembered.current_page_key
    return
  end

  local first_page = remembered.sub_stack[1]
  session.last_query = first_page and first_page.saved_query
    or remembered.last_query
end

--- Initialize a new session state
---@param commands CometCommand[]
---@param opts CometOpts
---@param layout_opts { list_h: integer } Pre-calculated layout dimensions
M.init = function(commands, opts, layout_opts)
  local session_id = opts.session_id or "Comet"
  local root_title = opts.root_title or session_id

  S = {
    session_id = session_id,
    root_title = root_title,
    commands = commands,
    filtered = vim.deepcopy(commands),
    selected = 1,
    sub_stack = {},
    last_query = "",
    prompt = "  ",
    list_h = layout_opts.list_h,
    insert_mode = opts.insert_mode or false,
    block_while_running = opts.block_while_running ~= false,
    remember_page = opts.remember_page ~= false,
    show_icons = opts.show_icons ~= false,
    default_icon = opts.default_icon,
    output_rules = vim.tbl_map(function(rule)
      return {
        regex = config.output_regex(rule.pattern),
        highlight = rule.highlight,
      }
    end, opts.output_rules or {}),
    call_names = vim.tbl_map(function(command)
      return type(command) == "table" and command.name or command
    end, commands),
    current_page_key = root_title,
    ns = vim.api.nvim_create_namespace("CometUI"),
    out_ns = vim.api.nvim_create_namespace("CometUIOutput"),
    default_abort_fn = function(job_id, ctx)
      vim.fn.jobstop(job_id)
      ctx:append("\n[Process Terminated by User]")
      if M.running_tasks[ctx.page_id] then
        M.running_tasks[ctx.page_id].status = "abort"
      end
    end,
  }

  local p_state = M.persisted_states[S.session_id]
  if S.remember_page and p_state then
    restore(S, p_state)
  end
end

---@param page_key string
---@return string
M.page_id_for = function(page_key)
  local active = M.get()
  return M.page_id(active.session_id, page_key)
end

--- Helper to get current active list of items (root or sub-menu)
---@return CometItem[]
M.current_items = function()
  if not S then
    return {}
  end
  local sub = S.sub_stack[#S.sub_stack]
  return sub and sub.items or S.filtered
end

--- Helper to get current active selection index
---@return integer
M.current_selected = function()
  if not S then
    return 1
  end
  local sub = S.sub_stack[#S.sub_stack]
  return sub and sub.selected or S.selected
end

--- Helper to get current sub-menu state, if any
---@return SubMenuState|nil
M.current_sub = function()
  if not S or #S.sub_stack == 0 then
    return nil
  end
  return S.sub_stack[#S.sub_stack]
end

return M
