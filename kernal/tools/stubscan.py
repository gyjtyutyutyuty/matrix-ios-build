import struct
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
path=r'kernal/work/client58/KernalMenu.orig'
d=open(path,'rb').read()
text_off=0x4000; text_size=0x53abc
stub_off=0x57abc; stub_size=0x4f00
stubs={}
for off in range(stub_off, stub_off+stub_size-11, 12):
    w0,w1,w2=struct.unpack_from('<III',d,off)
    if (w0 & 0x9F000000)!=0x90000000: continue
    rd=w0&0x1F
    if not ((w1 & 0xFFC00000)==0xF9400000 and ((w1>>5)&0x1F)==rd): continue
    if (w2 & 0xFFFFFC1F)!=0xD61F0000: continue
    immlo=(w0>>29)&3; immhi=(w0>>5)&0x7FFFF
    imm=(immhi<<2)|immlo
    if imm & (1<<20): imm-=1<<21
    page=((off & ~0xFFF)+(imm<<12)) & 0xFFFFFFFFF
    off2=((w1>>10)&0xFFF)<<3
    tgt=page+off2
    if tgt+8>len(d): continue
    stubs[off]=tgt
def dec(w): return (w & 0xFFFFFFFFF) | (((w>>36)&0xFF)<<56)
def read_cstr(a):
    e=d.index(b'\0',a)
    return d[a:e].decode('utf-8','replace')
names={}
for saddr, selref in stubs.items():
    w=struct.unpack_from('<Q',d,selref)[0]
    p=dec(w)
    if p+1>=len(d): continue
    try: n=read_cstr(p)
    except ValueError: continue
    if not n or any(ord(c)<32 for c in n): continue
    names[saddr]=n
print('stubs',len(stubs),'named',len(names))
md=Cs(CS_ARCH_ARM64, CS_MODE_ARM)
text=d[text_off:text_off+text_size]
hits=[]
for ins in md.disasm(text, text_off):
    if ins.mnemonic=='bl':
        try: t=int(ins.op_str.lstrip('#'),16)
        except: continue
        n=names.get(t)
        if n and 'cookie' in n.lower():
            hits.append((hex(ins.address),n))
for h in hits: print(*h)
print(len(hits),'calls')
