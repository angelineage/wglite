use crate::conf::{key_base64, InterfaceConf};
#[cfg(unix)]
use crate::conf::{format_socket_addr, key_hex};
use serde_json::{json, Value};

#[derive(Clone, Debug, Default)]
pub struct PeerStatus {
    pub public_key: String,
    pub endpoint: Option<String>,
    pub last_handshake: u64,
    pub rx_bytes: u64,
    pub tx_bytes: u64,
    pub allowed_ips: Vec<String>,
}

#[derive(Clone, Debug, Default)]
pub struct WgStatus {
    pub iface: String,
    pub running: bool,
    pub listen_port: Option<u16>,
    pub peers: Vec<PeerStatus>,
}

pub fn socket_path(iface: &str) -> String {
    format!("/var/run/wireguard/{}.sock", iface)
}

#[cfg(unix)]
fn query_raw(iface: &str) -> Result<String, String> {
    use std::io::{Read, Write};
    use std::os::unix::net::UnixStream;
    let path = socket_path(iface);
    let mut stream = UnixStream::connect(&path)
        .map_err(|e| format!("连接 {} 失败: {}（wireguard-go 是否在运行？）", path, e))?;
    let _ = stream.set_read_timeout(Some(std::time::Duration::from_secs(5)));
    stream
        .write_all(b"get=1\n\n")
        .map_err(|e| format!("UAPI get 写入失败: {}", e))?;
    let _ = stream.shutdown(std::net::Shutdown::Write);
    let mut out = String::new();
    stream
        .read_to_string(&mut out)
        .map_err(|e| format!("UAPI get 读取失败: {}", e))?;
    Ok(out)
}

#[cfg(not(unix))]
fn query_raw(_iface: &str) -> Result<String, String> {
    Err("UAPI 仅在 Linux/Unix 上可用".to_string())
}

#[cfg(unix)]
pub fn set_conf(iface: &str, conf: &InterfaceConf) -> Result<(), String> {
    use std::io::{Read, Write};
    use std::os::unix::net::UnixStream;
    use std::time::Duration;

    // Build the full UAPI payload first so resolution errors happen before touching the socket.
    let mut req = String::new();
    req.push_str("set=1\n");
    req.push_str(&format!("private_key={}\n", key_hex(&conf.private_key)));
    if let Some(p) = conf.listen_port {
        req.push_str(&format!("listen_port={}\n", p));
    }
    req.push_str("replace_peers=true\n");
    for p in &conf.peers {
        req.push_str(&format!("public_key={}\n", key_hex(&p.public_key)));
        if let Some(psk) = &p.preshared_key {
            req.push_str(&format!("preshared_key={}\n", key_hex(psk)));
        }
        if let Some(ep) = &p.endpoint {
            let addr = ep.resolve()?;
            req.push_str(&format!("endpoint={}\n", format_socket_addr(addr)));
        }
        if let Some(k) = p.persistent_keepalive {
            req.push_str(&format!("persistent_keepalive_interval={}\n", k));
        }
        for cidr in &p.allowed_ips {
            req.push_str(&format!("allowed_ip={}\n", cidr.network()));
        }
    }
    req.push('\n');

    let path = socket_path(iface);
    let mut stream = UnixStream::connect(&path)
        .map_err(|e| format!("连接 {} 失败: {}（wireguard-go 是否在运行？）", path, e))?;
    let _ = stream.set_read_timeout(Some(Duration::from_secs(8)));
    stream
        .write_all(req.as_bytes())
        .map_err(|e| format!("UAPI set 写入失败: {}", e))?;
    let _ = stream.shutdown(std::net::Shutdown::Write);
    let mut resp = String::new();
    stream
        .read_to_string(&mut resp)
        .map_err(|e| format!("UAPI set 读取响应失败: {}", e))?;
    parse_errno(&resp).map_err(|e| format!("WireGuard 配置被拒绝: {}", e))?;
    Ok(())
}

#[cfg(not(unix))]
pub fn set_conf(_iface: &str, _conf: &InterfaceConf) -> Result<(), String> {
    Err("UAPI 仅在 Linux/Unix 上可用".to_string())
}

fn parse_errno(resp: &str) -> Result<(), String> {
    let mut saw_errno = false;
    for line in resp.lines() {
        if let Some(v) = line.strip_prefix("errno=") {
            saw_errno = true;
            let n: i32 = v.trim().parse().unwrap_or(-1);
            if n != 0 {
                return Err(format!("errno={} ({})", n, line));
            }
        }
    }
    if !saw_errno {
        return Err(format!("UAPI 响应缺少 errno: {}", resp.chars().take(200).collect::<String>()));
    }
    Ok(())
}

pub fn get_status(iface: &str) -> WgStatus {
    let mut st = WgStatus {
        iface: iface.to_string(),
        running: false,
        listen_port: None,
        peers: Vec::new(),
    };
    let raw = match query_raw(iface) {
        Ok(s) => s,
        Err(_) => return st,
    };
    if raw.trim().is_empty() {
        return st;
    }
    st.running = true;
    let mut cur: Option<PeerStatus> = None;
    for line in raw.lines() {
        let line = line.trim();
        if line.is_empty() || line == "errno=0" {
            continue;
        }
        let (k, v) = match line.split_once('=') {
            Some(x) => x,
            None => continue,
        };
        match k {
            "listen_port" => st.listen_port = v.parse::<u16>().ok(),
            "public_key" => {
                if let Some(p) = cur.take() {
                    st.peers.push(p);
                }
                cur = Some(PeerStatus {
                    public_key: v.to_string(),
                    ..Default::default()
                });
            }
            "endpoint" => {
                if let Some(p) = cur.as_mut() {
                    p.endpoint = Some(v.to_string());
                }
            }
            "last_handshake_time_sec" => {
                if let Some(p) = cur.as_mut() {
                    p.last_handshake = v.parse::<u64>().unwrap_or(0);
                }
            }
            "rx_bytes" => {
                if let Some(p) = cur.as_mut() {
                    p.rx_bytes = v.parse::<u64>().unwrap_or(0);
                }
            }
            "tx_bytes" => {
                if let Some(p) = cur.as_mut() {
                    p.tx_bytes = v.parse::<u64>().unwrap_or(0);
                }
            }
            "allowed_ip" => {
                if let Some(p) = cur.as_mut() {
                    p.allowed_ips.push(v.to_string());
                }
            }
            _ => {}
        }
    }
    if let Some(p) = cur.take() {
        st.peers.push(p);
    }
    st
}

impl WgStatus {
    pub fn to_json(&self) -> Value {
        let peers: Vec<Value> = self
            .peers
            .iter()
            .map(|p| {
                let pk = decode_hex_key(&p.public_key)
                    .map(|k| key_base64(&k))
                    .unwrap_or_else(|| p.public_key.clone());
                json!({
                    "public_key": pk,
                    "endpoint": p.endpoint,
                    "last_handshake": p.last_handshake,
                    "rx_bytes": p.rx_bytes,
                    "tx_bytes": p.tx_bytes,
                    "allowed_ips": p.allowed_ips,
                })
            })
            .collect();
        json!({
            "iface": self.iface,
            "running": self.running,
            "listen_port": self.listen_port,
            "peers": peers,
        })
    }
}

fn decode_hex_key(hex: &str) -> Option<[u8; 32]> {
    if hex.len() != 64 {
        return None;
    }
    let mut out = [0u8; 32];
    let b = hex.as_bytes();
    for i in 0..32 {
        let hi = (b[i * 2] as char).to_digit(16)?;
        let lo = (b[i * 2 + 1] as char).to_digit(16)?;
        out[i] = ((hi << 4) | lo) as u8;
    }
    Some(out)
}
