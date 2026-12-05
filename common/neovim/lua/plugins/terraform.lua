-- Terraform / OpenTofu: the CLI comes from each project's devbox or flake, so pick
-- whichever of tofu or terraform is on PATH rather than assuming terraform.

vim.filetype.add({
	extension = {
		tofu = "opentofu",
		tofuvars = "opentofu-vars",
	},
	pattern = {
		[".*%.tftest%.hcl"] = "terraform-test",
		[".*%.tofutest%.hcl"] = "terraform-test",
	},
})
vim.treesitter.language.register("terraform", { "opentofu", "opentofu-vars" })
vim.treesitter.language.register("hcl", "terraform-test")

local tf_fts = { "terraform", "tf", "terraform-vars", "opentofu", "opentofu-vars", "terraform-test" }

-- validate needs an initialised module; without .terraform it only reports missing providers
local function initialised(ctx)
	return vim.fs.find(".terraform", { path = ctx.dirname, upward = true, type = "directory" })[1] ~= nil
end

return {
	{
		"stevearc/conform.nvim",
		opts = function(_, opts)
			for _, ft in ipairs(tf_fts) do
				opts.formatters_by_ft[ft] = { "tofu_fmt", "terraform_fmt", stop_after_first = true }
			end
		end,
	},
	{
		"mfussenegger/nvim-lint",
		opts = function(_, opts)
			for _, ft in ipairs({ "terraform", "tf", "opentofu" }) do
				opts.linters_by_ft[ft] = { "tofu", "terraform_validate" }
			end
			-- Stock definitions are functions, which LazyVim's `condition` can't attach to; rebuild them
			-- as tables with -chdir evaluated per lint run.
			local function validate(name, cli, extra)
				local def = require("lint.linters." .. name)()
				def.args = {
					function()
						return "-chdir=" .. vim.fn.expand("%:p:h")
					end,
					"validate",
					"-json",
				}
				def.condition = function(ctx)
					return vim.fn.executable(cli) == 1 and extra() and initialised(ctx)
				end
				return def
			end
			opts.linters = opts.linters or {}
			opts.linters.tofu = validate("tofu", "tofu", function()
				return true
			end)
			opts.linters.terraform_validate = validate("terraform_validate", "terraform", function()
				return vim.fn.executable("tofu") == 0
			end)
		end,
	},
}
