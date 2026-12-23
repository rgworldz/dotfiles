local scene = {
	accent = "#b0eaf4",
	background = "#0b376a",
	magenta = "#f0b7f2",
	red = "#ffb5ac",
	muted_background = "#264e7b",
	foreground = "#ccdae4",
	deep_background = "#113c6e",
	green = "#b5f0b5",
	yellow = "#ffe79d",
	cyan = "#87f3f2",
	muted = "#80aace",
}

require("yatline"):setup({
	section_separator = { open = "", close = "" },
	part_separator = { open = " · ", close = " · " },
	inverse_separator = { open = "", close = "" },

	padding = { inner = 1, outer = 1 },

	style_a = {
		bg = scene.accent,
		fg = scene.background,
		bg_mode = {
			normal = scene.accent,
			select = scene.magenta,
			un_set = scene.red,
		},
	},
	style_b = { bg = scene.muted_background, fg = scene.foreground },
	style_c = { bg = scene.deep_background, fg = scene.foreground },

	permissions_t_fg = scene.green,
	permissions_r_fg = scene.yellow,
	permissions_w_fg = scene.red,
	permissions_x_fg = scene.cyan,
	permissions_s_fg = scene.muted,

	tab_width = 20,

	selected = { icon = "󰻭", fg = scene.magenta },
	copied = { icon = "", fg = scene.green },
	cut = { icon = "", fg = scene.red },

	files = { icon = "", fg = scene.cyan },
	filtereds = { icon = "", fg = scene.magenta },

	total = { icon = "󰮍", fg = scene.yellow },
	success = { icon = "", fg = scene.green },
	failed = { icon = "", fg = scene.red },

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
