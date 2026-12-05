local function augroup(name)
	return vim.api.nvim_create_augroup("lazyvim_" .. name, { clear = true })
end
vim.api.nvim_create_autocmd({ "VimEnter", "VimResized" }, {
	group = augroup("terminal_resize"),
	callback = function()
		vim.cmd("redraw!")
	end,
})

-- Disable spell checking for all file types (overrides LazyVim defaults)
vim.api.nvim_create_autocmd("FileType", {
	group = augroup("disable_spell"),
	pattern = { "text", "plaintex", "typst", "gitcommit", "markdown" },
	callback = function()
		vim.opt_local.spell = false
	end,
})

-- LazyVim's checktime skips CursorHold; add it so idle sessions pick up external changes
vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
	group = augroup("checktime_idle"),
	callback = function()
		if vim.o.buftype ~= "nofile" and vim.fn.getcmdwintype() == "" then
			vim.cmd("checktime")
		end
	end,
})
