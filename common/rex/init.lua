rex.set("resume.trust.claude.dir", { "~/src", "~/Projects", "~/.config/nix", "~/obsidian-vault" })
rex.set("resume.trust.claude.flags.--dangerously-skip-permissions", "drop")

-- Nvim reports nothing to Rex; LazyVim's persistence.nvim saves a session per directory on exit.
rex.set("resume.trust.nvim", {
  command = { "nvim" },
  -- A restored nvim runs with -c, so the flag has to be listed or it is not resumed a second time.
  flags   = { ["-c"] = { "drop", values = 1 } },
  detect  = true,
  run     = { "nvim", "-c", "lua require('persistence').load()" },
})
rex.set("resume.trust.nvim_file", { command = { "nvim", rex.match.any }, detect = true })

local TERMINAL = "com.superlogical.terminal"

local function focused_cwd(ctx)
  -- The terminal's pwd method reports nothing with this shell setup; its foreground process does.
  local process = rex.block.call(TERMINAL, "process", { block_id = ctx.block_id })
  return process and process.foreground and process.foreground.cwd
end

rex.action{
  name        = "worktree",
  title       = "Open Worktree with Claude",
  description = "Start Claude in a new worktrunk worktree, or in one picked from the list, in a new tab.",
  args        = { branch = "string?" },
  run         = function(ctx, args)
    local branch, why = args.branch, nil
    if branch == nil then
      branch, why = rex.ui.input{
        title       = "Worktree branch",
        placeholder = "new branch, or empty to pick a worktree",
      }
    end
    if branch == nil then
      if why == "cancelled" then return end
      error("no branch: " .. tostring(why), 0)
    end
    if branch ~= "" and not branch:match("^[%w][%w._/-]*$") then
      error("not a branch name: " .. branch, 0)
    end
    local cwd = focused_cwd(ctx)
    if not cwd then
      error("focused pane reports no directory", 0)
    end
    local command = branch == "" and "wt switch -x claude"
      or "wt switch --create " .. branch .. " -x claude"
    local window, window_err = rex.session.new_window{
      window_label = branch == "" and "worktree" or branch,
      layout       = rex.layout.block{
        flavor  = TERMINAL .. ".shell",
        -- Typed into a shell instead of run as the tab's command, so the tab outlives Claude.
        options = { cwd = cwd, initial_input = command .. "\r" },
      },
    }
    if not window then
      error(window_err, 0)
    end
    return { window_id = window.window_id }
  end,
}

rex.action{
  name        = "split_tab",
  title       = "New Split Tab",
  description = "Open a new tab with two shells side by side, in the focused pane's directory.",
  run         = function(ctx)
    local shell = rex.layout.block{
      flavor  = TERMINAL .. ".shell",
      options = { cwd = focused_cwd(ctx) },
    }
    local window, window_err = rex.session.new_window{
      layout = rex.layout.horizontal(0.5, shell, shell),
    }
    if not window then
      error(window_err, 0)
    end
    return { window_id = window.window_id }
  end,
}

-- Replaces the client's own shortcut for a single-pane tab.
rex.bind("cmd+t", "split_tab")

local PREFIX = "ctrl+a"

local prefixed = {
  { "h",         "pane.focus.left" },
  { "j",         "pane.focus.down" },
  { "k",         "pane.focus.up" },
  { "l",         "pane.focus.right" },
  { "tab",       "pane.focus_next" },
  { "shift+tab", "pane.focus_previous" },
  { "v",         "pane.split.right" },
  { "-",         "pane.split.down" },
  { "x",         "pane.close" },
  { "z",         "pane.zoom" },
  { "shift+p",   "pane.rename" },
  { "c",         "split_tab" },
  { "n",         "client.tab.next" },
  { "p",         "client.tab.previous" },
  { "shift+x",   "client.tab.close" },
  { "shift+t",   "client.tab.rename" },
  { "w",         "session.switch" },
  { "shift+w",   "worktree" },
  { "g",         "pane.go_to" },
  { "b",         "client.sidebar.toggle" },
  { "r",         "client.mode.enter", { name = "resize" } },
  -- The prefix no longer reaches the terminal on its own, so pressing it twice sends one.
  { PREFIX,      "pane.send_key", { key = PREFIX } },
}

for _, b in ipairs(prefixed) do
  rex.bind(PREFIX .. ">" .. b[1], b[2], b[3])
end

for index = 1, 9 do
  rex.bind(PREFIX .. ">" .. index, "client.tab.goto", { index = index })
end

rex.mode("resize", { exclusive = true })

local resize = {
  h = "left", j = "down", k = "up", l = "right",
  left = "left", down = "down", up = "up", right = "right",
}

for key, direction in pairs(resize) do
  rex.bind("resize/" .. key, "pane.resize", { direction = direction })
end

-- Glance at…: another machine's screen in a pane. The module is installed on the Macs only.
local has_glance, glance = pcall(require, "glance")
if has_glance then
  glance.setup{ machines = { "devbox" } }
elseif not tostring(glance):find("module '?glance'? not found") then
  error(glance, 0)
end

-- Host-private actions live in an untracked local.lua beside this file.
local ok, err = pcall(require, "local")
if not ok and not tostring(err):find("module '?local'? not found") then
  error(err, 0)
end
