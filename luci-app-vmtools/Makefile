include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-vmtools
PKG_VERSION:=1.0
PKG_RELEASE:=1
PKGARCH:=all

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-vmtools
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=LuCI app for VMware Tools (open-vm-tools)
  DEPENDS:=+open-vm-tools +luci-compat
  PKGARCH:=all
endef

define Package/luci-app-vmtools/description
  LuCI page to view and control the VMware Tools guest service (vmtoolsd).
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/luci-app-vmtools/install
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller $(1)/usr/lib/lua/luci/model/cbi
	$(INSTALL_DATA) ./luasrc/controller/vmtools.lua $(1)/usr/lib/lua/luci/controller/
	$(INSTALL_DATA) ./luasrc/model/cbi/vmtools.lua $(1)/usr/lib/lua/luci/model/cbi/
endef

$(eval $(call BuildPackage,luci-app-vmtools))
