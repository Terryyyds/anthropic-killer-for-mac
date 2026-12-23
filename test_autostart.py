"""Exercise both startup settings without changing launchd or PF."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

with TemporaryDirectory() as td:
    d = Path(td)
    ld = d/'jobs'
    ld.mkdir()
    a = 'io.github.claude-killswitch.macos'
    jobs = [a, 'local.claude.monitor', 'local.claude.update']
    for job in jobs:
        (ld/(job+'.plist')).touch()
    conf = d/'pf.conf'
    original = f'# unrelated\nanchor "{a}"\nload anchor "{a}" from "/etc/pf.anchors/{a}"\n'
    conf.write_text(original)
    source = Path('monitor').read_text().replace('/var/run/local.claude.pf-lock',td+'/pflock').replace('/var/db/local.claude.menu',td).replace('/Library/LaunchDaemons',str(ld)).replace('/var/run/local.claude.update',td+'/lock').replace('/private/etc/',td+'/').replace('/etc/pf.conf',str(conf))
    source = source.replace('boot=$(sysctl', '''pfctl(){ [[ "$1" == -nf ]]; }
launchctl(){
 case "$1" in
   enable|disable) echo "$1" > "$d/login";;
   print-disabled) echo previous;;
   print) return 1;;
   bootstrap) test -f "$3"; echo "$3" >> "$d/log";;
 esac
}
boot=$(sysctl''')
    (d/'guard').write_text('#!/bin/bash\nexit 0\n')
    (d/'guard').chmod(0o755)
    def action(op,script=source,ok=True):
        result=run(['/bin/bash','-c',script,'monitor',op,'501'],capture_output=True,text=True)
        assert (result.returncode==0)==ok,result
        assert not (d/'lock').exists()
    action('autooff',source.replace(' mv "$temp/next" "$conf"',' false'),False)
    assert conf.read_text()==original and len(list(ld.iterdir()))==3
    action('autooff')
    assert not list(ld.iterdir()) and '# manual load anchor' in conf.read_text()
    assert (d/'login').read_text().strip()=='disable'
    action('manualstart')
    assert [Path(p).stem for p in (d/'log').read_text().splitlines()]==jobs
    action('autoon')
    assert conf.read_text()==original and len(list(ld.iterdir()))==3
    assert (d/'login').read_text().strip()=='enable'
    print('Unified startup, manual launch and rollback passed')
