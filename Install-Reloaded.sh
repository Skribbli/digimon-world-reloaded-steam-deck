#!/bin/bash
# Unofficial Digimon World Reloaded helper for Steam Deck. Version 0.4 (beta).
# Desktop Mode: use Install-Reloaded.desktop or run this file in Konsole. No sudo.
# Only the original installer and your own US disc are used. No game files here.
# Game install, updates and first launch stay in the official launcher.
# Recovery: rerun this file. Private Steam backups are in
# ~/Games/DigimonWorldReloaded/DeckSetup/backups. Never share those backups.
# The optional --check flag checks Steam without starting it or writing files.
if [[ ! -x /usr/bin/python3 ]]; then
    kdialog --error "This helper needs Python 3, normally included in SteamOS."
    exit 1
fi
exec /usr/bin/python3 -I - "$0" "$@" <<'DWR_PYTHON'
from pathlib import Path
from contextlib import contextmanager
import hashlib, html, os, re, shutil, stat, struct, subprocess as sp, sys, tempfile, time, zlib
import fcntl

APP = 'Digimon World Reloaded'
TITLE = 'Reloaded for Steam Deck  |  Unofficial setup 0.4'
HOME = Path.home()
STEAM = (HOME / '.local/share/Steam').resolve()
CONFIG = STEAM / 'config/config.vdf'
LOG = STEAM / 'logs/gameprocess_log.txt'
ROOT = HOME / 'Games/DigimonWorldReloaded'
WORK = ROOT / 'DeckSetup'
SOURCE = ROOT / 'Source'
SETUP = WORK / 'DigimonWorldReloaded-Setup.exe'
MARK = WORK / 'install-state'
EXE = APP + ' Launcher.exe'
SHA_DISC = '5611645da66183e30d11fb6c11a2784ff47e1fdb'
OPTIONS = '/SP- /SILENT /NORESTART /NOCLOSEAPPLICATIONS /MERGETASKS=!desktopicon'
EMPTY = b'\0shortcuts\0\x08\x08'
Q = lambda path: '"' + str(path) + '"'
ID = zlib.crc32((Q(SETUP) + APP).encode()) | 0x80000000
GAME_ID = (ID << 32) | 0x02000000
PFXROOT = STEAM / 'steamapps/compatdata' / str(ID)
USER = PFXROOT / 'pfx/drive_c/users/steamuser/AppData'
LAUNCHER = USER / 'Local/Programs' / APP / EXE
PREFS = USER / 'Roaming' / APP
URI = 'steam://rungameid/' + str(GAME_ID)
TOOL = 'proton_11'
os.umask(0o077)

class Problem(Exception): pass
class Cancel(Exception): pass

def require(ok, msg):
    if not ok:
        raise Problem(msg)

def dialog(opt, *args, title=TITLE):
    proc = sp.run(['/usr/bin/kdialog','--title', title, opt, *map(str,args)],
                  text=True, stdout=sp.PIPE)
    if proc.returncode != 0:
        if proc.returncode == 1:
            raise Cancel()
        raise Problem('A desktop dialog could not open. Run this in Steam Deck Desktop Mode.')
    return proc.stdout.rstrip('\n')

def info(msg):
    dialog('--msgbox',msg)

def ask(msg):
    dialog('--yesno',msg)

def select(folder, mask, prompt):
    result = dialog('--getopenfilename', str(folder) + '/',mask,title=prompt)
    if not result:
        raise Cancel()
    return Path(result)

@contextmanager
def progress(message):
    print(message, flush=True)
    p = None
    try:
        if Path('/usr/bin/zenity').is_file():
            p = sp.Popen(['/usr/bin/zenity','--progress','--pulsate','--no-cancel',
                          '--auto-close','--width=465','--title='+TITLE,'--text='+message],
                         stdin=sp.PIPE, stdout=sp.DEVNULL, stderr=sp.DEVNULL)
        yield
    finally:
        if p is not None:
            try:
                p.stdin.close()
                p.wait(timeout=2)
            except (BrokenPipeError,sp.TimeoutExpired):
                p.terminate()

def digest(path, kind):
    h = hashlib.new(kind)
    with path.open('rb') as f:
        for chunk in iter(lambda:f.read(1024*1024),b''):
            h.update(chunk)
    return h.hexdigest()

def choose_installer():
    path=select(HOME/'Downloads','*.[eE][xX][eE]','Choose your Reloaded setup EXE from the project Discord')
    require(path.is_absolute() and path.suffix.lower()=='.exe' and not path.is_symlink()
            and path.is_file() and path.stat().st_size>0,
            'Choose the downloaded setup .exe file itself.')
    return path

def copy_installer(path,folder):
    # Keep a fixed target for Steam's shortcut ID, even if the selected file was renamed.
    # Stage before replacing so an interrupted copy cannot leave a partial setup EXE.
    flags=os.O_RDONLY | getattr(os,'O_BINARY',0) | getattr(os,'O_NOFOLLOW',0) | getattr(os,'O_NONBLOCK',0)
    with tempfile.TemporaryDirectory(dir=folder) as td:
        tmp=Path(td)/SETUP.name
        with os.fdopen(os.open(path,flags),'rb') as src, tmp.open('xb') as out:
            require(stat.S_ISREG(os.fstat(src.fileno()).st_mode), 'Choose a local setup file.')
            shutil.copyfileobj(src,out)
            require(out.tell()>0,'The selected file was empty. Download the installer again.')
            out.flush()
            os.fsync(out.fileno())
        os.replace(tmp,folder/SETUP.name)

def launcher_ready():
    return not LAUNCHER.is_symlink() and LAUNCHER.is_file() and LAUNCHER.stat().st_size>0

def verify_disc(cue):
    require(cue.is_file() and cue.suffix.lower()=='.cue' and cue.stat().st_size <= 8192,
            'Select the small .cue file from your USA Digimon World disc.')
    try:
        data=cue.read_text('utf-8-sig')
    except UnicodeError:
        raise Problem('The cue sheet could not be read. Use a plain UTF-8 cue sheet.')
    m=re.fullmatch(r'\s*FILE\s+"([^"\r\n]+\.bin)"\s+BINARY\s+TRACK\s+0?1\s+MODE2/2352\s+INDEX\s+0?1\s+00:00:00\s*',data,re.I)
    require(m,'This helper supports the single-track USA BIN/CUE dump. Check your cue sheet.')
    bn=m.group(1)
    for name in (bn,cue.name):
        require(not re.search(r'[<>:"/\\|?*\x00-\x1f]',name) and len(name.encode())<=180,
                'The CUE and BIN must have plain file names and be in the same folder.')
    disc=cue.with_name(bn)
    require(disc.is_file() and not disc.is_symlink(),
            'The BIN named in your cue sheet is missing. Check spelling and capitals and keep both files together.')
    require(disc.stat().st_size==381771936 and digest(disc,'sha1')==SHA_DISC,
            'This helper supports the verified USA Digimon World (SLUS-01032) disc. '
            'Your BIN did not match. Check your own disc dump.')
    return disc

def inputs(installer):
    info('Now choose the .cue file from your own USA copy of Digimon World.\n\n'
         'Keep the .bin beside it. The helper will copy both to your Games folder.')
    cue=select(installer.parent,'*.cue *.CUE','Select your USA disc cue sheet')
    with progress('Checking the USA disc and its matching BIN file...'):
        disc=verify_disc(cue)
    return installer,cue,disc

def new_file(path,data):
    with path.open('xb') as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())

def stage(uid,files):
    installer,cue,disc=files
    require(not ROOT.exists() and not ROOT.is_symlink(),
            'The Reloaded folder already exists. It was left alone to protect any previous install.')
    ROOT.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.dwr-',dir=ROOT.parent) as td:
        tmp=Path(td)
        work=tmp/WORK.name
        src=tmp/SOURCE.name
        work.mkdir()
        src.mkdir()
        copy_installer(installer,work)
        shutil.copyfile(cue,src/cue.name)
        shutil.copyfile(disc,src/disc.name)
        verify_disc(src/cue.name)
        new_file(work/MARK.name, ('v1 '+uid+' '+str(ID)+'\n'+cue.name+'\n').encode())
        require(not ROOT.exists() and not ROOT.is_symlink(),'The target directory has changed. Try again.')
        tmp.rename(ROOT)

def resume(uid):
    require(MARK.is_file() and not MARK.is_symlink() and not ROOT.is_symlink()
            and not WORK.is_symlink() and not SOURCE.is_symlink(),
            'This looks like a different Reloaded installation. No files were replaced.')
    lines=MARK.read_text().splitlines()
    require(len(lines)==2 and lines[0]=='v1 '+uid+' '+str(ID) and Path(lines[1]).name==lines[1],
            'The saved setup belongs to another Steam profile or location. Nothing was overwritten.')
    return SOURCE/lines[1]

# Binary KeyValues. Parse boundaries, keep all other shortcuts byte-for-byte.
def parse(data):
    def cstr(i):
        j=data.index(b'\0',i)
        return data[i:j],j+1
    def group(i,depth):
        require(depth<=10,'Unsupported nested shortcut data.')
        fields={}
        while data[i]!=8:
            typ=data[i]
            name,i=cstr(i+1)
            key=name.lower()
            require(key not in fields,'Duplicate fields in Steam shortcuts. No changes made.')
            start=i
            if typ==0:
                val,i=group(i,depth+1)
            elif typ==1:
                val,i=cstr(i)
            elif typ==2:
                val=struct.unpack_from('<I',data,i)[0]
                i+=4
            elif typ==7:
                val=struct.unpack_from('<Q',data,i)[0]
                i+=8
            else:
                raise Problem('Unknown Steam shortcuts format. No changes made.')
            fields[key]=(val,start,i)
        return fields,i+1
    try:
        root,end=group(0,0)
        assert len(root)==1 and end==len(data)
        rows=root[b'shortcuts'][0]
        assert isinstance(rows,dict)
        out={}
        for k,(item,start,stop) in rows.items():
            assert k.isdigit() and type(item[b'appid'][0]) is int
            assert isinstance(item[b'appname'][0],bytes) and isinstance(item[b'exe'][0],bytes)
            out[int(k)]=item
        assert len(out)==len(rows)
        return out
    except (AssertionError,KeyError,TypeError,IndexError,ValueError,struct.error):
        raise Problem('Steam shortcuts could not be safely parsed. Your file was left intact.')

def field(row,key):
    return row.get(key,(b'',))[0]

def status(data):
    rows=parse(data)
    matches=[]
    for row in rows.values():
        name=field(row,b'appname').lower()
        exe=field(row,b'exe').lower()
        if (field(row,b'appid')==ID or b'digimon world reloaded' in name or
            b'digimonworldreloaded' in name or b'digimon world reloaded' in exe or
            b'digimonworldreloaded' in exe):
            matches.append(row)
    if not matches:
        return 'empty',None
    if len(matches)==1 and field(matches[0],b'appid')==ID:
        row=matches[0]
        exe=field(row,b'exe').strip(b'"')
        if exe==str(SETUP).encode():
            return 'installer',row
        if exe==str(LAUNCHER).encode():
            return 'ready',row
    raise Problem('A Reloaded shortcut already exists, or another shortcut uses this ID. '
                  'Use your existing entry. Nothing has been overwritten.')

def z(value):
    return str(value).encode()+b'\0'

def entry(number,exe):
    def string(k,v=''): return b'\x01'+z(k)+z(v)
    def integer(k,v=0): return b'\x02'+z(k)+struct.pack('<I',v)
    return (b'\0'+z(number)+integer('appid',ID)+string('appname',APP)
        +string('exe',Q(exe))+string('StartDir',Q(exe.parent))
        +string('icon')+string('ShortcutPath')+string('LaunchOptions',OPTIONS if exe==SETUP else '')
        +integer('IsHidden')+integer('AllowDesktopConfig',1)+integer('AllowOverlay',1)
        +integer('OpenVR')+integer('Devkit')+string('DevkitGameID')
        +integer('DevkitOverrideAppID')+integer('LastPlayTime')+string('FlatpakAppID')
        +string('sortas')+b'\0tags\0\x08\x08')

def change_shortcut(data,exe):
    current,row=status(data)
    if current=='empty':
        new=data[:-2]+entry(max(parse(data),default=-1)+1,exe)+data[-2:]
    else:
        new=data
        edits=[]
        for key,value in [(b'exe',Q(exe)),(b'startdir',Q(exe.parent)),(b'launchoptions',OPTIONS if exe==SETUP else '')]:
            require(key in row and isinstance(row[key][0],bytes),'Unsupported shortcut format.')
            edits.append((*row[key][1:],z(value)))
        for start,end,value in sorted(edits,reverse=True):
            new=new[:start]+value+new[end:]
    kind,row=status(new)
    require(kind==('ready' if exe==LAUNCHER else 'installer') and
            field(row,b'launchoptions')==(OPTIONS.encode() if exe==SETUP else b''),
            'Could not verify the new shortcut.')
    return new

# Text KeyValues: only insert at a uniquely identified Valve/Steam location.
def mapping(data,owned=False):
    def block(key,depth,parent=None):
        # Standard Steam uses tabs. Refuse an unfamiliar layout.
        pad=b'\t'*depth
        pat=rb'(?im)^'+pad+b'"'+key+rb'"[ \t]*\r?\n'+pad+rb'\{[ \t]*(\r?\n)'
        lo,hi=(parent[0],parent[1]) if parent else (0,len(data))
        hits=list(re.compile(pat).finditer(data,lo,hi))
        if not hits: return None
        require(len(hits)==1,'Ambiguous configuration section. No changes made.')
        m=hits[0]
        end=re.compile(rb'(?m)^'+pad+rb'\}[ \t]*\r?$').search(data,m.end(),hi)
        require(end,'Steam configuration is incomplete.')
        return m.end(),end.start(),m.group(1)
    steam=block(b'Steam',3)
    require(steam,'Steam has no standard configuration. Sign in once in Desktop Mode.')
    compat=block(b'CompatToolMapping',4,steam)
    sid=str(ID).encode()
    nl=steam[2]
    if compat:
        require(steam[0]<=compat[0]<compat[1]+1<=steam[1]+1,'Unexpected compatibility settings location.')
        position=compat[0]
        section=data[compat[0]:compat[1]]
        if b'"'+sid+b'"' in section:
            # The same ID also occurs under Tools and ShaderCacheManager after Steam starts.
            existing=block(sid,5,compat)
            require(owned and existing and compat[0]<=existing[0]<=existing[1]<=compat[1] and
                re.search(rb'(?m)^[ \t]*"name"[ \t]+"proton_11"[ \t]*\r?$',data[existing[0]:existing[1]]),
                'This shortcut ID has a different Proton configuration. No settings were replaced.')
            return data
    else:
        require(b'"compattoolmapping"' not in data.lower(),'Unsupported Steam compatibility configuration.')
        position=steam[0]
    lines=[b'\t'*5+line for line in (b'"'+sid+b'"',b'{',b'\t"name"\t\t"proton_11"',
                                         b'\t"config"\t\t""',b'\t"priority"\t\t"250"',b'}')]
    if not compat:
        lines=[b'\t'*4+b'"CompatToolMapping"',b'\t'*4+b'{']+lines+[b'\t'*4+b'}']
    return data[:position]+nl.join(lines)+nl+data[position:]

def read_shortcuts(file):
    if not file.exists(): return EMPTY
    require(file.is_file() and not file.is_symlink(),'Unexpected Steam shortcut file.')
    return file.read_bytes()

def atomic(path,data):
    fd,temp=tempfile.mkstemp(prefix='.dwr-',dir=path.parent)
    try:
        with os.fdopen(fd,'wb') as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        if path.exists(): shutil.copymode(path,temp)
        os.replace(temp,path)
    finally:
        if os.path.exists(temp): os.unlink(temp)

def commit(v,exe):
    require(not running(),'Steam is still open. Please exit Steam and rerun the helper.')
    require(not v.is_symlink() and not CONFIG.is_symlink(),'A Steam config file is a symbolic link. Stopped.')
    old=read_shortcuts(v)
    cfg=CONFIG.read_bytes()
    updated=change_shortcut(old,exe)
    mapped=mapping(cfg,True)
    require(mapping(mapped,True)==mapped,'Failed to verify the Proton selection.')
    if updated==old and cfg==mapped: return
    folder=WORK/'backups'
    folder.mkdir(mode=0o700,exist_ok=True)
    backup=Path(tempfile.mkdtemp(prefix=time.strftime('%Y%m%d-%H%M%S-'),dir=folder))
    if v.exists():
        new_file(backup/v.name,old)
    else:
        new_file(backup/'no-prior-shortcuts.txt',b'There was no shortcuts file before this step.\n')
    new_file(backup/CONFIG.name,cfg)
    require(not running() and old==read_shortcuts(v) and cfg==CONFIG.read_bytes(),
            'Steam changed a setting during setup. Run the helper again.')
    changed=False
    try:
        if cfg!=mapped:
            atomic(CONFIG,mapped)
            changed=True
        require(not running() and read_shortcuts(v)==old,'Steam restarted during setup. Please try again.')
        if old!=updated: atomic(v,updated)
    except BaseException:
        if changed and not running() and CONFIG.read_bytes()==mapped: atomic(CONFIG,cfg)
        raise
    require(read_shortcuts(v)==updated and CONFIG.read_bytes()==mapped,
            'Steam changed its files during verification. Backups are in the DeckSetup folder.')

def profile():
    require(CONFIG.is_file(),'Please open the built-in Steam client, sign in and run this again.')
    folders=[p for p in (STEAM/'userdata').iterdir() if p.name.isdecimal() and
            p.name!='0' and (p/'config').is_dir() and not p.is_symlink()]
    require(folders,'No Steam profile found. Sign into the built-in Steam client first.')
    if len(folders)==1:
        active=folders[0]
    else:
        login=STEAM/'config/loginusers.vdf'
        text=login.read_bytes() if login.is_file() else b''
        ids=[]
        for item in re.finditer(rb'(?ms)^\s*"([0-9]{17})"\s*\{([^{}]*)\}',text):
            if re.search(rb'(?i)"MostRecent"\s+"1"',item[2]):
                ids.append(str(int(item[1]) & 0xffffffff))
        current=[f for f in folders if f.name in ids]
        require(len(current)==1,'Multiple Steam profiles found. Sign in to the one you want and try again.')
        active=current[0]
    return active.name,active/'config/shortcuts.vdf'

def proton_installed():
    # Check the normal library and any mounted Steam libraries, including SD.
    bases=[STEAM]
    folders=STEAM/'steamapps/libraryfolders.vdf'
    if folders.is_file():
        for raw in re.findall(rb'(?im)^[ \t]*"path"\s+"(/[^"\r\n]+)"',folders.read_bytes()):
            bases.append(Path(os.fsdecode(raw)))
    return any((base/'steamapps/common/Proton 11.0/proton').is_file() and
               (base/'steamapps/appmanifest_4628710.acf').is_file() for base in bases)

def provision(cue):
    require(launcher_ready(),'The launcher has not finished installing.')
    PREFS.mkdir(parents=True,exist_ok=True)
    path=PREFS/'disque.txt'
    if not path.exists():
        # Only supply the path selected by the user. Leave validation to Reloaded.
        new_file(path,('Z:'+str(cue).replace('/','\\')+'\r\n').encode('utf-8-sig'))
    cfg=PREFS/'dw1-reglages.cfg'
    if not cfg.exists():
        # Supply the two user settings only. Preserve Esc and F1 alongside R3.
        new_file(cfg,b'[reglages]\n\nglyphes=2\n\n[controles]\n\ndw1_settings=["k:4194305:0", "k:4194332:0", "b:8"]\n')
        return True
    return False

def exists_process(pattern):
    result=sp.run(['/usr/bin/pgrep','-u',str(os.getuid()),'-x',pattern],stdout=sp.DEVNULL)
    require(result.returncode in (0,1),'Could not check running programs.')
    return result.returncode==0

def running(): return exists_process('steam')

def idle():
    require(not exists_process('reaper|wineserver|wineserver64|proton|pressure-vessel|gameoverlayui'),
            'A game or Wine session may still be running. Finish playing and close it first, then rerun this file.')

def steam(*args):
    return sp.Popen(['/usr/bin/steam',*args],stdin=sp.DEVNULL,stdout=sp.DEVNULL,
                    stderr=sp.DEVNULL,start_new_session=True,close_fds=True)

def stop():
    idle()
    if running():
        steam('-shutdown')
        for _ in range(65):
            if not running(): break
            time.sleep(1)
        require(not running(),'Steam did not close normally. Finish any Steam prompts and run this helper again.')
        time.sleep(2)
    idle()
    require(not running(),'Steam started again. Please exit Steam and retry.')

def mark_log():
    if not LOG.exists(): return (None,0)
    st=LOG.stat()
    return st.st_ino,st.st_size

def appended(mark):
    if not LOG.exists(): return b''
    ino,size=mark_log()
    start=mark[1] if ino==mark[0] and size>=mark[1] else 0
    with LOG.open('rb') as f:
        f.seek(max(start,size-2000000))
        return f.read()

def start_client():
    if running(): return
    pos=mark_log()
    steam('-silent')
    for t in range(75):
        if running() and (b'SSGL: UI mode' in appended(pos) or t>=25):
            time.sleep(3)
            return
        time.sleep(1)
    raise Problem('Steam has not finished starting. Sign in and run this file again.')

def launch_and_wait(v,installing):
    start_client()
    require(profile()[1]==v,'Steam switched profiles. Sign back into the original profile and retry.')
    marker=mark_log()
    steam(URI)
    start=b'AppID '+str(GAME_ID).encode()+b' adding PID '
    end=b'Remove '+str(ID-(1<<32)).encode()+b' from running list'
    started=False
    for t in range(1200):
        lines=appended(marker)
        started=started or start in lines
        if started and not installing: return
        if started and end in lines:
            time.sleep(3)
            require(launcher_ready(),
                    'The installer exited without the expected launcher. Keep the default destination and try again.')
            return
        if t==55 and not started:
            info('If Steam needs a sign-in, update or Proton download, let it finish. '
                 'Open your Library and press Play on Digimon World Reloaded if it has not started yet. '
                 'When the installer finishes, close any launcher window it opened so setup can continue.')
        if t==90 and installing and started:
            info('Close any installer, notice or Reloaded launcher window when it has finished. '
                 'Leave Steam open. This helper will finish the shortcut automatically.')
        time.sleep(1)
    raise Problem('Setup timed out waiting for Steam. Close the installer and launcher normally when finished. '
                  'Run the same helper again to continue. Your files have been kept.')

def check():
    uid,v=profile()
    b=read_shortcuts(v)
    rows=parse(b)
    d=CONFIG.read_bytes()
    possible=mapping(d,True)
    require(mapping(possible,True)==possible,'Unsupported Steam configuration.')
    print('Steam format OK. Shortcuts:',len(rows),'Proton 11 installed:',proton_installed())
    print('Matching library entries:',sum(b'digimon world reloaded' in field(row,b'appname').lower() for row in rows.values()))
    print('Check complete. No files changed.')

def finish(controls):
    note=('Xbox labels and right-stick click for Settings were requested. '
          'If the launcher resets them, choose Settings > Controls, set Button Names to Xbox '
          'and bind Open Settings to the right stick.' if controls else
          'Your existing preferences were kept. For Deck button labels, choose Settings > Controls > '
          'Button Names > Xbox. You can bind Open Settings to right-stick click there.')
    info('The Steam shortcut is ready. In the Reloaded launcher, select Install and let the download finish. '
         'Wait for the launcher to finish updating before pressing Play.\n\n'+note+'\n\n'
         'Leave Steam Input on the Gamepad layout. First launch may spend several minutes compiling shaders.'
         '\n\nClose the game and launcher before using Return to Gaming Mode. Find it in Library > Non-Steam.'
         '\n\nKeep the Games/DigimonWorldReloaded folder. It contains the disc copy the game uses.')

def install():
    require(os.getuid()!=0,'Run as the normal Deck user in Desktop Mode.')
    require(not exists_process('gamescope-wl') and (os.environ.get('DISPLAY') or os.environ.get('WAYLAND_DISPLAY')),
            'Use Steam > Power > Switch to Desktop, then run the helper again.')
    uid,v=profile()
    initial=read_shortcuts(v)
    phase,_=status(initial)
    owned=MARK.is_file()
    if not owned:
        require(phase=='empty' and not PFXROOT.exists() and not PFXROOT.is_symlink()
                and not ROOT.exists() and not ROOT.is_symlink(),
                'An installation, game folder or Proton prefix already exists. This helper is for fresh installs. '
                'Your files were left alone.')
    else:
        cue=resume(uid)
        require(not PFXROOT.is_symlink(),'The Proton folder is a link. No changes made.')
        if phase=='ready' and launcher_ready():
            info('Reloaded already has a shortcut. Open Steam > Library > Digimon World Reloaded > Play. '
                 'Select Install in its launcher if the game download is still needed. No changes made.')
            return
    mapping(CONFIG.read_bytes(),owned)
    idle()
    if not proton_installed():
        ask('Steam needs Proton 11.0 first. Open its Steam install window? '
            'Use your internal drive. When that download finishes, continue here.')
        steam('steam://install/4628710')
        info('Wait for Proton 11.0 to finish installing in Steam, then press OK. '
             'You can also find it by enabling Tools in the Steam Library and searching for Proton 11.0.')
        require(proton_installed(),'Proton 11.0 is not installed yet. Finish its download and rerun this file.')
    require(shutil.disk_usage(STEAM).free >= 6*1024**3,
            'Please free at least 6 GB on the internal drive for setup and the game download.')
    # Never discover or run an EXE by name, including a stale copy from a previous attempt.
    need_install=not launcher_ready()
    installer=choose_installer() if need_install else None
    message=('Resume setup' if owned else 'Install the Reloaded launcher')+' for Steam profile '+uid+'?'
    action=('Run this file through Proton with the default install settings?<br>'
            '<b>'+html.escape(str(installer))+'</b><br>'
            'The helper cannot verify who made it. Only use the setup EXE from the Reloaded project Discord.'
            if need_install else 'The launcher is installed. Setup will finish the existing shortcut.')
    ask('<qt><b>'+message+'</b><br><br>'+action+'<br><br>'
        'Setup keeps copies in Games/DigimonWorldReloaded, backs up Steam settings and sets up one '
        'Non-Steam shortcut. New preferences use Xbox labels and right-stick click for Settings.<br><br>'
        'Save your work and close games first. Steam will close and reopen up to twice. '
        'Keep this helper open. No admin password is needed.</qt>')
    if owned:
        with progress('Checking the saved USA disc copy...'):
            verify_disc(cue)
            if need_install:
                copy_installer(installer,WORK)
    else:
        files=inputs(installer)
        with progress('Making a permanent copy of your installer and disc files...'):
            stage(uid,files)
        cue=resume(uid)
    started=running()
    try:
        if need_install:
            with progress('Preparing Steam and Proton 11. Steam will reopen automatically.'):
                stop()
                require(profile()[1]==v,'Steam profile changed. Please try again.')
                commit(v,SETUP)
            with progress('Installing the Reloaded launcher. Keep the defaults if prompted.\n'
                          'Leave the disc box blank. Close any launcher window that opens during this step.'):
                launch_and_wait(v,True)
        with progress('Finishing the shortcut and controller settings. Steam will reopen.'):
            stop()
            require(profile()[1]==v,'Steam profile changed. Please try again.')
            controls=provision(cue)
            commit(v,LAUNCHER)
        with progress('Opening the official launcher. You can select Install there.'):
            launch_and_wait(v,False)
    finally:
        if started and not running():
            steam('-silent')
    finish(controls)

def main():
    if sys.argv[2:]==['--check']:
        check()
        return
    require(len(sys.argv)==2,'Run the file directly from Desktop Mode.')
    lockdir=Path(os.environ.get('XDG_RUNTIME_DIR','/run/user/'+str(os.getuid())))
    with (lockdir/'dwr-helper.lock').open('a') as lock:
        try:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:
            raise Problem('Another setup window is already open.')
        install()

if __name__=='__main__':
    try:
        main()
    except Cancel:
        sys.exit(0)
    except Exception as e:
        msg=str(e) or type(e).__name__
        print('Setup stopped. '+msg,file=sys.stderr)
        if len(sys.argv)==2 and Path('/usr/bin/kdialog').is_file():
            sp.run(['/usr/bin/kdialog','--title',TITLE,'--error',
                    'Setup stopped.\n\n'+msg+'\n\nYou can rerun this helper after resolving the issue. '
                    'Your existing game saves are never removed.'])
        sys.exit(1)
DWR_PYTHON
