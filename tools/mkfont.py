from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools import subset
import glob
import sys; proj=(sys.argv[1] if len(sys.argv)>1 else '.').rstrip('/')+'/'
old=TTFont(proj+'font.ttf'); have=set(old.getBestCmap().keys())
chars=set(have)
for f in glob.glob(proj+'*.gd'):
    for ch in open(f,encoding='utf8').read():
        if ord(ch)>=32: chars.add(ord(ch))
for c in range(32,127): chars.add(c)
new=chars-have
print('new chars:', ''.join(sorted(chr(c) for c in new)))
vf=TTFont(''+(sys.argv[2] if len(sys.argv)>2 else 'NotoSansSC.ttf')+'')
inst=instancer.instantiateVariableFont(vf,{"wght":620})
src=TTFont(''+(sys.argv[2] if len(sys.argv)>2 else 'NotoSansSC.ttf')+''); cm=src.getBestCmap()
missing=[chr(c) for c in new if c not in cm]
print('missing in source:', missing)
opts=subset.Options(); opts.layout_features=['*']; opts.name_IDs=['*']; opts.notdef_outline=True
sub=subset.Subsetter(opts); sub.populate(unicodes=sorted(chars)); sub.subset(inst)
inst['OS/2'].usWeightClass=620
inst.save('/tmp/font_new.ttf')
import os; print(os.path.getsize('/tmp/font_new.ttf'))
