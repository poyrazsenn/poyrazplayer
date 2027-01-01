"""Oynatıcı denemesini iPhone benzetiminde çalıştırır: ekran görüntüsü alır, istenince uygulamayı arkaya atıp geri getirir.
Benzetim uygulamayı hiç başlatmazsa (GitHub'da ara sıra oluyor) bir kez daha dener.
kos.py <klasör> <aygıt> [--dart-define=...]"""
import glob
import gzip
import os
import queue
import shutil
import subprocess
import sys
import threading
import time

out, dev, extra = sys.argv[1], sys.argv[2], sys.argv[3:]
TEST = os.environ.get('TEST', 'integration_test/oynatici_test.dart')
APP = 'com.jellyplus.jellyplus'
os.makedirs(f'{out}/secilen', exist_ok=True)
shots, marks, stop = [], [], threading.Event()


def camera():
    while not stop.is_set():
        p = f'{out}/{len(shots):03d}.jpg'
        subprocess.run(['xcrun', 'simctl', 'io', dev, 'screenshot', '--type=jpeg', p], capture_output=True)
        if os.path.exists(p):
            shots.append((time.time(), p))
        time.sleep(.7)


def background():
    subprocess.run(['xcrun', 'simctl', 'launch', dev, 'com.apple.mobilesafari'], capture_output=True)
    time.sleep(5)
    subprocess.run(['xcrun', 'simctl', 'launch', dev, APP], capture_output=True)


def logs():
    """mpv'nin günlükleri: deneme bitince uygulama silinir, o yüzden çalışırken alınır."""
    d = subprocess.run(['xcrun', 'simctl', 'get_app_container', dev, APP, 'data'], capture_output=True, text=True).stdout.strip()
    for p in glob.glob(f'{d}/tmp/mpv-*.log') if d else []:
        with open(p, 'rb') as a, gzip.open(f'{out}/secilen/{os.path.basename(p)}.gz', 'wb') as b:
            b.write(a.read())


def attempt():
    p = subprocess.Popen(['flutter', 'test', '-r', 'expanded', TEST, '-d', dev, *extra],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
    q = queue.Queue()
    threading.Thread(target=lambda: [q.put(l) for l in p.stdout] and None or q.put(None), daemon=True).start()
    limit, started = 900, False  # derleme uzun sürer; bittikten sonra 150 sn ses çıkmazsa takılmıştır
    while True:
        try:
            line = q.get(timeout=limit)
        except queue.Empty:
            print(f'TAKILDI: {limit} sn çıktı yok (başladı mı: {started})', flush=True)
            p.kill()
            subprocess.run(['xcrun', 'simctl', 'terminate', dev, APP], capture_output=True)
            return None if not started else 1
        if line is None:
            return p.wait()
        print(time.strftime('%H:%M:%S ') + line.rstrip(), flush=True)
        if 'Xcode build done' in line:
            limit = 150
        if 'BİLGİ' in line:
            started = True
        if 'BİLGİ' in line or 'EXCEPTION' in line:
            threading.Thread(target=logs, daemon=True).start()
        if 'EKRAN' in line:
            marks.append((time.time(), line.split('EKRAN')[-1].strip()))
        if 'ARKAYA' in line:
            threading.Thread(target=background, daemon=True).start()


threading.Thread(target=camera, daemon=True).start()
code = attempt()
if code is None:
    code = attempt()
stop.set()
time.sleep(1.5)
keep = f'{out}/secilen'
os.makedirs(keep, exist_ok=True)
for n, (at, name) in enumerate(marks):
    after = [p for t, p in shots if t > at + .9][:1] or [p for _, p in shots[-1:]]
    for p in after:
        shutil.copy(p, f'{keep}/{n:02d}-{name.translate(str.maketrans(" üöşığç", "-uosigc"))}.jpg')
if shots:
    shutil.copy(shots[-1][1], f'{keep}/son.jpg')
print(sorted(os.listdir(keep)))
sys.exit(1 if code is None else code)
