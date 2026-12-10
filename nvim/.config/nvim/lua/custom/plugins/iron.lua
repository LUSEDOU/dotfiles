local function ocaml_repl_command(meta)
	local bufnr = meta and meta.current_bufnr or 0
	local bufname = vim.api.nvim_buf_get_name(bufnr)
	local start_dir = bufname ~= "" and vim.fs.dirname(bufname) or vim.fn.getcwd()
	local dune_root = vim.fs.root(start_dir, { "dune-project", "dune-workspace" })

	if dune_root and vim.fn.executable("dune") == 1 then
		return { "dune", "utop", "--root", dune_root }
	end
	if vim.fn.executable("utop") == 1 then
		return { "utop" }
	end
	return { "ocaml" }
end

local function ocaml_format_lines(lines)
	local cleaned = {}
	for _, line in ipairs(lines) do
		table.insert(cleaned, line)
	end

	local last_non_empty = nil
	for idx = #cleaned, 1, -1 do
		if cleaned[idx]:match("%S") then
			last_non_empty = idx
			break
		end
	end

	if last_non_empty then
		if not cleaned[last_non_empty]:match(";;%s*$") then
			cleaned[last_non_empty] = cleaned[last_non_empty] .. ";;"
		end
		cleaned[last_non_empty] = cleaned[last_non_empty] .. "\r"
	end

	return cleaned
end

local ocaml_repl = {
	command = ocaml_repl_command,
	format = ocaml_format_lines,
}

return {
	"Vigemus/iron.nvim",
	ft = { "python", "ocaml", "ocamlinterface" },
	cmd = { "IronRepl", "IronRestart", "IronFocus", "IronHide" },
	keys = {
		{
			"<space>rr",
			"<cmd>IronRepl<cr>",
			desc = "Toggle Iron REPL",
		},
		{
			"<space>rs",
			"<cmd>IronRestart<cr>",
			desc = "Restart Iron REPL",
		},
		{
			"<space>rF",
			"<cmd>IronFocus<cr>",
			desc = "Focus Iron REPL",
		},
		{
			"<space>rh",
			"<cmd>IronHide<cr>",
			desc = "Hide Iron REPL",
		},
	},
	config = function()
		local plugin = require("iron.core")
		local opts = {
			config = {
				-- Whether a repl should be discarded or not
				scratch_repl = true,
				-- Your repl definitions come here
				repl_definition = {
					python = {
						-- Can be a table or a function that
						-- returns a table (see below)
						command = { "ipython", "--no-autoindent" },
						format = require("iron.fts.common").bracketed_paste_python,
					},
					ocaml = ocaml_repl,
					ocamlinterface = ocaml_repl,
				},
				-- How the repl window will be displayed
				-- See below for more information
				repl_open_cmd = require("iron.view").right(0.4),
			},
			-- Iron doesn't set keymaps by default anymore.
			-- You can set them here or manually add keymaps to the functions in iron.core
			keymaps = {
				toggle_repl = "<space>rr",
				restart_repl = "<space>rs",
				send_motion = "<space>rm",
				visual_send = "<space>rl",
				send_file = "<space>rf",
				send_line = "<space>rl",
				send_paragraph = "<space>rp",
				send_mark = "<space>rM",
				mark_motion = "<space>rmc",
				mark_visual = "<space>rmc",
				remove_mark = "<space>rmd",
				cr = "<space>r<cr>",
				interrupt = "<space>r<space>",
				exit = "<space>rq",
				clear = "<space>rc",
			},
			-- If the highlight is on, you can change how it looks
			-- For the available options, check nvim_set_hl
			highlight = {
				italic = true,
			},
			ignore_blank_lines = true, -- ignore blank lines when sending visual select lines
		}

		plugin.setup(opts)
	end,
}
