#!/usr/bin/env python3
"""Names in new code that Windows' headers define as macros.
usage: wincheck.py <win.all> <win.base> <repo> <good commit>   (good = last commit that built on Windows)
The two macro lists (apt-get install mingw-w64-common clang):
  printf '#include <winsock2.h>\\n#include <ws2tcpip.h>\\n#include <mswsock.h>\\n#include <windows.h>\\n' |
    clang -target x86_64-w64-mingw32 -isystem /usr/share/mingw-w64/include -dM -E -x c++ - > win.all
  clang -target x86_64-w64-mingw32 -dM -E -x c++ - </dev/null > win.base"""
import re,subprocess,sys
def names(p): return {m[1]:m[2].strip() for m in re.finditer(r'^#define (\w+)(.*)$',open(p).read(),re.M)}
mac=names(sys.argv[1]); [mac.pop(k,None) for k in names(sys.argv[2])]
repo,good=sys.argv[3:5]
git=lambda *a: subprocess.run(['git','-C',repo,*a],capture_output=True,text=True,errors='replace').stdout
strip=lambda s: re.sub(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"','',s,flags=re.S)
bad=0
for f in git('diff','--name-only',good,'--','src').split():
    if not re.search(r'\.(h|cpp|hpp)$',f): continue
    new=strip(open(repo+'/'+f,errors='replace').read()); old=set(re.findall(r'\b[A-Za-z_]\w*',strip(git('show',good+':'+f))))
    for n in sorted(set(re.findall(r'\b[A-Za-z_]\w*',new))-old):
        if n in mac:
            if mac[n].startswith('(') and not re.search(r'\b'+n+r'\s*\(',new): continue
            bad+=1; print(f,n,'=',mac[n][:80])
print('macro clashes:',bad)
