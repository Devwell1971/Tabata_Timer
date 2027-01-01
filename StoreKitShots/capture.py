"""Create and clean up dedicated simulator devices. No existing device is modified."""
import os,sys,subprocess as sp, json,time,uuid,re,pathlib,shutil
from pathlib import Path
out=Path(sys.argv[1]).resolve()
app=Path(sys.argv[2]).resolve()
validator=Path(sys.argv[3]).resolve()
out.mkdir(parents=True,exist_ok=True)
frames=['Home','Tabata','Quick-Times','Basic-Timer','Circuit','Voice-Coach','Stats']
devices={'iPhone':r'^iPhone (?:18|17|16|15|14) Pro$', 'iPad':r'^iPad (?:Pro|Air) (?:13|12\.9)[ -]inch', 'Duo':r'^iPhone Duo$'}
def sim(*args,strict=True,env=None,timeout=120):
    p=sp.run(['xcrun','simctl',*args],text=True,stdout=sp.PIPE,stderr=sp.PIPE,env=env,timeout=timeout)
    if strict and p.returncode:raise RuntimeError(p.stderr.strip() or p.stdout.strip())
    return p.stdout.strip()
def new_device(family,pattern):
    d=json.loads(sim('list','-j'))
    runs=[r for r in d['runtimes'] if r['isAvailable'] and 'SimRuntime.iOS-' in r['identifier']]
    runs.sort(key=lambda r:tuple(map(int,r['version'].split('.'))),reverse=True)
    models=[t for t in d['devicetypes'] if re.search(pattern,t['name'],re.I)]
    models.sort(key=lambda t:tuple(map(int,re.findall('[0-9]+', t['name']))), reverse=True)
    for runtime in runs:
        if int(runtime['version'].split('.')[0])<27:continue
        ids={s['identifier'] for s in runtime.get('supportedDeviceTypes',[]) if isinstance(s,dict)}
        for t in models:
            if ids and t['identifier'] not in ids:continue
            try:
                u=sim('create','WTP Screens '+family+' '+uuid.uuid4().hex[:6],t['identifier'],runtime['identifier'])
                uuid.UUID(u)
                print('Using',t['name'],runtime['version'],u,flush=True)
                return u
            except (ValueError, RuntimeError) as e:print(str(e)[:180])
    raise RuntimeError('No compatible simulator for '+family+'. Install the iOS 27.2 runtime in Xcode Settings > Components.')
def take(u,family,idx):
    bundle='net.flyingmile.workouttimerpro'
    sim('terminate',u,bundle,strict=False)
    sim('launch',u,bundle,'-AppleLanguages','(en-GB)','-AppleLocale','en_GB',env=dict(os.environ,SIMCTL_CHILD_WTP_FRAME='%02d'%idx))
    time.sleep(5 if idx==1 else 2.7)
    for attempt in range(3):
        for flag in ([['--display=3'],['--display=1'],[]] if family=='Duo' else [[]]):
            tmp=out/'current.png'
            if tmp.exists():tmp.unlink()
            sim('io',u,'screenshot',*flag,str(tmp),strict=False)
            if not tmp.exists():continue
            probe=sp.run([str(validator),str(tmp),family],capture_output=True,text=True)
            if probe.returncode:continue
            name=probe.stdout.strip()
            if name not in ['iPhone','iPad','Duo-Inner','Duo-Outer']:continue
            folder=out/name
            folder.mkdir(exist_ok=True)
            tmp.replace(folder/('%02d-%s.png'%(idx,frames[idx-1])))
            print(name,frames[idx-1],flush=True)
            return
        time.sleep(2)
    raise RuntimeError('No valid '+family+' image for '+str(idx))
failed=[]
for family,pattern in devices.items():
    u=None
    try:
        u=new_device(family,pattern)
        sim('boot',u)
        sim('bootstatus',u,'-b',timeout=240)
        sim('install',u,str(app))
        sim('status_bar',u,'override','--time','9:41','--batteryState','charged','--batteryLevel','100','--cellularBars','4','--wifiBars','3',strict=False)
        for i in range(1,8): take(u,family,i)
        if family=='Duo' and os.environ.get('WTP_INTERACTIVE')=='1':
            sp.run(['open','-a','Simulator','--args','-CurrentDeviceUDID',u])
            print('The first Duo set is captured. Use Device Hub to switch WTP Screens Duo to the other display.')
            if input('Press Return when it is ready or type skip to keep just the first set. ').strip().lower()!='skip':
                for i in range(1,8): take(u,family,i)
    except Exception as e:
        print(family,'capture issue:',e,flush=True)
        failed.append(family)
    finally:
        if u:
            sim('shutdown',u,strict=False)
            sim('delete',u,strict=False)
if (out/'current.png').exists():(out/'current.png').unlink()
if failed:sys.exit('Missing or incomplete sets: '+', '.join(failed))
