#! /bin/bash
export PATH=bin/x2j:bin:$PATH
p=4000
list=0
if test -n "$1"; then
    list="$1" && list="$1" && test -f "$list" || exec ls "$list"
else
    exec echo "$0 file"
fi
sed 's/#.*//g' -i "$list"
cat "$list" | strings | grep "://" | sort -u >0.tmp
mv 0.tmp "$list"
sed -E 's#^ss://([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})#vless://\1#g' -i "$list"
sed -e 's/^[[:space:]]*//' -e 's#^hy2://#hysteria2://#g' -e 's/=\{1,9\}@/@/g' -i "$list"
cat "$list" | awk -F '://' '{print $1}' | sort -u | while read x2j; do
    if which "$x2j.sh" >/dev/null; then
        grep "^$x2j://" "$list" >>0.tmp
    else
        printf "[-] 不支持: %0.15s://\n" "$x2j" >&2
    fi
done
test -f 0.tmp ||exec echo "链接为空" >&2
mv 0.tmp "$list"

cat "$list" | sort -u >0.tmp
mv 0.tmp "$list"

echo -n "all:" >1
echo >2
cat "$list" | awk '{if(n==0)n=4000;  printf("task_%0.4d:\n",n++);print "\t@status.sh \""$0"\" "n}' >>2
cat "$list" | awk '{if(n==0)n=4000;  printf(" task_%0.4d",n++)}' >>1
echo >>1
cat 1 2 >Makefile
rm "$list" 1 2
