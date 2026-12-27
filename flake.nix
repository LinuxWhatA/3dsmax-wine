{
  description = "Autodesk 3ds Max 2026 on Linux: patched Wine 12.0 / 11.0 patches, DXVK patches and setup scripts";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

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
          # 只包含 /nix/store 闭包的 tar.gz；不带 nix-user-chroot 或顶层启动器。
          # 解压到 / 后直接运行 /nix/store/*-wine-3dsmax-*/bin/wine-3dsmax。
          wine-3dsmax-closure =
            let
              closure = pkgs.closureInfo { rootPaths = [ wine-3dsmax ]; };
              storePaths = pkgs.lib.sort builtins.lessThan (
                pkgs.lib.filter (p: p != "") (pkgs.lib.splitString "\n" (builtins.readFile "${closure}/store-paths"))
              );
            in
            pkgs.stdenvNoCC.mkDerivation {
              pname = "wine-3dsmax-closure";
              version = wine-3dsmax.version;
              dontUnpack = true;
              nativeBuildInputs = [ pkgs.gnutar pkgs.gzip ];

              buildCommand = ''
                tar -czf $out \
                  --owner=0 --group=0 --numeric-owner --mode=u+rw,uga+r \
                  --hard-dereference \
                  --mtime="@$SOURCE_DATE_EPOCH" \
                  --format=gnu \
                  --sort=name \
                  -C / ${pkgs.lib.concatStringsSep " " (
                    map (p: pkgs.lib.escapeShellArg (pkgs.lib.removePrefix "/" p)) storePaths
                  )}
              '';

              meta = {
                description = "wine-3dsmax 的完整 /nix/store 闭包 tar.gz";
                inherit (wine-3dsmax.meta) homepage license platforms;
              };
            };
        }
      );

      checks = forAllSystems (pkgs: {
        wine-3dsmax-tools = pkgs.callPackage ./nix/tests { };
      });
    };
}
