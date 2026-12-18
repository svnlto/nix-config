return {
	{
		"mfussenegger/nvim-lint",
		opts = function(_, opts)
			local golangci = require("lint").linters.golangcilint

			opts.linters = opts.linters or {}
			-- Built per run: the stock args pick file-vs-package once from nvim's cwd, so a file in a
			-- module below the root is linted alone and loses its package (undefined: …)
			opts.linters.golangcilint = function()
				local dir = vim.fn.expand("%:p:h")
				local args = vim.list_slice(golangci.args, 1, #golangci.args - 1)
				-- Overlapping runs (another buffer, nvim or `just lint`) otherwise exit 3 on the lock
				table.insert(args, 2, "--allow-serial-runners")
				table.insert(args, dir)
				return vim.tbl_extend("force", golangci, { cwd = dir, args = args })
			end
			opts.linters.statix = {
				condition = function()
					return vim.fn.executable("statix") == 1
				end,
			}
		end,
	},
}
