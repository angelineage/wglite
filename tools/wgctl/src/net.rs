use crate::conf::{Cidr, InterfaceConf};
use crate::uapi;
use std::collections::BTreeMap;
use std::fs;
use std::net::{IpAddr, Ipv6Addr, SocketAddr};
use std::path::Path;
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};

pub const DEFAULT_TABLE: u32 = 320;
pub const WAN_TABLE: u32 = 319;
pub const RULE_PREF: u32 = 3100;
pub const WAN_RULE_PREF: u32 = 3110;
pub const V6_MAIN_PREF: u32 = 3000;

fn ip_bin() -> &'static str {
    if Path::new("/usr/sbin/ip").exists() {
        "/usr/sbin/ip"
    } else {
        "ip"
    }
}

fn iptables_bin(v6: bool) -> &'static str {
    if v6 {
        if Path::new("/usr/sbin/ip6tables").exists() {
            "/usr/sbin/ip6tables"
        } else {
            "ip6tables"
        }
    } else if Path::new("/usr/sbin/iptables").exists() {
        "/usr/sbin/iptables"
    } else {
        "iptables"
    }
}

fn exec(program: &str, args: &[String]) -> Result<String, String> {
    let out = Command::new(program)
        .args(args)
        .output()
        .map_err(|e| format!("执行 {} 失败: {}", program, e))?;
    let stdout = String::from_utf8_lossy(&out.stdout).trim().to_string();
    let stderr = String::from_utf8_lossy(&out.stderr).trim().to_string();
    if out.status.success() {
        Ok(if stdout.is_empty() { stderr } else { stdout })
    } else {
        let msg = if stderr.is_empty() { stdout } else { stderr };
        Err(format!("{} {}: {}", program, args.join(" "), msg))
    }
}

fn ip(family6: bool, args: &[&str]) -> Result<String, String> {
    let mut v: Vec<String> = Vec::new();
    if family6 {
        v.push("-6".to_string());
    }
    for a in args {
        v.push((*a).to_string());
    }
    exec(ip_bin(), &v)
}

fn ip_allow_exists(family6: bool, args: &[&str]) -> Result<String, String> {
    match ip(family6, args) {
        Ok(s) => Ok(s),
        Err(e) => {
            let el = e.to_ascii_lowercase();
            if el.contains("file exists") || el.contains("address already") || el.contains("exists") {
                Ok(String::new())
            } else {
                Err(e)
            }
        }
    }
}

fn write_sysctl(path: &str, val: &str) -> Result<(), String> {
    fs::write(path, val).map_err(|e| format!("写入 {} 失败: {}", path, e))?;
    Ok(())
}

fn enable_ipv6(iface: &str, br0: &str) -> Result<(), String> {
    let paths = [
        "/proc/sys/net/ipv6/conf/all/disable_ipv6".to_string(),
        format!("/proc/sys/net/ipv6/conf/{}/disable_ipv6", iface),
        format!("/proc/sys/net/ipv6/conf/{}/disable_ipv6", br0),
    ];
    for p in paths {
        if Path::new(&p).exists() {
            write_sysctl(&p, "0")?;
        }
    }
    Ok(())
}

fn ensure_forwarding(ipv6: bool) -> Result<(), String> {
    if Path::new("/proc/sys/net/ipv4/ip_forward").exists() {
        write_sysctl("/proc/sys/net/ipv4/ip_forward", "1")?;
    }
    if ipv6 && Path::new("/proc/sys/net/ipv6/conf/all/forwarding").exists() {
        write_sysctl("/proc/sys/net/ipv6/conf/all/forwarding", "1")?;
    }
    Ok(())
}

/// Delete all copies of an iptables rule with our comment, then (optionally) insert at top.
fn ipt_rule(
    v6: bool,
    table: Option<&str>,
    chain: &str,
    rule: &[&str],
    add: bool,
) -> Result<(), String> {
    let prog = iptables_bin(v6);
    let mut base: Vec<String> = Vec::new();
    if let Some(t) = table {
        base.push("-t".into());
        base.push(t.into());
    }
    // delete existing copies (at most 10)
    for _ in 0..10 {
        let mut check = base.clone();
        check.push("-C".into());
        check.push(chain.into());
        for r in rule {
            check.push((*r).to_string());
        }
        if exec(prog, &check).is_err() {
            break;
        }
        let mut del = base.clone();
        del.push("-D".into());
        del.push(chain.into());
        for r in rule {
            del.push((*r).to_string());
        }
        let _ = exec(prog, &del);
    }
    if add {
        let mut ins = base.clone();
        ins.push("-I".into());
        ins.push(chain.into());
        for r in rule {
            ins.push((*r).to_string());
        }
        exec(prog, &ins)?;
    }
    Ok(())
}

fn rule_specs(iface: &str, br0: &str, lan4: Option<&Cidr>, lan6: Option<&Cidr>) -> Vec<(bool, Option<&'static str>, &'static str, Vec<String>)> {
    let mut out: Vec<(bool, Option<&'static str>, &'static str, Vec<String>)> = Vec::new();
    let s = |x: &str| x.to_string();
    // IPv4
    out.push((
        false,
        None,
        "INPUT",
        vec![s("-i"), s(iface), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("ACCEPT")],
    ));
    if lan4.is_some() {
        out.push((
            false,
            None,
            "FORWARD",
            vec![
                s("-i"), s(br0), s("-o"), s(iface), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("ACCEPT"),
            ],
        ));
        out.push((
            false,
            None,
            "FORWARD",
            vec![
                s("-i"), s(iface), s("-o"), s(br0), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("ACCEPT"),
            ],
        ));
        out.push((
            false,
            Some("nat"),
            "POSTROUTING",
            vec![
                s("-s"), lan4.unwrap().network(), s("-o"), s(iface), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("MASQUERADE"),
            ],
        ));
    }
    // IPv4 MSS clamp (helpers / protection)
    out.push((
        false,
        Some("mangle"),
        "FORWARD",
        vec![
            s("-o"), s(iface), s("-p"), s("tcp"), s("--tcp-flags"), s("SYN,RST"), s("SYN"), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("TCPMSS"), s("--clamp-mss-to-pmtu"),
        ],
    ));
    out.push((
        false,
        Some("mangle"),
        "FORWARD",
        vec![
            s("-i"), s(iface), s("-p"), s("tcp"), s("--tcp-flags"), s("SYN,RST"), s("SYN"), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("TCPMSS"), s("--clamp-mss-to-pmtu"),
        ],
    ));
    // IPv6 (only when LAN IPv6 routing is configured)
    if lan6.is_some() {
        out.push((
            true,
            None,
            "INPUT",
            vec![s("-i"), s(iface), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("ACCEPT")],
        ));
        out.push((
            true,
            None,
            "FORWARD",
            vec![
                s("-i"), s(br0), s("-o"), s(iface), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("ACCEPT"),
            ],
        ));
        out.push((
            true,
            None,
            "FORWARD",
            vec![
                s("-i"), s(iface), s("-o"), s(br0), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("ACCEPT"),
            ],
        ));
        out.push((
            true,
            Some("mangle"),
            "FORWARD",
            vec![
                s("-o"), s(iface), s("-p"), s("tcp"), s("--tcp-flags"), s("SYN,RST"), s("SYN"), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("TCPMSS"), s("--clamp-mss-to-pmtu"),
            ],
        ));
        out.push((
            true,
            Some("mangle"),
            "FORWARD",
            vec![
                s("-i"), s(iface), s("-p"), s("tcp"), s("--tcp-flags"), s("SYN,RST"), s("SYN"), s("-m"), s("comment"), s("--comment"), s("wglite"), s("-j"), s("TCPMSS"), s("--clamp-mss-to-pmtu"),
            ],
        ));
    }
    out
}

fn apply_firewall(iface: &str, br0: &str, lan4: Option<&Cidr>, lan6: Option<&Cidr>) -> Vec<String> {
    let mut warnings = Vec::new();
    for (v6, table, chain, args) in rule_specs(iface, br0, lan4, lan6) {
        let args_ref: Vec<&str> = args.iter().map(|x| x.as_str()).collect();
        let is_optional_v6_mss = v6 && table == Some("mangle");
        match ipt_rule(v6, table, chain, &args_ref, true) {
            Ok(_) => {}
            Err(e) => {
                if is_optional_v6_mss {
                    warnings.push(format!("WARN: IPv6 MSS clamp 设置失败（忽略）: {}", e));
                } else {
                    warnings.push(format!("WARN: 防火墙规则设置失败: {}", e));
                }
            }
        }
    }
    warnings
}

fn cleanup_firewall(iface: &str, br0: &str, lan4: Option<&Cidr>, lan6: Option<&Cidr>) {
    for (v6, table, chain, args) in rule_specs(iface, br0, lan4, lan6) {
        let args_ref: Vec<&str> = args.iter().map(|x| x.as_str()).collect();
        let _ = ipt_rule(v6, table, chain, &args_ref, false);
    }
}

fn flush_policy_rule(v6: bool, from: &Cidr, table: u32) {
    let from_n = from.network();
    let tbl = table.to_string();
    for _ in 0..10 {
        let args = vec!["rule", "del", "from", &from_n, "table", &tbl];
        if ip(v6, &args).is_err() {
            break;
        }
    }
}

fn del_rule_to_table(cidr: &Cidr, table: &str) {
    let n = cidr.network();
    let pref = V6_MAIN_PREF.to_string();
    for _ in 0..10 {
        let args = vec!["rule", "del", "to", &n, "table", table, "pref", &pref];
        if ip(true, &args).is_err() {
            break;
        }
    }
}

fn add_rule_to_table(cidr: &Cidr, table: &str) -> Result<(), String> {
    del_rule_to_table(cidr, table);
    let n = cidr.network();
    let pref = V6_MAIN_PREF.to_string();
    ip(true, &["rule", "add", "to", &n, "table", table, "pref", &pref]).map(|_| ())
}

fn flush_wan_v6_rule(br0: &str) {
    let tbl = WAN_TABLE.to_string();
    let pref = WAN_RULE_PREF.to_string();
    for _ in 0..10 {
        let args = vec!["rule", "del", "iif", br0, "table", &tbl, "pref", &pref];
        if ip(true, &args).is_err() {
            break;
        }
    }
}

fn add_wan_v6_rule(br0: &str) -> Result<(), String> {
    flush_wan_v6_rule(br0);
    let tbl = WAN_TABLE.to_string();
    let pref = WAN_RULE_PREF.to_string();
    ip(true, &["rule", "add", "iif", br0, "table", &tbl, "pref", &pref]).map(|_| ())
}

#[derive(Clone, Debug)]
struct DefaultV6 {
    via: Option<String>,
    dev: String,
    metric: u32,
}

fn v6_wan_defaults(iface: &str) -> Vec<DefaultV6> {
    let mut out = Vec::new();
    let text = match ip(true, &["route", "show", "table", "main", "default"]) {
        Ok(s) => s,
        Err(_) => return out,
    };
    for line in text.lines() {
        let mut toks = line.split_whitespace();
        if toks.next() != Some("default") {
            continue;
        }
        let mut via = None;
        let mut dev = None;
        let mut metric = 1024u32;
        while let Some(t) = toks.next() {
            match t {
                "via" => via = toks.next().map(|s| s.to_string()),
                "dev" => dev = toks.next().map(|s| s.to_string()),
                "metric" => {
                    metric = toks.next().and_then(|s| s.parse().ok()).unwrap_or(1024);
                }
                _ => {}
            }
        }
        if let Some(d) = dev {
            if d != iface {
                out.push(DefaultV6 { via, dev: d, metric });
            }
        }
    }
    out
}

fn del_v6_main_default(iface: &str, metric: &str) {
    let _ = ip(true, &["route", "del", "default", "dev", iface, "metric", metric]);
}

fn add_v6_main_default(iface: &str, metric: u32) -> Result<(), String> {
    let ms = metric.to_string();
    let _ = ip(true, &["route", "del", "default", "dev", iface, "metric", &ms]);
    ip(true, &["route", "add", "default", "dev", iface, "metric", &ms]).map(|_| ())
}

/// Put the underlay (WAN) IPv6 default into WAN_TABLE so LAN traffic that
/// should not use the tunnel can keep using the original uplink.
fn setup_v6_wan_table(defaults: &[DefaultV6]) -> Result<(), String> {
    flush_table(true, WAN_TABLE);
    if let Some(best) = defaults.iter().min_by_key(|d| d.metric) {
        let mut args: Vec<String> = vec!["route".into(), "replace".into(), "default".into()];
        if let Some(gw) = &best.via {
            args.push("via".into());
            args.push(gw.clone());
        }
        args.push("dev".into());
        args.push(best.dev.clone());
        args.push("metric".into());
        args.push(best.metric.to_string());
        args.push("table".into());
        args.push(WAN_TABLE.to_string());
        let refs: Vec<&str> = args.iter().map(|s| s.as_str()).collect();
        ip(true, &refs).map(|_| ())
    } else {
        let tbl = WAN_TABLE.to_string();
        ip(true, &["route", "add", "unreachable", "default", "table", &tbl]).map(|_| ())
    }
}

fn push_v6_excl(v: &mut Vec<Cidr>, c: Cidr) {
    if c.is_v6() && c.prefix != 0 && !v.contains(&c) {
        v.push(c);
    }
}

fn br0_v6_prefixes(br0: &str) -> Vec<Cidr> {
    let mut out = Vec::new();
    if let Ok(text) = ip(true, &["route", "show", "dev", br0]) {
        for line in text.lines() {
            let tok = line.split_whitespace().next().unwrap_or("");
            if let Ok(c) = Cidr::parse(tok) {
                if c.is_v6() && c.prefix != 0 && !out.contains(&c) {
                    out.push(c);
                }
            }
        }
    }
    out
}

fn add_policy_rule(v6: bool, from: &Cidr, table: u32) -> Result<(), String> {
    flush_policy_rule(v6, from, table);
    let from_n = from.network();
    let pref = RULE_PREF.to_string();
    let tbl = table.to_string();
    ip(v6, &["rule", "add", "from", &from_n, "table", &tbl, "pref", &pref]).map(|_| ())
}

fn route_exists(v6: bool, cidr: &Cidr, iface: &str) -> bool {
    let key = if cidr.is_default() {
        "default".to_string()
    } else {
        cidr.network()
    };
    if let Ok(text) = ip(v6, &["route", "show", &key]) {
        for line in text.lines() {
            let toks: Vec<&str> = line.split_whitespace().collect();
            if toks.windows(2).any(|w| w[0] == "dev" && w[1] == iface) {
                return true;
            }
        }
    }
    false
}

fn add_route(v6: bool, cidr: &Cidr, iface: &str, table: Option<u32>) -> Result<(), String> {
    let route = if cidr.is_default() {
        "default".to_string()
    } else {
        cidr.network()
    };
    let tbl = table.map(|t| t.to_string());
    let mut args = vec!["route", "replace", &route, "dev", iface];
    if let Some(t) = &tbl {
        args.push("table");
        args.push(t);
    }
    if ip(v6, &args).is_ok() {
        return Ok(());
    }
    // BusyBox IPv6 "route replace" returns File exists when the route already
    // exists (e.g. DNS host routes during nat-start restore): delete and retry.
    let mut del_args = vec!["route", "del", &route, "dev", iface];
    if let Some(t) = &tbl {
        del_args.push("table");
        del_args.push(t);
    }
    let _ = ip(v6, &del_args);
    let mut add_args = vec!["route", "add", &route, "dev", iface];
    if let Some(t) = &tbl {
        add_args.push("table");
        add_args.push(t);
    }
    ip(v6, &add_args).map(|_| ())
}

fn del_host_route(v6: bool, ip: &IpAddr, iface: &str) {
    let cidr = match ip {
        IpAddr::V4(_) => format!("{}/32", ip),
        IpAddr::V6(_) => format!("{}/128", ip),
    };
    let _ = ip_del_route(v6, &cidr, iface);
}

fn ip_del_route(v6: bool, cidr: &str, iface: &str) -> Result<String, String> {
    ip(v6, &["route", "del", cidr, "dev", iface])
}

fn flush_table(v6: bool, table: u32) {
    let t = table.to_string();
    let _ = ip(v6, &["route", "flush", "table", &t]);
}

fn br0_has_prefix(prefix: &Cidr) -> Result<bool, String> {
    let text = ip(true, &["addr", "show", "dev", "br0"])?;
    for line in text.lines() {
        let line = line.trim();
        if let Some(rest) = line.strip_prefix("inet6 ") {
            if let Some(tok) = rest.split_whitespace().next() {
                if let Some((a, p)) = tok.split_once('/') {
                    if let Ok(ip6) = a.parse::<Ipv6Addr>() {
                        if let Ok(plen) = p.parse::<u8>() {
                            if plen == prefix.prefix && prefix.contains(IpAddr::V6(ip6)) {
                                return Ok(true);
                            }
                        }
                    }
                }
            }
        }
    }
    Ok(false)
}

fn v6_cidr_overlaps_addr(prefix: &Cidr, addr: &Cidr) -> bool {
    match (prefix.addr, addr.addr) {
        (IpAddr::V6(p), IpAddr::V6(a)) if prefix.is_v6() && addr.is_v6() => {
            let plen = prefix.prefix;
            let mask = if plen == 0 { 0u128 } else { u128::MAX << (128 - plen) };
            (u128::from(p) & mask) == (u128::from(a) & mask)
        }
        _ => false,
    }
}

fn lan6_router_addr(prefix: &Cidr, conf: &InterfaceConf) -> Result<Cidr, String> {
    match prefix.addr {
        IpAddr::V6(v6) if prefix.prefix == 64 => {
            let net = u128::from(v6) & (u128::MAX << 64);
            // If the LAN prefix is the tunnel's own /64 (route64 style),
            // ::1 is the remote gateway; pick the next free host address instead.
            let shares_tunnel = conf.addresses.iter().any(|a| v6_cidr_overlaps_addr(prefix, a));
            let mut host: u128 = if shares_tunnel { 3 } else { 1 };
            while host <= 0xffff {
                let cand = net | host;
                let used = conf.addresses.iter().any(|a| match a.addr {
                    IpAddr::V6(x) => a.prefix == 64 && u128::from(x) == cand,
                    _ => false,
                });
                if !used {
                    return Ok(Cidr {
                        addr: IpAddr::V6(Ipv6Addr::from(cand)),
                        prefix: 64,
                    });
                }
                host += 1;
            }
            Err("无法为 LAN IPv6 前缀选择路由器地址".to_string())
        }
        IpAddr::V6(_) => Err("LAN IPv6 前缀必须是 /64".to_string()),
        IpAddr::V4(_) => Err("LAN IPv6 前缀不能是 IPv4".to_string()),
    }
}

pub fn read_state(path: &str) -> BTreeMap<String, String> {
    let mut m = BTreeMap::new();
    if let Ok(s) = fs::read_to_string(path) {
        for line in s.lines() {
            if let Some((k, v)) = line.split_once('=') {
                m.insert(k.trim().to_string(), v.trim().to_string());
            }
        }
    }
    m
}

fn write_state(path: &str, m: &BTreeMap<String, String>) -> Result<(), String> {
    if let Some(parent) = Path::new(path).parent() {
        let _ = fs::create_dir_all(parent);
    }
    let mut s = String::new();
    for (k, v) in m {
        s.push_str(k);
        s.push('=');
        s.push_str(v);
        s.push('\n');
    }
    fs::write(path, s).map_err(|e| format!("写入状态文件 {} 失败: {}", path, e))
}

pub struct UpParams<'a> {
    pub iface: &'a str,
    pub lan4: Option<&'a Cidr>,
    pub lan6: Option<&'a Cidr>,
    pub table: u32,
    pub dns_mode_conf: bool,
    pub state_file: &'a str,
    pub br0: &'a str,
    pub restore_only: bool,
}

pub fn apply_up(conf: &InterfaceConf, p: &UpParams<'_>) -> Result<Vec<String>, String> {
    let mut msgs: Vec<String> = Vec::new();
    for w in &conf.warnings {
        msgs.push(format!("WARN: {}", w));
    }
    if let Some(l6) = p.lan6 {
        if l6.prefix != 64 || !l6.is_v6() {
            return Err("LAN IPv6 前缀必须为 IPv6 /64".to_string());
        }
    }
    if !Path::new(&format!("/sys/class/net/{}", p.iface)).exists() {
        return Err(format!("接口 {} 不存在（wireguard-go 未启动？）", p.iface));
    }

    let ipv6_needed = conf.has_v6_address() || conf.has_v6_allowed() || p.lan6.is_some();
    ensure_forwarding(ipv6_needed)?;
    if ipv6_needed {
        enable_ipv6(p.iface, p.br0)?;
    }

    // UAPI setconf first (also resolves hostname endpoints). restore_only skips it.
    if !p.restore_only {
        uapi::set_conf(p.iface, conf)?;
        msgs.push(format!("OK: UAPI 配置已下发（{} 个对端）", conf.peers.len()));
    }

    // Link + addresses.
    let mtu_s = conf.mtu.to_string();
    ip(false, &["link", "set", "dev", p.iface, "mtu", &mtu_s])?;
    for a in &conf.addresses {
        let a_s = a.to_string();
        if a.is_v6() {
            ip_allow_exists(true, &["addr", "add", &a_s, "dev", p.iface])?;
        } else {
            ip_allow_exists(false, &["addr", "add", &a_s, "dev", p.iface])?;
        }
    }
    ip(false, &["link", "set", "dev", p.iface, "up"])?;
    msgs.push(format!(
        "OK: 接口 {} 已启用（MTU {}，地址 {}）",
        p.iface,
        conf.mtu,
        conf.addresses
            .iter()
            .map(|c| c.to_string())
            .collect::<Vec<_>>()
            .join(", ")
    ));

    // AllowedIPs routes into our table. Always start from a clean table so
    // nat-start restore (which skips UAPI/state rewrite) and normal start both
    // avoid BusyBox "File exists" on existing IPv6 routes and stale prefixes.
    flush_table(false, p.table);
    flush_table(true, p.table);
    let allowed = conf.allowed_ips();
    let has_v4_route = allowed.iter().any(|c| c.is_v4());
    let has_v6_route = allowed.iter().any(|c| c.is_v6());
    for c in &allowed {
        add_route(c.is_v6(), c, p.iface, Some(p.table))?;
    }
    msgs.push(format!(
        "OK: 路由表 {} 已写入 {} 条 AllowedIPs 路由",
        p.table,
        allowed.len()
    ));

    // Policy rules for LAN.
    if let Some(l4) = p.lan4 {
        if has_v4_route {
            add_policy_rule(false, l4, p.table)?;
            msgs.push(format!("OK: IPv4 策略路由 {} -> table {} (pref {})", l4.network(), p.table, RULE_PREF));
        } else {
            msgs.push("WARN: AllowedIPs 中没有 IPv4 路由，未添加 LAN IPv4 策略规则".to_string());
        }
    }
    if let Some(l6) = p.lan6 {
        if has_v6_route {
            add_policy_rule(true, l6, p.table)?;
            msgs.push(format!("OK: IPv6 策略路由 {} -> table {} (pref {})", l6.network(), p.table, RULE_PREF));
        } else {
            msgs.push("WARN: AllowedIPs 中没有 IPv6 路由，未添加 LAN IPv6 策略规则".to_string());
        }
    }

    // Optionally assign router address in LAN IPv6 prefix to br0.
    let lan6_shares_tunnel = p
        .lan6
        .map(|l6| conf.addresses.iter().any(|a| v6_cidr_overlaps_addr(l6, a)))
        .unwrap_or(false);
    let mut br0_v6_added = false;
    let mut br0_v6_addr = String::new();
    if !p.restore_only {
        if let Some(l6) = p.lan6 {
            let existing = br0_has_prefix(l6).unwrap_or(false);
            if !existing {
                let router = lan6_router_addr(l6, conf)?;
                let addr_s = format!("{}/64", router.addr);
                ip(true, &["addr", "add", &addr_s, "dev", p.br0])?;
                br0_v6_added = true;
                br0_v6_addr = addr_s.clone();
                msgs.push(format!("OK: 已在 {} 添加 IPv6 地址 {}（用于 LAN SLAAC）", p.br0, addr_s));
            } else {
                msgs.push(format!("OK: {} 已有 {} 前缀地址，不重复添加", p.br0, l6.network()));
            }
        }
    }
    // If LAN uses the tunnel's own /64 (route64 style), the prefix route must
    // point at br0 for return traffic to reach LAN devices; outgoing LAN traffic
    // still goes to the tunnel via the from-prefix policy rule + table.
    if let Some(l6) = p.lan6 {
        if lan6_shares_tunnel && (!p.restore_only || br0_has_prefix(l6).unwrap_or(false)) {
            let net = l6.network();
            let _ = ip(true, &["route", "del", &net, "dev", p.iface]);
            msgs.push(format!(
                "OK: LAN IPv6 前缀与隧道地址共用 {}，主路由已交给 {}（LAN 设备经隧道出口）",
                net, p.br0
            ));
        }
    }

    // Router-local IPv6 uses a lower-metric main default via the tunnel.
    // LAN traffic not using the tunnel stays in WAN_TABLE via a rule on iif br0.
    // Directly connected br0 prefixes and IPv6 endpoints are excluded first.
    let mut v6_excl: Vec<Cidr> = Vec::new();
    let mut v6_endpoints: Vec<Cidr> = Vec::new();
    let mut v6_defaults: Vec<DefaultV6> = Vec::new();
    let mut v6_main_metric: Option<u32> = None;
    let mut v6_router_ok = false;
    if has_v6_route {
        push_v6_excl(
            &mut v6_excl,
            Cidr { addr: IpAddr::V6(Ipv6Addr::new(0xfe80, 0, 0, 0, 0, 0, 0, 0)), prefix: 10 },
        );
        push_v6_excl(
            &mut v6_excl,
            Cidr { addr: IpAddr::V6(Ipv6Addr::new(0xff00, 0, 0, 0, 0, 0, 0, 0)), prefix: 8 },
        );
        for peer in &conf.peers {
            if let Some(ep) = &peer.endpoint {
                if let Ok(SocketAddr::V6(sa)) = ep.resolve() {
                    push_v6_excl(&mut v6_endpoints, Cidr { addr: IpAddr::V6(*sa.ip()), prefix: 128 });
                }
            }
        }
        for c in br0_v6_prefixes(p.br0) {
            push_v6_excl(&mut v6_excl, c);
        }
        if let Some(l6) = p.lan6 {
            push_v6_excl(&mut v6_excl, l6.clone());
        }
        v6_defaults = v6_wan_defaults(p.iface);
        if v6_endpoints.is_empty() || !v6_defaults.is_empty() {
            let minm = v6_defaults.iter().map(|d| d.metric).min();
            let m = match minm {
                Some(x) if x > 1 => x - 1,
                Some(x) => x,
                None => 1024,
            };
            v6_main_metric = Some(m);
            v6_router_ok = true;
        } else {
            msgs.push(
                "WARN: 对端使用 IPv6 Endpoint，但当前没有 IPv6 上游默认路由，跳过路由器 IPv6 出口设置"
                    .to_string(),
            );
        }
    }

    // DNS host routes (router-originated DNS via tunnel).
    let mut effective_dns: Vec<IpAddr> = Vec::new();
    if p.dns_mode_conf {
        for d in &conf.dns {
            if conf.dns_covered(*d) {
                let v6 = d.is_ipv6();
                let host = if v6 { format!("{}/128", d) } else { format!("{}/32", d) };
                let host_cidr = Cidr {
                    addr: *d,
                    prefix: if v6 { 128 } else { 32 },
                };
                if !route_exists(v6, &host_cidr, p.iface) {
                    add_route(v6, &host_cidr, p.iface, None)
                        .map_err(|e| format!("添加 DNS 主机路由 {} 失败: {}", host, e))?;
                }
                effective_dns.push(*d);
            } else {
                msgs.push(format!(
                    "WARN: 配置的 DNS {} 不在 AllowedIPs 内，未让它走隧道（请检查配置）",
                    d
                ));
            }
        }
        if !effective_dns.is_empty() {
            msgs.push(format!(
                "OK: DNS 主机路由已添加（{}）",
                effective_dns
                    .iter()
                    .map(|d| d.to_string())
                    .collect::<Vec<_>>()
                    .join(", ")
            ));
        }
    }

    // State file for down/cleanup and shell decisions (never overwrite on restore).
    if !p.restore_only {
        let mut st = BTreeMap::new();
        st.insert("iface".into(), p.iface.to_string());
        st.insert("table".into(), p.table.to_string());
        st.insert("br0".into(), p.br0.to_string());
        st.insert("lan4".into(), p.lan4.map(|c| c.network()).unwrap_or_default());
        st.insert("lan6".into(), p.lan6.map(|c| c.network()).unwrap_or_default());
        st.insert("br0_v6_added".into(), if br0_v6_added { "1".into() } else { "0".into() });
        st.insert("br0_v6_addr".into(), br0_v6_addr);
        let ra_range = p.lan6.and_then(|l6| match l6.addr {
            IpAddr::V6(v6) if l6.prefix == 64 => {
                let net = u128::from(v6) & (u128::MAX << 64);
                Some(format!(
                    "{},{}",
                    Ipv6Addr::from(net | 1),
                    Ipv6Addr::from(net | 0x400)
                ))
            }
            _ => None,
        });
        st.insert("lan6_ra_range".into(), ra_range.unwrap_or_default());
        st.insert("dns_mode".into(), if p.dns_mode_conf { "conf".into() } else { "keep".into() });
        if has_v6_route {
            st.insert("v6_router_rule".into(), if v6_router_ok { "1".into() } else { "0".into() });
            st.insert(
                "v6_excl".into(),
                v6_excl.iter().map(|c| c.network()).collect::<Vec<_>>().join(","),
            );
            st.insert(
                "v6_endpoints".into(),
                v6_endpoints.iter().map(|c| c.network()).collect::<Vec<_>>().join(","),
            );
            if let Some(m) = v6_main_metric {
                st.insert("v6_main_default_metric".into(), m.to_string());
            }
        }
        st.insert(
            "dns".into(),
            effective_dns
                .iter()
                .map(|d| d.to_string())
                .collect::<Vec<_>>()
                .join(","),
        );
        st.insert(
            "updated".into(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .map(|d| d.as_secs().to_string())
                .unwrap_or_default(),
        );
        write_state(p.state_file, &st)?;
    }

    // Router-originated IPv6: lower-metric main default via the tunnel; LAN
    // traffic (iif br0) falls back to WAN_TABLE with the original uplink default.
    if has_v6_route && v6_router_ok {
        let metric = v6_main_metric.unwrap_or(1024);
        let wan_tbl = WAN_TABLE.to_string();
        if p.restore_only {
            let old = read_state(p.state_file);
            if let Some(m) = old.get("v6_main_default_metric") {
                if !m.is_empty() {
                    del_v6_main_default(p.iface, m);
                }
            }
            flush_wan_v6_rule(p.br0);
            if let Some(list) = old.get("v6_excl") {
                for tok in list.split(',') {
                    let t = tok.trim();
                    if !t.is_empty() {
                        if let Ok(c) = Cidr::parse(t) {
                            del_rule_to_table(&c, "main");
                        }
                    }
                }
            }
            if let Some(list) = old.get("v6_endpoints") {
                for tok in list.split(',') {
                    let t = tok.trim();
                    if !t.is_empty() {
                        if let Ok(c) = Cidr::parse(t) {
                            del_rule_to_table(&c, &wan_tbl);
                        }
                    }
                }
            }
        }
        for c in &v6_excl {
            add_rule_to_table(c, "main")?;
        }
        for c in &v6_endpoints {
            add_rule_to_table(c, &wan_tbl)?;
        }
        setup_v6_wan_table(&v6_defaults)?;
        add_wan_v6_rule(p.br0)?;
        add_v6_main_default(p.iface, metric)?;
        msgs.push(format!(
            "OK: 路由器 IPv6 出口 {} metric {}（LAN 回退 table {}，排除/端点规则 {} 条）",
            p.iface,
            metric,
            WAN_TABLE,
            v6_excl.len() + v6_endpoints.len()
        ));
    }

    // Firewall rules after routing is in place.
    msgs.extend(apply_firewall(p.iface, p.br0, p.lan4, p.lan6));

    Ok(msgs)
}

pub struct DownParams<'a> {
    pub iface: &'a str,
    pub lan4: Option<&'a Cidr>,
    pub lan6: Option<&'a Cidr>,
    pub table: u32,
    pub state_file: &'a str,
    pub conf: Option<&'a InterfaceConf>,
}

pub fn apply_down(p: &DownParams<'_>) -> Vec<String> {
    let mut msgs = Vec::new();
    let st = read_state(p.state_file);
    let iface = st.get("iface").filter(|s| !s.is_empty()).map(|s| s.as_str()).unwrap_or(p.iface);
    let br0 = st.get("br0").filter(|s| !s.is_empty()).map(|s| s.as_str()).unwrap_or("br0");
    let table: u32 = st
        .get("table")
        .and_then(|s| s.parse::<u32>().ok())
        .unwrap_or(p.table);
    let lan4_s = st.get("lan4").cloned().unwrap_or_default();
    let lan6_s = st.get("lan6").cloned().unwrap_or_default();
    let lan4_parsed: Option<Cidr> = if !lan4_s.is_empty() {
        Cidr::parse(&lan4_s).ok()
    } else {
        None
    };
    let lan6_parsed: Option<Cidr> = if !lan6_s.is_empty() {
        Cidr::parse(&lan6_s).ok()
    } else {
        None
    };
    let lan4 = lan4_parsed.as_ref().or(p.lan4);
    let lan6 = lan6_parsed.as_ref().or(p.lan6);

    // Firewall cleanup first.
    cleanup_firewall(iface, br0, lan4, lan6);

    // Policy rules.
    if let Some(l4) = lan4 {
        flush_policy_rule(false, l4, table);
    }
    if let Some(l6) = lan6 {
        flush_policy_rule(true, l6, table);
    }
    // Router-local IPv6 exit, WAN fallback table and exclusion rules.
    if st.get("v6_router_rule").map(|s| s.as_str()) == Some("1") {
        if let Some(m) = st.get("v6_main_default_metric") {
            if !m.is_empty() {
                del_v6_main_default(iface, m);
            }
        }
        flush_wan_v6_rule(br0);
        flush_table(true, WAN_TABLE);
        if let Some(list) = st.get("v6_excl") {
            for tok in list.split(',') {
                let t = tok.trim();
                if !t.is_empty() {
                    if let Ok(c) = Cidr::parse(t) {
                        del_rule_to_table(&c, "main");
                    }
                }
            }
        }
        if let Some(list) = st.get("v6_endpoints") {
            let wan_tbl = WAN_TABLE.to_string();
            for tok in list.split(',') {
                let t = tok.trim();
                if !t.is_empty() {
                    if let Ok(c) = Cidr::parse(t) {
                        del_rule_to_table(&c, &wan_tbl);
                    }
                }
            }
        }
        msgs.push(format!(
            "OK: 已移除路由器 IPv6 出口、LAN 回退 table {} 与排除规则",
            WAN_TABLE
        ));
    }
    flush_table(false, table);
    flush_table(true, table);

    // DNS host routes.
    if let Some(dns_s) = st.get("dns") {
        for tok in dns_s.split(',') {
            if let Ok(ip) = tok.trim().parse::<IpAddr>() {
                del_host_route(ip.is_ipv6(), &ip, iface);
            }
        }
    } else if let Some(c) = p.conf {
        for ip in &c.dns {
            del_host_route(ip.is_ipv6(), ip, iface);
        }
    }

    // br0 IPv6 address if we added it.
    if st.get("br0_v6_added").map(|s| s.as_str()) == Some("1") {
        if let Some(addr) = st.get("br0_v6_addr") {
            if !addr.is_empty() {
                let _ = ip(true, &["addr", "del", addr, "dev", br0]);
                msgs.push(format!("OK: 已移除 {} 上的 IPv6 地址 {}", br0, addr));
            }
        }
    }

    let _ = fs::remove_file(p.state_file);
    msgs.push(format!("OK: 已清理 {} 的路由、规则与防火墙（table {}）", iface, table));
    msgs
}
