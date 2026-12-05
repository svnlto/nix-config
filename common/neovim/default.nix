{ config, ... }:

{
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
    # The Lua/LazyVim config doesn't use the Ruby or Python3 providers.
    withRuby = false;
    withPython3 = false;
  };

  xdg.configFile = {
    "nvim/init.lua".source = ./init.lua;
    "nvim/lua" = {
      source = ./lua;
      recursive = true;
    };
    # Out-of-store so lazy.nvim can still write updates back into the repo copy.
    "nvim/lazy-lock.json".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/neovim/lazy-lock.json";
  };
}
