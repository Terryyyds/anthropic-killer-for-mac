import subprocess as sp, json,tempfile
from pathlib import Path
def run(*args,valid=True):
 r=sp.run(['build-dir/AK/Check',*args],capture_output=True,text=True)
 assert (r.returncode==0)==valid,(args,r)
 return r.stdout.strip()
with tempfile.TemporaryDirectory() as t:
 doc,dd=Path(t,'doc'),Path(t,'dd')
 draft='## Inbound IP addresses\n\n### IPv4\n\n```text wrap\n160.79.104.0/23\n```\n### IPv6\n\n```text wrap\n2607:6bc0::/48\n```\n## Outbound\n8.8.8.8/32'
 dd.write_text(json.dumps({'logs':{'prefixes_ipv4':['34.149.66.128/26'],'prefixes_ipv6':['2600:1901:0:658::/128']}}))
 doc.write_text(draft)
 assert run('ranges',doc,dd)=='160.79.104.0/23, 34.149.66.128/26\n2600:1901:0:658::/128, 2607:6bc0::/48'
 for bad in ['0.0.0.0/0','192.168.0.0/16','127.0.0.1/32','1.2.3.4/18','8.8.8.8/32;pass','']:
  doc.write_text(draft.replace('160.79.104.0/23',bad))
  run('ranges',doc,dd,valid=False)
 for tag,expected in [('v0.1.0',''),('v0.0.9',''),('v0.10.0','v0.10.0'),('v1.0.0','v1.0.0'),('v1.0.0-beta',None),('v1/../../x',None)]:
  doc.write_text(json.dumps(dict(tag_name=tag,prerelease=False,draft=False)))
  out=run('latest',doc,'0.1.0',valid=expected!=None)
  if expected!=None: assert out==expected
 run('verify','public.key',dd,doc,valid=False)
print('Feed validation, versions and invalid signature tests passed')
