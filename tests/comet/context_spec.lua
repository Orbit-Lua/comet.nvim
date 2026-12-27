local comet = require("comet")
local context = require("comet.context")
local state = require("comet.state")

describe("comet.context", function()
  before_each(function()
    state.clear()
    state.output_buf_cache = {}
    state.running_tasks = {}
  end)

  after_each(function()
    state.clear()
    state.output_buf_cache = {}
    state.running_tasks = {}
  end)

  it("isolates task identities by session and page", function()
    state.init({}, { session_id = "first" }, { list_h = 5 })
    local first = context.make("Build")
    first:start_async_task(10)

    state.init({}, { session_id = "second" }, { list_h = 5 })
    local second = context.make("Build")
    second:start_async_task(20)

    assert.are_not.equal(first.page_id, second.page_id)
    assert.are.equal("first", first.session_id)
    assert.are.equal("second", second.session_id)
    assert.are.equal(10, state.running_tasks[first.page_id].id)
    assert.are.equal(20, state.running_tasks[second.page_id].id)
  end)

  it("attaches an input handler to the page task", function()
    state.init({}, {}, { list_h = 5 })
    local ctx = context.make("Watch")
    local received

    ctx:start_async_task(42)
    ctx:terminal(42, {
      on_input = function(text)
        received = text
      end,
    })
    state.running_tasks[ctx.page_id].input_fn("continue")

    assert.are.equal("continue", received)
  end)

  it("updates the active command list and task status", function()
    state.init({}, {}, { list_h = 5 })
    local ctx = context.make("Commands")
    ctx:update({ { name = "Reloaded", action = function() end } })
    ctx:set_status("running")

    assert.are.equal("Reloaded", state.get().commands[1].name)
    assert.are.equal("running", state.running_tasks[ctx.page_id].status)
  end)

  it("ignores an update from a picker that is no longer visible", function()
    state.init({ { name = "Root" } }, {}, { list_h = 5 })
    local ctx = context.make("Build")
    local old = { page_key = "Build", items = {}, all_items = {}, selected = 1 }
    local current =
      { page_key = "Build", items = {}, all_items = {}, selected = 1 }
    ctx._selected_sub = old
    table.insert(state.get().sub_stack, current)
    assert.is_false(ctx:update({ { name = "Stale" } }))
    assert.are.same({}, current.all_items)
  end)

  it(
    "does not let an old or aborted job change the current task status",
    function()
      state.init({}, {}, { list_h = 5 })
      local ctx = context.make("Run")
      ctx:start_async_task(1)
      state.running_tasks[ctx.page_id].status = "abort"
      ctx:error(1)
      assert.are.equal("abort", state.running_tasks[ctx.page_id].status)

      ctx:start_async_task(2)
      ctx:done(1)
      ctx:error(1)
      assert.are.equal("running", state.running_tasks[ctx.page_id].status)
      ctx:done(2)
      assert.are.equal("done", state.running_tasks[ctx.page_id].status)
    end
  )
end)

-- A chunk has the form that `on_stdout` of jobstart receives: the first item
-- continues the last line, and an empty last item means that the line ended.
describe("comet.context writer", function()
  local ctx, buffer

  before_each(function()
    comet.open(
      { { name = "Root" } },
      { session_id = "writer-spec", insert_mode = false }
    )
    ctx, buffer = context.make("Root"), state.get().output_buf
    ctx:clear()
  end)

  after_each(function()
    if state.is_open() then
      require("comet.ui.window").close()
    end
  end)

  ---@param chunks string[][]
  ---@return string[]
  local function stream(chunks)
    local write = ctx:writer()
    for _, chunk in ipairs(chunks) do
      write(chunk)
    end

    return vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
  end

  local cases = {
    ["joins a line that chunks split"] = {
      { { "first", "sec" }, { "o" }, { "nd", "third", "" } },
      { "first", "second", "third" },
    },
    ["shows a prompt at once"] = { { { "Name: " } }, { "Name: " } },
    ["keeps the line ends between chunks"] = {
      { { "a", "" }, { "b" }, { "", "" }, { "", "c", "" }, { "" } },
      { "a", "b", "", "c" },
    },
    ["joins a character that chunks split"] = {
      { { "\228\184" }, { "\173", "" } },
      { "中" },
    },
    ["ignores the carriage return of a line end"] = {
      { { "a\r", "b\r" }, { "", "" } },
      { "a", "b" },
    },
    ["replaces a line after a carriage return"] = {
      { { "10%\r20%" }, { "\r" }, { "30%\r" }, { "done", "" } },
      { "done" },
    },
    ["drops the NUL that a job reports as a newline"] = {
      { { "a\nb", "" } },
      { "ab" },
    },
  }
  for name, case in pairs(cases) do
    it(name, function()
      assert.are.same(case[2], stream(case[1]))
    end)
  end

  it("closes the open line when another writer or method writes", function()
    local out, err = ctx:writer(), ctx:writer()
    out({ "Name: " })
    err({ "warn" })
    out({ "Ada" })
    ctx:append("appended")
    out({ "more" })
    ctx:write({ "one" })
    ctx:write({ "two" })
    out({ "end", "" })
    assert.are.same({
      "Name: ",
      "warn",
      "Ada",
      "appended",
      "more",
      "one",
      "two",
      "end",
    }, vim.api.nvim_buf_get_lines(buffer, 0, -1, false))
  end)

  it("appends an empty line", function()
    ctx:append("a")
    ctx:append("")
    ctx:append("b")
    assert.are.same(
      { "a", "", "b" },
      vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
    )
  end)

  it("keeps an empty line at the start of a page", function()
    for _ = 1, 2 do
      ctx:append("")
      ctx:append("a")
      assert.are.same(
        { "", "a" },
        vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
      )
      ctx:clear()
    end
  end)

  it("starts a new line after a clear", function()
    local write = ctx:writer()
    write({ "old" })
    ctx:clear()
    write({ "new" })
    assert.are.same({ "new" }, vim.api.nvim_buf_get_lines(buffer, 0, -1, false))
  end)

  it("colors a joined line by its whole text", function()
    stream({ { "Abo" }, { "rt after Error " }, { "1", "" } })
    local marks = vim.api.nvim_buf_get_extmarks(
      buffer,
      state.get().out_ns,
      0,
      -1,
      { details = true }
    )
    assert.are.equal(1, #marks)
    assert.are.equal("DiagnosticWarn", marks[1][4].line_hl_group)
  end)
end)
