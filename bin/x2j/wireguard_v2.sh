#!/bin/sh
# wireguard_v2.sh - WireGuard URI -> Xray outbound (含 finalmask.udp noise)

url='wireguard://qO6m%2BpxSH677ETSmqykciE7MQ7rp0Jw8qJHS%2BUh7Gj3k%3D@162.159.195.166:878?publickey=bmXOC%2BF1FxEMF9dyiK2H5%2F1SUtzH0JuVo51h2wPfgyo%3D&address=172.16.0.2%2F32&reserved=111%2C162%2C171&keepalive=5&mtu=1280&wnoise=quic&wpayloadsize=1-8&wnoisedelay=1-3&wnoisecount=15#WG-Node'
test -n "$1" && url="$1"
printf "%0.15s" "$url"|grep "wireguard://" >/dev/null || exec echo "[-] 只支持wireguard://" >&2
echo "$url" | sed 's/&amp;/\&/g' | awk -F'[@?&]' '
# ---------- URL 解码函数 ----------
function hex2dec(h,   i,v,d,s) {
    v=0; s="0123456789ABCDEF"; h=toupper(h)
    for (i=1; i<=length(h); i++) { d=index(s, substr(h,i,1))-1; if (d<0) return -1; v=v*16+d }
    return v
}
function urldecode(s,   i,c,n,out) {
    out=""
    for (i=1; i<=length(s); i++) {
        c=substr(s,i,1)
        if (c=="%") { n=hex2dec(substr(s,i+1,2)); if (n>=0) { out=out sprintf("%c",n); i+=2 } else out=out c }
        else out=out c
    }
    return out
}

BEGIN { FS="[@?&]" }

{
    # ---------- 初始化全部变量 ----------
    secretKey=""; addr=""; port=51820
    publicKey=""; preSharedKey=""
    address_list=""; reserved=""; mtu=""; keepAlive=""; domainStrategy=""
    wnoise=""; wpayloadsize=""; wnoisedelay=""; wnoisecount=""

    # 提取私钥和 host:port
    sub(/^wireguard:\/\//, "", $1)
    secretKey = urldecode($1)

    hostpart = $2
    n = split(hostpart, hp, ":")
    addr = hp[1]; port = (n >= 2) ? hp[2] : 51820
    if (n > 2) { port=hp[n]; addr=""; for(i=1;i<n;i++) addr=addr (i>1?":":"") hp[i] }
    gsub(/^\[|\]$/, "", addr)

    # 解析 query 参数
    for (i=3; i<=NF; i++) {
        if ($i == "") continue
        split($i, kv, "=")
        k = kv[1]; v = urldecode(kv[2])
        if (k == "publickey" || k == "pubkey")  publicKey = v
        else if (k == "presharedkey")           preSharedKey = v
        else if (k == "address")                address_list = v
        else if (k == "reserved")               reserved = v
        else if (k == "mtu")                    mtu = v
        else if (k == "keepalive")              keepAlive = v
        else if (k == "domainStrategy")         domainStrategy = v
        else if (k == "wnoise")                 wnoise = v
        else if (k == "wpayloadsize")           wpayloadsize = v
        else if (k == "wnoisedelay")            wnoisedelay = v
        else if (k == "wnoisecount")            wnoisecount = v
    }

    # ---------- 输出 Xray wireguard 出站 ----------
    print "\"outbounds\": ["
    print "  {"
    print "    \"tag\": \"proxy\","
    print "    \"protocol\": \"wireguard\","
    print "    \"settings\": {"
    printf "      \"secretKey\": \"%s\",\n", secretKey

    if (address_list != "") {
        naddr = split(address_list, ad, ",")
        printf "      \"address\": ["
        for (j=1; j<=naddr; j++) {
            gsub(/^[ \t]+|[ \t]+$/, "", ad[j])
            printf "%s\"%s\"", (j>1?", ":""), ad[j]
        }
        print "],"
    }

    print "      \"peers\": ["
    print "        {"
    printf "          \"endpoint\": \"%s:%d\"", addr, port
    if (publicKey != "") printf ",\n          \"publicKey\": \"%s\"", publicKey
    if (preSharedKey != "") printf ",\n          \"preSharedKey\": \"%s\"", preSharedKey
    if (keepAlive != "") printf ",\n          \"keepAlive\": %d", keepAlive
    print ""
    print "        }"
    print "      ],"

    if (reserved != "") {
        nr = split(reserved, rv, ",")
        printf "      \"reserved\": ["
        for (j=1; j<=nr; j++) {
            gsub(/^[ \t]+|[ \t]+$/, "", rv[j])
            printf "%s%d", (j>1?", ":""), rv[j]
        }
        print "],"
    }
    if (mtu != "")             printf "      \"mtu\": %d,\n", mtu
    if (domainStrategy != "")  printf "      \"domainStrategy\": \"%s\",\n", domainStrategy

    # 末尾兜底字段（无尾随逗号）
    print "      \"noKernelTun\": false"
    print "    },"

    # ---------- finalmask.udp (noise) ----------
    if (wnoise != "") {
        # wnoisecount 决定生成几个 noise 条目，默认 1
        cnt = (wnoisecount != "" && wnoisecount+0 > 0) ? wnoisecount+0 : 1

        print "    \"streamSettings\": {"
        print "      \"finalmask\": {"
        print "        \"udp\": ["
        print "          {"
        print "            \"type\": \"noise\","
        print "            \"settings\": {"
        # 如果 wnoise 是 reset 之类的语义可以在这里处理，目前默认 30-60
        print "              \"reset\": \"30-60\","
        print "              \"noise\": ["
        for (c=1; c<=cnt; c++) {
            printf "                {"
            first = 1
            if (wpayloadsize != "") { printf "%s\"rand\": \"%s\"", (first?"":", "), wpayloadsize; first=0 }
            if (wnoisedelay != "")  { printf "%s\"delay\": \"%s\"", (first?"":", "), wnoisedelay;  first=0 }
            # randRange 可选，默认 0-255，这里不显式输出
            printf "}%s\n", (c<cnt?",":"")
        }
        print "              ]"
        print "            }"
        print "          }"
        print "        ]"
        print "      }"
        print "    },"

        # 因为前面 settings 的 } 已经带了逗号，这里直接输出 mux
        print "    \"mux\": { \"enabled\": false, \"concurrency\": 8 }"
    } else {
        # 没有 noise，则没有 streamSettings，settings 后直接接 mux
        print "    \"mux\": { \"enabled\": false, \"concurrency\": 8 }"
    }

    print "  }"
    print "]"
}'