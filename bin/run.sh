#! /bin/sh
export PATH=bin:bin/x2j:$PATH
json=etc/run.json
if test -n "$1";then
ms="$1"
else
ms="$(cd test && find . -maxdepth 1 -type f -exec basename {} \;   | grep -E '^[0-9]+$'   | sort -n  | head -1)"
fi
url="$(cat test/$ms)"  || exit 
x2j="$(echo "$url"| awk -F '://' '{print $1}')"
which "$x2j.sh" >/dev/null || exec  echo "[-] 不支持格式: $x2j://"
(pid=`cat /dev/v2ray.pid`&& kill "$pid" && rm /dev/v2ray.pid) 2>/dev/null 
cat etc/run/1.json  >"$json"
"$x2j.sh" "$url" >>"$json"
cat etc/run/2.json  >>"$json"
(xray run -c "$json" >/dev/null 2>/dev/null & echo "$!" >/dev/v2ray.pid) 
