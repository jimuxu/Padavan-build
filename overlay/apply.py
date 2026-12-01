#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
对 padavan 源码树打补丁（在 CI 里 checkout 之后、make 之前执行）。

改动清单：
  1. trunk/user/shared/src/defaults.h        LAN 默认 192.168.94.254 / DHCP 94.10-94.199
  2. trunk/user/rc/src/services_ex.c         生成的 dnsmasq.conf 增加 dhcp-sequential-ip
  3. trunk/user/www/n56u_ribbon_fixed/state.js   末尾注入「应用」菜单项
  4. 删除插件中心三个页面 + pluginctl
  5. 安装 /usr/sbin/appmgr 与 Advanced_Apps_Content.asp

任何一处锚点找不到都会抛异常让构建失败，避免"静默产出没打上补丁的固件"。
"""
import os
import re
import shutil
import sys

SRC = sys.argv[1] if len(sys.argv) > 1 else "src"
OVL = os.path.dirname(os.path.abspath(__file__))

def path(rel):
    return os.path.join(SRC, rel)

def read(rel):
    p = path(rel)
    if not os.path.isfile(p):
        raise SystemExit("MISSING FILE: %s" % p)
    with open(p, encoding="utf-8", errors="surrogateescape") as f:
        return f.read()

def write(rel, text):
    p = path(rel)
    with open(p, "w", encoding="utf-8", errors="surrogateescape") as f:
        f.write(text)
    print("  wrote %s" % rel)

def sub1(text, pattern, repl, what):
    new, n = re.subn(pattern, repl, text, count=1)
    if n != 1:
        raise SystemExit("PATCH FAILED (anchor not found): %s" % what)
    print("  patched: %s" % what)
    return new

# ---------- 1. 默认 LAN / DHCP ----------
print("[1] defaults.h")
h = read("trunk/user/shared/src/defaults.h")
h = sub1(h, r'(#define\s+DEF_LAN_ADDR\s+)"[^"]*"', r'\1"192.168.94.254"', "DEF_LAN_ADDR")
h = sub1(h, r'(#define\s+DEF_LAN_DHCP_BEG\s+)"[^"]*"', r'\1"192.168.94.10"', "DEF_LAN_DHCP_BEG")
h = sub1(h, r'(#define\s+DEF_LAN_DHCP_END\s+)"[^"]*"', r'\1"192.168.94.199"', "DEF_LAN_DHCP_END")
write("trunk/user/shared/src/defaults.h", h)

# ---------- 2. dnsmasq 顺序分配 ----------
print("[2] services_ex.c")
c = read("trunk/user/rc/src/services_ex.c")
if "dhcp-sequential-ip" in c:
    print("  already patched, skip")
else:
    pat = re.compile(
        r'([ \t]*)fprintf\(fp, "dhcp-range=set:%s,%s,%s,%s,%d\\n",[ \t]*\r?\n'
        r'[ \t]*DHCPD_RANGE_DEF_TAG, dhcp_start, dhcp_end, netmask, nvram_get_int\("dhcp_lease"\)\);'
    )
    m = pat.search(c)
    if not m:
        raise SystemExit("PATCH FAILED: services_ex.c dhcp-range anchor not found")
    ins = m.group(0) + "\n" + m.group(1) + 'fprintf(fp, "dhcp-sequential-ip\\n");'
    c = c[:m.start()] + ins + c[m.end():]
    if "dhcp-sequential-ip" not in c:
        raise SystemExit("PATCH FAILED: dhcp-sequential-ip not injected")
    print("  patched: dhcp-sequential-ip")
    write("trunk/user/rc/src/services_ex.c", c)

# ---------- 3. state.js 注入「应用」菜单 ----------
print("[3] state.js")
js = read("trunk/user/www/n56u_ribbon_fixed/state.js")
MARK = "/* ---- 应用菜单注入（appmgr / eMMC 程序） ---- */"
if MARK not in js:
    inject = """
%s
(function () {
	var _n = menuL2_title.length;          /* 追加到「高级设置」子菜单末尾 */
	menuL2_title[_n] = "应用";
	menuL2_link[_n] = "Advanced_Apps_Content.asp";
	tabtitle[_n - 1] = new Array("", "应用");
	tablink[_n - 1] = new Array("", "Advanced_Apps_Content.asp");
})();
""" % MARK
    js = js.rstrip() + "\n" + inject
    print("  injected menu block at EOF")
write("trunk/user/www/n56u_ribbon_fixed/state.js", js)

# ---------- 4. 删除插件中心 ----------
print("[4] remove plugin center")
for f in ("Advanced_plugincenter.asp", "Advanced_plugincat.asp", "Advanced_plugincfg.asp"):
    p = path("trunk/user/www/n56u_ribbon_fixed/" + f)
    if os.path.exists(p):
        os.remove(p)
        print("  removed %s" % f)
for f in ("pluginctl",):
    for base in ("trunk/user/scripts/files/usr/bin", "trunk/user/scripts/files/usr/sbin"):
        p = path(os.path.join(base, f))
        if os.path.exists(p):
            os.remove(p)
            print("  removed %s" % os.path.join(base, f))

# www/Makefile 里针对插件中心保留页面的注释块，清掉（只是注释，保持整洁）
mk = read("trunk/user/www/Makefile")
if "plugin center" in mk:
    mk2 = re.sub(r'^[ \t]*#\s*plugin center:.*\n', '', mk, flags=re.M)
    write("trunk/user/www/Makefile", mk2)

# ---------- 5. 安装新文件 ----------
print("[5] install appmgr + page")
dst_bin = path("trunk/user/scripts/files/usr/sbin")
os.makedirs(dst_bin, exist_ok=True)
shutil.copy2(os.path.join(OVL, "appmgr"), os.path.join(dst_bin, "appmgr"))
os.chmod(os.path.join(dst_bin, "appmgr"), 0o755)
print("  installed /usr/sbin/appmgr")

shutil.copy2(os.path.join(OVL, "Advanced_Apps_Content.asp"),
             path("trunk/user/www/n56u_ribbon_fixed/Advanced_Apps_Content.asp"))
print("  installed www/Advanced_Apps_Content.asp")

print("\nALL PATCHES APPLIED OK")
