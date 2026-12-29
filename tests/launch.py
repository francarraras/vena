"""Launch real temporary app bundles, never the user's applications or documents."""
import json
import os
import plistlib
from pathlib import Path
import select
import subprocess
import tempfile


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp).resolve()
    env = {**os.environ, 'VENA_HOME': str(root), 'VENA_TEST_LAUNCH': 'missing'}
    exe = 'target/VenaQA'

    def run(*args):
        subprocess.run([exe, *args], env=env, check=True, timeout=15)

    def receiver(name):
        bundle = root / f'{name}.app'
        content = bundle / 'Contents'
        program = content / 'MacOS' / 'acknowledge'
        program.parent.mkdir(parents=True)
        info = dict(CFBundleExecutable=program.name, CFBundlePackageType='APPL',
                    CFBundleIdentifier=f'org.blood-lab.vena.test.{name}.{root.name}',
                    CFBundleName=name, LSBackgroundOnly=True)
        (content / 'Info.plist').write_bytes(plistlib.dumps(info))
        os.mkfifo(root / name)
        program.write_text(f'#!/bin/sh\nprintf "{name}\\n" > "$(dirname "$0")/../../../{name}"\n')
        program.chmod(0o700)
        return bundle

    first, second = receiver('First'), receiver('Second')
    pipes = {os.open(root / name, os.O_RDWR | os.O_NONBLOCK): name for name in ('First', 'Second')}
    try:
        run('workspace', 'Launch check', first, second)
        second.rename(root / 'Away.app')
        run()
        assert not json.loads((root / 'library.json').read_text())['recent']
        assert not select.select(list(pipes), [], [], 0)[0], 'part of an unavailable workspace launched'
        (root / 'Away.app').rename(second)
        env['VENA_TEST_LAUNCH'] = 'ready'
        run()
        for fd, name in pipes.items():
            assert select.select([fd], [], [], 6)[0], f'{name} never launched'
            assert os.read(fd, 128).decode() == f'{name}\n'
        assert json.loads((root / 'library.json').read_text())['recent'] == ['@Launch check']
    finally:
        for fd in pipes:
            os.close(fd)
    print('Launch Services: both workspace apps acknowledged; unavailable member and history checked')
