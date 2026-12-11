return {
  {
    "L3MON4D3/LuaSnip",
    build = "make install_jsregexp", -- necesario para los triggers regex
    config = function()
      local ls = require("luasnip")
      ls.config.setup({ enable_autosnippets = true })
      require("latexsuite").load({
        "/home/patob/Documents/LCC/lcc-obsidian-vault/latex-snippets/latex-snippets.js",
        "/home/patob/Documents/LCC/lcc-obsidian-vault/latex-snippets/logic-snippets.js",
      })
      vim.keymap.set({ "i", "s" }, "<Tab>", function()
        if ls.expand_or_jumpable() then
          ls.expand_or_jump()
        else
          vim.api.nvim_feedkeys(vim.keycode("<Tab>"), "n", false)
        end
      end)
    end,
  },
  { "lervag/vimtex", lazy = false },
}
