#!/bin/bash
# AirPlay denemesi: Mac'e gerçek Jellyfin ve jellyfin-ffmpeg kurar, film kitaplığını açar, giriş bilgisini /tmp/jf.env'e yazar.
set -e
mkdir -p /tmp/jf /tmp/ff && cd /tmp
B=https://repo.jellyfin.org/files/server/macos/latest-stable/arm64/
F=$(curl -fsSL "$B" | grep -oE 'jellyfin_[^"<>/ ]*arm64\.tar\.xz' | head -1); echo "sunucu: $F"
curl -fsSL "$B$F" | tar xJ -C /tmp/jf
U=$(curl -fsSL -H "Authorization: Bearer $GH_TOKEN" https://api.github.com/repos/jellyfin/jellyfin-ffmpeg/releases/latest | grep -oE 'https://[^"]*portable_macarm64[^"]*\.tar\.xz' | head -1); echo "ffmpeg: $U"
curl -fsSL "$U" | tar xJ -C /tmp/ff
xattr -cr /tmp/jf /tmp/ff || true
J=$(find /tmp/jf -type f -name jellyfin | head -1); FF=$(find /tmp/ff -type f -name ffmpeg | head -1); chmod +x "$J" "$(dirname "$FF")"/*; codesign -s - -f "$J" 2>/dev/null || true
(nohup env "JELLYFIN_Serilog__MinimumLevel__Override__Jellyfin.Api.Controllers=Debug" "JELLYFIN_Serilog__MinimumLevel__Override__MediaBrowser.MediaEncoding.Transcoding=Debug" "JELLYFIN_Serilog__MinimumLevel__Override__Microsoft.AspNetCore.Hosting.Diagnostics=Information" "$J" --datadir /tmp/jfd --cachedir /tmp/jfc --logdir /tmp/jfl --ffmpeg "$FF" --nowebclient >/tmp/jf.log 2>&1 &)
python3 - <<'P'
import json,time,urllib.request,urllib.parse
U='http://127.0.0.1:8096'
def q(m,p,b=None,t=''):
    a='MediaBrowser Client="Poyraz Player", Device="iPhone", DeviceId="kurulum", Version="4"'+(f', Token="{t}"' if t else '')
    r=urllib.request.Request(U+p,method=m,data=None if b is None else json.dumps(b).encode(),headers={'Authorization':a,'Content-Type':'application/json'})
    x=urllib.request.urlopen(r,timeout=30).read(); return json.loads(x) if x else None
def dene(f,n=60):
    for _ in range(n):
        try:
            v=f()
            if v: return v
        except Exception as e: v=e
        time.sleep(2)
    raise SystemExit(f'olmadı: {v}')
i=dene(lambda:(lambda i:i if i.get('Version') else None)(q('GET','/System/Info/Public'))); print('Jellyfin',i['Version'])
dene(lambda:q('GET','/Startup/User'))
q('POST','/Startup/Configuration',{'UICulture':'en-US','MetadataCountryCode':'US','PreferredMetadataLanguage':'en'})
q('POST','/Startup/User',{'Name':'ev','Password':'deneme123'})
q('POST','/Startup/RemoteAccess',{'EnableRemoteAccess':True,'EnableAutomaticPortMapping':False}); q('POST','/Startup/Complete')
r=q('POST','/Users/AuthenticateByName',{'Username':'ev','Pw':'deneme123'}); t,u=r['AccessToken'],r['User']['Id']
q('POST','/Library/VirtualFolders?name=Filmler&collectionType=movies&refreshLibrary=true&paths='+urllib.parse.quote('/tmp/media'),{'LibraryOptions':{}},t)
time.sleep(12); q('POST','/Library/Refresh',None,t) # ilk tarama arada bir boş bitiyor
it=dene(lambda:(lambda x:x if len(x)>=3 and all(m.get('MediaSources',[{}])[0].get('MediaStreams') for m in x) else None)(q('GET',f'/Users/{u}/Items?Recursive=true&IncludeItemTypes=Movie&Fields=MediaSources',t=t)['Items']))
for m in it: print(m['Name'],[(s['Type'],s['Codec']) for s in m['MediaSources'][0]['MediaStreams']])
open('/tmp/jf.env','w').write(f'JTOK={t}\nJUID={u}\nIDS='+','.join(f"{m['MediaSources'][0]['Path'].split('/')[3].split()[0]}:{m['Id']}" for m in it)+'\n')
P
