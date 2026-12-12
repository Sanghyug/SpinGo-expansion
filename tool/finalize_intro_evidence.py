from pathlib import Path
import subprocess,shutil,json,wave
import cv2,numpy as np
r=Path(__file__).resolve().parents[1];b=r/'build/intro-verification';o=r/'docs/intro-balance-character-20261210';o.mkdir(parents=True,exist_ok=True)
workspace=Path(r'C:\Users\parki\Documents\ChatGPT\SpinGo');ff=(r/'build/audio-verification/ffmpeg-path.txt').read_text().strip()
subprocess.run([ff,'-y','-i',str(workspace/'dec10-character-final.mkv'),'-c:v','libx264','-threads','2','-preset','fast','-crf','23','-c:a','aac','-b:a','160k','-movflags','+faststart',str(o/'character-warning-fixture.mp4')],capture_output=True,check=True)
def frame(path,second):
 v=cv2.VideoCapture(str(path));v.set(cv2.CAP_PROP_POS_MSEC,second*1000);ok,f=v.read();v.release()
 if not ok:raise RuntimeError('missing frame '+str(path))
 return cv2.resize(f,(936,432))
summary=json.loads((o/'natural-summary.json').read_text());music=summary['musicSourceMatch']['time']-1
shots=[]
for path,t,label in [(o/'natural-play.mp4',music+2,'1 / normal play / corner 1.00x'),(o/'character-warning-fixture.mp4',1,'2 / fixture / walking 1.25x'),(o/'character-warning-fixture.mp4',6.3,'3 / fixture / jumping 1.25x'),(o/'character-warning-fixture.mp4',16.7,'4 / fixture / grasping 1.55x')]:
 f=frame(path,t);cv2.putText(f,label,(12,30),cv2.FONT_HERSHEY_SIMPLEX,.65,(0,255,255),2);shots.append(f)
cv2.imwrite(str(o/'character-states-device.png'),cv2.vconcat([cv2.hconcat(shots[:2]),cv2.hconcat(shots[2:])]))
shots=[]
for t in [10.5,15.5,17.5,18.7,19.7,20.7,21.7,23.5]:
 f=frame(o/'character-warning-fixture.mp4',t);cv2.putText(f,f'INJECTED FIXTURE / video {t}s',(12,30),cv2.FONT_HERSHEY_SIMPLEX,.65,(0,255,255),2);shots.append(f)
cv2.imwrite(str(o/'warning-hands-device.png'),cv2.vconcat([cv2.hconcat(shots[i:i+2]) for i in range(0,len(shots),2)]))
for name in ['natural-device.log','pose-device-final.log','warning-timing.json','test-results.txt']:
 shutil.copyfile(b/name,o/name)
rows=[]
for l in (b/'pose-device-final.log').read_text(encoding='utf-8-sig').splitlines():
 if 'PoseAudio ' in l:
  try:rows.append(json.loads(l.split('PoseAudio ',1)[1]))
  except json.JSONDecodeError:pass
(o/'fixture-audio-summary.json').write_text(json.dumps({'source':'injected-state fixture','plays':[e for e in rows if e['action']=='monkeyPlay'],'skips':[e for e in rows if e['action']=='monkeySkip'],'completions':[e for e in rows if e['action']=='monkeyComplete']},indent=2),encoding='utf-8')
print({'voice_plays':len([e for e in rows if e['action']=='monkeyPlay']),'voice_skips':len([e for e in rows if e['action']=='monkeySkip'])})

