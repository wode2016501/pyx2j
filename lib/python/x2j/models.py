"""对应 pira/x2j/models 包"""

from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional


@dataclass
class LogConfig:
    access: str = ""
    error: str = ""
    logLevel: str = "error"
    DNSLog: bool = False


@dataclass
class InboundConfig:
    tag: str = ""
    port: int = 0
    protocol: str = ""
    listen: str = ""
    settings: Dict[str, Any] = field(default_factory=dict)


@dataclass
class MuxConfig:
    enabled: bool = False
    concurrency: int = 8


@dataclass
class StreamSettings:
    network: str = ""
    security: str = ""
    tcpSettings: Optional[Dict[str, Any]] = None
    kcpSettings: Optional[Dict[str, Any]] = None
    wsSettings: Optional[Dict[str, Any]] = None
    httpSettings: Optional[Dict[str, Any]] = None
    quicSettings: Optional[Dict[str, Any]] = None
    grpcSettings: Optional[Dict[str, Any]] = None
    xhttpSettings: Optional[Dict[str, Any]] = None
    httpupgradeSettings: Optional[Dict[str, Any]] = None
    tlsSettings: Optional[Dict[str, Any]] = None
    realitySettings: Optional[Dict[str, Any]] = None
    hysteriaSettings: Optional[Dict[str, Any]] = None   # 新增
    finalmask: Optional[Dict[str, Any]] = None          # 新增


@dataclass
class OutboundConfig:
    tag: str = ""
    protocol: str = ""
    settings: Dict[str, Any] = field(default_factory=dict)
    streamSettings: Optional[StreamSettings] = None
    mux: Optional[MuxConfig] = None


@dataclass
class DNSConfig:
    servers: List[str] = field(default_factory=list)


@dataclass
class RoutingConfig:
    domainStrategy: str = "UseIp"
    rules: List[Any] = field(default_factory=list)
    balancers: List[Any] = field(default_factory=list)


@dataclass
class V2RayConfig:
    log: LogConfig = field(default_factory=LogConfig)
    inbounds: List[InboundConfig] = field(default_factory=list)
    outbounds: List[OutboundConfig] = field(default_factory=list)
    dns: DNSConfig = field(default_factory=DNSConfig)
    routing: RoutingConfig = field(default_factory=RoutingConfig)
    remarks: str = ""

    def to_dict(self) -> Dict[str, Any]:
        """将 dataclass 递归转换为 dict，用于 JSON 序列化"""
        return _to_dict(self)


def _to_dict(obj: Any) -> Any:
    if obj is None:
        return None
    if isinstance(obj, (str, int, float, bool)):
        return obj
    if isinstance(obj, list):
        return [_to_dict(i) for i in obj]
    if isinstance(obj, dict):
        return {k: _to_dict(v) for k, v in obj.items()}
    if hasattr(obj, "__dataclass_fields__"):
        result: Dict[str, Any] = {}
        for f in obj.__dataclass_fields__:
            v = getattr(obj, f)
            # 与原 Go 的 json tag 一致：omitempty 效果 + 名字映射
            if v is None:
                continue
            if v == [] and f in ("rules", "balancers", "servers"):
                # 保留空列表（原 Go 中 DNS.servers 始终输出）
                if f == "servers":
                    result[f] = []
                continue
            result[f] = _to_dict(v)
        return result
    return obj
