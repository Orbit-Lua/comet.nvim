-- Generate docs/reference/api.md from the public annotations in lua/ and the
-- defaults of comet.config. With --check, fail when the file is stale instead.
-- scripts/check-files.sh runs it, because its Nix shell has the language server.
local OUTPUT = "docs/reference/api.md"
local COMMAND = "just reference"

---Return each class of lua/ by name, as lua-language-server exports it.
---@return table<string, table>
local function read_classes()
  local directory = vim.fn.tempname()
  vim.fn.mkdir(directory, "p")
  local command =
    { "lua-language-server", "--doc=" .. vim.fn.getcwd() .. "/lua" }
  vim.list_extend(
    command,
    { "--doc_out_path=" .. directory, "--logpath=" .. directory .. "/log" }
  )
  local result = vim.system(command):wait()
  assert(result.code == 0, result.stderr)
  local text = table.concat(vim.fn.readfile(directory .. "/doc.json"), "\n")
  local classes = {}
  for _, entry in ipairs(vim.json.decode(text)) do
    classes[entry.name] = entry
  end
  return classes
end

---Return a field as a reader writes it: `name`, or `name(argument, optional?)`.
---@param field table
---@param prefix string
---@return string
local function signature(field, prefix)
  local value = field.extends.types and field.extends.types[1] or {}
  if value.type ~= "doc.type.function" then
    return prefix .. field.name
  end

  local arguments = {}
  for _, argument in ipairs(value.args) do
    local name = argument.name[1] or argument.name["[1]"]
    if name ~= "self" then
      local optional = argument.view:sub(-1) == "?" and "?" or ""
      arguments[#arguments + 1] = name .. optional
    end
  end
  return ("%s%s(%s)"):format(prefix, field.name, table.concat(arguments, ", "))
end

local classes = read_classes()
local defaults = require("comet.config").defaults
local lines = {
  ("<!-- Generated from the annotations in `lua/` by `%s`. Do not edit. -->"):format(
    COMMAND
  ),
  "",
  "# API reference",
}

---Add the table of one class.
---@param title string
---@param class string
---@param prefix? string Text before each name. Only functions are listed then.
local function section(title, class, prefix)
  local options = class == "CometOpts"
  local head = options and "| Option | Default | Description |"
    or prefix and "| Method | Description |"
    or "| Field | Description |"
  vim.list_extend(lines, { "", "## " .. title, "", head })
  lines[#lines + 1] = options and "| --- | --- | --- |" or "| --- | --- |"

  local fields = assert(classes[class], "no class " .. class).fields
  table.sort(fields, function(left, right)
    return left.start[1] < right.start[1]
  end)
  for _, field in ipairs(fields) do
    local name = signature(field, prefix or "")
    if field.name:sub(1, 1) ~= "_" and (not prefix or name:sub(-1) == ")") then
      local where = class .. "." .. field.name
      local text = assert(field.rawdesc, where .. " has no description")
      local cells = { "`" .. name .. "`" }
      if options then
        local default = defaults[field.name]
        cells[2] = default == nil and "unset"
          or "`" .. vim.inspect(default) .. "`"
      end
      cells[#cells + 1] = text:gsub("\n", " "):gsub("|", "\\|")
      lines[#lines + 1] = "| " .. table.concat(cells, " | ") .. " |"
    end
  end
end

section("Options", "CometOpts")
section("Output rules", "CometOutputRule")
section("Commands", "CometCommand")
section("Context methods", "CometCtx", "ctx:")
section("Selection options", "CometSelectOpts")
section("Terminal options", "CometTerminalOpts")
section("Command-entry options", "CometCommandOpts")
section("Completion requests", "CometCompletionRequest")
section("Completion items", "CometCompletionItem")

if arg[1] == "--check" then
  local current = vim.fn.filereadable(OUTPUT) == 1 and vim.fn.readfile(OUTPUT)
  if not vim.deep_equal(current, lines) then
    io.stderr:write(OUTPUT .. " is stale; run: " .. COMMAND .. "\n")
    os.exit(1)
  end
else
  vim.fn.mkdir(vim.fs.dirname(OUTPUT), "p")
  assert(vim.fn.writefile(lines, OUTPUT) == 0)
end
