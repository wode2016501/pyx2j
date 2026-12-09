#!/bin/sh
url='hysteria2://HowdyHysteria2023w0W@51.15.19.206:8443?insecure=1&obfs=salamander&obfs-password=HysteriaHowdy&sni=t.me&pinSHA256=deadbeef#MyHy2'
test -n "$1" && url="$1"
printf "%0.11s" "$url"|grep "hysteria2:" >/dev/null || exec echo "只支持hysteria2://" >&2
echo "$url" | sed 's/&amp;/\&/g' | awk -F'[@?&]' '
{
    auth=""; addr=""; port=443
    sni=""; insecure=""; obfs=""; obfs_password=""; pin=""
    ech=""

    # fragment
    full=$0
    if (match(full, /#[^#]*$/)) remark=substr(full, RSTART+1); else remark=""

    # userinfo = auth，host:port
    sub(/^(hysteria2|hy2):\/\//, "", $1); auth=$1
    hostpart=$2
    n=split(hostpart, hp, ":")
    addr=hp[1]; port=hp[2]
    if (n>2) { port=hp[n]; addr=""; for (i=1;i<n;i++) addr=addr (i>1?":":"") hp[i] }

    # query
    for (i=3; i<=NF; i++) {
        if ($i=="") continue
        split($i, kv, "="); k=kv[1]; v=kv[2]
        if (k=="sni") sni=v
        else if (k=="insecure") insecure=v
        else if (k=="obfs") obfs=v
        else if (k=="obfs-password") obfs_password=v
        else if (k=="pinSHA256") pin=v
        else if (k=="ech") ech=v
    }

    # URL 解码
    gsub(/%2F/, "/", auth); gsub(/%3A/, ":", auth); gsub(/%20/, " ", auth)

    # ---------- 输出 ----------
    print "\"outbounds\": ["
    print "  {"
    print "    \"tag\": \"proxy\","
    print "    \"protocol\": \"hysteria\","
    print "    \"settings\": {"
    printf "      \"version\": 2,\n      \"address\": \"%s\",\n      \"port\": %d\n", addr, port
    print "    },"
    print "    \"streamSettings\": {"
    print "      \"network\": \"hysteria\","
    print "      \"security\": \"tls\","

    # TLS settings
    print "      \"tlsSettings\": {"
    printf "        \"serverName\": \"%s\"", (sni!=""?sni:addr)
    if (pin != "") printf ",\n        \"pinnedPeerCertSha256\": \"%s\"", pin
    if (ech != "") printf ",\n        \"echConfigList\": \"%s\"", ech
    print ""
    print "      },"

    # hysteriaSettings
    print "      \"hysteriaSettings\": {"
    printf "        \"version\": 2,\n        \"auth\": \"%s\"\n", auth
    print "      }"

    # finalmask（Salamander）
    if (obfs != "" && obfs_password != "") {
        print "      ,\"finalmask\": {"
        print "        \"udp\": ["
        print "          {"
        printf "            \"type\": \"%s\",\n", obfs
        printf "            \"settings\": { \"password\": \"%s\" }\n", obfs_password
        print "          }"
        print "        ]"
        print "      }"
    }

    print "    },"
    print "    \"mux\": { \"enabled\": false, \"concurrency\": 8 }"
    print "  }"
    print "]"
}'