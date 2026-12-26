{
  description = "Autodesk 3ds Max 2026 on Linux: patched Wine 12.0 / 11.0 patches, DXVK patches and setup scripts";

  inputs.nixpkgs.url = "git+https://git.nju.edu.cn/nix-mirror/nixpkgs.git?ref=nixpkgs-unstable&shallow=1";

  outputs =
    { self, nixpkgs }:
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
        }
      );

      checks = forAllSystems (pkgs: {
        wine-3dsmax-tools = pkgs.callPackage ./nix/tests { };
      });
    };
}
