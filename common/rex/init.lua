rex.set("resume.trust.claude.dir", { "~/src", "~/Projects", "~/.config/nix", "~/obsidian-vault" })
rex.set("resume.trust.claude.flags.--dangerously-skip-permissions", "drop")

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
  { "c",         "client.tab.new" },
  { "n",         "client.tab.next" },
  { "p",         "client.tab.previous" },
  { "shift+x",   "client.tab.close" },
  { "shift+t",   "client.tab.rename" },
  { "w",         "session.switch" },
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

-- Host-private actions live in an untracked local.lua beside this file.
local ok, err = pcall(require, "local")
if not ok and not tostring(err):find("module '?local'? not found") then
  error(err, 0)
end
