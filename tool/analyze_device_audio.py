import json,subprocess,wave,math,sys
from pathlib import Path
import numpy as np,cv2
r=Path(__file__).resolve().parents[1]
b=r/'build/audio-verification';ff=(b/'ffmpeg-path.txt').read_text().strip()
def decode(source,name):
 dest=b/name
 subprocess.run([ff,'-y','-i',str(source),'-map','0:a:0','-vn','-ac','1','-ar','16000','-c:a','pcm_s16le',str(dest)],capture_output=True,check=True)
 with wave.open(str(dest)) as w: return np.frombuffer(w.readframes(w.getnframes()),np.int16).astype(np.float64)/32768
before=decode(b/'before-device.mp4','before-device.wav')
after=decode(b/'after-device-final.mp4','after-device.wav')
main=decode(r/'assets/audio/main.mp3','source-main.wav')
monkey=decode(r/'assets/audio/monkey_sound.mp3','source-monkey.wav')
rate=16000
def match(record,needle,lo,hi):
 first=max(0,int(lo*rate));last=min(len(record),int(hi*rate));hay=record[first:last];needle=needle-needle.mean();n=len(needle);m=len(hay)
 if m<n: return {'time':None,'correlation':0}
 count=1<<(m+n-2).bit_length()
 conv=np.fft.irfft(np.fft.rfft(hay,count)*np.fft.rfft(needle[::-1],count),count)[n-1:m]
 cs=np.r_[0,np.cumsum(hay*hay)];energy=cs[n:]-cs[:-n]
 scores=conv/np.sqrt(np.maximum(1e-15,energy*np.dot(needle,needle)))
 i=int(np.argmax(scores));return {'time':(first+i)/rate,'correlation':float(scores[i])}
intro=match(after,main[12*rate:13*rate],0,18);offset=intro['time']-12
ms=max(range(3,8),key=lambda i:np.mean(monkey[i*rate:(i+1)*rate]**2))
mixed=[]
for episode in range(3):
 sourceSecond=episode*12+1+ms
 expected=sourceSecond+offset
 mixed.append({'episode':episode+1,'bgmSourceSecond':sourceSecond,
  'bgm':match(after,main[sourceSecond*rate:(sourceSecond+1)*rate],expected-.35,expected+1.35),
  'monkey':match(after,monkey[ms*rate:(ms+1)*rate],expected-.35,expected+1.35)})
def rms(a): return [float(np.sqrt(np.mean(a[i:i+rate]**2))) for i in range(0,len(a),rate)]
def logs(name,tag):
 rows=[]
 for line in (b/name).read_text(encoding='utf-8-sig').splitlines():
  if tag in line:
   try: rows.append(json.loads(line.split(tag,1)[1]))
   except json.JSONDecodeError:pass
 return rows
old=logs('before-device.log','AudioProbe ');new=logs('after-device.log','AudioProbe ');trace=logs('after-device.log','AudioTrace ')
continuous=[x for x in new if 2.5<x['t']<41.5]
stalls=[(a['t'],c['t'],a.get('positionMs'),c.get('positionMs')) for a,c in zip(continuous,continuous[1:]) if (c.get('positionMs')or 0)<=(a.get('positionMs')or 0)]
report={'baselinePositionSamples':[x for x in old if abs(x['t']-3)<.06 or abs(x['t']-19)<.06],
 'afterSamples':len(new),'bgmOffsetInRecording':offset,'sourceSignatures':mixed,
 'continuousSectionStalls':stalls,'beforeRms':rms(before),'afterRms':rms(after),
 'audioActions':trace,'bgmPlays':[x for x in trace if x['action']=='bgmPlay'],
 'bgmStops':[x for x in trace if x['action']=='bgmStop'],
 'monkeyCompleted':len([x for x in trace if x['action']=='monkeyComplete']),
 'failureSamples':[x for x in new if x.get('state')=='recovering'],
 'videoAudioSeconds':{'before':len(before)/rate,'after':len(after)/rate}}
(b/'audio-analysis.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({k:report[k] for k in ['baselinePositionSamples','afterSamples','sourceSignatures','continuousSectionStalls','monkeyCompleted','videoAudioSeconds']},ensure_ascii=False,indent=2))
# Contact sheet is a review aid; the video retains original Android audio.
v=cv2.VideoCapture(str(b/'after-device-final.mp4'));frames=[]
for sec in [5,20,34.5,35.8,39.7,40.8,42.4,46.0]:
 v.set(cv2.CAP_PROP_POS_MSEC,sec*1000);ok,f=v.read()
 if ok:
  f=cv2.resize(f,(936,432));cv2.putText(f,f'USB device / {sec:.1f}s',(12,26),cv2.FONT_HERSHEY_SIMPLEX,.65,(0,255,255),2);frames.append(f)
if len(frames)%2:frames.append(frames[-1]*0)
cv2.imwrite(str(b/'after-device-contact.png'),cv2.vconcat([cv2.hconcat(frames[i:i+2]) for i in range(0,len(frames),2)]))
