#! /bin/env python
import argparse
import base64
import binascii
import json
import sys

from models import V2RayConfig, _to_dict
from url_utils import parse_v2ray_url, config_to_v2ray_url
from protocol_fixer import fix_protocol, explain as explain_fix   # 新增


def main() -> None:
    parser = argparse.ArgumentParser(
        description="V2Ray URL / JSON converter (Python port of x2j)"
    )
    parser.add_argument("-u", dest="v2ray_url", default="", help="V2Ray URL to convert")
    parser.add_argument("-ub64", dest="url_b64", default="", help="Base64-encoded V2Ray URL to convert")
    parser.add_argument("-j", dest="json_file", default="", help="JSON file to convert to URL")
    parser.add_argument("-jb64", dest="json_b64", default="", help="Base64-encoded JSON to convert to URL")
    parser.add_argument("-o", dest="output", default="", help="Output JSON file path (optional)")
    parser.add_argument("-c", dest="console", action="store_true", help="Show JSON in console")
    parser.add_argument("-p", dest="port", type=int, default=1080, help="Custom port for inbound proxy (default: 1080)")
    parser.add_argument("-d", dest="dns", default="", help="Custom DNS servers (comma-separated)")
    parser.add_argument("-r", dest="remarks", default="", help="Remarks/Comments for the configuration")
    # 新增
    parser.add_argument("--explain", action="store_true", help="打印协议修复说明到 stderr")

    args = parser.parse_args()

    if not (args.v2ray_url or args.url_b64 or args.json_file or args.json_b64):
        print("Error: Either V2Ray URL, base64-encoded URL, JSON file, or base64-encoded JSON is required", file=sys.stderr)
        parser.print_help()
        sys.exit(1)

    # ---------- base64 URL -> JSON ----------
    if args.url_b64:
        try:
            decoded_url = base64.b64decode(args.url_b64).decode("utf-8")
        except (binascii.Error, UnicodeDecodeError) as e:
            print(f"Error decoding base64 URL: {e}", file=sys.stderr)
            sys.exit(1)

        _maybe_explain(decoded_url, args)
        try:
            config = parse_v2ray_url(decoded_url)
        except Exception as e:
            print(f"Error parsing URL: {e}", file=sys.stderr)
            sys.exit(1)

        _apply_overrides(config, args)
        _emit_json(config, args)
        return

    # ---------- base64 JSON -> URL ----------
    if args.json_b64:
        try:
            json_data = base64.b64decode(args.json_b64).decode("utf-8")
        except (binascii.Error, UnicodeDecodeError) as e:
            print(f"Error decoding base64 JSON: {e}", file=sys.stderr)
            sys.exit(1)

        try:
            config = json.loads(json_data)
        except json.JSONDecodeError as e:
            print(f"Error parsing JSON: {e}", file=sys.stderr)
            sys.exit(1)

        _convert_json_to_url(config)
        return

    # ---------- JSON file -> URL ----------
    if args.json_file:
        try:
            with open(args.json_file, "r", encoding="utf-8") as f:
                config = json.load(f)
        except (OSError, json.JSONDecodeError) as e:
            print(f"Error reading JSON file: {e}", file=sys.stderr)
            sys.exit(1)

        _convert_json_to_url(config)
        return

    # ---------- URL -> JSON ----------
    _maybe_explain(args.v2ray_url, args)
    try:
        config = parse_v2ray_url(args.v2ray_url)
    except Exception as e:
        print(f"Error parsing URL: {e}", file=sys.stderr)
        sys.exit(1)

    _apply_overrides(config, args)
    _emit_json(config, args)


def _maybe_explain(url: str, args: argparse.Namespace) -> None:
    """--explain 时打印修复信息到 stderr（不污染 stdout 的 JSON）"""
    if not args.explain:
        return
    note = explain_fix(url)
    if note:
        print(f"[protocol_fixer] {note}", file=sys.stderr)


# 以下 _apply_overrides / _emit_json / _convert_json_to_url / _dict_to_config 保持不变


def _apply_overrides(config: V2RayConfig, args: argparse.Namespace) -> None:
    """应用 -p / -d / -r 覆盖"""
    if args.port != 1080:
        for inbound in config.inbounds:
            if inbound.tag == "in_proxy":
                inbound.port = args.port
                break

    if args.dns:
        if args.dns in ('""', "''"):
            config.dns.servers = []
        else:
            config.dns.servers = [s.strip() for s in args.dns.split(",")]

    if args.remarks:
        config.remarks = args.remarks


def _emit_json(config: V2RayConfig, args: argparse.Namespace) -> None:
    json_str = json.dumps(config.to_dict(), ensure_ascii=False, indent=2)
    if args.console or not args.output:
        print(json_str)
    if args.output:
        try:
            with open(args.output, "w", encoding="utf-8") as f:
                f.write(json_str)
            print(f"Configuration saved to {args.output}")
        except OSError as e:
            print(f"Error writing to file: {e}", file=sys.stderr)
            sys.exit(1)


def _convert_json_to_url(raw_config: dict) -> None:
    """从 dict 构造 V2RayConfig 并转为 URL"""
    config = _dict_to_config(raw_config)
    try:
        url = config_to_v2ray_url(config)
    except Exception as e:
        print(f"Error converting config to URL: {e}", file=sys.stderr)
        sys.exit(1)
    print(url)


def _dict_to_config(d: dict) -> V2RayConfig:
    """手动反序列化，避免 dataclass asdict 的严格类型问题"""
    from models import (
        LogConfig, InboundConfig, OutboundConfig, DNSConfig,
        RoutingConfig, StreamSettings, MuxConfig,
    )

    config = V2RayConfig()
    config.remarks = d.get("remarks", "")

    log_d = d.get("log", {})
    config.log = LogConfig(
        access=log_d.get("access", ""),
        error=log_d.get("error", ""),
        logLevel=log_d.get("logLevel", "error"),
        DNSLog=log_d.get("DNSLog", False),
    )

    config.inbounds = [
        InboundConfig(
            tag=i.get("tag", ""),
            port=int(i.get("port", 0)),
            protocol=i.get("protocol", ""),
            listen=i.get("listen", ""),
            settings=i.get("settings", {}),
        )
        for i in d.get("inbounds", [])
    ]

    config.outbounds = []
    for o in d.get("outbounds", []):
        ss = None
        ss_d = o.get("streamSettings")
        if ss_d is not None:
            ss = StreamSettings(
                network=ss_d.get("network", ""),
                security=ss_d.get("security", ""),
                tcpSettings=ss_d.get("tcpSettings"),
                kcpSettings=ss_d.get("kcpSettings"),
                wsSettings=ss_d.get("wsSettings"),
                httpSettings=ss_d.get("httpSettings"),
                quicSettings=ss_d.get("quicSettings"),
                grpcSettings=ss_d.get("grpcSettings"),
                xhttpSettings=ss_d.get("xhttpSettings"),
                httpupgradeSettings=ss_d.get("httpupgradeSettings"),
                tlsSettings=ss_d.get("tlsSettings"),
                realitySettings=ss_d.get("realitySettings"),
            )
        mux = None
        mux_d = o.get("mux")
        if mux_d is not None:
            mux = MuxConfig(
                enabled=mux_d.get("enabled", False),
                concurrency=int(mux_d.get("concurrency", 8)),
            )
        config.outbounds.append(
            OutboundConfig(
                tag=o.get("tag", ""),
                protocol=o.get("protocol", ""),
                settings=o.get("settings", {}),
                streamSettings=ss,
                mux=mux,
            )
        )

    dns_d = d.get("dns", {})
    config.dns = DNSConfig(servers=dns_d.get("servers", []))

    routing_d = d.get("routing", {})
    config.routing = RoutingConfig(
        domainStrategy=routing_d.get("domainStrategy", "UseIp"),
        rules=routing_d.get("rules", []),
        balancers=routing_d.get("balancers", []),
    )

    return config
if __name__ == "__main__":
    main()

