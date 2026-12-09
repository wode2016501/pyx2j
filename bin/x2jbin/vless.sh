#! /bin/sh
url="vless://02760a90-7bd9-428f-8232-e2f470a776e5@83.141.79.213:443?mode=packet-up&amp;path=%2Fxmpp-websocket%2F&amp;security=reality&amp;encryption=none&amp;pbk=mTQ8wOdfbwu2HaCzdKs2gKjFo1OE8o8vaturCrOpI1c&amp;host=jitsi.cfdatasync.ru&amp;fp=firefox&amp;type=xhttp&amp;sni=jitsi.cfdatasync.ru&amp;sid=84049cca0dcba66b"
test -n "$1" && url="$1"
printf "%0.8s" "$url"|grep "vless://" >/dev/null || exec echo "只支持vless://" >&2
echo "$url" | sed 's/&amp;/\&/g' | awk -F'[@?&]' '
{
    # ---------- 初始化所有变量 ----------
    uuid=""; addr=""; port=""
    type="tcp"; security="none"; encryption="none"; flow=""
    sni=""; fp=""; alpn=""; pbk=""; sid=""; spx=""
    host=""; path="/"; serviceName=""; mode=""
    headerType=""; seed=""; quicSecurity=""; key=""

    # ---------- 提取 UUID 与地址端口 ----------
    sub(/^vless:\/\//, "", $1); uuid=$1
    n = split($2, a, ":"); addr=a[1]; port=a[2]
    # 处理 IPv6 地址（可能含多个冒号）
    if (n > 2) {
        port = a[n]; addr = ""
        for (i=1; i<n; i++) addr = addr (i>1?":":"") a[i]
    }

    # ---------- 解析 query ----------
    for (i=3; i<=NF; i++) {
        if ($i == "") continue
        split($i, kv, "=")
        k=kv[1]; v=kv[2]
        if (k=="type") type=v
        else if (k=="security") security=v
        else if (k=="encryption") encryption=v
        else if (k=="flow") flow=v
        else if (k=="sni") sni=v
        else if (k=="fp") fp=v
        else if (k=="alpn") alpn=v
        else if (k=="pbk") pbk=v
        else if (k=="sid") sid=v
        else if (k=="spx") spx=v
        else if (k=="host") host=v
        else if (k=="path") path=v
        else if (k=="serviceName") serviceName=v
        else if (k=="mode") mode=v
        else if (k=="headerType") headerType=v
        else if (k=="seed") seed=v
        else if (k=="quicSecurity") quicSecurity=v
        else if (k=="key") key=v
    }

    # URL 解码（处理 %2F 等）
    gsub(/%2F/, "/", path);
    gsub(/%3A/, ":", host)
    gsub(/%2F/, "/", spx)
    gsub(/%20/, " ", remark)
    # ---------- 输出 settings ----------
    print "\"outbounds\": ["
    print "  {"
    print "    \"tag\": \"proxy\","
    print "    \"protocol\": \"vless\","
    print "    \"settings\": {"
    print "      \"vnext\": ["
    print "        {"
    printf "          \"address\": \"%s\",\n", addr
    printf "          \"port\": %d,\n", port
    print "          \"users\": ["
    print "            {"
    printf "              \"id\": \"%s\",\n", uuid
    printf "              \"encryption\": \"%s\"", encryption
    if (flow != "") printf ",\n              \"flow\": \"%s\"", flow
    print ""
    print "            }"
    print "          ]"
    print "        }"
    print "      ]"
    print "    },"

    # ---------- streamSettings ----------
    print "    \"streamSettings\": {"
    printf "      \"network\": \"%s\",\n", type
    printf "      \"security\": \"%s\"", security

    # ---- 传输层子对象 ----
    if (type == "ws") {
        print ","
        print "      \"wsSettings\": {"
        printf "        \"path\": \"%s\"", path
        if (host != "") printf ",\n        \"host\": \"%s\"\n", host
        else print ""
        print "      }"
    } else if (type == "tcp" && headerType == "http") {
        print ","
        print "      \"tcpSettings\": {"
        print "        \"header\": {"
        printf "          \"type\": \"%s\"\n", headerType
        print "        }"
        print "      }"
    } else if (type == "grpc") {
        print ","
        print "      \"grpcSettings\": {"
        printf "        \"serviceName\": \"%s\"", serviceName
        if (mode == "multi") printf ",\n        \"multiMode\": true"
        print ""
        print "      }"
    } else if (type == "kcp") {
        print ","
        print "      \"kcpSettings\": {"
        printf "        \"header\": { \"type\": \"%s\" }", (headerType==""?"none":headerType)
        if (seed != "") printf ",\n        \"seed\": \"%s\"", seed
        print ""
        print "      }"
    } else if (type == "quic") {
        print ","
        print "      \"quicSettings\": {"
        printf "        \"security\": \"%s\",\n", quicSecurity
        printf "        \"key\": \"%s\",\n", key
        printf "        \"header\": { \"type\": \"%s\" }\n", (headerType==""?"none":headerType)
        print "      }"
    } else if (type == "httpupgrade") {
        print ","
        print "      \"httpupgradeSettings\": {"
        printf "        \"host\": \"%s\",\n", host
        printf "        \"path\": \"%s\"\n", path
        print "      }"
    } else if (type == "xhttp") {
        print ","
        print "      \"xhttpSettings\": {"
        printf "        \"host\": \"%s\",\n", host
        printf "        \"path\": \"%s\",\n", path
        printf "        \"mode\": \"%s\"\n", (mode==""?"auto":mode)
        print "      }"
    }

    # ---- 安全层子对象 ----
    if (security == "tls") {
        print ","
        print "      \"tlsSettings\": {"
        printf "        \"serverName\": \"%s\"", (sni!=""?sni:host)
        if (alpn != "") printf ",\n        \"alpn\": [\"%s\"]", alpn
        if (fp != "") printf ",\n        \"fingerprint\": \"%s\"", fp
        print ""
        print "      }"
    } else if (security == "reality") {
        print ","
        print "      \"realitySettings\": {"
        printf "        \"serverName\": \"%s\",\n", (sni!=""?sni:host)
        printf "        \"fingerprint\": \"%s\",\n", (fp!=""?fp:"chrome")
        printf "        \"password\": \"%s\",\n", pbk
        printf "        \"shortId\": \"%s\"", sid
        if (spx != "") printf ",\n        \"spiderX\": \"%s\"", spx
        print ""
        print "      }"
    }

    # ---------- 闭合 streamSettings、mux、outbound ----------
    print "    },"
    print "    \"mux\": {"
    print "      \"enabled\": false,"
    print "      \"concurrency\": 8"
    print "    }"
    print "  }"
    print "]"
}'