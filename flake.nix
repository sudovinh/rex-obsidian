{
  description = "rex-obsidian: Rex plugin for Obsidian vaults";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # Same tools as CI. dkjson is for the spec helper.
      devTools = pkgs: [
        pkgs.gnumake
        pkgs.shellcheck
        pkgs.stylua
        (pkgs.lua5_1.withPackages (ps: [
          ps.busted
          ps.luacheck
          ps.dkjson
        ]))
      ];

      # Rex runs the plugin with the system's stat, find and date. On macOS those are BSD
      # tools, and the specs expect them, so put them ahead of Nix's GNU coreutils.
      systemPath = pkgs: pkgs.lib.optionalString pkgs.stdenv.isDarwin "export PATH=/usr/bin:/bin:$PATH";
    in
    {
      # The plugin files and the Claude Code skill.
      packages = forAll (pkgs: {
        default = pkgs.stdenvNoCC.mkDerivation {
          pname = "rex-obsidian";
          version = self.shortRev or self.dirtyShortRev or "dev";
          src = self;
          dontBuild = true;
          installPhase = ''
            mkdir -p $out/share/rex/rex-obsidian
            cp -r init.lua lua skills .claude-plugin $out/share/rex/rex-obsidian/
          '';
          meta = {
            description = "Rex plugin for Obsidian vaults";
            homepage = "https://github.com/sudovinh/rex-obsidian";
            license = pkgs.lib.licenses.mit;
          };
        };
      });

      devShells = forAll (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = devTools pkgs;
          shellHook = systemPath pkgs;
        };
      });

      # What the CI check job runs.
      checks = forAll (pkgs: {
        default =
          pkgs.runCommand "rex-obsidian-check"
            {
              nativeBuildInputs = devTools pkgs ++ [
                pkgs.git
                pkgs.python3
              ];
            }
            ''
              cp -r ${self} src && chmod -R u+w src && cd src
              export HOME=$TMPDIR
              ${systemPath pkgs}
              luacheck .
              stylua --check .
              want=$(sed -n 's/^M.version = "\(.*\)"$/\1/p' lua/rex-obsidian/init.lua)
              got=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' .claude-plugin/plugin.json)
              [ "$want" = "$got" ] || { echo "plugin.json $got != M.version $want" >&2; exit 1; }
              busted
              shellcheck -S warning install.sh uninstall.sh spec/install_test.sh
              sh spec/install_test.sh
              touch $out
            '';
      });

      formatter = forAll (pkgs: pkgs.nixfmt);
    };
}
