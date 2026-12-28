--- csvview right-aligns numeric fields by default. Leading virtual padding on
--- those cells makes the window jump when the cursor moves back. Treat every
--- field as text so all columns stay left-aligned.
local function align_all_fields_left()
	local Metrics = require("csvview.metrics")
	if Metrics._lusedou_left_align then
		return
	end
	Metrics._lusedou_left_align = true

	local segments = Metrics._segments
	function Metrics:_segments(lnum, kind, bptr)
		local segs, nf = segments(self, lnum, kind, bptr)
		if segs and nf then
			for i = 0, nf - 1 do
				segs[i].is_number = 0
			end
		end
		return segs, nf
	end
end

local function enable_csvview(bufnr)
	align_all_fields_left()
	require("csvview").enable(bufnr)
end

return {
	"hat0uma/csvview.nvim",
	ft = { "csv", "tsv" },
	cmd = { "CsvViewEnable", "CsvViewDisable", "CsvViewToggle", "CsvViewInfo" },
	keys = {
		{
			"<leader>cv",
			"<cmd>CsvViewToggle<cr>",
			desc = "Toggle CSV/TSV view",
		},
	},
	config = function(_, opts)
		require("csvview").setup(opts)
		align_all_fields_left()
		require("lusedou.color").apply_csv_highlights()

		local group = vim.api.nvim_create_augroup("lusedou-csvview", { clear = true })
		vim.api.nvim_create_autocmd("FileType", {
			group = group,
			pattern = { "csv", "tsv" },
			callback = function(args)
				if vim.api.nvim_buf_is_valid(args.buf) then
					enable_csvview(args.buf)
				end
			end,
		})

		local ft = vim.bo.filetype
		if ft == "csv" or ft == "tsv" then
			enable_csvview()
		end
	end,
	---@module "csvview"
	---@type CsvView.Options
	opts = {
		parser = {
			delimiter = {
				ft = {
					csv = ",",
					tsv = "\t",
				},
				fallbacks = { ",", "\t", ";", "|" },
			},
			comments = { "#", "//" },
		},
		view = {
			display_mode = "border",
			header_lnum = true,
			sticky_header = {
				enabled = true,
			},
		},
		keymaps = {
			textobject_field_inner = { "if", mode = { "o", "x" } },
			textobject_field_outer = { "af", mode = { "o", "x" } },
			jump_next_field_end = { "<Tab>", mode = { "n", "v" } },
			jump_prev_field_end = { "<S-Tab>", mode = { "n", "v" } },
			jump_next_row = { "<Enter>", mode = { "n", "v" } },
			jump_prev_row = { "<S-Enter>", mode = { "n", "v" } },
		},
	},
}
