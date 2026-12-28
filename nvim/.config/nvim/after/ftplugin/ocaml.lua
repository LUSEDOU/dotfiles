-- OCaml buffer-local configuration: Dune quickfix, Overseer tasks, odig docs, and LuaSnip snippets.

vim.opt_local.shiftwidth = 2
vim.opt_local.tabstop = 2
vim.opt_local.softtabstop = 2

require("lusedou.color").load_theme("rose-pine")

vim.opt_local.makeprg = "dune build"
vim.opt_local.errorformat = table.concat({
	[[%EFile "%f"\, line %l\, characters %c-%k:]],
	[[%EFile "%f"\, line %l\, character %c:]],
	[[%WWarning %n: %m]],
	[[%C%m]],
}, ",")

local bufnr = vim.api.nvim_get_current_buf()

local function bmap(lhs, rhs, desc)
	vim.keymap.set("n", lhs, rhs, { buffer = bufnr, silent = true, desc = desc })
end

local function in_dune_project()
	local bufname = vim.api.nvim_buf_get_name(bufnr)
	local start_dir = bufname ~= "" and vim.fs.dirname(bufname) or vim.fn.getcwd()
	return vim.fs.root(start_dir, { "dune-project", "dune-workspace" })
end

local function run_overseer_template(name, params)
	local ok, overseer = pcall(require, "overseer")
	if not ok then
		vim.notify("overseer.nvim is not installed; run :Lazy sync", vim.log.levels.WARN)
		return
	end
	overseer.run_task({ name = name, params = params }, function(task)
		if task then
			overseer.open({ enter = false })
		end
	end)
end

local function run_odig(args, label)
	if vim.fn.executable("odig") ~= 1 then
		vim.notify("odig not found on PATH (opam install odoc odig sherlodoc)", vim.log.levels.WARN)
		return
	end
	vim.notify("Running: " .. label, vim.log.levels.INFO)
	vim.system(vim.list_extend({ "odig" }, args), { text = true }, function(res)
		vim.schedule(function()
			if res.code == 0 then
				vim.notify(label .. " finished", vim.log.levels.INFO)
			else
				local err = vim.trim((res.stderr or "") ~= "" and res.stderr or (res.stdout or ""))
				vim.notify(label .. " failed" .. (err ~= "" and (": " .. err) or ""), vim.log.levels.ERROR)
			end
		end)
	end)
end

-- Build, watch, test, execute
bmap("<leader>ob", function()
	run_overseer_template("dune build")
end, "OCaml: dune build")

bmap("<leader>ow", function()
	run_overseer_template("dune build -w")
end, "OCaml: dune build -w (watch / Dune RPC)")

bmap("<leader>ot", function()
	run_overseer_template("dune runtest")
end, "OCaml: dune runtest")

local function current_aoc_day()
	local stem = vim.fn.expand("%:t:r")
	local num = stem:match("^day0*(%d+)$")
	return num or ""
end

bmap("<leader>o1", function()
	local default_day = current_aoc_day()
	local default_input = default_day ~= "" and (default_day .. " 1") or ""
	vim.ui.input({ prompt = "just test <day> [part]: ", default = default_input }, function(input)
		if not input then
			return
		end
		local parts = vim.split(vim.trim(input), "%s+", { trimempty = true })
		run_overseer_template("ocaml test part", { day = parts[1], part = parts[2] })
	end)
end, "OCaml: just test <day> [part]")

bmap("<leader>oS", function()
	local default_day = current_aoc_day()
	local default_input = default_day ~= "" and (default_day .. " 1") or ""
	vim.ui.input({ prompt = "just submit <day> <part> [answer]: ", default = default_input }, function(input)
		if not input or vim.trim(input) == "" then
			return
		end
		local parts = vim.split(vim.trim(input), "%s+", { trimempty = true })
		if not parts[1] or not parts[2] then
			vim.notify("Usage: <day> <part> [answer]", vim.log.levels.WARN)
			return
		end
		run_overseer_template("ocaml submit part", { day = parts[1], part = parts[2], answer = parts[3] })
	end)
end, "OCaml: just submit <day> <part> [answer]")

bmap("<leader>ox", function()
	if in_dune_project() then
		local default_target = vim.fn.expand("%:t:r")
		vim.ui.input({ prompt = "dune exec target: ", default = default_target }, function(input)
			if input and input ~= "" then
				run_overseer_template("dune exec", { target = input })
			end
		end)
	else
		run_overseer_template("ocaml current file")
	end
end, "OCaml: execute current file or dune exec")

-- PPX expansion (ocamllsp renders PPX expansions via extended hover on PPX nodes)
bmap("<leader>op", function()
	vim.lsp.buf.hover({ border = "rounded" })
end, "OCaml: hover / view PPX expansion")

-- Offline package docs (odig + sherlodoc)
bmap("<leader>od", function()
	run_odig({ "doc" }, "odig doc")
end, "OCaml: open offline package docs (odig)")

bmap("<leader>oD", function()
	local default_pkg = vim.fn.expand("<cword>")
	vim.ui.input({ prompt = "odig doc package: ", default = default_pkg }, function(pkg)
		if pkg and pkg ~= "" then
			run_odig({ "doc", pkg }, "odig doc " .. pkg)
		end
	end)
end, "OCaml: open offline docs for package")

bmap("<leader>oG", function()
	run_odig({ "odoc" }, "odig odoc (regenerate docs)")
end, "OCaml: regenerate odig docs")

-- LuaSnip OCaml snippets (registered once per session)
if not vim.g.lusedou_ocaml_snippets_loaded then
	local ok_ls, ls = pcall(require, "luasnip")
	if ok_ls then
		vim.g.lusedou_ocaml_snippets_loaded = true
		local _fmt = require("luasnip.extras.fmt")
		local fmt = _fmt.fmt
		local fmta = _fmt.fmta
		local s = ls.snippet
		local i = ls.insert_node

		ls.add_snippets("ocaml", {
			-- while
			s({
				trig = "while",
				dscr = [[
          Expands 'while' into a while loop
          while <> do
            <>
          done<>
        ]],
			}, fmta("while <> do\n  <>\ndone<>", { i(1), i(2), i(0) })),

			-- for variable = start_value to end_value do
			s(
				{
					trig = "fork",
					dscr = "Expands 'fork' into a for to loop",
				},
				fmta(
					[[
      for <> = <> to <> do
        <>
      done<>]],
					{ i(1), i(2), i(3), i(4), i(0) }
				)
			),

			-- for variable = start_value downto end_value do
			s(
				{
					trig = "forj",
					dscr = "Expands 'forj' into a for downto loop",
				},
				fmta(
					[[
      for <> = <> downto <> do
        <>
      done<>
      ]],
					{ i(1), i(2), i(3), i(4), i(0) }
				)
			),

			s({
				trig = "ifelse",
				dscr = [[
          Expands 'ifelse' into an if statement
          if <> then <> else <> <>
        ]],
			}, fmta("if <> then <> else <> <>", { i(1), i(2), i(3), i(0) })),

			-- if
			s({
				trig = "if",
				dscr = [[
          Expands 'if' into an if statement
          if <> then <> <>
        ]],
			}, fmta("if <> then <> <>", { i(1), i(2), i(0) })),

			s(
				{
					trig = "match",
					dscr = [[
          Expands 'match' into a match statement
          match {} with
          | {} -> {}
          | {} -> {}
          end
        ]],
				},
				fmt(
					[[
    match {} with
    | {} -> {}
    | {} -> {}
    ]],
					{ i(1), i(2), i(3), i(4), i(0) }
				)
			),

			-- function
			s({
				trig = "fun",
				dscr = [[
          Expands 'fun' into a function
          let {} = fun {} -> {}
        ]],
			}, fmt("let {} = fun {} -> {}", { i(1), i(2), i(0) })),

			-- function
			s(
				{
					trig = "function",
					dscr = [[
          Expands 'function' into a function
          let {} = function
          | {} -> {}
          | {} -> {}
        ]],
				},
				fmt(
					[[
    let {} = function
    | {} -> {}
    | {} -> {}
    ]],
					{ i(1), i(2), i(3), i(4), i(0) }
				)
			),

			-- try
			s(
				{
					trig = "try",
					dscr = [[
          Expands 'try' into a try statement
          try
            {}
          with Exception -> {} {}
        ]],
				},
				fmt(
					[[
    try
      {}
    with Exception -> {} {}
    ]],
					{ i(1), i(2), i(0) }
				)
			),
		})
	end
end
