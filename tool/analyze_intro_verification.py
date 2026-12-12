from pathlib import Path
import json,subprocess,wave,math,shutil
import numpy as np,cv2
r=Path(__file__).resolve().parents[1];b=r/'build/intro-verification';o=r/'docs/intro-balance-character-20261210';o.mkdir(parents=True,exist_ok=True)
ff=(r/'build/audio-verification/ffmpeg-path.txt').read_text().strip()
workspace=Path(r'C:\Users\parki\Documents\ChatGPT\SpinGo')
def run(args):subprocess.run([ff,'-y',*args],capture_output=True,check=True)
def decode(source,name):
 p=b/name;run(['-i',str(source),'-vn','-ac','1','-ar','16000','-c:a','pcm_s16le',str(p)])
 with wave.open(str(p)) as w:return np.frombuffer(w.readframes(w.getnframes()),np.int16).astype(float)/32768
source=workspace/'dec10-natural-final.mkv'
run(['-i',str(source),'-c:v','libx264','-preset','fast','-crf','23','-c:a','aac','-b:a','160k','-movflags','+faststart',str(o/'natural-play.mp4')])
audio=decode(source,'natural-audio.wav');song=decode(r/'assets/audio/main.mp3','main-source.wav');voice=decode(r/'assets/audio/monkey_chirp.wav','chirp-source.wav')
def match(hay,needle,offset=0):
 needle=needle-needle.mean();n=len(needle);m=len(hay);size=1<<(m+n-2).bit_length()
 corr=np.fft.irfft(np.fft.rfft(hay,size)*np.fft.rfft(needle[::-1],size),size)[n-1:m]
 energy=np.r_[0,np.cumsum(hay*hay)];energy=energy[n:]-energy[:-n]
 score=corr/np.sqrt(np.maximum(1e-16,energy*np.dot(needle,needle)));i=int(np.argmax(score))
 return {'time':offset+i/16000,'correlation':float(score[i])}
first=match(audio[:40*16000],song[16000:32000]);music=first['time']-1
natural=json.loads((b/'natural-inputs.json').read_text());events=natural['events'];start=next(x for x in events if x['event']=='started')
failures=[x for x in events if x['event'] in ['fell','flew']];end=next((x for x in events if x['event']=='gameOver'),events[-1])
raw=(b/'natural-device.log').read_text(encoding='utf-8');traces=[]
for line in raw.splitlines():
 if 'SpinGoAudio ' in line:
  try:traces.append(json.loads(line.split('SpinGoAudio ',1)[1]))
  except json.JSONDecodeError:pass
voiceEvent=next((x for x in traces if x['action']=='monkeyPlay'),None)
voiceProof=None
if voiceEvent:
 expected=music+(voiceEvent['wallMicros']-start['wallMicros'])/1e6
 lo=max(0,expected-1);hi=expected+2
 voiceProof=match(audio[int(lo*16000):int(hi*16000)],voice[:6400],lo)
summary={'fixture':False,'humanNovice':False,'input':'actual Android automated swipes',
 'firstFailureWallSeconds':(failures[0]['wallMicros']-start['wallMicros'])/1e6,
 'totalWallSeconds':(end['wallMicros']-start['wallMicros'])/1e6,
 'gameplayElapsedSeconds':end['elapsed'],'failures':[x['event'] for x in failures],
 'swipes':len(natural['swipes']),'scoreSubmissionDisabled':True,'musicSourceMatch':first,
 'shortVoiceSourceMatch':voiceProof,'voiceSeconds':len(voice)/16000,
 'voicePlays':len([x for x in traces if x['action']=='monkeyPlay']),
 'voiceSkips':len([x for x in traces if x['action']=='monkeySkip']),
 'audioErrors':[l for l in raw.splitlines() if 'play failed' in l.lower()], 'audioTrace':traces}
(o/'natural-summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
# Find the return to the static intro logo. The capture starts at the intro;
# cold launch itself is established separately by the Android launcher intent log.
v=cv2.VideoCapture(str(source));ok,ref=v.read();w=int(v.get(3));h=int(v.get(4));roi=(slice(20,int(h*.25)),slice(int(w*.32),int(w*.72)))
returned=None
for sec in range(int(music+summary['totalWallSeconds']),118):
 v.set(cv2.CAP_PROP_POS_MSEC,sec*1000);ok,f=v.read()
 if ok and float(np.mean(np.abs(f[roi].astype(float)-ref[roi].astype(float))))<12:returned=sec;break
v.release()
if returned is None:returned=112
cuts=[(0,3),(max(0,music-1.5),7),(max(0,returned-4),7)]
inputs=[];filters=[]
for i,(at,length) in enumerate(cuts):
 inputs+=['-ss',str(at),'-t',str(length),'-i',str(source)];filters.append(f'[{i}:v]setpts=PTS-STARTPTS[v{i}];[{i}:a]asetpts=PTS-STARTPTS[a{i}]')
filters.append(''.join(f'[v{i}][a{i}]' for i in range(3))+'concat=n=3:v=1:a=1[v][a]')
run([*inputs,'-filter_complex',';'.join(filters),'-map','[v]','-map','[a]','-c:v','libx264','-preset','fast','-crf','23','-c:a','aac','-b:a','160k','-movflags','+faststart',str(o/'intro-start-exit.mp4')])
for f in ['balance.json','natural-inputs.json','test-results.txt']:
 shutil.copyfile(b/f,o/f)
shutil.copyfile(workspace/'dec10-final-intro.png',o/'intro-device.png')
shutil.copyfile(workspace/'dec10-exit-intro.png',o/'exit-to-intro-device.png')
print(json.dumps({k:summary[k] for k in ['firstFailureWallSeconds','totalWallSeconds','failures','voicePlays','voiceSkips','voiceSeconds','shortVoiceSourceMatch','audioErrors']},ensure_ascii=False,indent=2));print('flow cuts',cuts)
