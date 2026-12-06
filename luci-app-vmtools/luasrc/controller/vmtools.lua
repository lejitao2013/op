-- LuCI menu entry for VMware Tools (open-vm-tools)
module("luci.controller.vmtools", package.seeall)

function index()
	entry({"admin", "services", "vmtools"}, cbi("vmtools"), "VMware Tools", 90)
end
