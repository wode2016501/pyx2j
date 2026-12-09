"""协议误标识别与修复插件

背景：
  部分分享站点/订阅会把 VLESS（尤其是 Reality + Vision）节点错误地标成 ss://，
  导致 SS 解析器把 UUID 当 base64 解码失败，静默生成 method="none" 的无效配置。

本插件在 parse_v2ray_url 之前介入，做两件事：
  1. HTML 实体还原（&amp; -> &）
  2. 特征探测：ss:// + UUID userinfo + VLESS 特征参数 -> vless://
"""

import html
import re
import urllib.parse
from typing import Optional

# UUID v4 格式
_UUID_RE = re.compile(
    r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-"
    r"[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
)

# VLESS 专属特征参数（出现任意一个即高度怀疑是 VLESS）
_VLESS_MARKERS = ("encryption", "pbk", "sid", "flow", "spx")

# 这些 flow 值只属于 VLESS（xtls-rprx-vision / xtls-rprx-vision-udp443）
_VLESS_FLOW_RE = re.compile(r"^(xtls-rprx-vision|xtls-rprx-vision-udp443)$")


def normalize_html_entities(url: str) -> str:
    """还原 &amp; &lt; &gt; 等 HTML 实体"""
    return html.unescape(url)


def is_uuid(s: str) -> bool:
    return bool(_UUID_RE.match(s))


def looks_like_mislabeled_vless(url: str) -> bool:
    """判断一个 ss:// 链接是否其实是 VLESS"""
    if not url.startswith("ss://"):
        return False

    parsed = urllib.parse.urlsplit(url)

    # 1) userinfo 必须是 UUID
    userinfo = parsed.username or ""
    # ss 链接可能 userinfo 里带 :password，取冒号前
    if ":" in userinfo:
        userinfo = userinfo.split(":", 1)[0]
    if not is_uuid(userinfo):
        return False

    # 2) query 里出现 VLESS 专属特征
    query = urllib.parse.parse_qs(parsed.query)

    if "encryption" in query:
        return True
    if "pbk" in query or "sid" in query or "spx" in query:
        return True
    if "flow" in query:
        flow = query["flow"][0] if query["flow"] else ""
        if _VLESS_FLOW_RE.match(flow):
            return True

    # 3) security=reality 也是强信号
    if query.get("security", [""])[0] == "reality":
        return True

    return False


def fix_protocol(url: str) -> str:
    """入口：归一化 + 协议纠正"""
    url = normalize_html_entities(url)
    if looks_like_mislabeled_vless(url):
        # 只替换 scheme，保留其余部分
        return "vless://" + url[len("ss://"):]
    return url


def explain(url: str) -> Optional[str]:
    """返回修复说明（用于 CLI --explain），未修复则返回 None"""
    original = url
    url = normalize_html_entities(url)
    notes = []

    if url != original:
        notes.append("已还原 HTML 实体（&amp; -> &）")

    if looks_like_mislabeled_vless(url):
        notes.append("检测到 ss:// 前缀 + UUID userinfo + VLESS 特征参数，已纠正为 vless://")
        return "；".join(notes) + f"\n  修复后: {fix_protocol(original)}"

    return "；".join(notes) if notes else None
