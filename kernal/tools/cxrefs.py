import struct,sys
path=sys.argv[1]
targets={int(x,0) for x in sys.argv[2].split(',')}
d=open(path,'rb').read()
base=0x4000; size=0x53abc
hits=[]
for off in range(base,base+size,4):
    w=struct.unpack_from('<I',d,off)[0]
    if (w & 0x9F000000)!=0x90000000: continue
    rd=w&0x1F
    immlo=(w>>29)&3; immhi=(w>>5)&0x7FFFF
    imm=(immhi<<2)|immlo
    if imm & (1<<20): imm-=1<<21
    page=((off & ~0xFFF)+ (imm<<12)) & 0xFFFFFFFFF
    for j in range(1,8):
        o2=off+j*4
        if o2>=base+size: break
        w2=struct.unpack_from('<I',d,o2)[0]
        if (w2 & 0xFF800000)==0x91000000 and ((w2>>5)&0x1F)==rd:
            imm12=(w2>>10)&0xFFF
            if (w2>>22)&1: imm12<<=12
            tgt=page+imm12
            if tgt in targets:
                hits.append((hex(off),hex(o2),hex(tgt)))
print('\n'.join('%s/%s -> %s'%h for h in hits) or 'none')
