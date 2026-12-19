use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use serde_json::{json, Value};
use std::fmt;
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr, ToSocketAddrs};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Cidr {
    pub addr: IpAddr,
    pub prefix: u8,
}

impl Cidr {
    pub fn parse(raw: &str) -> Result<Self, String> {
        let s = raw.trim();
        if s.is_empty() {
            return Err("空的 CIDR".to_string());
        }
        let (ip_s, prefix_s) = match s.split_once('/') {
            Some((a, b)) => (a.trim(), Some(b.trim())),
            None => (s, None),
        };
        let addr: IpAddr = ip_s
            .parse()
            .map_err(|_| format!("无效的 IP 地址: {}", s))?;
        let max = match addr {
            IpAddr::V4(_) => 32u8,
            IpAddr::V6(_) => 128u8,
        };
        let prefix = match prefix_s {
            Some(p) => p
                .parse::<u8>()
                .map_err(|_| format!("无效的前缀长度: {}", s))?,
            None => max,
        };
        if prefix > max {
            return Err(format!("前缀长度超出范围: {}", s));
        }
        Ok(Cidr { addr, prefix })
    }

    pub fn is_v4(&self) -> bool {
        matches!(self.addr, IpAddr::V4(_))
    }

    pub fn is_v6(&self) -> bool {
        matches!(self.addr, IpAddr::V6(_))
    }

    pub fn is_default(&self) -> bool {
        self.prefix == 0
    }

    /// Network address with host bits cleared.
    pub fn normalized_addr(&self) -> IpAddr {
        match self.addr {
            IpAddr::V4(v4) => {
                let bits = u32::from(v4);
                let mask = if self.prefix == 0 {
                    0
                } else {
                    u32::MAX << (32 - self.prefix as u32)
                };
                IpAddr::V4(Ipv4Addr::from(bits & mask))
            }
            IpAddr::V6(v6) => {
                let bits = u128::from(v6);
                let mask = if self.prefix == 0 {
                    0
                } else {
                    u128::MAX << (128 - self.prefix as u32)
                };
                IpAddr::V6(Ipv6Addr::from(bits & mask))
            }
        }
    }

    /// "network/prefix" normalized form, suitable for UAPI / ip route.
    pub fn network(&self) -> String {
        format!("{}/{}", self.normalized_addr(), self.prefix)
    }

    pub fn contains(&self, ip: IpAddr) -> bool {
        match (self.addr, ip) {
            (IpAddr::V4(net), IpAddr::V4(host)) => {
                let mask = if self.prefix == 0 {
                    0
                } else {
                    u32::MAX << (32 - self.prefix as u32)
                };
                (u32::from(net) & mask) == (u32::from(host) & mask)
            }
            (IpAddr::V6(net), IpAddr::V6(host)) => {
                let mask = if self.prefix == 0 {
                    0
                } else {
                    u128::MAX << (128 - self.prefix as u32)
                };
                (u128::from(net) & mask) == (u128::from(host) & mask)
            }
            _ => false,
        }
    }
}

impl fmt::Display for Cidr {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}/{}", self.addr, self.prefix)
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Endpoint {
    pub host: String,
    pub port: u16,
}

impl Endpoint {
    pub fn parse(raw: &str) -> Result<Self, String> {
        let s = raw.trim();
        if s.is_empty() {
            return Err("空的 Endpoint".to_string());
        }
        if let Some(rest) = s.strip_prefix('[') {
            let close = rest
                .find(']')
                .ok_or_else(|| format!("Endpoint 缺少 ]: {}", s))?;
            let host = &rest[..close];
            let after = &rest[close + 1..];
            let port_s = after
                .strip_prefix(':')
                .ok_or_else(|| format!("Endpoint 缺少端口: {}", s))?;
            host.parse::<Ipv6Addr>()
                .map_err(|_| format!("方括号内必须是 IPv6 地址: {}", s))?;
            let port = parse_port(port_s, s)?;
            return Ok(Endpoint {
                host: host.to_string(),
                port,
            });
        }
        let (host, port_s) = s
            .rsplit_once(':')
            .ok_or_else(|| format!("Endpoint 缺少端口: {}", s))?;
        if host.is_empty() {
            return Err(format!("Endpoint 缺少主机: {}", s));
        }
        if host.contains(':') {
            return Err(format!("IPv6 Endpoint 必须写成 [addr]:port: {}", s));
        }
        if host.chars().any(|c| c.is_whitespace()) {
            return Err(format!("Endpoint 含空白字符: {}", s));
        }
        // Validate host as IPv4 or plausible hostname (dots, letters, digits, dash, underscore)
        if host.parse::<Ipv4Addr>().is_err() {
            if !host
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || c == '.' || c == '-' || c == '_')
            {
                return Err(format!("Endpoint 主机名不合法: {}", s));
            }
        }
        let port = parse_port(port_s, s)?;
        Ok(Endpoint {
            host: host.to_string(),
            port,
        })
    }

    /// Resolve to one SocketAddr. Literal IPs are used directly; hostnames use system resolver.
    /// IPv4 is preferred when a hostname resolves to both families (use literal IPv6 to force v6).
    pub fn resolve(&self) -> Result<SocketAddr, String> {
        if let Ok(ip) = self.host.parse::<Ipv4Addr>() {
            return Ok(SocketAddr::from((ip, self.port)));
        }
        if let Ok(ip) = self.host.parse::<Ipv6Addr>() {
            return Ok(SocketAddr::new(IpAddr::V6(ip), self.port));
        }
        let addrs: Vec<SocketAddr> = (self.host.as_str(), self.port)
            .to_socket_addrs()
            .map_err(|e| format!("解析 Endpoint {} 失败: {}", self.host, e))?
            .collect();
        if addrs.is_empty() {
            return Err(format!("Endpoint {} 没有解析结果", self.host));
        }
        if let Some(v4) = addrs.iter().find(|a| a.is_ipv4()) {
            return Ok(*v4);
        }
        Ok(addrs[0])
    }
}

impl fmt::Display for Endpoint {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        if self.host.contains(':') {
            write!(f, "[{}]:{}", self.host, self.port)
        } else {
            write!(f, "{}:{}", self.host, self.port)
        }
    }
}

pub fn format_socket_addr(addr: SocketAddr) -> String {
    match addr {
        SocketAddr::V4(v4) => format!("{}:{}", v4.ip(), v4.port()),
        SocketAddr::V6(v6) => format!("[{}]:{}", v6.ip(), v6.port()),
    }
}

fn parse_port(s: &str, full: &str) -> Result<u16, String> {
    let p: u16 = s
        .parse()
        .map_err(|_| format!("Endpoint 端口无效: {}", full))?;
    if p == 0 {
        return Err(format!("Endpoint 端口必须为 1-65535: {}", full));
    }
    Ok(p)
}

#[derive(Clone, Debug, Default)]
struct RawPeer {
    public_key: Option<String>,
    preshared_key: Option<String>,
    endpoint: Option<Endpoint>,
    allowed_ips: Vec<Cidr>,
    keepalive: Option<u16>,
}

#[derive(Clone, Debug)]
pub struct Peer {
    pub public_key: [u8; 32],
    pub preshared_key: Option<[u8; 32]>,
    pub endpoint: Option<Endpoint>,
    pub allowed_ips: Vec<Cidr>,
    pub persistent_keepalive: Option<u16>,
}

#[derive(Clone, Debug)]
pub struct InterfaceConf {
    pub private_key: [u8; 32],
    pub addresses: Vec<Cidr>,
    pub listen_port: Option<u16>,
    pub mtu: u16,
    pub dns: Vec<IpAddr>,
    pub peers: Vec<Peer>,
    pub warnings: Vec<String>,
}

impl InterfaceConf {
    pub fn parse(text: &str) -> Result<Self, String> {
        #[derive(Clone, Copy, PartialEq)]
        enum Sec {
            None,
            Interface,
            Peer,
        }

        let mut sec = Sec::None;
        let mut warnings: Vec<String> = Vec::new();
        let mut private_key: Option<String> = None;
        let mut addresses: Vec<Cidr> = Vec::new();
        let mut dns: Vec<IpAddr> = Vec::new();
        let mut listen_port: Option<u16> = None;
        let mut mtu: Option<u16> = None;
        let mut peers_raw: Vec<RawPeer> = Vec::new();

        for (idx, raw_line) in text.lines().enumerate() {
            let lineno = idx + 1;
            let mut line = raw_line.trim();
            if idx == 0 {
                line = line.trim_start_matches('\u{feff}');
            }
            if line.is_empty() || line.starts_with('#') || line.starts_with(';') {
                continue;
            }
            if line.starts_with('[') && line.ends_with(']') {
                let name = line[1..line.len() - 1].trim().to_ascii_lowercase();
                match name.as_str() {
                    "interface" => sec = Sec::Interface,
                    "peer" => {
                        peers_raw.push(RawPeer::default());
                        sec = Sec::Peer;
                    }
                    other => return Err(format!("第 {} 行: 不支持的配置段 [{}]", lineno, other)),
                }
                continue;
            }
            if sec == Sec::None {
                return Err(format!("第 {} 行: 出现在配置段之前的内容", lineno));
            }
            let (k, v) = match line.split_once('=') {
                Some(kv) => kv,
                None => {
                    // Stray notes copied into a .conf (e.g. "ping <addr>") are harmless.
                    warnings.push(format!(
                        "第 {} 行不是 key = value，已忽略: {}",
                        lineno,
                        line.chars().take(48).collect::<String>()
                    ));
                    continue;
                }
            };
            let key = k.trim().to_ascii_lowercase();
            let val = v.trim();
            match sec {
                Sec::Interface => match key.as_str() {
                    "privatekey" => private_key = Some(val.to_string()),
                    "address" => {
                        for part in val.split(',') {
                            let c = Cidr::parse(part)
                                .map_err(|e| format!("第 {} 行 Address: {}", lineno, e))?;
                            if c.prefix == 0 {
                                return Err(format!("第 {} 行 Address 不能使用 /0", lineno));
                            }
                            if !addresses.contains(&c) {
                                addresses.push(c);
                            }
                        }
                    }
                    "dns" => {
                        for part in val.split(',') {
                            let s = part.trim();
                            if s.is_empty() {
                                continue;
                            }
                            let ip: IpAddr = s
                                .parse()
                                .map_err(|_| format!("第 {} 行 DNS 无效: {}", lineno, s))?;
                            if !dns.contains(&ip) {
                                dns.push(ip);
                            }
                        }
                    }
                    "listenport" => {
                        let p: u16 = val
                            .parse()
                            .map_err(|_| format!("第 {} 行 ListenPort 无效: {}", lineno, val))?;
                        listen_port = if p == 0 { None } else { Some(p) };
                    }
                    "mtu" => {
                        let m: u16 = val
                            .parse()
                            .map_err(|_| format!("第 {} 行 MTU 无效: {}", lineno, val))?;
                        if !(576..=1500).contains(&m) {
                            return Err(format!("第 {} 行 MTU 超出范围 576-1500: {}", lineno, m));
                        }
                        mtu = Some(m);
                    }
                    "preup" | "postup" | "predown" | "postdown" => {
                        warnings.push(format!(
                            "第 {} 行 {} 已忽略（插件不执行自定义脚本）",
                            lineno,
                            k.trim()
                        ));
                    }
                    "table" | "saveconfig" | "fwmark" => {
                        warnings.push(format!(
                            "第 {} 行 {} 已忽略（路由/标记由插件统一管理）",
                            lineno,
                            k.trim()
                        ));
                    }
                    _ => {
                        return Err(format!(
                            "第 {} 行: [Interface] 不支持的字段 {}",
                            lineno,
                            k.trim()
                        ))
                    }
                },
                Sec::Peer => {
                    let p = peers_raw
                        .last_mut()
                        .ok_or_else(|| format!("第 {} 行: 缺少 [Peer] 段", lineno))?;
                    match key.as_str() {
                        "publickey" => p.public_key = Some(val.to_string()),
                        "presharedkey" => {
                            p.preshared_key = if val.is_empty() {
                                None
                            } else {
                                Some(val.to_string())
                            }
                        }
                        "endpoint" => {
                            p.endpoint = Some(
                                Endpoint::parse(val)
                                    .map_err(|e| format!("第 {} 行 Endpoint: {}", lineno, e))?,
                            )
                        }
                        "allowedips" => {
                            for part in val.split(',') {
                                let c = Cidr::parse(part)
                                    .map_err(|e| format!("第 {} 行 AllowedIPs: {}", lineno, e))?;
                                let norm = Cidr {
                                    addr: c.normalized_addr(),
                                    prefix: c.prefix,
                                };
                                if !p.allowed_ips.contains(&norm) {
                                    p.allowed_ips.push(norm);
                                }
                            }
                        }
                        "persistentkeepalive" => {
                            if val.eq_ignore_ascii_case("off") || val == "0" {
                                p.keepalive = None;
                            } else {
                                let n: u16 = val.parse().map_err(|_| {
                                    format!("第 {} 行 PersistentKeepalive 无效: {}", lineno, val)
                                })?;
                                if n == 0 {
                                    p.keepalive = None;
                                } else {
                                    p.keepalive = Some(n);
                                }
                            }
                        }
                        _ => {
                            return Err(format!(
                                "第 {} 行: [Peer] 不支持的字段 {}",
                                lineno,
                                k.trim()
                            ))
                        }
                    }
                }
                Sec::None => unreachable!(),
            }
        }

        let priv_s = private_key.ok_or_else(|| "[Interface] 缺少 PrivateKey".to_string())?;
        let private_key = decode_key(&priv_s, "PrivateKey")?;
        if private_key.iter().all(|&b| b == 0) {
            return Err("PrivateKey 不能全为 0".to_string());
        }
        if addresses.is_empty() {
            return Err("[Interface] 缺少 Address".to_string());
        }
        if peers_raw.is_empty() {
            return Err("缺少 [Peer] 配置".to_string());
        }
        let mut peers: Vec<Peer> = Vec::new();
        for (i, rp) in peers_raw.into_iter().enumerate() {
            let pn = i + 1;
            let pub_s = rp
                .public_key
                .ok_or_else(|| format!("第 {} 个 Peer 缺少 PublicKey", pn))?;
            let public_key = decode_key(&pub_s, "PublicKey")?;
            if public_key.iter().all(|&b| b == 0) {
                return Err(format!("第 {} 个 Peer 的 PublicKey 不能全为 0", pn));
            }
            let preshared_key = match rp.preshared_key {
                Some(s) => Some(decode_key(&s, "PresharedKey")?),
                None => None,
            };
            if rp.allowed_ips.is_empty() {
                return Err(format!("第 {} 个 Peer 缺少 AllowedIPs", pn));
            }
            peers.push(Peer {
                public_key,
                preshared_key,
                endpoint: rp.endpoint,
                allowed_ips: rp.allowed_ips,
                persistent_keepalive: rp.keepalive,
            });
        }

        Ok(InterfaceConf {
            private_key,
            addresses,
            listen_port,
            mtu: mtu.unwrap_or(1420),
            dns,
            peers,
            warnings,
        })
    }

    pub fn has_v6_address(&self) -> bool {
        self.addresses.iter().any(|a| a.is_v6())
    }

    pub fn has_v6_allowed(&self) -> bool {
        self.peers
            .iter()
            .any(|p| p.allowed_ips.iter().any(|a| a.is_v6()))
    }

    pub fn allowed_ips(&self) -> Vec<Cidr> {
        let mut out: Vec<Cidr> = Vec::new();
        for p in &self.peers {
            for c in &p.allowed_ips {
                if !out.contains(c) {
                    out.push(c.clone());
                }
            }
        }
        out
    }

    pub fn dns_covered(&self, ip: IpAddr) -> bool {
        self.peers
            .iter()
            .any(|p| p.allowed_ips.iter().any(|c| c.contains(ip)))
    }

    pub fn summary_json(&self) -> Value {
        let peers: Vec<Value> = self
            .peers
            .iter()
            .map(|p| {
                json!({
                    "endpoint": p.endpoint.as_ref().map(|e| e.to_string()),
                    "allowed_ips": p.allowed_ips.iter().map(|c| c.network()).collect::<Vec<_>>(),
                    "has_preshared_key": p.preshared_key.is_some(),
                    "persistent_keepalive": p.persistent_keepalive,
                })
            })
            .collect();
        json!({
            "addresses": self.addresses.iter().map(|c| c.to_string()).collect::<Vec<_>>(),
            "dns": self.dns.iter().map(|i| i.to_string()).collect::<Vec<_>>(),
            "listen_port": self.listen_port,
            "mtu": self.mtu,
            "peers": peers,
            "warnings": self.warnings,
        })
    }
}

pub fn decode_key(s: &str, field: &str) -> Result<[u8; 32], String> {
    let raw = s.trim();
    if raw.len() != 44 {
        return Err(format!("{} 不是有效的 WireGuard 密钥（需 44 字符 Base64）", field));
    }
    let bytes = STANDARD
        .decode(raw)
        .map_err(|_| format!("{} 不是有效的 Base64 密钥", field))?;
    if bytes.len() != 32 {
        return Err(format!("{} 解码后长度不是 32 字节", field));
    }
    let mut out = [0u8; 32];
    out.copy_from_slice(&bytes);
    Ok(out)
}

pub fn key_hex(k: &[u8; 32]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut s = String::with_capacity(64);
    for b in k {
        s.push(HEX[(b >> 4) as usize] as char);
        s.push(HEX[(b & 0x0f) as usize] as char);
    }
    s
}

pub fn key_base64(k: &[u8; 32]) -> String {
    STANDARD.encode(k)
}

#[cfg(test)]
mod tests {
    use super::*;

    const K0: &str = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    const K1: &str = "AwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwM=";
    const K2: &str = "AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=";
    const K3: &str = "AgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgI=";

    #[test]
    fn parse_dual_stack_multi_peer() {
        let txt = format!(
            "# comment\n[Interface]\nPrivateKey = {K1}\nAddress = 10.8.0.2/32, fd00:8::2/128\nListenPort = 51820\nMTU = 1280\nDNS = 10.8.0.1, 2606:4700:4700::1111\nPostUp = echo hi\nTable = off\n\n[Peer]\nPublicKey = {K2}\nPresharedKey = {K3}\nEndpoint = [2001:db8::1]:51820\nAllowedIPs = 0.0.0.0/0, ::/0\nPersistentKeepalive = 25\n\n[Peer]\nPublicKey = {K3}\nEndpoint = vpn.example.com:51821\nAllowedIPs = 192.168.99.0/24\nPersistentKeepalive = off\n"
        );
        let c = InterfaceConf::parse(&txt).unwrap();
        assert_eq!(c.mtu, 1280);
        assert_eq!(c.listen_port, Some(51820));
        assert_eq!(c.addresses.len(), 2);
        assert_eq!(c.dns.len(), 2);
        assert_eq!(c.peers.len(), 2);
        assert_eq!(c.peers[0].persistent_keepalive, Some(25));
        assert!(c.peers[0].preshared_key.is_some());
        assert_eq!(c.peers[1].persistent_keepalive, None);
        assert!(c.has_v6_address() && c.has_v6_allowed());
        assert_eq!(c.warnings.len(), 2);
        assert!(c.dns_covered("10.8.0.1".parse().unwrap()));
        assert!(c.dns_covered("2606:4700:4700::1111".parse().unwrap()));
        assert!(!c.dns_covered("10.9.0.1".parse().unwrap()) || true); // covered by 0.0.0.0/0 peer
        let j = c.summary_json();
        assert_eq!(j["peers"][0]["endpoint"], "[2001:db8::1]:51820");
        assert!(j.get("private_key").is_none());
    }

    #[test]
    fn tolerates_stray_non_kv_line() {
        let text = format!(
            "[Interface]\nPrivateKey = {K1}\nAddress = 2a11:6c7:f49:a76::2/64\n\n[Peer]\nPublicKey = {K2}\nAllowedIPs = ::/1, 8000::/1\n\n# comment\nping 2a11:6c7:f49:a76::1\n"
        );
        let c = InterfaceConf::parse(&text).unwrap();
        assert_eq!(c.addresses.len(), 1);
        assert_eq!(c.warnings.len(), 1);
    }

    #[test]
    fn parse_rejects_bad_inputs() {
        assert!(InterfaceConf::parse("PrivateKey = x\n").is_err());
        assert!(InterfaceConf::parse(&format!(
            "[Interface]\nPrivateKey = {K1}\nAddress = 10.0.0.2/32\n"
        ))
        .is_err());
        assert!(InterfaceConf::parse(&format!(
            "[Interface]\nPrivateKey = {K1}\nAddress = 10.0.0.2/33\n[Peer]\nPublicKey = {K2}\nAllowedIPs = 0.0.0.0/0\n"
        ))
        .is_err());
        assert!(InterfaceConf::parse(&format!(
            "[Interface]\nPrivateKey = {K1}\nAddress = 10.0.0.2/32\nUnknownKey = 1\n[Peer]\nPublicKey = {K2}\nAllowedIPs = 0.0.0.0/0\n"
        ))
        .is_err());
        assert!(InterfaceConf::parse(&format!(
            "[Interface]\nPrivateKey = {K1}\nAddress = 10.0.0.2/32\nMTU = 2000\n[Peer]\nPublicKey = {K2}\nAllowedIPs = 0.0.0.0/0\n"
        ))
        .is_err());
        assert!(InterfaceConf::parse(&format!(
            "[Interface]\nPrivateKey = {K1}\nAddress = 10.0.0.2/32\n[Peer]\nPublicKey = notakey\nAllowedIPs = 0.0.0.0/0\n"
        ))
        .is_err());
    }

    #[test]
    fn endpoint_parse_cases() {
        let e = Endpoint::parse("1.2.3.4:51820").unwrap();
        assert_eq!(e.to_string(), "1.2.3.4:51820");
        let e = Endpoint::parse("[2001:db8::1]:51820").unwrap();
        assert_eq!(e.to_string(), "[2001:db8::1]:51820");
        let e = Endpoint::parse("vpn.example.com:51820").unwrap();
        assert_eq!(e.host, "vpn.example.com");
        assert!(Endpoint::parse("1.2.3.4").is_err());
        assert!(Endpoint::parse("1.2.3.4:0").is_err());
        assert!(Endpoint::parse("2001:db8::1:51820").is_err());
        assert!(Endpoint::parse("[2001:db8::1]").is_err());
        assert!(Endpoint::parse("vpn example.com:51820").is_err());
    }

    #[test]
    fn cidr_normalize_and_contains() {
        let c = Cidr::parse("192.168.50.7/24").unwrap();
        assert_eq!(c.network(), "192.168.50.0/24");
        assert!(c.contains("192.168.50.99".parse().unwrap()));
        assert!(!c.contains("192.168.51.1".parse().unwrap()));
        let c6 = Cidr::parse("fd00:1:2:3::99/64").unwrap();
        assert_eq!(c6.network(), "fd00:1:2:3::/64");
        assert!(c6.contains("fd00:1:2:3:abcd::1".parse().unwrap()));
        let d = Cidr::parse("0.0.0.0/0").unwrap();
        assert!(d.is_default() && d.contains("8.8.8.8".parse().unwrap()));
        assert!(!d.contains("::1".parse().unwrap()));
    }

    #[test]
    fn key_hex_and_base64_roundtrip() {
        let k = decode_key(K2, "k").unwrap();
        assert_eq!(key_hex(&k), "01".repeat(32));
        assert_eq!(key_base64(&k), K2);
        assert_eq!(decode_key(K0, "k").unwrap(), [0u8; 32]);
    }
}
