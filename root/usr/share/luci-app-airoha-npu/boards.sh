#
# Per-board display metadata for luci-app-airoha-npu.
#
# Sourced by /usr/libexec/rpcd/luci.airoha_npu. Keyed by the first entry of
# /proc/device-tree/compatible - the only identifier that survives rebadging,
# since /tmp/sysinfo/model is a vendor string that changes per SKU.
#
# Two rules, learned from the three AN7581 boxes this was tested on:
#
#   1. Model name only. Port labels are filled in only after watching which
#      GDM counter moves under traffic on that specific board. Guessing is
#      worse than showing a bare "GDM2": a wrong label is believed, a neutral
#      one is obviously unlabelled.
#   2. Never list a port that is not there. An empty label means "this board
#      has one, we do not know what it is"; leave the entry out entirely if
#      the mainline driver does not expose it at all.
#
# Adding a board is two lines: one in board_lookup_model, and its GDM labels
# (if known) in board_lookup_gdm.
#

board_lookup_model() {
	case "$1" in
	fiberhome,hg5585f-cu) echo "FiberHome HG5585F CU" ;;
	fiberhome,hg5585f-ct) echo "FiberHome HG5585F CT" ;;
	h3c,hm2004-du)        echo "H3C HM2004-DU" ;;
	*) echo "" ;;
	esac
}

# $1 = compatible, $2 = gdm1 | gdm2 | gdm4. Empty output means "no label".
#
# How to fill these in: plug one port at a time, push traffic through it, and
# note which gdmN tx/rx counter climbs in the Frame Engine view. On the boards
# above, lan1/lan2/lan3/lan4 and pon0 do not map to GDM index in an obvious
# way (lan1 hangs off the ethernet MAC together with pon0), so this has to be
# measured rather than inferred from the netdev names.
board_lookup_gdm() {
	local compat="$1" port="$2"

	case "$compat|$port" in
	# Example, once verified by the traffic test described above:
	#   fiberhome,hg5585f-cu|gdm1) echo "LAN1" ;;
	*) echo "" ;;
	esac
}
