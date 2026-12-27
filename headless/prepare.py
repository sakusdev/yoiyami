"""Puts Iris, Sodium, the shader pack and its settings where the game looks for them."""
import json, os, re, sys, urllib.parse, urllib.request, zipfile
MC = sys.argv[1]; ROOT = os.path.abspath(sys.argv[2]); LOADER = sys.argv[3] if len(sys.argv) > 3 else 'fabric'; RUN = os.path.join(ROOT, 'headless', *(['neo'] if LOADER == 'neoforge' else []), 'run')
for d in ('mods', 'config', 'shaderpacks', 'profiles'): os.makedirs(os.path.join(RUN, d), exist_ok=True)
def api(path, **q):
    u = 'https://api.modrinth.com/v2/' + path + ('?' + urllib.parse.urlencode({k: json.dumps(v) for k, v in q.items()}) if q else '')
    return json.load(urllib.request.urlopen(urllib.request.Request(u, headers={'User-Agent': 'sakusdev/yoiyami headless test'})))
def fetch(v):
    f = next((f for f in v['files'] if f['primary']), v['files'][0])
    p = os.path.join(RUN, 'mods', f['filename'])
    urllib.request.urlretrieve(f['url'], p); print('mod', f['filename'], v['version_number'], v['date_published'])
iris = api('project/iris/version', loaders=[LOADER], game_versions=[MC])
iris.sort(key=lambda v: v['date_published'], reverse=True); iris = iris[0]; fetch(iris)
sod = api('project/sodium/version', loaders=[LOADER], game_versions=[MC]); sod.sort(key=lambda v: v['date_published'], reverse=True)
want = [d.get('version_id') for d in iris['dependencies'] if d.get('version_id')]
print('iris asks for', [(d.get('project_id'), d.get('version_id')) for d in iris['dependencies']])
fetch(next((v for v in sod if v['id'] in want), None) or next((v for v in sod if v['version_type'] == 'release'), sod[0]))
# the pack, and a copy that forgets some lamps, as if they came from another mod
def pack(name, change=None):
    with zipfile.ZipFile(os.path.join(RUN, 'shaderpacks', name), 'w', zipfile.ZIP_DEFLATED) as z:
        for b, _, fs in os.walk(os.path.join(ROOT, 'shaders')):
            for f in fs:
                p = os.path.join(b, f); r = os.path.relpath(p, ROOT); d = open(p, 'rb').read()
                if change and r == 'shaders/block.properties': d = change(d.decode()).encode()
                z.writestr(r, d)
pack('Yoiyami.zip')
def forget(s):
    for n in ('sea_lantern', 'verdant_froglight', 'pearlescent_froglight', 'redstone_lamp:lit=true', 'glowstone', 'shroomlight'): s = s.replace(' minecraft:' + n, '')
    return s
pack('YoiyamiModTest.zip', forget)
open(os.path.join(RUN, 'config', 'iris.properties'), 'w').write('enableShaders=false\nshaderPack=Yoiyami.zip\ndisableUpdateMessage=true\nmaxShadowRenderDistance=32\n')
s = open(os.path.join(ROOT, 'shaders', 'shaders.properties'), encoding='utf-8').read()
for n, l in re.findall(r'^profile\.(\w+) = (.*)$', s, re.M):
    with open(os.path.join(RUN, 'profiles', n + '.properties'), 'w') as o:
        for t in l.split():
            k, v = t.split('=') if '=' in t else (t.lstrip('!'), 'false' if t[0] == '!' else 'true'); o.write(f'{k}={v}\n')
if LOADER == 'neoforge': open(os.path.join(RUN, 'options.txt'), 'w').write('onboardAccessibility:false\ntutorialStep:none\nskipMultiplayerWarning:true\npauseOnLostFocus:false\njoinedFirstServer:true\n')
