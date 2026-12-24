"""macOS integration tests. Real executables, isolated PF and GitHub fixtures."""
import json, os, shutil, subprocess as sp, tempfile, time
from pathlib import Path
src=Path(__file__).resolve().parent
check=src/'build-dir/AK/Check'
assert check.is_file()
with tempfile.TemporaryDirectory() as tmp:
    d=Path(tmp)
    def run(args,success=True,**env):
        result=sp.run(args,cwd=d,env={**os.environ,**env},capture_output=True,text=True,timeout=120)
        assert (result.returncode==0)==success,(args,result)
        return result.stdout
    def script(path,content):
        path.write_text(content)
        path.chmod(0o755)
    base=(src/'guard').read_text().split('command=${1:-}')[0].replace('/var/db/local.claude.menu',tmp)
    shutil.copy(src/'ranges',d)
    begin='# BEGIN io.github.claude-killswitch.macos'
    end=begin.replace('BEGIN','END')
    for block,ok in [(begin+'\nmanaged\n'+end,True),(begin,False),(end,False),(begin+'\n'+begin+'\n'+end,False)]:
        before='system\n'+block+'\nuser rules\n'
        (d/'pf').write_text(before)
        run(['/bin/bash','-c',base+'\nstrip_managed_block pf next'],ok)
        assert (d/'pf').read_text()==before
        if ok: assert (d/'next').read_text()=='system\nuser rules\n'
    print('PF markers and unrelated configuration passed')
    # No live network or system launchd jobs in these tests.
    monitor=(src/'monitor').read_text().replace('/var/db/local.claude.menu',tmp).replace('/var/run/',tmp+'/')
    monitor=monitor.replace('boot=$(sysctl','''launchctl(){ echo 'state = running'; }
pgrep(){ cat pid 2>/dev/null || :; }
networksetup(){ printf 'Hardware Port: Ethernet\\nDevice: en0\\nHardware Port: Wi-Fi\\nDevice: en1\\n'; }
netstat(){ echo 'default link UCSg utun9'; echo 'default gw UGScIg en1'; echo 'default gw UGScIg en1'; echo 'default gw UGScg en0'; }
pfctl(){ echo "$*" >> trace; if [[ -f stale && "$3" == -sr ]]; then echo block; fi; }
boot=$(sysctl''')
    monitor=monitor.replace(' for tick in 1 2 3 4 5 6 7 8 9 10; do',' exit 0\n for tick in 1; do')
    script(d/'monitor',monitor)
    script(d/'guard','''#!/bin/bash
case "$1" in
 apply) cat ranges >> trace; if [[ -f fail ]]; then rm fail; exit 1; fi;;
 status) echo 'pf 状态：Enabled';;
esac
''')
    for op,seconds in [('pause',300),('pause30',1800),('pause60',3600),('stop',0)]:
        run(['./monitor',op])
        flag=next(d.glob('*.until'))
        ts=int(flag.read_text())
        assert abs(ts-time.time()-seconds)<5 if seconds else ts==0
        run(['./monitor','watch'])
        assert (d/'status').read_text().startswith('暂停至' if seconds else '已停止')
        if seconds:
            flag.write_text('1\n')
            run(['./monitor','watch'])
            assert (d/'status').read_text().startswith('防护正常')
        else: run(['./monitor','resume'])
        assert not flag.exists()
    (d/'pid').write_text('123')
    run(['./monitor','watch'])
    status=(d/'status').read_text()
    assert status.count('Uplink:')==2 and 'Ethernet · en0 · Default' in status and 'Wi-Fi · en1 · Default' not in status,status
    run(['./monitor','pause'])
    (d/'stale').touch()
    run(['./monitor','quit'],success=False)
    (d/'stale').unlink()
    run(['./monitor','quit'])
    run(['./monitor','watch'])
    assert flag.read_text().strip()=='0'
    (d/'pid').write_text('456')
    run(['./monitor','watch'])
    assert not flag.exists()
    (d/'pid').unlink()
    run(['./monitor','watch'])
    assert flag.read_text().strip()=='0'
    run(['./monitor','resume'])
    print('Pause, expiry, stop, quit, failed readback, reopen, crash and uplinks passed')
    shutil.copy(check,d)
    for name in ["baseline.json","supplementary.json","supplementary.json.sig"]:
        shutil.copy(src/"rules"/name,d)
    shutil.copy(src/"public.key",d)
    update=(src/'update').read_text().replace('/var/db/local.claude.menu',tmp).replace('/var/run/',tmp+'/').replace('[[ $EUID == 0 ]]',':')
    update=update.replace('if [[ "$1" == scheduled ]]', '''curl(){
  case "$*" in
    *api.github.com*) cp latest "$tmp/latest";;
    *AK.zip.sig*) cp AK.zip.sig "$tmp/sig";;
    *AK.zip*) cp AK.zip "$tmp/package";;
    *ip-addresses*) cp ip "$tmp/ip.part";;
    *supplementary.json.sig*) cp supplementary.json.sig "$tmp/supplementary.json.sig.part";;
    *supplementary.json*) cp supplementary.json "$tmp/supplementary.json.part";;
    *datadoghq*) cp dd "$tmp/dd.part";;
    *) return 1;;
  esac
}
if [[ "$1" == scheduled ]]''')
    script(d/'update',update)
    doc='## Inbound IP addresses\n### IPv4\n\n```text\n160.79.104.0/23\n153.61.224.0/22\n160.79.106.1/32\n```\n### IPv6\n\n```text\n2607:6bc0::/48\n```\n## Other\n'
    (d/'ip').write_text(doc)
    logs=json.loads((d/'baseline.json').read_text())['logs']
    (d/'dd').write_text(json.dumps({'logs':{'prefixes_ipv4':[x for x in logs if ':' not in x],'prefixes_ipv6':[x for x in logs if ':' in x]}}))
    original=(d/'ranges').read_bytes()
    (d/'fail').touch()
    run(['./update','networks'],False)
    assert (d/'ranges').read_bytes()==original and not (d/'networks.ok').exists()
    run(['./update','networks'])
    assert (d/'ranges.previous').read_bytes()==original
    known=(d/'ranges').read_bytes()
    assert known!=original
    (d/'ip').write_text('malformed')
    run(['./update','networks'],False)
    assert (d/'ranges').read_bytes()==known
    (d/'ip').write_text(doc)
    assert not (d/'networks.ok').exists()
    # An offline telemetry source must not block a verified core change.
    (d/'dd').rename(d/'offline')
    (d/'ip').write_text(doc.replace('160.79.106.1/32','160.79.106.2/32'))
    run(['./update','networks'],False)
    assert 'Partial' in (d/'networks.result').read_text()
    assert '160.79.106.2/32' in (d/'ranges').read_text()
    assert '34.149.66.128/26' in (d/'ranges').read_text()
    (d/'offline').rename(d/'dd')
    run(['./update','networks'])
    print('Feed changes, rollback, offline sources and malformed input passed')
    (d/'version').write_text('0.1.0')
    def release(tag):
        (d/'latest').write_text(json.dumps({'draft':False,'prerelease':False,'tag_name':tag}))
    release('v0.1.0')
    run(['./update','software'])
    assert '已是最新' in (d/'software.result').read_text()
    previous=(d/'software.result').stat().st_mtime_ns
    run(['./update','scheduled'])
    assert previous==(d/'software.result').stat().st_mtime_ns
    yesterday=time.time()-86500
    os.utime(d/'networks.ok',(yesterday,yesterday))
    os.utime(d/'software.ok',(yesterday,yesterday))
    run(['./update','scheduled'])
    assert (d/'networks.ok').stat().st_mtime>yesterday
    assert (d/'software.result').stat().st_mtime_ns==previous
    os.utime(d/'software.ok',(1,1))
    run(['./update','scheduled'])
    assert (d/'software.ok').stat().st_mtime>1
    print('Weekly due check and current version passed')
    # Generate a disposable key and signed inert installation fixture.
    release('v0.1.1')
    pack=d/'AK'
    app=pack/'Anthropic Killer for Mac.app/Contents'
    app.mkdir(parents=True)
    import plistlib
    (app/'Info.plist').write_bytes(plistlib.dumps({'CFBundleShortVersionString':'0.1.1'}))
    script(pack/'setup','#!/bin/bash\ntest "$1" = automatic && touch "'+tmp+'/installed"\n')
    run(['ditto','-c','-k','--keepParent','AK','AK.zip'])
    (d/'sign-test.swift').write_text('''import Foundation
import CryptoKit
let k=Curve25519.Signing.PrivateKey()
try k.publicKey.rawRepresentation.base64EncodedString().write(toFile:"public.key",atomically:true,encoding:.utf8)
try k.signature(for:Data(contentsOf:URL(fileURLWithPath:"AK.zip"))).write(to:URL(fileURLWithPath:"AK.zip.sig"))
''')
    run(["swift","-module-cache-path",str(src/"build-dir/cache"),"sign-test.swift"])
    run(['./update','software'])
    assert (d/'installed').exists() and '已安装 v0.1.1' in (d/'software.result').read_text()
    (d/'installed').unlink()
    release('v0.1.2')
    run(['./update','software'],False)
    assert not (d/'installed').exists()
    with open(d/'AK.zip','ab') as f:f.write(b'corrupt')
    run(['./update','software'],False)
    assert not (d/'installed').exists() and '签名校验失败' in (d/'software.result').read_text()
    print('Silent update fixture, version mismatch and tamper rejection passed')
