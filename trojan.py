"""对应 trojan.go"""

import urllib.parse

from models import V2RayConfig, StreamSettings, OutboundConfig, MuxConfig
from url_utils import (
    create_base_config,
    get_string_query_param,
    populate_transport_settings,
    populate_tls_settings,
)


def parse_trojan_url(trojan_url: str) -> V2RayConfig:
    parsed = urllib.parse.urlsplit(trojan_url)
    config = create_base_config()

    password = parsed.username or ""
    address = parsed.hostname or ""
    port = 443
    if parsed.port is not None:
        port = parsed.port

    query = urllib.parse.parse_qs(parsed.query)
    remark = parsed.fragment or ""

    transport = get_string_query_param(query, "type", "tcp")
    header_type = get_string_query_param(query, "headerType", "")
    host = get_string_query_param(query, "host", "")
    path = get_string_query_param(query, "path", "")
    seed = get_string_query_param(query, "seed", "")
    quic_security = get_string_query_param(query, "quicSecurity", "")
    key = get_string_query_param(query, "key", "")
    mode = get_string_query_param(query, "mode", "")
    service_name = get_string_query_param(query, "serviceName", "")

    security = get_string_query_param(query, "security", "tls")
    sni = get_string_query_param(query, "sni", "")
    fp = get_string_query_param(query, "fp", "randomized")
    alpn = get_string_query_param(query, "alpn", "")
    flow = get_string_query_param(query, "flow", "")

    stream_setting = StreamSettings()
    transport_sni = populate_transport_settings(
        stream_setting, transport, header_type, host, path, seed,
        quic_security, key, mode, service_name,
    )
    if not sni:
        sni = transport_sni

    populate_tls_settings(stream_setting, security, True, sni, fp, alpn, "", "", "")

    outbound = OutboundConfig(
        tag="proxy",
        protocol="trojan",
        settings={
            "servers": [
                {
                    "address": address,
                    "method": "chacha20-poly1305",
                    "password": password,
                    "port": port,
                    "level": 8,
                    "flow": flow,
                }
            ]
        },
        streamSettings=stream_setting,
        mux=MuxConfig(enabled=False, concurrency=8),
    )
    config.outbounds.insert(0, outbound)
    config.remarks = remark
    return config


def config_to_trojan_url(config: V2RayConfig, outbound: OutboundConfig) -> str:
    servers = outbound.settings.get("servers")
    if not servers:
        raise ValueError("invalid Trojan outbound settings")
    server_info = servers[0]

    address = server_info.get("address")
    if not address:
        raise ValueError("missing address in Trojan server info")
    port = int(server_info.get("port", 0))
    password = server_info.get("password")
    if not password:
        raise ValueError("missing password in Trojan server info")

    query: dict = {}

    flow = server_info.get("flow", "")
    if flow:
        query["flow"] = flow

    if outbound.streamSettings:
        ss = outbound.streamSettings
        if ss.network and ss.network != "tcp":
            query["type"] = ss.network
        if ss.security and ss.security != "tls":
            query["security"] = ss.security

        if ss.network == "tcp" and ss.tcpSettings:
            ht = ss.tcpSettings.get("header", {}).get("type", "")
            if ht and ht != "none":
                query["headerType"] = ht
        elif ss.network == "kcp" and ss.kcpSettings:
            ht = ss.kcpSettings.get("header", {}).get("type", "")
            if ht and ht != "none":
                query["headerType"] = ht
            seed = ss.kcpSettings.get("seed", "")
            if seed:
                query["seed"] = seed
        elif ss.network == "ws" and ss.wsSettings:
            p = ss.wsSettings.get("path", "")
            if p and p != "/":
                query["path"] = p
            h = ss.wsSettings.get("headers", {}).get("Host", "")
            if h:
                query["host"] = h
        elif ss.network in ("h2", "http") and ss.httpSettings:
            p = ss.httpSettings.get("path", "")
            if p and p != "/":
                query["path"] = p
            hosts = ss.httpSettings.get("host", [])
            if hosts:
                query["host"] = hosts[0]
        elif ss.network == "quic" and ss.quicSettings:
            ht = ss.quicSettings.get("header", {}).get("type", "")
            if ht and ht != "none":
                query["headerType"] = ht
            qsec = ss.quicSettings.get("security", "")
            if qsec:
                query["quicSecurity"] = qsec
            k = ss.quicSettings.get("key", "")
            if k:
                query["key"] = k
        elif ss.network == "grpc" and ss.grpcSettings:
            sn = ss.grpcSettings.get("serviceName", "")
            if sn:
                query["serviceName"] = sn
            if ss.grpcSettings.get("multiMode"):
                query["mode"] = "multi"

        if ss.security:
            query["security"] = ss.security
            if ss.tlsSettings:
                server_name = ss.tlsSettings.get("serverName", "")
                if server_name:
                    query["sni"] = server_name
                alpn = ss.tlsSettings.get("alpn", [])
                if alpn:
                    query["alpn"] = alpn[0]
                fp = ss.tlsSettings.get("fingerprint", "")
                if fp and fp != "randomized":
                    query["fp"] = fp

    netloc = f"{address}:{port}"
    qs = urllib.parse.urlencode(query, doseq=True)
    fragment = urllib.parse.quote(config.remarks or "", safe="")
    return f"trojan://{urllib.parse.quote(password, safe='')}@{netloc}" + \
           (f"?{qs}" if qs else "") + (f"#{fragment}" if fragment else "")
