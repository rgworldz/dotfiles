require("yatline"):setup({
	section_separator = { open = "", close = "" },
	part_separator = { open = " · ", close = " · " },
	inverse_separator = { open = "", close = "" },

	padding = { inner = 1, outer = 1 },

	style_a = {
		bg = "#509475",
		fg = "#111c18",
		bg_mode = {
			normal = "#509475",
			select = "#d2689c",
			un_set = "#ff5345",
		},
	},
	style_b = { bg = "#2a342a", fg = "#c1c497" },
	style_c = { bg = "#16211c", fg = "#c1c497" },

	permissions_t_fg = "#549e6a",
	permissions_r_fg = "#e5c736",
	permissions_w_fg = "#ff5345",
	permissions_x_fg = "#2dd5b7",
	permissions_s_fg = "#f7e8b2",

	tab_width = 20,

	selected = { icon = "󰻭", fg = "#d2689c" },
	copied = { icon = "", fg = "#549e6a" },
	cut = { icon = "", fg = "#ff5345" },

	files = { icon = "", fg = "#2dd5b7" },
	filtereds = { icon = "", fg = "#d2689c" },

	total = { icon = "󰮍", fg = "#e5c736" },
	success = { icon = "", fg = "#549e6a" },
	failed = { icon = "", fg = "#ff5345" },

	show_background = true,

	display_header_line = true,
	display_status_line = true,

	component_positions = { "header", "tab", "status" },

	header_line = {
		left = {
			section_a = {
				{ type = "line", name = "tabs" },
			},
			section_b = {},
			section_c = {},
		},
		right = {
			section_a = {
				{ type = "string", name = "date", params = { "%A, %d %B %Y" } },
			},
			section_b = {
				{ type = "string", name = "date", params = { "%X" } },
			},
			section_c = {},
		},
	},

	status_line = {
		left = {
			section_a = {
				{ type = "string", name = "tab_mode" },
			},
			section_b = {
				{ type = "string", name = "hovered_size" },
			},
			section_c = {
				{ type = "string", name = "hovered_path" },
				{ type = "coloreds", name = "count" },
			},
		},
		right = {
			section_a = {
				{ type = "string", name = "cursor_position" },
			},
			section_b = {
				{ type = "string", name = "cursor_percentage" },
			},
			section_c = {
				{ type = "string", name = "hovered_file_extension", params = { true } },
				{ type = "coloreds", name = "permissions" },
			},
		},
	},
})
