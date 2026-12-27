{
  description = "Types clipboard text one key at a time";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { nixpkgs, ... }: {
    packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        cliptype = pkgs.writeShellApplication {
          name = "cliptype";
          bashOptions = [ ];
          runtimeEnv.CLIPTYPE_INSTALL_METHOD = "nix";
          runtimeInputs = with pkgs; [
            coreutils
            gnugrep
            glibc.bin
            xdotool
            xclip
            wtype
            wl-clipboard
            dotool
          ];
          text = pkgs.lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile ./src/linux/cliptype.sh);
          checkPhase = ''
            ${pkgs.bash}/bin/bash -n "$target"
          '';
          meta = {
            description = "Types clipboard text one key at a time";
            mainProgram = "cliptype";
          };
        };
      in
      {
        inherit cliptype;
        default = cliptype;
      });
  };
}
