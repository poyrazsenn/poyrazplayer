"""Jellyfin'in AirPlay için ürettiği akışları Mac'in AVPlayer'ında açar: HDR'da sorun listede mi (VIDEO-RANGE), çözücüde mi?"""
import json, os, re, subprocess, urllib.request

U, T, UID = 'http://127.0.0.1:8096', os.environ['JTOK'], os.environ['JUID']
A = f'MediaBrowser Client="t", Device="t", DeviceId="mac", Version="1", Token="{T}"'
open('/tmp/oyna.swift', 'w').write('''
import AVFoundation
let i = AVPlayerItem(url: URL(string: CommandLine.arguments[1])!), p = AVPlayer(playerItem: i)
p.isMuted = true; p.play()
let out = AVPlayerItemVideoOutput(); i.add(out)
for _ in 0..<50 { RunLoop.main.run(until: Date().addingTimeInterval(0.3)); if i.status == .failed || p.currentTime().seconds > 2 { break } }
let n = i.error as NSError?
var c: [String] = []
for t in i.tracks { for d in t.assetTrack?.formatDescriptions ?? [] { let v = CMFormatDescriptionGetMediaSubType(d as! CMFormatDescription); c.append(String((0..<4).map { Character(UnicodeScalar(UInt8((v >> (24 - 8 * UInt32($0))) & 255))) })) } }
print("durum", i.status.rawValue, "konum", p.currentTime().seconds, "boyut", i.presentationSize, c, "kare", out.copyPixelBuffer(forItemTime: p.currentTime(), itemTimeForDisplay: nil) != nil, "hata", n?.domain ?? "-", n?.code ?? 0, (n?.userInfo[NSUnderlyingErrorKey] as? NSError)?.code ?? 0, "HDR uygun", AVPlayer.eligibleForHDRPlayback)
''')
subprocess.run(['swiftc', '-suppress-warnings', '-o', '/tmp/oyna', '/tmp/oyna.swift'], check=True)


def get(url, body=None):
    r = urllib.request.Request(url, data=None if body is None else json.dumps(body).encode(), headers={'Authorization': A, 'Content-Type': 'application/json'})
    return urllib.request.urlopen(r, timeout=40).read().decode()


R = 'SDR|HDR10|HDR10Plus|HLG|DOVI|DOVIWithHDR10|DOVIWithHDR10Plus|DOVIWithHLG|DOVIWithSDR|DOVIWithEL|DOVIWithELHDR10Plus'
range_ = [{'Type': 'Video', 'Codec': c, 'Conditions': [{'Condition': 'EqualsAny', 'Property': 'VideoRangeType', 'Value': v, 'IsRequired': False}]} for c, v in (('hevc', R), ('h264', 'SDR'))]
only = os.environ.get('FILM')
for p in os.environ['IDS'].split(','):
    film, i = p.split(':')
    if only and film != only:
        continue
    v = [x for x in json.loads(get(f'{U}/Items/{i}?UserId={UID}'))['MediaSources'][0]['MediaStreams'] if x['Type'] == 'Video'][0]
    print('\n====', film, {k: v.get(k) for k in ('Codec', 'Profile', 'BitDepth', 'VideoRange', 'VideoRangeType', 'ColorTransfer', 'ColorPrimaries', 'ColorSpace')})
    for name, codec, cp, sub in (('şimdiki', 'hevc,h264', [], 3), ('aralık bildirilmiş', 'hevc,h264', range_, 3), ('yalnız hevc', 'hevc', range_, 3), ('altyazısız', 'hevc,h264', range_, -1)):
        prof = {'Name': 't', 'MaxStreamingBitrate': 120000000, 'DirectPlayProfiles': [], 'CodecProfiles': cp,
                'SubtitleProfiles': [{'Format': 'vtt', 'Method': 'Hls'}],
                'TranscodingProfiles': [{'Type': 'Video', 'Context': 'Streaming', 'Protocol': 'hls', 'Container': 'mp4', 'VideoCodec': codec, 'AudioCodec': 'eac3,ac3,aac', 'MaxAudioChannels': '6', 'MinSegments': 2}]}
        r = json.loads(get(f'{U}/Items/{i}/PlaybackInfo?UserId={UID}', {'UserId': UID, 'MediaSourceId': i, 'AudioStreamIndex': 1, 'SubtitleStreamIndex': sub, 'MaxStreamingBitrate': 120000000, 'EnableDirectPlay': False, 'DeviceProfile': prof}))
        u = U + r['MediaSources'][0]['TranscodingUrl']
        m = get(u)
        print('==', name, '|', ' | '.join(l[:210] for l in m.splitlines() if 'STREAM-INF' in l))
        print('   istek:', re.sub(r'(ApiKey|api_key)=\w+', r'\1=…', u.split('?')[1])[-420:])
        main = u.split('/master')[0] + '/' + [l for l in m.splitlines() if l and l[0] != '#'][0]
        for n, v in (('ana liste', u), ('doğrudan akış', main)):
            print('  ', n, subprocess.run(['/tmp/oyna', v], capture_output=True, text=True).stdout.strip(), flush=True)
