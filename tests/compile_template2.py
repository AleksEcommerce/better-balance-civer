"""Compile Draft14/Template2.json into the Template 2 map layers. Run from mod root."""
import json, sys
from pathlib import Path
from collections import defaultdict, Counter

d = json.loads(Path(sys.argv[1]).read_text())
W,H = d["size"]
assert (W,H)==(140,74)
# The drawing offsets odd rows from the top, Civ offsets odd rows from the bottom.
# Shift odd game rows left one column, keeping every hex adjacency.
def idx(x,y):
    return y*W+(x-y%2)%W

def layer(name):
    return {idx(x,y) for x,y in d[name]}

land={idx(x,y):t for x,y,_,t in d['land']}
assert len(land)==4276
mountains=layer('mountains')|layer('volcanoes')
names='ENGLAND FRANCE GERMANY AMERICA BRAZIL JAPAN RUSSIA RB_RB STR_UKRAINE CHINA NORTH_KOREA INDIA IRAN ISRAEL ARABIA TURKEY SOUTH_KOREA'.split()
starts={n:idx(x,y) for n,(x,y,_) in zip(names,d['starts'])}
assert len(set(starts.values()))==17 and set(starts.values())<=land.keys()-mountains
edges=defaultdict(list)
for x,y,_,_ in d['land']:
    X,Y=24+12*x+6*((73-y)%2),120+10.5*(73-y)
    vertices=[(X+a,Y+b) for a,b in [(0,-7),(6,-3.5),(6,3.5),(0,7),(-6,3.5),(-6,-3.5)]]
    for k,p in enumerate(vertices):
        edges[frozenset((p,vertices[(k+1)%6]))].append((idx(x,y),k))
flow={(0,-7):0,(6,-3.5):1,(6,3.5):2,(0,7):3,(-6,3.5):4,(-6,-3.5):5}
rivers=[]
banks=set()
seen=set()
# Two tributaries ended at a corner rather than along the starting hex.
d['rivers_svg'][3].insert(0,[318,564.5])
d['rivers_svg'][13].insert(0,[1248,491])
for path in d['rivers_svg']:
    tokens=[]
    for a,b in zip(path,path[1:]):
        key=frozenset((tuple(a),tuple(b)))
        sides=edges[key]
        if len(sides)!=2:
            raise ValueError((a,b))
        if key in seen: continue
        seen.add(key)
        banks.update(i for i,k in sides)
        i,k=next((i,k) for i,k in sides if 1<=k<=3)
        f=flow[b[0]-a[0],b[1]-a[1]]
        assert k==1+f%3
        tokens.append(i*10+f)
    if tokens:rivers.append(tokens)
assert set(starts.values())<=banks
print('floodplains on river',sum(t=='floodplain' and i in banks for i,t in land.items()))
code=dict(grass='g',forest='f',desert='d',floodplain='p',plains='a',tundra='t',jungle='j',sand='s')
chars=[code.get(land.get(i),'.') for i in range(W*H)]
for i in mountains:
    assert i in land
    chars[i]=chars[i].upper()
for i in layer('volcanoes'):chars[i]='V'
for i in layer('reefs'):
    assert i not in land
    chars[i]='r'
for i in layer('lagoon')|layer('lakes'):
    if i not in land:chars[i]='w'
# Replace the near-western lagoon with a separate island. The X axis wraps.
for y in range(H):
    for x in range(132,W):
        if 55<=y<=59 or 35<=y<=38:
            if chars[y*W+x] in "srw":chars[y*W+x]='.'
for y,left,right in [(59,134,135),(58,133,136),(57,132,136),(56,133,137),(55,134,136),(54,136,137)]:
    for x in range(left,right+1):
        assert chars[y*W+x]=='.'
        chars[y*W+x]='g'
# Extend the Moscow shore by two rows without closing the inland sea.
for y,left,right in [(58,59,64),(57,61,64)]:
    for x in range(left,right+1):
        assert chars[y*W+x]=='.'
        chars[y*W+x]='g'
# Draft 15 uses save coordinates (no drawing offset).
fills=[y*W+x for y,left,right in [
    (49,19,23),(50,22,24),(51,23,24),(52,25,25),(53,25,25),
    (44,31,31),(45,31,35),(58,56,58),(59,55,60),(60,57,59),
    (40,103,103),(39,103,103),(38,104,104),(37,104,104),(36,105,105)
] for x in range(left,right+1)]
# Turn 4: extend the southern shore of Russia and preserve the bay's banks.
fills += [y*W+x for y,l,r in [(56,65,68),(57,65,68),(58,66,69),(59,69,69)]
          for x in range(l,r+1)]
assert len(fills)==len(set(fills))==48
bay=[32*W+41,32*W+42]
for i in bay: chars[i]='w'
chars[31*W+41]='a'
chars[32*W+43]='g'
for i in fills: chars[i]='g'
fixed={
    (32,46):'GRASS',(33,46):'PLAINS',(32,47):'GRASS',(33,47):'PLAINS_HILLS',
    (32,48):'GRASS_HILLS',(33,48):'PLAINS',
    (110,41):'PLAINS_HILLS',(111,42):'PLAINS_HILLS',(112,42):'PLAINS_HILLS',
    (26,58):'PLAINS', # Cardiff
}
# Turn 2, eastern continent. Keep the 58 marked hexes flat even when
# the coastline or the climate fractal changes. Greener patches by rivers.
marked={
    41:[105], 42:[104,105,106,110],
    43:[103,104,105,106,107,110,111,112,119,120,121,122,123],
    44:[108,109,110,114,118], 45:[108,113,114,115,116,117,118,119],
    46:[112,113,114,115,122,123], 47:[112,113,121,123],
    48:[122,123,124], 49:[123], 50:[124,125,126],
    51:[122,123,125,126,127,128], 52:[126], 53:[123,124,125]
}
for y,xs in marked.items():
    for x in xs:
        i=y*W+x
        assert (x,y) not in fixed and i not in starts.values()
        fixed[x,y]='GRASS' if i in banks or chars[i]=='f' else 'PLAINS'
assert len(fixed)==68
# Three additional hills outside Tehran's first ring, off the floodplain.
# (110,43) was one of the marked plains. Keep its biome and raise it.
fixed.update({(110,43):'PLAINS_HILLS',(113,39):'PLAINS_HILLS',(114,40):'PLAINS_HILLS'})
for x,y in fixed: chars[y*W+x]='g'
# Keep the western headwaters, bend along Moscow's NE and E sides and
# follow the extended peninsula to the sea. Coordinates are Civ odd-row.
def segment(x,y,f):
    return (y*W+x)*10+f

main=rivers[6]
bend=main.index(segment(63,62,2))+1
main[bend:main.index(segment(66,60,2))]=[segment(*v) for v in [
    (62,61,3),(63,61,2),(63,61,1),(64,61,2),
    (64,60,3),(65,60,2),(65,60,1)]]
main.extend(segment(*v) for v in [
    (66,59,2),(66,58,3),(67,58,2),(66,57,3),(66,57,4),(66,56,3)])
north=[segment(*v) for v in [
    (60,66,3),(61,66,2),(60,65,3),(61,65,2),
    (61,64,3),(62,64,2),(61,63,3)]]
rivers.append(north)

# Hex corners in integer units. Verify continuous directed paths, dry
# banks and a single confluence, including the third hex at the mouth.
def trace(row):
    points=[]
    for token in row:
        i,f=divmod(token,10)
        y,x=divmod(i,W)
        X,Y=2*x+y%2,3*y
        other=(i+1,i-W+y%2,i-W+y%2-1)[f%3]
        assert all(chars[j] not in '.wr' for j in (i,other))
        a,b=[((1,-1),(1,1)),((0,-2),(1,-1)),((-1,-1),(0,-2))][f%3]
        if f>=3: a,b=b,a
        start,end=[(X+u,Y+v) for u,v in (a,b)]
        if not points: points.append(start)
        assert points[-1]==start and end not in points,(token,points[-1],start)
        points.append(end)
    return points

channel,branch=trace(main),trace(north)
assert set(channel)&set(branch)=={branch[-1]}
assert channel[-1]==(133,167) and chars[55*W+66]=='.'
keys=[(t//10,t%10%3) for row in rivers for t in row]
assert len(keys)==len(set(keys))
print('rivers',len(rivers),len(keys),'Moscow',len(main),'tributary',len(north))
out=['-- Draft 14 with Draft 15 edits. Rows south to north. Generated by tests/compile_template2.py.',
     'BBC_Template2Data = {','    auckland=7977, -- (137,56), on the coast facing London','    cardiff=%d,'%(58*W+26),
     '    moscowRivers={7,%d},'%len(rivers),
     '    halong={'+','.join(map(str,bay))+'},',
     '    fills={'+','.join(map(str,fills))+'},','    fixed={']
out+=['        [%d]="%s",'%(y*W+x,t) for (x,y),t in fixed.items()]
out+=['    },','    majors={']
out+=['        {"CIVILIZATION_%s",%d},'%(n,i) for n,i in starts.items()]
out+=['    },','    protected={'+','.join(str(idx(x,73-y)) for x,y in [(35,11),(21,37),(22,37),(103,32),(118,50),(71,28)])+'},','    rows={']
out+=['        "'+''.join(chars[i:i+W])+'",' for i in range(0,len(chars),W)]
out+=['    },','    rivers={']
out+=['        {'+','.join(map(str,row))+'},' for row in rivers]
out+=['    },','}']
Path('Maps/BBC_Template2Data.lua').write_text('\n'.join(out)+'\n')
