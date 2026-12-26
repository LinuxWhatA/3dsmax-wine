{ stdenvNoCC, dxvk, ... }:
# DXVK 3.x 在 3ds Max 线框档有回归：滚轮缩放一次之后对象就不再被绘制（放大缩回都不恢复）。
# 根因是 dxbc-spirv 只处理每条输出声明上第一条流输出条目，Max 的边重建用到同一语义的两条，
# 第二条被丢掉后每图元标志缓冲永远没人写；打上补丁即可，故这里用打过补丁的 nixpkgs dxvk_3。
# wine-3dsmax 只用到 .bin 输出里的 x64/x32 DLL，布局沿用 nixpkgs dxvk 的约定。
# 排查过程见 nix-config/docs/wine-3dsmax-wireframe-depth.md。
let
  patch = ../patches/dxvk/dxvk-xfb-entries.patch;
  withPatch =
    pkg:
    pkg.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ patch ];
    });
  # 取 nixpkgs dxvk 的 passthru：它已经按 win32 线程模型调整过两个交叉包集合
  dxvk32 = withPatch dxvk.dxvk32;
  dxvk64 = withPatch dxvk.dxvk64;
in
stdenvNoCC.mkDerivation {
  # 与 nixpkgs 的 dxvk / dxvk_2 在 store 名上分开：它们也叫 dxvk-<版本>，看日志时认不出谁是谁
  pname = "dxvk-wine-3dsmax";
  inherit (dxvk64) version;
  # 同时给出 out：stdenv 的 fixup 阶段需要有非 dev 输出可指，只留 bin 会报 _assignFirst
  outputs = [
    "out"
    "bin"
  ];
  # 交叉包的 bin 输出里就是 DLL，按 x64/x32 摆好
  buildCommand = ''
    mkdir -p $out $bin
    ln -s ${dxvk32}/bin $bin/x32
    ln -s ${dxvk64}/bin $bin/x64
  '';
  meta = {
    description = "DXVK ${dxvk64.version}（已打 3ds Max 线框档流输出补丁，仅供 wine-3dsmax）";
    inherit (dxvk64.meta) homepage license;
    platforms = [ "x86_64-linux" ];
  };
}
