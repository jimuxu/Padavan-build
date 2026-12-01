<!DOCTYPE html>
<html>
<head>
<title><#Web_Title#> - 应用</title>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8">
<meta http-equiv="Pragma" content="no-cache">
<meta http-equiv="Expires" content="-1">
<link rel="shortcut icon" href="images/favicon.ico">
<link rel="icon" href="images/favicon.png">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/bootstrap.min.css">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/main.css">
<script type="text/javascript" src="/jquery.js"></script>
<script type="text/javascript" src="/state.js"></script>
<script type="text/javascript" src="/general.js"></script>
<script type="text/javascript" src="/popup.js"></script>
<script>
<% login_state_hook(); %>

/* 应用：按需下载安装到 eMMC（/mnt/emmc/APP），不占 flash。
 * 命令统一走 /apply.cgi 的 SystemCmd 分支，输出由 nvram_dump 回填到隐藏 textarea。 */

var APPS = [
    { id: "verysync", name: "微力同步", ver: "2.33.2", port: 8886, desc: "文件同步，管理页 http://路由器IP:8886" },
    { id: "lucky",    name: "Lucky",    ver: "2.18.6", port: 16601, desc: "反向代理 / DDNS / WebDAV，管理页 http://路由器IP:16601" },
    { id: "easytier", name: "EasyTier", ver: "2.6.4",  port: 0,     desc: "异地组网，需先填配置 easytier.conf" }
];

var status = {};   /* id -> {installed, running, ver, enabled, pid} */
var mountInfo = "";

function trim(s){ return (s || "").replace(/^\s+|\s+$/g, ""); }

function parseStatus(txt){
    var lines = (txt || "").split("\n");
    status = {};
    mountInfo = "";
    for (var i = 0; i < lines.length; i++){
        var L = trim(lines[i]);
        if (!L) continue;
        var p = L.split("|");
        if (p[0] === "MOUNT"){
            mountInfo = (p[2] === "ok") ? ("已挂载 " + p[1] + "，剩余 " + p[3]) : ("未挂载 " + p[1]);
        } else if (p[0] === "APP" && p.length >= 7){
            status[p[1]] = { installed: (p[2] === "installed"), running: (p[3] === "running"),
                             ver: p[4], enabled: (p[5] === "enabled"), pid: p[6] };
        }
    }
}

function postCmd(cmd, reload){
    var body = 'action_mode=' + encodeURIComponent(' SystemCmd ')
             + '&SystemCmd=' + encodeURIComponent(cmd)
             + '&sid_list=' + encodeURIComponent('General.')
             + '&current_page=' + encodeURIComponent('/Advanced_Apps_Content.asp')
             + '&next_page=' + encodeURIComponent('/Advanced_Apps_Content.asp');
    var x = new XMLHttpRequest();
    x.open('POST', '/apply.cgi', true);
    x.setRequestHeader('Content-Type', 'application/x-www-form-urlencoded');
    x.onreadystatechange = function(){
        if (x.readyState !== 4) return;
        location.href = '/Advanced_Apps_Content.asp?' + (new Date()).getTime();
    };
    x.send(body);
}

function act(cmd, tip){
    if (tip && !confirm(tip)) return;
    document.getElementById('busy').innerHTML = '正在执行，请稍候…';
    document.getElementById('busy').style.display = 'block';
    postCmd(cmd + '; /usr/sbin/appmgr status');
}

function install(id){ act('/usr/sbin/appmgr install ' + id, '将从网络下载安装到 eMMC，确认继续？'); }
function startApp(id){ act('/usr/sbin/appmgr start ' + id); }
function stopApp(id){ act('/usr/sbin/appmgr stop ' + id); }
function removeApp(id){ act('/usr/sbin/appmgr remove ' + id, '确定卸载？程序文件会被删除。'); }

function setAutostart(){
    if (!confirm('写入开机自启并保存到 flash？')) return;
    act("grep -q 'appmgr boot' /etc/storage/started_script.sh || echo '( sleep 20; /usr/sbin/appmgr boot ) >/dev/null 2>&1 &' >> /etc/storage/started_script.sh; /sbin/mtd_storage.sh save >/dev/null 2>&1; echo AUTOSTART_OK");
}

function refresh(){ act('/usr/sbin/appmgr status'); }

function badge(text, cls){
    return '<span class="label ' + cls + '">' + text + '</span>';
}

function render(){
    var h = '<div class="alert">' + (mountInfo || '正在读取存储状态…') + '</div>';
    h += '<table class="table table-bordered table-condensed"><thead><tr>'
       + '<th style="width:110px">程序</th><th style="width:70px">版本</th>'
       + '<th style="width:80px">状态</th><th>说明</th><th style="width:230px">操作</th>'
       + '</tr></thead><tbody>';
    for (var i = 0; i < APPS.length; i++){
        var a = APPS[i], s = status[a.id] || { installed: false, running: false };
        var st = s.installed ? (s.running ? badge('运行中', 'label-success') : badge('已停止', 'label-warning'))
                             : badge('未安装', '');
        var ops = '';
        if (!s.installed){
            ops = '<button class="btn btn-primary btn-small" onclick="install(\'' + a.id + '\')">下载安装</button>';
        } else {
            if (s.running) ops += '<button class="btn btn-small" onclick="stopApp(\'' + a.id + '\')">停止</button> ';
            else           ops += '<button class="btn btn-success btn-small" onclick="startApp(\'' + a.id + '\')">启动</button> ';
            ops += '<button class="btn btn-danger btn-small" onclick="removeApp(\'' + a.id + '\')">卸载</button>';
        }
        h += '<tr><td><b>' + a.name + '</b></td><td>' + a.ver + '</td><td>' + st + '</td>'
           + '<td>' + a.desc + '</td><td>' + ops + '</td></tr>';
    }
    h += '</tbody></table>';
    h += '<div class="alert alert-info" style="margin-top:12px">'
       + '程序安装在 <code>/mnt/emmc/APP/&lt;程序&gt;/</code>，不占 flash。'
       + '下载源：先查 TXT 记录 <code>download.11223345.xyz</code> 得到根地址，失败再走 GitHub 加速镜像。'
       + '</div>';
    h += '<div style="margin:10px 0"><button class="btn btn-small" onclick="refresh()">刷新状态</button> '
       + '<button class="btn btn-small" onclick="setAutostart()">写入开机自启</button></div>';
    document.getElementById('applist').innerHTML = h;
}

function initial(){
    try { show_menu(5, 20, 0); } catch(e) {}
    try { show_banner(1); } catch(e) {}
    try { show_footer(); } catch(e) {}
    var box = document.getElementById('syscmd_log');
    var txt = box ? box.value : '';
    if (!txt || trim(txt).length === 0){
        postCmd('/usr/sbin/appmgr status');
        return;
    }
    parseStatus(txt);
    render();
}
</script>
</head>
<body onload="initial();" onUnLoad="return unload_body();">
<textarea id="syscmd_log" style="display:none" readonly><% nvram_dump("syscmd.log","syscmd.sh"); %></textarea>
<div class="wrapper">
  <div class="container-fluid" style="padding-right:0px">
    <div class="row-fluid"><div class="span3"><center><div id="logo"></div></center></div><div class="span9"><div id="TopBanner"></div></div></div>
  </div>
  <div id="Loading" class="popup_bg"></div>
  <iframe name="hidden_frame" id="hidden_frame" src="" width="0" height="0" frameborder="0"></iframe>
  <div class="container-fluid">
    <div class="row-fluid">
      <div class="span3"><div id="mainMenu"></div><div id="subMenu"></div></div>
      <div class="span9">
        <div id="tabMenu"></div>
        <div class="box" style="padding:14px 16px">
          <h4 style="margin-top:0">应用（eMMC 按需安装）</h4>
          <div id="busy" style="display:none" class="alert alert-warning"></div>
          <div id="applist"></div>
        </div>
      </div>
    </div>
    <div id="footer"></div>
  </div>
</div>
</body>
</html>
