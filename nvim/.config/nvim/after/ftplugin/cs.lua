if vim.b.lusedou_cs_ftplugin then
	return
end
vim.b.lusedou_cs_ftplugin = true

vim.bo.commentstring = "// %s"
vim.bo.textwidth = 0

local function enable_roslyn_hints(bufnr, client)
	if not client or client.name ~= "roslyn" then
		return
	end
	if client:supports_method("textDocument/inlayHint") then
		vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
	end
end

for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0, name = "roslyn" })) do
	enable_roslyn_hints(0, client)
end

vim.api.nvim_create_autocmd("LspAttach", {
	buffer = 0,
	callback = function(args)
		enable_roslyn_hints(args.buf, vim.lsp.get_client_by_id(args.data.client_id))
	end,
})
