"""对应 hysteria2.go

Xray 原生 Hysteria2 支持（需 Xray-core v26.1.23+）
参考: https://xtls.github.io/config/outbounds/hysteria
      https://xtls.github.io/config/transports/hysteria
      https://xtls.github.io/config/transports/finalmask
"""

import urllib.parse
from typing import Optional

from models import V2RayConfig, StreamSettings, OutboundConfig, MuxConfig
from url_utils import create_base_config, get_string_query_param


def parse_hysteria2_url(url: str) -> V2RayConfig:
    parsed = urllib.parse.urlsplit(url)
    config = create_base_config()

    # 认证密码：hysteria2://auth@host:port
    auth = parsed.username or ""
    address = parsed.hostname or ""
    port = 8443
    if parsed.port is not None:
        port = parsed.port

    query = urllib.parse.parse_qs(parsed.query)
    remark = parsed.fragment or ""

    sni = get_string_query_param(query, "sni", "")
    insecure = get_string_query_param(query, "insecure", "0") in ("1", "true", "True")
    obfs = get_string_query_param(query, "obfs", "")
    obfs_password = get_string_query_param(query, "obfs-password", "")

    # 构建 StreamSettings
    stream_setting = StreamSettings()
    stream_setting.network = "hysteria"
    stream_setting.security = "tls"

    # hysteria 传输层参数
    stream_setting.hysteriaSettings = {
        "version": 2,
        "auth": auth,
    }

    # TLS 设置
    stream_setting.tlsSettings = {
        #"allowInsecure": insecure,
        "serverName": sni if sni else "t.me",
    }

    # Salamander 混淆 → finalmask.udp
    if obfs == "salamander" and obfs_password:
        stream_setting.finalmask = {
            "udp": [
                {
                    "type": "salamander",
                    "settings": {"password": obfs_password},
                }
            ]
        }

    # 出站配置：protocol 为 hysteria，settings 里只有 version/address/port
    outbound = OutboundConfig(
        tag="proxy",
        protocol="hysteria",
        settings={
            "version": 2,
            "address": address,
            "port": port,
        },
        streamSettings=stream_setting,
        mux=MuxConfig(enabled=False, concurrency=8),
    )

    config.outbounds.insert(0, outbound)
    config.remarks = remark
    return config


def config_to_hysteria2_url(config: V2RayConfig, outbound: OutboundConfig) -> str:
    if outbound.protocol != "hysteria":
        raise ValueError("outbound protocol is not hysteria")

    settings = outbound.settings
    address = settings.get("address")
    port = settings.get("port")
    if not address or not port:
        raise ValueError("missing address or port in hysteria settings")

    ss = outbound.streamSettings
    if not ss or not ss.hysteriaSettings:
        raise ValueError("missing hysteriaSettings in streamSettings")

    auth = ss.hysteriaSettings.get("auth", "")

    query = {}
    if ss.tlsSettings:
        sni = ss.tlsSettings.get("serverName", "")
        if sni:
            query["sni"] = sni
        if ss.tlsSettings.get("allowInsecure"):
            query["insecure"] = "1"

    # 从 finalmask.udp 反推 salamander
    if ss.finalmask:
        for mask in ss.finalmask.get("udp", []):
            if mask.get("type") == "salamander":
                query["obfs"] = "salamander"
                pw = mask.get("settings", {}).get("password", "")
                if pw:
                    query["obfs-password"] = pw
                break

    qs = urllib.parse.urlencode(query)
    fragment = urllib.parse.quote(config.remarks or "", safe="")
    return (
        f"hysteria2://{urllib.parse.quote(auth, safe='')}@{address}:{port}"
        + (f"?{qs}" if qs else "")
        + (f"#{fragment}" if fragment else "")
    )
