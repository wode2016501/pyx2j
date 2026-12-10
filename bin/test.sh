#! /bin/bash
export PATH=bin/x2j:bin:$PATH
p=4000
list=0
mkdir -p test/-1
dir=test 
test -n "$1" && dir="$dir/$1"
ls  "$dir" >/dev/null ||exec  echo "[-] 目录不存在 '$dir'" 
files="$(find "$dir" -maxdepth 1 -type f)"
[ -z "$files" ] && exec echo "[-] 没有普通文件" 
find "$dir" -maxdepth 1 -type f| xargs  cat  >"$list"
#find "$dir" -maxdepth 1 -type f| xargs -d '\n' rm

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
cat "$list" | awk '{if(n==0)n=4000;  printf("task_%0.4d:\n",n++);print "\t@status-1.sh \""$0"\" "n}' >>2
cat "$list" | awk '{if(n==0)n=4000;  printf(" task_%0.4d",n++)}' >>1
echo >>1
cat 1 2 >Makefile0
rm "$list" 1 2
echo "运行: make -j10 -f Makefile0"
find "$dir" -maxdepth 1 -type f| xargs  rm

make -j10 -f Makefile0
