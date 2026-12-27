local M = {}

---@type CometOpts
M.defaults = {
  session_id = "Comet",
  -- root_title is optional and will default to session_id if not provided
  insert_mode = true,
  block_while_running = true,
  remember_page = true,
  show_icons = true,
  default_icon = nil,
  output_rules = {},
}

--- Lua type of each accepted option. `root_title` and `default_icon` default
--- to nil, so the defaults table cannot supply their types.
---@type table<string, type>
local shape = {
  session_id = "string",
  root_title = "string",
  insert_mode = "boolean",
  block_while_running = "boolean",
  remember_page = "boolean",
  show_icons = "boolean",
  default_icon = "string",
  output_rules = "table",
}

--- Type of each field of an output rule. Both fields are required.
---@type table<string, type>
local rule_shape = { pattern = "string", highlight = "string" }

---@type CometOpts
M.values = vim.deepcopy(M.defaults)

--- Compile the pattern of an output rule. The match does not follow the
--- user's 'ignorecase'.
---@param pattern string
---@return vim.regex
M.output_regex = function(pattern)
  return vim.regex("\\C" .. pattern)
end

--- Raise an error that names the first bad output rule and its field.
---@param rules table
local function validate_output_rules(rules)
  if not vim.islist(rules) then
    error("comet: opts.output_rules: expected list, got table", 0)
  end

  for index, rule in ipairs(rules) do
    local where = ("comet: opts.output_rules[%d]"):format(index)
    if type(rule) ~= "table" then
      error(("%s: expected table, got %s"):format(where, type(rule)), 0)
    end

    for field in pairs(rule) do
      if rule_shape[field] == nil then
        error(("%s.%s: unknown field"):format(where, tostring(field)), 0)
      end
    end

    for field, expected in pairs(rule_shape) do
      local got = type(rule[field])
      if got ~= expected then
        local message = "%s.%s: expected %s, got %s"
        error(message:format(where, field, expected, got), 0)
      end
    end

    local ok, err = pcall(M.output_regex, rule.pattern)
    if not ok then
      error(("%s.pattern: %s"):format(where, tostring(err)), 0)
    end
  end
end

--- Raise an error that names the first unknown key or wrong type.
---@param opts any
M.validate = function(opts)
  if opts == nil then
    return
  end
  if type(opts) ~= "table" then
    error(("comet: opts: expected table, got %s"):format(type(opts)), 0)
  end

  for key, value in pairs(opts) do
    local expected = shape[key]
    if expected == nil then
      error(("comet: opts.%s: unknown option"):format(tostring(key)), 0)
    end
    if type(value) ~= expected then
      local message = "comet: opts.%s: expected %s, got %s"
      error(message:format(key, expected, type(value)), 0)
    end
  end

  if opts.output_rules then
    validate_output_rules(opts.output_rules)
  end
end

--- Set global default options. Invalid options leave the previous values.
---@param opts? CometOpts
M.setup = function(opts)
  M.validate(opts)
  M.values = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
end

--- Merge validated incoming options with the global defaults.
---@param opts? CometOpts
---@return CometOpts
M.resolve = function(opts)
  M.validate(opts)
  -- If `open` is called with local opts, override the global `M.values`
  return vim.tbl_deep_extend("force", vim.deepcopy(M.values), opts or {})
end

return M
