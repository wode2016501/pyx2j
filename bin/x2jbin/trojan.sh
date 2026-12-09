#!/bin/sh
url='trojan://mypassword@example.com:443?security=tls&sni=example.com&type=ws&host=example.com&path=%2Fws&fp=chrome&alpn=h2#MyTrojan'
test -n "$1" && url="$1"
printf "%0.11s" "$url"|grep "trojan://" >/dev/null || exec echo "只支持trojan://" >&2
echo "$url" | sed 's/&amp;/\&/g' | awk -F'[@?&]' '
{
    password=""; addr=""; port=443
    type="tcp"; security="tls"; sni=""; host=""; path="/"
    flow=""; fp=""; alpn=""; serviceName=""; mode=""
    headerType=""; seed=""; quicSecurity=""; key=""

    # fragment
    full=$0
    if (match(full, /#[^#]*$/)) remark=substr(full, RSTART+1); else remark=""

    # userinfo = password，host:port
    sub(/^trojan:\/\//, "", $1); password=$1
    hostpart=$2
    n=split(hostpart, hp, ":")
    addr=hp[1]; port=hp[2]
    if (n>2) { port=hp[n]; addr=""; for (i=1;i<n;i++) addr=addr (i>1?":":"") hp[i] }

    # query
    for (i=3; i<=NF; i++) {
        if ($i=="") continue
        split($i, kv, "="); k=kv[1]; v=kv[2]
        if (k=="type") type=v
        else if (k=="security") security=v
        else if (k=="sni") sni=v
        else if (k=="host") host=v
        else if (k=="path") path=v
        else if (k=="flow") flow=v
        else if (k=="fp") fp=v
        else if (k=="alpn") alpn=v
        else if (k=="serviceName") serviceName=v
        else if (k=="mode") mode=v
        else if (k=="headerType") headerType=v
        else if (k=="seed") seed=v
        else if (k=="quicSecurity") quicSecurity=v
        else if (k=="key") key=v
    }

    # URL 解码
    gsub(/%2F/, "/", path); 
    gsub(/%3A/, ":", host); 
    gsub(/%2F/, "/", host)
    gsub(/%20/, " ", path)

    # ---------- 输出 ----------
    print "\"outbounds\": ["
    print "  {"
    print "    \"tag\": \"proxy\","
    print "    \"protocol\": \"trojan\","
    print "    \"settings\": {"
    print "      \"servers\": ["
    print "        {"
    printf "          \"address\": \"%s\",\n          \"port\": %d,\n          \"password\": \"%s\"", addr, port, password
    if (flow != "") printf ",\n          \"flow\": \"%s\"", flow
    print ""
    print "        }"
    print "      ]"
    print "    },"
    print "    \"streamSettings\": {"
    printf "      \"network\": \"%s\",\n", type
    printf "      \"security\": \"%s\"", security

    # ---- 传输层 ----
    if (type == "ws") {
        print ","
        print "      \"wsSettings\": {"
        printf "        \"path\": \"%s\"", path
        if (host != "") printf ",\n        \"host\": \"%s\"\n", host
        else print ""
        print "      }"
    } else if (type == "grpc") {
        print ","
        print "      \"grpcSettings\": {"
        printf "        \"serviceName\": \"%s\"", serviceName
        if (mode == "multi") printf ",\n        \"multiMode\": true"
        print ""
        print "      }"
    } else if (type == "tcp" && headerType == "http") {
        print ","
        print "      \"tcpSettings\": { \"header\": { \"type\": \"http\" } }"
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
        printf "        \"security\": \"%s\",\n        \"key\": \"%s\",\n", quicSecurity, key
        printf "        \"header\": { \"type\": \"%s\" }\n", (headerType==""?"none":headerType)
        print "      }"
    }

    # ---- 安全层 ----
    if (security == "tls") {
        print ","
        print "      \"tlsSettings\": {"
        printf "        \"serverName\": \"%s\"", (sni!=""?sni:(host!=""?host:addr))
        if (alpn != "") printf ",\n        \"alpn\": [\"%s\"]", alpn
        if (fp != "") printf ",\n        \"fingerprint\": \"%s\"", fp
        print ""
        print "      }"
    }

    print "    },"
    print "    \"mux\": { \"enabled\": false, \"concurrency\": 8 }"
    print "  }"
    print "]"
}'