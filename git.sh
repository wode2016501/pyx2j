#echo "# pyx2j" >> README.md
test -d .git ||( git init;git remote add origin https://github.com/wode2016501/pyx2j.git )
git add *
git commit -m "first commit"
git branch -M main_v3
git.py push -u origin main_v3
