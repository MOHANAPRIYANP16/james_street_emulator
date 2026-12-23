"""Cycle oracle. None or an absent word denotes an invalid RAM entry."""
# Allowed operand bits by opcode. Independent of the RTL decoder.
ALLOWED = (0,0xffff,0xffff,0xffff,0xffffff,0xe0000ff,0xfe00000,0xfe00000,
           0xe000000,0xe00003f,0x3f,0xf00003f,0xfffffff,0xe0000ff,0,0x7f)

def trace(words,pads,*,entry=0,drive=None,abort_at=None,reset_at=None,limit=512):
    """Start after START commit. Input changes are indexed from issue edge zero.
    drive supplies raw external levels. Output tuples contain post-edge state.
    Abort denotes the synchronized command commit, not the serial frame start.
    """
    pc = entry
    external = meta = pads
    drive = drive or {}
    left = 0
    regs = [0]*8
    out = oe = od = 0
    for cycle in range(limit):
        if cycle == reset_at:
            yield 0,[0]*8,0,0,0,0,0,0
            return
        if cycle == abort_at:
            yield pc,regs.copy(),out,0,od,0,0,4
            return
        external = drive.get(cycle,external)
        enabled = oe & ~(od & out)
        raw = (external & ~enabled) | (out & enabled)
        sample,pads,meta = pads,meta,raw
        w = words[pc] if pc < len(words) else None
        if w is None:
            yield pc,regs.copy(),out,0,od,0,0,1
            return
        op,r,p,msb = w>>28,w>>25&7,w>>22&7,w>>21&1
        b,m,n = w&255,w>>8&255,w&0xffffff
        reserved = (w & 0xfffffff) & ~ALLOWED[op]
        if reserved or (op in (4,12) and not n) or (op==3 and oe & m & (od^b)):
            yield pc,regs.copy(),out,0,od,0,0,2
            return
        match = (sample>>r&1)==(w>>24&1)
        x = regs[r]
        target = pc+1
        code = done = 0
        def merge(a,b,m):
            return a ^ ((a^b)&m)
        if op==1: out=merge(out,b,m)
        if op==2: oe=merge(oe,b,m)
        if op==3: od=merge(od,b,m)
        if op==5: regs[r]=b
        if op in (6,7):
            bit = (sample>>p&1) if op==7 else 0
            if op==6: out=merge(out,((x>>(7*msb))&1)<<p,1<<p)
            regs[r]=((x*2+bit)&255) if msb else (x//2+128*bit)
        if op==8: regs[r]=sample
        if op==9: regs[r]=max(0,x-1)
        if op==10 or (op==9 and x>1) or (op==11 and match): target=w&63
        if op==13: out=merge(out,x,b)
        if op==14: done=1
        if op==15: code=128+(w&127)
        if op==4 or (op==12 and not match):
            left = (left or n)-1
            if left:
                yield pc,regs.copy(),out,oe,od,left,0,0
                continue
            if op==12: code=3
        left = 0
        if not(code or done):
            if target==64: code=5
            else: pc=target
        if code: oe=0
        yield pc,regs.copy(),out,oe,od,0,done,code
        if done or code: return
    raise RuntimeError("unbounded test")
