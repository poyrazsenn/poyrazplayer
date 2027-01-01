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


for p in os.environ['IDS'].split(','):
    film, i = p.split(':')
    for audio in (('eac3,ac3,aac', 1), ('aac', 2)):
        prof = {'Name': 't', 'MaxStreamingBitrate': 120000000, 'DirectPlayProfiles': [], 'CodecProfiles': [],
                'SubtitleProfiles': [{'Format': 'vtt', 'Method': 'Hls'}],
                'TranscodingProfiles': [{'Type': 'Video', 'Context': 'Streaming', 'Protocol': 'hls', 'Container': 'mp4', 'VideoCodec': 'hevc,h264', 'AudioCodec': audio[0], 'MaxAudioChannels': '6', 'MinSegments': 2}]}
        r = json.loads(get(f'{U}/Items/{i}/PlaybackInfo?UserId={UID}', {'UserId': UID, 'MediaSourceId': i, 'AudioStreamIndex': audio[1], 'SubtitleStreamIndex': 3, 'MaxStreamingBitrate': 120000000, 'EnableDirectPlay': False, 'DeviceProfile': prof}))
        u = U + r['MediaSources'][0]['TranscodingUrl']
        m = get(u)
        print('\n==', film, audio[0], '\n' + re.sub(r'(ApiKey|api_key)=\w+', r'\1=…', '\n'.join(l[:330] for l in m.splitlines())))
        main = u.split('/master')[0] + '/' + [l for l in m.splitlines() if l and l[0] != '#'][0]
        for n, v in (('ana liste', u), ('doğrudan akış', main)):
            print(' ', n, subprocess.run(['/tmp/oyna', v], capture_output=True, text=True).stdout.strip(), flush=True)
