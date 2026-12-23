from ds_store import DSStore
from pathlib import Path
import sys
folder = Path(sys.argv[1])
with DSStore.open(str(folder / '.DS_Store'), 'w+') as ds:
    ds['.']['bwsp'] = dict(ShowStatusBar=False,ShowPathbar=False,ShowSidebar=False,ShowToolbar=False,WindowBounds='{{190, 165}, {520, 246}}')
    ds['.']['vSrn'] = ('long',1)
    ds['.']['icvp'] = dict(viewOptionsVersion=1,backgroundType=0,gridOffsetX=0.0,gridOffsetY=0.0,gridSpacing=100.0,arrangeBy='none',showIconPreview=True,showItemInfo=False,labelOnBottom=True,textSize=13.0,iconSize=96.0)
    ds['.']['vstl'] = ('type',b'icnv')
    ds['Anthropic Killer for Mac.pkg']['Iloc'] = (135,96)
    ds['Read Me.txt']['Iloc'] = (382,96)
