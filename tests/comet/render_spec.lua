local comet = require("comet")
local render = require("comet.ui.render")
local state = require("comet.state")

describe("comet list icons", function()
  local buffer

  after_each(function()
    state.clear()
    if buffer and vim.api.nvim_buf_is_valid(buffer) then
      vim.api.nvim_buf_delete(buffer, { force = true })
    end
  end)

  it("uses the session fallback for iconless table and string items", function()
    state.init({
      { name = "Plain" },
      "String",
      { name = "Explicit", icon = "X" },
    }, { default_icon = "D" }, { list_h = 3 })
    buffer = vim.api.nvim_create_buf(false, true)
    state.get().list_buf = buffer
    render.list()
    local lines = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)
    assert.are.same({ "  D  Plain", "  D  String", "  X  Explicit" }, lines)
  end)
end)

describe("comet output colors", function()
  after_each(function()
    if state.is_open() then
      require("comet.ui.window").close()
    end
  end)

  --- Print lines through an action and return the color of each colored line.
  ---@param lines string[]
  ---@param output_rules? CometOutputRule[]
  ---@return table<string, string>
  local function colors_of(lines, output_rules)
    comet.open({
      {
        name = "Print",
        action = function(ctx)
          ctx:clear()
          ctx:write(lines)
        end,
      },
    }, {
      session_id = "render-spec",
      insert_mode = false,
      output_rules = output_rules,
    })
    require("comet.action").run_selected()

    local S = state.get()
    local marks = vim.api.nvim_buf_get_extmarks(
      S.output_buf,
      S.out_ns,
      0,
      -1,
      { details = true }
    )
    local colors = {}
    for _, mark in ipairs(marks) do
      colors[lines[mark[2] + 1]] = mark[4].line_hl_group
    end

    return colors
  end

  it("colors the check and failure icons of Nerd Fonts", function()
    assert.are.same(
      {
        ["  Failed \u{f00d} (exit code 1)"] = "DiagnosticError",
        ["  Done \u{f00c}"] = "DiagnosticOk",
        ["✗ broken"] = "DiagnosticError",
        ["✓ fine"] = "DiagnosticOk",
      },
      colors_of({
        "  Failed \u{f00d} (exit code 1)",
        "  Done \u{f00c}",
        "✗ broken",
        "✓ fine",
      })
    )
  end)

  it("colors the text of a named tool only through output_rules", function()
    local lines = { "Build succeeded", "Error 1", "BUILD SUCCEEDED" }
    assert.are.same({ ["Error 1"] = "DiagnosticError" }, colors_of(lines))
    require("comet.ui.window").close()

    local ignorecase = vim.o.ignorecase
    vim.o.ignorecase = true
    local colors = colors_of(lines, {
      { pattern = "^Error 1$", highlight = "DiagnosticInfo" },
      { pattern = "Build succeeded", highlight = "DiagnosticOk" },
    })
    vim.o.ignorecase = ignorecase
    assert.are.same({
      ["Build succeeded"] = "DiagnosticOk",
      ["Error 1"] = "DiagnosticInfo",
    }, colors)
  end)
end)
