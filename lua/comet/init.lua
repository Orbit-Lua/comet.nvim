local config = require("comet.config")
local events = require("comet.ui.events")
local filter = require("comet.filter")
local render = require("comet.ui.render")
local state = require("comet.state")
local window = require("comet.ui.window")

local M = {}

--- Set global defaults. Raises an error for an unknown key or a wrong type.
---@param opts? CometOpts
M.setup = function(opts)
  config.setup(opts)
end

--- Open the two-panel picker UI.
---@param commands CometCommand[] Array of Command Specs
---@param opts? CometOpts User options; invalid options raise before any window changes
M.open = function(commands, opts)
  local resolved_opts = config.resolve(opts)

  if state.is_open() then
    local current_S = state.get()
    local is_same_plugin = current_S.session_id == resolved_opts.session_id
    window.close()

    if is_same_plugin then
      return
    end
  end

  -- Calculate Layout Mathematics
  local total_w = math.floor(vim.o.columns * 0.86)
  local total_h = math.floor(vim.o.lines * 0.78)
  local list_h = total_h - 3

  -- Initialize Core State
  state.init(commands, resolved_opts, { list_h = list_h })

  -- A reopen keeps the query, not the list: the commands of this call can
  -- differ, and the actions of an earlier call must not run. The root query
  -- of a restored nested page is the saved query of its first page.
  local S = state.get()
  local root_query = S.sub_stack[1] and S.sub_stack[1].saved_query
    or S.last_query
  filter.filter_commands(root_query)

  -- Build Windows and Map Buffers
  window.create_layout(total_w, total_h)

  -- Setup Listeners
  events.setup()

  -- Render UI
  render.list()
  render.update_output_title()

  -- UX
  if resolved_opts.insert_mode then
    vim.cmd("startinsert")
  end
end

return M
