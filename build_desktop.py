"""Build the single, readable KDE launcher using the tested helper source."""
from pathlib import Path
import hashlib
import sys

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / 'Install-Reloaded.sh'
DESKTOP = ROOT / 'Install-Reloaded.desktop'
VERSION = (ROOT / 'VERSION').read_text(encoding='utf-8').strip()


def payload():
    raw = SOURCE.read_bytes()
    if b'\r' in raw or raw.count(b'DWR_PYTHON') != 2:
        raise ValueError('Check the helper line endings and here-document markers')
    start = raw.index(b"<<'DWR_PYTHON'\n") + len(b"<<'DWR_PYTHON'\n")
    end = raw.index(b'\nDWR_PYTHON\n', start) + 1
    code = raw[start:end]
    compile(code, SOURCE.name, 'exec')
    return code


def bootstrap(digest):
    # %k is a separate argument. Never put a user-supplied path inside code.
    # Only the launcher itself is read. No shell, URL fetch, PATH search or temp file.
    # The hash detects accidental corruption, not an attacker replacing this whole file.
    commands = [
        'import sys,hashlib,subprocess,urllib.parse as u',
        'from pathlib import Path',
        "a=sys.argv[1] if len(sys.argv)>1 else ''",
        "v=u.urlsplit(a) if a.startswith('file:') else None",
        "p=Path(a if not v else u.unquote(v.path) if v.netloc in ('','localhost') else '')",
        "lines=p.read_bytes().splitlines() if p.is_absolute() and p.is_file() else []",
        "code=b''.join(line[2:]+bytes([10]) for line in lines if line.startswith(b'#|'))",
        "hashlib.sha256(code).hexdigest()=='" + digest + "' or sys.exit(subprocess.call(["
        "'/usr/bin/kdialog','--error','Cannot read the complete Reloaded helper. "
        "Save the .desktop file locally and download it again.']) or 1)",
        "sys.exit(subprocess.run(['/usr/bin/python3','-I','-',str(p),*sys.argv[2:]],input=code).returncode)",
    ]
    command = ';'.join(commands)
    if any(c in command for c in ('"', '\\', '%', '$', chr(96), '\n', '\r')):
        raise ValueError('Unsafe desktop Exec quoting')
    return 'Exec=/usr/bin/python3 -I -c "' + command + '" %k'


def render():
    code = payload()
    digest = hashlib.sha256(code).hexdigest()
    header = [
        '[Desktop Entry]',
        'Version=1.0',
        'Type=Application',
        'Name=Install Digimon World Reloaded',
        'GenericName=Steam Deck setup helper',
        'Comment=Unofficial installer for Steam and Proton. Requires your own USA disc and the official installer.',
        'Icon=applications-games',
        'Terminal=false',
        'StartupNotify=false',
        'Categories=Game;',
        'TryExec=/usr/bin/python3',
        bootstrap(digest),
        '',
        '# Steam Deck helper ' + VERSION + ' | Generated with build_desktop.py.',
        '# The Python lines below are the full setup program. Each starts with #|.',
        '# Open in Dolphin on SteamOS. The launcher does not download or unpack any helper code.',
        '# Source: https://github.com/Skribbli/digimon-world-reloaded-steam-deck',
        '#',
    ]
    header.extend('# ' + line if line else '#' for line in
                  (ROOT / 'LICENSE').read_text(encoding='utf-8').splitlines())
    return ('\n'.join(header) + '\n\n').encode('utf-8') + b''.join(
        b'#|' + line + b'\n' for line in code[:-1].split(b'\n'))


def checksums(desktop):
    return ''.join(hashlib.sha256(data).hexdigest() + '  ' + name + '\n'
                   for name, data in [(DESKTOP.name, desktop), (SOURCE.name, SOURCE.read_bytes())])


if __name__ == '__main__':
    artifact = render()
    sums = checksums(artifact).encode()
    manifest = ROOT / 'SHA256SUMS'
    if sys.argv[1:] == ['--check']:
        if DESKTOP.read_bytes() != artifact or manifest.read_bytes() != sums:
            sys.exit('Stale .desktop or SHA256SUMS. Rebuild from the reviewed source.')
    elif not sys.argv[1:]:
        DESKTOP.write_bytes(artifact)
        manifest.write_bytes(sums)
    else:
        sys.exit('Usage: python3 build_desktop.py [--check]')
    print(sums.decode(), end='')
