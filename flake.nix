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
          wine-3dsmax-portable =
            (
              (nix-tarball-bundler.packages.${pkgs.stdenv.hostPlatform.system}.bundler.override {
                buildRunner = pkgs.callPackage ./nix/runner.nix { };
              }) wine-3dsmax
            ).overrideAttrs (old: {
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
