# This is free software, licensed under the Apache License, Version 2.0 .

# The repository root is the package itself: Makefile, htdocs/, root/ and po/
# all live at the top level, so the checkout is cloned straight into
# package/luci-app-airoha-npu or used as a src-link feed entry.
#
# Do not nest another luci-app-airoha-npu/ directory below this one.
# include/scan.mk treats every Makefile up to five directory levels deep as a
# package of its own, so a nested copy is scanned as a second package with the
# same name: its stale files shadow this one and a bad `include` in it aborts
# the feed scan with "please fix .../Makefile".

include $(TOPDIR)/rules.mk

PKG_VERSION:=1.1.0
PKG_RELEASE:=2

PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

LUCI_TITLE:=LuCI Airoha SoC Status (NPU, CPU, Frame Engine)
LUCI_MAINTAINER:=Ryan Chen <rchen14b@gmail.com>
LUCI_URL:=https://github.com/xxosdev/luci-app-airoha-npu
LUCI_DESCRIPTION:=Status page for Airoha EN7581 and AN7583 SoCs: NPU state and \
	reserved memory, the Frame Engine port counters and PSE queues, the PPE \
	flow offload table, CPU frequency, temperature and governor with direct PLL \
	overclock, plus a per-band view of whatever wireless hardware the board \
	carries. The Frame Engine section and the overclock control read and write \
	registers through the busybox devmem applet (CONFIG_BUSYBOX_CONFIG_DEVMEM), \
	which is not enabled in a default build; without it the rest of the page \
	still works. The PPE table needs CONFIG_KERNEL_DEBUG_FS. The wireless \
	section enumerates /sys/class/ieee80211 generically, so it works with any \
	mac80211 driver (mt76, ath11k, ...) and hides itself on wired-only boards.
LUCI_DEPENDS:=+luci-base @TARGET_airoha

# rpcd execs /usr/libexec/rpcd/luci.airoha_npu directly and luci.mk installs
# root/ with `cp -pR`, so the mode recorded in the checkout is the mode that
# ends up in the package. That file is committed as 100755; if a clone ever loses
# the bit, the package still installs but rpcd cannot run the plugin: `list`
# produces nothing, the object gets no methods, every ubus call fails and the
# page renders completely empty ("unrecognised SoC"). This hook keeps such an
# install working. The rest repeats luci.mk's default postinst, which defining
# our own replaces.
#
# The htdocs chmod is a different story: when CONFIG_LUCI_JSMIN is on, luci.mk
# minifies every .js in place with `jsmin < src > src.o; mv src.o src`, and the
# shell redirect creates src.o as 0666 & ~umask. The result is a world-writable
# file in /www while every other installed file stays 0644. Harmless (uhttpd
# only reads it, and LuCI runs as root), but it is the kind of mode that shows
# up in a hardening audit, so pin it.
define Package/luci-app-airoha-npu/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	chmod 755 /usr/libexec/rpcd/luci.airoha_npu 2>/dev/null
	chmod 644 /www/luci-static/resources/view/airoha_npu/*.js 2>/dev/null
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
	exit 0
}
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
