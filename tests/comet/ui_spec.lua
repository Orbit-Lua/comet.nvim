-- Drives real floating windows through comet.open and the buffer-local
-- keymaps that events.setup installs.
local comet = require("comet")
local state = require("comet.state")
local window = require("comet.ui.window")
local api = vim.api

---@param buf integer
---@param mode string
---@param lhs string
local function press(buf, mode, lhs)
  local key = api.nvim_replace_termcodes(lhs, true, true, true)
  for _, map in ipairs(api.nvim_buf_get_keymap(buf, mode)) do
    if api.nvim_replace_termcodes(map.lhs, true, true, true) == key then
      assert(map.callback, "mapping has no callback: " .. lhs)
      return map.callback()
    end
  end
  error(("no %s mapping for %s"):format(mode, lhs))
end

---@param text string
local function type_query(text)
  local S = state.get()
  api.nvim_buf_set_lines(S.input_buf, 0, -1, false, { S.prompt .. text })
  api.nvim_exec_autocmds("TextChangedI", { buffer = S.input_buf })
end

local function list_lines()
  return api.nvim_buf_get_lines(state.get().list_buf, 0, -1, false)
end

local function output_lines()
  return api.nvim_buf_get_lines(state.get().output_buf, 0, -1, false)
end

local function input_title()
  local title = api.nvim_win_get_config(state.get().input_win).title
  return vim.trim(title[1][1])
end

local function output_title()
  return api.nvim_win_get_config(state.get().output_win).title[1][1]
end

local commands = {
  {
    name = "Alpha build",
    action = function(ctx)
      ctx:append("alpha ran")
    end,
  },
  {
    name = "Beta pick",
    action = function(ctx)
      ctx:select({ "one", "two" }, {
        title = "Pick one",
        on_select = function(item, child)
          child:append("picked " .. item)
        end,
      })
    end,
  },
}

local opts = { session_id = "ui-spec", insert_mode = false }

describe("comet floating UI", function()
  before_each(function()
    state.persisted_states, state.running_tasks = {}, {}
    comet.open(commands, opts)
  end)

  after_each(function()
    if state.is_open() then
      window.close()
    end
  end)

  it("opens three floating windows", function()
    local S = state.get()
    for _, win in ipairs({ S.input_win, S.list_win, S.output_win }) do
      assert.is_true(api.nvim_win_is_valid(win))
      assert.are.equal("editor", api.nvim_win_get_config(win).relative)
    end
    assert.are.equal(S.input_win, api.nvim_get_current_win())
  end)

  it("filters the list from typed input", function()
    type_query("beta")
    local lines = table.concat(list_lines(), "\n")
    assert.is_truthy(lines:find("Beta pick", 1, true))
    assert.is_falsy(lines:find("Alpha build", 1, true))
  end)

  it("runs the selected action with <CR> and moves with <C-j>", function()
    local S = state.get()
    press(S.input_buf, "i", "<CR>")
    assert.are.same(
      { "alpha ran" },
      vim.tbl_filter(function(line)
        return line ~= ""
      end, output_lines())
    )

    press(S.input_buf, "i", "<C-j>")
    assert.are.equal(2, state.get().selected)
  end)

  it("pops a submenu with <Esc> and then closes", function()
    local S = state.get()
    type_query("beta")
    press(S.input_buf, "n", "<CR>")
    assert.are.equal("Pick one", input_title())

    press(S.input_buf, "n", "<CR>")
    assert.is_truthy(table.concat(output_lines(), "\n"):find("picked one"))

    press(S.input_buf, "n", "<Esc>")
    assert.are.equal("ui-spec", input_title())
    assert.is_true(state.is_open())

    press(S.input_buf, "n", "q")
    assert.is_false(state.is_open())
  end)

  it("moves focus to the output panel and back", function()
    local S = state.get()
    press(S.input_buf, "n", "<C-l>")
    assert.are.equal(S.output_win, api.nvim_get_current_win())
    press(S.output_buf, "n", "<Esc>")
    assert.are.equal(S.input_win, api.nvim_get_current_win())
  end)

  it("keeps the focus that a terminal action asks for", function()
    window.close()
    local restored = false
    comet.open({
      {
        name = "Attach",
        action = function(ctx)
          ctx:terminal(42, { on_input = function() end })
          -- Runs after the callback that ends the action.
          vim.schedule(function()
            vim.schedule(function()
              restored = true
            end)
          end)
        end,
      },
    }, opts)
    local S = state.get()
    press(S.input_buf, "n", "<CR>")
    assert.is_true(vim.wait(1000, function()
      return restored
    end))
    assert.are.equal(S.output_win, api.nvim_get_current_win())
    assert.is_truthy(output_title():find("(focused)", 1, true))
  end)

  it("shows the real focus in the output title", function()
    local S = state.get()
    api.nvim_set_current_win(S.output_win)
    assert.is_truthy(output_title():find("(focused)", 1, true))
    api.nvim_set_current_win(S.input_win)
    assert.is_nil(output_title():find("(focused)", 1, true))
  end)

  it("closes when the same session opens again", function()
    comet.open(commands, opts)
    assert.is_false(state.is_open())
  end)

  it("closes when one of its windows closes", function()
    api.nvim_win_close(state.get().list_win, true)
    assert.is_true(vim.wait(1000, function()
      return not state.is_open()
    end))
  end)
end)

---@param names string[]
---@param ran string[] receives the name of each action that runs
---@return CometCommand[]
local function command_list(names, ran)
  return vim.tbl_map(function(name)
    return {
      name = name,
      action = function()
        table.insert(ran, name)
      end,
    }
  end, names)
end

---@param commands_ CometCommand[]
---@param insert_mode boolean
---@param session_id string
local function reopen(commands_, insert_mode, session_id)
  window.close()
  comet.open(commands_, { session_id = session_id, insert_mode = insert_mode })
  if insert_mode then
    -- A terminal sends this after startinsert. A headless editor does not.
    api.nvim_exec_autocmds("TextChangedI", { buffer = state.get().input_buf })
  end
end

describe("comet reopen", function()
  before_each(function()
    state.persisted_states, state.running_tasks = {}, {}
  end)

  after_each(function()
    if state.is_open() then
      window.close()
    end
    vim.cmd("stopinsert")
  end)

  it("restores the query and the selection in insert mode", function()
    local ran = {}
    local list = command_list({ "Status", "Stage files", "Log" }, ran)
    comet.open(list, { session_id = "reopen-query", insert_mode = true })
    type_query("sta")
    press(state.get().input_buf, "i", "<C-j>")

    reopen(list, true, "reopen-query")

    local S = state.get()
    local input = api.nvim_buf_get_lines(S.input_buf, 0, 1, false)[1]
    assert.are.equal(S.prompt .. "sta", input)
    assert.are.equal("sta", S.last_query)
    local rows = table.concat(list_lines(), "\n")
    assert.is_truthy(rows:find("Stage files", 1, true))
    assert.is_falsy(rows:find("Log", 1, true))
    assert.are.equal(2, S.selected)
  end)

  for _, insert_mode in ipairs({ false, true }) do
    it(
      ("lists the commands of the reopening call (insert_mode = %s)"):format(
        tostring(insert_mode)
      ),
      function()
        local ran = {}
        local session_id = "reopen-list-" .. tostring(insert_mode)
        comet.open(
          command_list({ "Old one", "Old two" }, ran),
          { session_id = session_id, insert_mode = insert_mode }
        )

        reopen(
          command_list({ "New one", "New two" }, ran),
          insert_mode,
          session_id
        )

        local rows = table.concat(list_lines(), "\n")
        assert.is_truthy(rows:find("New one", 1, true))
        assert.is_truthy(rows:find("New two", 1, true))
        assert.is_falsy(rows:find("Old", 1, true))
        press(state.get().input_buf, insert_mode and "i" or "n", "<CR>")
        assert.are.same({ "New one" }, ran)
      end
    )
  end

  it("filters the commands of the reopening call by the kept query", function()
    local ran = {}
    comet.open(
      command_list({ "Old one", "Old two" }, ran),
      { session_id = "reopen-filter", insert_mode = true }
    )
    type_query("t")

    reopen(
      command_list({ "New one", "New two", "New three" }, ran),
      true,
      "reopen-filter"
    )

    local rows = table.concat(list_lines(), "\n")
    assert.is_truthy(rows:find("New two", 1, true))
    assert.is_truthy(rows:find("New three", 1, true))
    assert.is_falsy(rows:find("one", 1, true))
    assert.is_falsy(rows:find("Old", 1, true))
  end)

  it("restores a nested page only for the same command names", function()
    local ran = {}

    ---@param call string
    ---@param names string[]
    local function pickers(call, names)
      return vim.tbl_map(function(name)
        return {
          name = name,
          action = function(ctx)
            table.insert(ran, call .. " " .. name)
            ctx:select({ "Debug", "Release" }, {
              title = "Configuration",
              on_select = function(item)
                table.insert(ran, call .. " " .. item)
              end,
            })
          end,
        }
      end, names)
    end

    comet.open(
      pickers("first", { "Build", "Test" }),
      { session_id = "reopen-page", insert_mode = false }
    )
    type_query("e")
    press(state.get().input_buf, "n", "<CR>")
    assert.are.equal("Configuration", input_title())

    reopen(pickers("second", { "Build", "Test" }), false, "reopen-page")
    assert.are.equal("Configuration", input_title())
    assert.is_truthy(list_lines()[1]:find("Debug", 1, true))

    reopen(pickers("third", { "Test", "Build" }), false, "reopen-page")
    assert.are.equal("reopen-page", input_title())
    assert.are.equal("e", state.get().last_query)
    assert.is_truthy(list_lines()[1]:find("Test", 1, true))
    ran = {}
    press(state.get().input_buf, "n", "<CR>")
    assert.are.same({ "third Test" }, ran)
  end)
end)
