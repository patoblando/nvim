return {
  "lervag/vimtex",
  lazy = false, -- vimtex no se lleva bien con la carga diferida
  init = function()
    vim.g.vimtex_view_method = "zathura" -- cambiá según tu visor
  end,
}
