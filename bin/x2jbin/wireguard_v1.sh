#!/bin/sh
# wireguard.sh - WireGuard URI -> Xray outbound JSON
# 覆盖变量：私钥、公钥、预共享密钥、地址、保留字节、MTU、保活、噪声、域名策略等

url='wireguard://qO6m%2BpxSH677ETSmqykciE7MQ7rp0Jw8qJHS%2BUh7Gj3k%3D@162.159.195.166:878?publickey=bmXOC%2BF1FxEMF9dyiK2H5%2F1SUtzH0JuVo51h2wPfgyo%3D&address=172.16.0.2%2F32%2C2606%3A4700%3A110%3A846c%3Ae510%3Abfa1%3Aea9f%3A5247%2F128&reserved=111%2C162%2C171&keepalive=5&mtu=1280&wnoise=quic&wpayloadsize=1-8&wnoisedelay=1-3&wnoisecount=15#WG-Node'
test -n "$1" && url="$1"
printf "%0.15s" "$url"|grep "wireguard://" >/dev/null || exec echo "[-] 只支持wireguard://" >&2
echo "$url" | sed 's/&amp;/\&/g' | awk -F'[@?&]' '
# ---------- URL 解码 ----------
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
    remark=""

    # fragment（备注）
    full=$0
    if (match(full, /#[^#]*$/)) remark = urldecode(substr(full, RSTART+1))

    # userinfo = 私钥
    sub(/^wireguard:\/\//, "", $1)
    secretKey = urldecode($1)

    # host:port（支持 IPv6: [::1]:51820）
    hostpart = $2
    n = split(hostpart, hp, ":")
    addr = hp[1]; port = (n >= 2) ? hp[2] : 51820
    if (n > 2) {
        port = hp[n]; addr = ""
        for (i=1; i<n; i++) addr = addr (i>1?":":"") hp[i]
    }
    gsub(/^\[|\]$/, "", addr)   # 去掉 IPv6 方括号

    # query 参数
    for (i=3; i<=NF; i++) {
        if ($i == "") continue
        split($i, kv, "=")
        k = kv[1]; v = urldecode(kv[2])

        if (k == "publickey" || k == "pubkey")  publicKey = v
        else if (k == "presharedkey" || k == "preSharedKey") preSharedKey = v
        else if (k == "address")                address_list = v
        else if (k == "reserved")               reserved = v
        else if (k == "mtu")                    mtu = v
        else if (k == "keepalive" || k == "keepAlive") keepAlive = v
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

    # address 数组
    if (address_list != "") {
        # 逗号分隔，逐项加引号
        naddr = split(address_list, ad, ",")
        printf "      \"address\": ["
        for (j=1; j<=naddr; j++) {
            gsub(/^[ \t]+|[ \t]+$/, "", ad[j])
            printf "%s\"%s\"", (j>1?", ":""), ad[j]
        }
        print "],"
    }

    # peers
    print "      \"peers\": ["
    print "        {"
    printf "          \"endpoint\": \"%s:%d\"", addr, port
    if (publicKey != "") printf ",\n          \"publicKey\": \"%s\"", publicKey
    if (preSharedKey != "") printf ",\n          \"preSharedKey\": \"%s\"", preSharedKey
    if (keepAlive != "") printf ",\n          \"keepAlive\": %d", keepAlive
    # allowedIPs 默认不写，Xray 自动用 0.0.0.0/0, ::/0
    print ""
    print "        }"
    print "      ],"

    # reserved：支持逗号分隔（111,162,171）或 JSON 数组风格
    if (reserved != "") {
        nr = split(reserved, rv, ",")
        printf "      \"reserved\": ["
        for (j=1; j<=nr; j++) {
            gsub(/^[ \t]+|[ \t]+$/, "", rv[j])
            printf "%s%d", (j>1?", ":""), rv[j]
        }
        print "],"
    }

    # mtu / domainStrategy / noKernelTun / workers
    if (mtu != "")             printf "      \"mtu\": %d,\n", mtu
    if (domainStrategy != "")  printf "      \"domainStrategy\": \"%s\",\n", domainStrategy

    # 噪声参数：Xray wireguard 目前没有直接的 wnoise 字段，
    # 此处仅作为注释/扩展预留，不输出到 JSON，避免 Xray 校验失败
    # if (wnoise != "") { ... }

    # 移除末尾多余逗号（简单处理：如果最后一行以逗号结尾，替换掉）
    print "      \"noKernelTun\": false"
    print "    },"
    print "    \"mux\": { \"enabled\": false, \"concurrency\": 8 }"
    print "  }"
    print "]"
}'