return {
  'nvim-treesitter/nvim-treesitter',
  lazy = false,
  build = ':TSUpdate',
	config = function ()
	  local treesitter = require("nvim-treesitter")
	  treesitter.setup()

	  treesitter.install({ "bash", "c", "css", "cpp", "go", "html", "java", "javascript", "json", "lua", "markdown", "markdown_inline", "python", "ron", "rust", "tsx", "typescript" })

	  vim.filetype.add({
		extension = {
		  ron = "ron",
		},
	  })

	  local function setup_treesitter_highlights()
		local links = {
		  ["@number"] = "@function",
		  ["@number.float"] = "@function",
		  ["@boolean"] = "@property",
		  ["@constant"] = "@constructor",
		  ["@type"] = "@property",
		  ["@variable.member"] = "@string",
		  ["@function.call"] = "@function",
		  ["@constructor"] = "@function",
		}

		for capture, target in pairs(links) do
		  vim.api.nvim_set_hl(0, capture, { link = target })
		end
	  end

	  setup_treesitter_highlights()
	  vim.api.nvim_create_autocmd("ColorScheme", {
		callback = setup_treesitter_highlights,
	  })

	  vim.api.nvim_create_autocmd('FileType', {
		pattern = { "bash", "c", "css", "cpp", "go", "html", "java", "javascript", "json", "lua", "markdown", "markdown_inline", "python", "ron", "rust", "tsx", "typescript" },
		callback = function()
		  vim.treesitter.start(0, vim.bo.filetype)
		end,
	  })
	end
}
