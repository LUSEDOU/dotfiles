return {
	"tarides/ocaml.nvim",
	ft = { "ocaml", "ocamlinterface", "ocamllex", "menhir", "dune" },
	opts = {
		params = {
			client = "ocamllsp",
		},
		keymaps = {
			jump_next_hole = "<leader>on",
			jump_prev_hole = "<leader>oN",
			construct = "<leader>oc",
			jump = "<leader>oj",
			phrase_prev = "<leader>o[",
			phrase_next = "<leader>o]",
			infer = "<leader>oi",
			switch_ml_mli = "<leader>os",
			type_enclosing = "<leader>oT",
			type_enclosing_grow = "<Up>",
			type_enclosing_shrink = "<Down>",
			type_enclosing_increase = "<Right>",
			type_enclosing_decrease = "<Left>",
		},
	},
	config = function(_, opts)
		require("ocaml").setup(opts)
	end,
}
