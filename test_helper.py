import sys, os, tempfile, types, struct
from pathlib import Path
from unittest.mock import patch
from contextlib import nullcontext

script=Path(__file__).with_name('Install-Reloaded.sh')
src=script.read_text()
assert b'\r' not in script.read_bytes()
assert src.count('DWR_PYTHON')==2
program=src.split("<<'DWR_PYTHON'\n")[1].split('\nDWR_PYTHON\n')[0]
compiled=compile(program,'helper','exec')
if os.name=='nt':
    sys.modules['fcntl']=types.ModuleType('fcntl')
print('Embedded Python compiled, shell wrapper markers and LF verified.')
BASE=b'"InstallConfigStore"\n{\n\t"Software"\n\t{\n\t\t"Valve"\n\t\t{\n\t\t\t"Steam"\n\t\t\t{\n\t\t\t\t"Unrelated"\t"leave alone"\nREPLACE\t\t\t}\n\t\t}\n\t}\n}\n'
EXISTING=b'\t\t\t\t"CompatToolMapping"\n\t\t\t\t{\n\t\t\t\t\t"420"\n\t\t\t\t\t{\n\t\t\t\t\t\t"name"\t\t"proton_10"\n\t\t\t\t\t}\n\t\t\t\t}\n'
USER='1234567'
def load(root):
    ns={'__name__':'helper'}
    with patch.object(Path,'home',return_value=root), patch.object(sys,'argv',['-',str(script)]):
        exec(compiled,ns)
    return types.SimpleNamespace(**ns),ns
def rejects(reason,fn,cls):
    try: fn()
    except cls: return
    raise AssertionError(reason+' should have been rejected')
def existing(h):
    ident=1234567890
    row=h.entry(3,Path('elsewhere.exe')).replace(h.z(h.APP),h.z('Keep Me')).replace(struct.pack('<I',h.ID),struct.pack('<I',ident))
    return h.EMPTY[:-2]+row+h.EMPTY[-2:]
def tree(h):
    (h.STEAM/'config').mkdir(parents=True)
    (h.STEAM/'userdata'/USER/'config').mkdir(parents=True)
    h.CONFIG.write_bytes(BASE.replace(b'REPLACE',EXISTING))
    lib=h.STEAM/'steamapps'
    (lib/'common/Proton 11.0').mkdir(parents=True)
    (lib/'common/Proton 11.0/proton').touch()
    (lib/'appmanifest_4628710.acf').touch()
    uid,v=h.profile()
    v.write_bytes(existing(h))
    return v
with tempfile.TemporaryDirectory() as t:
    root=Path(t)
    h,ns=load(root)
    for block in (EXISTING,b'',b'\t\t\t\t"CompatToolMapping"\n\t\t\t\t{\n\t\t\t\t}\n'):
        for eol in (b'\n',b'\r\n'):
            old=BASE.replace(b'REPLACE',block).replace(b'\n',eol)
            upd=h.mapping(old)
            assert h.mapping(upd,True)==upd
            assert upd.count(str(h.ID).encode())==1
            other=(b'\t\t\t\t"Tools"\n\t\t\t\t{\n\t\t\t\t\t"%d"\n\t\t\t\t\t{\n\t\t\t\t\t\t"Used"\t"1"\n\t\t\t\t\t}\n\t\t\t\t}\n'%h.ID).replace(b'\n',eol)
            multiple=upd.replace(b'\t\t\t\t"CompatToolMapping"',other+b'\t\t\t\t"CompatToolMapping"')
            assert h.mapping(multiple,True)==multiple
            rejects('conflict in same compatibility section',lambda:h.mapping(multiple.replace(b'proton_11',b'proton_12'),True),h.Problem)
            if block==EXISTING: assert b'"proton_10"' in upd
            rejects('mapping collision',lambda:h.mapping(upd),h.Problem)
            rejects('proton changed',lambda:h.mapping(upd.replace(b'proton_11',b'proton_09'),True),h.Problem)
    rejects('malformed configuration',lambda:h.mapping(b'nonsense'), h.Problem)
    for old in (existing(h),h.EMPTY):
        installed=h.change_shortcut(old,h.SETUP)
        assert h.status(installed)[0]=='installer' and h.OPTIONS.encode() in installed
        ready=h.change_shortcut(installed,h.LAUNCHER)
        assert h.status(ready)[0]=='ready' and h.OPTIONS.encode() not in ready
        assert len(h.parse(ready))==len(h.parse(old))+1
        assert ready.startswith(old[:-2]) and h.change_shortcut(ready,h.LAUNCHER)==ready
        assert h.change_shortcut(installed,h.SETUP)==installed
        assert h.status(h.change_shortcut(old,h.LAUNCHER))[0]=='ready'
        rejects('duplicate',lambda:h.status(ready[:-2]+h.entry(8,h.LAUNCHER)+ready[-2:]),h.Problem)
        rejects('incomplete vdf',lambda:h.parse(old[:-1]),h.Problem)
    v=tree(h)
    assert h.proton_installed()
    assert h.profile()==(USER,v)
    h.check()
    print('OK Steam formats, existing and missing mappings, empty and nonempty libraries, duplicate and damaged data.')
    h.WORK.mkdir(parents=True)
    ns['running']=lambda:True
    rejects('live Steam write',lambda:h.commit(v,h.SETUP),h.Problem)
    ns['running']=lambda:False
    a,b=v.read_bytes(),h.CONFIG.read_bytes()
    def fail(path,data):
        if path==v: raise OSError('simulated write error')
        h.atomic(path,data)
    ns['atomic']=fail
    rejects('forced write failure',lambda:h.commit(v,h.SETUP),OSError)
    assert v.read_bytes()==a and h.CONFIG.read_bytes()==b
    ns['atomic']=h.atomic
    h.commit(v,h.SETUP)
    assert any(f.read_bytes()==a for f in h.WORK.glob('backups/*/shortcuts.vdf'))
    h.commit(v,h.LAUNCHER)
    assert h.status(v.read_bytes())[0]=='ready' and h.CONFIG.read_bytes()==h.mapping(b)
    print('OK running-client guard, backup, simulated write failure, rollback and retarget.')
    other=h.STEAM/'userdata/2468/config'
    other.mkdir(parents=True)
    rejects('ambiguous login',lambda:h.profile(),h.Problem)
    (h.STEAM/'config/loginusers.vdf').write_text('"users"\n{\n\t"76561197961500295"\n\t{\n\t\t"MostRecent"\t"1"\n\t}\n}')
    assert h.profile()==(USER,v)
    print('OK active-account selection and ambiguous login guard.')
    cue=root/'test.cue'
    cue.write_text('FILE "..\\other.bin" BINARY\n TRACK 01 MODE2/2352\n INDEX 01 00:00:00\n')
    rejects('traversal',lambda:h.verify_disc(cue),h.Problem)
    cue.write_text('FILE "disc.bin" BINARY\n TRACK 01 MODE2/2352\n INDEX 01 00:00:00\n')
    rejects('missing bin',lambda:h.verify_disc(cue),h.Problem)
    (root/'disc.bin').write_bytes(b'fake')
    rejects('invalid bin',lambda:h.verify_disc(cue),h.Problem)
    rejects('invalid exe',lambda:h.verify_setup(cue),h.Problem)
    print('OK cue traversal, missing BIN, bad image, wrong installer.')
for interrupt in [True,False]:
    with tempfile.TemporaryDirectory() as t:
        root=Path(t)
        h,ns=load(root)
        v=tree(h)
        original=v.read_bytes()
        setup,cue,disc=(root/f for f in ('setup.exe','A nice name.cue','A nice name.bin'))
        for f in (setup,cue,disc):f.write_text('test fixture')
        messages=[]
        actions=[]
        ns.update(running=lambda:False,idle=lambda:None,exists_process=lambda x:False,
            stop=lambda:actions.append('stop'),progress=lambda msg:nullcontext(),
            inputs=lambda:(setup,cue,disc),info=messages.append,ask=messages.append,
            verify_setup=lambda f:None,verify_disc=lambda cue:disc)
        def simulate(shortcuts,installing):
            kind,row=h.status(shortcuts.read_bytes())
            assert (kind=='installer')==installing
            assert h.field(row,b'appid')==h.ID
            assert h.field(row,b'exe')==h.Q(h.SETUP if installing else h.LAUNCHER).encode()
            if installing:
                actions.append('installer')
                h.LAUNCHER.parent.mkdir(parents=True)
                h.LAUNCHER.write_bytes(b'test fixture')
                if interrupt: raise h.Problem('interrupted')
            else:
                actions.append('launcher')
                assert (h.PREFS/'disque.txt').read_bytes().startswith(b'\xef\xbb\xbfZ:')
                assert (h.PREFS/'disque.txt').read_text('utf-8-sig').rstrip().endswith(cue.name)
                assert 'glyphes=2' in (h.PREFS/'dw1-reglages.cfg').read_text()
                assert 'b:8' in (h.PREFS/'dw1-reglages.cfg').read_text()
        ns['launch_and_wait']=simulate
        with patch.object(os,'getuid',create=True,return_value=1000),patch.dict(os.environ,DISPLAY=':0'),patch.object(h.shutil,'disk_usage',return_value=types.SimpleNamespace(free=9*1024**3)):
            if interrupt: rejects('simulated interruption',h.install,h.Problem)
            h.install()
            assert actions.count('installer')==1 and actions.count('launcher')==1
            assert v.read_bytes().startswith(original[:-2])
            assert h.status(v.read_bytes())[0]=='ready'
            assert h.resume(USER).is_file()
            assert h.change_shortcut(v.read_bytes(),h.LAUNCHER)==v.read_bytes()
            save=h.PREFS/'saves/slot-01.dw1save'
            save.parent.mkdir()
            save.write_bytes(b'my previous progress')
            pref=h.PREFS/'dw1-reglages.cfg'
            pref.write_bytes(b'existing settings')
            h.install()
            assert actions.count('installer')==1 and actions.count('launcher')==1
            assert not h.provision(cue) and pref.read_bytes()==b'existing settings'
            assert save.read_bytes()==b'my previous progress'
            print('OK mock workflow, interrupted =',interrupt,'rerun retains settings, shortcut and save.')

# Steam log protocol test on realistic simulated launches.
with tempfile.TemporaryDirectory() as t:
    h,ns=load(Path(t))
    v=tree(h)
    h.LOG.parent.mkdir()
    h.LAUNCHER.parent.mkdir(parents=True)
    h.LAUNCHER.write_text('dummy')
    start=('AppID '+str(h.GAME_ID)+' adding PID 1234\n').encode()
    end=('Remove '+str(h.ID-(1<<32))+' from running list\n').encode()
    h.LOG.write_bytes(start+end)
    mark=h.mark_log()
    assert h.appended(mark)==b''
    ns.update(start_client=lambda:None,info=lambda m:None)
    ns['time']=types.SimpleNamespace(sleep=lambda s:None)
    def start_app(uri):
        assert uri=='steam://rungameid/'+str((h.ID<<32)+33554432)
        with h.LOG.open('ab') as out:out.write(start+end)
    ns['steam']=start_app
    h.launch_and_wait(v,True)
    h.launch_and_wait(v,False)
    ns['steam']=lambda uri:None
    rejects('old log cannot fake new launch',lambda:h.launch_and_wait(v,True),h.Problem)
    ns['steam']=start_app
    h.LAUNCHER.unlink()
    rejects('missing installed launcher',lambda:h.launch_and_wait(v,True),h.Problem)
    ns['running']=lambda:True
    ns['exists_process']=lambda name:True
    rejects('active game',h.stop,h.Problem)
    ns['exists_process']=lambda name:False
    ns['steam']=lambda cmd:None
    rejects('shutdown timeout',h.stop,h.Problem)
    print('OK signed game IDs, fresh log markers, ignored stale launch, missing launcher, active games, graceful shutdown timeout.')
print('ALL PASS')
