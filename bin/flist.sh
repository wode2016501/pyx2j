#! /bin/bash
export PATH=bin:bin/x2jbin:$PATH
p=4000
list=0
mkdir -p test/-1
cat test/* >0
cat test/-1/* >>0
rm test/* test/-1/*
list="$list" && test -f "$list" || exec ls "$list"
sed 's/#.*//g' -i "$list"
cat "$list" | sort -u >0.tmp
mv 0.tmp "$list"
sed -E 's#^ss://([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})#vless://\1#g' -i "$list"
echo -n "all:" >1
echo >2
cat "$list" | while read url; do
    test -n "$url" || continue
    [[ "$url" == \#* ]] && continue
    if printf "%0.10s" "$url" | grep ':' >/dev/null; then
        echo "$url"|grep '^ss://' |grep ';pbk=' >/dev/null&& url="vle$url"
        echo -n " task_$p" >>1
        echo "task_$p:" >>2
        echo -ne "\t@ftest.sh '" >>2
        echo -n "$url" | tr -d "'" >>2
        echo "' $p" >>2
        p=$((p + 1))
    else
        md5="$(printf "%0.10s" "$url")"
        test -f "list/list/$md5" || echo "$url" >"list/list/$md5"
    fi
done
cat 1 2 >Makefile
rm "$list" 1 2
