return {
	"neovim/nvim-lspconfig",
	dependencies = {
		-- "folke/neodev.nvim",
		"williamboman/mason.nvim",
		"williamboman/mason-lspconfig.nvim",
		"WhoIsSethDaniel/mason-tool-installer.nvim",

		{ "j-hui/fidget.nvim", opts = {} },
	},
	config = function()
		-- Register default `vim.lsp.config` entries from nvim-lspconfig.
		require("lspconfig")

		-- Windows: GUI Neovim/Cursor often omits Scoop shims and `dotnet tool` globals from PATH.
		local function prepend_path_dir(dir)
			if not dir or vim.uv.fs_stat(dir) == nil then
				return
			end
			dir = vim.fs.normalize(dir)
			local sep = vim.fn.has("win32") == 1 and ";" or ":"
			local path = vim.env.PATH or ""
			if path:sub(1, #dir + #sep) == dir .. sep then
				return
			end
			vim.env.PATH = dir .. sep .. path
		end

		if vim.fn.has("win32") == 1 and vim.env.USERPROFILE then
			local home = vim.env.USERPROFILE
			prepend_path_dir(vim.fs.joinpath(home, "scoop", "shims"))
			prepend_path_dir(vim.fs.joinpath(home, ".dotnet", "tools"))
		end

		--- OmniSharp: `scoop install omnisharp` (not Mason). Optional full path: `$env:NVIM_OMNISHARP`.
		local function find_omnisharp_executable()
			local envp = vim.env.NVIM_OMNISHARP
			if envp and envp ~= "" then
				local p = vim.fs.normalize(envp)
				if vim.uv.fs_stat(p) then
					return p
				end
			end
			if vim.fn.has("win32") == 1 and vim.env.USERPROFILE then
				for _, name in ipairs({ "OmniSharp.exe", "omnisharp.exe" }) do
					local p = vim.fs.joinpath(vim.env.USERPROFILE, "scoop", "shims", name)
					if vim.uv.fs_stat(p) then
						return vim.fs.normalize(p)
					end
				end
			end
			for _, name in ipairs({ "OmniSharp", "omnisharp" }) do
				local p = vim.fn.exepath(name)
				if p ~= "" then
					return p
				end
			end
			return nil
		end

		local omni_exe = find_omnisharp_executable()
		local omni_cmd = omni_exe and {
			omni_exe,
			"--languageserver",
			"--hostPID",
			tostring(vim.fn.getpid()),
		} or nil

		local lsp_util = require("lspconfig.util")

		--- Skip Copilot panel / scratch / URI buffers — they often reuse filetype `cs`
		--- with buftype=nofile, which must not start csharp-ls.
		local function is_csharp_source_buffer(bufnr)
			if type(bufnr) ~= "number" or not vim.api.nvim_buf_is_valid(bufnr) then
				return false
			end

			local buftype = vim.bo[bufnr].buftype
			if buftype ~= "" then
				return false
			end

			local name = vim.api.nvim_buf_get_name(bufnr)
			if name == "" then
				return false
			end

			local lower = name:lower()
			if lower:find("copilot:", 1, true) or lower:find("copilot://", 1, true) then
				return false
			end

			-- Virtual / non-file schemes (e.g. oil://, fugitive://)
			if name:match("^[%w%+%-%.]+://") and not name:match("^[A-Za-z]:") then
				return false
			end

			return true
		end

		local function csharp_root(fname)
			local function has_solution(path)
				local scan = vim.uv.fs_scandir(path)
				if not scan then
					return false
				end

				while true do
					local name, t = vim.uv.fs_scandir_next(scan)
					if not name then
						break
					end
					-- .slnx is 5 chars; sub(-4)==".slnx" never matches and skips GNV.slnx.
					if t == "file" and (name:sub(-4) == ".sln" or name:sub(-5) == ".slnx") then
						return true
					end
				end

				return false
			end

			local function has_project_marker(path)
				local git_dir = vim.fs.joinpath(path, ".git")
				if vim.uv.fs_stat(git_dir) then
					return true
				end

				local scan = vim.uv.fs_scandir(path)
				if not scan then
					return false
				end

				while true do
					local name, t = vim.uv.fs_scandir_next(scan)
					if not name then
						break
					end
					if t == "file" and name:sub(-7) == ".csproj" then
						return true
					end
				end

				return false
			end

			local path = fname
			if type(path) == "number" then
				if not is_csharp_source_buffer(path) then
					return nil
				end
				if vim.api.nvim_buf_is_valid(path) then
					path = vim.api.nvim_buf_get_name(path)
				else
					path = nil
				end
			end
			if type(path) ~= "string" or path == "" then
				path = nil
			elseif path:lower():find("copilot:", 1, true) or path:lower():find("copilot://", 1, true) then
				return nil
			end

			local start = path and vim.fs.dirname(path) or vim.uv.cwd()
			local sln_root = lsp_util.search_ancestors(start, function(path)
				if has_solution(path) then
					return path
				end
			end)
			if sln_root then
				return sln_root
			end

			return lsp_util.search_ancestors(start, function(path)
				if has_project_marker(path) then
					return path
				end
			end)
		end
		--- C# server selection (simple mode):
		--- - default: csharp-ls when available, else OmniSharp
		--- - force csharp-ls: `$env:NVIM_USE_CSHARP_LS=1`
		--- - force OmniSharp: `$env:NVIM_USE_CSHARP_LS=0`
		local csharp_mode = vim.env.NVIM_USE_CSHARP_LS
		local force_csharp_ls = csharp_mode == "1"
		local force_omnisharp = csharp_mode == "0"
		local csharp_ls_cmd = vim.fn.exepath("csharp-ls")
		local csharp_ls_available = csharp_ls_cmd ~= ""
		local csharp_ls_enabled = csharp_ls_available and (force_csharp_ls or not force_omnisharp)
		local omni_filetypes = csharp_ls_enabled and { "vb", "cshtml", "razor" } or { "cs", "vb", "cshtml", "razor" }

		--- Prefer an explicit solution when several exist: `$env:NVIM_CSHARP_SOLUTION`
		--- (absolute path, or filename under the solution root).
		local function find_solution_file(root)
			if type(root) ~= "string" or root == "" then
				return nil
			end

			local override = vim.env.NVIM_CSHARP_SOLUTION
			if override and override ~= "" then
				local p = vim.fs.normalize(override)
				if vim.uv.fs_stat(p) then
					return p
				end
				local joined = vim.fs.normalize(vim.fs.joinpath(root, override))
				if vim.uv.fs_stat(joined) then
					return joined
				end
			end

			local scan = vim.uv.fs_scandir(root)
			if not scan then
				return nil
			end

			local sln, slnx
			while true do
				local name, t = vim.uv.fs_scandir_next(scan)
				if not name then
					break
				end
				if t == "file" then
					if name:sub(-5) == ".slnx" then
						slnx = vim.fs.joinpath(root, name)
					elseif name:sub(-4) == ".sln" then
						sln = vim.fs.joinpath(root, name)
					end
				end
			end

			-- Prefer classic .sln when both exist; csharp-ls loads all projects from it.
			return sln or slnx
		end

		local function omnisharp_root_dir(fname)
			return csharp_root(fname)
		end

		local function csharp_ls_root_dir(fname)
			if not csharp_ls_enabled then
				return nil
			end
			return csharp_root(fname)
		end

		local capabilities = nil

		if pcall(require, "cmp_nvim_lsp") then
			capabilities = require("cmp_nvim_lsp").default_capabilities()
		end

		if capabilities then
			for k, v in pairs(capabilities) do
				if v == vim.NIL then
					---@diagnostic disable-next-line: cast-local-type
					capabilities[k] = nil
				end
			end
		end

		-- local lspconfig = require("lspconfig")

		local servers = {
			tinymist = {
				manual_install = true,
			},
			gopls = {
				settings = {
					gopls = {
						hints = {
							assignVariableTypes = true,
							compositeLiteralFields = true,
							compositeLiteralTypes = true,
							constantValues = true,
							functionTypeParameters = true,
							parameterNames = true,
							rangeVariableTypes = true,
						},
					},
				},
			},
			lua_ls = {
				migrated = true,
				on_init = function(client)
					if client.workspace_folders then
						local path = client.workspace_folders[1].name
						if
							path ~= vim.fn.stdpath("config")
							and (vim.uv.fs_stat(path .. "/.luarc.json") or vim.uv.fs_stat(path .. "/.luarc.jsonc"))
						then
							return
						end
					end

					client.config.settings.Lua = vim.tbl_deep_extend("force", client.config.settings.Lua, {
						runtime = {
							-- Tell the language server which version of Lua you're using (most
							-- likely LuaJIT in the case of Neovim)
							version = "LuaJIT",
							-- Tell the language server how to find Lua modules same way as Neovim
							-- (see `:h lua-module-load`)
							path = {
								"lua/?.lua",
								"lua/?/init.lua",
							},
						},
						-- Make the server aware of Neovim runtime files
						workspace = {
							checkThirdParty = false,
							library = {
								vim.env.VIMRUNTIME,
								-- Depending on the usage, you might want to add additional paths
								-- here.
								-- '${3rd}/luv/library'
								-- '${3rd}/busted/library'
							},
							-- Or pull in all of 'runtimepath'.
							-- NOTE: this is a lot slower and will cause issues when working on
							-- your own configuration.
							-- See https://github.com/neovim/nvim-lspconfig/issues/3189
							-- library = {
							--   vim.api.nvim_get_runtime_file('', true),
							-- }
						},
					})
				end,
				-- server_capabilities = {
				-- 	semanticTokensProvider = vim.NIL,
				-- },
				settings = {
					Lua = {},
				},
			},
			-- dartls = {
			-- 	enable = false,
			-- 	manual_install = true,
			-- },
			ocamllsp = {
				manual_install = true,
				settings = {
					codelens = { enable = true },
					inlayHints = { enable = true },
				},

				filetypes = {
					"ocaml",
					"ocaml.interface",
					"ocaml.menhir",
					"ocaml.cram",
				},
				server_capabilities = {
					semanticTokensProvider = false,
				},
				get_language_id = function(_, ftype)
					return ftype
				end,
			},
			--- OmniSharp: install with `scoop install omnisharp` (see `find_omnisharp_executable` above).
			omnisharp = vim.tbl_extend("force", {
				filetypes = omni_filetypes,
				manual_install = true,
				root_dir = omnisharp_root_dir,
				flags = {
					debounce_text_changes = 200,
				},
				settings = {
					MsBuild = {
						LoadProjectsOnDemand = true,
					},
					FormattingOptions = {
						EnableEditorConfigSupport = true,
						OrganizeImports = true,
					},
					RoslynExtensionsOptions = {
						EnableDecompilationSupport = false,
						EnableAnalyzersSupport = false,
						EnableImportCompletion = true,
						AnalyzeOpenDocumentsOnly = true,
					},
				},
			}, omni_cmd and { cmd = omni_cmd } or {}),
			--- TypeScript / JavaScript (Deno projects are skipped by upstream `root_dir` logic).
			vtsls = {},
			--- Angular (vscode-ng-language-service); needs `node_modules` with @angular/language-service.
			angularls = {},
			-- biome = true,
			denols = {
				settings = {
					deno = {
						enable = true,
						lint = true,
						unstable = true,
						suggest = {
							imports = {
								autoDiscover = true,
							},
						},
					},
				},
			},
			sourcekit = {
				enable = false,
				manual_install = true,
			},
			basedpyright = {
				enable = true,
				manual_install = true,
				config = {
					analysis = {
						typeCheckingMode = "standard",
					},
				},
			},
		}

		if csharp_ls_enabled then
			--- csharp-ls discovers .sln/.slnx/.csproj from process cwd (and --solution).
			--- Without cwd=root it often loads only the nearest .csproj, so go-to-def
			--- across projects fails until those files are opened.
			servers.csharp_ls = {
				manual_install = true,
				root_dir = csharp_ls_root_dir,
				cmd = function(dispatchers, config)
					local root = config.cmd_cwd or config.root_dir
					local cmd = { csharp_ls_cmd ~= "" and csharp_ls_cmd or "csharp-ls" }
					local solution = find_solution_file(root)
					if solution then
						vim.list_extend(cmd, { "--solution", vim.fs.basename(solution) })
					end
					return vim.lsp.rpc.start(cmd, dispatchers, {
						cwd = root,
						env = config.cmd_env,
						detached = config.detached,
					})
				end,
				init_options = {
					AutomaticWorkspaceInit = true,
				},
			}
		end

		local servers_to_install = vim.tbl_filter(function(key)
			local t = servers[key]
			if type(t) == "table" then
				return not t.manual_install
			else
				return t
			end
		end, vim.tbl_keys(servers))

		require("mason").setup()
		local ensure_installed = {
			"stylua",
			"lua_ls",
			"vtsls",
			-- OmniSharp: use `scoop install omnisharp`, not Mason.
			-- "tailwind-language-server",
		}

		vim.list_extend(ensure_installed, servers_to_install)
		require("mason-tool-installer").setup({ ensure_installed = ensure_installed })
		-- local mason_lspconfig = require("mason-lspconfig")

		local mason_servers = require("mason-lspconfig").get_installed_servers()
		if mason_servers then
			for _, server in ipairs(mason_servers) do
				if not servers[server] then
					servers[server] = true
				end
			end
		end

		local custom_capabilities_server = {
			-- lua = {
			-- 	semanticTokensProvider = nil,
			-- },
			-- biome = false,
		}

		for server, config in pairs(servers) do
			local enabled = type(config) == "boolean" and config
				or (type(config) == "table" and config.enable ~= false)

			if enabled then
				if config == true then
					config = {}
				end

				config = vim.tbl_deep_extend("force", {}, {
					capabilities = capabilities,
				}, config)

				if custom_capabilities_server[server] ~= nil then
					if custom_capabilities_server[server] == false then
						config.capabilities = nil
					else
						for k, v in pairs(custom_capabilities_server[server]) do
							config.capabilities[k] = v
						end
					end
				end

				-- if config.migrated then
				vim.lsp.config[server] = config
				vim.lsp.enable(server)
				-- else
				-- 	require("lspconfig")[server].setup(config)
				-- end
			end
		end

		local _border = "rounded"

		-- Nvim 0.12+: vim.lsp.with is deprecated; pass opts to vim.lsp.buf.* and/or set 'winborder'.
		pcall(vim.api.nvim_set_option_value, "winborder", _border, {})

		vim.diagnostic.config({
			float = { border = _border },
		})

		local function lsp_log_path()
			if vim.lsp.log and vim.lsp.log.get_filename then
				return vim.lsp.log.get_filename()
			end
			---@diagnostic disable-next-line: deprecated
			return vim.lsp.get_log_path and vim.lsp.get_log_path()
		end

		vim.api.nvim_create_user_command("LspInfo", "checkhealth vim.lsp", {
			desc = "Show LSP client/config status (replaces legacy :LspInfo)",
		})

		vim.api.nvim_create_user_command("LspLog", function()
			local path = lsp_log_path()
			if path and path ~= "" then
				vim.cmd.split(vim.fn.fnameescape(path))
			else
				vim.notify("LSP log path not available", vim.log.levels.WARN)
			end
		end, { desc = "Open Neovim LSP log (vim.lsp.log)" })

		vim.api.nvim_create_user_command("LspRestart", function(o)
			local a = vim.trim(o.args or "")
			if a == "" then
				vim.cmd("lsp restart")
			else
				vim.cmd("lsp restart " .. a)
			end
		end, {
			nargs = "*",
			desc = "Restart LSP clients on this buffer (:lsp restart …)",
		})

		local function csharp_echo(message, hl)
			vim.schedule(function()
				vim.api.nvim_echo({ { message, hl or "ModeMsg" } }, false, {})
			end)
		end

		local function expected_csharp_server()
			if force_omnisharp then
				return "omnisharp", "omnisharp (forced by NVIM_USE_CSHARP_LS=0)"
			elseif csharp_ls_enabled and force_csharp_ls then
				return "csharp_ls", "csharp_ls (forced by NVIM_USE_CSHARP_LS=1)"
			elseif csharp_ls_enabled then
				return "csharp_ls", "csharp_ls (default simple mode)"
			elseif force_csharp_ls and not csharp_ls_available then
				return "omnisharp", "omnisharp (forced csharp-ls requested but not found)"
			else
				return "omnisharp", "omnisharp (csharp-ls not found in PATH)"
			end
		end

		local function has_active_csharp_client(bufnr)
			for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
				if client.name == "omnisharp" or client.name == "csharp_ls" then
					return true
				end
			end
			return false
		end

		local function start_expected_csharp_lsp(bufnr)
			if not is_csharp_source_buffer(bufnr) then
				return false
			end

			local root = csharp_root(bufnr)
			local expected_name = expected_csharp_server()
			local config = vim.lsp.config[expected_name]
			if type(config) ~= "table" then
				csharp_echo(("C# LSP config not found: %s"):format(expected_name), "ErrorMsg")
				return false
			end

			local launch = vim.deepcopy(config)
			local resolved_root = type(launch.root_dir) == "function" and launch.root_dir(bufnr) or launch.root_dir
			if not resolved_root then
				resolved_root = root
			end
			if not resolved_root then
				csharp_echo(("Cannot resolve C# root for %s"):format(expected_name), "WarningMsg")
				return false
			end

			local normalized_root = vim.fs.normalize(resolved_root)
			for _, client in ipairs(vim.lsp.get_clients({ name = expected_name })) do
				local client_root = client.config and client.config.root_dir
				if type(client_root) == "string" and vim.fs.normalize(client_root) == normalized_root then
					if not vim.lsp.buf_is_attached(bufnr, client.id) then
						vim.lsp.buf_attach_client(bufnr, client.id)
					end
					csharp_echo(("C# LSP reusing: %s (%s)"):format(expected_name, normalized_root))
					return true
				end
			end

			launch.name = expected_name
			launch.root_dir = normalized_root
			launch.cmd_cwd = normalized_root
			if expected_name == "csharp_ls" then
				local solution = find_solution_file(normalized_root)
				if solution then
					launch.settings = vim.tbl_deep_extend("force", {}, launch.settings or {}, {
						csharp = {
							solutionPathOverride = solution,
						},
					})
					csharp_echo(("C# LSP solution: %s"):format(vim.fs.basename(solution)))
				end
			end
			launch.reuse_client = function(client, conf)
				local client_root = client.config and client.config.root_dir
				return client.name == conf.name and type(client_root) == "string" and vim.fs.normalize(client_root) == conf.root_dir
			end
			csharp_echo(("C# LSP starting: %s (%s)"):format(expected_name, normalized_root))

			local ok, err = pcall(vim.lsp.start, launch, { bufnr = bufnr, silent = true })
			if not ok then
				csharp_echo(("Failed to start %s: %s"):format(expected_name, tostring(err)), "ErrorMsg")
				return false
			end
			return true
		end

		local function csharp_status(bufnr)
			local root = csharp_root(bufnr)
			local expected_name, expected = expected_csharp_server()
			local solution = root and find_solution_file(root) or nil

			local active = {}
			for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
				if client.name == "omnisharp" or client.name == "csharp_ls" then
					active[#active + 1] = client.name
				end
			end

			return {
				root = root,
				solution = solution,
				mode = csharp_ls_enabled and "csharp-ls-default" or "omnisharp-fallback",
				expected_name = expected_name,
				expected = expected,
				active = active,
				omnisharp_available = omni_exe ~= nil,
				omnisharp_cmd = omni_exe or "<not found>",
				csharp_ls_available = csharp_ls_available,
				csharp_ls_cmd = csharp_ls_cmd ~= "" and csharp_ls_cmd or "<not found>",
			}
		end

		local function notify_csharp_status(bufnr, opts)
			opts = opts or {}
			local s = csharp_status(bufnr)
			local lines = {
				"C# LSP status",
				"Root: " .. (s.root or "<none>"),
				"Solution: " .. (s.solution and vim.fs.basename(s.solution) or "<none — will load nearest .csproj only>"),
				"Mode: " .. s.mode,
				"Expected server: " .. s.expected,
				"Active: " .. (#s.active > 0 and table.concat(s.active, ", ") or "<none>"),
				"OmniSharp cmd: " .. s.omnisharp_cmd,
				"csharp-ls cmd: " .. s.csharp_ls_cmd,
			}
			local message = table.concat(lines, "\n")
			if opts.popup then
				local level = #s.active > 0 and vim.log.levels.INFO or vim.log.levels.WARN
				vim.notify(message, level)
			else
				local active = #s.active > 0 and table.concat(s.active, ", ") or "<none>"
				csharp_echo(
					("C# LSP | expected: %s | active: %s | root: %s | solution: %s"):format(
						s.expected_name,
						active,
						s.root or "<none>",
						s.solution and vim.fs.basename(s.solution) or "<none>"
					)
				)
			end
		end

		local function open_csharp_lsp_dialog(bufnr)
			local items = {
				"Show C# LSP status",
				"Start expected C# LSP now",
				"Restart LSP for current buffer",
				"Open LSP log",
			}

			vim.ui.select(items, { prompt = "C# LSP actions" }, function(choice)
				if choice == "Show C# LSP status" then
					notify_csharp_status(bufnr, { popup = false })
				elseif choice == "Start expected C# LSP now" then
					start_expected_csharp_lsp(bufnr)
					vim.defer_fn(function()
						if vim.api.nvim_buf_is_valid(bufnr) then
							notify_csharp_status(bufnr, { popup = false })
						end
					end, 1200)
				elseif choice == "Restart LSP for current buffer" then
					vim.cmd("lsp restart")
					vim.defer_fn(function()
						if vim.api.nvim_buf_is_valid(bufnr) then
							notify_csharp_status(bufnr, { popup = false })
						end
					end, 1200)
				elseif choice == "Open LSP log" then
					local path = lsp_log_path()
					if path and path ~= "" then
						vim.cmd.split(vim.fn.fnameescape(path))
					else
						vim.notify("LSP log path not available", vim.log.levels.WARN)
					end
				end
			end)
		end

		vim.api.nvim_create_user_command("CSharpLsp", function()
			open_csharp_lsp_dialog(vim.api.nvim_get_current_buf())
		end, {
			desc = "Open C# LSP status/actions dialog",
		})

		vim.api.nvim_create_autocmd("FileType", {
			pattern = { "cs", "cshtml", "razor" },
			callback = function(args)
				vim.defer_fn(function()
					if not vim.api.nvim_buf_is_valid(args.buf) then
						return
					end
					if not is_csharp_source_buffer(args.buf) then
						return
					end
					if has_active_csharp_client(args.buf) then
						return
					end
					start_expected_csharp_lsp(args.buf)
					notify_csharp_status(args.buf, { popup = false })
				end, 1800)
			end,
		})

		vim.api.nvim_create_autocmd("LspAttach", {
			callback = function(args)
				local bufnr = args.buf
				local client = assert(vim.lsp.get_client_by_id(args.data.client_id), "must have valid client")
				if client.name == "omnisharp" or client.name == "csharp_ls" then
					local root = csharp_root(bufnr)
					csharp_echo(("C# LSP attached: %s (%s)"):format(client.name, root or "<none>"))
				end

				local settings = servers[client.name]
				if type(settings) ~= "table" then
					settings = {}
				end

				-- if client.supports_method("textDocument/inlayHint") then
				-- end

				local kmap = require("lusedou.keymaps")
				local nmap = kmap.nmap
				local imap = kmap.imap

				local opts = { buffer = bufnr, remap = false }

				-- vim.opt_local.omnifunc = "v:lua.vim.lsp.omnifunc"

				nmap({
					"<leader>ci",
					command = function()
						local isEnable = vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr })
						vim.schedule(function()
							print(isEnable)
						end)
						vim.lsp.inlay_hint.enable(not isEnable, { bufnr = bufnr })
					end,
					desc = "toggle inlay hints",
					opts = opts,
				})

				nmap({
					"<leader>ca",
					command = vim.lsp.buf.code_action,
					desc = "view code actions",
					opts = opts,
				})

				nmap({
					"gd",
					command = function()
						vim.lsp.buf.definition()
						vim.cmd("normal! zz")
					end,
					desc = "view definition",
					opts = opts,
				})

				nmap({
					"gD",
					command = vim.lsp.buf.declaration,
					desc = "view declaration",
					opts = opts,
				})

				nmap({
					"gI",
					command = vim.lsp.buf.implementation,
					desc = "view implementation",
					opts = opts,
				})

				nmap({
					"gT",
					command = vim.lsp.buf.type_definition,
					desc = "view type definition",
					opts = opts,
				})

				nmap({
					"gi",
					command = vim.lsp.buf.implementation,
					desc = "view implementation",
					opts = opts,
				})

				nmap({
					"K",
					command = function()
						vim.lsp.buf.hover({ border = _border })
					end,
					desc = "view definition",
					opts = opts,
				})

				nmap({
					"<leader>vd",
					command = vim.diagnostic.open_float,
					desc = "view diagnostic",
					opts = opts,
				})

				nmap({
					"<leader>vws",
					command = vim.lsp.buf.workspace_symbol,
					desc = "view workspace symbol",
					opts = opts,
				})

				nmap({
					"<leader>vr",
					command = vim.lsp.buf.references,
					desc = "view references",
					opts = opts,
				})

				nmap({
					"<leader>vn",
					command = vim.lsp.buf.rename,
					desc = "rename",
					opts = opts,
				})

				imap({
					"<C-h>",
					command = function()
						vim.lsp.buf.signature_help({ border = _border })
					end,
					desc = "Go help",
					opts = opts,
				})

				-- local filetype = vim.bo[bufnr].filetype
				-- if disable_semantic_tokens[filetype] then
				-- 	client.server_capabilities.semanticTokensProvider = nil
				-- end
				--
				-- -- Override server capabilities
				-- if settings.server_capabilities then
				-- 	for k, v in pairs(settings.server_capabilities) do
				-- 		if v == vim.NIL then
				-- 			---@diagnostic disable-next-line: cast-local-type
				-- 			v = nil
				-- 		end
				--
				-- 		client.server_capabilities[k] = v
				-- 	end
				-- end
			end,
		})
	end,
}
