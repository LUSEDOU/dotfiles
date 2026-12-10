vim.opt_local.makeprg = "dune build"
vim.opt_local.errorformat = table.concat({
	[[%EFile "%f"\, line %l\, characters %c-%k:]],
	[[%EFile "%f"\, line %l\, character %c:]],
	[[%WWarning %n: %m]],
	[[%C%m]],
}, ",")
