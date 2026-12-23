"""Test the same status formatter used by both the panel and Diagnostics."""
from pathlib import Path
import subprocess
source = Path('main.swift').read_text()
formatter = source[source.index('func appUpdateLine'):source.index('func readStatus')]
subprocess.run(['swift', '-module-cache-path', 'build-dir/cache', '-'], check=True, text=True, input='import Foundation\n'+formatter+'''
let latest="App · 12-23 22:07 · Up to date"
let installed="App · 12-23 22:06 · Installed v0.1.2"
for line in [latest, installed, ""] {
    precondition(appUpdateLine(line,running:"0.1.1",installed:"0.1.2",recorded:"0.1.2").hasSuffix("Reopen for v0.1.2"))
}
precondition(appUpdateLine(latest,running:"0.1.2",installed:"0.1.2",recorded:"0.1.2")==latest)
precondition(appUpdateLine(latest,running:"0.1.1",installed:"0.1.1",recorded:"0.1.2").hasSuffix("Version mismatch"))
precondition(appUpdateLine(latest,running:"0.1.1",installed:nil,recorded:nil).hasSuffix("Version mismatch"))
print("Update display checks passed")
''')
