"""Prepare a signed local appcast for the ZIP just created by make dist."""
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from zipfile import ZipFile


ACCOUNT = 'org.blood-lab.vena'
SDK = Path('target/sparkle/bin')
SPARKLE = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'


def verify(path, *signature):
    subprocess.run([SDK / 'sign_update', '--account', ACCOUNT, '--verify', path, *signature], check=True)


def signed_items(feed):
    verify(feed)
    channel = ET.parse(feed).find('channel')
    if channel is None or [e.text for e in channel.findall(SPARKLE + 'bundleIdentifier')] != [ACCOUNT]:
        sys.exit('Expected a signed appcast for Vena only.')
    return channel.findall('item')


archive = Path(sys.argv[1])
with ZipFile(archive) as package:
    plist = package.read('Vena.app/Contents/Info.plist')
if plist != Path('Info.plist').read_bytes():
    sys.exit('The release ZIP does not match Info.plist. Rebuild Vena.')
info = plistlib.loads(plist)
version = info['CFBundleShortVersionString']
build = info['CFBundleVersion']
prefix = f'https://github.com/francarraras/vena/releases/download/v{version}/'
download = prefix + archive.name
if not build.isdecimal() or int(build) < 1:
    sys.exit('CFBundleVersion must be a positive integer.')
security = ('SUVerifyUpdateBeforeExtraction', 'SURequireSignedFeed', 'SURequireFeedBundleIdentifier')
if info['CFBundleIdentifier'] != ACCOUNT or not all(info.get(k) is True for k in security):
    sys.exit('Expected Vena with signed, bundle-specific feeds and pre-extraction verification.')
if info['SUFeedURL'] != 'https://raw.githubusercontent.com/francarraras/vena/main/appcast.xml':
    sys.exit('The release must use the Vena appcast.')
key = subprocess.check_output([SDK / 'generate_keys', '--account', ACCOUNT, '-p'], text=True).strip()
if not key or key != info['SUPublicEDKey']:
    sys.exit(f'The Sparkle key for {ACCOUNT} does not match SUPublicEDKey.')

# generate_appcast scans its entire input directory and rewrites the feed in place.
with tempfile.TemporaryDirectory(dir='target') as staging:
    feed = Path(staging) / 'appcast.xml'
    shutil.copyfile('appcast.xml', feed)
    for item in signed_items(feed):
        previous = item.findtext(SPARKLE + 'version', '')
        if not previous.isdecimal() or int(build) <= int(previous):
            sys.exit('Increase CFBundleVersion beyond every build in appcast.xml.')
        if any(e.get('url') == download for e in item.findall('enclosure')):
            sys.exit('Increase CFBundleShortVersionString to give the new ZIP a unique URL.')

    os.link(archive, feed.parent / archive.name)
    subprocess.run([SDK / 'generate_appcast', '--account', ACCOUNT, '--maximum-deltas', '0',
                    '--download-url-prefix', prefix, '--versions', build, staging], check=True)
    items = signed_items(feed)
    if (not items or items[0].findtext(SPARKLE + 'version') != build
            or items[0].findtext(SPARKLE + 'shortVersionString') != version):
        sys.exit('The new release is missing from the generated appcast.')
    enclosure = items[0].find('enclosure')
    if (enclosure is None or enclosure.get('url') != download
            or enclosure.get('length') != str(archive.stat().st_size)
            or not enclosure.get(SPARKLE + 'edSignature')):
        sys.exit('The generated appcast does not describe the signed release ZIP.')
    verify(archive, enclosure.attrib[SPARKLE + 'edSignature'])
    feed.replace('target/appcast.xml')
    print(f'Verified target/appcast.xml for {download}')
