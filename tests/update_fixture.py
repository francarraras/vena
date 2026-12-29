"""After make check: /usr/bin/python3 tests/update_fixture.py

Open the printed .app with Launch Services. In another terminal, change the
mode file before each manual check. In slow mode, close Settings and dismiss the
launcher during download. The update window must stay visible through relaunch.
Quit the clone before stopping this server.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import plistlib
import secrets
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlsplit


TARGET = Path(__file__).resolve().parents[1] / 'target'
HOST = '127.0.0.1'


def prepare(root, origin, archive):
    name = 'VenaQA-' + secrets.token_hex(4)
    app = root / f'{name}.app'
    home = root / 'home'
    home.mkdir()
    # Use Control-Option-Shift-Command-V, not a regular installation's shortcut.
    (home / 'library.json').write_text('{"shortcut":"custom:1b00:09","paused":true}')
    subprocess.run(['/usr/bin/ditto', TARGET / 'Vena.app', app], check=True)
    plist = app / 'Contents/Info.plist'
    info = plistlib.loads(plist.read_bytes())
    for option in ('SUVerifyUpdateBeforeExtraction', 'SURequireSignedFeed', 'SURequireFeedBundleIdentifier'):
        if info.get(option) is not True:
            raise SystemExit(f'Build target/Vena.app with {option} enabled first.')

    # Sparkle accepts a base64 Ed25519 seed. Only the public key goes to stdout.
    seed = root / 'seed'
    public = subprocess.check_output(['/usr/bin/swift', '-e', '''
import CryptoKit
import Foundation
import Darwin
umask(0o077)
let key = Curve25519.Signing.PrivateKey()
try key.rawRepresentation.base64EncodedData().write(to: URL(fileURLWithPath: "seed"))
print(key.publicKey.rawRepresentation.base64EncodedString())
'''], cwd=root, text=True).strip()

    def sign(path):
        signer = TARGET / 'sparkle/bin/sign_update'
        return subprocess.check_output([signer, '--ed-key-file', seed, '-p', path], text=True).strip()

    identifier = f'org.blood-lab.vena.test.{name}'
    executable = app / 'Contents/MacOS' / info['CFBundleExecutable']
    executable.rename(executable.with_name(name))
    info.update(CFBundleIdentifier=identifier, CFBundleExecutable=name, CFBundleName=name,
                CFBundleDisplayName=name, SUFeedURL=f'{origin}/appcast.xml', SUPublicEDKey=public)
    info.setdefault('LSEnvironment', {})['VENA_HOME'] = str(home)
    ats = info.setdefault('NSAppTransportSecurity', {})
    ats.setdefault('NSExceptionDomains', {})[HOST] = {'NSExceptionAllowsInsecureHTTPLoads': True}

    def set_version(version, build):
        info.update(CFBundleShortVersionString=version, CFBundleVersion=build)
        plist.write_bytes(plistlib.dumps(info))
        subprocess.run(['/usr/bin/codesign', '--force', '--sign', '-', app], check=True)

    # Package the newer build first so only one launchable bundle ever exists.
    version, build = info['CFBundleShortVersionString'], info['CFBundleVersion']
    prefix, patch = version.rsplit('.', 1)
    new_version, new_build = f'{prefix}.{int(patch) + 1}', str(int(build) + 1)
    set_version(new_version, new_build)
    subprocess.run(['/usr/bin/ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', app, archive], check=True)
    set_version(version, build)
    signature = sign(archive)

    def feed(zip_name=None, bundle_id=identifier):
        item = '' if not zip_name else f'''<item>
<title>Version {new_version}</title>
<sparkle:version>{new_build}</sparkle:version>
<sparkle:shortVersionString>{new_version}</sparkle:shortVersionString>
<description>Local update test for {name}.</description>
<enclosure url="{origin}/{zip_name}" type="application/octet-stream"
           length="{archive.stat().st_size}" sparkle:edSignature="{signature}"/>
</item>'''
        xml = root / 'appcast.xml'
        xml.write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel><title>Vena QA</title>
<sparkle:bundleIdentifier>{bundle_id}</sparkle:bundleIdentifier>
{item}
</channel></rss>
''')
        sign(xml)
        return xml.read_bytes()

    update = feed(archive.name)
    feeds = {'empty': feed(), 'tampered': update.replace(b'Vena QA', b'Vena XX'),
             'wrong-id': feed(archive.name, identifier + '.other'),
             'corrupt': feed('corrupt.zip'), 'slow': feed('slow.zip'), 'update': update}
    seed.unlink()
    return app, feeds


def serve(root):
    mode = root / 'mode'
    mode.write_text('empty\n')
    archive = root / 'update.zip'

    class Handler(BaseHTTPRequestHandler):
        def headers_for(self, content_type, length):
            self.send_response(200)
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Content-Type', content_type)
            self.send_header('Content-Length', str(length))
            self.end_headers()

        def do_GET(self):
            path = urlsplit(self.path).path
            if path == '/appcast.xml':
                selected = mode.read_text().strip()
                if selected not in feeds:
                    return self.send_error(500, 'Unknown fixture mode')
                self.log_message('Serving %s', selected)
                data = feeds[selected]
                self.headers_for('application/xml', len(data))
                self.wfile.write(data)
            elif path in ('/' + archive.name, '/corrupt.zip', '/slow.zip'):
                self.headers_for('application/zip', archive.stat().st_size)
                with archive.open('rb') as stream:
                    if path == '/corrupt.zip':
                        # Flip a ZIP timestamp bit, keeping the length and payload intact.
                        header = bytearray(stream.read(11))
                        header[10] ^= 1
                        self.wfile.write(header)
                    elif path == '/slow.zip':
                        # Leave time to close other windows during a real transfer.
                        self.wfile.write(stream.read(65536))
                        time.sleep(6)
                    shutil.copyfileobj(stream, self.wfile)
            else:
                self.send_error(404)

    with ThreadingHTTPServer((HOST, 0), Handler) as server:
        app, feeds = prepare(root, f'http://{HOST}:{server.server_port}', archive)
        print(app, flush=True)
        print(f'Modes: {", ".join(feeds)} (starts empty)\n'
              f'Example: echo update > {shlex.quote(str(mode))}\n'
              'Check again after relaunch without changing mode. Quit the clone, then press Ctrl-C.',
              file=sys.stderr, flush=True)
        server.serve_forever()


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    signal.signal(signal.SIGHUP, signal.default_int_handler)
    try:
        with tempfile.TemporaryDirectory(prefix='vena-update-') as tmp:
            serve(Path(tmp).resolve())
    except KeyboardInterrupt:
        pass
