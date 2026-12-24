"""Exercise the release binary in isolation, never change PF or use the release key."""
import json,shutil,subprocess as sp,tempfile
from pathlib import Path

root=Path.cwd()
check=root/'build-dir/AK/Check'
with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp)
    stage=d/'stage'
    stage.mkdir()
    for name in ['ranges','public.key','rules/baseline.json']:
        shutil.copy(name,d)
    for name in ['supplementary.json','supplementary.json.sig']:
        shutil.copy(root/'rules'/name,stage)
    base=json.loads((d/'baseline.json').read_text())
    doc="""## Outbound IP addresses
### IPv4
```
8.8.8.8/32
```
##  INBOUND   IP ADDRESSES
### IPv4 addresses

~~~text wrap
160.79.104.0/23
153.61.224.0/22

~~~
### IPv6:
```text
2607:6bc0::/48
```
## Another section
1.1.1.1/32
"""
    ip,dd=stage/'ip',stage/'dd'
    ip.write_text(doc)
    logs=json.dumps(dict(logs={f'prefixes_ipv{n}':[x for x in base['logs'] if (':' in x)==(n==6)] for n in (4,6)}))
    dd.write_text(logs)
    def plan(expected='',commit=False):
        result=sp.check_output([check,'plan',stage],cwd=d,text=True).strip()
        assert result==expected,(result,expected,(stage/'feeds.json').read_text())
        if commit:
            for name in ['ranges','feeds.json']:shutil.copy(stage/name,d)
        return (stage/'ranges').read_text()
    original=(d/'ranges').read_text()
    assert plan(commit=True)==original
    for replacement,error in [('0.0.0.0/0','Partial'),('198.18.0.1/32','Partial'),('160.79.0.0/16','Review needed'),('','Review needed')]:
        ip.write_text(doc.replace('153.61.224.0/22',replacement))
        assert plan(error)==original
    ip.write_text(doc.replace('2607:6bc0::/48','2607:6bc0::/32'))
    assert plan('Review needed')==original
    ip.write_text(doc.replace('153.61.224.0/22','153.61.224.0/22\n160.79.106.1/32'))
    dd.unlink()
    new=plan('Partial',True)
    assert '160.79.106.1/32' in new and '34.149.66.128/26' in new
    ip.write_text('invalid')
    dd.write_text(logs.replace('34.149.66.128/26','34.149.66.128/26","34.149.66.192/32'))
    assert '34.149.66.192/32' in plan('Partial')
    ip.write_text(doc)
    dd.write_text(logs)
    extra=stage/'supplementary.json'
    extra.write_text(extra.read_text()+' ')
    assert plan('Partial')==original
    # Generate a disposable Ed25519 key outside the project and replace only the fixture key.
    script=d/'sign.swift'
    script.write_text('''import Foundation
import CryptoKit
let url=URL(fileURLWithPath:"key")
if !FileManager.default.fileExists(atPath:"key") {try Curve25519.Signing.PrivateKey().rawRepresentation.write(to:url)}
let k=try Curve25519.Signing.PrivateKey(rawRepresentation:Data(contentsOf:url))
try k.publicKey.rawRepresentation.base64EncodedString().write(toFile:"public.key",atomically:true,encoding:.utf8)
let file=URL(fileURLWithPath:"stage/supplementary.json")
try k.signature(for:Data(contentsOf:file)).write(to:file.appendingPathExtension("sig"))
''')
    sp.run(['swiftc','-module-cache-path',root/'build-dir/cache',script,'-o',d/'sign'],check=True)
    def sign(net,revision,date='2099-12-31'):
        extra.write_text(json.dumps(dict(schema=1,revision=revision,entries=[dict(cidr=net,source='https://example.org/network',purpose='Fixture only',reviewBy=date)])))
        sp.run([d/'sign'],cwd=d,check=True)
    sign('8.8.8.8/32',2)
    assert '8.8.8.8/32' in plan(commit=True)
    for net,rev in [('1.1.1.1/32',1),('1.1.1.1/32',2),('8.8.8.0/24',3),('198.18.0.1/32',3),('fc00::1/128',3)]:
        sign(net,rev)
        assert '8.8.8.8/32' in plan('Review needed')
    sign('8.8.8.8/32',3,'2020-01-01')
    assert plan('Review needed',True)==original
    extra.unlink()
    assert plan('Review needed')==original
    print('Independent feeds, Markdown variants, change limits, invalid signatures, replay and expiry passed')
