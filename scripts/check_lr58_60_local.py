from pathlib import Path
import subprocess, sys, time, ssl, urllib.request, urllib.error, socket, json, datetime, shutil, tempfile, yaml, os, statistics
import argparse
parser=argparse.ArgumentParser(description='Local source/component checks; not a Docker or PostgreSQL acceptance test.')
parser.add_argument('--out', required=True, type=Path)
args=parser.parse_args()
SRC=Path(__file__).resolve().parents[1]; EV=args.out.resolve(); EV.mkdir(parents=True, exist_ok=True)
with socket.socket() as free:
    free.bind(('127.0.0.1',9108))  # Never reuse or stop an existing exporter.
def write(n,lines): (EV/f'{n}.txt').write_text('\n'.join(lines)+'\n')
def utc(): return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='milliseconds')
def freeport():
 with socket.socket() as s: s.bind(('127.0.0.1',0));return s.getsockname()[1]
c=yaml.safe_load((SRC/'compose.yaml').read_text()); s=c['services']
def chk(cond,desc): assert cond,desc;return 'PASS  '+desc
write('static', ['Repository '+subprocess.check_output(['git','rev-parse','HEAD'],cwd=SRC,text=True).strip(), 'UTC '+utc(), 'Static checks (YAML / source, not Docker Compose runtime)',chk(set(s)=={'app','db','migrate','notification'},'services: app, db, migrate, notification'),chk(s['app']['environment']['DB_HOST']=='db','app DB_HOST=db'),chk('ports' not in s['db'],'db has no published host port'),chk(s['app']['depends_on']['migrate']['condition']=='service_completed_successfully','app waits for migrate exit 0'),chk('postgres_data' in c['volumes'] and 'object_data' in c['volumes'],'named volumes: postgres_data, object_data'),chk('file' in c['secrets']['lab_db_password'],'database password via file secret'),chk('127.0.0.1' in s['app']['ports'][0],'app default loopback binding'),chk('router.get("/status"' in (SRC/'app/routers/system.py').read_text(),'main API declares GET /status'),chk('router.get("/me"' in (SRC/'app/routers/auth.py').read_text(),'auth router declares GET /me'), 'Docker CLI: '+str(shutil.which('docker') or 'NOT INSTALLED'), 'Compose runtime: BLOCKED'])
df=(SRC/'Dockerfile').read_text(); ign=(SRC/'.dockerignore').read_text().splitlines()
write('image', ['Current repository Dockerfile',chk('FROM python:3.14-slim@sha256:' in df,'Python 3.14 slim, pinned digest'),chk(df.index('COPY requirements.txt')<df.index('COPY --chown=appuser:appuser app'),'requirements layer before app source'),chk('USER appuser' in df,'non-root USER appuser'),chk('EXPOSE 8000' in df,'EXPOSE 8000'),chk('CMD' in df and 'run.py' in df,'CMD launches run.py'),chk(all(x in ign for x in ['.env','secrets/','certs/','.venv*/']),'secrets, env, certs and venv excluded'), 'Docker build / inspect / image history: BLOCKED'])
release='services:\n  app:\n    image: ${APP_RELEASE:?set release image}\n'
(EV/'release59.yaml').write_text(release)
o=yaml.safe_load(release)
write('release',['Release override static checks | UTC '+utc(),chk(set(o['services'])=={'app'},'only app service overridden'),chk(set(o['services']['app'])=={'image'},'only image field overridden'),chk('APP_RELEASE:?' in o['services']['app']['image'],'release tag required'), 'OLD image ID: unavailable', 'NEW image ID: unavailable', 'Distinct local images: NOT VERIFIED', 'Deploy / rollback: BLOCKED (no Docker)'])
rules=yaml.safe_load((SRC/'deploy/monitor54-56/rules-lab56.yml').read_text())['groups'][0]['rules']
write('rules',['Alert rules static check | UTC '+utc(),chk(len(rules)==2,'two alert rules'),*[f"{r['alert']}: {r['expr']} for {r['for']}" for r in rules], 'Prometheus/Alertmanager runtime not available'])
# Benchmark actual repo function comparison.
sys.path.insert(0,str(SRC))
from app.services.reporting import build_service_report as improved
from scripts.service_report_baseline import build_service_report as baseline
lines=['Actual algorithm benchmark | UTC '+utc(),'Source: scripts/service_report_baseline.py / app/services/reporting.py']
for n,m in [(5000,200),(20000,500)]:
 types=[{'id':i+1,'name':f'type-{i+1}'} for i in range(m)]
 services=[{'id':i,'name':f'service-{i}','status':'active','type_id':(i*37)%m+1} for i in range(n)]
 a,b=baseline(services,types),improved(services,types);assert a==b
 means=[]
 for f in [baseline,improved]:
  times=[]
  for _ in range(5):
   start=time.perf_counter();f(services,types);times.append(time.perf_counter()-start)
  means.append(statistics.mean(times)*1000)
 lines.append(f'{n} services / {m} types: baseline {means[0]:.3f} ms; optimized {means[1]:.3f} ms; {means[0]/means[1]:.2f}x')
 lines.append(f'PASS: identical {len(a)} records')
write('benchmark',lines)
# Local real notification service, isolated TLS server; no primary app or DB.
port=freeport(); logs=EV/'notification-process.log'
with tempfile.TemporaryDirectory() as tmp:
 tmp=Path(tmp);cert=tmp/'cert.pem';key=tmp/'key.pem'
 subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes','-days','1','-subj','/CN=localhost','-addext','subjectAltName=DNS:localhost,IP:127.0.0.1','-keyout',str(key),'-out',str(cert)],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 ctx=ssl.create_default_context(cafile=str(cert)); url=f'https://127.0.0.1:{port}'
 def get(u,context=None):
  try:
   with urllib.request.urlopen(u,timeout=2,context=context) as r:return r.status,r.read().decode()
  except urllib.error.HTTPError as e:return e.code,e.read().decode()
  except (urllib.error.URLError,TimeoutError,OSError) as e:return 0,str(e.reason if hasattr(e,'reason') else e)
 def ready(u,context=None):
  for _ in range(50):
   r=get(u,context)
   if r[0]==200:return r
   time.sleep(.1)
  raise RuntimeError(r)
 def start(log):
  return subprocess.Popen([sys.executable,'-m','uvicorn','app.notification_service.main:app','--host','127.0.0.1','--port',str(port),'--ssl-keyfile',str(key),'--ssl-certfile',str(cert)],cwd=SRC,stdout=log,stderr=log)
 def stop(p):
  p.terminate();p.wait(timeout=10)
 with logs.open('w') as log:
  p=start(log); e=None
  try:
   status=ready(url+'/status',ctx)
   e=subprocess.Popen([sys.executable,str(SRC/'deploy/monitor54-56/exporter.py'),'--url',url+'/status','--ca',str(cert)],stdout=log,stderr=log)
   def metric():
    code,body=ready('http://127.0.0.1:9108/application');return dict(i.split() for i in body.splitlines())
   m1=metric(); assert status[0]==200 and m1['lab_api_probe_success']=='1'
   baseline_utc=utc(); diag=['LOCAL COMPONENT TEST — notification, NOT main app or Docker',f'Baseline UTC {baseline_utc}',f'HTTPS /status -> {status[0]} {status[1]}',f'lab_api_probe_success={m1["lab_api_probe_success"]}; HTTP={m1["lab_api_http_status"]}',f'process PID={p.pid}']; failstart=time.monotonic(); failutc=utc();stop(p); code,body=get(url+'/status',ctx);m2=metric()
   assert code==0 and m2['lab_api_probe_success']=='0'
   diag += [f'Stop UTC {failutc}; exit code={p.returncode}',f'HTTPS /status -> connection failure: {body}',f'lab_api_probe_success={m2["lab_api_probe_success"]}; HTTP={m2["lab_api_http_status"]}','Direct cause verified: local notification process stopped.', 'Main app / PostgreSQL: NOT TESTED']
   write('diagnostic',diag)
   time.sleep(.2); restart=time.monotonic(); restartutc=utc();p=start(log);r=ready(url+'/status',ctx); m3=metric();end=time.monotonic();endutc=utc()
   assert r[0]==200 and m3['lab_api_probe_success']=='1'
   write('recovery',['LOCAL COMPONENT TEST — notification, NOT main app or Docker',f'Incident UTC {failutc}',f'Restart UTC {restartutc}',f'Recovered UTC {endutc}',f'HTTPS /status -> {r[0]} {r[1]}',f'lab_api_probe_success={m3["lab_api_probe_success"]}; HTTP={m3["lab_api_http_status"]}',f'Outage to check: {end-failstart:.3f} s',f'Start to check: {end-restart:.3f} s','PASS: process availability recovered', 'Database record / RPO / container identity: NOT TESTED'])
   sc,sy=ready('http://127.0.0.1:9108/system')
   write('monitor',['Actual exporter on localhost; target = local notification TLS endpoint','API success: '+m1['lab_api_probe_success']+' -> '+m2['lab_api_probe_success']+' -> '+m3['lab_api_probe_success'],'API HTTP: '+m1['lab_api_http_status']+' -> '+m2['lab_api_http_status']+' -> '+m3['lab_api_http_status'], 'System endpoint HTTP '+str(sc),*sy.strip().splitlines(),'Prometheus scrape, alert firing, Grafana: NOT TESTED'])
  finally:
   if p.poll() is None: stop(p)
   if e is not None and e.poll() is None: stop(e)
print('All local checks completed:')
for f in sorted(EV.glob('*.txt')):print(f.name, f.stat().st_size)
