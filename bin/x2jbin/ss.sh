#!/bin/sh
url='ss://YWVzLTI1Ni1nY206cGFzc3dvcmQ=@1.2.3.4:8388?plugin=obfs-local%3Bobfs%3Dhttp%3Bobfs-host%3Dexample.com#MySS'
test -n "$1" && url="$1"
printf "%0.5s" "$url"|grep "ss://" >/dev/null || exec echo "ss://" >&2
echo "$url" | sed 's/&amp;/\&/g' | awk -F'[@?&]' '
{
    # ---------- 初始化所有变量 ----------
    method=""; password=""; addr=""; port=8388
    plugin=""; plugin_opts=""; remark=""
    b64_userinfo=""; hostpart=""

    # ---------- 提取 fragment（备注） ----------
    full=$0
    if (match(full, /#[^#]*$/)) {
        remark = substr(full, RSTART+1)
        gsub(/%20/, " ", remark); gsub(/%2F/, "/", remark)
    }

    # ---------- 分离 @ 前后 ----------
    # $1 形如 ss://BASE64 或 ss://method:password
    sub(/^ss:\/\//, "", $1)
    b64_userinfo = $1
    hostpart = $2

    # ---------- 解析 host:port（支持 IPv6） ----------
    n = split(hostpart, hp, ":")
    addr = hp[1]
    port = hp[2]
    if (n > 2) {
        port = hp[n]; addr = ""
        for (i=1; i<n; i++) addr = addr (i>1?":":"") hp[i]
    }

    # ---------- 解析 userinfo：base64(method:password) ----------
    # 先补 padding
    while (length(b64_userinfo) % 4 > 0) b64_userinfo = b64_userinfo "="
    # 用 tr 无法在 awk 内直接解码，依赖 gawk 的 strtonum 替代方案：
    # 这里用系统命令 base64 -d 更稳妥，见下方最终输出版本
    cmd = "printf %s " b64_userinfo " | base64 -d 2>/dev/null"
    cmd | getline decoded; close(cmd)
    if (index(decoded, ":") > 0) {
        m = index(decoded, ":")
        method = substr(decoded, 1, m-1)
        password = substr(decoded, m+1)
    }

    # ---------- 解析 query 参数 ----------
    for (i=3; i<=NF; i++) {
        if ($i == "") continue
        split($i, kv, "=")
        k=kv[1]; v=kv[2]
        if (k=="plugin") plugin=v
        else if (k=="plugin_opts") plugin_opts=v
    }

    # plugin 内联 opts 拆分：obfs-local;obfs=http;obfs-host=...
    if (plugin != "" && index(plugin, ";") > 0) {
        n = split(plugin, pp, ";")
        plugin = pp[1]
        opts = ""
        for (i=2; i<=n; i++) opts = opts (opts!=""?";":"") pp[i]
        if (plugin_opts == "") plugin_opts = opts
    }

    # URL 解码 plugin/opts
    gsub(/%3B/, ";", plugin_opts); gsub(/%3D/, "=", plugin_opts)
    gsub(/%2F/, "/", plugin_opts); gsub(/%20/, " ", plugin_opts)

    # ---------- 输出 JSON ----------
    print "\"outbounds\": ["
    print "  {"
    print "    \"tag\": \"proxy\","
    print "    \"protocol\": \"shadowsocks\","
    print "    \"settings\": {"
    print "      \"servers\": ["
    print "        {"
    printf "          \"address\": \"%s\",\n", addr
    printf "          \"port\": %d,\n", port
    printf "          \"method\": \"%s\",\n", method
    printf "          \"password\": \"%s\"", password
    if (plugin != "") {
        printf ",\n          \"plugin\": \"%s\",\n", plugin
        printf "          \"pluginOpts\": \"%s\"", plugin_opts
    }
    print ""
    print "        }"
    print "      ]"
    print "    },"
    print "    \"mux\": { \"enabled\": false, \"concurrency\": 8 }"
    print "  }"
    print "]"
}'