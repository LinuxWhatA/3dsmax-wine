# nix-tarball-bundler 默认的 Rust runner 没有把命令行参数转发给入口，
# 而 wine-3dsmax 的 run / setup-runtimes 等子命令都依赖参数；这里按同样的接口
# 提供一个静态 C 启动器，只替换 upstream bundler 的 buildRunner。
{ pkgsStatic }:
drv:
let
  # nix-user-chroot 的集成测试需要 bind mount，在 Nix 构建沙箱 / GitHub
  # runner 里会以 EACCES 失败；这里只打包二进制，跳过这个环境相关的测试。
  nixUserChroot = pkgsStatic.nix-user-chroot.overrideAttrs (_: {
    doCheck = false;
  });
  entrypoint = "${drv}/bin/${drv.meta.mainProgram}";
in
pkgsStatic.stdenv.mkDerivation {
  pname = "wine-3dsmax-runner";
  version = "0.1.0";
  dontUnpack = true;
  nativeBuildInputs = [ pkgsStatic.stdenv.cc ];

  buildCommand = ''
    mkdir -p $out/bin
    cat > runner.c <<'EOF'
    #include <stdio.h>
    #include <stdlib.h>
    #include <string.h>
    #include <unistd.h>
    #include <limits.h>

    int main(int argc, char **argv) {
        char exe[PATH_MAX];
        ssize_t len = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
        if (len < 0) {
            perror("readlink /proc/self/exe");
            return 1;
        }
        exe[len] = '\0';
        char *slash = strrchr(exe, '/');
        if (slash == NULL) {
            fprintf(stderr, "cannot determine bundle directory\n");
            return 1;
        }
        *slash = '\0';

        char chroot[PATH_MAX];
        char nixdir[PATH_MAX];
        int n;
        n = snprintf(chroot, sizeof(chroot), "%s/nix${builtins.substring 4 (builtins.stringLength nixUserChroot - 4) nixUserChroot}/bin/nix-user-chroot", exe);
        if (n < 0 || (size_t)n >= sizeof(chroot)) {
            fprintf(stderr, "bundle path too long\n");
            return 1;
        }
        n = snprintf(nixdir, sizeof(nixdir), "%s/nix", exe);
        if (n < 0 || (size_t)n >= sizeof(nixdir)) {
            fprintf(stderr, "bundle path too long\n");
            return 1;
        }

        char **args = calloc((size_t)argc + 3, sizeof(char *));
        if (args == NULL) {
            perror("calloc");
            return 1;
        }
        args[0] = chroot;
        args[1] = nixdir;
        args[2] = "${entrypoint}";
        for (int i = 1; i < argc; i++)
            args[i + 2] = argv[i];
        args[argc + 2] = NULL;

        execv(chroot, args);
        perror("execv nix-user-chroot");
        return 1;
    }
    EOF
    $CC -static -O2 -o $out/bin/runner runner.c
  '';
}
