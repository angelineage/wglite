<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
<meta http-equiv="X-UA-Compatible" content="IE=Edge"/>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8" />
<meta HTTP-EQUIV="Pragma" CONTENT="no-cache"/>
<meta HTTP-EQUIV="Expires" CONTENT="-1"/>
<link rel="shortcut icon" href="images/favicon.png"/>
<link rel="icon" href="images/favicon.png"/>
<title>软件中心 - wglite</title>
<link rel="stylesheet" type="text/css" href="index_style.css"/>
<link rel="stylesheet" type="text/css" href="form_style.css"/>
<link rel="stylesheet" type="text/css" href="css/element.css"/>
<script type="text/javascript" src="/state.js"></script>
<script type="text/javascript" src="/popup.js"></script>
<script type="text/javascript" src="/help.js"></script>
<script type="text/javascript" src="/validator.js"></script>
<script type="text/javascript" src="/js/jquery.js"></script>
<script type="text/javascript" src="/general.js"></script>
<script type="text/javascript" src="/dbconf?p=wglite&v=<% uptime(); %>"></script>
<style type="text/css">
.wg-wrap {
  color: #e6f0f3; font-family: "Segoe UI", Arial, "Microsoft YaHei", sans-serif; font-size: 13px;
  padding: 2px 4px 4px 4px;
}
.wg-tabs { display: flex; align-items: center; gap: 8px; margin: 2px 0 8px 0; }
.wg-tab {
  padding: 6px 20px; border-radius: 6px; font-size: 13px; color: #cbd8dd; cursor: pointer;
  background: rgba(255,255,255,.06); border: 1px solid rgba(255,255,255,.10);
  transition: background .15s, color .15s; user-select: none; text-decoration: none;
}
.wg-tab:hover { background: rgba(255,255,255,.13); color: #fff; }
.wg-tab.active {
  color: #fff; font-weight: 700; border-color: #2a94c2;
  background: linear-gradient(180deg, #5db7de 0%, #2595c9 100%);
  box-shadow: 0 2px 6px rgba(0,0,0,.32), inset 0 1px 0 rgba(255,255,255,.25);
}
.wg-ver { margin-left: auto; color: #8fa3ab; font-size: 11px; letter-spacing: .3px; }
.wg-card {
  background: linear-gradient(180deg, rgba(255,255,255,.06), rgba(255,255,255,.025));
  border: 1px solid rgba(255,255,255,.12); border-radius: 8px;
  padding: 10px 14px; margin-bottom: 8px;
  box-shadow: 0 2px 8px rgba(0,0,0,.18);
}
.wg-hero { display: flex; align-items: center; justify-content: space-between; gap: 16px; padding: 10px 16px; }
.wg-hero-left { display: flex; align-items: center; gap: 12px; }
.wg-hero-label { color: #e4eef2; font-size: 13px; font-weight: 600; }
.wg-hero-right { text-align: right; min-width: 170px; }
.wg-status-cap { color: #9fb3bb; font-size: 11px; }
.wg-status-line { display: flex; align-items: center; justify-content: flex-end; gap: 8px; margin-top: 2px; }
.wg-dot {
  width: 9px; height: 9px; border-radius: 50%; display: inline-block;
  background: #8b9aa1; box-shadow: 0 0 0 3px rgba(255,255,255,.05);
}
.wg-dot.ok { background: #5fd37d; box-shadow: 0 0 8px rgba(95,211,125,.55); }
.wg-dot.error { background: #ff9f43; box-shadow: 0 0 8px rgba(255,159,67,.50); }
.wg-dot.stopped { background: #8b9aa1; }
.wg-state { font-size: 20px; font-weight: 700; letter-spacing: 1px; line-height: 1.1; }
.wg-state.ok { color: #79e393; }
.wg-state.error { color: #ffb45e; }
.wg-state.stopped { color: #aab8be; }
.wg-sub { color: #9fb1b8; font-size: 11px; margin-top: 4px; min-height: 14px; }
.wg-card-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
.wg-card-title { color: #e3eef2; font-size: 13px; font-weight: 600; }
.wg-import { color: #7cc7e8; font-size: 12px; cursor: pointer; text-decoration: none; border-bottom: 1px dashed rgba(124,199,232,.45); }
.wg-import:hover { color: #b3e4fa; border-bottom-color: rgba(179,228,250,.8); }
.wg-conf {
  width: 100%; height: 150px; box-sizing: border-box; padding: 9px 10px; display: block;
  font-family: Consolas, "Lucida Console", "Courier New", monospace; font-size: 12px; line-height: 1.45;
  background: #162228; color: #d9edf5; border: 1px solid #3d5864; border-radius: 6px;
  resize: vertical; outline: none;
}
.wg-conf:focus { border-color: #55b4dc; box-shadow: 0 0 0 2px rgba(85,180,220,.18); }
.wg-form-grid { display: flex; gap: 12px; margin-top: 8px; flex-wrap: wrap; }
.wg-field { flex: 1 1 240px; min-width: 220px; }
.wg-field-label { display: block; color: #c2d4da; font-size: 12px; margin-bottom: 5px; }
.wg-select, .wg-input {
  width: 100%; box-sizing: border-box; height: 30px; padding: 0 8px;
  background: #1c2a30; color: #e6f2f6; border: 1px solid #3d5864; border-radius: 5px;
  font-size: 12px; outline: none;
}
.wg-select:focus, .wg-input:focus { border-color: #55b4dc; box-shadow: 0 0 0 2px rgba(85,180,220,.16); }
.wg-actions { display: flex; justify-content: flex-end; margin-top: 8px; }
.wg-btn-primary {
  padding: 8px 24px; border: 1px solid #1b7ea7; border-radius: 6px; cursor: pointer;
  background: linear-gradient(180deg, #5cc0e7 0%, #2595c8 100%);
  color: #fff; font-size: 13px; font-weight: 700; letter-spacing: 1px;
  box-shadow: 0 2px 7px rgba(0,0,0,.35), inset 0 1px 0 rgba(255,255,255,.25);
  transition: filter .15s, transform .05s;
}
.wg-btn-primary:hover { filter: brightness(1.08); }
.wg-btn-primary:active { transform: translateY(1px); }
.wg-btn-primary:disabled { opacity: .6; cursor: default; filter: none; transform: none; }
.wg-pane { display: none; }
.wg-pane.active { display: block; }
.wg-pre {
  margin: 0; padding: 9px 10px; background: #141f25; color: #cfe3ec;
  border: 1px solid #31464f; border-radius: 6px;
  font-family: Consolas, "Lucida Console", monospace; font-size: 11.5px; line-height: 1.6;
  white-space: pre-wrap; word-break: break-all; overflow: auto; min-height: 70px;
}
#detail_box { max-height: none; }
#apply_log { max-height: none; }
.wg-switch { position: relative; display: inline-block; width: 46px; height: 24px; cursor: pointer; vertical-align: middle; flex: none; }
.wg-switch input { opacity: 0; width: 0; height: 0; position: absolute; }
.wg-slider {
  position: absolute; left: 0; top: 0; right: 0; bottom: 0; border-radius: 24px;
  background: #4b5a61; border: 1px solid #2d383d;
  box-shadow: inset 0 1px 2px rgba(0,0,0,.45); transition: background .2s, border-color .2s;
}
.wg-slider:before {
  content: ""; position: absolute; width: 18px; height: 18px; left: 2px; top: 2px; border-radius: 50%;
  background: #eef4f6; box-shadow: 0 1px 2px rgba(0,0,0,.45); transition: transform .2s;
}
.wg-switch input:checked + .wg-slider { background: linear-gradient(180deg, #56c2e8 0%, #2397ca 100%); border-color: #2385b0; }
.wg-switch input:checked + .wg-slider:before { transform: translateX(22px); }
.wg-switch input:focus + .wg-slider { box-shadow: 0 0 0 2px rgba(85,180,220,.35); }
.wg-tip { border-bottom: 1px dotted rgba(214,232,238,.45); cursor: help; }
.wg-tip:hover { border-bottom-color: rgba(214,232,238,.85); }
.wg-q {
  display: inline-block; width: 13px; height: 13px; line-height: 13px; text-align: center;
  border-radius: 50%; background: rgba(255,255,255,.13); color: #b9d4de;
  font-size: 10px; font-style: normal; margin-left: 3px; vertical-align: 1px;
}
#wg_tip {
  position: fixed; z-index: 99999; display: none; max-width: 360px; padding: 9px 11px;
  border-radius: 6px; background: #1b252b; color: #dce9ee; border: 1px solid #3e5560;
  box-shadow: 0 6px 18px rgba(0,0,0,.5); font-size: 12px; line-height: 1.65;
  font-family: "Segoe UI", Arial, "Microsoft YaHei", sans-serif; pointer-events: none;
}
</style>
<script type="text/javascript">
var wg_busy = false;
var wg_detail_busy = false;
var wg_status_timer = null;
var wg_saved = { conf: "", dns_mode: "", lan6: "" };
var wg_saved_ready = false;

function E(id) { return document.getElementById(id); }

function currentValues() {
  return {
    conf: E("wglite_conf_text") ? E("wglite_conf_text").value : "",
    dns_mode: E("wglite_dns_mode") ? E("wglite_dns_mode").value : "",
    lan6: String(E("wglite_lan6") ? E("wglite_lan6").value : "").replace(/\s/g, "")
  };
}

function isDirty() {
  if (!wg_saved_ready) return false;
  var c = currentValues();
  return c.conf !== wg_saved.conf || c.dns_mode !== wg_saved.dns_mode || c.lan6 !== wg_saved.lan6;
}

function refreshSaveBtn() {
  var btn = E("btn_save");
  if (!btn) return;
  var dirty = isDirty();
  if (wg_busy) { btn.disabled = true; return; }
  btn.disabled = !dirty;
}

function menu_hook() {
  tabtitle[tabtitle.length - 1] = new Array("", "wglite");
  tablink[tablink.length - 1] = new Array("", "Module_wglite.asp");
}

function b64encUtf8(s) {
  return btoa(unescape(encodeURIComponent(String(s))));
}
function b64decUtf8(s) {
  try { return decodeURIComponent(escape(atob(s))); }
  catch (e) { try { return atob(s); } catch (e2) { return ""; } }
}

function nowHM() {
  var d = new Date();
  function p(n) { return n < 10 ? "0" + n : "" + n; }
  return p(d.getHours()) + ":" + p(d.getMinutes());
}

function setClass(el, base, cls) {
  if (el) el.className = base + (cls ? " " + cls : "");
}

function syncConfig() {
  var d = window.db_wglite || {};
  var ta = E("wglite_conf_text");
  if (ta) {
    var b = d["wglite_basic_conf"] || "";
    ta.value = b ? b64decUtf8(b) : "";
  }
  if (E("wglite_enable_chk")) E("wglite_enable_chk").checked = (d["wglite_basic_enable"] == "1");
  var dm = d["wglite_basic_dns_mode"] || "conf";
  if (E("wglite_dns_mode")) E("wglite_dns_mode").value = (dm === "keep") ? "keep" : "conf";
  if (E("wglite_lan6")) E("wglite_lan6").value = d["wglite_basic_lan6"] || "";
  if (E("wg_ver")) E("wg_ver").textContent = "v" + (d["wglite_basic_version_local"] || "0.1.0");
  // Snapshot current saved values so we can detect unsaved changes.
  wg_saved.conf = E("wglite_conf_text") ? E("wglite_conf_text").value : "";
  wg_saved.dns_mode = E("wglite_dns_mode") ? E("wglite_dns_mode").value : "";
  wg_saved.lan6 = String(E("wglite_lan6") ? E("wglite_lan6").value : "").replace(/\s/g, "");
  wg_saved_ready = true;
  refreshSaveBtn();
  renderStatus();
}

function renderStatus() {
  var d = window.db_wglite || {};
  var enabled = (d["wglite_basic_enable"] == "1");
  var st = String(d["wglite_status_state"] || "").toLowerCase();
  var ms = d["wglite_status_ms"] || "";
  var t = String(d["wglite_status_time"] || "");
  var detail = d["wglite_status_detail"] || "";
  if (st !== "ok" && st !== "error" && st !== "stopped") {
    st = enabled ? "error" : "stopped";
    if (enabled) detail = detail || "等待首次检测";
  }
  var hm = t.length >= 16 ? t.substr(11, 5) : t;
  var text = "停止", cls = "stopped", sub = "未启用";
  if (st === "ok") {
    text = "正常"; cls = "ok";
    sub = (ms ? ("延迟 " + ms + " ms") : "探测正常") + (hm ? (" · " + hm + " 检测") : "");
  } else if (st === "error") {
    text = "异常"; cls = "error";
    sub = (detail || "探测失败") + (hm ? (" · " + hm) : "");
  } else {
    text = "停止"; cls = "stopped";
    sub = "未启用";
  }
  var dot = E("wg_state_dot");
  if (dot) setClass(dot, "wg-dot", cls);
  var stEl = E("wg_state_text");
  if (stEl) { stEl.textContent = text; setClass(stEl, "wg-state", cls); }
  if (E("wg_state_sub")) E("wg_state_sub").textContent = sub;
}

function pullStatus(cb) {
  $.ajax({
    url: "/dbconf?p=wglite&v=" + new Date().getTime(),
    dataType: "script",
    cache: false,
    success: function() {
      renderStatus();
      if (cb) cb();
    },
    error: function() { if (cb) cb(); }
  });
}

function switchTab(name) {
  var isLog = (name === "log");
  setClass(E("tab_settings"), "wg-tab", isLog ? "" : "active");
  setClass(E("tab_log"), "wg-tab", isLog ? "active" : "");
  setClass(E("pane_settings"), "wg-pane", isLog ? "" : "active");
  setClass(E("pane_log"), "wg-pane", isLog ? "active" : "");
  if (isLog) loadDetail();
  return false;
}

function loadDetail() {
  if (wg_busy || wg_detail_busy) return;
  wg_detail_busy = true;
  var el = E("detail_box");
  if (el && (!el.textContent || el.textContent.indexOf("正在") === 0 || el.textContent.indexOf("等待") >= 0 || el.textContent.indexOf("切换到") >= 0)) {
    el.textContent = "正在读取运行详情...";
  }
  postCommand(
    { SystemCmd: "wglite_page_status.sh" },
    "detail_box",
    function() {
      wg_detail_busy = false;
      if (E("detail_updated")) E("detail_updated").textContent = "更新于 " + nowHM();
    },
    function() { wg_detail_busy = false; }
  );
}

function pollCmdRet(targetId, onDone) {
  var tries = 0;
  function tick() {
    tries++;
    if (tries > 500) {
      wg_busy = false;
      if (targetId === "detail_box") wg_detail_busy = false;
      setBusy(false);
      return;
    }
    $.ajax({
      url: "/cmdRet_check.htm?t=" + new Date().getTime(),
      dataType: "html",
      cache: false,
      success: function(resp) {
        var text = String(resp || "");
        var done = (text.indexOf("XU6J03M6") !== -1);
        var clean = text.replace(/XU6J03M6/g, "");
        var el = E(targetId);
        if (el) {
          el.textContent = clean;
          el.scrollTop = (targetId === "detail_box") ? 0 : el.scrollHeight;
        }
        if (done) {
          if (onDone) setTimeout(onDone, 300);
          return;
        }
        setTimeout(tick, 300);
      },
      error: function() { setTimeout(tick, 500); }
    });
  }
  setTimeout(tick, 450);
}

function postCommand(payload, targetId, onDone, onError) {
  payload.current_page = "Module_wglite.asp";
  payload.next_page = "Module_wglite.asp";
  payload.action_mode = " Refresh ";
  $.ajax({
    type: "POST",
    url: "/applydb.cgi?p=wglite",
    contentType: "application/x-www-form-urlencoded",
    dataType: "text",
    data: $.param(payload),
    success: function() { pollCmdRet(targetId, onDone); },
    error: function() {
      var el = E(targetId);
      if (el) el.textContent = "请求 applydb.cgi 失败，请刷新页面重试。";
      if (onError) onError();
    }
  });
}

function setBusy(b, label) {
  var btn = E("btn_save");
  if (!btn) return;
  btn.disabled = !!b;
  btn.textContent = b ? (label || "正在应用...") : "保存并应用";
  if (!b) refreshSaveBtn();
}

function importConfFile(input) {
  var f = (input.files && input.files[0]) ? input.files[0] : null;
  if (!f) return;
  var r = new FileReader();
  r.onload = function() {
    var txt = String(r.result || "");
    E("wglite_conf_text").value = txt.replace(/\r\n/g, "\n");
    input.value = "";
  };
  r.readAsText(f);
}

function saveAndApply() {
  if (wg_busy) return false;
  if (wg_detail_busy) { setTimeout(saveAndApply, 250); return false; }
  var enable = E("wglite_enable_chk").checked ? "1" : "0";
  var txt = E("wglite_conf_text").value || "";
  var hasConf = (txt.replace(/\s/g, "") !== "");
  if (enable === "1" && !hasConf) {
    alert("请先粘贴或导入 WireGuard 配置文件（.conf）。");
    return false;
  }
  var lan6 = String(E("wglite_lan6").value || "").replace(/\s/g, "");
  if (lan6 !== "" && !/^[0-9a-fA-F:]+\/64$/.test(lan6)) {
    alert("LAN IPv6 前缀请填写 /64 形式（例如 2a11:6c7:330a:7601::/64）；留空表示不接管 LAN IPv6。");
    return false;
  }
  wg_busy = true;
  setBusy(true);
  var log = E("apply_log");
  if (log) log.textContent = "正在保存并应用，请稍候...";
  switchTab("log");
  var payload = {
    SystemCmd: "wglite_config.sh",
    wglite_basic_enable: enable,
    wglite_basic_dns_mode: E("wglite_dns_mode").value,
    wglite_basic_lan6: lan6
  };
  if (hasConf) payload.wglite_basic_conf = b64encUtf8(txt);
  postCommand(payload, "apply_log", function() {
    wg_busy = false;
    setBusy(false);
    // Persist the just-saved values as the new clean snapshot.
    wg_saved.conf = E("wglite_conf_text") ? E("wglite_conf_text").value : "";
    wg_saved.dns_mode = E("wglite_dns_mode") ? E("wglite_dns_mode").value : "";
    wg_saved.lan6 = String(E("wglite_lan6") ? E("wglite_lan6").value : "").replace(/\s/g, "");
    wg_saved_ready = true;
    refreshSaveBtn();
    pullStatus(function() { renderStatus(); });
    setTimeout(loadDetail, 350);
  }, function() {
    wg_busy = false;
    setBusy(false);
    refreshSaveBtn();
  });
  return false;
}

function toggleEnable(chk) {
  if (wg_busy) { chk.checked = !chk.checked; return false; }
  if (wg_detail_busy) { chk.checked = !chk.checked; setTimeout(function() { toggleEnable(chk); }, 250); return false; }
  var enable = chk.checked ? "1" : "0";
  // If there are unsaved config edits, the switch acts on the saved config.
  // Confirm before toggling so the user isn't surprised.
  if (isDirty()) {
    if (!confirm("检测到配置有未保存的改动。\n\n点「确定」= 先保存配置，再" + (enable === "1" ? "启动" : "停止") + "。\n点「取消」= 放弃本次开关操作（不保存、不执行）。")) {
      // User cancelled entirely — revert the switch.
      chk.checked = !chk.checked;
      return false;
    }
    // User chose "确定" → save first, then the switch state is applied.
    chk.checked = (enable === "1");
    return saveAndApply();
  }
  wg_busy = true;
  setBusy(true, enable === "1" ? "正在启动..." : "正在停止...");
  switchTab("log");
  var log = E("apply_log");
  if (log) log.textContent = "正在" + (enable === "1" ? "启动" : "停止") + " wglite...";
  // Only flip dbus enable; the start/stop subcommand drives the engine using
  // the already-saved config. Config fields are NOT re-submitted here.
  var payload = {
    SystemCmd: "wglite_config.sh",
    wglite_basic_enable: enable
  };
  postCommand(payload, "apply_log", function() {
    wg_busy = false;
    setBusy(false);
    pullStatus(function() { renderStatus(); });
    setTimeout(loadDetail, 350);
  }, function() {
    wg_busy = false;
    setBusy(false);
    // On error, resync the switch to actual state.
    pullStatus(function() { renderStatus(); });
  });
  return false;
}

function reload_Soft_Center() {
  location.href = "/Main_Soft_center.asp";
}

function closestTip(node) {
  while (node && node !== document) {
    if (node.className && String(node.className).indexOf("wg-tip") !== -1) return node;
    node = node.parentNode;
  }
  return null;
}

function moveTip(ev) {
  var tip = E("wg_tip");
  if (!tip) return;
  var w = tip.offsetWidth, h = tip.offsetHeight;
  var x = ev.clientX + 14, y = ev.clientY + 18;
  if (x + w > window.innerWidth - 10) x = window.innerWidth - w - 10;
  if (x < 8) x = 8;
  if (y + h > window.innerHeight - 10) y = ev.clientY - h - 12;
  if (y < 8) y = 8;
  tip.style.left = x + "px";
  tip.style.top = y + "px";
}

function initTips() {
  var tip = E("wg_tip");
  var active = null;
  if (!tip) return;
  document.addEventListener("mouseover", function(ev) {
    var t = closestTip(ev.target);
    if (!t) return;
    active = t;
    tip.textContent = t.getAttribute("data-tip") || "";
    tip.style.display = "block";
    moveTip(ev);
  }, false);
  document.addEventListener("mousemove", function(ev) {
    if (active) moveTip(ev);
  }, false);
  document.addEventListener("mouseout", function(ev) {
    if (!active) return;
    var to = ev.relatedTarget;
    if (to && active.contains && active.contains(to)) return;
    active = null;
    tip.style.display = "none";
  }, false);
}

function init() {
  try { show_menu(menu_hook); } catch (e) {}
  initTips();
  syncConfig();
  // Drive the save button grey state from config edits.
  ["wglite_conf_text", "wglite_dns_mode", "wglite_lan6"].forEach(function(id) {
    var el = E(id);
    if (!el) return;
    el.addEventListener("input", refreshSaveBtn, false);
    el.addEventListener("change", refreshSaveBtn, false);
  });
  pullStatus(function() { renderStatus(); });
  if (wg_status_timer) clearInterval(wg_status_timer);
  wg_status_timer = setInterval(function() {
    if (!wg_busy) pullStatus();
  }, 15000);
}
</script>
</head>
<body onload="init();">
<div id="TopBanner"></div>
<div id="Loading" class="popup_bg"></div>
<span id="selected_lang" style="display:none;"></span>
<iframe name="hidden_frame" id="hidden_frame" src="" width="0" height="0" frameborder="0"></iframe>

<form method="POST" name="form" action="/applydb.cgi?p=wglite" target="hidden_frame" onsubmit="return false;">
<input type="hidden" name="current_page" value="Module_wglite.asp"/>
<input type="hidden" name="next_page" value="Module_wglite.asp"/>
<input type="hidden" name="action_mode" value=" Refresh "/>
<input type="hidden" name="SystemCmd" value="wglite_config.sh"/>

<table class="content" align="center" cellpadding="0" cellspacing="0">
  <tr>
    <td width="17">&nbsp;</td>
    <td valign="top" width="202">
      <div id="mainMenu"></div>
      <div id="subMenu"></div>
    </td>
    <td valign="top">
      <div id="tabMenu" class="submenuBlock"></div>
      <table width="98%" border="0" align="left" cellpadding="0" cellspacing="0">
        <tr>
          <td align="left" valign="top">
            <table width="760px" border="0" cellpadding="5" cellspacing="0" bordercolor="#6b8fa3" class="FormTitle" id="FormTitle">
              <tr>
                <td bgcolor="#4D595D" colspan="3" valign="top">
                  <div style="float:left;" class="formfonttitle">梅林固件 - wglite</div>
                  <div style="float:right; width:15px; height:25px;margin-top:10px">
                    <img id="return_btn" onclick="reload_Soft_Center();" align="right" style="cursor:pointer;position:absolute;margin-left:-30px;margin-top:-25px;" title="返回软件中心" src="/images/backprev.png" onMouseOver="this.src='/images/backprevclick.png'" onMouseOut="this.src='/images/backprev.png'">
                  </div>
                  <div style="margin-left:5px;margin-top:6px;margin-bottom:6px">
                    <img src="/images/New_ui/export/line_export.png">
                  </div>

                  <div class="wg-wrap">
                    <div class="wg-tabs">
                      <a id="tab_settings" class="wg-tab active" href="javascript:void(0);" onclick="return switchTab('settings');">设置</a>
                      <a id="tab_log" class="wg-tab" href="javascript:void(0);" onclick="return switchTab('log');">日志</a>
                      <span id="wg_ver" class="wg-ver">v0.1.0</span>
                    </div>

                    <div id="pane_settings" class="wg-pane active">
                      <div class="wg-card wg-hero">
                        <div class="wg-hero-left">
                          <span class="wg-tip wg-hero-label" data-tip="拨动即立即启动或停止（按已保存的配置），无需再点「保存并应用」；状态会在路由器开机时据此自动恢复。与 XrayLite 互斥，请先在 XrayLite 页面关闭它。">启用 wglite<i class="wg-q">?</i></span>
                          <label class="wg-switch" title="">
                            <input type="checkbox" id="wglite_enable_chk" onchange="toggleEnable(this);"/>
                            <span class="wg-slider"></span>
                          </label>
                        </div>
                        <div class="wg-hero-right">
                          <span class="wg-tip wg-status-cap" data-tip="每分钟通过隧道 Ping 一次并记录延迟(ms)：探测成功显示「正常」；进程异常或探测超时显示「异常」；未启用显示「停止」。详细状态见「日志」页。">运行状态<i class="wg-q">?</i></span>
                          <div class="wg-status-line">
                            <span id="wg_state_dot" class="wg-dot stopped"></span>
                            <span id="wg_state_text" class="wg-state stopped">停止</span>
                          </div>
                          <div id="wg_state_sub" class="wg-sub">未启用</div>
                        </div>
                      </div>

                      <div class="wg-card">
                        <div class="wg-card-head">
                          <span class="wg-card-title">WireGuard 配置</span>
                          <a class="wg-import" href="javascript:void(0);" onclick="E('wglite_conf_file').click();return false;">导入 .conf 文件</a>
                          <input type="file" id="wglite_conf_file" accept=".conf,.txt" style="display:none;" onchange="importConfFile(this);"/>
                        </div>
                        <textarea id="wglite_conf_text" class="wg-conf" spellcheck="false" autocomplete="off" autocorrect="off" autocapitalize="off" placeholder="[Interface]&#10;PrivateKey = ...&#10;Address = 10.8.0.2/32, fd00:8::2/128&#10;DNS = 1.1.1.1, 2606:4700:4700::1111&#10;MTU = 1420&#10;&#10;[Peer]&#10;PublicKey = ...&#10;PresharedKey = ...&#10;Endpoint = vpn.example.com:51820&#10;AllowedIPs = 0.0.0.0/0, ::/0&#10;PersistentKeepalive = 25"></textarea>
                        <div class="wg-form-grid">
                          <div class="wg-field">
                            <label class="wg-field-label"><span class="wg-tip" data-tip="使用配置中的 DNS：把 .conf 里的 DNS 设为 dnsmasq 上游，DNS 查询经隧道发出（配置的 DNS 地址必须包含在 AllowedIPs 内，否则会被跳过）。保持路由器当前 DNS：不修改路由器 DNS 设置。">DNS 模式<i class="wg-q">?</i></span></label>
                            <select id="wglite_dns_mode" class="wg-select">
                              <option value="conf">使用配置中的 DNS</option>
                              <option value="keep">保持路由器当前 DNS</option>
                            </select>
                          </div>
                          <div class="wg-field">
                            <label class="wg-field-label"><span class="wg-tip" data-tip="填写一个 /64 前缀：路由器会给局域网设备广播该前缀并让设备经隧道出口，同时自动把其它 IPv6 前缀（旧运营商前缀、隧道自身 /64 等）标记为弃用。推荐填服务端路由给你的 /56 里切出的一个 /64（如 2a11:6c7:330a:7601::/64），地址与隧道分离、设备拿真实公网地址；也可直接填隧道 Address 所在的 /64。留空则仅路由器自己走隧道。内核 2.6.36 无 IPv6 NAT，IPv4 是否走隧道取决于 AllowedIPs 是否包含 IPv4。">LAN IPv6 前缀（可选）<i class="wg-q">?</i></span></label>
                            <input type="text" id="wglite_lan6" class="wg-input" placeholder="例如 2a11:6c7:330a:7601::/64（留空=设备不走隧道）" maxlength="64" autocorrect="off" autocapitalize="off"/>
                          </div>
                        </div>
                      </div>

                      <div class="wg-actions">
                        <button id="btn_save" type="button" class="wg-btn-primary" onclick="return saveAndApply();">保存并应用</button>
                      </div>
                    </div>

                    <div id="pane_log" class="wg-pane">
                      <div class="wg-card">
                        <div class="wg-card-head">
                          <span class="wg-card-title">运行详情</span>
                          <span id="detail_updated" class="wg-sub"></span>
                        </div>
                        <pre id="detail_box" class="wg-pre">切换到日志页将自动加载...</pre>
                      </div>
                      <div class="wg-card">
                        <div class="wg-card-head">
                          <span class="wg-card-title">操作日志</span>
                        </div>
                        <pre id="apply_log" class="wg-pre">就绪。</pre>
                      </div>
                    </div>
                  </div>

                  <div style="margin-left:5px;margin-top:6px;margin-bottom:6px">
                    <img src="/images/New_ui/export/line_export.png">
                  </div>
                </td>
              </tr>
            </table>
          </td>
        </tr>
      </table>
    </td>
  </tr>
</table>
</form>
<div id="wg_tip"></div>
<div id="footer"></div>
</body>
</html>
