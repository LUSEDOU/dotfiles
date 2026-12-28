-- Windows GUI sessions often omit Scoop shims and `dotnet tool` globals from PATH.
if vim.fn.has("win32") == 1 and vim.env.USERPROFILE then
    local function prepend_path_dir(dir)
        if not dir or vim.uv.fs_stat(dir) == nil then
            return
        end
        dir = vim.fs.normalize(dir)
        local sep = ";"
        local path = vim.env.PATH or ""
        if path:sub(1, #dir + #sep) == dir .. sep then
            return
        end
        vim.env.PATH = dir .. sep .. path
    end

    local home = vim.env.USERPROFILE
    prepend_path_dir(vim.fs.joinpath(home, "scoop", "shims"))
    prepend_path_dir(vim.fs.joinpath(home, ".dotnet", "tools"))
    prepend_path_dir(vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin"))
end

require("lusedou.remap")
require("lusedou.lazy")
require("lusedou.set")
-- @treesitter captures → legacy TS* → :help group-name (legacy themes)
require("lusedou.treesitter_compat")

vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("LusedouCsvHighlights", { clear = true }),
    callback = function()
        require("lusedou.color").apply_csv_highlights()
    end,
})
require("lusedou.color").apply_csv_highlights()

local augroup = vim.api.nvim_create_augroup
local autocmd = vim.api.nvim_create_autocmd

local highlight_group = augroup(
    'HighlightYank',
    { clear = true }
)

autocmd('TextYankPost', {
    callback = function()
        local on_yank = (vim.hl and vim.hl.on_yank) or vim.highlight.on_yank
        on_yank({
            higroup = 'IncSearch',
            timeout = 40,
        })
    end,
    group = highlight_group,
    pattern = '*',
})

local lusedouGroup  = augroup('Lusedou', {})

function R(name)
    require("plenary.reload").reload_module(name)
end

autocmd({ "BufWritePre" }, {
    group = lusedouGroup,
    pattern = "*",
    callback = function()
        -- Trailing tabs in CSV/TSV can be empty columns; keep them.
        local ft = vim.bo.filetype
        if ft == "csv" or ft == "tsv" then
            return
        end
        vim.cmd([[%s/\s\+$//e]])
    end,
})

