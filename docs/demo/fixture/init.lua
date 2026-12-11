-- The demo configuration: a palette of Git tasks for the project in the
-- working directory. It uses only the public API of comet.nvim.

---Run one Git command as a job and write its output to the page of `ctx`.
---@param ctx CometCtx
---@param args string[]
local function git(ctx, args)
  ctx:append("$ git " .. table.concat(args, " "))
  local function write(_, lines)
    ctx:write(lines)
  end
  local job = vim.fn.jobstart(vim.list_extend({ "git" }, args), {
    stdout_buffered = true,
    stderr_buffered = true,
    on_stdout = write,
    on_stderr = write,
    on_exit = function(id, code)
      if code == 0 then
        ctx:done(id)
      else
        ctx:error(id)
      end
    end,
  })
  ctx:start_async_task(job)
end

local commands = {
  {
    name = "Status",
    icon = " ",
    desc = "Show the changed files",
    action = function(ctx)
      ctx:clear()
      git(ctx, { "status", "--short" })
    end,
  },
  {
    name = "Stage files",
    icon = " ",
    desc = "Add files to the index",
    action = function(ctx)
      local files = vim.fn.systemlist({
        "git",
        "ls-files",
        "--others",
        "--modified",
        "--exclude-standard",
      })
      ctx:select(files, {
        title = "Stage files",
        multi_select = true,
        on_select = function(marked, child)
          git(child, vim.list_extend({ "add", "--" }, marked))
        end,
      })
    end,
  },
  {
    name = "Log",
    icon = " ",
    desc = "Show the last commits",
    action = function(ctx)
      ctx:clear()
      git(ctx, { "log", "--oneline", "-5" })
    end,
  },
}

vim.api.nvim_create_user_command("Tasks", function()
  require("comet").open(commands, { session_id = "Project Tasks" })
end, { desc = "Open the project tasks" })
