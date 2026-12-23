"""Exercise the real socket and code identity checks without root privileges or PF."""
import os, subprocess as sp, tempfile, socket
from pathlib import Path
assert os.getuid() != 0
with tempfile.TemporaryDirectory(dir='/private/tmp') as temp:
    d=Path(temp).resolve()
    app=d/'Menu'
    endpoint=str(d/'socket')
    source=Path('main.swift').read_text()
    assert 'osascript' not in source
    client='import Foundation\n'+source[source.index('func control('):source.index('class Controller:')]
    client=client.replace('/var/run/local.claude.control.sock',endpoint)
    client+='exit(control(CommandLine.arguments[1]) ? 0 : 1)\n'
    (d/'client.swift').write_text(client)
    sp.run(['swiftc','-module-cache-path','build-dir/cache',d/'client.swift','-o',app],check=True)
    sp.run(['codesign','-f','--options','runtime','-s','-',app],check=True)
    digest=sp.check_output(['codesign','-d','--verbose=4',app],stderr=sp.STDOUT,text=True).split('\nCDHash=')[1].splitlines()[0]
    (d/'menu.requirement').write_text('cdhash H"'+digest+'" or cdhash H"'+'0'*40+'"\n')
    (d/'monitor').write_text('#!/bin/bash\necho "$*" >> "'+str(d/'trace')+'"\n')
    (d/'monitor').chmod(0o755)
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(endpoint)
        listener.listen(5)
        server=Path('Control.m').read_text().replace('/var/db/local.claude.menu/',str(d)+'/').replace('/Applications/Anthropic Killer for Mac.app/Contents/MacOS/Killer',str(app))
        server=server[:server.index('    int *fds')] + '    int server = '+str(listener.fileno())+';\n'+server[server.index('    if (fcntl(server'):]
        (d/'fixture.m').write_text(server)
        sp.run(['clang','-fobjc-arc','-framework','Foundation','-framework','Security',d/'fixture.m','-o',d/'server'],check=True)
        actions=['pause','pause30','pause60','resume','restart','quit','manualstart','test','autoon','autooff']
        with sp.Popen([d/'server'],pass_fds=[listener.fileno()]) as p:
            with socket.socket(socket.AF_UNIX) as other:
                other.connect(endpoint)
                other.sendall(bytes([5]))
                assert other.recv(1)==bytes([2])
            for op in actions:
                assert sp.run([app,op],timeout=6).returncode==0,op
            (d/'menu.requirement').write_text('cdhash H"'+'0'*40+'"')
            assert sp.run([app,'quit'],timeout=6).returncode==1
            assert sp.run([app,'unknown'],timeout=6).returncode==1
            p.wait(timeout=5)
        assert (d/'trace').read_text().splitlines()==[op+(' '+str(os.getuid()) if op.startswith('auto') else '') for op in actions]
        print('All control operations, caller rejection and signature mismatch passed')
