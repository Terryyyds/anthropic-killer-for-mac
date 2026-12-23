"""Build one staging commit without touching the checkout or its index."""
import argparse
import json
import os
from pathlib import Path
import subprocess as sp
import tempfile
from verify import verify

def git(*args, data=None):
    return sp.check_output(['git', *args], input=data).decode().strip()

parser = argparse.ArgumentParser()
parser.add_argument('folder', type=Path)
parser.add_argument('--publish', type=Path, metavar='NOTES', help='Include explicit approval and release notes')
parser.add_argument('--push', action='store_true', help='Push with local Git credentials')
args = parser.parse_args()
files = verify(args.folder)
parent = git('rev-parse', 'HEAD')
if git('status','--porcelain') or git('branch','--show-current') != 'main':
    parser.error('Run from a clean main checkout')
refs = {line.split()[1]:line.split()[0] for line in git('ls-remote','origin','refs/heads/main','refs/heads/release').splitlines()}
if refs.get('refs/heads/main') != parent:
    parser.error('Sync main first')
previous = refs.get('refs/heads/release', '')
if previous:
    git('fetch','--quiet','origin','refs/heads/release')
    if git('rev-parse','FETCH_HEAD') != previous or not git('log','-1','--format=%s',previous).startswith('Stage Mac release '):
        parser.error('Unexpected staging branch. Inspect before replacing.')
assets = {name:(args.folder/name).read_bytes() for name in files}
if args.publish:
    notes = args.publish.read_text().strip()
    if not notes:
        parser.error('Empty release notes')
    assets.update({'PUBLISH':(parent+'\n').encode(), 'notes.md':(notes+'\n').encode()})
message = 'Stage Mac release ' + parent[:12] + (' (publish)' if args.publish else ' (verify only)')
entries = []
with tempfile.TemporaryDirectory() as tmp:
    os.environ['GIT_INDEX_FILE'] = str(Path(tmp)/'index')
    git('read-tree',parent)
    for name,data in assets.items():
        sha = git('hash-object','-w','--stdin',data=data)
        git('update-index','--add','--cacheinfo','100644',sha,'dist/'+name)
        entries.append(dict(path='dist/'+name,mode='100644',type='blob',sha=sha))
    tree = git('write-tree')
    commit = git('commit-tree',tree,'-p',parent,'-m',message)
if args.push:
    git('push','--force-with-lease=refs/heads/release:'+previous,'origin',commit+':refs/heads/release')
else:
    print(json.dumps(dict(parent=parent,base=git('rev-parse','HEAD^{tree}'),previous=previous,
                          message=message,tree=tree,entries=entries,commit=commit),indent=2))
