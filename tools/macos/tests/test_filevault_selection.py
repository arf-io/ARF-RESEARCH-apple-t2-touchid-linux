"""Exercise the Recovery launcher on two simulated internal APFS stores."""
import json
import os
from pathlib import Path
import pty
import shutil
import subprocess
import tempfile
import unittest

from uuid import UUID

WORKSPACE = Path(__file__).resolve().parents[1]
GUIDS = [str(UUID(int=i)) for i in (10, 11)]
BUDDY = """#!/usr/bin/python3
import plistlib, sys
try:
 value=plistlib.loads(open(sys.argv[-1],'rb').read())
 for key in sys.argv[2].split(':')[1:]: value=value[int(key) if isinstance(value,list) else key]
 print(str(value).lower() if isinstance(value,bool) else value)
except (IndexError, KeyError, ValueError): sys.exit(1)
"""


DISKUTIL = """#!/usr/bin/python3
import json, plistlib, sys
from pathlib import Path
state_file = Path(__file__).parent / 'state'
stores = json.loads(state_file.read_text())
args = sys.argv[1:]
def emit(value):
    sys.stdout.buffer.write(plistlib.dumps(value))
if args == ['apfs', 'list', '-plist']:
    containers = []
    for store in reversed(stores):
        volume = {'DeviceIdentifier': store['data'], 'Roles': ['Data']}
        if store['locked'] is not None:
            volume['Locked'] = store['locked']
        containers.append({'PhysicalStores': [{'DeviceIdentifier': store['physical']}], 'Volumes': [volume]})
    emit({'Containers': containers})
elif args[:2] == ['info', '-plist']:
    for store in stores:
        if args[-1] == store['physical']:
            emit({'DiskUUID': store['guid'], 'Internal': True})
            break
        if args[-1] in (store['data'], store['mount']):
            emit({'DeviceIdentifier': store['data'], 'MountPoint': store['mount']})
            break
    else:
        sys.exit(1)
else:
    unlock = args[:2] == ['apfs', 'unlockVolume']
    device = args[2] if unlock else args[-1]
    store = next(s for s in stores if s['data'] == device)
    store['ops'].append(args)
    if unlock:
        assert args[-1] == '-nomount' and store['locked'] is True
        if store.get('reject'):
            state_file.write_text(json.dumps(stores))
            sys.exit(1)
        store['locked'] = False
    elif args[0] == 'mount':
        assert args[1:3] == ['readOnly', '-mountPoint'] and store['locked'] is False
        store['mount'] = args[3]
    elif args[0] == 'unmount':
        store['mount'] = ''
    else:
        sys.exit(1)
    state_file.write_text(json.dumps(stores))
"""


class FileVaultSelection(unittest.TestCase):
    def run_check(self, locks, *, same_device=False, reject=False):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / 'tools/macos'
            root.mkdir(parents=True)
            tools = {'diskutil': DISKUTIL, 'buddy': BUDDY, 'stat': '#!/bin/sh\necho 24\n'}
            for name, script in tools.items():
                path = root / name
                path.write_text(script)
                path.chmod(0o700)
            shutil.copy(WORKSPACE / 'apfs-store.sh', root)
            layout = root / 'stores.tsv'
            layout.write_text(f'catalina {GUIDS[0]}\ntahoe-target {GUIDS[1]}\n')
            stores = []
            for i, locked in enumerate(locks):
                data = 'disk5s1' if same_device else f'disk{5+i}s1'
                stores.append(dict(guid=GUIDS[i], physical=f'disk0s{3-i}', data=data,
                                   locked=locked, ops=[], reject=reject,
                                   mount=tmp if locked is False else ''))
            (root / 'state').write_text(json.dumps(stores))
            launcher = root / 'Prove-Catalina-Data.command'
            launcher.write_text((WORKSPACE / launcher.name).read_text()
                                .replace('/usr/sbin/diskutil', str(root / 'diskutil'))
                                .replace('/usr/libexec/PlistBuddy', str(root / 'buddy'))
                                .replace('/usr/bin/stat', str(root / 'stat')))
            master, slave = pty.openpty()
            try:
                run = subprocess.run(['bash', str(launcher)], stdin=slave, capture_output=True,
                                     text=True, timeout=45)
            finally:
                os.close(master)
                os.close(slave)
            receipt, = (Path(tmp) / 'evidence/local/filevault').glob('catalina-data.*')
            self.assertIn(receipt.read_text().splitlines()[-1], run.stdout, run.stderr)
            return run.returncode, receipt.read_text(), json.loads((root / 'state').read_text())

    def test_selects_locked_store_and_keeps_other_mount(self):
        for locks, selected in [((False, True), 1), ((True, False), 0), ((True, True), 0),
                                ((None, True), 1)]:
            with self.subTest(locks=locks):
                status, receipt, stores = self.run_check(locks)
                self.assertEqual(status, 0, receipt)
                self.assertIn('physical_gpt_uuid=' + GUIDS[selected], receipt)
                self.assertIn('result=unlocked-and-catalog-readable', receipt)
                self.assertEqual([op[0] for op in stores[selected]['ops']], ['apfs', 'mount', 'unmount'])
                self.assertFalse(stores[1-selected]['ops'])

    def test_both_open(self):
        status, receipt, stores = self.run_check((False, False))
        self.assertEqual(status, 0, receipt)
        self.assertIn('result=already-unlocked-and-catalog-readable', receipt)
        self.assertFalse(any(s['ops'] for s in stores))

    def test_no_known_state_or_ambiguous_device(self):
        for locks, duplicate, reason in [((None, None), False, 'no-identifiable-data-volume'),
                                         ((True, True), True, 'ambiguous-data-device')]:
            status, receipt, stores = self.run_check(locks, same_device=duplicate)
            self.assertNotEqual(status, 0)
            self.assertIn('result=' + reason, receipt)
            self.assertFalse(any(s['ops'] for s in stores))

    def test_failed_password_stops_at_one_store(self):
        status, receipt, stores = self.run_check((True, True), reject=True)
        self.assertNotEqual(status, 0)
        self.assertIn('result=unlock-failed', receipt)
        self.assertEqual(len(stores[0]['ops']), 1)
        self.assertFalse(stores[1]['ops'])


if __name__ == '__main__':
    unittest.main()
