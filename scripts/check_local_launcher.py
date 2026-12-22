from pathlib import Path
from tempfile import TemporaryDirectory
import os
import subprocess
import shutil
ROOT = Path(__file__).resolve().parents[1]
with TemporaryDirectory() as temp:
    root=Path(temp); project=root/'project';project.mkdir()
    shutil.copy(ROOT/'start.sh', project/'start.sh')
    (project/'compose.yaml').write_text('services: {}\n')
    (project/'.env.example').write_text('APP_NAME=Cloud Application\n')
    (project/'.env').write_text('ORIGINAL=do not touch\n')
    (project/'secrets').mkdir();(project/'secrets/lab_db_password').write_text('original')
    bin_dir=root/'bin';bin_dir.mkdir();log=root/'calls.log'
    (bin_dir/'docker').write_text('''#!/bin/bash
printf '%s\\n' "$*" >> "$MOCK_LOG"
if [[ "$1" == context ]]; then echo "${MOCK_ENDPOINT:-unix:///var/run/docker.sock}"; fi
if [[ "$1" == info && "$*" == *OSType* ]]; then echo linux; fi
if [[ "$1" == volume && "$2" == inspect ]]; then [ "${MOCK_VOLUME:-0}" = 1 ]; exit; fi
if [[ "$1" == compose && "$*" == *'up -d'* && "${MOCK_UP_FAIL:-0}" == 1 ]]; then exit 1; fi
exit 0
''')
    (bin_dir/'curl').write_text('''#!/bin/bash
if [[ "$*" == */service-count ]]; then echo '{"services":3}'; else echo '{"status":"ok"}'; fi
''')
    for exe in bin_dir.iterdir():exe.chmod(0o755)
    env=dict(os.environ, PATH=f'{bin_dir}:{os.environ["PATH"]}',MOCK_LOG=str(log))
    env.pop('DOCKER_HOST',None)
    def run(*args,extra=None,code=0):
        p=subprocess.run(['bash','start.sh',*args],cwd=project,env=env|(extra or {}),text=True,capture_output=True)
        assert p.returncode==code,(p.returncode,p.stdout,p.stderr)
        return p
    p=run('--port','8086')
    assert 'http://127.0.0.1:8086/docs' in p.stdout
    secret=project/'.local-run/cloudapp-local/secrets/lab_db_password'
    old=secret.read_text()
    assert len(old)==64
    assert (project/'secrets/lab_db_password').read_text()=='original'
    assert (project/'.env').read_text()=='ORIGINAL=do not touch\n'
    print('PASS initial startup flow and independent config / secrets')
    p=run('--skip-build',extra={'MOCK_VOLUME':'1'})
    assert 'http://127.0.0.1:8086/docs' in p.stdout
    assert secret.read_text()==old
    print('PASS repeated start, saved port, existing credentials preserved')
    run('--stop')
    assert ' stop' in log.read_text()
    assert 'down -v' not in log.read_text()
    print('PASS stop without deleting containers or data')
    run('--project','missing-secrets',extra={'MOCK_VOLUME':'1'},code=1)
    assert not (project/'.local-run/missing-secrets').exists()
    print('PASS existing volume without credentials is blocked')
    run('--project','remote',extra={'MOCK_ENDPOINT':'ssh://remote'},code=1)
    assert not (project/'.local-run/remote').exists()
    print('PASS remote Docker context blocked')
    run('--project','port-conflict',extra={'MOCK_UP_FAIL':'1'},code=1)
    print('PASS failed startup returns nonzero')
