# Device-specific test driver: SM_S948N, landscape 2340x1080.
# Install lib/main.dart with SPINGO_TEST_RUN=true first.
import subprocess,time,json,threading
from pathlib import Path
r=Path(__file__).resolve().parents[1];out=r/'build/intro-verification';out.mkdir(parents=True,exist_ok=True)
pid=subprocess.check_output(['adb','shell','pidof','com.bamnamulab.spingo.test'],text=True).strip()
stream=subprocess.Popen(['adb','logcat','-v','raw','--pid='+pid,'-s','flutter:I'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True,encoding='utf-8',errors='replace')
rows=[];lines=[];ended=threading.Event()
def collect():
 for line in stream.stdout:
  lines.append(line.rstrip())
  if 'SpinGoPlay ' in line:
   try:
    row=json.loads(line.split('SpinGoPlay ',1)[1]);rows.append(row)
    if row.get('event')=='gameOver':ended.set()
   except json.JSONDecodeError:pass
thread=threading.Thread(target=collect,daemon=True);thread.start()
# Actual Android input only. No simulation variables or scores are altered.
subprocess.run(['adb','shell','input','tap','1222','914'],check=True)
start=time.monotonic();swipes=[];locations=[(439,647),(831,609),(1222,644),(1613,614),(2005,647)]
while time.monotonic()-start<110 and not ended.is_set():
 i=len(swipes);rod=i%5;x,y=locations[rod];dx=160 if (i//5)%2==0 else -160
 command=['adb','shell','input','swipe',str(x),str(y),str(x+dx),str(y),'160']
 subprocess.run(command,check=True,stdout=subprocess.DEVNULL)
 swipes.append({'t':time.monotonic()-start,'rod':rod,'x':x,'y':y,'dx':dx})
 time.sleep(.10)
time.sleep(.4);stream.terminate()
(out/'natural-inputs.json').write_text(json.dumps({'entry':'lib/main.dart','testScoreSubmissionDisabled':True,'fixtureInjection':False,'input':'automated actual Android swipe commands, not novice human play','hostSeconds':time.monotonic()-start,'swipes':swipes,'events':rows},indent=2),encoding='utf-8')
(out/'natural-device.log').write_text('\n'.join(lines),encoding='utf-8')
print(json.dumps({'seconds':time.monotonic()-start,'swipes':len(swipes),'events':rows},ensure_ascii=False))
