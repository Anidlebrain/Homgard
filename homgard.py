"""Homgard, Windows Steam build 26991761. Python 3.14+, standard library only."""
import hashlib, json, re, struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ZH = ROOT / 'zh'
COMP = 'world/data/comp_data.json'
def md5(b):
    return hashlib.md5(b).digest()

class Pack:
    def __init__(self, path):
        self.path = path
        self.idx = {}
        with path.open('rb') as f:
            self.header = f.read(96)
            sig, ver, maj, minor, patch, flags, self.base = struct.unpack_from('<4sIIIIIQ',self.header)
            if (sig,ver,maj,minor,flags)!=(b'GDPC',2,4,3,0):
                raise ValueError('Expected unencrypted Godot 4.3 PCK format 2')
            count, = struct.unpack('<I',f.read(4))
            for _ in range(count):
                n, = struct.unpack('<I',f.read(4))
                if not 1 <= n <= 8192: raise ValueError('Bad PCK index')
                raw=f.read(n)
                name=raw.rstrip(b'\0').decode()
                if not name.startswith('res://'): raise ValueError(name)
                off,size,digest,flag=struct.unpack('<QQ16sI',f.read(36))
                if flag or self.base+off+size>path.stat().st_size: raise ValueError(name)
                self.idx[name[6:]]=(self.base+off,size,digest,raw)
            if len(self.idx)!=count or self.base<f.tell(): raise ValueError('Bad PCK file table')
    def get(self,name):
        offset,size,digest,_=self.idx[name]
        with self.path.open('rb') as f:
            f.seek(offset)
            blob=f.read(size)
        if md5(blob)!=digest: raise ValueError('Check failed: '+name)
        return blob
    def obj(self,short):
        return json.loads(self.get('world/data/'+short+'.json'))

def catalog(p):
    comp=p.obj('comp_data')
    maps=p.obj('map_data')
    loc=p.obj('memory_loc_data')
    rows=[]
    def add(area,title):
        d=comp[title]
        rows.append((f'{len(rows)+1:04d}', area, title, d['source'], d['body']))
    add('00',maps['0']['0']['0']['comp_name'])
    for area,items in sorted(loc.items(), key=lambda x:int(x[0])):
        add(area,maps['1'][area]['0']['comp_name'])
        for name in items.values(): add(area,name)
    if len(comp)!=len(rows) or set(comp)!={t for _,_,t,_,_ in rows}:
        raise ValueError('Unexpected story references, check game version')
    return rows

TAGS = re.compile(r'\[/?(?:b|i|p)\]')
HAN = re.compile(r'[\u3400-\u9fff]')
BATCH = re.compile(r'\d{3}\.tsv\Z')
def validate(rows, path):
    num=int(path.stem)
    expected=rows[(num-1)*6:num*6]
    lines=path.read_text(encoding='utf-8-sig').splitlines()
    if not expected or len(lines)!=len(expected):
        raise ValueError(f'{path.name}: expected {len(expected)} lines, got {len(lines)}')
    out={}
    warnings=[]
    for row,line in zip(expected,lines):
        key,area,en,ref,orig=row
        parts=line.split('\t')
        if len(parts)!=4 or parts[0]!=key:
            raise ValueError(f'{path.name}: expected {key}, four tab-separated columns')
        _,title,src,body=parts
        if 'Elian' in ref+orig or 'Kiri' in ref+orig:
            def consistent(s):
                if 'Elian' in ref+orig: s=s.replace('伊利安','埃利安')
                if 'Kiri' in ref+orig: s=s.replace('基莉','琪莉')
                return s
            title,src,body=map(consistent,(title,src,body))
        if en=='Mud-Runner': title='泥行者'
        if any(not s.strip() or '\x00' in s or '\ufffd' in s for s in parts):
            raise ValueError(f'{key}: invalid or empty field')
        if not HAN.search(body) or TAGS.search(title):
            raise ValueError(f'{key}: invalid body or title')
        for field,ori,zh in [('body',orig,body),('source',ref,src)]:
            a,b=TAGS.findall(ori),TAGS.findall(zh)
            if a!=b:
                if [t for t in a if t!='[p]']!=[t for t in b if t!='[p]']:
                    raise ValueError(f'{key} {field}: bold/italic tags changed')
                warnings.append(f'{key} {field}: paragraph layout changed: {a.count("[p]")} -> {b.count("[p]")}')
            if re.search(r'\[/?(?:url|img|code|font|table|color|center|meta|hint|lb|rb|indent|size)(?:=|\])',zh,re.I):
                raise ValueError(f'{key}: unexpected formatting in {field}')
        if len(TAGS.sub('',body)) < len(TAGS.sub('',orig))*.15:
            warnings.append(key+': unusually short, check translation')
        out[en]=(title,src,body)
    return out,warnings

def load_translations(rows,folder):
    output={}
    issues=[]
    for path in sorted(folder.glob('*.tsv')):
        if not BATCH.fullmatch(path.name): continue
        try:
            translated,warnings=validate(rows,path)
            output.update(translated)
            issues.extend(warnings)
        except (ValueError,OSError) as err:
            issues.append('REJECT '+str(err))
    return output,issues

def check_source(pack):
    mark=ROOT/'source.sha256'
    if not mark.exists() or hashlib.sha256(pack.get(COMP)).hexdigest()!=mark.read_text().strip():
        raise ValueError('Source text changed. Recheck IDs before updating translations.')
    return catalog(pack)

def localized(pack,zh):
    comp=pack.obj('comp_data')
    for en,(title,src,body) in zh.items():
        # Never translate identifier keys: the world map, memory search and saves reference these.
        item=comp[en]
        item['body']='[b]'+title+'[/b][p] [p]'+body
        item['source']=src
    return json.dumps(comp,ensure_ascii=False,separators=(',',':')).encode('utf-8')
