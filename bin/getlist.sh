#! /bin/bash
export PATH=bin/x2jbin:bin:$PATH
#printf -v now '%(%Y-%m-%d)T' -1 || exec echo "[-] 使用bash试试"
now="$(date +'%Y-%m-%d'|tr -d '\n')"
list=etc/url.list
mkdir -p list
test -f "$list" || exec echo "[-] 没有$list文件"
test -d list || exec echo "[-] 没有list目录"
sed -e 's#raw/##g' -e 's#https://github.com#https://raw.githubusercontent.com#g' "$list" -i
#printf -v now '%(%Y-%d-%m_%-H:%M:%S)T' -1 || exec echo "[-] 使用bash试试"
mkdir -p "list/$now"
echo >0
 grep '^http'  "$list" | while read url; do
    test -n "$url" || continue
    [[ "$url" == \#* ]] && continue
    md5="$(echo "$url" | md5sum | awk '{printf $1}')"
    f="list/$now/$md5"
    ft="$f.tmp"
    if test ! -f "$f"; then
        echo "$url"
        if (https_proxy=http://127.0.0.1:8889 wget -c -O "$ft" "$url" -o /dev/null||wget -O "$ft" "$url" -o /dev/null ); then
            echo "[+] 下载列表成功"
            if grep '://' "$ft" >/dev/null 2>/dev/null; then
                mv "$ft" "$f"

            else
                cat "$ft" | base64 -d >"$f" && rm "$ft" || mv "$ft" "$f"
            fi
        else
            rm -f "$f.tmp"
            echo "[-] 下载列表错误 '$url'"
            continue
        fi
    fi
    cat "$f" >>0 2>/dev/null
done
cat list/list/* 2>/dev/null | base64 -d >>0 2>/dev/null
make.sh "0"
