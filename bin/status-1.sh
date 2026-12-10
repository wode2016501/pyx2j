#! /bin/bash
test -n "$EPOCHREALTIME"|| exec echo "[-] 不支持的shell 请使用bash"
test "$!" && exec echo "[-] 不支持的shell 请使用bash"
export PATH=bin/x2j:bin:$PATH
port=6666
url="vless://ad297a2b-ae17-4d2d-8fce-e2eafb89b145@89.106.88.5:20443?security=reality&encryption=none&pbk=-AdhgMZeNHR2zAmGWa5peg7Ni0-e4IVMoSzydC9n7C4&headerType=&fp=firefox&type=tcp&flow=xtls-rprx-vision&sni=dest1.cdn-update.rutube.info&sid=08#%F0%9F%87%AA%F0%9F%87%AAEE_1%7C1.6MB%2Fs"
test -n "$1" && url="$1"
test -n "$2" && port="$2"
test "$!" && exec echo "[-] 不支持的shell 请使用bash"
json="config/$port.json"
f=test/-1/
md5="$(echo "$url" | md5sum | awk '{printf $1}')"

x2j="${url%%:*}.sh"
if which "$x2j" >/dev/null; then
    sed "s/PORT/$port/g" etc/json/1.json >"$json"
    "$x2j" "$url" >>"$json"
    cat etc/json/2.json >>"$json"
else
    echo "[-] x2j失败"
    exit
fi

if false; then
    if '/home/wode/tmp/make/v2ray/lib/python/x2j/main.py.py' -c -d 8.8.8.8 -p $port -u "$url" >"$json"; then
        #if x2j -d 8.8.8.8 -u "$url" -p $port >"$json"; then
        sed 's/"socks"/"http"/g' -i "$json"
    else
        echo "[-] x2j失败"
        echo "$url" >"$f/$md5"
        rm "$json"
        exit
    fi
fi
xray -c "$json" >/dev/null 2>/dev/null &
pids="$!"
#退出自动kill pids
trap "kill -2 $pids 2>/dev/null" EXIT
#trap 'kill -2 $pids 2>/dev/null' EXIT #智能前面，后面都可以添加多个pids="$pids $!" 反正退出时才获取pids  上面固化了pids

sleep 1
if jobs -l | grep xray | grep Running >/dev/null; then
    :
else
    mv  "$json"  "config/err"
    exec echo "[-] 服务启动失败 $port"
fi
#echo "[+] 服务启动成功"
#echo "[+] 测试中"
export https_proxy=http://127.0.0.1:$port
sleep 1
if jobs -l | grep xray | grep Running >/dev/null; then
    :
else
    mv  "$json"  "config/err"
    exec echo "[-] 服务启动失败"
fi
start=$EPOCHREALTIME
if curl -I --retry 0 --connect-timeout 6 -o /dev/null -s https://www.google.com; then
    ms="$(((${EPOCHREALTIME/./} - ${start/./}) / 1000))"
    jms="$ms"
    while test -f test/"$ms"; do ms=$((ms + 1)); done
    echo "$url" >test/"$ms"
    echo "[+]  $ms ms \"$url\""
    while test -f "config/$jms.json"; do jms=$((ms + 1)); done
    mv "$json" "config/$jms.json"
else
    echo "$url" >"$f/$md5"
    rm "$json"
    echo "[-] 测试失败"
fi

exit

#trap 'kill -2 $pids 2>/dev/null' EXIT 代替
jobs -l | grep xray && while kill -2 %1; do sleep 1; done
exit 0
