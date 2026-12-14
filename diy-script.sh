#!/bin/bash
# ============================================================================
# iStoreOS 25.12 (istoreos/istoreos;istoreos-25.12) 专用定制脚本
#
# 与旧 Lean LEDE 版的区别：不再替换 golang feed、不再删除 coolsnowwolf feed
# 里的包、不再引入 PassWall / SSR Plus / OpenClash / OAF / Vantage 主题等
# Lean 系包（iStoreOS 的 jjm2473 feed 里没有这些路径，硬套会直接中断编译）。
# 首页与商店由官方 store feed + nas-packages 稀疏克隆提供，Tailscale 与
# VMware Tools 由 iStoreOS 自带 feed 提供。
# ============================================================================

cp -f $GITHUB_WORKSPACE/feeds.conf.default feeds.conf.default

# -------------------------------------------------------------------
# apk 包格式下 Perl 模块版本号非法（只在 USE_APK 开启时才需要）
# Perl feed 的 lang/perl/perlmod.mk 会给每个 Perl 模块版本追加
# "+perl5.28"，apk mkpkg 的 version 字段不接受 "+"，会中断 world 编译。
# 幂等：上游若已自行适配 apk 则自动跳过。
# -------------------------------------------------------------------
python3 - <<'PY'
from pathlib import Path

cfg = Path(".config")
use_apk = cfg.exists() and "CONFIG_USE_APK=y" in cfg.read_text().splitlines()
if not use_apk:
    print("::notice::使用 opkg/ipk 打包路径，Perl 版本号无需修复")
    raise SystemExit(0)

fixed = 0
for p in Path("feeds/packages").glob("**/perlmod.mk"):
    lines = p.read_text().splitlines(True)
    out = [
        ("# apk version must not contain '+': perl version suffix removed\n"
         if "+perl$(PERL_VERSION2)" in line else line)
        for line in lines
    ]
    if out != lines:
        p.write_text("".join(out))
        fixed += 1
        print("::notice::已修复 Perl 版本号: %s" % p)

left = [str(p) for p in Path("feeds/packages").glob("**/perlmod.mk")
        if "+perl$(PERL_VERSION2)" in p.read_text()]
if left:
    raise SystemExit("::error::perlmod.mk 仍含非法版本后缀: %s" % left)
print("::notice::Perl 版本号检查通过（修复 %d 处，无残留 '+' 后缀）" % fixed)
PY

# 修改默认管理地址：iStoreOS 在 package/istoreos-files/Makefile 的 postinst
# 里把 192.168.1.1 改成自己的 192.168.100.1（同时改 config_generate 与
# flash.js）。这里把目标值改成用户要求的 192.168.50.1，让官方 postinst
# 自己完成全链路替换，避免漏改运行期脚本。
if grep -q '192.168.100.1' package/istoreos-files/Makefile; then
    sed -i 's/192\.168\.100\.1/192.168.50.1/g' package/istoreos-files/Makefile
    echo "::notice::默认管理地址已改为 192.168.50.1（经由 istoreos-files postinst）"
else
    echo "::error::package/istoreos-files/Makefile 结构变化，无法设置默认管理地址"
    exit 1
fi

# 修改默认主机名（files/ 目录会被 buildroot 覆盖进 rootfs，uci-defaults 首启执行）
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99_custom_hostname <<'EOF'
#!/bin/sh
uci set system.@system[0].hostname='Openwrt'
uci commit system
exit 0
EOF
chmod +x files/etc/uci-defaults/99_custom_hostname

# 自定义设备型号（LuCI 状态页 / iStoreOS 首页的「设备型号」）
# x86 开机时 target/linux/x86/base-files/lib/preinit/01_sysinfo 会读取 DMI 的
# sys_vendor + product_name 拼成 /tmp/sysinfo/model，procd 的 ubus system board
# 再把它作为 model 字段提供给前端（首页 /u/system/version/ 也走这条链路）。
# 这里只覆盖显示用的 model，board_name 仍由真实 DMI 生成（/etc/board.d 依赖它
# 做机型匹配），避免中文被 sanitize_name_x86 转成连字符后影响网络配置。幂等执行。
python3 - <<'PY'
from pathlib import Path

p = Path("target/linux/x86/base-files/lib/preinit/01_sysinfo")
model = "铭凡——U820"
marker = "# CUSTOM_DEVICE_MODEL"
text = p.read_text(encoding="utf-8")
if marker not in text:
    anchor = "\tsanitize_name_x86 /tmp/sysinfo/model > /tmp/sysinfo/board_name\n"
    if anchor not in text:
        raise SystemExit("::error::01_sysinfo 结构变化，无法注入自定义设备型号")
    text = text.replace(anchor, anchor +
        "\t# CUSTOM_DEVICE_MODEL: 只覆盖显示型号，board_name 仍取自真实 DMI\n"
        "\techo \"%s\" > /tmp/sysinfo/model\n" % model, 1)
    p.write_text(text, encoding="utf-8")
if 'echo "%s" > /tmp/sysinfo/model' % model not in text:
    raise SystemExit("::error::自定义设备型号注入失败")
print("::notice::自定义设备型号已生效: %s" % model)
PY

# Git 稀疏克隆，只拉取指定目录到本地 package/ 下
function git_sparse_clone() {
  branch="$1" repourl="$2" && shift 2
  git clone --depth=1 -b $branch --single-branch --filter=blob:none --sparse $repourl
  repodir=$(echo $repourl | awk -F '/' '{print $(NF)}')
  cd $repodir && git sparse-checkout set $@
  mv -f $@ ../package
  cd .. && rm -rf $repodir
}

# -------------------------------------------------------------------
# iStoreOS 首页（quickstart 仪表盘）：iStoreOS 源码树与各 feed 都不自带
# luci-app-quickstart，需要从 linkease/nas-packages-luci 与 nas-packages
# 稀疏克隆；商店 luci-app-store 则由 feeds.conf.default 的 store feed 提供。
# -------------------------------------------------------------------
git_sparse_clone main https://github.com/linkease/nas-packages-luci luci/luci-app-quickstart
git_sparse_clone master https://github.com/linkease/nas-packages network/services/quickstart

QS_DIR="package/quickstart"
QS_LUCI="package/luci-app-quickstart"
if [ ! -f "$QS_DIR/Makefile" ] || [ ! -f "$QS_LUCI/Makefile" ]; then
    echo "::error::quickstart 源码拉取失败，iStoreOS 首页不会进入固件"
    exit 1
fi

# quickstart 是预编译二进制，原 DEPENDS 是带续行的两行且带 smartd / mdadm /
# parted 等 NAS 组件；缺依赖时 defconfig 会静默丢弃整个包。这里收敛为首页
# 运行必需且 iStoreOS feed 确定存在的依赖（用 python 整块替换，避免残留
# 孤立续行破坏 Makefile）。
python3 - <<'PY'
p = "package/quickstart/Makefile"
lines = open(p).read().splitlines(True)
out, i = [], 0
while i < len(lines):
    if lines[i].lstrip().startswith("DEPENDS:="):
        out.append("  DEPENDS:=@(x86_64||aarch64||arm) +bash +mount-utils +block-mount +ip-full +ubus +uci\n")
        i += 1
        while i < len(lines) and lines[i].lstrip().startswith("+"):
            i += 1
        continue
    out.append(lines[i])
    i += 1
open(p, "w").writelines(out)
PY

# 两个 controller 都是老式 Lua 模块（module(..., package.seeall)），
# LuCI 24.10+ 默认 ucode 化，必须由 luci-compat 提供兼容层。
sed -i 's/^LUCI_DEPENDS:=.*/LUCI_DEPENDS:=+quickstart +luci-app-store +luci-compat/' "$QS_LUCI/Makefile"

# 让 admin/quickstart 排到 admin 节点第一位：LuCI 访问根路径时会跳到
# firstchild（order 最小的子节点），这就是 iStoreOS 首页的落地方式。
sed -i 's/_("QuickStart"), 1)/_("QuickStart"), 0)/' "$QS_LUCI/luasrc/controller/quickstart.lua"

# 隔离 DNS：startdhns 在 WAN ifup 时调用 quickstart ifaceEvent / uciChange，
# 会介入 DHCP / DNS 配置，与 Tailscale / 其它分流插件冲突。
# 保留文件占位（Makefile install 会拷贝它们），但把逻辑置空并禁止自启。
cat > "$QS_DIR/files/startdhns.init" <<'EOF'
#!/bin/sh /etc/rc.common
START=93
USE_PROCD=1
start_service() { :; }
EOF
printf '#!/bin/sh\nexit 0\n' > "$QS_DIR/files/startdhns.hotplug"

# 首次开机就启用主页服务；上游的 uci-default 只在 PKG_UPGRADE=1 时 enable，
# 新刷固件不会自启，首页 controller 里的 pgrep quickstart 判断会失败。
cat > "$QS_DIR/files/quickstart.uci-default" <<'EOF'
#!/bin/sh
mkdir -p /var/run/quickstart
/etc/init.d/quickstart enable
/etc/init.d/quickstart start
[ -x /etc/init.d/startdhns ] && /etc/init.d/startdhns disable
rm -f /tmp/luci-indexcache /tmp/luci-indexcache.*
exit 0
EOF

# -------------------------------------------------------------------
# iStore 商店在 25.12 的依赖适配：linkease/istore 的 LUCI_DEPENDS 里还带着
# "+libuci-lua"（Lua UCI 绑定），但 iStoreOS 25.12 的 luci feed 已全面 ucode
# 化，既没有 libuci-lua 也没有 luci-lua-runtime。Kconfig 会生成指向未定义
# 符号的 select，导致 defconfig 静默丢弃 CONFIG_PACKAGE_luci-app-store
# （Run 49307702514 在 5 分钟自检处即因此失败）。换成官方 README 要求的
# +luci-compat（19.07+ 集成 iStore 的必需依赖），其余依赖保持不变。
# -------------------------------------------------------------------
STORE_MK="feeds/store/luci/luci-app-store/Makefile"
if [ ! -f "$STORE_MK" ]; then
    echo "::error::未找到 $STORE_MK，iStore 商店依赖无法适配"
    exit 1
fi
# 收敛整个 LUCI_DEPENDS（不只是 +libuci-lua）：+curl / +tar 会把这两个包
# 自身的依赖传递成 Kconfig 的 "depends on !(PACKAGE_TAR_XZ) || PACKAGE_xz-utils"
# 和 "depends on !(LIBCURL_LDAP && USE_GLIBC) || USE_GLIBC"，条件不满足时
# PACKAGE_luci-app-store 直接不可见（Run 49313136673 的 Kconfig 诊断确认）。
# curl / tar 改由 configs/x86_64.config 显式选中，运行期依赖不受影响。
sed -i 's/^LUCI_DEPENDS:=.*/LUCI_DEPENDS:=+luci-compat +mount-utils +luci-lib-taskd/' "$STORE_MK"
if grep -q 'libuci-lua' "$STORE_MK"; then
    echo "::error::$STORE_MK 仍含 25.12 不存在的 +libuci-lua 依赖"
    exit 1
fi
grep -q '^LUCI_DEPENDS:=+luci-compat +mount-utils +luci-lib-taskd$' "$STORE_MK" || {
    echo "::error::$STORE_MK 依赖收敛失败"
    exit 1
}
echo "::notice::iStore 商店依赖已收敛（去掉 +libuci-lua / +curl / +tar）"

# luci.mk 会给所有带 luasrc/ 的 LuCI 包追加 +luci-lua-runtime，但 25.12 的
# luci feed 里没有这个包（luci-compat 自己也是依赖它）。未定义的 select 目标
# 会让 Kconfig 处于异常状态（日志里有 recursive dependency detected）。
# 统一换成确实存在的兼容层 +luci-compat，对首页包同样生效。
LUCI_MK="feeds/luci/luci.mk"
if [ -f "$LUCI_MK" ] && grep -q 'LUCI_DEPENDS += +luci-lua-runtime' "$LUCI_MK"; then
    sed -i 's/LUCI_DEPENDS += +luci-lua-runtime/LUCI_DEPENDS += +luci-compat/' "$LUCI_MK"
    echo "::notice::luci.mk 的 +luci-lua-runtime 已替换为 +luci-compat"
fi

# 新增的 package/ 目录必须清掉 tmpinfo 缓存才会被 buildroot 扫描到
rm -rf tmp
./scripts/feeds install -a

# -------------------------------------------------------------------
# 强制选中（防止被前置 defconfig 清除；feed 装好后再追加符号才有效）
# -------------------------------------------------------------------
cat >> .config <<EOF
# iStoreOS 首页三件套
CONFIG_PACKAGE_quickstart=y
CONFIG_PACKAGE_luci-app-quickstart=y
CONFIG_PACKAGE_luci-compat=y
# iStore 商店及其依赖（store feed）
CONFIG_PACKAGE_luci-app-store=y
CONFIG_PACKAGE_taskd=y
CONFIG_PACKAGE_luci-lib-taskd=y
CONFIG_PACKAGE_luci-lib-xterm=y
# Tailscale 与 LuCI 界面（jjm2473/packages + jjm2473/luci 自带）
CONFIG_PACKAGE_tailscale=y
CONFIG_PACKAGE_luci-app-tailscale-community=y
CONFIG_PACKAGE_luci-i18n-tailscale-community-zh-cn=y
# VMware Tools
CONFIG_PACKAGE_open-vm-tools=y
EOF

# 修复 tools/dwarves 在新版 CMake + Ninja 下的 RPATH 重链接错误（幂等）
if [ -f tools/dwarves/Makefile ] && ! grep -q 'CMAKE_BUILD_WITH_INSTALL_RPATH=ON' tools/dwarves/Makefile; then
    echo 'CMAKE_HOST_OPTIONS += -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON' >> tools/dwarves/Makefile
    echo '::notice::tools/dwarves: 已注入 CMAKE_BUILD_WITH_INSTALL_RPATH=ON'
else
    echo '::notice::tools/dwarves: 无需补丁'
fi

echo "::notice::iStoreOS 25.12 定制脚本执行完毕"
