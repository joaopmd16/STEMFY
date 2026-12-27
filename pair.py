import json,sys,urllib.request,urllib.parse,subprocess,numpy as np,os,re
out=sys.argv[1]; os.makedirs(out,exist_ok=True)
want=[(sys.argv[2],'Yunk Vino'),(sys.argv[3],'Yunk Vino')]
get=lambda u:urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':'Mozilla/5.0'}),timeout=30).read()
import torch
from demucs.pretrained import get_model
from demucs.apply import apply_model
import librosa
m=get_model('htdemucs'); m.eval()
for k,(t,a) in enumerate(want):
    url=None
    for q in (f'track:"{t}" artist:"{a}"',f'{t} {a}'):
        for r in json.loads(get('https://api.deezer.com/search?limit=25&q='+urllib.parse.quote(q)))['data']:
            print('PAIR deezer',k,r['title'],'/',r['artist']['name'],'preview',bool(r['preview']))
            if re.sub(r'\W','',r['title'].lower()).startswith(re.sub(r'\W','',t.lower())) and a.lower() in r['artist']['name'].lower() and r['preview']: url=r['preview']; break
        if url: break
    if not url:
        for r in json.loads(get('https://itunes.apple.com/search?country=BR&media=music&entity=song&limit=25&term='+urllib.parse.quote(t+' '+a)))['results']:
            print('PAIR itunes',k,r.get('trackName'),'/',r.get('artistName'))
            if re.sub(r'\W','',r['trackName'].lower()).startswith(re.sub(r'\W','',t.lower())) and a.lower() in r['artistName'].lower(): url=r['previewUrl']; break
    if not url: print('PAIR no preview of',t); sys.exit(1)
    open('p.bin','wb').write(get(url)); subprocess.check_call(['ffmpeg','-v','error','-y','-i','p.bin','-ar','44100','-ac','2','-f','f32le','p.raw'])
    x=np.fromfile('p.raw',np.float32).reshape(-1,2).T
    with torch.no_grad(): s=apply_model(m,torch.tensor(x)[None],shifts=0)[0].numpy()
    parts={n:s[i].mean(0) for i,n in enumerate(m.sources)}
    mix=x.mean(0)
    tempo,beats=librosa.beat.beat_track(y=mix,sr=44100,hop_length=512,units='samples'); tempo=float(np.atleast_1d(tempo)[0])
    b=np.asarray(beats); n=(len(b)-3)//16*16
    a0,a1=int(b[1]),int(b[1+n]); f=441
    print('PAIR',k,t,'%.1f bpm, loops %.2f s of %.1f, peak %.3f, low end by 2 s:'%(tempo,(a1-a0)/44100,len(mix)/44100,abs(mix).max()),[round(float(10*np.log10((parts['bass'][i:i+88200]**2).mean()+1e-9)),1) for i in range(0,len(mix)-88200,88200)])
    def loop(y):
        y=np.concatenate([y,np.zeros(44100,np.float32)]); one=y[a0:a1].copy(); g=np.linspace(0,1,f,dtype=np.float32); one[-f:]=one[-f:]*(1-g)+y[a0-f:a0]*g if a0>=f else one[-f:]
        first=y[:a1].copy(); first[-f:]=one[-f:]
        z=first
        while len(z)<200*44100: z=np.concatenate([z,one])
        return z[:200*44100].astype(np.float32)
    for n2,y in(('mix',mix),('v',parts['vocals']),('d',parts['drums']),('b',parts['bass'])): loop(y).tofile(f'{out}/{k}.{n2}')
os.remove('p.bin'); os.remove('p.raw')
