--- Microsoft Roslyn language server via roslyn.nvim.
--- Requires `roslyn-language-server` on PATH (`dotnet tool install -g roslyn-language-server --prerelease`)
--- or a Mason install. `%USERPROFILE%\.dotnet\tools` is prepended on Windows in `lusedou.init`.

local function solution_override(targets)
	local override = vim.env.NVIM_CSHARP_SOLUTION
	if type(override) ~= "string" or override == "" or type(targets) ~= "table" then
		return nil
	end

	local want = vim.fs.normalize(override):lower()
	local want_base = vim.fs.basename(want)
	for _, target in ipairs(targets) do
		local normalized = vim.fs.normalize(target):lower()
		if normalized == want or vim.fs.basename(normalized) == want_base then
			return target
		end
	end
	return nil
end

return {
	"seblyng/roslyn.nvim",
	lazy = false,
	dependencies = {
		"neovim/nvim-lspconfig",
	},
	---@module "roslyn.config"
	---@type RoslynNvimConfig
	opts = {
		-- Nested repos sometimes keep the .sln/.slnx beside, not above, project folders.
		broad_search = true,
		choose_target = solution_override,
	},
	config = function(_, opts)
		require("roslyn").setup(opts)

		vim.lsp.config("roslyn", {
			-- Roslyn only publishes diagnostics when the client registers for them.
			capabilities = {
				textDocument = {
					diagnostic = {
						dynamicRegistration = true,
					},
				},
			},
			settings = {
				["csharp|background_analysis"] = {
					-- Compiler errors/warnings and analyzer hints/info for the whole solution,
					-- including files that are not open.
					dotnet_analyzer_diagnostics_scope = "fullSolution",
					dotnet_compiler_diagnostics_scope = "fullSolution",
				},
				["csharp|completion"] = {
					dotnet_show_completion_items_from_unimported_namespaces = true,
					dotnet_show_name_completion_suggestions = true,
					dotnet_provide_regex_completions = true,
				},
				["csharp|inlay_hints"] = {
					csharp_enable_inlay_hints_for_implicit_object_creation = true,
					csharp_enable_inlay_hints_for_implicit_variable_types = true,
					csharp_enable_inlay_hints_for_lambda_parameter_types = true,
					csharp_enable_inlay_hints_for_types = true,
					dotnet_enable_inlay_hints_for_indexer_parameters = true,
					dotnet_enable_inlay_hints_for_literal_parameters = true,
					dotnet_enable_inlay_hints_for_object_creation_parameters = true,
					dotnet_enable_inlay_hints_for_other_parameters = true,
					dotnet_enable_inlay_hints_for_parameters = true,
				},
				["csharp|symbol_search"] = {
					dotnet_search_reference_assemblies = true,
				},
				["csharp|code_lens"] = {
					dotnet_enable_references_code_lens = true,
				},
			},
		})

		vim.api.nvim_create_user_command("CSharpLsp", function()
			local bufnr = vim.api.nvim_get_current_buf()
			local clients = vim.lsp.get_clients({ bufnr = bufnr, name = "roslyn" })
			local client = clients[1]
			local exe = vim.fn.exepath("roslyn-language-server")
			if exe == "" then
				exe = vim.fn.exepath("roslyn-language-server.cmd")
			end
			local lines = {
				"C# LSP status",
				"Server: roslyn",
				"Active: " .. (client and "yes" or "no"),
				"Root: " .. (client and client.config.root_dir or "<none>"),
				"Solution: " .. (vim.g.roslyn_nvim_selected_solution or "<none>"),
				"Command: " .. (exe ~= "" and exe or "<not found>"),
			}
			vim.notify(table.concat(lines, "\n"), client and vim.log.levels.INFO or vim.log.levels.WARN)
		end, {
			desc = "Show Roslyn C# LSP status",
		})
	end,
}
