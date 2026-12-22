local M = {}

-- csvview.nvim disables syntax highlighting and colors columns through
-- CsvViewCol0-8 -> csvCol0-8. Most colorschemes never define csvCol*, and
-- loading them often runs `hi clear`, so TSV/CSV fields otherwise share Normal fg.
local csv_fallback_links = {
	"Identifier",
	"Statement",
	"Constant",
	"Type",
	"PreProc",
	"Function",
	"Special",
	"String",
	"Number",
}

-- Distinct deus.nvim palette colors. Function/String and Constant/Number share
-- the same fg in this theme, so the last two columns use extra palette colors.
local deus_csv_colors = {
	"#83a598", -- Identifier / blue
	"#fb4934", -- Statement / red
	"#c678dd", -- Constant / purple
	"#fabd2f", -- Type / yellow
	"#8ec07c", -- PreProc / aqua
	"#98C379", -- Function / green
	"#fe8019", -- Special / orange
	"#61bff3", -- tandyblue
	"#d5508f", -- tandymagenta
}

local function kanagawa_csv_colors()
	local name = vim.g.colors_name or ""
	if not name:find("kanagawa", 1, true) then
		return nil
	end

	local ok, colors = pcall(function()
		return require("kanagawa.colors").setup()
	end)
	if not ok or type(colors) ~= "table" or type(colors.theme) ~= "table" then
		return nil
	end

	local syn = colors.theme.syn or {}
	return {
		syn.identifier,
		syn.statement,
		syn.constant,
		syn.type,
		syn.preproc,
		syn.fun,
		syn.special1,
		syn.string,
		syn.number,
	}, colors.theme
end

local function theme_csv_colors()
	local kanagawa_colors, theme = kanagawa_csv_colors()
	if kanagawa_colors then
		return kanagawa_colors, theme and theme.ui and theme.ui.fg
	end

	if (vim.g.colors_name or "") == "deus" then
		return deus_csv_colors, "#ebdbb2"
	end

	return nil
end

function M.apply_csv_highlights()
	local colors, header_fg = theme_csv_colors()

	for i = 0, 8 do
		local group = "csvCol" .. i
		local view_group = "CsvViewCol" .. i
		if colors and colors[i + 1] then
			local spec = { fg = colors[i + 1] }
			vim.api.nvim_set_hl(0, group, spec)
			vim.api.nvim_set_hl(0, view_group, spec)
		else
			vim.api.nvim_set_hl(0, group, { link = csv_fallback_links[i + 1] })
			vim.api.nvim_set_hl(0, view_group, { link = group })
		end
	end

	if header_fg then
		vim.api.nvim_set_hl(0, "CsvViewHeaderLine", { fg = header_fg, bold = true })
	else
		vim.api.nvim_set_hl(0, "CsvViewHeaderLine", { link = "Title" })
	end
end

local function clear_bg(group)
	local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
	hl.bg = nil
	hl.ctermbg = nil
	vim.api.nvim_set_hl(0, group, hl)
end

local function set_color(name)
    -- deus.nvim reads TERM during :colorscheme; GUI sessions may not define it.
    if not vim.env.TERM or vim.env.TERM == "" then
        vim.env.TERM = "xterm-256color"
    end
    -- require 'transparent'.toggle(true)
    vim.cmd.colorscheme(name)
    -- require 'transparent'.toggle(true)
    clear_bg("Normal")
    clear_bg("NormalFloat")
    -- Border background
    -- vim.api.nvim_set_hl(0, "NormalFloatBorder", { bg = "none" })
    clear_bg("FloatBorder")
    -- require 'transparent'.toggle(true)
    M.apply_csv_highlights()
end

local function can_load(name)
    return vim.g.colors_name ~= name
end

M.project_theme = nil

M.load_theme = function(name)
    local theme = M.project_theme or name
    if theme and can_load(name) then
        set_color(name)
    end
end

M.set_project_theme = function(name)
    M.project_theme = name
    M.load_theme(name)
end

return M
