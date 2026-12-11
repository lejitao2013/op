#!/bin/bash

cp -f $GITHUB_WORKSPACE/feeds.conf.default feeds.conf.default
rm -rf feeds/helloworld package/feeds/helloworld feeds/smpackage package/feeds/smpackage
./scripts/feeds update -a

# -------------------------------------------------------------------
# 修复 apk 包格式下 Perl 模块版本号非法（上游 2026-12 起由 ipk 改用 apk）
# coolsnowwolf/packages 的 lang/perl/perlmod.mk 会给每个 Perl 模块的版本
# 追加 "+perl5.28"，例如 perl-http-date 变成 6.05+perl5.28-r2。apk mkpkg
# 的 version 字段不接受 "+"，会报 "package version is invalid" 并中断整个
# world 编译（Run 48594046399 即因此失败）。这里去掉那行赋值，版本回落为
# 合法的 6.05-r2；PKG_SOURCE / PKG_BUILD_DIR 在 include 之前已用 := 展开，
# 不受影响。幂等：上游若已自行适配 apk 则自动跳过。
# -------------------------------------------------------------------
python3 - <<'PY'
from pathlib import Path

# 该清理只在 apk 打包路径下需要；USE_APK 关闭时保持上游原样，
# 避免改动 opkg 时代 Perl 包原有的版本标识。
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

# 移除 Lean packages feed 里锁死 2025-07-03 的旧版 OpenAppFilter 定义（v6.1.4）。
# 界面 / 服务 / 内核模块统一改由 destan19/OpenAppFilter 官方默认分支提供，
# 以后每次编译自动跟随官方最新版；不移除则 kmod-oaf / appfilter 会被重复定义，
# Kconfig 出现递归依赖，导致 luci-app-oaf 在 defconfig 时被静默丢弃。
rm -rf feeds/packages/net/open-app-filter
rm -rf package/feeds/packages/open-app-filter

# 修改默认IP
sed -i 's/192.168.1.1/192.168.50.1/g' package/base-files/files/bin/config_generate

# 修改默认主机名（不能为纯数字，也不能使用中文）
sed -i "/^uci commit system/i uci set system.@system[0].hostname='Openwrt'" package/lean/default-settings/files/zzz-default-settings

# 自定义设备型号（LuCI 状态页 / iStoreOS 首页的「设备型号」）
# x86 开机时 target/linux/x86/base-files/lib/preinit/01_sysinfo 会读取 DMI 的
# sys_vendor + product_name 拼成 /tmp/sysinfo/model，procd 的 ubus system board
# 再把它作为 model 字段提供给前端。这里只覆盖显示用的 model，board_name 仍由
# 真实 DMI 生成（/etc/board.d/02_network 依赖它做机型匹配），避免中文被
# sanitize_name_x86 转成连字符后影响网络配置。幂等执行。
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

# 更改默认 Shell 为 zsh
# sed -i 's/\/bin\/ash/\/usr\/bin\/zsh/g' package/base-files/files/etc/passwd

# TTYD 免登录
sed -i 's/\/bin\/login/\/bin\/login -f root/' feeds/packages/utils/ttyd/files/ttyd.config

# 删除ipv6前缀
sed -i 's/auto//' package/base-files/luci2/bin/config_generate

# 移除要替换的包
rm -rf feeds/packages/net/mosdns
rm -rf feeds/packages/net/msd_lite
rm -rf feeds/packages/net/smartdns
rm -rf feeds/luci/themes/luci-theme-argon
rm -rf feeds/luci/themes/luci-theme-argon-mod
rm -rf feeds/luci/applications/luci-app-argon-config
rm -rf feeds/luci/themes/luci-theme-netgear
rm -rf feeds/luci/applications/luci-app-mosdns
rm -rf feeds/luci/applications/luci-app-netdata
rm -rf feeds/luci/applications/luci-app-serverchan
rm -rf feeds/luci/applications/luci-app-smartdns
# rm -rf feeds/packages/helloworld
rm -rf feeds/packages/lang/golang
rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box,chinadns-ng,dns2socks,hysteria,ipt2socks,microsocks,naiveproxy,shadowsocks-rust,shadowsocksr-libev,simple-obfs,tcping,v2ray-plugin,xray-plugin,geoview,shadow-tls,smartdns}
rm -rf feeds/luci/applications/luci-app-passwall
rm -rf feeds/packages/net/daed
rm -rf feeds/packages/net/dae
rm -rf feeds/luci/applications/luci-app-daed
rm -rf feeds/luci/applications/luci-app-dae
rm -rf package/feeds/packages/daed
rm -rf package/feeds/packages/dae
rm -rf package/feeds/luci/luci-app-daed
rm -rf package/feeds/luci/luci-app-dae
rm -rf package/lean/daed
rm -rf package/lean/dae
rm -rf feeds/packages/net/openvswitch
rm -rf feeds/packages/net/ovsd
# rm -rf feeds/packages/utils/dockerd
# rm -rf feeds/packages/utils/docker
# rm -rf feeds/packages/utils/containerd
# rm -rf feeds/packages/utils/runc
# rm -rf feeds/packages/net/ddns-go
rm -rf feeds/smpackage/daed*
rm -rf feeds/smpackage/dae*
rm -rf feeds/smpackage/luci-app-dae*

# Git稀疏克隆，只克隆指定目录到本地
function git_sparse_clone() {
  branch="$1" repourl="$2" && shift 2
  git clone --depth=1 -b $branch --single-branch --filter=blob:none --sparse $repourl
  repodir=$(echo $repourl | awk -F '/' '{print $(NF)}')
  cd $repodir && git sparse-checkout set $@
  mv -f $@ ../package
  cd .. && rm -rf $repodir
}

# 添加额外插件
# git clone --depth=1 https://github.com/kongfl888/luci-app-adguardhome package/luci-app-adguardhome
# git clone --depth=1 -b openwrt-18.06 https://github.com/tty228/luci-app-wechatpush package/luci-app-serverchan
git clone --depth=1 https://github.com/esirplayground/luci-app-poweroff package/luci-app-poweroff
git clone --depth=1 https://github.com/Jason6111/luci-app-netdata package/luci-app-netdata
# 应用过滤 OpenAppFilter：界面 luci-app-oaf / 服务 appfilter / 内核模块 kmod-oaf
# 全部来自官方仓库 https://github.com/destan19/OpenAppFilter 的默认分支，
# 不锁版本，以后每次编译自动拉取官方最新版（当前 v7.0 / appfilter 7.0.3）。
# Lean feeds 的旧版定义已在脚本开头移除，避免重复定义。
# 官方源码自带 Linux 6.15+ timer_shutdown_sync、6.4+ class_create 兼容分支，
# 且 appfilter 包自带 /usr/share/rpcd/acl.d/luci-app-oaf.json（App 管理授权），
# 因此不再需要旧的 6.18 timer API 注入补丁。
git clone --depth=1 https://github.com/destan19/OpenAppFilter.git package/OpenAppFilter
git_sparse_clone main https://github.com/Lienol/openwrt-package luci-app-filebrowser luci-app-ssr-mudb-server
git clone https://github.com/sbwml/packages_lang_golang -b 27.x feeds/packages/lang/golang

# 科学上网插件
git clone https://github.com/Openwrt-Passwall/openwrt-passwall-packages package/passwall-packages
git clone https://github.com/Openwrt-Passwall/openwrt-passwall package/passwall-luci
git clone https://github.com/sbwml/openwrt_helloworld package/helloworld
rm -rf package/helloworld/daed package/helloworld/luci-app-daed*
# rm -rf package/luci-app-daede
# git clone --depth=1 https://github.com/kenzok8/openwrt-daede.git package/luci-app-daede
# git clone https://github.com/QiuSimons/luci-app-dae package/dae

# 移除 daede / daed 对 vmlinux-btf 的虚拟包依赖检查
find package/ feeds/ -name "Makefile" | grep -E "daed|daede" | xargs sed -i -E 's/\+?(DAE|DAED)_USE_VMLINUX_BTF:vmlinux-btf//g; s/\+?vmlinux-btf//g'
# 启用 Linux 6.7+ 的 Netkit 驱动支持
for config_file in target/linux/rockchip/config-* target/linux/x86/config-*; do
  [ -f "$config_file" ] && echo "CONFIG_NETKIT=y" >> "$config_file"
done

# 替换为 Vantage 主题
rm -rf package/luci-theme-vantage
git clone --depth=1 https://github.com/anothaDev/luci-theme-vantage.git package/luci-theme-vantage
# 写入配置以自动选中 Vantage 主题及其控制面板、中文包
cat >> .config <<EOF
CONFIG_PACKAGE_luci-theme-vantage=y
CONFIG_PACKAGE_luci-app-vantage=y
CONFIG_PACKAGE_luci-i18n-vantage-zh-cn=y
CONFIG_PACKAGE_luci-i18n-vantage-theme-zh-cn=y
EOF

# Themes
git clone --depth=1 https://github.com/jerrykuku/luci-theme-argon.git package/luci-theme-argon
git clone --depth=1 https://github.com/jerrykuku/luci-app-argon-config.git package/luci-app-argon-config
# git clone --depth=1 https://github.com/sbwml/luci-theme-argon.git package/luci-theme-argon
# git clone --depth=1 https://github.com/sbwml/luci-app-argon-config.git package/luci-app-argon-config

# 更改 Argon 主题背景
#cp -f $GITHUB_WORKSPACE/images/bg1.jpg package/luci-theme-argon/htdocs/luci-static/argon/img/bg1.jpg
mkdir -p files/www/luci-static/argon/background
cp -f $GITHUB_WORKSPACE/images/bg1.jpg files/www/luci-static/argon/background/bg1.jpg

# SmartDNS
# git clone --depth=1 -b master https://github.com/pymumu/luci-app-smartdns package/luci-app-smartdns
# git clone --depth=1 https://github.com/pymumu/openwrt-smartdns package/smartdns

# msd_lite
git clone --depth=1 https://github.com/ximiTech/luci-app-msd_lite package/luci-app-msd_lite
git clone --depth=1 https://github.com/ximiTech/msd_lite package/msd_lite

# MosDNS 固件内停用（改用 OpenClash）；仅保留源码定义，消除 SSR Plus 依赖告警
git clone --depth=1 https://github.com/sbwml/luci-app-mosdns -b v5 package/mosdns
# git clone --depth=1 https://github.com/sbwml/luci-app-mosdns package/luci-app-mosdns
# git clone --depth=1 https://github.com/sbwml/v2ray-geodata package/v2ray-geodata

# Alist
# rm -rf feeds/packages/net/alist
# rm -rf feeds/luci/applications/luci-app-alist
# git clone --depth=1 https://github.com/sbwml/packages_lang_golang feeds/packages/lang/golang
# git clone --depth=1 https://github.com/sbwml/luci-app-alist package/alist

# DDNS.to + iStoreOS 首页（quickstart 仪表盘）与网络向导
git_sparse_clone main https://github.com/linkease/nas-packages-luci luci/luci-app-ddnsto luci/luci-app-quickstart
git_sparse_clone master https://github.com/linkease/nas-packages network/services/ddnsto network/services/quickstart

# -------------------------------------------------------------------
# iStoreOS 首页：集成 quickstart 仪表盘，并隔离 DNS / DHCP 副作用
# -------------------------------------------------------------------
QS_DIR="package/quickstart"
QS_LUCI="package/luci-app-quickstart"
if [ ! -f "$QS_DIR/Makefile" ] || [ ! -f "$QS_LUCI/Makefile" ]; then
    echo "::error::quickstart 源码拉取失败，iStoreOS 首页不会进入固件"
    exit 1
fi

# quickstart 是 iStoreOS 的预编译二进制，原 DEPENDS 是带续行的两行且带
# smartd / mdadm / parted 等 NAS 组件，Lean 的 packages feed 未必全部提供；
# 缺依赖时 defconfig 会静默丢弃整个包。这里收敛为首页运行必需且 Lean
# 源码确定存在的依赖（用 python 整块替换，避免残留孤立续行破坏 Makefile）。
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
# 会介入 DHCP / DNS 配置，与现有 OpenClash + PassWall 的分流冲突。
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

# iStore 官方商店改由 feeds.conf.default 的 istore feed 提供（官方推荐集成方式）。
# 旧写法把包 clone 到 package/luci/ 与 package/app-store-ui/ 子目录，实测这些包
# 未被 buildroot 扫描，商店不会进入固件；且在 feeds install -a 之后才新增的
# Makefile 容易被 prepare-tmpinfo 缓存跳过。feed 方式在 Install Feeds 阶段就
# 完成安装，luci-lib-taskd / luci-lib-xterm / taskd 依赖会自动解析。

# 在线用户
git_sparse_clone main https://github.com/haiibo/packages luci-app-onliner
sed -i '$i uci set nlbwmon.@nlbwmon[0].refresh_interval=2s' package/lean/default-settings/files/zzz-default-settings
sed -i '$i uci commit nlbwmon' package/lean/default-settings/files/zzz-default-settings
chmod 755 package/luci-app-onliner/root/usr/share/onliner/setnlbw.sh

# 友善uboot
# sed -i '/^UBOOT_TARGETS := rk3528-evb rk3588-evb/s/^/#/' package/boot/uboot-rk35xx/Makefile

# x86 型号只显示 CPU 型号
sed -i 's/${g}.*/${a}${b}${c}${d}${e}${f}${hydrid}/g' package/lean/autocore/files/x86/autocore

# Add autocore support for armsr-armv8
sed -i 's/TARGET_rockchip/TARGET_rockchip\|\|TARGET_armsr/g' package/lean/autocore/Makefile

# 修改本地时间格式
sed -i 's/os.date()/os.date("%a %Y-%m-%d %H:%M:%S")/g' package/lean/autocore/files/*/index.htm

# 版本号 / 发行版描述里显示自己的名字（替换上游留下的旧版本号与 LEDE 字样）
BUILD_SIGN="EagleFlight build $(TZ=UTC-8 date '+%Y.%m.%d') @ OpenWrt"
sed -i "/DISTRIB_REVISION/c\sed -i \"s/DISTRIB_REVISION='.*'/DISTRIB_REVISION='${BUILD_SIGN} '/g\" /etc/openwrt_release" package/lean/default-settings/files/zzz-default-settings
sed -i "/DISTRIB_DESCRIPTION/c\sed -i \"s/DISTRIB_DESCRIPTION='.*'/DISTRIB_DESCRIPTION='${BUILD_SIGN} '/g\" /etc/openwrt_release" package/lean/default-settings/files/zzz-default-settings
# 顺带把 os-release 等位置残留的 LEDE 字样一并替换，避免各处显示不一致
sed -i "s/LEDE /${BUILD_SIGN} /g" package/lean/default-settings/files/zzz-default-settings

# 修复 hostapd 报错
# cp -f $GITHUB_WORKSPACE/script/011-fix-mbo-modules-build.patch package/network/services/hostapd/patches/011-fix-mbo-modules-build.patch

# 修复 armv8 设备 xfsprogs 报错
# sed -i 's/TARGET_CFLAGS.*/TARGET_CFLAGS += -DHAVE_MAP_SYNC -D_LARGEFILE64_SOURCE/g' feeds/packages/utils/xfsprogs/Makefile

# fstools
# rm -rf package/system/fstools
# git clone https://github.com/sbwml/package_system_fstools -b openwrt-24.10 package/system/fstools

# util-linux
# rm -rf package/utils/util-linux
# git clone https://github.com/sbwml/package_utils_util-linux -b openwrt-24.10 package/utils/util-linux

# 修改 Makefile
# find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/..\/..\/luci.mk/$(TOPDIR)\/feeds\/luci\/luci.mk/g' {}
# find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/..\/..\/lang\/golang\/golang-package.mk/$(TOPDIR)\/feeds\/packages\/lang\/golang\/golang-package.mk/g' {}
# find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/PKG_SOURCE_URL:=@GHREPO/PKG_SOURCE_URL:=https:\/\/github.com/g' {}
# find package/*/ -maxdepth 2 -path "*/Makefile" | xargs -i sed -i 's/PKG_SOURCE_URL:=@GHCODELOAD/PKG_SOURCE_URL:=https:\/\/codeload.github.com/g' {}

# 取消所有主题自带的默认主题抢占（防止 argon 抢占）
find package/luci-theme-*/* -type f -name '*luci-theme-*' -print -exec sed -i '/set luci.main.mediaurlbase/d' {} \;

# 修改 LuCI 默认依赖主题为 vantage
sed -i 's/luci-theme-bootstrap/luci-theme-vantage/g' feeds/luci/collections/luci/Makefile
sed -i 's/luci-theme-bootstrap/luci-theme-vantage/g' feeds/luci/collections/luci-light/Makefile 2>/dev/null || true

# 清理 zzz-default-settings 中原有的主题设置，并在最后强制指定默认主题为 vantage
sed -i '/luci.main.mediaurlbase/d' package/lean/default-settings/files/zzz-default-settings
sed -i '/exit 0/i uci set luci.main.mediaurlbase="/luci-static/vantage"' package/lean/default-settings/files/zzz-default-settings
sed -i '/exit 0/i uci commit luci' package/lean/default-settings/files/zzz-default-settings
# sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile

# 测试开启bbr3
sed -i '/exit 0/i [ -e /sys/module/tcp_bbr3 ] && echo bbr3 > /proc/sys/net/ipv4/tcp_congestion_control' package/base-files/files/etc/rc.local

# 移除克隆仓库中冲突的 mihomo 变体定义
find package/ feeds/ -name "mihomo-alpha" -exec rm -rf {} + 2>/dev/null || true

# -------------------------------------------------------------------
# 移除旧版损坏的 xtables-addons 并通过 sparse-clone 快速拉取最新版
# -------------------------------------------------------------------
# rm -rf feeds/packages/net/xtables-addons package/feeds/packages/xtables-addons
# git clone --depth=1 --filter=blob:none --sparse https://github.com/openwrt/packages.git /tmp/owrt-pkgs
# cd /tmp/owrt-pkgs && git sparse-checkout set net/xtables-addons
# cd - >/dev/null
# mv -f /tmp/owrt-pkgs/net/xtables-addons feeds/packages/net/
# rm -rf /tmp/owrt-pkgs

cat >> package/kernel/linux/modules/netsupport.mk << 'EOF'

define KernelPackage/netkit
  SUBMENU:=$(NETWORK_SUPPORT_MENU)
  TITLE:=Netkit BPF device support
  KCONFIG:=CONFIG_NETKIT=y
  FILES:=$(LINUX_DIR)/drivers/net/netkit.ko
  AUTOLOAD:=$(call AutoLoad,30,netkit)
endef

$(eval $(call KernelPackage,netkit))
EOF
# 在 .config 中开启该模块
echo "CONFIG_PACKAGE_kmod-netkit=y" >> .config
sed -i 's/+kmod-fs-nfs-common-rpcsec//g' package/kernel/linux/modules/fs.mk

# 关闭生成 profiles.json 概览信息（对 x86 固件刷机和使用无任何影响）
# sed -i '/CONFIG_JSON_OVERVIEW_IMAGE_INFO/d' .config
# echo "# CONFIG_JSON_OVERVIEW_IMAGE_INFO is not set" >> .config

# 双保险：修复 json_overview_image_info.py，强制只取最后 2 行有效输出，忽略前面的警告行
# sed -i 's/\.splitlines()/\.splitlines()[-2:]/g' scripts/json_overview_image_info.py

rm -rf tmp
./scripts/feeds install -a -p daed -f
./scripts/feeds install -a

# 强制选中 daed 与 luci-app-daede（防止被前置 defconfig 清除，x86 和 Rockchip 均生效）
cat >> .config <<EOF
CONFIG_PACKAGE_daed=y
CONFIG_PACKAGE_luci-app-daede=y
CONFIG_PACKAGE_luci-i18n-daede-zh-cn=y
EOF

# 强制选中 OAF 的 LuCI 界面、服务与内核模块（防止被 defconfig 清除）
cat >> .config <<EOF
CONFIG_PACKAGE_luci-app-oaf=y
CONFIG_PACKAGE_appfilter=y
CONFIG_PACKAGE_kmod-oaf=y
EOF

# 强制选中 OpenClash（防止被前置 defconfig 清除）
cat >> .config <<EOF
CONFIG_PACKAGE_luci-app-openclash=y
EOF

# 强制选中 VMware Tools（防止被前置 defconfig 清除）
cat >> .config <<EOF
CONFIG_PACKAGE_open-vm-tools=y
EOF

# 强制选中 iStore 商店（防止被前置 defconfig 清除）
cat >> .config <<EOF
CONFIG_PACKAGE_luci-app-store=y
EOF

# 强制选中 iStoreOS 首页三件套（防止被前置 defconfig 清除）
cat >> .config <<EOF
CONFIG_PACKAGE_quickstart=y
CONFIG_PACKAGE_luci-app-quickstart=y
CONFIG_PACKAGE_luci-compat=y
EOF

# 强制选中 Tailscale 及 LuCI 界面（防止被前置 defconfig 清除）
# 本体来自 coolsnowwolf/packages 的 net/tailscale（含 tailscaled 与 tailscale CLI 软链、
# /etc/init.d/tailscale 与 /etc/config/tailscale），界面来自 coolsnowwolf/luci 的
# luci-app-tailscale-community（LUCI_DEPENDS:=+tailscale +ip +luci-base，自带 rpcd ACL）。
# 运行依赖 ca-bundle / ip-full / kmod-tun 均已在 configs/x86_64.config 中开启。
cat >> .config <<EOF
CONFIG_PACKAGE_tailscale=y
CONFIG_PACKAGE_luci-app-tailscale-community=y
CONFIG_PACKAGE_luci-i18n-tailscale-community-zh-cn=y
EOF

# 修复 tools/dwarves 在新版 CMake + Ninja 下的 RPATH 重链接错误（幂等，源码已修则自动跳过）
if [ -f tools/dwarves/Makefile ] && ! grep -q 'CMAKE_BUILD_WITH_INSTALL_RPATH=ON' tools/dwarves/Makefile; then
    echo 'CMAKE_HOST_OPTIONS += -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON' >> tools/dwarves/Makefile
    echo '::notice::tools/dwarves: 已注入 CMAKE_BUILD_WITH_INSTALL_RPATH=ON'
else
    echo '::notice::tools/dwarves: 无需补丁'
fi

# OpenAppFilter 三件套现全部来自 destan19/OpenAppFilter 官方默认分支，
# 源码自带 6.15+ timer_shutdown_sync / 6.4+ class_create 兼容分支，
# 旧的 Linux 6.18 timer API 注入补丁已随 feeds 旧包一并移除。
