return {
	{
		"petertriho/nvim-scrollbar",
		event = "VeryLazy",
		opts = {
			exclude = {
				filetypes = {
					cmp_docs = true,
					cmp_menu = true,
					noice = true,
					prompt = true,
					TelescopePrompt = true,
					alpha = true,
					dashboard = true,
					["neo-tree"] = true,
					NvimTree = true,
					["nvim-tree"] = true,
					Trouble = true,
					trouble = true,
					lazy = true,
					mason = true,
					notify = true,
					toggleterm = true,
					lazyterm = true,
				},
			},
			providers = {
				gitsigns = true,
				search = false,
			},
			marks = {
				Cursor = { text = "█" },
				GitAdd = { text = "│" },
				GitChange = { text = "│" },
				GitDelete = { text = "│" },
			},
			scrollbar = {
				thumb = { highlight = "CursorColumn" },
			},
		},
	},
}
