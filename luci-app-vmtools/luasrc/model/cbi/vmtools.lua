-- LuCI page: VMware Tools (vmtoolsd) status and service actions
local sys = require "luci.sys"
local utl = require "luci.util"

local function cmd_output(cmd)
	local out = sys.exec(cmd .. " 2>/dev/null")
	if out == nil then
		return ""
	end
	return utl.trim(tostring(out))
end

local function service_running()
	return cmd_output("pidof vmtoolsd") ~= ""
end

local function service_enabled()
	return cmd_output("ls /etc/rc.d/S*vmtoolsd") ~= ""
end

local f = SimpleForm("vmtools", "VMware Tools",
	"管理 VMware 虚拟机集成服务 vmtoolsd：ESXi / Workstation 下的时间同步、IP 上报、心跳与软电源操作。")
f.submit = false
f.reset = false

local s = f:section(SimpleSection)

local o = s:option(DummyValue, "_status", "服务状态")
function o.cfgvalue(self, section)
	return service_running() and "运行中（running）" or "已停止（stopped）"
end

o = s:option(DummyValue, "_boot", "开机自启")
function o.cfgvalue(self, section)
	return service_enabled() and "已启用" or "已禁用"
end

o = s:option(DummyValue, "_version", "程序版本")
function o.cfgvalue(self, section)
	local v = cmd_output("/bin/vmtoolsd -v")
	return (v ~= "" and v) or "未获取到（/bin/vmtoolsd 不可用）"
end

o = s:option(DummyValue, "_platform", "虚拟化平台")
function o.cfgvalue(self, section)
	local v = cmd_output("/bin/vmware-checkvm")
	return (v ~= "" and v) or "未检测到 VMware 虚拟机"
end

o = s:option(DummyValue, "_hint", "说明")
function o.cfgvalue(self, section)
	return "点击按钮后状态会自动刷新；也可以在「系统 - 启动项」中管理 vmtoolsd。"
end

local function add_action(name, title, action, style)
	local b = s:option(Button, name, title)
	b.inputstyle = style or "apply"
	function b.write(self, section, value)
		sys.call("/etc/init.d/vmtoolsd " .. action .. " >/dev/null 2>&1")
	end
end

add_action("_start", "启动服务", "start")
add_action("_stop", "停止服务", "stop", "reset")
add_action("_restart", "重启服务", "restart")
add_action("_enable", "启用开机自启", "enable")
add_action("_disable", "禁用开机自启", "disable", "reset")

return f
