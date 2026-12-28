local dune_errorformat = table.concat({
	[[%EFile "%f"\, line %l\, characters %c-%k:]],
	[[%EFile "%f"\, line %l\, character %c:]],
	[[%WWarning %n: %m]],
	[[%C%m]],
}, ",")

local function dune_root(dir)
	local start = dir or vim.fn.getcwd()
	local root = vim.fs.root(start, { "dune-project", "dune-workspace" })
	if root then
		return root
	end
	local just = vim.fs.root(start, { "justfile", "Justfile" })
	if just and vim.uv.fs_stat(vim.fs.joinpath(just, "aoc-ocaml", "dune-project")) then
		return vim.fs.joinpath(just, "aoc-ocaml")
	end
	return nil
end

local function just_root(dir)
	return vim.fs.root(dir or vim.fn.getcwd(), { "justfile", "Justfile" })
end

local function dune_quickfix_components(opts)
	opts = opts or {}
	return {
		{
			"on_output_quickfix",
			errorformat = dune_errorformat,
			open_on_exit = opts.open_on_exit or "failure",
			set_diagnostics = opts.set_diagnostics ~= false,
		},
		"default",
	}
end

return {
	"stevearc/overseer.nvim",
	cmd = {
		"OverseerRun",
		"OverseerToggle",
		"OverseerOpen",
		"OverseerClose",
		"OverseerQuickAction",
		"OverseerTaskAction",
	},
	opts = {
		strategy = "terminal",
		-- Hide Overseer's auto-generated `just <recipe>` templates (one per justfile recipe).
		-- The curated `ocaml test part` / `ocaml submit part` templates wrap the ones we use.
		disable_template_modules = { "overseer.template.just" },
	},
	config = function(_, opts)
		local overseer = require("overseer")
		overseer.setup(opts)

		local ocaml_ft = { "ocaml", "ocamlinterface", "ocamllex", "menhir", "dune" }

		overseer.register_template({
			name = "dune build",
			builder = function()
				return {
					cmd = { "dune" },
					args = { "build" },
					cwd = dune_root(vim.fn.expand("%:p:h")),
					components = dune_quickfix_components(),
				}
			end,
			condition = {
				filetype = ocaml_ft,
			},
		})

		overseer.register_template({
			name = "dune build -w",
			builder = function()
				return {
					cmd = { "dune" },
					args = { "build", "-w" },
					cwd = dune_root(vim.fn.expand("%:p:h")),
					components = {
						{
							"on_output_quickfix",
							errorformat = dune_errorformat,
							open = false,
							set_diagnostics = true,
						},
						"default",
					},
				}
			end,
			condition = {
				filetype = ocaml_ft,
			},
		})

		overseer.register_template({
			name = "dune runtest",
			params = {
				args = {
					type = "string",
					optional = true,
					desc = "Optional extra args or target path (e.g. test/part1 or -- 6 1 1)",
				},
			},
			builder = function(params)
				local args = { "runtest" }
				if params.args and vim.trim(params.args) ~= "" then
					vim.list_extend(args, vim.split(vim.trim(params.args), "%s+"))
				end
				return {
					cmd = { "dune" },
					args = args,
					cwd = dune_root(vim.fn.expand("%:p:h")),
					components = dune_quickfix_components(),
				}
			end,
			condition = {
				filetype = ocaml_ft,
			},
		})

		overseer.register_template({
			name = "dune exec",
			params = {
				target = {
					type = "string",
					optional = true,
					desc = "Executable name or path (defaults to current file stem)",
				},
				args = {
					type = "string",
					optional = true,
					desc = "Optional arguments passed after -- (e.g. 6 1 1)",
				},
			},
			builder = function(params)
				local target = params.target
				if not target or target == "" then
					target = vim.fn.expand("%:t:r")
				end
				local args = { "exec", target }
				if params.args and vim.trim(params.args) ~= "" then
					table.insert(args, "--")
					vim.list_extend(args, vim.split(vim.trim(params.args), "%s+"))
				end
				return {
					cmd = { "dune" },
					args = args,
					cwd = dune_root(vim.fn.expand("%:p:h")),
					components = dune_quickfix_components(),
				}
			end,
			condition = {
				filetype = ocaml_ft,
			},
		})

		overseer.register_template({
			name = "ocaml test part",
			params = {
				day = {
					type = "string",
					optional = true,
					desc = "Day number (e.g. 6; blank = latest)",
				},
				part = {
					type = "string",
					optional = true,
					desc = "Part number (1 or 2; blank = both)",
				},
			},
			builder = function(params)
				local jroot = just_root(vim.fn.expand("%:p:h"))
				local args = { "test" }
				if params.day and vim.trim(params.day) ~= "" then
					table.insert(args, vim.trim(params.day))
					if params.part and vim.trim(params.part) ~= "" then
						table.insert(args, vim.trim(params.part))
					end
				end
				return {
					cmd = { "just" },
					args = args,
					cwd = jroot or vim.fn.getcwd(),
					components = dune_quickfix_components(),
				}
			end,
			condition = {
				filetype = ocaml_ft,
			},
		})

		overseer.register_template({
			name = "ocaml submit part",
			params = {
				day = {
					type = "string",
					desc = "Day number (e.g. 6)",
				},
				part = {
					type = "string",
					desc = "Part number (1 or 2)",
				},
				answer = {
					type = "string",
					optional = true,
					desc = "Optional answer override (blank = run solution)",
				},
			},
			builder = function(params)
				local jroot = just_root(vim.fn.expand("%:p:h"))
				local args = { "submit", vim.trim(params.day), vim.trim(params.part) }
				if params.answer and vim.trim(params.answer) ~= "" then
					table.insert(args, vim.trim(params.answer))
				end
				return {
					cmd = { "just" },
					args = args,
					cwd = jroot or vim.fn.getcwd(),
					components = dune_quickfix_components(),
				}
			end,
			condition = {
				filetype = ocaml_ft,
			},
		})

		overseer.register_template({
			name = "ocaml current file",
			builder = function()
				local file = vim.fn.expand("%:p")
				return {
					cmd = { "ocaml" },
					args = { file },
					cwd = vim.fn.expand("%:p:h"),
					components = dune_quickfix_components(),
				}
			end,
			condition = {
				filetype = { "ocaml" },
			},
		})
	end,
}
