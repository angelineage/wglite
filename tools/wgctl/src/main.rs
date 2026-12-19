mod conf;
mod net;
mod uapi;

use conf::{Cidr, InterfaceConf};
use std::collections::HashMap;
use std::env;
use std::fs;
use std::io::{self, Read};
use std::process::exit;
use std::time::{SystemTime, UNIX_EPOCH};

const VERSION: &str = "0.1.0";

struct Parsed {
    opts: HashMap<String, String>,
    pos: Vec<String>,
}

fn is_bool_flag(key: &str) -> bool {
    matches!(key, "json")
}

fn parse_args(args: &[String]) -> Result<Parsed, String> {
    let mut opts = HashMap::new();
    let mut pos = Vec::new();
    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if let Some(key) = a.strip_prefix("--") {
            if key.is_empty() {
                return Err("空参数".to_string());
            }
            let (k, v) = if let Some((k, v)) = key.split_once('=') {
                (k.to_string(), v.to_string())
            } else if is_bool_flag(key) {
                (key.to_string(), "1".to_string())
            } else {
                i += 1;
                if i >= args.len() {
                    return Err(format!("参数 --{} 缺少值", key));
                }
                (key.to_string(), args[i].clone())
            };
            opts.insert(k, v);
        } else {
            pos.push(a.clone());
        }
        i += 1;
    }
    Ok(Parsed { opts, pos })
}

fn flag(p: &Parsed, key: &str) -> bool {
    p.opts
        .get(key)
        .is_some_and(|v| v == "1" || v == "true" || v == "yes")
}

fn read_conf_text(path: &str) -> Result<String, String> {
    if path == "-" {
        let mut s = String::new();
        io::stdin()
            .read_to_string(&mut s)
            .map_err(|e| format!("读取 stdin 失败: {}", e))?;
        Ok(s)
    } else {
        fs::read_to_string(path).map_err(|e| format!("读取 {} 失败: {}", path, e))
    }
}

fn opt<'a>(p: &'a Parsed, key: &str) -> Option<&'a str> {
    p.opts.get(key).map(|s| s.as_str())
}

fn required<'a>(p: &'a Parsed, key: &str) -> Result<&'a str, String> {
    opt(p, key).ok_or_else(|| format!("缺少必需参数 --{}", key))
}

fn parse_optional_cidr(p: &Parsed, key: &str) -> Result<Option<Cidr>, String> {
    match opt(p, key) {
        None => Ok(None),
        Some(s) if s.trim().is_empty() => Ok(None),
        Some(s) => Cidr::parse(s)
            .map(Some)
            .map_err(|e| format!("参数 --{} 无效: {}", key, e)),
    }
}

fn fmt_bytes(n: u64) -> String {
    const K: f64 = 1024.0;
    if n < 1024 {
        format!("{} B", n)
    } else if n < 1024 * 1024 {
        format!("{:.2} KiB", n as f64 / K)
    } else if n < 1024 * 1024 * 1024 {
        format!("{:.2} MiB", n as f64 / (K * K))
    } else {
        format!("{:.2} GiB", n as f64 / (K * K * K))
    }
}

fn fmt_age(ts: u64) -> String {
    if ts == 0 {
        return "从未握手".to_string();
    }
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(ts);
    if now < ts {
        return "刚刚".to_string();
    }
    let age = now - ts;
    if age < 60 {
        format!("{} 秒前", age)
    } else if age < 3600 {
        format!("{} 分 {} 秒前", age / 60, age % 60)
    } else if age < 86400 {
        format!("{} 小时 {} 分前", age / 3600, (age % 3600) / 60)
    } else {
        format!("{} 天 {} 小时前", age / 86400, (age % 86400) / 3600)
    }
}

fn cmd_parse(p: &Parsed) -> Result<i32, String> {
    let path = p
        .pos
        .get(0)
        .map(|s| s.as_str())
        .ok_or_else(|| "用法: wgctl parse <conf-file|->".to_string())?;
    let text = read_conf_text(path)?;
    let conf = InterfaceConf::parse(&text)?;
    let json = serde_json::to_string_pretty(&conf.summary_json())
        .map_err(|e| format!("序列化失败: {}", e))?;
    println!("{}", json);
    Ok(0)
}

fn cmd_up(p: &Parsed) -> Result<i32, String> {
    let iface = required(p, "iface")?.to_string();
    let conf_path = required(p, "conf")?.to_string();
    let state_file = required(p, "state-file")?.to_string();
    let br0 = opt(p, "br0").unwrap_or("br0").to_string();
    let table: u32 = opt(p, "table")
        .map(|s| s.parse().map_err(|_| format!("--table 无效: {}", s)))
        .transpose()?
        .unwrap_or(net::DEFAULT_TABLE);
    let dns_mode = opt(p, "dns-mode").unwrap_or("conf");
    let dns_mode_conf = match dns_mode {
        "conf" => true,
        "keep" => false,
        other => return Err(format!("--dns-mode 仅支持 conf 或 keep: {}", other)),
    };
    let lan4 = parse_optional_cidr(p, "lan4")?;
    if let Some(l4) = &lan4 {
        if !l4.is_v4() {
            return Err("--lan4 必须是 IPv4 CIDR".to_string());
        }
    }
    let lan6 = parse_optional_cidr(p, "lan6-prefix")?;
    if let Some(l6) = &lan6 {
        if !l6.is_v6() || l6.prefix != 64 {
            return Err("--lan6-prefix 必须是 IPv6 /64 前缀（例如 fd00:1::/64）".to_string());
        }
    }

    let text = read_conf_text(&conf_path)?;
    let conf = InterfaceConf::parse(&text)?;
    let restore_only = opt(p, "restore").is_some_and(|v| v == "1" || v == "true");
    let params = net::UpParams {
        iface: &iface,
        lan4: lan4.as_ref(),
        lan6: lan6.as_ref(),
        table,
        dns_mode_conf,
        state_file: &state_file,
        br0: &br0,
        restore_only,
    };
    match net::apply_up(&conf, &params) {
        Ok(msgs) => {
            for m in msgs {
                println!("{}", m);
            }
            Ok(0)
        }
        Err(e) => {
            // Clean up partial state on a normal start only. A restore attempt
            // runs against a live tunnel and must never tear it down on failure.
            if !restore_only {
                let dp = net::DownParams {
                    iface: &iface,
                    lan4: lan4.as_ref(),
                    lan6: lan6.as_ref(),
                    table,
                    state_file: &state_file,
                    conf: Some(&conf),
                };
                for m in net::apply_down(&dp) {
                    eprintln!("cleanup: {}", m);
                }
            }
            Err(e)
        }
    }
}

fn cmd_down(p: &Parsed) -> Result<i32, String> {
    let iface = required(p, "iface")?.to_string();
    let state_file = required(p, "state-file")?.to_string();
    let table: u32 = opt(p, "table")
        .map(|s| s.parse().map_err(|_| format!("--table 无效: {}", s)))
        .transpose()?
        .unwrap_or(net::DEFAULT_TABLE);
    let lan4 = parse_optional_cidr(p, "lan4")?;
    let lan6 = parse_optional_cidr(p, "lan6-prefix")?;
    let conf: Option<InterfaceConf> = match opt(p, "conf") {
        Some(path) if !path.is_empty() => read_conf_text(path)
            .ok()
            .and_then(|t| InterfaceConf::parse(&t).ok()),
        _ => None,
    };
    let params = net::DownParams {
        iface: &iface,
        lan4: lan4.as_ref(),
        lan6: lan6.as_ref(),
        table,
        state_file: &state_file,
        conf: conf.as_ref(),
    };
    for m in net::apply_down(&params) {
        println!("{}", m);
    }
    Ok(0)
}

fn cmd_status(p: &Parsed) -> Result<i32, String> {
    let iface = opt(p, "iface").unwrap_or("wg0");
    let json = flag(p, "json");
    let st = uapi::get_status(iface);
    if json {
        println!(
            "{}",
            serde_json::to_string(&st.to_json()).map_err(|e| format!("序列化失败: {}", e))?
        );
        return Ok(0);
    }
    if !st.running {
        println!("状态: 未运行");
        println!("接口: {}", st.iface);
        return Ok(0);
    }
    println!("状态: 运行中");
    println!("接口: {}", st.iface);
    if let Some(p) = st.listen_port {
        println!("监听端口: {}", p);
    }
    println!("对端数量: {}", st.peers.len());
    for (i, peer) in st.peers.iter().enumerate() {
        println!(
            "对端 {}: {}",
            i + 1,
            peer.endpoint.as_deref().unwrap_or("(未设置/未握手)")
        );
        println!("  最近握手: {}", fmt_age(peer.last_handshake));
        println!(
            "  流量: 接收 {} / 发送 {}",
            fmt_bytes(peer.rx_bytes),
            fmt_bytes(peer.tx_bytes)
        );
        if !peer.allowed_ips.is_empty() {
            println!("  AllowedIPs: {}", peer.allowed_ips.join(", "));
        }
    }
    Ok(0)
}

fn usage() {
    println!(
        "wgctl {} - WireGuard control helper for wglite\n\
         Usage:\n  \
         wgctl parse <conf-file|->\n  \
         wgctl up --iface <if> --conf <file> --state-file <path> [--lan4 <cidr>] [--lan6-prefix <cidr>] [--table <n>] [--dns-mode conf|keep] [--br0 br0] [--restore 1]\n  \
         wgctl down --iface <if> --state-file <path> [--conf <file>] [--lan4 <cidr>] [--lan6-prefix <cidr>] [--table <n>]\n  \
         wgctl status --iface <if> [--json]",
        VERSION
    );
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() || args[0] == "-h" || args[0] == "--help" || args[0] == "help" {
        usage();
        exit(0);
    }
    if args[0] == "--version" || args[0] == "version" {
        println!("wgctl {}", VERSION);
        exit(0);
    }
    let cmd = args[0].clone();
    let parsed = match parse_args(&args[1..]) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("wgctl: {}", e);
            exit(2);
        }
    };
    let res = match cmd.as_str() {
        "parse" => cmd_parse(&parsed),
        "up" => cmd_up(&parsed),
        "down" => cmd_down(&parsed),
        "status" => cmd_status(&parsed),
        other => Err(format!("未知子命令: {}（用 --help 查看用法）", other)),
    };
    match res {
        Ok(code) => exit(code),
        Err(e) => {
            eprintln!("wgctl: {}", e);
            exit(1);
        }
    }
}
