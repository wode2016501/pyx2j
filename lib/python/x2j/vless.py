"""对应 vless.go"""

import json
import urllib.parse

from models import V2RayConfig, StreamSettings, OutboundConfig, MuxConfig
from url_utils import (
    create_base_config,
    get_string_query_param,
    populate_transport_settings,
    populate_tls_settings,
)


def parse_vless_url(vless_url: str) -> V2RayConfig:
    parsed = urllib.parse.urlsplit(vless_url)
    config = create_base_config()

    uuid = parsed.username or ""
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

    security = get_string_query_param(query, "security", "")
    sni = get_string_query_param(query, "sni", "")
    fp = get_string_query_param(query, "fp", "")
    alpn = get_string_query_param(query, "alpn", "")
    pbk = get_string_query_param(query, "pbk", "")
    sid = get_string_query_param(query, "sid", "")
    spx = get_string_query_param(query, "spx", "")
    encryption = get_string_query_param(query, "encryption", "none")
    flow = get_string_query_param(query, "flow", "")

    stream_setting = StreamSettings()
    transport_sni = populate_transport_settings(
        stream_setting, transport, header_type, host, path, seed,
        quic_security, key, mode, service_name,
    )
    if not sni:
        sni = transport_sni

    populate_tls_settings(stream_setting, security, False, sni, fp, alpn, pbk, sid, spx)

    if transport == "xhttp":
        _handle_xhttp_settings(stream_setting, query)

    outbound = OutboundConfig(
        tag="proxy",
        protocol="vless",
        settings={
            "vnext": [
                {
                    "address": address,
                    "port": port,
                    "users": [
                        {
                            "id": uuid,
                            "encryption": encryption,
                            "flow": flow,
                            "level": 8,
                        }
                    ],
                }
            ]
        },
        streamSettings=stream_setting,
        mux=MuxConfig(enabled=False, concurrency=8),
    )
    config.outbounds.insert(0, outbound)
    config.remarks = remark
    return config


def config_to_vless_url(config: V2RayConfig, outbound: OutboundConfig) -> str:
    settings = outbound.settings.get("vnext")
    if not settings:
        raise ValueError("invalid VLess outbound settings")
    server_info = settings[0]

    address = server_info.get("address")
    if not address:
        raise ValueError("missing address in VLess server info")
    port = int(server_info.get("port", 0))
    users = server_info.get("users")
    if not users:
        raise ValueError("missing users in VLess server info")
    user_info = users[0]
    uuid = user_info.get("id")
    if not uuid:
        raise ValueError("missing id in VLess user info")

    query: dict = {}

    enc = user_info.get("encryption", "")
    if enc and enc != "none":
        query["encryption"] = enc
    flow = user_info.get("flow", "")
    if flow:
        query["flow"] = flow

    if outbound.streamSettings:
        ss = outbound.streamSettings
        if ss.network and ss.network != "tcp":
            query["type"] = ss.network
        if ss.security:
            query["security"] = ss.security

        if ss.network == "tcp" and ss.tcpSettings:
            header = ss.tcpSettings.get("header", {})
            ht = header.get("type", "")
            if ht and ht != "none":
                query["headerType"] = ht
            if ht == "http" and "request" in header:
                req = header["request"]
                path_arr = req.get("path", [])
                if path_arr and path_arr[0] != "/":
                    query["path"] = path_arr[0]
                host_arr = req.get("headers", {}).get("Host", [])
                if host_arr and host_arr[0]:
                    query["host"] = host_arr[0]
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
        elif ss.network == "xhttp" and ss.xhttpSettings:
            h = ss.xhttpSettings.get("host", "")
            if h:
                query["host"] = h
            p = ss.xhttpSettings.get("path", "")
            if p and p != "/":
                query["path"] = p
            m = ss.xhttpSettings.get("mode", "")
            if m and m != "auto":
                query["mode"] = m
        elif ss.network == "httpupgrade" and ss.httpupgradeSettings:
            h = ss.httpupgradeSettings.get("host", "")
            if h:
                query["host"] = h
            p = ss.httpupgradeSettings.get("path", "")
            if p and p != "/":
                query["path"] = p

        if ss.security:
            query["security"] = ss.security
            if ss.tlsSettings:
                _extract_tls_settings(query, ss.tlsSettings)
            if ss.realitySettings:
                _extract_reality_settings(query, ss.realitySettings)

    netloc = f"{address}:{port}"
    qs = urllib.parse.urlencode(query, doseq=True)
    fragment = urllib.parse.quote(config.remarks or "", safe="")
    return f"vless://{uuid}@{netloc}" + (f"?{qs}" if qs else "") + (f"#{fragment}" if fragment else "")


def _extract_tls_settings(query: dict, tls: dict) -> None:
    server_name = tls.get("serverName", "")
    if server_name:
        query["sni"] = server_name
    alpn = tls.get("alpn", [])
    if alpn:
        query["alpn"] = alpn[0]
    fp = tls.get("fingerprint", "")
    if fp:
        query["fp"] = fp


def _extract_reality_settings(query: dict, reality: dict) -> None:
    server_name = reality.get("serverName", "")
    if server_name:
        query["sni"] = server_name
    pbk = reality.get("publicKey", "")
    if pbk:
        query["pbk"] = pbk
    sid = reality.get("shortId", "")
    if sid:
        query["sid"] = sid
    spx = reality.get("spiderX", "")
    if spx:
        query["spx"] = spx
    fp = reality.get("fingerprint", "")
    if fp:
        query["fp"] = fp
    if reality.get("allowInsecure"):
        query["allowInsecure"] = "true"


def _handle_xhttp_settings(stream_setting: StreamSettings, query: dict) -> None:
    extra = get_string_query_param(query, "extra", "")
    xhttp_settings = {
        "host": get_string_query_param(query, "host", ""),
        "path": get_string_query_param(query, "path", "/"),
        "mode": get_string_query_param(query, "mode", "auto"),
    }
    if extra:
        try:
            xhttp_settings["extra"] = json.loads(extra)
        except json.JSONDecodeError:
            pass
    stream_setting.xhttpSettings = xhttp_settings
