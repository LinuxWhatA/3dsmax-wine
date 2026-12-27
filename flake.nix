{
  description = "Autodesk 3ds Max 2026 on Linux: patched Wine 12.0 / 11.0 patches, DXVK patches and setup scripts";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-tarball-bundler = {
      url = "git+https://codeberg.org/mariebnl/nix-tarball-bundler";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, nix-tarball-bundler }:
    let
      systems = [ "x86_64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f (import nixpkgs { inherit system; }));
    in
    {
      packages = forAllSystems (
        pkgs:
        rec {
          default = wine-3dsmax;
          # 打过线框档流输出补丁的 DXVK，仅供 wine-3dsmax 使用
          dxvk-wine-3dsmax = pkgs.callPackage ./nix/dxvk.nix { };
          wine-3dsmax = pkgs.callPackage ./nix/package.nix {
            dxvk = dxvk-wine-3dsmax;
          };
          # 解压即用的预编译 tar.gz，打包流程用 nix-tarball-bundler；其默认 runner 会丢掉
          # 命令行参数，所以替换成 nix/runner.nix 里的静态启动器。
          # 上游 bundler 的 tar 参数已有 --sort=name/--mtime，但 --sort=name 不排顶层操作数；
          # 这里在 Nix 侧排好闭包路径，并按 Reproducible Builds 约定遵循 SOURCE_DATE_EPOCH
          # （Nix 会将其设置为 315532800）。
          wine-3dsmax-portable =
            let
              lib = pkgs.lib;
              buildRunner = pkgs.callPackage ./nix/runner.nix { };
              runner = buildRunner wine-3dsmax;
              closure = pkgs.closureInfo { rootPaths = [ wine-3dsmax runner ]; };
              storePaths = lib.sort builtins.lessThan (
                lib.filter (p: p != "") (lib.splitString "\n" (builtins.readFile "${closure}/store-paths"))
              );
            in
            ((
              nix-tarball-bundler.packages.${pkgs.stdenv.hostPlatform.system}.bundler.override {
                inherit buildRunner;
              }
            ) wine-3dsmax).overrideAttrs (old: {
              buildPhase = ''
                tar -czf $out \
                  --owner=0 --group=0 --numeric-owner --mode=u+rw,uga+r \
                  --hard-dereference \
                  --mtime="@$SOURCE_DATE_EPOCH" \
                  --format=gnu \
                  --sort=name \
                  ${wine-3dsmax.meta.mainProgram} ${lib.concatStringsSep " " storePaths}
              '';
              meta = (old.meta or { }) // {
                description = "可解压即用的 wine-3dsmax 预编译 tar.gz";
                inherit (wine-3dsmax.meta) homepage license platforms;
              };
            });
        }
      );

      checks = forAllSystems (pkgs: {
        wine-3dsmax-tools = pkgs.callPackage ./nix/tests { };
      });
    };
}
