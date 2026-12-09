"""对应 url.go：公共函数 + 创建基础配置 + 传输/TLS 设置"""

import urllib.parse
from typing import Optional

from models import (
    V2RayConfig, LogConfig, InboundConfig, OutboundConfig,
    DNSConfig, RoutingConfig, StreamSettings,
)


# ---------------------------------------------------------------------------
# URL 分发（对应 ParseV2RayURL / ConfigToV2RayURL）
# ---------------------------------------------------------------------------

def parse_v2ray_url(v2ray_url: str):
    from vmess import parse_vmess_url
    from vless import parse_vless_url
    from shadowsocks import parse_shadowsocks_url
    from trojan import parse_trojan_url
    from hysteria2 import parse_hysteria2_url          # 新增
    from protocol_fixer import fix_protocol

    v2ray_url = fix_protocol(v2ray_url)

    if v2ray_url.startswith("vmess://"):
        return parse_vmess_url(v2ray_url)
    elif v2ray_url.startswith("vless://"):
        return parse_vless_url(v2ray_url)
    elif v2ray_url.startswith("ss://"):
        return parse_shadowsocks_url(v2ray_url)
    elif v2ray_url.startswith("trojan://"):
        return parse_trojan_url(v2ray_url)
    elif v2ray_url.startswith("hysteria2://") or v2ray_url.startswith("hy2://"):
        return parse_hysteria2_url(v2ray_url)          # 新增
    else:
        raise ValueError(f"unsupported protocol in URL: {v2ray_url}")



def config_to_v2ray_url(config: V2RayConfig) -> str:
    from vmess import config_to_vmess_url
    from vless import config_to_vless_url
    from shadowsocks import config_to_shadowsocks_url
    from trojan import config_to_trojan_url
    from hysteria2 import config_to_hysteria2_url      # 新增

    proxy = config.outbounds[0]
    if proxy.protocol == "vmess":
        return config_to_vmess_url(config, proxy)
    elif proxy.protocol == "vless":
        return config_to_vless_url(config, proxy)
    elif proxy.protocol == "shadowsocks":
        return config_to_shadowsocks_url(config, proxy)
    elif proxy.protocol == "trojan":
        return config_to_trojan_url(config, proxy)
    elif proxy.protocol == "hysteria":                 # 新增
        return config_to_hysteria2_url(config, proxy)
    else:
        raise ValueError(f"unsupported protocol: {proxy.protocol}")


# ---------------------------------------------------------------------------
# 查询参数辅助
# ---------------------------------------------------------------------------

def get_string_query_param(query: dict, key: str, default: str = "") -> str:
    """对应 getStringQueryParam：query 是 urllib.parse.parse_qs 的结果"""
    values = query.get(key)
    if values and len(values) > 0:
        return values[0]
    return default


# ---------------------------------------------------------------------------
# 基础配置（对应 createBaseConfig）
# ---------------------------------------------------------------------------

def create_base_config() -> V2RayConfig:
    return V2RayConfig(
        log=LogConfig(access="", error="", logLevel="error", DNSLog=False),
        inbounds=[
            InboundConfig(
                tag="in_proxy",
                port=1080,
                protocol="socks",
                listen="127.0.0.1",
                settings={"auth": "noauth", "udp": True, "userLevel": 8},
            )
        ],
        outbounds=[
            OutboundConfig(tag="direct", protocol="freedom", settings={}),
            OutboundConfig(tag="blackhole", protocol="blackhole", settings={}),
        ],
        dns=DNSConfig(servers=["1.1.1.1", "1.0.0.1", "8.8.8.8", "8.8.4.4"]),
        routing=RoutingConfig(domainStrategy="UseIp", rules=[], balancers=[]),
    )


# ---------------------------------------------------------------------------
# 传输层设置（对应 populateTransportSettings）
# ---------------------------------------------------------------------------

_DEFAULT_UA = [
    "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/53.0.2785.143 Safari/537.36",
    "Mozilla/5.0 (iPhone; CPU iPhone OS 10_0_2 like Mac OS X) AppleWebKit/601.1.46 "
    "(KHTML, like Gecko) CriOS/53.0.2785.109 Mobile/14A456 Safari/601.1.46",
]


def populate_transport_settings(
    stream_setting: StreamSettings,
    transport: str,
    header_type: str,
    host: str,
    path: str,
    seed: str,
    quic_security: str,
    key: str,
    mode: str,
    service_name: str,
) -> str:
    """填充传输设置，返回推导出的 SNI"""
    sni = ""
    stream_setting.network = transport

    if transport == "tcp":
        tcp_settings = {"header": {"type": "none"}}
        if header_type == "http":
            header = tcp_settings["header"]
            header["type"] = "http"
            request = {
                "path": ["/"],
                "headers": {
                    "Host": [""],
                    "User-Agent": list(_DEFAULT_UA),
                    "Accept-Encoding": ["gzip, deflate"],
                    "Connection": ["keep-alive"],
                    "Pragma": "no-cache",
                },
                "version": "1.1",
                "method": "GET",
            }
            if path:
                request["path"] = [path]
            if host:
                host_list = [host]
                request["headers"]["Host"] = host_list
                sni = host_list[0]
            header["request"] = request
        stream_setting.tcpSettings = tcp_settings

    elif transport == "kcp":
        kcp_settings = {
            "mtu": 1350,
            "tti": 50,
            "uplinkCapacity": 12,
            "downlinkCapacity": 100,
            "congestion": False,
            "readBufferSize": 1,
            "writeBufferSize": 1,
            "header": {"type": header_type},
        }
        if seed:
            kcp_settings["seed"] = seed
        stream_setting.kcpSettings = kcp_settings

    elif transport == "ws":
        ws_settings = {"path": "/", "headers": {"Host": ""}}
        if path:
            ws_settings["path"] = path
        if host:
            ws_settings["headers"]["Host"] = host
            sni = host
        stream_setting.wsSettings = ws_settings

    elif transport in ("h2", "http"):
        stream_setting.network = "h2"
        h2_settings = {"path": "/"}
        if host:
            h2_settings["host"] = [host]
            sni = host
        if path:
            h2_settings["path"] = path
        stream_setting.httpSettings = h2_settings

    elif transport == "quic":
        stream_setting.quicSettings = {
            "security": quic_security,
            "key": key,
            "header": {"type": header_type},
        }

    elif transport == "grpc":
        stream_setting.grpcSettings = {
            "serviceName": service_name,
            "multiMode": mode == "multi",
        }
        if host:
            sni = host

    elif transport == "xhttp":
        xhttp_settings = {"host": host, "path": "/", "mode": "auto"}
        if path:
            xhttp_settings["path"] = path
        if mode:
            xhttp_settings["mode"] = mode
        stream_setting.xhttpSettings = xhttp_settings
        if host:
            sni = host

    elif transport == "httpupgrade":
        hu_settings = {"host": "", "path": ""}
        if host:
            hu_settings["host"] = host
            sni = host
        if path:
            hu_settings["path"] = path
        stream_setting.httpupgradeSettings = hu_settings

    return sni


# ---------------------------------------------------------------------------
# TLS / Reality 设置（对应 populateTLSSettings）
# ---------------------------------------------------------------------------

def populate_tls_settings(
    stream_setting: StreamSettings,
    stream_security: str,
    allow_insecure: bool,
    sni: str,
    fingerprint: str,
    alpns: str,
    public_key: str,
    short_id: str,
    spider_x: str,
) -> None:
    stream_setting.security = stream_security

    if stream_security == "tls":
        tls_setting = {"allowInsecure": allow_insecure, "serverName": sni}
        if alpns:
            tls_setting["alpn"] = [alpns]
        if fingerprint:
            tls_setting["fingerprint"] = fingerprint
        stream_setting.tlsSettings = tls_setting
        stream_setting.realitySettings = None

    elif stream_security == "reality":
        reality_setting = {"allowInsecure": allow_insecure, "serverName": sni}
        if fingerprint:
            reality_setting["fingerprint"] = fingerprint
        if public_key:
            reality_setting["publicKey"] = public_key
        if short_id:
            reality_setting["shortId"] = short_id
        if spider_x:
            reality_setting["spiderX"] = spider_x
        stream_setting.realitySettings = reality_setting
        stream_setting.tlsSettings = None

    else:
        stream_setting.tlsSettings = None
        stream_setting.realitySettings = None
