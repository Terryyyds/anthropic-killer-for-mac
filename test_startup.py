from pathlib import Path
import subprocess,tempfile
with tempfile.TemporaryDirectory() as d:
 s=Path('guard').read_text().replace('/var/run/local.claude.pf-lock',d+'/pflock').split('command=${1:-}')[0].replace('/sbin/pfctl','mockpf').replace('/var/db/local.claude.menu/startup.log',d+'/log').replace('/bin/sleep 10','return 0')
 s=s.replace('\nread_ranges\n','\n:\n').replace('    read_ranges','    :')
 s+='''
require_root(){ :; }
assert_secure_installation_paths(){ :; }
sysctl(){ echo fakeboot; }
pgrep(){ return 1; }
mockpf(){
 case "$1" in
 -sr) [[ "$1" ]] && echo 'anchor "io.github.claude-killswitch.macos" all';;
 -s) echo "Status: $state";;
 -E) echo 'Token: 123';;
 esac
}
update_state_token(){ echo enable; state=Enabled; }
configuration_complete(){ echo enumerate; }
runtime_rules_complete(){ echo check; [[ "$state" == Enabled ]]; }
state=$1
watch_rules
'''
 for state,expected in [('Disabled','enable enumerate check check'),('Enabled','enumerate check check')]:
  r=subprocess.run(['/bin/bash','-c',s,'test',state],capture_output=True,text=True,timeout=4,check=True)
  assert r.stdout.split()==expected.split(),r
 assert Path(d,'log').read_text().count('interfaces verified')==2
 print('Startup ordering and log tests passed')
