local dune_errorformat = table.concat({
	[[%EFile "%f"\, line %l\, characters %c-%k:]],
	[[%EFile "%f"\, line %l\, character %c:]],
	[[%WWarning %n: %m]],
	[[%C%m]],
}, ",")

local function dune_root(dir)
	return vim.fs.root(dir or vim.fn.getcwd(), { "dune-project", "dune-workspace" })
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
			builder = function()
				return {
					cmd = { "dune" },
					args = { "runtest" },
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
			},
			builder = function(params)
				local target = params.target
				if not target or target == "" then
					target = vim.fn.expand("%:t:r")
				end
				return {
					cmd = { "dune" },
					args = { "exec", target },
					cwd = dune_root(vim.fn.expand("%:p:h")),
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
