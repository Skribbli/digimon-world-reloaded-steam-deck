"""Exercise the generated Exec line with a fake child process, never a real install."""
import hashlib
from pathlib import Path
import runpy
import shlex
import subprocess
import sys
import tempfile
from unittest.mock import patch

root = Path(__file__).resolve().parent
builder = runpy.run_path(str(root / 'build_desktop.py'))
original = (root / 'Install-Reloaded.desktop').read_bytes()
assert builder['render']() == original
assert builder['checksums'](original).encode() == (root / 'SHA256SUMS').read_bytes()
assert b'\r' not in original
entries = [x for x in original.decode().splitlines() if x.startswith('Exec=')]
assert len(entries) == 1
parts = shlex.split(entries[0][5:])
assert len(parts) == 5 and parts[:3] == ['/usr/bin/python3', '-I', '-c']
assert parts[4] == '%k' and entries[0].count('%') == 1
assert 'Terminal=false' in original.decode().splitlines()
bootstrap = compile(parts[3], 'desktop Exec', 'exec')
expected = builder['payload']()
assert hashlib.sha256(expected).hexdigest() in parts[3]
assert original.count(b'[Desktop Entry]') == 1
print('OK reproducible build, exact source hash, one separate desktop path argument.')


def try_launch(args, expected_path=None):
    with patch.object(subprocess, 'run') as child, patch.object(subprocess, 'call', return_value=0) as error:
        child.return_value.returncode = 0
        with patch.object(sys, 'argv', ['-c', *args]):
            try:
                exec(bootstrap, {})
            except SystemExit as exc:
                assert exc.code == (0 if expected_path is not None else 1), exc
            else:
                raise AssertionError('Launcher did not exit')
        if expected_path is not None:
            error.assert_not_called()
            child.assert_called_once_with(['/usr/bin/python3', '-I', '-', str(expected_path), '--check'],
                                          input=expected)
        else:
            child.assert_not_called()
            assert error.call_count == 1 and error.call_args.args[0][:2] == ['/usr/bin/kdialog', '--error']


with tempfile.TemporaryDirectory() as directory:
    path = Path(directory) / "Deck's helper #2 100% (copy) + é.desktop"
    for data in (original, b'#!/usr/bin/env xdg-open\n' + original, original.replace(b'\n', b'\r\n')):
        path.write_bytes(data)
        try_launch([str(path), '--check'], path)
        if sys.platform != 'win32':
            try_launch([path.as_uri(), '--check'], path)
            try_launch([path.as_uri().replace('file:///', 'file://localhost/'), '--check'], path)
    print('OK paths with spaces and punctuation, KDE trust header and line endings.')
    for data in (original[:-120], original.replace(b'#|import ', b'#|#import ', 1), b''):
        path.write_bytes(data)
        try_launch([str(path)])
    path.write_bytes(original)
    for args in ([], ['%k'], ['https://example.invalid/launcher.desktop'],
                 ['file://other-host/tmp/launcher.desktop'], [str(path.parent / 'missing.desktop')]):
        try_launch(args)
print('OK corrupt, remote, incomplete and missing launchers stop before setup.')
