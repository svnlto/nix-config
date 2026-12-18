-- LSP Configuration
return {
	-- Configure nvim-lspconfig
	{
		"neovim/nvim-lspconfig",
		opts = {
			inlay_hints = { enabled = false }, -- Disable inlay hints by default (toggle with <leader>uh)
			-- Configure LSP servers
			servers = {
				-- Mason's cargo build links Nix-store libs that GC deletes; use the nixpkgs nil instead
				nil_ls = { mason = false },
				-- .NET aborts at start-up without libicu; invariant mode skips the lookup
				marksman = { cmd_env = { DOTNET_SYSTEM_GLOBALIZATION_INVARIANT = "1" } },
				-- YAML Language Server - exclude helm values files (handled by helm_ls)
				yamlls = {
					filetypes = { "yaml", "yaml.docker-compose", "yaml.gitlab" },
				},
				-- Helm Language Server - disable yamlls diagnostics for Jinja2 templates
				helm_ls = {
					settings = {
						["helm-ls"] = {
							yamlls = {
								diagnosticsLimit = 0, -- Disable yamlls diagnostics (keeps hover/completion)
							},
						},
					},
				},
				-- TypeScript/JavaScript (LazyVim's typescript extra runs vtsls, not ts_ls)
				vtsls = {
					settings = {
						typescript = {
							inlayHints = {
								parameterNames = { enabled = "literals", suppressWhenArgumentMatchesName = true },
								parameterTypes = { enabled = false },
								variableTypes = { enabled = false },
								propertyDeclarationTypes = { enabled = false },
								functionLikeReturnTypes = { enabled = false },
								enumMemberValues = { enabled = false },
							},
						},
						javascript = {
							inlayHints = {
								parameterNames = { enabled = "all", suppressWhenArgumentMatchesName = true },
								parameterTypes = { enabled = true },
								variableTypes = { enabled = true },
								propertyDeclarationTypes = { enabled = true },
								functionLikeReturnTypes = { enabled = true },
								enumMemberValues = { enabled = true },
							},
						},
					},
				},

				-- Go
				gopls = {
					settings = {
						gopls = {
							gofumpt = true,
							codelenses = {
								gc_details = false,
								generate = true,
								regenerate_cgo = true,
								run_govulncheck = true,
								test = true,
								tidy = true,
								upgrade_dependency = true,
								vendor = true,
							},
							hints = {
								assignVariableTypes = true,
								compositeLiteralFields = true,
								compositeLiteralTypes = true,
								constantValues = true,
								functionTypeParameters = true,
								parameterNames = true,
								rangeVariableTypes = true,
							},
							analyses = {
								nilness = true,
								unusedparams = true,
								unusedwrite = true,
								useany = true,
							},
							usePlaceholders = true,
							completeUnimported = true,
							staticcheck = true,
							directoryFilters = { "-.git", "-node_modules", "-.claude" },
							semanticTokens = true,
						},
					},
				},

				-- One HCL server per project, picked by the CLI on PATH (direnv); tofu-ls when neither is
				terraformls = {
					enabled = vim.fn.executable("terraform") == 1 and vim.fn.executable("tofu") == 0,
				},
				tofu_ls = {
					enabled = not (vim.fn.executable("terraform") == 1 and vim.fn.executable("tofu") == 0),
					filetypes = { "terraform", "terraform-vars", "opentofu", "opentofu-vars" },
				},

				-- Lua (for Neovim config)
				lua_ls = {
					settings = {
						Lua = {
							runtime = { version = "LuaJIT" },
							diagnostics = { globals = { "vim" } },
							workspace = {
								checkThirdParty = false,
							},
							telemetry = { enable = false },
						},
					},
				},

				-- Biome LSP (official integration)
				biome = {
					filetypes = { "javascript", "javascriptreact", "json", "jsonc", "typescript", "typescriptreact" },
				},
			},
		},
	},

	-- Mason configuration
	{
		"mason-org/mason.nvim",
		opts = {
			ensure_installed = {
				"gopls",
				"tofu-ls",
				"lua-language-server",
				"biome",
			},
		},
	},
}
