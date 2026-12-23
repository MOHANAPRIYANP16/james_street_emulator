"""Build firmware and generate a self-checking Icarus testbench."""
from pathlib import Path
import asyncio, os, random, subprocess, tempfile
from tools.assembler import assemble, build
from tools.loader import Loader, write_word
from test.model import trace

os.chdir(Path(__file__).resolve().parent)
rng=random.Random(20261223)
cases=[]
emit=cases.append
def frame(b):
    emit(f"frame({8*len(b)},64'h{b.hex()});")
def load(name,regs):
    # Record the actual loader's transactions. Turn expected replies into RTL assertions.
    async def exchange(b):
        frame(b)
        if b[0]==18:
            emit(f'if(rx[7:0]!=={regs[b[1]]}) $fatal(1,"loader read");')
            return bytes([0,0,regs[b[1]]])
        if b[0]==19:
            emit('if(rx[16]!==0) $fatal(1,"busy");')
            return bytes([0,16,0,0])
    asyncio.run(Loader(exchange).load(Path("programs",name+".bin").read_bytes(),regs))

for p in sorted(Path("programs").glob("*.asm")):
    print(p,len(build(p)),flush=True)
for invalid in ["WAIT 0","TRAP 128","MOVI 8 0","NOP 1","JMP 64","NOP\n"*65]:
    try: assemble(invalid)
    except ValueError: continue
    raise AssertionError(invalid)
emit("""
expect_status(16,0);
frame(8,33); expect_status(20,4);
frame(8,34);
// Invalid RAM must fault before an unknown instruction can issue.
frame(48,48'h100020000101);
frame(48,48'h1001a000003e);
frame(16,16'h2000); repeat(2) tick;
if(d.pc!==62 || d.loaded!==0 || (^d.ins)!==1'bx || d.issue!==0 ||
   d.core_we!==0 || e!==1) $fatal(1,"unknown fetch not isolated");
tick;
if({uo,o,e,d.code}!==32'h12000001) $fatal(1,"unknown leaked to pins");
frame(8,34);
for(k=0;k<49;k=k+1) begin
 if(k==24) k=25;
 phase=k;
 frame(24,{16'h1107,k[7:0]}); readback(7,k);
end
phase=0; frame(24,24'h110717);
frame(48,48'h1000e0000000);
frame(47,48'h100000000000>>1); expect_status(24,0);
frame(8,34);
for(j=0;j<5;j=j+1) begin
 case(j)
   0: k=49;
   1: k=50;
   2: k=64;
   3: k=112;
   4: k=256;
 endcase
 frame(8,34);
 frame(k,256'h10<<(k-8));
 if(d.host.count!==49 || d.memory.ram[0]!==32'he0000000)
   $fatal(1,"oversized frame wrote RAM or wrapped");
 expect_status(24,0);
end
$display("PASS idle abort, 4-state invalid fetch, lengths 49/50/64/112/256");
frame(16,16'h2000); finish_ok;
frame(8,34);
frame(23,24'h1107ff>>1); expect_status(24,0); readback(7,23);
frame(8,34); frame(24,24'h1108ff); expect_status(24,0);
frame(8,34); frame(48,48'h104000000000); expect_status(24,0);
frame(8,34); frame(8,255); expect_status(24,0);
frame(8,34); frame(8,35); frame(16,16'h2000); expect_status(24,0);
frame(8,34);
frame(48,48'h10002000ffff);
frame(48,48'h100140ffffff);
frame(16,16'h2000); repeat(2) tick;
if(d.engine.left!==24'hfffffe || e!==255) $fatal(1,"max wait");
frame(24,24'h120700); if(rx!==0) $fatal(1,"busy read preload");
expect_status(9,0);
frame(24,24'h110700); expect_status(9,0);
frame(48,48'h1000e0000000); frame(8,33); expect_status(28,4); readback(7,23);
frame(16,16'h2000); repeat(4) tick; if(e!==255) $fatal(1,"busy RAM write");
rst=0; repeat(5) tick; rst=1; repeat(5) tick;
readback(7,0); frame(16,16'h2000); expect_status(24,0);
fork
 frame(24,24'h1107aa);
 begin repeat(210) tick; rst=0; repeat(12) tick; rst=1; end
join
readback(7,0);
frame(48,48'h103f00000000); frame(16,16'h203f); expect_status(20,5);
if(rx[7:0]!==63) $fatal(1,"PC");
frame(48,48'h103fa0000002); frame(16,16'h203f); expect_status(20,1);
frame(48,48'h1001c1000004); ext=0;
frame(16,16'h2001); tick; ext=255; repeat(3) tick;
if(d.pc!==2 || d.code!==0) $fatal(1,"last sample");
expect_status(20,1);
frame(48,48'h100020000101); frame(48,48'h100130000101);
frame(16,16'h2000); expect_status(20,2);
$display("PASS host phase, malformed frames, reset, busy, abort, boundary and safety");
""")
bad_words=[1,0x10010000,0x20010000,0x30010000,0x40000000,0x50000100,
          0x60000001,0x70000001,0x80000001,0x90000040,0xa0000040,
          0xb0000040,0xc0000000,0xd0000100,0xe0000001,0xf0000080]
for w in bad_words:
    frame(write_word(0,w))
    emit("frame(16,16'h2000); expect_status(20,2);")
cycles=0
for trial in range(16):
    pads=rng.randrange(256)
    lines=["NOP","WAIT 1","SET_OD 255 85","SET_OUT 255 170","SET_OE 255 255",
           "SET_OE 255 0","WAIT 4","SAMPLE 7","MOVI 6 3","loop: DJNZ 6 loop",
           "DJNZ 6 0","JMP go","TRAP 2","go: BR_PIN 0 1 next","NOP",
           f"next: WAIT_PIN 0 {pads&1} 1","SHIN 7 2 0","SHOUT 7 3 1"]
    for i in range(24):
        r,p,a,b,v=[rng.randrange(n) for n in (8,8,256,256,2)]
        lines.append(rng.choice([f"MOVI {r} {a}",f"SHIN {r} {p} {v}",
          f"SHOUT {r} {p} {v}",f"OUTREG {r} {a}",f"SET_OUT {a} {b}",f"WAIT {p+1}"]))
    lines.append(["HALT","TRAP 127",f"WAIT_PIN 0 {1-(pads&1)} 5"][trial%3])
    words=assemble("\n".join(lines))
    emit(f"rst=0; ext={pads}; repeat(5) tick; rst=1; repeat(5) tick;")
    for i,w in enumerate(words): frame(write_word(i,w))
    emit("frame(16,16'h2000);")
    for pc,regs,out,oe,od,left,done,code in trace(words,pads):
        cycles+=1
        values=[pc,*regs,out,oe,od,left,done,code,int(not(done or code))]
        widths=[6]+[8]*11+[24,1,8,1]
        signals=["pc"]+[f"registers.rf[{i}]" for i in range(8)]+["gpio.dout","gpio.oe","gpio.od","engine.left","done","code","busy"]
        lhs=",".join("d."+s for s in signals)
        rhs=",".join(f"{n}'d{x}" for n,x in zip(widths,values,strict=True))
        emit(f'tick; if({{{lhs}}}!=={{{rhs}}}) $fatal(1,"oracle cycle {cycles}");')
emit(f'$display("PASS seed 20261223, 16 programs, {cycles} compared cycles, 16 illegal encodings"); ext=255;')
# Compare directed model traces, including the physical two-flop pad delay.
def directed(words,entry=0,drive=None,reset_at=None,abort_at=None):
    emit("rst=0; ext=0; repeat(4) tick; rst=1; repeat(5) tick;")
    for i,w in enumerate(words):
        if w is not None: frame(write_word(i,w))
    frame(bytes([32,entry]))
    states=trace(words,0,entry=entry,drive=drive,reset_at=reset_at,abort_at=abort_at)
    for edge,(pc,regs,out,oe,od,left,done,code) in enumerate(states):
        if drive and edge in drive: emit(f"ext={drive[edge]};")
        if edge==reset_at: emit("rst=0;")
        if abort_at is not None and edge<abort_at: continue
        if edge==abort_at: frame(bytes([33]))
        else: emit("tick;")
        busy=int(not(done or code or edge==reset_at))
        values=[pc,*regs,out,oe,od,left,done,code,busy]
        rhs=",".join(f"{n}'d{x}" for n,x in zip(widths,values,strict=True))
        emit(f'if({{{lhs}}}!=={{{rhs}}}) $fatal(1,"directed oracle edge {edge}");')
    emit("rst=1; ext=255;")

for word in bad_words:
    directed([word])
directed([0x20000101,0x30000101])
directed([0x50000055,0x20000101,None])
directed([None]*63+[0x500000ab],entry=63)
directed([0xc1000004,0x80000000,0xe0000000],drive={1:1,2:0xa4})
directed([0x500000aa,0x20000101,0x40001000],reset_at=4)
# At phase zero the 8-bit abort frame commits on the 162nd clock.
directed([0x500000aa,0x20000101,0x40001000],abort_at=161)
emit('$display("PASS directed oracle faults, final pad match, reset and abort");')
emit("rst=0; repeat(4) tick; rst=1; repeat(5) tick;")
for rate,n in [(9600,2083),(115200,174)]:
    for b in [0,255,85,170,rng.randrange(256)]:
        load(f"tx{rate}",{0:b})
        emit(f"uart_tx({n},{b});")
        load(f"rx{rate}",{})
        emit(f"uart_rx({n},{b},0);")
    load(f"rx{rate}",{})
    emit(f'uart_rx({n},85,1); $display("PASS UART {rate} 5 TX + 5 RX + framing");')
for h in (10,100):
    for _ in range(8):
        a,b=rng.randrange(256),rng.randrange(256)
        load(f"spi{10000000//h}",{0:a})
        emit(f"spi({h},{a},{b});")
    emit(f'$display("PASS SPI {10000000//h} Hz 8 transfers");')
for rd,reject,stretch in [(0,0,0),(0,0,180),(0,9,0),(0,18,0),(1,0,180),(1,9,0),(1,0,0)]:
    b=rng.randrange(256)
    load("i2cread" if rd else "i2cwrite",{0:160+rd,1:b})
    emit(f"i2c({rd},{reject},{stretch},{b});")
load("i2cwrite",{0:160})
emit("""
wait(e[0]); ext[0]=0;
repeat(2500) tick; expect_status(20,3);
ext=255;
$display("PASS I2C 7 transfers + stuck SCL");
""")
load("tx9600",{0:85})
emit("""
wait(e[0]); wait(!o[0]); rst=0; repeat(4) tick; rst=1;
expect_status(16,0);
""")
load("tx115200",{0:170})
emit("""
wait(e[0]); ena=0; repeat(5) tick; ena=1; expect_status(16,0);
$display("PASS reset and disable during TX");
frame(48,48'h100040ffffff);
frame(48,48'h1001e0000000);
frame(16,16'h2000);
repeat(16777214) @(negedge clk);
#1;
if(d.engine.left!==1 || d.pc!==0 || !d.busy) $fatal(1,"max WAIT tail");
tick;
if(d.pc!==1 || !d.busy) $fatal(1,"max WAIT expiry");
tick;
if(uo!==10) $fatal(1,"max WAIT HALT");
$display("PASS full 16777215-cycle WAIT");
""")
sources=[Path("src",line.split('"')[1]) for line in Path("info.yaml").read_text().splitlines() if line.strip().startswith('- "') and '.v"' in line]
assert len(sources)==6 and set(sources)==set(Path("src").glob("*.v"))
assert Path("src/isa_defs.vh").is_file()
with tempfile.TemporaryDirectory(dir=".") as tmp:
    Path(tmp,"cases.svh").write_text("\n".join(cases))
    sim=str(Path(tmp,"sim"))
    subprocess.run(["iverilog","-g2012","-I","src","-I",tmp,"-o",sim,*map(str,sources),"test/tb.sv"],check=True)
    subprocess.run(["vvp",sim],check=True,timeout=600)
