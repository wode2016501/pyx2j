"""对应 vmess.go"""

import base64
import binascii
import json
import urllib.parse

from models import V2RayConfig, StreamSettings, OutboundConfig, MuxConfig
from url_utils import (
    create_base_config,
    populate_transport_settings,
    populate_tls_settings,
)


def _get_string_value(m: dict, key: str, default: str = "") -> str:
    val = m.get(key, default)
    return val if isinstance(val, str) else default


def _get_int_value(m: dict, key: str, default: int = 0) -> int:
    val = m.get(key)
    if isinstance(val, (int, float)):
        return int(val)
    if isinstance(val, str):
        try:
            return int(val)
        except ValueError:
            return default
    return default


def parse_vmess_url(vmess_url: str) -> V2RayConfig:
    raw = vmess_url[len("vmess://"):]
    if len(raw) % 4 > 0:
        raw += "=" * (4 - len(raw) % 4)
    try:
        decoded = base64.b64decode(raw).decode("utf-8")
    except (binascii.Error, UnicodeDecodeError) as e:
        raise ValueError(f"failed to decode VMess URL: {e}")

    try:
        raw_config = json.loads(decoded)
    except json.JSONDecodeError as e:
        raise ValueError(f"failed to parse VMess JSON: {e}")

    config = create_base_config()

    address = _get_string_value(raw_config, "add", "")
    port = _get_int_value(raw_config, "port", 443)
    id_ = _get_string_value(raw_config, "id", "")
    alter_id = _get_int_value(raw_config, "aid", 0)
    security = _get_string_value(raw_config, "scy", "auto")
    level = 8
    remarks = _get_string_value(raw_config, "ps", "")

    net = _get_string_value(raw_config, "net", "tcp")
    header_type = _get_string_value(raw_config, "type", "")
    host = _get_string_value(raw_config, "host", "")
    path = _get_string_value(raw_config, "path", "")
    tls = _get_string_value(raw_config, "tls", "")
    alpn = _get_string_value(raw_config, "alpn", "")
    fp = _get_string_value(raw_config, "fp", "")

    stream_setting = StreamSettings()
    # 原 Go 中参数顺序略有复用：seed=path, quicSecurity=host, key=path, ...
    sni = populate_transport_settings(
        stream_setting, net, header_type, host, path,
        path, host, path, header_type, path,
    )
    populate_tls_settings(stream_setting, tls, True, sni, fp, alpn, "", "", "")

    outbound = OutboundConfig(
        tag="proxy",
        protocol="vmess",
        settings={
            "vnext": [
                {
                    "address": address,
                    "port": port,
                    "users": [
                        {
                            "id": id_,
                            "alterId": alter_id,
                            "security": security,
                            "level": level,
                        }
                    ],
                }
            ]
        },
        streamSettings=stream_setting,
        mux=MuxConfig(enabled=False, concurrency=8),
    )
    config.outbounds.insert(0, outbound)
    config.remarks = remarks
    return config


def config_to_vmess_url(config: V2RayConfig, outbound: OutboundConfig) -> str:
    settings = outbound.settings.get("vnext")
    if not settings:
        raise ValueError("invalid VMess outbound settings")
    server_info = settings[0]

    address = server_info.get("address")
    if not address:
        raise ValueError("missing address in VMess server info")
    port = int(server_info.get("port", 0))
    users = server_info.get("users")
    if not users:
        raise ValueError("missing users in VMess server info")
    user_info = users[0]
    id_ = user_info.get("id")
    if not id_:
        raise ValueError("missing id in VMess user info")
    alter_id = int(user_info.get("alterId", 0))
    security = user_info.get("security", "auto") or "auto"

    vmess_config = {
        "v": "2",
        "ps": config.remarks,
        "add": address,
        "port": int(port),
        "id": id_,
        "aid": alter_id,
        "scy": security,
        "net": "tcp",
        "type": "none",
        "host": "",
        "path": "",
        "tls": "",
    }

    if outbound.streamSettings:
        ss = outbound.streamSettings
        if ss.network:
            vmess_config["net"] = ss.network
        if ss.security:
            vmess_config["tls"] = ss.security

        if ss.network == "tcp" and ss.tcpSettings:
            header = ss.tcpSettings.get("header", {})
            ht = header.get("type", "")
            vmess_config["type"] = ht
            if ht == "http" and "request" in header:
                req = header["request"]
                path_arr = req.get("path", [])
                if path_arr:
                    vmess_config["path"] = path_arr[0]
                host_arr = req.get("headers", {}).get("Host", [])
                if host_arr:
                    vmess_config["host"] = host_arr[0]
        elif ss.network == "kcp" and ss.kcpSettings:
            ht = ss.kcpSettings.get("header", {}).get("type", "")
            vmess_config["type"] = ht
            seed = ss.kcpSettings.get("seed", "")
            if seed:
                vmess_config["path"] = seed
        elif ss.network == "ws" and ss.wsSettings:
            p = ss.wsSettings.get("path", "")
            if p:
                vmess_config["path"] = p
            h = ss.wsSettings.get("headers", {}).get("Host", "")
            if h:
                vmess_config["host"] = h
        elif ss.network in ("h2", "http") and ss.httpSettings:
            p = ss.httpSettings.get("path", "")
            if p:
                vmess_config["path"] = p
            hosts = ss.httpSettings.get("host", [])
            if hosts:
                vmess_config["host"] = hosts[0]
        elif ss.network == "quic" and ss.quicSettings:
            ht = ss.quicSettings.get("header", {}).get("type", "")
            vmess_config["type"] = ht
            qsec = ss.quicSettings.get("security", "")
            if qsec:
                vmess_config["host"] = qsec
            k = ss.quicSettings.get("key", "")
            if k:
                vmess_config["path"] = k
        elif ss.network == "grpc" and ss.grpcSettings:
            sn = ss.grpcSettings.get("serviceName", "")
            if sn:
                vmess_config["path"] = sn
            if ss.grpcSettings.get("multiMode"):
                vmess_config["type"] = "multi"

        if ss.tlsSettings:
            server_name = ss.tlsSettings.get("serverName", "")
            if server_name:
                vmess_config["host"] = server_name
            alpn = ss.tlsSettings.get("alpn", [])
            if alpn:
                vmess_config["alpn"] = alpn[0]
            fp = ss.tlsSettings.get("fingerprint", "")
            if fp:
                vmess_config["fp"] = fp

    json_data = json.dumps(vmess_config, ensure_ascii=False).encode("utf-8")
    encoded = base64.b64encode(json_data).decode()
    return "vmess://" + encoded
