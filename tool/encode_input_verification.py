import cv2,json
from pathlib import Path
r=Path(__file__).resolve().parents[1]
v=r/'build/input-verification';out=r/'docs/integrated-input-20261209';out.mkdir(parents=True,exist_ok=True)
for hz in [30,60]:
 data=json.loads((v/f'capture-{hz}.json').read_text())
 writer=cv2.VideoWriter(str(out/f'verification-{hz}fps.mp4'),cv2.VideoWriter_fourcc(*'mp4v'),hz,(916,476))
 for row in data:
  f=cv2.imread(str(v/f'frames-{hz}'/f"{row['frame']:05d}.png"))
  f=cv2.copyMakeBorder(f,64,0,0,1,cv2.BORDER_CONSTANT,value=(28,28,28))
  cv2.putText(f,'AUTOMATED FLUTTER TEST - NOT PHONE RECORDING',(12,19),cv2.FONT_HERSHEY_SIMPLEX,.45,(0,220,255),1,cv2.LINE_AA)
  cv2.putText(f,row['chapter'],(12,39),cv2.FONT_HERSHEY_SIMPLEX,.43,(245,245,245),1,cv2.LINE_AA)
  label=f"{hz}fps | rod {row['dish']+1} | omega {row['omega']:.2f} rad/s | surface phase {row['phase']:.2f} | bend {row['bend']:.2f}dp"
  cv2.putText(f,label,(12,57),cv2.FONT_HERSHEY_SIMPLEX,.38,(195,230,195),1,cv2.LINE_AA)
  writer.write(f)
 writer.release()
 check=cv2.VideoCapture(str(out/f'verification-{hz}fps.mp4'))
 print({'video':str(out/f'verification-{hz}fps.mp4'),'fps':check.get(cv2.CAP_PROP_FPS),'frames':check.get(cv2.CAP_PROP_FRAME_COUNT),'allPlaying':all(e.get('state')=='playing' for e in data if e['chapter'].startswith('Bowl:'))})
 check.release()
# Full-resolution representative moments for reviewing clipping and fixed tips.
indices=[30,100,130,180,220,280,340,385]
images=[]
for idx in indices:
 f=cv2.imread(str(v/'frames-30'/f'{idx:05d}.png'));f=cv2.resize(f,(732,330))
 cv2.putText(f,f'Automated frame {idx} / 30fps',(12,24),cv2.FONT_HERSHEY_SIMPLEX,.5,(0,255,255),1,cv2.LINE_AA);images.append(f)
cv2.imwrite(str(out/'verification-contact.png'),cv2.vconcat([cv2.hconcat(images[i:i+2]) for i in range(0,len(images),2)]))
