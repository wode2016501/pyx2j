#!/bin/sh
url='vmess://eyJ2IjoiMiIsInBzIjoiTXlWTSIsImFkZCI6ImV4YW1wbGUuY29tIiwicG9ydCI6NDQzLCJpZCI6InV1aWQtaGVyZSIsImFpZCI6MCwic2N5IjoiYXV0byIsIm5ldCI6IndzIiwidHlwZSI6Im5vbmUiLCJob3N0IjoiZXhhbXBsZS5jb20iLCJwYXRoIjoiL3BhdGgiLCJ0bHMiOiJ0bHMiLCJzbmkiOiJleGFtcGxlLmNvbSIsImFscG4iOiJoMiIsImZwIjoiY2hyb21lIn0='
test -n "$1" && url="$1"
printf "%0.11s" "$url"|grep "vmess://" >/dev/null || exec echo "[-] 只支持vmess://" >&2
# 去掉前缀，补 padding，base64 解码
raw=$(printf '%s' "$url" | sed 's#^vmess://##')
pad=$(( 4 - ${#raw} % 4 ))
[ "$pad" -lt 4 ] && raw="$raw$(printf '=%.0s' $(seq 1 $pad))"
json=$(printf '%s' "$raw" | base64 -d ) 
if test -n "$json" ;then
	:
else
	exec echo "[-] base64解码错误" >&2
	exit 1
fi	
echo "$json" |tr -d ' '|sed 's/:,/:"",/g'| awk '
BEGIN { FS="\"" }
{
    # 提取 key:value 对
    for (i=2; i<=NF; i+=2) {
        key=$i; val=$(i+2)
        if (key=="add") addr=val
        else if (key=="port") port=val
        else if (key=="id") id=val
        else if (key=="aid") aid=val
        else if (key=="scy") scy=val
        else if (key=="net") net=val
        else if (key=="type") headerType=val
        else if (key=="host") host=val
        else if (key=="path") path=val
        else if (key=="tls") tls=val
        else if (key=="sni") sni=val
        else if (key=="alpn") alpn=val
        else if (key=="fp") fp=val
        else if (key=="ps") remark=val
    }

    # 默认值
    if (port=="") port=443
    if (aid=="") aid=0
    if (scy=="") scy="auto"
    if (net=="") net="tcp"
    if (path=="") path="/"

    # ---------- 输出 ----------
    print "\"outbounds\": ["
    print "  {"
    print "    \"tag\": \"proxy\","
    print "    \"protocol\": \"vmess\","
    print "    \"settings\": {"
    print "      \"vnext\": ["
    print "        {"
    printf "          \"address\": \"%s\",\n          \"port\": %d,\n", addr, port
    print "          \"users\": ["
    print "            {"
    printf "              \"id\": \"%s\",\n              \"alterId\": %d,\n              \"security\": \"%s\"\n", id, aid, scy
    print "            }"
    print "          ]"
    print "        }"
    print "      ]"
    print "    },"
    print "    \"streamSettings\": {"
    printf "      \"network\": \"%s\"", net

    if (tls != "" && tls != "none") printf ",\n      \"security\": \"%s\"", tls
    else printf ",\n      \"security\": \"none\""

    # 传输层
    if (net == "ws") {
        print ","
        print "      \"wsSettings\": {"
        printf "        \"path\": \"%s\"", path
        if (host != "") printf ",\n        \"host\": \"%s\"\n", host
        else print ""
        print "      }"
    } else if (net == "grpc") {
        print ","
        print "      \"grpcSettings\": {"
        printf "        \"serviceName\": \"%s\"", path
        if (headerType == "multi") printf ",\n        \"multiMode\": true"
        print ""
        print "      }"
    } else if (net == "tcp" && headerType == "http") {
        print ","
        print "      \"tcpSettings\": { \"header\": { \"type\": \"http\" } }"
    } else if (net == "h2" || net == "http") {
        print ","
        print "      \"httpSettings\": {"
        printf "        \"path\": \"%s\"", path
        if (host != "") printf ",\n        \"host\": [\"%s\"]\n", host
        else print ""
        print "      }"
    } else if (net == "kcp") {
        print ","
        print "      \"kcpSettings\": {"
        printf "        \"header\": { \"type\": \"%s\" },", (headerType==""?"none":headerType)
        printf "\n        \"seed\": \"%s\"\n", path
        print "      }"
    } else if (net == "quic") {
        print ","
        print "      \"quicSettings\": {"
        printf "        \"security\": \"%s\",\n        \"key\": \"%s\",\n", host, path
        printf "        \"header\": { \"type\": \"%s\" }\n", (headerType==""?"none":headerType)
        print "      }"
    }

    # TLS 细节
    if (tls != "" && tls != "none") {
        print ","
        print "      \"tlsSettings\": {"
        printf "        \"serverName\": \"%s\"", (sni!=""?sni:host)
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
